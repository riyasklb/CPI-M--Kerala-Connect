import '../utils/org_format.dart';

/// Levels of the party organisation, from the top down.
enum OrgLevel {
  state('State', 'State Committee', 'State Committee'),
  district('District', 'District Committee', 'District Committees'),
  area('Area', 'Area Committee', 'Area Committees'),
  local('Local', 'Local Committee', 'Local Committees'),
  branch('Branch', 'Branch', 'Branches');

  const OrgLevel(this.short, this.title, this.plural);

  final String short;
  final String title;
  final String plural;

  /// The level directly below this one, or null for branches.
  OrgLevel? get below =>
      index + 1 < OrgLevel.values.length ? OrgLevel.values[index + 1] : null;
}

enum CommitteeRole {
  secretary,
  secretariat,
  member;

  String labelAt(OrgLevel level) => switch (this) {
        CommitteeRole.secretary =>
          level == OrgLevel.branch ? 'Branch Secretary' : 'Secretary',
        CommitteeRole.secretariat => 'Secretariat Member',
        CommitteeRole.member =>
          level == OrgLevel.branch ? 'Branch Member' : 'Committee Member',
      };
}

/// Where a member stands. Only active members hold positions.
enum MemberStatus {
  active('Active'),
  lapsed('Lapsed'),
  deceased('Deceased'),
  removed('Removed');

  const MemberStatus(this.label);

  final String label;
}

class Member {
  const Member({
    required this.id,
    required this.name,
    required this.occupation,
    required this.memberSince,
    required this.phoneSuffix,
    this.phone = '',
    this.status = MemberStatus.active,
    this.statusNote = '',
    this.homeBranchId,
    this.membershipNumber = '',
    this.photoPath,
  });

  final String id;
  final String name;
  final String occupation;
  final int memberSince;
  final String phoneSuffix;

  /// Full number as stored: '919846012345'. Empty when not visible.
  final String phone;
  final MemberStatus status;
  final String statusNote;
  final String? homeBranchId;
  final String membershipNumber;

  /// The member's photo in the 'member-photos' bucket, if they have one.
  final String? photoPath;

  bool get isActive => status == MemberStatus.active;

  Member withPhoto(String? path) => Member(
        id: id,
        name: name,
        occupation: occupation,
        memberSince: memberSince,
        phoneSuffix: phoneSuffix,
        phone: phone,
        status: status,
        statusNote: statusNote,
        homeBranchId: homeBranchId,
        membershipNumber: membershipNumber,
        photoPath: path,
      );

  /// The last ten digits, for the edit form: '9846012345'.
  String get localPhone => phone.length >= 10 ? phone.substring(phone.length - 10) : '';

  /// '+91 98460 12345', or the masked form when the number is not known.
  String get displayPhone => localPhone.isEmpty
      ? maskedPhone
      : '+91 ${localPhone.substring(0, 5)} ${localPhone.substring(5)}';

  /// "K. P. Anil" -> "KA"
  String get initials {
    final parts = name.split(' ').where((p) => p.isNotEmpty).toList();
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return (parts.first.substring(0, 1) + parts.last.substring(0, 1)).toUpperCase();
  }

  String get maskedPhone => '+91 9•••• ••$phoneSuffix';
}

/// One person's place on a committee.
class Seat {
  const Seat(this.memberId, this.role);

  final String memberId;
  final CommitteeRole role;
}

/// A committee or a branch.
class OrgUnit {
  OrgUnit({
    required this.id,
    required this.name,
    required this.level,
    required this.place,
    required this.parentId,
    required this.seats,
    this.reportedMembership = 0,
    this.office = const UnitOffice(),
  });

  final String id;
  final String name;
  final OrgLevel level;
  final String place;
  final String? parentId;
  final List<Seat> seats;

  /// Party membership reported by this unit. 0 = add up the units below.
  final int reportedMembership;

  /// The committee's office, shown to the public. Empty until filled in.
  final UnitOffice office;
}

/// Where to find a committee: shown on its public page.
class UnitOffice {
  const UnitOffice({
    this.name = '',
    this.address = '',
    this.phone = '',
    this.email = '',
    this.website = '',
  });

  final String name;
  final String address;
  final String phone;
  final String email;
  final String website;

  bool get isEmpty =>
      name.isEmpty && address.isEmpty && phone.isEmpty && email.isEmpty && website.isEmpty;
}

