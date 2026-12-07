import 'package:flutter/foundation.dart';

import '../utils/org_format.dart' show daysFromToday;
import 'org_models.dart';
import '../../backend/backend.dart';
import '../../app_features.dart';

typedef SeatInfo = ({OrgUnit unit, CommitteeRole role});

/// The organisation data on this phone. Screens listen to it and rebuild
/// when anything changes. [Backend] fills it from Supabase after login, and
/// every change made here is also saved to Supabase in the background.
class OrgRepository extends ChangeNotifier {
  OrgRepository({
    required Map<String, OrgUnit> units,
    required Map<String, Member> members,
    required List<Meeting> meetings,
    required List<ActionItem> actions,
    List<Circular>? circulars,
    List<MembershipApplication>? applications,
  })  : _units = units,
        _applications = applications ?? [],
        _members = members,
        _meetings = meetings,
        _actions = actions,
        _circulars = circulars ?? [] {
    _indexUnits();
  }

  OrgRepository.empty() : this(units: {}, members: {}, meetings: [], actions: []);

  /// Shared instance used by the screens. Empty until [Backend] loads it.
  static final OrgRepository instance = OrgRepository.empty();

  Map<String, OrgUnit> _units;
  Map<String, Member> _members;
  List<Meeting> _meetings;
  List<ActionItem> _actions;
  List<Circular> _circulars;
  List<MembershipApplication> _applications;
  List<VolunteerSignup> _volunteers = [];
  List<PublicIssue> _issues = [];
  final Map<String, List<String>> _children = {};

  void _indexUnits() {
    _children.clear();
    for (final u in _units.values) {
      final parent = u.parentId;
      if (parent != null) _children.putIfAbsent(parent, () => []).add(u.id);
    }
    for (final ids in _children.values) {
      ids.sort((a, b) => _units[a]!.name.compareTo(_units[b]!.name));
    }
  }

  /// True once the committees and branches have been loaded.
  bool get isLoaded => _units.isNotEmpty;

  bool hasUnit(String id) => _units.containsKey(id);

  /// Puts in everything loaded from the server, replacing what was here.
  void replaceAll({
    required List<OrgUnit> units,
    Map<String, Member> members = const {},
    List<Meeting> meetings = const [],
    List<ActionItem> actions = const [],
    List<Circular> circulars = const [],
    List<MembershipApplication> applications = const [],
    List<VolunteerSignup> volunteers = const [],
    List<PublicIssue> issues = const [],
  }) {
    _units = {for (final u in units) u.id: u};
    _members = Map.of(members);
    _meetings = List.of(meetings);
    _actions = List.of(actions);
    _circulars = List.of(circulars);
    _applications = List.of(applications);
    _volunteers = List.of(volunteers);
    _issues = List.of(issues);
    _indexUnits();
    notifyListeners();
  }

  /// Swaps in a fresh copy of the circulars only (live updates).
  void replaceCirculars(List<Circular> circulars) {
    _circulars = List.of(circulars);
    notifyListeners();
  }

  /// After signing out: keeps the committees and branches (visitors need
  /// them for the forms) and drops everything else.
  void clearPrivateData() {
    replaceAll(units: [
      for (final u in _units.values)
        OrgUnit(
          id: u.id,
          name: u.name,
          level: u.level,
          place: u.place,
          parentId: u.parentId,
          seats: <Seat>[],
          reportedMembership: u.reportedMembership,
          office: u.office,
        ),
    ]);
  }

  // ---------------------------------------------------------------- structure

  OrgUnit get root => _units.values.firstWhere((u) => u.parentId == null);
  int get unitCount => _units.length;
  OrgUnit unit(String id) => _units[id]!;
  /// A person by id. Someone outside what this user may see shows as
  /// "Party member".
  /// Whether this user can see [id]'s record.
  bool knowsMember(String id) => _members.containsKey(id);

  Member member(String id) =>
      _members[id] ??
      Member(id: id, name: 'Party member', occupation: '', memberSince: 0, phoneSuffix: '••');

