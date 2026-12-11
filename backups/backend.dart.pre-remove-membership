import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart' hide Text;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../app_features.dart';
import '../chat/chat_service.dart';
import '../geography/geo_repository.dart';
import '../home/public_content.dart';
import '../organisation/data/org_models.dart';
import '../organisation/data/org_repository.dart';
import '../organisation/data/org_session.dart';
import '../organisation/widgets/top_toast.dart';
import 'logging_client.dart';

/// What happened when someone tried to log in.
enum SignInResult { ok, notRegistered }

/// The app's connection to the party's Supabase project.
///
/// Reading: everything the signed-in person may see is loaded into
/// [OrgRepository] after login (Row Level Security in the database decides
/// what that is). Visitors only get the list of committees and branches.
///
/// Writing: the repository updates the screen at once and hands the change
/// to [write], which saves it in the background. If the server refuses or
/// cannot be reached, the person sees a message and the app reloads what
/// is really saved.
class Backend {
  Backend._();

  static const String url = 'https://wahhcokdvvqsshifqail.supabase.co';

  /// Publishable key: meant to be in the app. It gives no rights by itself;
  /// the database policies decide what each user can read and change.
  /// Never put the secret or service_role key in the app.
  static const String publishableKey = 'sb_publishable_BFAxF8uwPvAcM_TbqGwwsQ_1t5uEXvL';

  /// Lets background saves show a message on whatever screen is open.
  static final GlobalKey<ScaffoldMessengerState> messengerKey =
      GlobalKey<ScaffoldMessengerState>();

  static SupabaseClient get db => Supabase.instance.client;

  static const Uuid _uuid = Uuid();

  /// A new id for a row, made on the phone so the screen can use it at once.
  static String newId() => _uuid.v4();

  static Future<void> init() async {
    await Supabase.initialize(
      url: url,
      publishableKey: publishableKey,
      // Debug builds log every request and response (secrets redacted);
      // release builds use the normal client and log nothing.
      httpClient: kDebugMode ? LoggingClient() : null,
    );
    db.auth.onAuthStateChange.listen((state) {
      // The session ended on its own (expired or revoked): back to visitor.
      if (state.event == AuthChangeEvent.signedOut && !OrgSession.instance.isGuest) {
        ChatService.instance.stop();
        unawaited(_stopWatchingCirculars());
        OrgRepository.instance.clearPrivateData();
        GeoRepository.instance.clear();
        OrgSession.instance.signOut();
      }
    });
  }

  static bool get hasSession => db.auth.currentSession != null;

  // ------------------------------------------------------------------ login

  static String _e164(String tenDigits) => '+91$tenDigits';

  /// Sends the login code by SMS. Test numbers set in Supabase get no SMS;
  /// their code is fixed there (123456 for now).
  static Future<void> sendCode(String tenDigits) =>
      db.auth.signInWithOtp(phone: _e164(tenDigits));

  /// Checks the code, then loads the person's party record and data.
  static Future<SignInResult> verifyCode(String tenDigits, String code) async {
    await db.auth.verifyOTP(type: OtpType.sms, phone: _e164(tenDigits), token: code);
    final result = await restoreSession();
    if (result == SignInResult.notRegistered) await signOut();
    return result;
  }

  /// Turns a login error into a sentence for the person. Supabase error
  /// codes: https://supabase.com/docs/guides/auth/debugging/error-codes
  static String loginErrorText(Object error) {
    if (error is AuthRetryableFetchException) {
      return 'No internet connection. Check your connection and try again.';
    }
    if (error is! AuthException) {
      return 'No internet connection. Check your connection and try again.';
    }
    switch (error.code) {
      case 'otp_expired':
      case 'invalid_credentials':
        return 'That code is not right. Try again.';
      case 'phone_provider_disabled':
      case 'sms_provider_disabled':
        return 'Phone login is not switched on yet. Please try again later.';
      case 'over_sms_send_rate_limit':
      case 'over_request_rate_limit':
        return 'Too many tries. Wait a minute and try again.';
      case 'sms_send_failed':
        return 'Could not send a code to this number. Check the number and try again.';
    }
    final text = error.message.toLowerCase();
    if (text.contains('expired') || text.contains('invalid')) {
      return 'That code is not right. Try again.';
    }
    if (text.contains('rate') || text.contains('too many') || text.contains('seconds')) {
      return 'Too many tries. Wait a minute and try again.';
    }
    return 'Could not send a code to this number. Check the number and try again.';
  }

  /// With a saved login: loads the person's data and sets who they are.
  static Future<SignInResult> restoreSession() async {
    final uid = db.auth.currentUser?.id;
    if (uid == null) return SignInResult.notRegistered;
    final me = await db
        .from('members')
        .select('id, home_branch_id')
        .eq('user_id', uid)
        .maybeSingle();
    if (me == null) return SignInResult.notRegistered;
    await _loadEverything();
    var result = _startSession(me['id'] as String, me['home_branch_id'] as String?);
    // No committee position, but looks after booths and wards (geo_admins).
    if (result == SignInResult.notRegistered && await _hasGeoRole(me['id'] as String)) {
      OrgSession.instance.signIn(SessionRole.dataAdmin, OrgRepository.instance.root.id, me['id'] as String);
      result = SignInResult.ok;
    }
    // Booths and wards load in the background for anyone with a role there.
    if (result == SignInResult.ok) unawaited(_loadGeography());
    // Chats load in the background; the app opens without waiting for them.
    if (result == SignInResult.ok && AppFeatures.chat) unawaited(ChatService.instance.start());
    // A secretary also sees their committee's hidden news and programmes.
    if (result == SignInResult.ok) unawaited(PublicContent.instance.load());
    if (result == SignInResult.ok) _watchCirculars();
    return result;
  }