String defaultVenueFor(OrgUnit u) => switch (u.level) {
      OrgLevel.state => 'AKG Centre, Thiruvananthapuram',
      OrgLevel.district => '${u.place} District Committee office',
      OrgLevel.area => '${u.place} Area Committee office',
      OrgLevel.local => '${u.place} Local Committee office',
      OrgLevel.branch => 'Community hall, ${u.place}',
    };

enum MeetingStatus { scheduled, held }

/// A committee (or branch) meeting is for that committee; a general body is
/// called by a local committee for every member of every branch under it.
enum MeetingKind {
  committee('Committee meeting'),
  generalBody('General body');

  const MeetingKind(this.label);

  final String label;

  String get db => this == generalBody ? 'general_body' : 'committee';

  static MeetingKind fromDb(String? v) => v == 'general_body' ? generalBody : committee;
}

class Meeting {
  Meeting({
    required this.id,
    required this.unitId,
    required this.title,
    required this.startsAt,
    required this.venue,
    required this.agenda,
    this.status = MeetingStatus.scheduled,
    Set<String>? present,
    this.minutes = '',
    List<String>? agendaNotes,
    this.kind = MeetingKind.committee,
    List<String>? agendaDecisions,
    this.invitedCount = 0,
    this.presentCount = 0,
    this.attendanceMarkedAt,
  })  : present = present ?? <String>{},
        agendaNotes = agendaNotes ?? <String>[],
        agendaDecisions = agendaDecisions ?? <String>[];

  final MeetingKind kind;

  /// What was decided under each agenda item (same order as [agenda]).
  List<String> agendaDecisions;

  /// Attendance totals, set once the secretary marks attendance.
  int invitedCount;
  int presentCount;
  DateTime? attendanceMarkedAt;

  bool get isGeneralBody => kind == MeetingKind.generalBody;
  bool get attendanceMarked => attendanceMarkedAt != null;

  /// Share present, 0-100, once attendance is marked.
  int? get attendancePct =>
      attendanceMarkedAt == null || invitedCount == 0 ? null : (100 * presentCount / invitedCount).round();

  /// Decision under agenda item [i], or '' if none was written.
  String decisionFor(int i) => i < agendaDecisions.length ? agendaDecisions[i] : '';

  final String id;
  final String unitId;
  final String title;
  DateTime startsAt;
  String venue;
  final List<String> agenda;
  MeetingStatus status;

  /// Member ids marked present (not used in the app for now).
  final Set<String> present;

  /// Overall summary of the meeting.
  String minutes;

  /// What was discussed under each agenda item (same order as [agenda]).
  List<String> agendaNotes;

  bool get isHeld => status == MeetingStatus.held;

  /// Discussion notes for agenda item [i], or '' if none were written.
  String noteFor(int i) => i < agendaNotes.length ? agendaNotes[i] : '';
}

enum ActionStatus {
  open('Not started'),
  inProgress('In progress'),
  done('Done');

  const ActionStatus(this.label);

  final String label;

  ActionStatus get next =>
      ActionStatus.values[(index + 1) % ActionStatus.values.length];
}

/// What sort of party work a task is.
enum TaskKind {
  voterUpdate('voter_update', 'Voter list update'),
  houseVisit('house_visit', 'House visits'),
  posters('posters', 'Putting up posters'),
  fund('fund', 'Fund collection'),
  other('other', 'Other');

  const TaskKind(this.db, this.label);

  final String db;
  final String label;

  static TaskKind fromDb(String? v) => values.firstWhere((k) => k.db == v, orElse: () => other);
}

/// One decision taken while recording minutes; becomes an [ActionItem].
typedef NewDecision = ({
  int? agendaIndex,
  String title,
  String assigneeId,
  DateTime due,
});

/// A decision or task assigned to someone on a committee.
class ActionItem {
  ActionItem({
    required this.id,
    required this.unitId,
    required this.title,
    required this.assigneeId,
    required this.due,
    this.status = ActionStatus.open,
    this.meetingId,
    this.agendaIndex,
    this.kind = TaskKind.other,
    this.details = '',
    this.progressNote = '',
    this.groupId,
    this.givenBy,
  });

  final TaskKind kind;

  /// Who gave the task (null for older tasks).
  final String? givenBy;

  /// What exactly to do (booth, houses, place...).
  final String details;

  /// The assignee's latest note on how it is going.
  String progressNote;

  /// Tasks given together to several people share a group id.
  final String? groupId;