  List<OrgUnit> childrenOf(String unitId) =>
      [for (final id in _children[unitId] ?? const <String>[]) _units[id]!];

  int countAt(OrgLevel level) =>
      _units.values.where((u) => u.level == level).length;

  List<OrgUnit> unitsAt(OrgLevel level) =>
      _units.values.where((u) => u.level == level).toList()
        ..sort((a, b) => a.name.compareTo(b.name));

  /// State Committee -> ... -> this unit.
  List<OrgUnit> pathTo(String unitId) {
    final path = <OrgUnit>[];
    String? current = unitId;
    while (current != null) {
      final u = _units[current]!;
      path.insert(0, u);
      current = u.parentId;
    }
    return path;
  }

  /// The unit's own reported membership, or the total of the units below.
  int membershipOf(String unitId) {
    final u = unit(unitId);
    if (u.reportedMembership > 0) return u.reportedMembership;
    return childrenOf(unitId).fold(0, (sum, c) => sum + membershipOf(c.id));
  }

  Member? secretaryOf(String unitId) {
    for (final seat in unit(unitId).seats) {
      if (seat.role == CommitteeRole.secretary) return member(seat.memberId);
    }
    return null;
  }

  /// Every committee a person sits on, highest level first.
  List<SeatInfo> seatsOf(String memberId) {
    final result = <SeatInfo>[
      for (final u in _units.values)
        for (final s in u.seats)
          if (s.memberId == memberId) (unit: u, role: s.role),
    ];
    result.sort((a, b) => a.unit.level.index.compareTo(b.unit.level.index));
    return result;
  }