  /// Picks how the app opens for this person from the positions they hold:
  /// a secretary runs their highest committee; someone on a committee above
  /// branch level sees that committee; everyone else sees their branch.
  static SignInResult _startSession(String memberId, String? homeBranchId) {
    final repo = OrgRepository.instance;
    final session = OrgSession.instance;
    final seats = repo.seatsOf(memberId); // highest level first
    final secretary = seats.where((s) => s.role == CommitteeRole.secretary).firstOrNull;
    if (secretary != null) {
      session.signIn(SessionRole.secretary, secretary.unit.id, memberId);
      return SignInResult.ok;
    }
    final committee = seats.where((s) => s.unit.level != OrgLevel.branch).firstOrNull;
    if (committee != null) {
      session.signIn(SessionRole.committeeMember, committee.unit.id, memberId);
      return SignInResult.ok;
    }
    final branch =
        seats.where((s) => s.unit.level == OrgLevel.branch).firstOrNull?.unit.id ?? homeBranchId;
    if (branch == null || !repo.hasUnit(branch)) return SignInResult.notRegistered;
    session.signIn(SessionRole.branchMember, branch, memberId);
    return SignInResult.ok;
  }

  static Future<bool> _hasGeoRole(String memberId) async {
    try {
      return await GeoRepository.instance.hasRole(memberId);
    } catch (_) {
      return false;
    }
  }

  static Future<void> _loadGeography() async {
    try {
      await GeoRepository.instance.load();
    } catch (_) {
      // The Booths & wards page offers to try again.
    }
  }

  static Future<void> signOut() async {
    await ChatService.instance.stop();
    await _stopWatchingCirculars();
    circularDrafts.value = const [];
    try {
      await db.auth.signOut();
    } catch (_) {
      // Offline: the saved login is still cleared on this phone.
    }
    OrgRepository.instance.clearPrivateData();
    GeoRepository.instance.clear();
    OrgSession.instance.signOut();
    unawaited(PublicContent.instance.load());
  }

  // ---------------------------------------------------------------- reading

  static const String _circularColumns = 'id, from_unit_id, parent_id, subject, body, urgent, issued_at, due_by, '
      'ref_no, category, version, updated_at, created_by, attachments, is_sample';
  static const String _targetColumns = 'circular_id, unit_id, status, note, responded_at, read_at';

  static const String _unitColumns = 'id, parent_id, level, name, place, reported_membership, '
      'office_name, office_address, office_phone, office_email, office_website';

  /// Visitors: just the committees and branches (for the branch pickers).
  static Future<void> loadPublic() async {
    final units = await _all('units', _unitColumns);
    OrgRepository.instance.replaceAll(units: _units(units, const []));
  }

  /// Loads again from the server, keeping who is signed in.
  static Future<void> refresh() async {
    unawaited(PublicContent.instance.load());
    if (OrgSession.instance.isGuest) {
      await loadPublic();
    } else {
      await _loadEverything();
    }
  }

  static Future<void> _loadEverything() async {
    final results = await Future.wait([
      _all('units', _unitColumns),
      _all('seats', 'id, unit_id, member_id, role'),
      _all('members',
          'id, full_name, phone, occupation, member_since, home_branch_id, membership_number, status, status_note'),
      _all('meetings',
          'id, unit_id, title, starts_at, venue, agenda, agenda_notes, summary, status'),
      _all('action_items', 'id, unit_id, meeting_id, agenda_index, title, assignee_id, due, status'),
      _all('circulars',
          _circularColumns),
      _all('circular_targets', _targetColumns, order: const ['circular_id', 'unit_id']),
      _all('membership_applications',
          'id, kind, full_name, age, phone, occupation, locality, branch_id, recommended_by, '
              'membership_number, status, decision_note, submitted_at'),
      _all('volunteer_signups',
          'id, full_name, phone, age, branch_id, skills, availability, note, contacted, submitted_at'),
      _all('public_issues', 'id, full_name, phone, branch_id, description, status, submitted_at'),
    ]);
    final [
      units,
      seats,
      members,
      meetings,
      actions,
      circulars,
      targets,
      applications,
      volunteers,
      issues,
    ] = results;
    OrgRepository.instance.replaceAll(
      units: _units(units, seats),
      members: {for (final r in members) r['id'] as String: _member(r)},
      meetings: [for (final r in meetings) _meeting(r)],
      actions: [for (final r in actions) _action(r)],
      circulars: _circulars(circulars, targets),
      applications: [for (final r in applications) _application(r)],
      volunteers: [for (final r in volunteers) _volunteer(r)],
      issues: [for (final r in issues) _issue(r)],
    );
  }

  /// Every row of a table the user may see, 1000 at a time (the API's
  /// page size).
  static Future<List<Map<String, dynamic>>> _all(
    String table,
    String columns, {
    List<String> order = const ['id'],
  }) async {
    const page = 1000;
    final rows = <Map<String, dynamic>>[];
    for (var from = 0;; from += page) {
      var query = db.from(table).select(columns).order(order.first, ascending: true);
      for (final column in order.skip(1)) {
        query = query.order(column, ascending: true);
      }
      final batch = await query.range(from, from + page - 1);
      rows.addAll(batch);
      if (batch.length < page) return rows;
    }
  }

  // ------------------------------------------------------- rows -> models

  static DateTime _time(Object? value) => DateTime.parse(value as String).toLocal();

  /// '2026-12-05' -> midnight on that day, phone time.
  static DateTime _date(Object? value) {
    final p = (value as String).split('-').map(int.parse).toList();
    return DateTime(p[0], p[1], p[2]);
  }

