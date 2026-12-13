import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../backend/backend.dart';
import 'org_models.dart';
import 'org_repository.dart';
import 'org_session.dart';

// The Party Organisation calls that are not part of the everyday load:
// attendance, "can't attend", reports, analysis, complaints, the party
// journey, restricted member details and responsibilities. Each asks the
// server, which checks who may see or change what (see the
// organisation_phase1 and member_private_profile migrations).

/// The server said no, with a reason fit to show.
class OrgApiError implements Exception {
  const OrgApiError(this.message);

  final String message;

  @override
  String toString() => message;
}

SupabaseClient get _db => Backend.db;

Future<T> _call<T>(Future<T> Function() run) async {
  try {
    return await run();
  } on PostgrestException catch (e) {
    debugPrint('OrgApi: ${e.message}');
    if (e.code == 'P0001') throw OrgApiError(e.message);
    throw const OrgApiError('Could not reach the server. Check your connection.');
  } catch (e) {
    if (e is OrgApiError) rethrow;
    debugPrint('OrgApi: $e');
    throw const OrgApiError('Could not reach the server. Check your connection.');
  }
}

String _day(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

int _int(Object? v) => (v as num?)?.toInt() ?? 0;
int? _intOrNull(Object? v) => (v as num?)?.toInt();

// ------------------------------------------------------ "can't attend"

enum CantReason {
  health('health', 'Health'),
  work('work', 'Work'),
  travel('travel', 'Travel'),
  family('family', 'Family'),
  other('other', 'Other');

  const CantReason(this.db, this.label);

  final String db;
  final String label;

  static CantReason? fromDb(String? v) => values.where((r) => r.db == v).firstOrNull;
}

class MeetingReply {
  const MeetingReply({required this.coming, this.reason, this.note = ''});

  final bool coming;
  final CantReason? reason;
  final String note;
}

// --------------------------------------------------------------- roll

enum Presence { present, leave, absent }

class RollEntry {
  RollEntry({
    required this.memberId,
    required this.name,
    required this.branchId,
    required this.reply,
    required this.status,
  });

  final String memberId;
  final String name;
  final String? branchId;
  final MeetingReply? reply;

  /// What was saved, or null when not marked yet.
  final Presence? status;
}

class BranchCount {
  const BranchCount({
    required this.branchId,
    required this.name,
    required this.invited,
    required this.present,
    required this.markedAt,
    required this.markedBy,
  });

  final String branchId;
  final String name;
  final int invited;
  final int present;
  final DateTime? markedAt;
  final String? markedBy;

  bool get marked => markedAt != null;
}

// ------------------------------------------------------------- reports

class ReportMeeting {
  const ReportMeeting({
    required this.id,
    required this.unitId,
    required this.unitName,
    required this.title,
    required this.kind,
    required this.startsAt,
    required this.held,
    required this.invited,
    required this.present,
    required this.attendanceMarked,
    required this.decisions,
  });

  final String id;
  final String unitId;
  final String unitName;
  final String title;
  final MeetingKind kind;
  final DateTime startsAt;
  final bool held;
  final int invited;
  final int present;
  final bool attendanceMarked;
  final int decisions;

  int? get pct => attendanceMarked && invited > 0 ? (100 * present / invited).round() : null;
}

class ReportSummary {
  const ReportSummary({
    required this.meetings,
    required this.held,
    required this.noReport,
    required this.attendancePct,
    required this.silent,
  });

  final List<ReportMeeting> meetings;
  final int held;
  final int noReport;
  final int? attendancePct;

  /// Committees directly below that held no meeting in the period.
  final List<({String unitId, String name})> silent;
}

// ------------------------------------------------------------ analysis

class AnalysisRow {
  const AnalysisRow({
    required this.unitId,
    required this.name,
    required this.level,
    required this.meetings,
    required this.attendancePct,
    required this.noReport,
    required this.lateTasks,
    required this.complaints,
    required this.members,
  });

  final String unitId;
  final String name;
  final OrgLevel level;
  final int meetings;
  final int? attendancePct;
  final int noReport;
  final int lateTasks;
  final int complaints;
  final int members;
}

class AnalysisSummary {
  const AnalysisSummary({
    required this.rows,
    required this.meetings,
    required this.attendancePct,
    required this.noReport,
    required this.lateTasks,
    required this.complaints,
  });

  final List<AnalysisRow> rows;
  final int meetings;
  final int? attendancePct;
  final int noReport;
  final int lateTasks;
  final int complaints;
}

enum AttentionReason {
  noMeeting('no_meeting'),
  lowGeneralBody('low_general_body'),
  lateTasks('late_tasks'),
  noReport('no_report'),
  attendanceMissing('attendance_missing');

  const AttentionReason(this.db);

  final String db;

  static AttentionReason fromDb(String? v) => values.firstWhere((r) => r.db == v, orElse: () => noMeeting);
}

class AttentionItem {
  const AttentionItem({
    required this.unitId,
    required this.name,
    required this.parentName,
    required this.reason,
    required this.value,
  });

  final String unitId;
  final String name;
  final String parentName;
  final AttentionReason reason;

  /// Days without a meeting, % present, number of late tasks or reports.
  final int value;
}

// ----------------------------------------------------------- complaints

enum ComplaintSubject {
  organisation('organisation', 'Organisational matter'),
  work('work', 'Party work'),
  other('other', 'Other');

  const ComplaintSubject(this.db, this.label);

  final String db;
  final String label;

  static ComplaintSubject fromDb(String? v) => values.firstWhere((s) => s.db == v, orElse: () => other);
}

enum ComplaintStatus {
  open('new', 'New'),
  inReview('in_review', 'In review'),
  closed('closed', 'Closed');

  const ComplaintStatus(this.db, this.label);

  final String db;
  final String label;

  static ComplaintStatus fromDb(String? v) => values.firstWhere((s) => s.db == v, orElse: () => open);
}

class Complaint {
  Complaint({
    required this.id,
    required this.memberId,
    required this.districtId,
    required this.branchId,
    required this.subject,
    required this.body,
    required this.status,
    required this.reply,
    required this.repliedAt,
    required this.createdAt,
  });

  final String id;
  final String memberId;
  final String districtId;
  final String? branchId;
  final ComplaintSubject subject;
  final String body;
  ComplaintStatus status;
  String reply;
  DateTime? repliedAt;
  final DateTime createdAt;
}

// ------------------------------------------------------ party journey

enum JourneyKind { membership, position, transfer, status, responsibility, event, taskDone, attendance }

class JourneyEvent {
  const JourneyEvent({
    required this.year,
    required this.date,
    required this.kind,
    required this.title,
    required this.detail,
    this.until,
    this.id,
    this.entered = false,
  });

  final int year;
  final DateTime date;
  final JourneyKind kind;
  final String title;
  final String detail;

  /// When a position or responsibility ended (null while it continues).
  final DateTime? until;

  /// Set for history kept in the record (positions, transfers, entries).
  final String? id;

  /// Added by a secretary from before the app (can be removed).
  final bool entered;
}

class Journey {
  const Journey({
    required this.tasksGiven,
    required this.tasksDone,
    required this.meetingsCalled,
    required this.meetingsPresent,
    required this.events,
    this.canEdit = false,
  });

  final int tasksGiven;
  final int tasksDone;
  final int meetingsCalled;
  final int meetingsPresent;
  final List<JourneyEvent> events;

  /// The viewer is one of the member's secretaries.
  final bool canEdit;

  int? get attendancePct => meetingsCalled == 0 ? null : (100 * meetingsPresent / meetingsCalled).round();
}

// ------------------------------------------------- member's own details

/// Details a member keeps themselves, seen by them and their secretaries.
class MemberDetails {
  const MemberDetails({
    this.email = '',
    this.address = '',
    this.bloodGroup = '',
    this.education = '',
    this.birthDate,
  });

  final String email;
  final String address;
  final String bloodGroup;
  final String education;
  final DateTime? birthDate;
}

// ------------------------------------------------- community totals

/// Community make-up and job-through-the-party for a committee's tree, as
/// counts only. Groups smaller than [minGroup] are combined into
/// [smallGroups]; a job count under [minGroup] is not given.
class CommunityTotals {
  const CommunityTotals({
    required this.members,
    required this.recorded,
    required this.notRecorded,
    required this.groups,
    required this.smallGroups,
    required this.partyJobs,
    required this.partyJobsFew,
    required this.minGroup,
    required this.tooFew,
  });

  final int members;
  final int recorded;
  final int notRecorded;
  final List<({String name, int count})> groups;
  final int smallGroups;
  final int? partyJobs;
  final bool partyJobsFew;
  final int minGroup;
  final bool tooFew;
}

// -------------------------------------------------- restricted details

class MemberPrivate {
  const MemberPrivate({
    this.birthDate,
    this.caste = '',
    this.partyJob,
    this.partyJobPlace = '',
    this.consent = false,
  });

  final DateTime? birthDate;
  final String caste;

  /// null: not recorded.
  final bool? partyJob;
  final String partyJobPlace;
  final bool consent;

  bool get hasRestricted => consent && (caste.isNotEmpty || partyJob != null);
}

// --------------------------------------------------- responsibilities

class Responsibility {
  const Responsibility({
    required this.id,
    required this.memberId,
    required this.unitId,
    required this.title,
    required this.since,
    this.endedOn,
  });

  final String id;
  final String memberId;
  final String unitId;
  final String title;
  final DateTime since;
  final DateTime? endedOn;

  bool get current => endedOn == null;
}

// ================================================================= calls

class OrgApi {
  OrgApi._();

  static DateTime _date(Object? v) {
    final p = (v as String).substring(0, 10).split('-').map(int.parse).toList();
    return DateTime(p[0], p[1], p[2]);
  }

  static DateTime? _timeOrNull(Object? v) => v == null ? null : DateTime.parse(v as String).toLocal();

  // ---------------------------------------------------------- meetings

  /// My own replies to meetings, by meeting id.
  static Future<Map<String, MeetingReply>> myReplies() => _call(() async {
        final me = OrgSession.instance.memberId;
        if (me == null) return <String, MeetingReply>{};
        final rows = await _db
            .from('meeting_responses')
            .select('meeting_id, response, reason, note')
            .eq('member_id', me);
        return {
          for (final r in rows)
            r['meeting_id'] as String: MeetingReply(
              coming: r['response'] == 'coming',
              reason: CantReason.fromDb(r['reason'] as String?),
              note: r['note'] as String? ?? '',
            ),
        };
      });

  static Future<void> reply(String meetingId, MeetingReply reply) => _call(() async {
        await _db.rpc('respond_to_meeting', params: {
          'p_meeting': meetingId,
          'p_response': reply.coming ? 'coming' : 'cant',
          'p_reason': reply.reason?.db ?? '',
          'p_note': reply.note,
        });
      });

  static Future<List<RollEntry>> roll(String meetingId) => _call(() async {
        final rows = await _db.rpc('meeting_roll', params: {'p_meeting': meetingId}) as List;
        return [
          for (final r in rows.cast<Map<String, dynamic>>())
            RollEntry(
              memberId: r['member_id'] as String,
              name: r['full_name'] as String,
              branchId: r['branch_id'] as String?,
              reply: r['response'] == null
                  ? null
                  : MeetingReply(
                      coming: r['response'] == 'coming',
                      reason: CantReason.fromDb(r['reason'] as String?),
                      note: r['note'] as String? ?? '',
                    ),
              status: switch (r['status']) {
                'present' => Presence.present,
                'leave' => Presence.leave,
                'absent' => Presence.absent,
                _ => null,
              },
            ),
        ];
      });

  /// Saves attendance; returns (present, invited) for the whole meeting.
  static Future<({int present, int invited})> saveAttendance(
    String meetingId, {
    String? branchId,
    required List<String> absent,
    required List<String> leave,
  }) =>
      _call(() async {
        final r = await _db.rpc('save_attendance', params: {
          'p_meeting': meetingId,
          'p_branch': branchId,
          'p_absent': absent,
          'p_leave': leave,
        }) as Map<String, dynamic>;
        final result = (present: _int(r['present']), invited: _int(r['invited']));
        OrgRepository.instance.setAttendance(meetingId, result.present, result.invited);
        return result;
      });

  static Future<List<BranchCount>> generalBodyBranches(String meetingId) => _call(() async {
        final rows = await _db.rpc('general_body_branches', params: {'p_meeting': meetingId}) as List;
        return [
          for (final r in rows.cast<Map<String, dynamic>>())
            BranchCount(
              branchId: r['branch_id'] as String,
              name: r['branch_name'] as String,
              invited: _int(r['invited']),
              present: _int(r['present']),
              markedAt: _timeOrNull(r['marked_at']),
              markedBy: r['marked_by_name'] as String?,
            ),
        ];
      });

  // ------------------------------------------------- reports, analysis

  static Future<ReportSummary> reports(String unitId, DateTime from, DateTime to) => _call(() async {
        final r = await _db.rpc('meeting_reports',
            params: {'p_unit': unitId, 'p_from': _day(from), 'p_to': _day(to)}) as Map<String, dynamic>;
        return ReportSummary(
          meetings: [
            for (final m in (r['meetings'] as List).cast<Map<String, dynamic>>())
              ReportMeeting(
                id: m['id'] as String,
                unitId: m['unit_id'] as String,
                unitName: m['unit_name'] as String,
                title: m['title'] as String,
                kind: MeetingKind.fromDb(m['kind'] as String?),
                startsAt: DateTime.parse(m['starts_at'] as String).toLocal(),
                held: m['status'] == 'held',
                invited: _int(m['invited']),
                present: _int(m['present']),
                attendanceMarked: m['attendance_marked'] == true,
                decisions: _int(m['decisions']),
              ),
          ],
          held: _int(r['held']),
          noReport: _int(r['no_report']),
          attendancePct: _intOrNull(r['attendance_pct']),
          silent: [
            for (final s in (r['silent'] as List).cast<Map<String, dynamic>>())
              (unitId: s['unit_id'] as String, name: s['name'] as String),
          ],
        );
      });

  static Future<AnalysisSummary> analysis(String unitId, DateTime from, DateTime to) => _call(() async {
        final r = await _db.rpc('org_analysis',
            params: {'p_unit': unitId, 'p_from': _day(from), 'p_to': _day(to)}) as Map<String, dynamic>;
        return AnalysisSummary(
          rows: [
            for (final x in (r['rows'] as List).cast<Map<String, dynamic>>())
              AnalysisRow(
                unitId: x['id'] as String,
                name: x['name'] as String,
                level: OrgLevel.values.byName(x['level'] as String),
                meetings: _int(x['meetings']),
                attendancePct: _intOrNull(x['attendance_pct']),
                noReport: _int(x['no_report']),
                lateTasks: _int(x['late_tasks']),
                complaints: _int(x['complaints']),
                members: _int(x['members']),
              ),
          ],
          meetings: _int(r['meetings']),
          attendancePct: _intOrNull(r['attendance_pct']),
          noReport: _int(r['no_report']),
          lateTasks: _int(r['late_tasks']),
          complaints: _int(r['complaints']),
        );
      });

  static Future<List<AttentionItem>> attention(String unitId) => _call(() async {
        final rows = await _db.rpc('org_attention', params: {'p_unit': unitId}) as List;
        return [
          for (final x in rows.cast<Map<String, dynamic>>())
            AttentionItem(
              unitId: x['unit_id'] as String,
              name: x['name'] as String,
              parentName: x['parent_name'] as String? ?? '',
              reason: AttentionReason.fromDb(x['reason'] as String?),
              value: _int(x['value']),
            ),
        ];
      });

  // -------------------------------------------------------- complaints

  static Complaint _complaint(Map<String, dynamic> r) => Complaint(
        id: r['id'] as String,
        memberId: r['member_id'] as String,
        districtId: r['district_id'] as String,
        branchId: r['branch_id'] as String?,
        subject: ComplaintSubject.fromDb(r['subject'] as String?),
        body: r['body'] as String,
        status: ComplaintStatus.fromDb(r['status'] as String?),
        reply: r['reply'] as String? ?? '',
        repliedAt: _timeOrNull(r['replied_at']),
        createdAt: DateTime.parse(r['created_at'] as String).toLocal(),
      );

  /// Everything the server lets me read: my own, and (for a district
  /// secretary) every complaint to my district. Newest first.
  static Future<List<Complaint>> complaints() => _call(() async {
        final rows = await _db
            .from('complaints')
            .select('id, member_id, district_id, branch_id, subject, body, status, reply, replied_at, created_at')
            .order('created_at', ascending: false)
            .limit(300);
        return [for (final r in rows) _complaint(r)];
      });

  static Future<void> sendComplaint(ComplaintSubject subject, String body) => _call(() async {
        await _db.rpc('send_complaint', params: {'p_subject': subject.db, 'p_body': body});
      });

  static Future<void> answerComplaint(String id, ComplaintStatus status, String reply) => _call(() async {
        await _db.rpc('answer_complaint', params: {'p_id': id, 'p_status': status.db, 'p_reply': reply});
      });

  /// Names of complainants, for the district secretary (members the app
  /// does not load, such as someone in a far branch).
  static Future<Map<String, String>> memberNames(Iterable<String> ids) => _call(() async {
        final list = ids.toSet().toList();
        if (list.isEmpty) return <String, String>{};
        final rows = await _db.from('members').select('id, full_name').inFilter('id', list);
        return {for (final r in rows) r['id'] as String: r['full_name'] as String};
      });

  // -------------------------------------------------------------- journey

  static Future<Journey> journey(String memberId) => _call(() async {
        final r = await _db.rpc('member_journey', params: {'p_member': memberId}) as Map<String, dynamic>;
        return Journey(
          tasksGiven: _int(r['tasks_given']),
          tasksDone: _int(r['tasks_done']),
          meetingsCalled: _int(r['meetings_called']),
          meetingsPresent: _int(r['meetings_present']),
          canEdit: r['can_edit'] == true,
          events: [
            for (final e in (r['events'] as List).cast<Map<String, dynamic>>())
              JourneyEvent(
                year: _int(e['year']),
                date: _date(e['date']),
                kind: switch (e['kind']) {
                  'membership' => JourneyKind.membership,
                  'position' => JourneyKind.position,
                  'transfer' => JourneyKind.transfer,
                  'status' => JourneyKind.status,
                  'event' => JourneyKind.event,
                  'responsibility' => JourneyKind.responsibility,
                  'task_done' => JourneyKind.taskDone,
                  _ => JourneyKind.attendance,
                },
                title: e['title'] as String? ?? '',
                detail: e['detail'] as String? ?? '',
                until: e['until'] == null ? null : _date(e['until']),
                id: e['id'] as String?,
                entered: e['entered'] == true,
              ),
          ],
        );
      });

  /// History from before the app: a position, responsibility or event,
  /// with the year it started (and ended).
  static Future<void> addHistory(
    String memberId, {
    required String kind,
    required String title,
    String detail = '',
    required int fromYear,
    int? toYear,
  }) =>
      _call(() async {
        await _db.rpc('add_member_history', params: {
          'p_member': memberId,
          'p_kind': kind,
          'p_title': title,
          'p_detail': detail,
          'p_from_year': fromYear,
          'p_to_year': toYear,
        });
      });

  static Future<void> deleteHistory(String id) => _call(() async {
        await _db.rpc('delete_member_history', params: {'p_id': id});
      });

  // ------------------------------------------------ member's own details

  /// Null when the viewer may not see them (not the member, not a secretary).
  static Future<MemberDetails?> memberDetails(String memberId) => _call(() async {
        final r = await _db.rpc('member_details', params: {'p_member': memberId});
        if (r == null) return null;
        final m = r as Map<String, dynamic>;
        return MemberDetails(
          email: m['email'] as String? ?? '',
          address: m['address'] as String? ?? '',
          bloodGroup: m['blood_group'] as String? ?? '',
          education: m['education'] as String? ?? '',
          birthDate: m['birth_date'] == null ? null : DateTime.parse(m['birth_date'] as String),
        );
      });

  static Future<void> updateMyProfile({
    required String occupation,
    required DateTime? birthDate,
    required String email,
    required String address,
    required String bloodGroup,
    required String education,
  }) =>
      _call(() async {
        await _db.rpc('update_my_profile', params: {
          'p_occupation': occupation,
          'p_birth_date': birthDate == null ? null : _day(birthDate),
          'p_email': email,
          'p_address': address,
          'p_blood_group': bloodGroup,
          'p_education': education,
        });
      });

  // ------------------------------------------------- community totals

  static Future<CommunityTotals> communityTotals(String unitId) => _call(() async {
        final r = await _db.rpc('org_community_totals', params: {'p_unit': unitId}) as Map<String, dynamic>;
        return CommunityTotals(
          members: _int(r['members']),
          recorded: _int(r['recorded']),
          notRecorded: _int(r['not_recorded']),
          groups: [
            for (final g in (r['groups'] as List).cast<Map<String, dynamic>>())
              (name: g['name'] as String, count: _int(g['count'])),
          ],
          smallGroups: _int(r['small_groups']),
          partyJobs: _intOrNull(r['party_jobs']),
          partyJobsFew: r['party_jobs_few'] == true,
          minGroup: _int(r['min_group']),
          tooFew: r['too_few'] == true,
        );
      });

  // ------------------------------------------------- restricted details

  /// Birth date for anyone who can see the member; caste and party job only
  /// when the server lets this person read them.
  static Future<MemberPrivate> memberPrivate(String memberId) => _call(() async {
        final results = await Future.wait([
          _db.from('members').select('birth_date').eq('id', memberId).maybeSingle(),
          _db
              .from('member_private')
              .select('caste, party_job, party_job_place, consent')
              .eq('member_id', memberId)
              .maybeSingle(),
        ]);
        final m = results[0];
        final p = results[1];
        return MemberPrivate(
          birthDate: m?['birth_date'] == null ? null : _date(m!['birth_date']),
          caste: p?['caste'] as String? ?? '',
          partyJob: p?['party_job'] as bool?,
          partyJobPlace: p?['party_job_place'] as String? ?? '',
          consent: p?['consent'] == true,
        );
      });

  static Future<void> setMemberPrivate(String memberId, MemberPrivate v) => _call(() async {
        await _db.rpc('set_member_profile', params: {
          'p_member_id': memberId,
          'p_birth_date': v.birthDate == null ? null : _day(v.birthDate!),
          'p_caste': v.caste,
          'p_party_job': v.partyJob,
          'p_party_job_place': v.partyJobPlace,
          'p_consent': v.consent,
        });
      });

  // ---------------------------------------------------- responsibilities

  static Future<List<Responsibility>> responsibilities(String memberId) => _call(() async {
        final rows = await _db
            .from('responsibilities')
            .select('id, member_id, unit_id, title, since, ended_on')
            .eq('member_id', memberId)
            .order('since', ascending: false);
        return [
          for (final r in rows)
            Responsibility(
              id: r['id'] as String,
              memberId: r['member_id'] as String,
              unitId: r['unit_id'] as String,
              title: r['title'] as String,
              since: _date(r['since']),
              endedOn: r['ended_on'] == null ? null : _date(r['ended_on']),
            ),
        ];
      });

  static Future<void> addResponsibility(String memberId, String unitId, String title, DateTime since) =>
      _call(() async {
        final rows = await _db.from('responsibilities').insert({
          'member_id': memberId,
          'unit_id': unitId,
          'title': title.trim(),
          'since': _day(since),
          'created_by': OrgSession.instance.memberId,
        }).select('id');
        if ((rows as List).isEmpty) throw const OrgApiError('You can give responsibilities only in your own area.');
      });

  static Future<void> endResponsibility(String id) => _call(() async {
        final rows = await _db
            .from('responsibilities')
            .update({'ended_on': _day(DateTime.now())})
            .eq('id', id)
            .select('id');
        if ((rows as List).isEmpty) throw const OrgApiError('You can change responsibilities only in your own area.');
      });
}
