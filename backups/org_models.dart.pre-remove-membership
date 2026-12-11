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

  bool get isActive => status == MemberStatus.active;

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
  })  : present = present ?? <String>{},
        agendaNotes = agendaNotes ?? <String>[];

  final String id;
  final String unitId;
  final String title;
  final DateTime startsAt;
  final String venue;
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
  open('Open'),
  inProgress('In progress'),
  done('Done');

  const ActionStatus(this.label);

  final String label;

  ActionStatus get next =>
      ActionStatus.values[(index + 1) % ActionStatus.values.length];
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
  });

  final String id;
  final String unitId;
  final String title;
  final String assigneeId;
  final DateTime due;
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

enum ResponseStatus {
  pending('Pending'),
  acknowledged('Acknowledged'),
  actedOn('Acted on');

  const ResponseStatus(this.label);

  final String label;
}

class CircularResponse {
  const CircularResponse({required this.status, this.at, this.note = '', this.readAt});

  final ResponseStatus status;
  final DateTime? at;
  final String note;

  /// When the committee's secretary first opened it.
  final DateTime? readAt;

  bool get isRead => readAt != null || status != ResponseStatus.pending;

  /// Its secretary has opened it (or replied, on older circulars).
  bool get isSeen => readAt != null || status != ResponseStatus.pending;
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
class CircularDraft {
  const CircularDraft({
    required this.id,
    this.title = '',
    this.body = '',
    this.category = CircularCategory.directive,
    this.urgent = false,
    this.dueBy,
    this.levels = const [OrgLevel.district, OrgLevel.area, OrgLevel.local, OrgLevel.branch],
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
  final List<OrgLevel> levels;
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

enum CircularEventKind { issued, edited, read, acknowledged, actedOn, reopened }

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
    Map<String, CircularResponse>? responses,
  }) : responses = responses ??
            {
              for (final t in targetIds)
                t: const CircularResponse(status: ResponseStatus.pending),
            };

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

  bool get isEdited => version > 1;
  final Map<String, CircularResponse> responses;

  bool get isUrgent => priority == CircularPriority.urgent;

  CircularResponse responseOf(String unitId) =>
      responses[unitId] ?? const CircularResponse(status: ResponseStatus.pending);

  int count(ResponseStatus status) =>
      targetIds.where((t) => responseOf(t).status == status).length;

  int get respondedCount => targetIds.length - count(ResponseStatus.pending);

  bool get isOverdue =>
      daysFromToday(dueBy) < 0 && respondedCount < targetIds.length;
}

/// How well a committee is functioning, from 0 to 1 per part.
class UnitHealth {
  const UnitHealth({this.decisions, this.replies, this.tasksOnTrack});

  /// Share of meeting decisions that have been carried out.
  final double? decisions;

  /// Share of received circulars that have been answered.
  final double? replies;

  /// Share of tasks that are not overdue.
  final double? tasksOnTrack;

  /// 0-100: the average of the parts there is data for.
  int get score {
    final parts = [decisions, replies, tasksOnTrack].whereType<double>().toList();
    if (parts.isEmpty) return 0;
    return (parts.reduce((a, b) => a + b) / parts.length * 100).round();
  }
}

enum ApplicationKind {
  join('New membership'),
  renew('Renewal');

  const ApplicationKind(this.label);

  final String label;
}

enum ApplicationStatus {
  pending('Waiting for review'),
  approved('Approved'),
  declined('Not approved');

  const ApplicationStatus(this.label);

  final String label;
}

/// Someone asking to join the party, or a member renewing, through a branch.
class MembershipApplication {
  MembershipApplication({
    required this.id,
    required this.kind,
    required this.name,
    required this.age,
    required this.phone,
    required this.occupation,
    required this.locality,
    required this.branchId,
    required this.submittedAt,
    this.recommendedBy = '',
    this.membershipNumber = '',
    this.status = ApplicationStatus.pending,
    this.decisionNote = '',
  });

  final String id;
  final ApplicationKind kind;
  final String name;
  final int age;
  final String phone;
  final String occupation;
  final String locality;

  /// The branch the application goes to.
  final String branchId;
  final DateTime submittedAt;

  /// Party members recommending a new applicant.
  final String recommendedBy;

  /// For renewals: the existing membership number.
  final String membershipNumber;
  ApplicationStatus status;
  String decisionNote;

  bool get isPending => status == ApplicationStatus.pending;
}


/// Someone who offered to volunteer from the public "Get involved" page.
class VolunteerSignup {
  VolunteerSignup({
    required this.id,
    required this.name,
    required this.phone,
    required this.age,
    required this.branchId,
    required this.skills,
    required this.availability,
    required this.submittedAt,
    this.note = '',
  });

  final String id;
  final String name;
  final String phone;
  final int age;
  final String branchId;
  final List<String> skills;
  final String availability;
  final DateTime submittedAt;
  final String note;

  /// Set when the branch secretary has called the volunteer back.
  bool contacted = false;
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
