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

/// One committee's figures, with everything under it. [own]: only what
/// belongs to the committee asked about, not to one below.
class InsightRow {
  const InsightRow({required this.id, required this.name, required this.level, required this.own, required this.figures});

  final String id;
  final String name;
  final OrgLevel level;
  final bool own;

  /// By the server's names: members, women, u30, called, present...
  final Map<String, int> figures;

  int operator [](String key) => figures[key] ?? 0;
}

class Insights {
  const Insights({required this.rows, required this.marked, required this.complaintsShown});

  final List<InsightRow> rows;

  /// Meetings where attendance was marked.
  final int marked;

  /// Complaints are for the district secretary and the State office.
  final bool complaintsShown;

  /// The rows added up: the committee and everything below it.
  InsightRow get total {
    final sum = <String, int>{};
    for (final r in rows) {
      r.figures.forEach((k, v) => sum[k] = (sum[k] ?? 0) + v);
    }
    return InsightRow(id: '', name: '', level: OrgLevel.state, own: false, figures: sum);
  }
}

/// How often someone came to the meetings they were called to.
class MemberAttendance {
  const MemberAttendance({
    required this.id,
    required this.name,
    required this.called,
    required this.present,
    required this.leave,
  });

  final String id;
  final String name;
  final int called;
  final int present;
  final int leave;

  int? get pct => called == 0 ? null : (100 * present / called).round();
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
    required this.value,
  });

  final String unitId;
  final String name;
  final String parentName;

  /// Days without a meeting, % present, number of late tasks or reports.
  final int value;
}

/// Everything that needs attention for one reason; [items] may be only the
/// first hundred of [count].
class AttentionGroup {
  const AttentionGroup({required this.reason, required this.count, required this.items});