  static String _dateText(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  static List<String> _texts(Object? value) =>
      [for (final v in (value as List? ?? const [])) v as String];

  static List<OrgUnit> _units(
    List<Map<String, dynamic>> rows,
    List<Map<String, dynamic>> seatRows,
  ) {
    final seats = <String, List<Seat>>{};
    for (final s in seatRows) {
      seats.putIfAbsent(s['unit_id'] as String, () => []).add(
            Seat(s['member_id'] as String, CommitteeRole.values.byName(s['role'] as String)),
          );
    }
    for (final list in seats.values) {
      list.sort((a, b) => a.role.index.compareTo(b.role.index));
    }
    return [
      for (final r in rows)
        OrgUnit(
          id: r['id'] as String,
          name: r['name'] as String,
          level: OrgLevel.values.byName(r['level'] as String),
          place: r['place'] as String,
          parentId: r['parent_id'] as String?,
          seats: seats[r['id']] ?? <Seat>[],
          reportedMembership: (r['reported_membership'] as num?)?.toInt() ?? 0,
          office: UnitOffice(
            name: r['office_name'] as String? ?? '',
            address: r['office_address'] as String? ?? '',
            phone: r['office_phone'] as String? ?? '',
            email: r['office_email'] as String? ?? '',
            website: r['office_website'] as String? ?? '',
          ),
        ),
    ];
  }

  static Member _member(Map<String, dynamic> r) {
    final phone = r['phone'] as String? ?? '';
    return Member(
      id: r['id'] as String,
      name: r['full_name'] as String,
      occupation: r['occupation'] as String? ?? '',
      memberSince: (r['member_since'] as num?)?.toInt() ?? 0,
      phoneSuffix: phone.length >= 2 ? phone.substring(phone.length - 2) : '••',
      phone: phone,
      status: MemberStatus.values.asNameMap()[r['status'] as String? ?? 'active'] ?? MemberStatus.active,
      statusNote: r['status_note'] as String? ?? '',
      homeBranchId: r['home_branch_id'] as String?,
      membershipNumber: r['membership_number'] as String? ?? '',
    );
  }

  static Meeting _meeting(Map<String, dynamic> r) => Meeting(
        id: r['id'] as String,
        unitId: r['unit_id'] as String,
        title: r['title'] as String,
        startsAt: _time(r['starts_at']),
        venue: r['venue'] as String? ?? '',
        agenda: _texts(r['agenda']),
        status: MeetingStatus.values.byName(r['status'] as String),
        minutes: r['summary'] as String? ?? '',
        agendaNotes: _texts(r['agenda_notes']),
      );

  static ActionStatus _actionStatus(String s) => switch (s) {
        'in_progress' => ActionStatus.inProgress,
        'done' => ActionStatus.done,
        _ => ActionStatus.open,
      };

  static String _actionStatusText(ActionStatus s) => switch (s) {
        ActionStatus.open => 'open',
        ActionStatus.inProgress => 'in_progress',
        ActionStatus.done => 'done',
      };

  static ActionItem _action(Map<String, dynamic> r) => ActionItem(
        id: r['id'] as String,
        unitId: r['unit_id'] as String,
        title: r['title'] as String,
        assigneeId: r['assignee_id'] as String? ?? '',
        due: _date(r['due']),
        status: _actionStatus(r['status'] as String),
        meetingId: r['meeting_id'] as String?,
        agendaIndex: (r['agenda_index'] as num?)?.toInt(),
      );

  static ResponseStatus _replyStatus(String s) => switch (s) {
        'acknowledged' => ResponseStatus.acknowledged,
        'acted_on' => ResponseStatus.actedOn,
        _ => ResponseStatus.pending,
      };

  static String _replyStatusText(ResponseStatus s) => switch (s) {
        ResponseStatus.pending => 'pending',
        ResponseStatus.acknowledged => 'acknowledged',
        ResponseStatus.actedOn => 'acted_on',
      };

  static List<Circular> _circulars(
    List<Map<String, dynamic>> rows,
    List<Map<String, dynamic>> targetRows,
  ) {
    final targets = <String, List<Map<String, dynamic>>>{};
    for (final t in targetRows) {
      targets.putIfAbsent(t['circular_id'] as String, () => []).add(t);
    }
    return [
      for (final r in rows)
        () {
          final issued = _time(r['issued_at']);
          final own = targets[r['id']] ?? const <Map<String, dynamic>>[];
          return Circular(
            id: r['id'] as String,
            fromUnitId: r['from_unit_id'] as String,
            title: r['subject'] as String,
            body: r['body'] as String,
            issuedAt: issued,
            dueBy: r['due_by'] == null
                ? issued.add(const Duration(days: 7))
                : _date(r['due_by']),
            targetIds: [for (final t in own) t['unit_id'] as String],
            priority: r['urgent'] == true ? CircularPriority.urgent : CircularPriority.normal,
            forwardedFromId: r['parent_id'] as String?,
            refNo: r['ref_no'] as String? ?? '',
            category: CircularCategory.fromDb(r['category'] as String?),
            version: (r['version'] as num?)?.toInt() ?? 1,
            updatedAt: r['updated_at'] == null ? null : _time(r['updated_at']),
            createdBy: r['created_by'] as String?,
            attachments: CircularAttachment.listFrom(r['attachments']),
            isSample: r['is_sample'] == true,
            responses: {
              for (final t in own)
                t['unit_id'] as String: CircularResponse(
                  status: _replyStatus(t['status'] as String),
                  at: t['responded_at'] == null ? null : _time(t['responded_at']),
                  note: t['note'] as String? ?? '',
                  readAt: t['read_at'] == null ? null : _time(t['read_at']),
                ),
            },
          );
        }(),
    ];
  }

  static MembershipApplication _application(Map<String, dynamic> r) => MembershipApplication(
        id: r['id'] as String,
        kind: ApplicationKind.values.byName(r['kind'] as String),
        name: r['full_name'] as String,
        age: (r['age'] as num).toInt(),
        phone: r['phone'] as String,
        occupation: r['occupation'] as String? ?? '',
        locality: r['locality'] as String? ?? '',
        branchId: r['branch_id'] as String,
        submittedAt: _time(r['submitted_at']),
        recommendedBy: r['recommended_by'] as String? ?? '',
        membershipNumber: r['membership_number'] as String? ?? '',
        status: ApplicationStatus.values.byName(r['status'] as String),
        decisionNote: r['decision_note'] as String? ?? '',
      );

  static VolunteerSignup _volunteer(Map<String, dynamic> r) => VolunteerSignup(
        id: r['id'] as String,
        name: r['full_name'] as String,
        phone: r['phone'] as String,
        age: (r['age'] as num).toInt(),
        branchId: r['branch_id'] as String,
        skills: List.unmodifiable(_texts(r['skills'])),
        availability: r['availability'] as String? ?? '',
        submittedAt: _time(r['submitted_at']),
        note: r['note'] as String? ?? '',
      )..contacted = r['contacted'] == true;

  static IssueStatus _issueStatus(String s) => switch (s) {
        'in_progress' => IssueStatus.inProgress,
        'resolved' => IssueStatus.resolved,
        _ => IssueStatus.received,
      };

  static String _issueStatusText(IssueStatus s) => switch (s) {
        IssueStatus.received => 'new',
        IssueStatus.inProgress => 'in_progress',
        IssueStatus.resolved => 'resolved',
      };

  static PublicIssue _issue(Map<String, dynamic> r) => PublicIssue(
        id: r['id'] as String,
        name: r['full_name'] as String,
        phone: r['phone'] as String,
        branchId: r['branch_id'] as String,
        description: r['description'] as String,
        submittedAt: _time(r['submitted_at']),
        status: _issueStatus(r['status'] as String),
      );

  // --------------------------------------------------------- member records

  /// Runs one of the member-management functions on the server (they check
  /// the caller's area there), then loads everything again. Throws a
  /// [MemberActionError] with the server's reason when it is refused.
  static Future<T?> _memberAction<T>(String function, Map<String, dynamic> params) async {
    try {
      final result = await db.rpc(function, params: params);
      await _loadEverything();
      return result as T?;
    } on PostgrestException catch (e) {
      throw MemberActionError(e.code == 'P0001' ? e.message : 'Could not save. Please try again.');
    } catch (_) {
      throw const MemberActionError('Could not save. Check your connection and try again.');
    }
  }

  static Future<String?> addMember({
    required String name,
    required String phone,
    required String branchId,
    String occupation = '',
    int? memberSince,
    String membershipNumber = '',
  }) =>
      _memberAction<String>('add_member', {
        'p_full_name': name,
        'p_phone': phone,
        'p_branch_id': branchId,
        'p_occupation': occupation,
        'p_member_since': memberSince,
        'p_membership_number': membershipNumber,
      });

  static Future<void> updateMember({
    required String memberId,
    required String name,
    required String phone,
    String occupation = '',
    int? memberSince,
    String membershipNumber = '',
  }) =>
      _memberAction<void>('update_member', {
        'p_member_id': memberId,
        'p_full_name': name,
        'p_phone': phone,
        'p_occupation': occupation,
        'p_member_since': memberSince,
        'p_membership_number': membershipNumber,
      });

  static Future<void> transferMember(String memberId, String toBranchId) =>
      _memberAction<void>('transfer_member', {'p_member_id': memberId, 'p_to_branch_id': toBranchId});

  static Future<void> setMemberStatus(String memberId, MemberStatus status, String note) =>
      _memberAction<void>(
          'set_member_status', {'p_member_id': memberId, 'p_status': status.name, 'p_note': note});

  static Future<void> setSeat(String unitId, String memberId, CommitteeRole role) =>
      _memberAction<void>('set_seat', {'p_unit_id': unitId, 'p_member_id': memberId, 'p_role': role.name});

  static Future<void> removeSeat(String unitId, String memberId) =>
      _memberAction<void>('remove_seat', {'p_unit_id': unitId, 'p_member_id': memberId});

  // ---------------------------------------------------------------- circulars

  static Future<String?> issueCircular({
    required String title,
    required String body,
    required CircularCategory category,
    required bool urgent,
    required DateTime dueBy,
    required List<OrgLevel> levels,
    List<CircularAttachment> attachments = const [],
    String? draftId,
  }) async {
    final id = await _memberAction<String>('issue_circular', {
      'p_subject': title,
      'p_body': body,
      'p_category': category.name,
      'p_urgent': urgent,
      'p_due_by': _dateText(dueBy),
      'p_levels': [for (final l in levels) l.name],
      'p_attachments': [for (final a in attachments) a.toJson()],
      'p_draft_id': (draftId == null || draftId.isEmpty) ? null : draftId,
    });
    if (draftId != null && draftId.isNotEmpty) unawaited(loadCircularDrafts());
    return id;
  }

  static Future<void> editCircular({
    required String circularId,
    required String title,
    required String body,
    required CircularCategory category,
    required bool urgent,
    required DateTime dueBy,
    required String changeNote,
    List<CircularAttachment>? attachments,
  }) =>
      _memberAction<void>('edit_circular', {
        'p_circular_id': circularId,
        'p_subject': title,
        'p_body': body,
        'p_category': category.name,
        'p_urgent': urgent,
        'p_due_by': _dateText(dueBy),
        'p_change_note': changeNote,
        'p_attachments': attachments == null ? null : [for (final a in attachments) a.toJson()],
      });

  // ------------------------------------------------------- circular files

  static const String circularFileBucket = 'circular-files';

  /// Uploads a PDF or photo for a circular (State office only) and returns
  /// it ready to attach.
  static Future<CircularAttachment> uploadCircularFile(Uint8List bytes, String name, String mime) async {
    final safe = name
        .replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '_')
        .replaceAll(RegExp(r'_+'), '_');
    final path = 'files/${newId()}/${safe.isEmpty ? 'file' : safe}';
    try {
      await db.storage.from(circularFileBucket).uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(contentType: mime, upsert: false),
          );
    } on StorageException catch (e) {
      final tooBig = e.statusCode == '413' || e.message.toLowerCase().contains('size');
      throw MemberActionError(tooBig ? 'That file is larger than 10 MB.' : 'Could not upload the file. Please try again.');
    } catch (_) {
      throw const MemberActionError('Could not upload the file. Check your connection and try again.');
    }
    return CircularAttachment(path: path, name: name, mime: mime, size: bytes.length);
  }

  /// A link to open an attached file, valid for an hour.
  static Future<String?> circularFileUrl(String path) async {
    try {
      return await db.storage.from(circularFileBucket).createSignedUrl(path, 60 * 60);
    } catch (error) {
      debugPrint('Supabase: could not open the circular file: $error');
      return null;
    }
  }

  // ------------------------------------------------------- circular drafts

  /// The State office's unsent circulars, newest first.
  static final ValueNotifier<List<CircularDraft>> circularDrafts = ValueNotifier(const []);

  static Future<void> loadCircularDrafts() async {
    try {
      final rows = await db
          .from('circular_drafts')
          .select('id, subject, body, category, urgent, due_by, levels, attachments, updated_at, updated_by')
          .order('updated_at', ascending: false);
      circularDrafts.value = [for (final r in rows) _draft(r)];
    } catch (error) {
      debugPrint('Supabase: could not load circular drafts: $error');
    }
  }

  static CircularDraft _draft(Map<String, dynamic> r) => CircularDraft(
        id: r['id'] as String,
        title: r['subject'] as String? ?? '',
        body: r['body'] as String? ?? '',
        category: CircularCategory.fromDb(r['category'] as String?),
        urgent: r['urgent'] == true,
        dueBy: r['due_by'] == null ? null : _date(r['due_by']),
        levels: [
          for (final l in (r['levels'] as List? ?? const []))
            if (OrgLevel.values.any((v) => v.name == l)) OrgLevel.values.byName(l as String),
        ],
        attachments: CircularAttachment.listFrom(r['attachments']),
        updatedAt: r['updated_at'] == null ? null : _time(r['updated_at']),
        updatedBy: r['updated_by'] as String?,
      );

  /// Saves [d] (new when its id is empty) and returns its id.
  static Future<String> saveCircularDraft(CircularDraft d) async {
    final row = {
      'subject': d.title,
      'body': d.body,
      'category': d.category.name,
      'urgent': d.urgent,
      'due_by': d.dueBy == null ? null : _dateText(d.dueBy!),
      'levels': [for (final l in d.levels) l.name],
      'attachments': [for (final a in d.attachments) a.toJson()],
    };
    try {
      final saved = d.id.isEmpty
          ? await db.from('circular_drafts').insert(row).select('id').single()
          : await db.from('circular_drafts').update(row).eq('id', d.id).select('id').single();
      unawaited(loadCircularDrafts());
      return saved['id'] as String;
    } on PostgrestException catch (e) {
      throw MemberActionError(e.code == 'P0001' ? e.message : 'Could not save the draft. Please try again.');
    } catch (_) {
      throw const MemberActionError('Could not save the draft. Check your connection and try again.');
    }
  }

  static Future<void> deleteCircularDraft(String id) async {
    try {
      await db.from('circular_drafts').delete().eq('id', id);
      await loadCircularDrafts();
    } catch (_) {
      throw const MemberActionError('Could not delete the draft. Check your connection and try again.');
    }
  }

  // ------------------------------------------------------- live circulars

  /// Set to a circular's id when a new one arrives for the signed-in
  /// secretary's committee while the app is open.
  static final ValueNotifier<String?> arrivedCircular = ValueNotifier(null);

  static RealtimeChannel? _circularChannel;
  static Timer? _circularReload;
  static final Set<String> _issuedWaiting = {};

  /// Follows every issue, edit and opening the person may see, so lists,
  /// counts and "seen by" stay current without pulling down to refresh.
  static void _watchCirculars() {
    if (!OrgSession.instance.receivesCirculars || _circularChannel != null) return;
    _circularChannel = db
        .channel('circulars-live')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'circular_events',
          callback: (payload) {
            final row = payload.newRecord;
            if (row['kind'] == 'issued' && row['circular_id'] is String) {
              _issuedWaiting.add(row['circular_id'] as String);
            }
            _circularReload?.cancel();
            _circularReload = Timer(const Duration(milliseconds: 700), _reloadCirculars);
          },
        )
        .subscribe();
  }

  static Future<void> _stopWatchingCirculars() async {
    _circularReload?.cancel();
    _issuedWaiting.clear();
    final channel = _circularChannel;
    _circularChannel = null;
    if (channel != null) await db.removeChannel(channel);
  }

  static Future<void> _reloadCirculars() async {
    try {
      final [rows, targets] = await Future.wait([
        _all('circulars', _circularColumns),
        _all('circular_targets', _targetColumns, order: const ['circular_id', 'unit_id']),
      ]);
      final list = _circulars(rows, targets);
      OrgRepository.instance.replaceCirculars(list);
      // Tell a secretary when one arrives for their committee.
      final session = OrgSession.instance;
      for (final id in [..._issuedWaiting]) {
        final c = list.where((c) => c.id == id).firstOrNull;
        if (c != null && session.isSecretary && c.targetIds.contains(session.unitId)) {
          arrivedCircular.value = id;
        }
      }
      _issuedWaiting.clear();
    } catch (error) {
      debugPrint('Supabase: could not refresh circulars: $error');
    }
  }

  static Future<void> respondCircular(String circularId, String unitId, ResponseStatus status, String note) =>
      _memberAction<void>('respond_circular', {
        'p_circular_id': circularId,
        'p_unit_id': unitId,
        'p_status': _replyStatusText(status),
        'p_note': note,
      });

  /// Marks the circular read for the signed-in secretary's committee. Quiet:
  /// no message if it fails.
  static Future<void> markCircularRead(String circularId) async {
    try {
      await db.rpc('mark_circular_read', params: {'p_circular_id': circularId});
      await _loadEverything();
    } catch (error) {
      debugPrint('Supabase: could not mark the circular read: $error');
    }
  }

  /// Earlier versions (oldest first) and every step, newest first.
  static Future<(List<CircularVersion>, List<CircularEvent>)> loadCircularHistory(String circularId) async {
    final results = await Future.wait([
      db
          .from('circular_versions')
          .select('version, subject, body, category, urgent, due_by, edited_at, edited_by, attachments')
          .eq('circular_id', circularId)
          .order('version'),
      db
          .from('circular_events')
          .select('kind, at, unit_id, member_id, note')
          .eq('circular_id', circularId)
          .order('at', ascending: false),
    ]);
    final [versions, events] = results;
    CircularEventKind kind(String k) => switch (k) {
          'issued' => CircularEventKind.issued,
          'edited' => CircularEventKind.edited,
          'read' => CircularEventKind.read,
          'acknowledged' => CircularEventKind.acknowledged,
          'acted_on' => CircularEventKind.actedOn,
          _ => CircularEventKind.reopened,
        };
    return (
      [
        for (final r in versions)
          CircularVersion(
            version: (r['version'] as num).toInt(),
            title: r['subject'] as String,
            body: r['body'] as String,
            category: CircularCategory.fromDb(r['category'] as String?),
            urgent: r['urgent'] == true,
            dueBy: _date(r['due_by']),
            editedAt: _time(r['edited_at']),
            editedBy: r['edited_by'] as String?,
            attachments: CircularAttachment.listFrom(r['attachments']),
          ),
      ],
      [
        for (final r in events)
          CircularEvent(
            kind: kind(r['kind'] as String),
            at: _time(r['at']),
            unitId: r['unit_id'] as String?,
            memberId: r['member_id'] as String?,
            note: r['note'] as String? ?? '',
          ),
      ],
    );
  }

  static Future<String?> approveApplication(String applicationId, String note) =>
      _memberAction<String>('approve_application', {'p_application_id': applicationId, 'p_note': note});

  // ---------------------------------------------------------------- writing

  static Future<void> _queue = Future<void>.value();

  /// Saves a change in the background, in the order changes were made.
  static void write(String what, Future<void> Function() save) {
    _queue = _queue.then((_) async {
      try {
        await save();
      } catch (error) {
        debugPrint('Supabase: could not $what: $error');
        _tell(
          error is _NotAllowed
              ? 'You cannot make this change. Showing the saved version.'
              : 'Could not save. Check your connection; showing the saved version.',
        );
        try {
          await refresh();
        } catch (_) {
          // Still offline: keep what is on screen.
        }
      }
    });
  }

  static void _tell(String message) => showTopToast(message, kind: ToastKind.error, title: 'Not saved');

  static String? get _me => OrgSession.instance.memberId;

  /// An update the policies did not allow changes no rows (and gives no
  /// error), so check that a row came back.
  static Future<void> _update(
    String table,
    Map<String, dynamic> values,
    Map<String, Object> match,
  ) async {
    var query = db.from(table).update(values);
    match.forEach((column, value) => query = query.eq(column, value));
    final rows = await query.select();
    if (rows.isEmpty) throw const _NotAllowed();
  }

  static Map<String, dynamic> _actionRow(ActionItem a) => {
        'id': a.id,
        'unit_id': a.unitId,
        'meeting_id': a.meetingId,
        'agenda_index': a.agendaIndex,
        'title': a.title,
        'assignee_id': a.assigneeId.isEmpty ? null : a.assigneeId,
        'due': _dateText(a.due),
        'status': _actionStatusText(a.status),
        'created_by': _me,
      };

  static void saveNewMeeting(Meeting m) => write('schedule the meeting', () async {
        await db.from('meetings').insert({
          'id': m.id,
          'unit_id': m.unitId,
          'title': m.title,
          'starts_at': m.startsAt.toUtc().toIso8601String(),
          'venue': m.venue,
          'agenda': m.agenda,
          'created_by': _me,
        });
      });

  static void saveMinutes(Meeting m, List<ActionItem> decisions) =>
      write('save the minutes', () async {
        await _update(
          'meetings',
          {
            'status': 'held',
            'summary': m.minutes,
            'agenda_notes': m.agendaNotes,
            'minutes_recorded_at': DateTime.now().toUtc().toIso8601String(),
          },
          {'id': m.id},
        );
        if (decisions.isNotEmpty) {
          await db.from('action_items').insert([for (final a in decisions) _actionRow(a)]);
        }
      });

  static void saveNewAction(ActionItem a) =>
      write('add the task', () => db.from('action_items').insert(_actionRow(a)));

  static void saveActionStatus(ActionItem a) => write('update the task', () async {
        await _update(
          'action_items',
          {
            'status': _actionStatusText(a.status),
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          },
          {'id': a.id},
        );
      });

  static void saveNewCircular(Circular c) => write('send the circular', () async {
        await db.from('circulars').insert({
          'id': c.id,
          'from_unit_id': c.fromUnitId,
          'parent_id': c.forwardedFromId,
          'subject': c.title,
          'body': c.body,
          'urgent': c.isUrgent,
          'issued_at': c.issuedAt.toUtc().toIso8601String(),
          'due_by': _dateText(c.dueBy),
          'created_by': _me,
        });
        if (c.targetIds.isNotEmpty) {
          await db.from('circular_targets').insert([
            for (final t in c.targetIds) {'circular_id': c.id, 'unit_id': t},
          ]);
        }
      });

  static void saveReply(String circularId, String unitId, CircularResponse r) =>
      write('send the reply', () async {
        await _update(
          'circular_targets',
          {
            'status': _replyStatusText(r.status),
            'note': r.note,
            'responded_at': (r.at ?? DateTime.now()).toUtc().toIso8601String(),
          },
          {'circular_id': circularId, 'unit_id': unitId},
        );
      });

  /// Only digits, as the database expects ("+91 98470 12345" -> "919847012345").
  static String _phone(String raw) {
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    return digits.length > 15 ? digits.substring(digits.length - 15) : digits;
  }

  // Forms anyone can send. No row comes back: visitors may add but not read.

  static void saveApplication(MembershipApplication a) => write('send the application', () async {
        await db.from('membership_applications').insert({
          'id': a.id,
          'kind': a.kind.name,
          'full_name': a.name,
          'age': a.age,
          'phone': _phone(a.phone),
          'occupation': a.occupation,
          'locality': a.locality,
          'branch_id': a.branchId,
          'recommended_by': a.recommendedBy,
          'membership_number': a.membershipNumber,
        });
      });

  static void saveDecision(MembershipApplication a) => write('save the decision', () async {
        await _update(
          'membership_applications',
          {'status': a.status.name, 'decision_note': a.decisionNote, 'decided_by': _me},
          {'id': a.id},
        );
      });

  static void saveVolunteer(VolunteerSignup v) => write('send the volunteer form', () async {
        await db.from('volunteer_signups').insert({
          'id': v.id,
          'full_name': v.name,
          'phone': _phone(v.phone),
          'age': v.age,
          'branch_id': v.branchId,
          'skills': v.skills,
          'availability': v.availability,
          'note': v.note,
        });
      });

  static void saveVolunteerContacted(VolunteerSignup v) => write('update the volunteer', () async {
        await _update('volunteer_signups', {'contacted': v.contacted}, {'id': v.id});
      });

  static void saveIssue(PublicIssue i) => write('send the issue', () async {
        await db.from('public_issues').insert({
          'id': i.id,
          'full_name': i.name,
          'phone': _phone(i.phone),
          'branch_id': i.branchId,
          'description': i.description,
        });
      });

  static void saveIssueStatus(PublicIssue i) => write('update the issue', () async {
        await _update('public_issues', {'status': _issueStatusText(i.status)}, {'id': i.id});
      });

  // ------------------------------------------------- public news & photos
  // Anyone can read what is published; the secretary of a committee writes
  // their committee's items (see the public_news_events_gallery migration).

  static const String publicPhotoBucket = 'public-media';

  /// Party leadership for the public "Explore the party" page.
  static Future<List<PublicLeader>> loadLeaders() async {
    final rows = await db
        .from('public_leaders')
        .select('id, name, name_ml, role, role_ml, scope, sort_order, grp, unit_id, photo_path, facebook, twitter')
        .order('grp', ascending: true)
        .order('sort_order', ascending: true);
    return [
      for (final r in rows)
        PublicLeader(
          id: _str(r['id']),
          name: _str(r['name']),
          nameMl: _str(r['name_ml']),
          role: _str(r['role']),
          roleMl: _str(r['role_ml']),
          national: r['scope'] == 'national',
          group: _str(r['grp']),
          unitId: r['unit_id'] as String?,
          photoPath: r['photo_path'] as String?,
          facebook: r['facebook'] as String?,
          twitter: r['twitter'] as String?,
        ),
    ];
  }

  /// Sets the official photo on these leader rows. Throws if the database
  /// refused (not allowed), so the screen can say so.
  static Future<void> setLeaderPhoto(List<String> ids, String path) async {
    final rows = await db
        .from('public_leaders')
        .update({'photo_path': path})
        .inFilter('id', ids)
        .select('id');
    if (rows.isEmpty) throw StateError('Not allowed to change this photo.');
  }

  /// Party documents and photo albums (links to cpimkerala.org).
  static Future<(List<PublicDocument>, List<PublicAlbum>)> loadLibrary() async {
    final results = await Future.wait([
      db.from('public_documents').select('kind, title, title_ml, url, sort_order').order('sort_order'),
      db.from('public_albums').select('title, title_ml, url, taken_on').order('taken_on', ascending: false).limit(30),
    ]);
    final [docs, albums] = results;
    return (
      [
        for (final r in docs)
          PublicDocument(
            kind: _str(r['kind']),
            titleEn: _str(r['title']),
            titleMl: _str(r['title_ml']),
            url: _str(r['url']),
          ),
      ],
      [
        for (final r in albums)
          PublicAlbum(
            titleEn: _str(r['title']),
            titleMl: _str(r['title_ml']),
            url: _str(r['url']),
            takenOn: _date(r['taken_on']),
          ),
      ],
    );
  }

  /// Web address of a photo in the public bucket (loads with no login).
  static String publicPhotoUrl(String path) =>
      db.storage.from(publicPhotoBucket).getPublicUrl(path);

  static Future<(List<NewsPost>, List<PublicEvent>, List<GalleryPhoto>)>
      loadPublicContent() async {
    final results = await Future.wait([
      db
          .from('news_posts')
          .select('id, unit_id, category, tag, title, title_ml, body, body_ml, image_path, '
              'link_url, published_at, is_published, is_demo')
          .order('published_at', ascending: false)
          .limit(200),
      db
          .from('public_events')
          .select('id, unit_id, title, title_ml, about, about_ml, venue, venue_ml, starts_at, '
              'image_path, is_published, is_demo')
          // Last month's programmes and everything coming up.
          .gte('starts_at',
              DateTime.now().subtract(const Duration(days: 31)).toUtc().toIso8601String())
          .order('starts_at', ascending: true)
          .limit(200),
      db
          .from('gallery_photos')
          .select('id, unit_id, image_path, caption, caption_ml, published_at, is_published, is_demo')
          .order('published_at', ascending: false)
          .limit(200),
    ]);
    final [posts, events, photos] = results;
    return (
      [for (final r in posts) _newsPost(r)],
      [for (final r in events) _publicEvent(r)],
      [for (final r in photos) _galleryPhoto(r)],
    );
  }

  static String _str(Object? v) => v as String? ?? '';

  static NewsPost _newsPost(Map<String, dynamic> r) => NewsPost(
        id: r['id'] as String,
        unitId: r['unit_id'] as String?,
        category: NewsCategory.fromDb(r['category'] as String),
        tag: _str(r['tag']),
        titleEn: _str(r['title']),
        titleMl: _str(r['title_ml']),
        bodyEn: _str(r['body']),
        bodyMl: _str(r['body_ml']),
        imagePath: r['image_path'] as String?,
        linkUrl: r['link_url'] as String?,
        publishedAt: _time(r['published_at']),
        isPublished: r['is_published'] as bool? ?? true,
        isDemo: r['is_demo'] as bool? ?? false,
      );

  static PublicEvent _publicEvent(Map<String, dynamic> r) => PublicEvent(
        id: r['id'] as String,
        unitId: r['unit_id'] as String,
        titleEn: _str(r['title']),
        titleMl: _str(r['title_ml']),
        aboutEn: _str(r['about']),
        aboutMl: _str(r['about_ml']),
        venueEn: _str(r['venue']),
        venueMl: _str(r['venue_ml']),
        startsAt: _time(r['starts_at']),
        imagePath: r['image_path'] as String?,
        isPublished: r['is_published'] as bool? ?? true,
        isDemo: r['is_demo'] as bool? ?? false,
      );

  static GalleryPhoto _galleryPhoto(Map<String, dynamic> r) => GalleryPhoto(
        id: r['id'] as String,
        unitId: r['unit_id'] as String?,
        imagePath: r['image_path'] as String,
        captionEn: _str(r['caption']),
        captionMl: _str(r['caption_ml']),
        publishedAt: _time(r['published_at']),
        isPublished: r['is_published'] as bool? ?? true,
        isDemo: r['is_demo'] as bool? ?? false,
      );

  /// Uploads a photo under the committee's folder; returns its path.
  static Future<String> uploadPublicPhoto(String unitId, PickedPhoto photo) async {
    final path = '$unitId/${newId()}.${photo.ext}';
    await db.storage.from(publicPhotoBucket).uploadBinary(
          path,
          photo.bytes,
          fileOptions: FileOptions(
            contentType: photo.ext == 'png' ? 'image/png' : 'image/jpeg',
            cacheControl: '31536000',
          ),
        );
    return path;
  }

  /// After a failed public save: show what is really saved.
  static Future<void> _reloadPublic() => PublicContent.instance.load();

  static void _writePublic(String what, Future<void> Function() save) =>
      write(what, () async {
        try {
          await save();
        } catch (_) {
          unawaited(_reloadPublic());
          rethrow;
        }
      });

  static void savePost(NewsPost p) => _writePublic('save the news', () async {
        await db.from('news_posts').upsert({
          'id': p.id,
          'unit_id': p.unitId,
          'category': p.category.db,
          'tag': p.tag,
          'title': p.titleEn,
          'title_ml': p.titleMl,
          'body': p.bodyEn,
          'body_ml': p.bodyMl,
          'image_path': p.imagePath,
          'link_url': p.linkUrl,
          'published_at': p.publishedAt.toUtc().toIso8601String(),
          'is_published': p.isPublished,
          'created_by': _me,
        }).select('id').single();
      });

  static void saveEvent(PublicEvent e) => _writePublic('save the programme', () async {
        await db.from('public_events').upsert({
          'id': e.id,
          'unit_id': e.unitId,
          'title': e.titleEn,
          'title_ml': e.titleMl,
          'about': e.aboutEn,
          'about_ml': e.aboutMl,
          'venue': e.venueEn,
          'venue_ml': e.venueMl,
          'starts_at': e.startsAt.toUtc().toIso8601String(),
          'image_path': e.imagePath,
          'is_published': e.isPublished,
          'created_by': _me,
        }).select('id').single();
      });

  static void savePhoto(GalleryPhoto p) => _writePublic('add the photo', () async {
        await db.from('gallery_photos').insert({
          'id': p.id,
          'unit_id': p.unitId,
          'image_path': p.imagePath,
          'caption': p.captionEn,
          'caption_ml': p.captionMl,
          'published_at': p.publishedAt.toUtc().toIso8601String(),
          'created_by': _me,
        });
      });

  static void setPublished(String table, String id, bool published) =>
      _writePublic(published ? 'show it to the public' : 'hide it', () async {
        await _update(table, {'is_published': published}, {'id': id});
      });

  /// Removes the row and, if it was uploaded from the app, its photo.
  static void removePublic(String table, String id, {String? imagePath}) =>
      _writePublic('remove it', () async {
        final rows = await db.from(table).delete().eq('id', id).select('id');
        if (rows.isEmpty) throw const _NotAllowed();
        if (imagePath != null && !imagePath.startsWith('assets/')) {
          try {
            await db.storage.from(publicPhotoBucket).remove([imagePath]);
          } catch (_) {
            // The post is gone; a left-over photo file does no harm.
          }
        }
      });
}

class _NotAllowed implements Exception {
  const _NotAllowed();
}


/// A member-management change the server refused, with its reason.
class MemberActionError implements Exception {
  const MemberActionError(this.message);

  final String message;

  @override
  String toString() => message;
}