  final String id;
  final String unitId;
  final String title;
  final String assigneeId;
  DateTime due;
  ActionStatus status;

  /// The meeting where this was decided, if any.
  final String? meetingId;

  /// The agenda item of [meetingId] this decision was taken under, if any.
  final int? agendaIndex;

  bool get isDone => status == ActionStatus.done;
  bool get isOverdue => !isDone && daysFromToday(due) < 0;
}

enum CircularPriority { normal, urgent }

/// What kind of circular it is.
enum CircularCategory {
  directive('Directive', 'Instructions to carry out'),
  campaign('Campaign', 'A drive or protest to organise'),
  programme('Programme', 'An event or meeting to hold'),
  information('Information', 'For the committee to know');

  const CircularCategory(this.label, this.about);

  final String label;
  final String about;

  static CircularCategory fromDb(String? v) =>
      values.where((c) => c.name == v).firstOrNull ?? CircularCategory.directive;
}

/// A PDF or photo sent with a circular. [path] is in the private
/// circular-files storage bucket.
class CircularAttachment {
  const CircularAttachment({required this.path, required this.name, required this.mime, this.size = 0});

  final String path;
  final String name;
  final String mime;

  /// Bytes.
  final int size;

  bool get isPdf => mime == 'application/pdf';
  bool get isImage => mime.startsWith('image/');

  /// "2.4 MB", "380 KB".
  String get sizeText {
    if (size <= 0) return '';
    if (size >= 1024 * 1024) return '${(size / (1024 * 1024)).toStringAsFixed(1)} MB';
    return '${(size / 1024).ceil()} KB';
  }

  Map<String, dynamic> toJson() => {'path': path, 'name': name, 'mime': mime, 'size': size};

  static CircularAttachment fromJson(Map<String, dynamic> j) => CircularAttachment(
        path: j['path'] as String? ?? '',
        name: j['name'] as String? ?? '',
        mime: j['mime'] as String? ?? '',
        size: (j['size'] as num?)?.toInt() ?? 0,
      );

  static List<CircularAttachment> listFrom(Object? json) => [
        if (json is List)
          for (final j in json)
            if (j is Map<String, dynamic>) CircularAttachment.fromJson(j),
      ];
}

/// A State circular that is still being written. Shared by the State office.
/// The three ways to send a circular.
enum SendMode { secretaries, everyone, chosen }

/// Who a circular goes to.
class CircularRecipients {
  const CircularRecipients({
    this.mode = SendMode.secretaries,
    this.unitIds = const [],
    this.members = false,
    this.below = false,
  });

  final SendMode mode;

  /// The committees and branches picked ([SendMode.chosen] only; the next
  /// two also).
  final List<String> unitIds;

  /// Their members too, not only their secretaries.
  final bool members;

  /// Also every committee and branch under them.
  final bool below;

  bool get toMembers => mode == SendMode.everyone || (mode == SendMode.chosen && members);

  /// What the server is told: null for all of them.
  List<String>? get units => mode == SendMode.chosen ? unitIds : null;

  /// Nothing left to choose.
  bool get isComplete => mode != SendMode.chosen || unitIds.isNotEmpty;

  /// The same for two choices that reach the same people.
  String get key => mode == SendMode.chosen ? '$members|$below|${([...unitIds]..sort()).join(',')}' : mode.name;

  CircularRecipients copyWith({SendMode? mode, List<String>? unitIds, bool? members, bool? below}) =>
      CircularRecipients(
        mode: mode ?? this.mode,
        unitIds: unitIds ?? this.unitIds,
        members: members ?? this.members,
        below: below ?? this.below,
      );

  Map<String, dynamic> toJson() => {'mode': mode.name, 'units': unitIds, 'members': members, 'below': below};

  static CircularRecipients fromJson(Object? json) => json is! Map
      ? const CircularRecipients()
      : CircularRecipients(
          mode: SendMode.values.asNameMap()[json['mode']] ?? SendMode.secretaries,
          unitIds: [for (final u in (json['units'] as List? ?? const [])) u as String],
          members: json['members'] == true,
          below: json['below'] == true,
        );
}

class CircularDraft {
  const CircularDraft({
    required this.id,
    this.title = '',
    this.body = '',
    this.category = CircularCategory.directive,
    this.urgent = false,
    this.dueBy,
    this.sendTo = const CircularRecipients(),
    this.attachments = const [],
    this.updatedAt,
    this.updatedBy,
  });