  final AttentionReason reason;
  final int count;
  final List<AttentionItem> items;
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
    this.gender = '',
  });

  final String email;
  final String address;
  final String bloodGroup;
  final String education;
  final DateTime? birthDate;

  /// 'male', 'female', 'other', or empty when not given.
  final String gender;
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
    this.gender,
  });

  /// Null: not read, so left as it is when saving.
  final String? gender;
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

  // ------------------------------------------- secretary's report, tree

  /// The secretary's report of a meeting, or null if none was written
  /// (or you can't read it).
  static Future<MeetingOverview?> meetingOverview(String meetingId) => _call(() async {
        final r = await _db.rpc('meeting_overview', params: {'p_meeting': meetingId});
        if (r == null) return null;
        return MeetingOverview.fromJson(r as Map<String, dynamic>);
      });

  static Future<void> saveMeetingOverview({
    required String meetingId,
    required ReportHealth health,
    required Set<ReportArea> areas,
    required String workDone,
    required String issues,
    required String helpNeeded,
    required String political,
  }) =>
      _call(() async {
        await _db.rpc('save_meeting_overview', params: {
          'p_meeting': meetingId,
          'p_health': health.name,
          'p_areas': [for (final a in areas) a.db],
          'p_work_done': workDone,
          'p_issues': issues,
          'p_help_needed': helpNeeded,
          'p_political': political,
        });
      });

  /// Everything below [unitId], rolled up: totals, each committee directly
  /// below, what needs attention and the latest reports.
  static Future<ReportTree> reportTree(String unitId, DateTime from, DateTime to) => _call(() async {
        final r = await _db.rpc('report_tree',
            params: {'p_unit': unitId, 'p_from': _day(from), 'p_to': _day(to)}) as Map<String, dynamic>;
        return ReportTree.fromJson(r);
      });

  /// [unitId] and each committee directly below: members, attendance, work.
  static Future<Insights> insights(String unitId, DateTime from, DateTime to) => _call(() async {
        final r = await _db.rpc('org_insights',
            params: {'p_unit': unitId, 'p_from': _day(from), 'p_to': _day(to)}) as Map<String, dynamic>;
        return Insights(
          marked: _int(r['marked']),
          complaintsShown: r['complaints_shown'] == true,
          rows: [
            for (final x in (r['rows'] as List).cast<Map<String, dynamic>>())
              () {
                final f = {
                  for (final e in x.entries)
                    if (e.value is num) e.key: (e.value as num).toInt(),
                };
                int n(String k) => f[k] ?? 0;
                f['no_gender'] = n('members') - n('men') - n('women') - n('other_gender');
                f['no_age'] = n('members') - n('age_n');
                f['all_tasks'] = n('open_tasks') + n('done_tasks');
                return InsightRow(
                  id: x['id'] as String,
                  name: x['name'] as String,
                  level: OrgLevel.values.byName(x['level'] as String),
                  own: x['own'] == true,
                  figures: f,
                );
              }(),
          ],
        );
      });

  static Future<List<MemberAttendance>> memberAttendance(String unitId, DateTime from, DateTime to) =>
      _call(() async {
        final rows = await _db.rpc('org_member_attendance',
            params: {'p_unit': unitId, 'p_from': _day(from), 'p_to': _day(to)}) as List;
        return [
          for (final x in rows.cast<Map<String, dynamic>>())
            MemberAttendance(
              id: x['id'] as String,
              name: x['name'] as String,
              called: _int(x['called']),
              present: _int(x['present']),
              leave: _int(x['leave']),
            ),
        ];
      });

  static Future<List<AttentionGroup>> attentionGroups(String unitId) => _call(() async {
        final rows = await _db.rpc('org_attention_groups', params: {'p_unit': unitId}) as List;
        return [
          for (final g in rows.cast<Map<String, dynamic>>())
            AttentionGroup(
              reason: AttentionReason.fromDb(g['reason'] as String?),
              count: _int(g['count']),
              items: [
                for (final x in (g['items'] as List).cast<Map<String, dynamic>>())
                  AttentionItem(
                    unitId: x['unit_id'] as String,
                    name: x['name'] as String,
                    parentName: x['parent_name'] as String? ?? '',
                    value: _int(x['value']),
                  ),
              ],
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
          gender: m['gender'] as String? ?? '',
        );
      });

  static Future<void> updateMyProfile({
    required String occupation,
    required DateTime? birthDate,
    required String email,
    required String address,
    required String bloodGroup,
    required String education,
    required String gender,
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
        await _db.rpc('set_my_gender', params: {'p_gender': gender});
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
        final details = await memberDetails(memberId);
        return MemberPrivate(
          gender: details?.gender,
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
        if (v.gender != null) {
          await _db.rpc('set_member_gender', params: {'p_member': memberId, 'p_gender': v.gender});
        }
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

  /// Current holders of standing responsibilities in one committee or branch.
  static Future<List<Responsibility>> unitResponsibilities(String unitId) => _call(() async {
        final rows = await _db
            .from('responsibilities')
            .select('id, member_id, unit_id, title, since, ended_on')
            .eq('unit_id', unitId)
            .isFilter('ended_on', null)
            .order('title');
        return [
          for (final r in rows)
            Responsibility(
              id: r['id'] as String,
              memberId: r['member_id'] as String,
              unitId: r['unit_id'] as String,
              title: r['title'] as String,
              since: _date(r['since']),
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

// ----------------------------------------------- secretary's report, tree

int _rtInt(Object? v) => (v as num?)?.toInt() ?? 0;
DateTime _rtTime(Object? v) => DateTime.parse(v as String).toLocal();
List<String> _rtStrings(Object? v) => [for (final x in (v as List? ?? const [])) x as String];

/// How things are going in a committee, as its secretary sees it.
enum ReportHealth {
  good('Going well'),
  watch('Needs attention'),
  serious('Serious');

  const ReportHealth(this.label);

  final String label;

  static ReportHealth? fromDb(Object? v) => switch (v) {
        'good' => ReportHealth.good,
        'watch' => ReportHealth.watch,
        'serious' => ReportHealth.serious,
        _ => null,
      };
}

/// What a report is about, so the committees above can see patterns.
enum ReportArea {
  organisation('organisation', 'Organisation'),
  members('members', 'Members & levy'),
  public('public', 'Public issues'),
  elections('elections', 'Elections & voters'),
  massOrgs('mass_orgs', 'Mass organisations'),
  funds('funds', 'Fund collection'),
  discipline('discipline', 'Discipline'),
  other('other', 'Other');

  const ReportArea(this.db, this.label);

  final String db;
  final String label;

  static ReportArea? fromDb(String v) => values.where((a) => a.db == v).firstOrNull;
}

Set<ReportArea> _rtAreas(Object? v) => {
      for (final s in _rtStrings(v))
        if (ReportArea.fromDb(s) case final a?) a,
    };

/// A secretary's report on one meeting.
class MeetingOverview {
  const MeetingOverview({
    required this.meetingId,
    required this.unitId,
    required this.unitName,
    required this.health,
    required this.areas,
    required this.workDone,
    required this.issues,
    required this.helpNeeded,
    required this.political,
    required this.writtenBy,
    required this.updatedAt,
    required this.title,
    required this.startsAt,
    required this.generalBody,
    required this.invited,
    required this.present,
    required this.attendanceMarked,
    required this.decisions,
  });

  factory MeetingOverview.fromJson(Map<String, dynamic> r) => MeetingOverview(
        meetingId: r['meeting_id'] as String,
        unitId: r['unit_id'] as String,
        unitName: r['unit_name'] as String? ?? '',
        health: ReportHealth.fromDb(r['health']) ?? ReportHealth.good,
        areas: _rtAreas(r['areas']),
        workDone: r['work_done'] as String? ?? '',
        issues: r['issues'] as String? ?? '',
        helpNeeded: r['help_needed'] as String? ?? '',
        political: r['political'] as String? ?? '',
        writtenBy: r['written_by'] as String?,
        updatedAt: _rtTime(r['updated_at']),
        title: r['title'] as String? ?? '',
        startsAt: _rtTime(r['starts_at']),
        generalBody: r['kind'] == 'general_body',
        invited: _rtInt(r['invited']),
        present: _rtInt(r['present']),
        attendanceMarked: r['attendance_marked'] == true,
        decisions: _rtInt(r['decisions']),
      );

  final String meetingId;
  final String unitId;
  final String unitName;
  final ReportHealth health;
  final Set<ReportArea> areas;
  final String workDone;
  final String issues;
  final String helpNeeded;
  final String political;
  final String? writtenBy;
  final DateTime updatedAt;
  final String title;
  final DateTime startsAt;
  final bool generalBody;
  final int invited;
  final int present;
  final bool attendanceMarked;
  final int decisions;

  int? get attendancePct => attendanceMarked && invited > 0 ? (100 * present / invited).round() : null;
}

/// A report as it shows in a list.
class TreeReport {
  const TreeReport({
    required this.meetingId,
    required this.unitId,
    required this.unitName,
    required this.level,
    required this.parentName,
    required this.health,
    required this.startsAt,
    required this.helpNeeded,
    required this.issues,
    required this.workDone,
    required this.areas,
  });

  factory TreeReport.fromJson(Map<String, dynamic> r, {String unitId = '', String unitName = '', OrgLevel? level}) =>
      TreeReport(
        meetingId: r['meeting_id'] as String,
        unitId: r['unit_id'] as String? ?? unitId,
        unitName: r['unit_name'] as String? ?? unitName,
        level: OrgLevel.values.asNameMap()[r['level']] ?? level ?? OrgLevel.branch,
        parentName: r['parent_name'] as String?,
        health: ReportHealth.fromDb(r['health']) ?? ReportHealth.good,
        startsAt: _rtTime(r['starts_at']),
        helpNeeded: r['help_needed'] as String? ?? '',
        issues: r['issues'] as String? ?? '',
        workDone: r['work_done'] as String? ?? '',
        areas: _rtAreas(r['areas']),
      );

  final String meetingId;
  final String unitId;
  final String unitName;
  final OrgLevel level;
  final String? parentName;
  final ReportHealth health;
  final DateTime startsAt;
  final String helpNeeded;
  final String issues;
  final String workDone;
  final Set<ReportArea> areas;
}

/// Health counts over a set of committees.
class HealthCounts {
  const HealthCounts({
    required this.units,
    required this.reported,
    required this.good,
    required this.watch,
    required this.serious,
    required this.help,
    required this.held,
    required this.attendancePct,
  });

  factory HealthCounts.fromJson(Map<String, dynamic> r) => HealthCounts(
        units: _rtInt(r['units']),
        reported: _rtInt(r['reported']),
        good: _rtInt(r['good']),
        watch: _rtInt(r['watch']),
        serious: _rtInt(r['serious']),
        help: _rtInt(r['help']),
        held: _rtInt(r['held']),
        attendancePct: (r['attendance_pct'] as num?)?.toInt(),
      );

  final int units;
  final int reported;
  final int good;
  final int watch;
  final int serious;
  final int help;
  final int held;
  final int? attendancePct;

  int get silent => (units - reported).clamp(0, units);
}

/// A committee directly below, with its own latest report and everything
/// under it rolled up.
class TreeChild {
  const TreeChild({
    required this.unitId,
    required this.name,
    required this.level,
    required this.counts,
    required this.own,
  });

  final String unitId;
  final String name;
  final OrgLevel level;

  /// Over the committee itself and everything below it.
  final HealthCounts counts;

  /// The committee's own latest report in the period.
  final TreeReport? own;

  bool get hasBelow => counts.units > 1;
}

class ReportTree {
  const ReportTree({
    required this.counts,
    required this.areas,
    required this.children,
    required this.attention,
    required this.recent,
  });

  factory ReportTree.fromJson(Map<String, dynamic> r) => ReportTree(
        counts: HealthCounts.fromJson(r),
        areas: [
          for (final a in (r['areas'] as List).cast<Map<String, dynamic>>())
            if (ReportArea.fromDb(a['area'] as String) case final area?) (area: area, count: _rtInt(a['count'])),
        ],
        children: [
          for (final c in (r['children'] as List).cast<Map<String, dynamic>>())
            TreeChild(
              unitId: c['id'] as String,
              name: c['name'] as String,
              level: OrgLevel.values.asNameMap()[c['level']] ?? OrgLevel.branch,
              counts: HealthCounts.fromJson(c),
              own: c['own'] == null
                  ? null
                  : TreeReport.fromJson(c['own'] as Map<String, dynamic>,
                      unitId: c['id'] as String,
                      unitName: c['name'] as String,
                      level: OrgLevel.values.asNameMap()[c['level']]),
            ),
        ],
        attention: [
          for (final x in (r['attention'] as List).cast<Map<String, dynamic>>()) TreeReport.fromJson(x),
        ],
        recent: [
          for (final x in (r['recent'] as List).cast<Map<String, dynamic>>()) TreeReport.fromJson(x),
        ],
      );

  /// Totals over everything below.
  final HealthCounts counts;
  final List<({ReportArea area, int count})> areas;
  final List<TreeChild> children;

  /// Serious, or asking for help: newest first.
  final List<TreeReport> attention;
  final List<TreeReport> recent;
}