  /// Committees by name or place and members by name. With [withinUnitId],
  /// only that committee and the units below it are searched.
  ({List<OrgUnit> units, List<Member> members}) search(
    String query, {
    String? withinUnitId,
  }) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return (units: <OrgUnit>[], members: <Member>[]);
    bool inScope(String unitId) =>
        withinUnitId == null || isWithin(unitId, withinUnitId);
    final units = _units.values
        .where((u) =>
            inScope(u.id) &&
            (u.name.toLowerCase().contains(q) || u.place.toLowerCase().contains(q)))
        .toList()
      ..sort((a, b) {
        final byLevel = a.level.index.compareTo(b.level.index);
        return byLevel != 0 ? byLevel : a.name.compareTo(b.name);
      });
    final members = _members.values
        .where((m) =>
            m.name.toLowerCase().contains(q) &&
            (seatsOf(m.id).any((s) => inScope(s.unit.id)) ||
                // Branch members in the area, too.
                (m.homeBranchId != null && _units.containsKey(m.homeBranchId) && inScope(m.homeBranchId!)) ||
                // In no branch and on no committee (e.g. a booth data admin):
                // only the State level finds them.
                (m.homeBranchId == null &&
                    seatsOf(m.id).isEmpty &&
                    (withinUnitId == null || withinUnitId == root.id))))
        .toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    return (units: units.take(30).toList(), members: members.take(30).toList());
  }

  // ------------------------------------------------------------ scope & health

  /// The unit and every unit below it.
  List<OrgUnit> subtreeOf(String unitId) {
    final result = <OrgUnit>[unit(unitId)];
    for (final c in childrenOf(unitId)) {
      result.addAll(subtreeOf(c.id));
    }
    return result;
  }

  /// True when [unitId] is [scopeId] or sits somewhere below it.
  bool isWithin(String unitId, String scopeId) {
    String? current = unitId;
    while (current != null) {
      if (current == scopeId) return true;
      current = _units[current]!.parentId;
    }
    return false;
  }

  UnitHealth healthOf(String unitId) {
    final received = circularsTo(unitId);
    final tasks = actionsOf(unitId);
    return UnitHealth(
      // Each part only counts while its feature is switched on.
      decisions: AppFeatures.meetings ? decisionRate(unitId) : null,
      // Share of circulars its secretary has opened; only while circulars
      // are switched on.
      replies: !AppFeatures.circulars || received.isEmpty
          ? null
          : received.where((c) => c.responseOf(unitId).isSeen).length / received.length,
      tasksOnTrack: !AppFeatures.tasks || tasks.isEmpty
          ? null
          : tasks.where((a) => !a.isOverdue).length / tasks.length,
    );
  }

  /// Health averaged over a unit and everything below it.
  UnitHealth subtreeHealth(String unitId) {
    final all = subtreeOf(unitId).map((u) => healthOf(u.id)).toList();
    double? average(Iterable<double?> values) {
      final v = values.whereType<double>().toList();
      return v.isEmpty ? null : v.reduce((a, b) => a + b) / v.length;
    }

    return UnitHealth(
      decisions: average(all.map((h) => h.decisions)),
      replies: average(all.map((h) => h.replies)),
      tasksOnTrack: average(all.map((h) => h.tasksOnTrack)),
    );
  }

  // ----------------------------------------------------------------- meetings

  Meeting meeting(String id) => _meetings.firstWhere((m) => m.id == id);

  /// Meetings not yet marked as held, soonest first.
  List<Meeting> upcomingMeetings({String? unitId}) => _meetings
      .where((m) => !m.isHeld && (unitId == null || m.unitId == unitId))
      .toList()
    ..sort((a, b) => a.startsAt.compareTo(b.startsAt));

  /// Held meetings, most recent first.
  List<Meeting> heldMeetings(String unitId) =>
      _meetings.where((m) => m.isHeld && m.unitId == unitId).toList()
        ..sort((a, b) => b.startsAt.compareTo(a.startsAt));

  /// Meetings whose date has passed but whose minutes are not recorded yet,
  /// in [scopeId] and the units below it, oldest first.
  List<Meeting> awaitingMinutesWithin(String scopeId) => _meetings
      .where((m) =>
          !m.isHeld && daysFromToday(m.startsAt) < 0 && isWithin(m.unitId, scopeId))
      .toList()
    ..sort((a, b) => a.startsAt.compareTo(b.startsAt));

  /// The next meeting from today on: the committee's own first, otherwise
  /// the soonest one in the units below it.
  Meeting? nextMeetingFor(String scopeId) {
    final coming = upcomingMeetings()
        .where((m) => daysFromToday(m.startsAt) >= 0 && isWithin(m.unitId, scopeId))
        .toList();
    return coming.where((m) => m.unitId == scopeId).firstOrNull ?? coming.firstOrNull;
  }

  /// Decisions from this meeting: how many are done out of how many.
  ({int done, int total}) decisionProgress(String meetingId) {
    final list = _actions.where((a) => a.meetingId == meetingId);
    return (done: list.where((a) => a.isDone).length, total: list.length);
  }

  /// Share of a committee's meeting decisions that are done.
  double? decisionRate(String unitId) {
    final list = _actions.where((a) => a.unitId == unitId && a.meetingId != null).toList();
    if (list.isEmpty) return null;
    return list.where((a) => a.isDone).length / list.length;
  }

  /// Saves the minutes of a meeting and turns each decision into a task for
  /// the person responsible, so it shows in their Tasks tab.
  List<ActionItem> recordMinutes(
    String meetingId, {
    required String summary,
    required List<String> agendaNotes,
    required List<NewDecision> decisions,
  }) {
    final m = meeting(meetingId)
      ..status = MeetingStatus.held
      ..minutes = summary
      ..agendaNotes = agendaNotes;
    final created = <ActionItem>[
      for (final d in decisions)
        ActionItem(
          id: Backend.newId(),
          unitId: m.unitId,
          title: d.title,
          assigneeId: d.assigneeId,
          due: d.due,
          meetingId: m.id,
          agendaIndex: d.agendaIndex,
        ),
    ];
    _actions.addAll(created);
    notifyListeners();
    Backend.saveMinutes(m, created);
    return created;
  }

  Meeting scheduleMeeting({
    required String unitId,
    required String title,
    required DateTime startsAt,
    required String venue,
    required List<String> agenda,
  }) {
    final meeting = Meeting(
      id: Backend.newId(),
      unitId: unitId,
      title: title,
      startsAt: startsAt,
      venue: venue,
      agenda: agenda,
    );
    _meetings.add(meeting);
    notifyListeners();
    Backend.saveNewMeeting(meeting);
    return meeting;
  }

  // -------------------------------------------------------------------- tasks

  List<ActionItem> actionsOf(String unitId) =>
      _actions.where((a) => a.unitId == unitId).toList()..sort(_byStatusThenDue);

  List<ActionItem> actionsFromMeeting(String meetingId) =>
      _actions.where((a) => a.meetingId == meetingId).toList()
        ..sort(_byStatusThenDue);

  List<ActionItem> overdueActions() => _actions.where((a) => a.isOverdue).toList()
    ..sort((a, b) => a.due.compareTo(b.due));

  int openActionCount(String unitId) =>
      _actions.where((a) => a.unitId == unitId && !a.isDone).length;

  ActionItem addAction({
    required String unitId,
    required String title,
    required String assigneeId,
    required DateTime due,
    String? meetingId,
    int? agendaIndex,
  }) {
    final action = ActionItem(
      id: Backend.newId(),
      unitId: unitId,
      title: title,
      assigneeId: assigneeId,
      due: due,
      meetingId: meetingId,
      agendaIndex: agendaIndex,
    );
    _actions.add(action);
    notifyListeners();
    Backend.saveNewAction(action);
    return action;
  }

  /// Open -> In progress -> Done -> Open.
  void advanceAction(String actionId) {
    final a = _actions.firstWhere((a) => a.id == actionId);
    a.status = a.status.next;
    notifyListeners();
    Backend.saveActionStatus(a);
  }

  // ---------------------------------------------------------------- circulars

  Circular circular(String id) => _circulars.firstWhere((c) => c.id == id);
  bool hasCircular(String id) => _circulars.any((c) => c.id == id);

  List<Circular> allCirculars() => [..._circulars]..sort(_newestFirst);

  /// Circulars this unit has sent.
  List<Circular> circularsFrom(String unitId) =>
      _circulars.where((c) => c.fromUnitId == unitId).toList()..sort(_newestFirst);

  /// Circulars this unit has received.
  List<Circular> circularsTo(String unitId) =>
      _circulars.where((c) => c.targetIds.contains(unitId)).toList()
        ..sort(_newestFirst);

  /// The State secretary or a member of the State secretariat: they issue
  /// and edit State circulars.
  bool isStateOffice(String? memberId) =>
      memberId != null &&
      root.seats.any((s) => s.memberId == memberId && s.role != CommitteeRole.member);

  /// Circulars the State has issued, newest first.
  List<Circular> stateCirculars() => circularsFrom(root.id);

  int unreadCircularsFor(String unitId) =>
      circularsTo(unitId).where((c) => !c.responseOf(unitId).isRead).length;

  int pendingCircularsFor(String unitId) => circularsTo(unitId)
      .where((c) => !c.responseOf(unitId).isSeen)
      .length;

  /// The copy a unit passed on to the units below it, if any.
  Circular? forwardOf(String circularId, String unitId) => _circulars
      .where((c) => c.forwardedFromId == circularId && c.fromUnitId == unitId)
      .firstOrNull;

  /// How many units received this circular, directly or passed down.
  int reachOf(String circularId) {
    var total = circular(circularId).targetIds.length;
    for (final f in _circulars.where((c) => c.forwardedFromId == circularId)) {
      total += reachOf(f.id);
    }
    return total;
  }

  Circular issueCircular({
    required String fromUnitId,
    required String title,
    required String body,
    required DateTime dueBy,
    CircularPriority priority = CircularPriority.normal,
    String? forwardedFromId,
  }) {
    final circular = Circular(
      id: Backend.newId(),
      fromUnitId: fromUnitId,
      title: title,
      body: body,
      issuedAt: DateTime.now(),
      dueBy: dueBy,
      targetIds: [for (final u in childrenOf(fromUnitId)) u.id],
      priority: priority,
      forwardedFromId: forwardedFromId,
    );
    _circulars.add(circular);
    notifyListeners();
    Backend.saveNewCircular(circular);
    return circular;
  }

  void respond(
    String circularId,
    String unitId,
    ResponseStatus status, {
    String note = '',
  }) {
    final response = CircularResponse(status: status, at: DateTime.now(), note: note);
    circular(circularId).responses[unitId] = response;
    notifyListeners();
    Backend.saveReply(circularId, unitId, response);
  }

  /// Passes a received circular on to every unit below [unitId].
  Circular forwardCircular(String circularId, String unitId) {
    final existing = forwardOf(circularId, unitId);
    if (existing != null) return existing;
    final original = circular(circularId);
    if (original.responseOf(unitId).status == ResponseStatus.pending) {
      final response = CircularResponse(
        status: ResponseStatus.acknowledged,
        at: DateTime.now(),
        note: 'Passed on to the units below.',
      );
      original.responses[unitId] = response;
      Backend.saveReply(circularId, unitId, response);
    }
    return issueCircular(
      fromUnitId: unitId,
      title: original.title,
      body: original.body,
      dueBy: original.dueBy,
      priority: original.priority,
      forwardedFromId: original.id,
    );
  }

  /// Open tasks assigned to a person, on any committee.
  List<ActionItem> actionsAssignedTo(String memberId) =>
      _actions.where((a) => a.assigneeId == memberId && !a.isDone).toList()
        ..sort(_byStatusThenDue);

  /// Every task in a unit and the units below it.
  List<ActionItem> actionsWithin(String unitId) =>
      _actions.where((a) => isWithin(a.unitId, unitId)).toList()..sort(_byStatusThenDue);

  /// Held meetings in a unit and the units below it, most recent first.
  List<Meeting> heldMeetingsWithin(String unitId) =>
      _meetings.where((m) => m.isHeld && isWithin(m.unitId, unitId)).toList()
        ..sort((a, b) => b.startsAt.compareTo(a.startsAt));

  // -------------------------------------------------------------- membership

  /// Everyone holding a seat in [scopeId] or below it, each with their
  /// highest seat, sorted by name.
  List<({Member member, OrgUnit unit, CommitteeRole role})> membersWithin(String scopeId) {
    final best = <String, ({Member member, OrgUnit unit, CommitteeRole role})>{};
    for (final u in subtreeOf(scopeId)) {
      for (final s in u.seats) {
        final current = best[s.memberId];
        if (current == null || u.level.index < current.unit.level.index) {
          best[s.memberId] = (member: member(s.memberId), unit: u, role: s.role);
        }
      }
    }
    // Sort by given name: "K. P. Anil" files under Anil.
    String key(Member m) => m.name.replaceFirst(RegExp(r'^([A-Z]\.\s*)+'), '');
    return best.values.toList()..sort((a, b) => key(a.member).compareTo(key(b.member)));
  }

  /// Active people in no branch and on no committee (e.g. booth data
  /// admins), for the State office to place.
  List<Member> unattachedMembers() => _members.values
      .where((m) => m.isActive && m.homeBranchId == null && seatsOf(m.id).isEmpty)
      .toList()
    ..sort((a, b) => a.name.compareTo(b.name));

  /// Every member whose own branch is in [scopeId] or below it (active or
  /// not), sorted by given name.
  List<Member> membersHomedWithin(String scopeId, {bool activeOnly = false}) {
    String key(Member m) => m.name.replaceFirst(RegExp(r'^([A-Z]\.\s*)+'), '');
    return _members.values
        .where((m) =>
            m.homeBranchId != null &&
            _units.containsKey(m.homeBranchId) &&
            isWithin(m.homeBranchId!, scopeId) &&
            (!activeOnly || m.isActive))
        .toList()
      ..sort((a, b) => key(a).compareTo(key(b)));
  }

  /// Members in [scopeId] who are no longer active (lapsed, deceased,
  /// removed), so their records can still be found.
  List<Member> inactiveMembersWithin(String scopeId) =>
      membersHomedWithin(scopeId).where((m) => !m.isActive).toList();

  /// Applications sent to branches in [scopeId] or below it, newest first.
  List<MembershipApplication> applicationsWithin(String scopeId) =>
      _applications.where((a) => isWithin(a.branchId, scopeId)).toList()
        ..sort((a, b) => b.submittedAt.compareTo(a.submittedAt));

  int pendingApplicationsWithin(String scopeId) =>
      applicationsWithin(scopeId).where((a) => a.isPending).length;

  MembershipApplication submitApplication({
    required ApplicationKind kind,
    required String name,
    required int age,
    required String phone,
    required String occupation,
    required String locality,
    required String branchId,
    String recommendedBy = '',
    String membershipNumber = '',
  }) {
    final application = MembershipApplication(
      id: Backend.newId(),
      kind: kind,
      name: name,
      age: age,
      phone: phone,
      occupation: occupation,
      locality: locality,
      branchId: branchId,
      submittedAt: DateTime.now(),
      recommendedBy: recommendedBy,
      membershipNumber: membershipNumber,
    );
    _applications.add(application);
    notifyListeners();
    Backend.saveApplication(application);
    return application;
  }

  void decideApplication(String id, ApplicationStatus status, {String note = ''}) {
    final application = _applications.firstWhere((a) => a.id == id)
      ..status = status
      ..decisionNote = note;
    notifyListeners();
    Backend.saveDecision(application);
  }

  /// Volunteer offers sent to branches in [scopeId] or below it, newest first.
  List<VolunteerSignup> volunteersWithin(String scopeId) =>
      _volunteers.where((v) => isWithin(v.branchId, scopeId)).toList()
        ..sort((a, b) => b.submittedAt.compareTo(a.submittedAt));

  VolunteerSignup submitVolunteer({
    required String name,
    required String phone,
    required int age,
    required String branchId,
    required List<String> skills,
    required String availability,
    String note = '',
  }) {
    final signup = VolunteerSignup(
      id: Backend.newId(),
      name: name,
      phone: phone,
      age: age,
      branchId: branchId,
      skills: List.unmodifiable(skills),
      availability: availability,
      submittedAt: DateTime.now(),
      note: note,
    );
    _volunteers.add(signup);
    notifyListeners();
    Backend.saveVolunteer(signup);
    return signup;
  }

  void markVolunteerContacted(String id, {bool contacted = true}) {
    final signup = _volunteers.firstWhere((v) => v.id == id)..contacted = contacted;
    notifyListeners();
    Backend.saveVolunteerContacted(signup);
  }

  // ------------------------------------------------------------ public issues

  /// Issues reported to branches in [scopeId] or below it: unresolved
  /// first, then newest first.
  List<PublicIssue> issuesWithin(String scopeId) =>
      _issues.where((i) => isWithin(i.branchId, scopeId)).toList()
        ..sort((a, b) {
          final ar = a.status == IssueStatus.resolved, br = b.status == IssueStatus.resolved;
          if (ar != br) return ar ? 1 : -1;
          return b.submittedAt.compareTo(a.submittedAt);
        });

  int openIssuesWithin(String scopeId) =>
      issuesWithin(scopeId).where((i) => i.status != IssueStatus.resolved).length;

  PublicIssue submitIssue({
    required String name,
    required String phone,
    required String branchId,
    required String description,
  }) {
    final issue = PublicIssue(
      id: Backend.newId(),
      name: name,
      phone: phone,
      branchId: branchId,
      description: description,
      submittedAt: DateTime.now(),
    );
    _issues.add(issue);
    notifyListeners();
    Backend.saveIssue(issue);
    return issue;
  }

  /// New -> In progress -> Resolved -> New.
  void advanceIssue(String id) {
    final issue = _issues.firstWhere((i) => i.id == id);
    issue.status = issue.status.next;
    notifyListeners();
    Backend.saveIssueStatus(issue);
  }

  static int _newestFirst(Circular a, Circular b) => b.issuedAt.compareTo(a.issuedAt);

  static int _byStatusThenDue(ActionItem a, ActionItem b) {
    if (a.isDone != b.isDone) return a.isDone ? 1 : -1;
    return a.due.compareTo(b.due);
  }
}