  /// Empty until it is first saved.
  final String id;
  final String title;
  final String body;
  final CircularCategory category;
  final bool urgent;
  final DateTime? dueBy;
  final CircularRecipients sendTo;
  final List<CircularAttachment> attachments;
  final DateTime? updatedAt;
  final String? updatedBy;
}

/// An earlier text of an edited circular.
class CircularVersion {
  const CircularVersion({
    required this.version,
    required this.title,
    required this.body,
    required this.category,
    required this.urgent,
    required this.dueBy,
    required this.editedAt,
    this.editedBy,
    this.attachments = const [],
  });

  final List<CircularAttachment> attachments;
  final int version;
  final String title;
  final String body;
  final CircularCategory category;
  final bool urgent;
  final DateTime dueBy;
  final DateTime editedAt;
  final String? editedBy;
}

enum CircularEventKind { issued, edited }

/// One step in a circular's history.
class CircularEvent {
  const CircularEvent({
    required this.kind,
    required this.at,
    this.unitId,
    this.memberId,
    this.note = '',
  });

  final CircularEventKind kind;
  final DateTime at;
  final String? unitId;
  final String? memberId;
  final String note;
}

/// A directive a committee sends to every unit directly below it.
class Circular {
  Circular({
    required this.id,
    required this.fromUnitId,
    required this.title,
    required this.body,
    required this.issuedAt,
    required this.dueBy,
    required this.targetIds,
    this.priority = CircularPriority.normal,
    this.forwardedFromId,
    this.refNo = '',
    this.category = CircularCategory.directive,
    this.version = 1,
    this.updatedAt,
    this.createdBy,
    this.attachments = const [],
    this.isSample = false,
    this.audience,
    this.sentUnits,
    this.sentBelow = false,
  });

  final String id;
  final String fromUnitId;
  final String title;
  final String body;
  final DateTime issuedAt;
  final DateTime dueBy;
  final List<String> targetIds;
  final CircularPriority priority;

  /// Set when a committee passed on a circular it received.
  final String? forwardedFromId;

  /// 'SC/2026/007' for State circulars.
  final String refNo;

  /// PDFs and photos sent with it.
  final List<CircularAttachment> attachments;

  /// Made up to show how the app works; not a real directive.
  final bool isSample;
  final CircularCategory category;

  /// 1 until it is edited.
  final int version;
  final DateTime? updatedAt;
  final String? createdBy;

  /// Which positions receive it at each level; null means secretaries only.
  final Map<OrgLevel, Set<CommitteeRole>>? audience;

  /// The committees and branches the sender picked; null when sent to all.
  final List<String>? sentUnits;
  final bool sentBelow;

  /// Whether someone with [role] on a committee it was sent to receives it.
  bool isFor(OrgLevel level, CommitteeRole role) =>
      audience == null ? role == CommitteeRole.secretary : audience![level]?.contains(role) ?? false;

  /// Sent to ordinary members too, not only to secretaries.
  bool get toMembers => audience?.values.any((r) => r.contains(CommitteeRole.member)) ?? false;

  bool get isEdited => version > 1;

  bool get isUrgent => priority == CircularPriority.urgent;
}

/// How well a committee is functioning, from 0 to 1 per part.
class UnitHealth {
  const UnitHealth({this.decisions, this.tasksOnTrack});

  /// Share of meeting decisions that have been carried out.
  final double? decisions;

  /// Share of tasks that are not overdue.
  final double? tasksOnTrack;

  /// 0-100: the average of the parts there is data for.
  int get score {
    final parts = [decisions, tasksOnTrack].whereType<double>().toList();
    if (parts.isEmpty) return 0;
    return (parts.reduce((a, b) => a + b) / parts.length * 100).round();
  }
}

enum IssueStatus {
  received('New'),
  inProgress('In progress'),
  resolved('Resolved');

  const IssueStatus(this.label);

  final String label;

  IssueStatus get next => IssueStatus.values[(index + 1) % IssueStatus.values.length];
}

/// A problem reported by anyone from the "Report an issue" form, sent to
/// the branch for that area.
class PublicIssue {
  PublicIssue({
    required this.id,
    required this.name,
    required this.phone,
    required this.branchId,
    required this.description,
    required this.submittedAt,
    this.status = IssueStatus.received,
  });

  final String id;
  final String name;
  final String phone;
  final String branchId;
  final String description;
  final DateTime submittedAt;
  IssueStatus status;
}
