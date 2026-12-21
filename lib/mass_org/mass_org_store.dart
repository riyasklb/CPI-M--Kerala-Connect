import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../backend/backend.dart';
import '../l10n/l10n.dart';
import 'mass_org_media.dart' show MoMedia;

// DYFI and SFI: their own committee trees, people and roles (see the
// mass_org_* tables). Kept apart from the party data in OrgRepository. The
// database decides what each person may read: office-bearers see their
// committee and everything below it, members see themselves and the
// office-bearers above them, the party side sees office-bearers only.

enum MoRoleKind {
  member('member', 'Member'),
  reporter('reporter', 'Reporter'),
  secretary('secretary', 'Secretary'),
  president('president', 'President');

  const MoRoleKind(this.code, this.label);
  final String code;
  final String label;

  static MoRoleKind parse(String? s) => values.firstWhere((v) => v.code == s, orElse: () => member);

  bool get isOffice => this != member;
}

class MoOrg {
  MoOrg.fromRow(Map<String, dynamic> r)
      : id = r['id'] as String,
        short = r['short_name'] as String,
        name = r['name'] as String,
        nameMl = r['name_ml'] as String? ?? '';
  final String id;
  final String short;
  final String name;
  final String nameMl;
}

class MoLevel {
  MoLevel.fromRow(Map<String, dynamic> r)
      : orgId = r['org_id'] as String,
        key = r['key'] as String,
        rank = (r['rank'] as num).toInt(),
        name = r['name'] as String,
        nameMl = r['name_ml'] as String? ?? '',
        reportsToParty = r['reports_to_party'] as bool? ?? false;
  final String orgId;
  final String key;
  final int rank;
  final String name;
  final String nameMl;
  final bool reportsToParty;

  /// "Units", "Mekhala Committees"… for list headings.
  String get plural => key == 'unit' ? 'Units' : '${name}s';
}

class MoUnit {
  MoUnit.fromRow(Map<String, dynamic> r)
      : id = r['id'] as String,
        orgId = r['org_id'] as String,
        parentId = r['parent_id'] as String?,
        levelKey = r['level_key'] as String,
        name = r['name'] as String,
        nameMl = r['name_ml'] as String? ?? '',
        place = r['place'] as String? ?? '',
        kind = r['kind'] as String? ?? 'place',
        partyUnitId = r['party_unit_id'] as String?,
        ancestors = [for (final a in r['ancestors'] as List? ?? const []) a as String];
  final String id;
  final String orgId;
  final String? parentId;
  final String levelKey;
  final String name;
  final String nameMl;
  final String place;
  final String kind;
  final String? partyUnitId;

  /// This committee and every committee above it, top first.
  final List<String> ancestors;

  bool get isUnit => levelKey == 'unit';
  bool get isCampus => kind == 'campus';

  /// The name in the app's language (the Malayalam name is stored).
  String get label => AppLanguage.instance.isMalayalam && nameMl.isNotEmpty ? nameMl : name;
}

class MoPerson {
  MoPerson.fromRow(Map<String, dynamic> r)
      : id = r['id'] as String,
        name = r['full_name'] as String? ?? '',
        phone = r['phone'] as String? ?? '',
        memberId = r['member_id'] as String?,
        photoPath = r['photo_path'] as String?;
  final String id;
  final String name;

  /// Their own photo, in the "mass-org-people" bucket.
  final String? photoPath;

  /// 91XXXXXXXXXX, as stored.
  final String phone;

  /// Also a party member, with one login for both.
  final String? memberId;

  String get tenDigits => phone.length == 12 ? phone.substring(2) : phone;
}

/// A person's own details, filled in by themselves (all optional). Seen by
/// them and the office-bearers of their unit and the committee just above.
class MoDetails {
  MoDetails.fromRow(Map<String, dynamic> r)
      : birthDate = DateTime.tryParse(r['birth_date'] as String? ?? ''),
        gender = r['gender'] as String? ?? '',
        bloodGroup = r['blood_group'] as String? ?? '',
        occupation = r['occupation'] as String? ?? '',
        education = r['education'] as String? ?? '',
        email = r['email'] as String? ?? '',
        address = r['address'] as String? ?? '';
  const MoDetails.empty()
      : birthDate = null,
        gender = '',
        bloodGroup = '',
        occupation = '',
        education = '',
        email = '',
        address = '';
  final DateTime? birthDate;
  final String gender;
  final String bloodGroup;
  final String occupation;
  final String education;
  final String email;
  final String address;
}

class MoRole {
  MoRole.fromRow(Map<String, dynamic> r, this.person)
      : id = r['id'] as String,
        unitId = r['unit_id'] as String,
        orgId = r['org_id'] as String,
        kind = MoRoleKind.parse(r['role'] as String?),
        startedOn = DateTime.tryParse(r['started_on'] as String? ?? '');
  final String id;
  final String unitId;
  final String orgId;
  final MoRoleKind kind;
  final DateTime? startedOn;
  final MoPerson person;
}

/// A type of programme (protest, blood donation…), with the extra number
/// asked for afterwards when the type has one.
class MoKind {
  MoKind.fromRow(Map<String, dynamic> r)
      : orgId = r['org_id'] as String,
        key = r['key'] as String,
        name = r['name'] as String,
        nameMl = r['name_ml'] as String? ?? '',
        countLabel = r['count_label'] as String?,
        countLabelMl = r['count_label_ml'] as String?,
        sort = (r['sort'] as num?)?.toInt() ?? 0;
  final String orgId;
  final String key;
  final String name;
  final String nameMl;
  final String? countLabel;
  final String? countLabelMl;
  final int sort;

  String get label => AppLanguage.instance.isMalayalam && nameMl.isNotEmpty ? nameMl : name;
  String? get countText =>
      countLabel == null ? null : (AppLanguage.instance.isMalayalam && (countLabelMl ?? '').isNotEmpty ? countLabelMl : countLabel);
}

class MoProgramme {
  MoProgramme.fromRow(Map<String, dynamic> r)
      : id = r['id'] as String,
        orgId = r['org_id'] as String,
        unitId = r['unit_id'] as String,
        kind = r['kind'] as String,
        title = r['title'] as String,
        startsAt = DateTime.parse(r['starts_at'] as String).toLocal(),
        venue = r['venue'] as String? ?? '',
        campaign = r['campaign'] as String? ?? '',
        campaignId = r['campaign_id'] as String?,
        notes = r['notes'] as String? ?? '',
        status = r['status'] as String? ?? 'planned',
        going = (r['going'] as num?)?.toInt() ?? 0,
        notGoing = (r['not_going'] as num?)?.toInt() ?? 0,
        attended = (r['attended'] as num?)?.toInt(),
        kindCount = (r['kind_count'] as num?)?.toInt(),
        outcome = r['outcome'] as String? ?? '',
        photos = [for (final p in r['photos'] as List? ?? const []) p as String],
        loggedAt = DateTime.tryParse(r['logged_at'] as String? ?? '')?.toLocal(),
        cancelReason = r['cancel_reason'] as String? ?? '',
        areaId = r['area_id'] as String?,
        fullView = r['full_access'] as bool? ?? true,
        expected = (r['expected'] as num?)?.toInt(),
        attendanceAt = DateTime.tryParse(r['attendance_at'] as String? ?? '')?.toLocal();
  final String id;
  final String orgId;
  final String unitId;
  final String kind;
  final String title;
  final DateTime startsAt;
  final String venue;
  final String campaign;
  final String? campaignId;
  final String notes;
  final String status;
  final int going;
  final int notGoing;
  final int? attended;
  final int? kindCount;
  final String outcome;
  final List<String> photos;
  final DateTime? loggedAt;
  final String cancelReason;

  /// The party Area Committee it reports to (programmes read from the
  /// party side only).
  final String? areaId;

  /// False when the party side sees only names, dates and counts.
  final bool fullView;

  /// A meeting: how many were expected (attended = how many came).
  final int? expected;

  /// When attendance was first marked.
  final DateTime? attendanceAt;

  bool get isMeeting => kind == 'meeting';

  /// Attendance marked (the party side sees only "expected").
  bool get hasAttendance => expected != null && expected! > 0;

  /// Came out of expected, 0 to 100.
  int? get attendancePct => hasAttendance ? ((attended ?? 0) * 100 / expected!).round() : null;

  /// Attendance can be marked or corrected (from the start, for 7 days).
  bool get canMarkNow =>
      isMeeting &&
      !isCancelled &&
      startsAt.isBefore(DateTime.now().add(const Duration(hours: 2))) &&
      (attendanceAt == null || attendanceAt!.isAfter(DateTime.now().subtract(const Duration(days: 7))));

  bool get isPlanned => status == 'planned';
  bool get isHeld => status == 'held';
  bool get isCancelled => status == 'cancelled';

  /// Still to come (or started less than 3 hours ago): answers are open.
  bool get isOpen => isPlanned && startsAt.isAfter(DateTime.now().subtract(const Duration(hours: 3)));

  /// Over, but what happened has not been added.
  bool get needsOutcome => isPlanned && startsAt.isBefore(DateTime.now().subtract(const Duration(hours: 2)));

  /// What happened can be added or corrected (from the start, for 7 days).
  bool get canAddOutcome =>
      !isCancelled &&
      startsAt.isBefore(DateTime.now().add(const Duration(hours: 2))) &&
      (loggedAt == null || loggedAt!.isAfter(DateTime.now().subtract(const Duration(days: 7))));
}

/// A State or district campaign that units join with their programmes.
class MoCampaign {
  MoCampaign.fromRow(Map<String, dynamic> r)
      : id = r['id'] as String,
        orgId = r['org_id'] as String,
        unitId = r['unit_id'] as String,
        title = r['title'] as String,
        description = r['description'] as String? ?? '',
        kind = r['kind'] as String?,
        startsOn = DateTime.parse(r['starts_on'] as String),
        endsOn = DateTime.parse(r['ends_on'] as String);
  final String id;
  final String orgId;
  final String unitId;
  final String title;
  final String description;
  final String? kind;
  final DateTime startsOn;
  final DateTime endsOn;

  DateTime get _today {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  bool get isRunning => !_today.isBefore(startsOn) && !_today.isAfter(endsOn);
  bool get isEnded => _today.isAfter(endsOn);
  bool get isComing => _today.isBefore(startsOn);
  bool covers(DateTime d) {
    final day = DateTime(d.year, d.month, d.day);
    return !day.isBefore(startsOn) && !day.isAfter(endsOn);
  }
}

/// What came of a campaign, overall and for each block / area.
class MoCampaignResults {
  MoCampaignResults(Map<String, dynamic> m)
      : unitsTotal = (m['units_total'] as num?)?.toInt() ?? 0,
        unitsTookPart = (m['units_took_part'] as num?)?.toInt() ?? 0,
        held = (m['held'] as num?)?.toInt() ?? 0,
        planned = (m['planned'] as num?)?.toInt() ?? 0,
        tookPart = (m['took_part'] as num?)?.toInt() ?? 0,
        kindCount = (m['kind_count'] as num?)?.toInt(),
        committees = [
          for (final c in m['committees'] as List? ?? const [])
            (
              unitId: (c as Map)['unit_id'] as String,
              name: c['name'] as String? ?? '',
              unitsTotal: (c['units_total'] as num?)?.toInt() ?? 0,
              unitsTookPart: (c['units_took_part'] as num?)?.toInt() ?? 0,
              held: (c['held'] as num?)?.toInt() ?? 0,
              tookPart: (c['took_part'] as num?)?.toInt() ?? 0,
            ),
        ];
  final int unitsTotal;
  final int unitsTookPart;
  final int held;
  final int planned;
  final int tookPart;
  final int? kindCount;
  final List<({String unitId, String name, int unitsTotal, int unitsTookPart, int held, int tookPart})> committees;
}

/// The short note a committee's secretary writes after a meeting, as the
/// party secretary's report: how things are going, issues, help needed.
class MoNote {
  MoNote.fromRow(Map<String, dynamic> r)
      : id = r['id'] as String,
        programmeId = r['programme_id'] as String,
        orgId = r['org_id'] as String,
        unitId = r['unit_id'] as String,
        mood = r['mood'] as String? ?? 'good',
        workDone = r['work_done'] as String? ?? '',
        issues = r['issues'] as String? ?? '',
        helpNeeded = r['help_needed'] as String? ?? '',
        writtenBy = r['written_by'] as String? ?? '',
        createdAt = DateTime.parse(r['created_at'] as String).toLocal(),
        updatedAt = DateTime.parse(r['updated_at'] as String).toLocal(),
        full = r['full_access'] as bool? ?? false;
  final String id;
  final String programmeId;
  final String orgId;
  final String unitId;

  /// good / attention / serious
  final String mood;
  final String workDone;
  final String issues;
  final String helpNeeded;
  final String writtenBy;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// Reads the words, not only how things are going.
  final bool full;

  bool get asksHelp => helpNeeded.isNotEmpty;
  bool get isSerious => mood == 'serious';

  /// Can still be changed (7 days).
  bool get canChange => createdAt.isAfter(DateTime.now().subtract(const Duration(days: 7)));
}

/// One person expected at a meeting.
class MoAttendee {
  MoAttendee.fromRow(Map<String, dynamic> r)
      : personId = r['person_id'] as String,
        name = r['name'] as String? ?? '',
        role = r['role'] as String? ?? 'member',
        unitId = r['unit_id'] as String? ?? '',
        status = r['status'] as String? ?? 'present';
  final String personId;
  final String name;
  final String role;
  final String unitId;

  /// present / absent / leave
  final String status;
}

/// Figures for a committee and everything below it, worked out from what
/// was logged (as the party's Reports page).
class MoStats {
  MoStats({
    required this.meetings,
    required this.meetingsWithAttendance,
    required this.came,
    required this.expected,
    required this.programmes,
    required this.tookPart,
    required this.comingUp,
    required this.unitsTotal,
    required this.unitsActive,
  });
  final int meetings;
  final int meetingsWithAttendance;
  final int came;
  final int expected;
  final int programmes;
  final int tookPart;
  final int comingUp;
  final int unitsTotal;
  final int unitsActive;

  int? get attendancePct => expected == 0 ? null : (came * 100 / expected).round();
}

/// One party Area Committee and one organisation linked to it, as the
/// signed-in party member may see them.
class MoPartyAccess {
  MoPartyAccess.fromRow(Map<String, dynamic> r)
      : areaId = r['area_id'] as String,
        areaName = r['area_name'] as String? ?? '',
        orgId = r['org_id'] as String,
        full = r['full_access'] as bool? ?? false;
  final String areaId;
  final String areaName;
  final String orgId;

  /// Area secretary, secretaries above, the State office and the in-charge.
  final bool full;
}

/// One person's answer to a programme, for office-bearers' lists.
class MoAnswer {
  const MoAnswer({required this.personId, required this.name, required this.yes});
  final String personId;
  final String name;
  final bool yes;
}

/// Everything the signed-in person may see of DYFI and SFI.
class MassOrgStore extends ChangeNotifier {
  MassOrgStore._();
  static final MassOrgStore instance = MassOrgStore._();

  bool loaded = false;
  bool loading = false;
  bool failed = false;

  /// The signed-in person's DYFI / SFI record, if they have one.
  MoPerson? me;

  /// Their own details (empty until filled in).
  MoDetails myDetails = const MoDetails.empty();

  final Map<String, MoOrg> _orgs = {};
  final Map<String, MoLevel> _levels = {};
  final Map<String, MoUnit> _units = {};
  final Map<String, List<String>> _children = {};
  List<MoRole> _roles = const [];
  final Map<String, List<MoKind>> _kinds = {};
  List<MoProgramme> _programmes = const [];
  final Map<String, List<MoAnswer>> _answers = {};
  List<MoPartyAccess> _party = const [];
  List<MoProgramme> _partyProgrammes = const [];
  List<MoNote> _notes = const [];
  List<MoCampaign> _campaigns = const [];
  Map<String, int> _memberCounts = const {};

  SupabaseClient get _db => Backend.db;

  static const photoBucket = 'mass-org-photos';

  /// Loads again from the server. True when this person holds a DYFI / SFI role.
  Future<bool> load() async {
    loading = true;
    failed = false;
    notifyListeners();
    try {
      await _loadShared();
      final uid = _db.auth.currentUser?.id;
      final results = await Future.wait([
        _db.from('mass_orgs').select('id, short_name, name, name_ml, sort').order('sort'),
        _db.from('mass_org_levels').select('org_id, key, rank, name, name_ml, reports_to_party'),
        _db
            .from('mass_org_units')
            .select('id, org_id, parent_id, level_key, name, name_ml, place, kind, party_unit_id, ancestors')
            .order('id')
            .limit(5000),
        _db
            .from('mass_org_roles')
            .select('id, unit_id, org_id, role, started_on, person:mass_org_people!person_id(id, full_name, phone, member_id, photo_path)')
            .isFilter('ended_on', null)
            .limit(10000),
        if (uid != null)
          _db.from('mass_org_people').select('id, full_name, phone, member_id, photo_path').eq('user_id', uid).limit(1)
        else
          Future.value(const <Map<String, dynamic>>[]),
        _db.from('mass_org_programme_kinds').select('org_id, key, name, name_ml, count_label, count_label_ml, sort').order('sort'),
        _db
            .from('mass_org_programmes')
            .select('id, org_id, unit_id, kind, title, starts_at, venue, campaign, campaign_id, notes, status, going, not_going, '
                'attended, kind_count, outcome, photos, logged_at, cancel_reason, expected, attendance_at')
            .gte('starts_at', DateTime.now().subtract(const Duration(days: 120)).toUtc().toIso8601String())
            .order('starts_at')
            .limit(3000),
        _db
            .from('mass_org_programme_responses')
            .select('programme_id, answer, person:mass_org_people!person_id(id, full_name)')
            .limit(20000),
        _db.rpc('mo_party_areas').then((v) => [for (final r in v as List) Map<String, dynamic>.from(r as Map)]),
        _db.rpc('mo_party_programmes').then((v) => [for (final r in v as List) Map<String, dynamic>.from(r as Map)]),
        _db.rpc('mo_notes').then((v) => [for (final r in v as List) Map<String, dynamic>.from(r as Map)]),
        _db
            .from('mass_org_campaigns')
            .select('id, org_id, unit_id, title, description, kind, starts_on, ends_on')
            .gte('ends_on', DateTime.now().subtract(const Duration(days: 120)).toIso8601String().substring(0, 10))
            .order('starts_on', ascending: false),
        _db.rpc('mo_member_counts').then((v) => [for (final r in v as List) Map<String, dynamic>.from(r as Map)]),
      ]);
      _orgs
        ..clear()
        ..addEntries([for (final r in results[0]) MapEntry(r['id'] as String, MoOrg.fromRow(r))]);
      _levels
        ..clear()
        ..addEntries([
          for (final r in results[1]) MapEntry('${r['org_id']}/${r['key']}', MoLevel.fromRow(r)),
        ]);
      _units.clear();
      _children.clear();
      for (final r in results[2]) {
        final u = MoUnit.fromRow(r);
        _units[u.id] = u;
        if (u.parentId != null) (_children[u.parentId!] ??= []).add(u.id);
      }
      for (final list in _children.values) {
        list.sort((a, b) => _units[a]!.name.compareTo(_units[b]!.name));
      }
      final people = <String, MoPerson>{};
      _roles = [
        for (final r in results[3])
          if (r['person'] is Map)
            MoRole.fromRow(
              r,
              people.putIfAbsent((r['person'] as Map)['id'] as String,
                  () => MoPerson.fromRow((r['person'] as Map).cast<String, dynamic>())),
            ),
      ];
      final mine = results[4];
      me = mine.isEmpty ? null : MoPerson.fromRow(mine.first);
      myDetails = const MoDetails.empty();
      if (me != null) {
        final d = await _db.from('mass_org_person_details').select().eq('person_id', me!.id).maybeSingle();
        if (d != null) myDetails = MoDetails.fromRow(d);
      }
      _kinds.clear();
      for (final r in results[5]) {
        final k = MoKind.fromRow(r);
        (_kinds[k.orgId] ??= []).add(k);
      }
      _programmes = [for (final r in results[6]) MoProgramme.fromRow(r)];
      _party = [for (final r in results[8]) MoPartyAccess.fromRow(r)];
      _partyProgrammes = [for (final r in results[9]) MoProgramme.fromRow(r)];
      _notes = [for (final r in results[10]) MoNote.fromRow(r)];
      _campaigns = [for (final r in results[11]) MoCampaign.fromRow(r)];
      _memberCounts = {
        for (final r in results[12]) r['unit_id'] as String: (r['members'] as num?)?.toInt() ?? 0,
      };
      _answers.clear();
      for (final r in results[7]) {
        final p = r['person'];
        if (p is! Map) continue;
        (_answers[r['programme_id'] as String] ??= []).add(MoAnswer(
          personId: p['id'] as String,
          name: p['full_name'] as String? ?? '',
          yes: r['answer'] == 'yes',
        ));
      }
      loaded = true;
      if (myRoles.isNotEmpty) unawaited(MoMedia.instance.load());
      return myRoles.isNotEmpty;
    } catch (e) {
      debugPrint('Could not load DYFI / SFI: $e');
      failed = true;
      return false;
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  void clear() {
    MoMedia.instance.clear();
    loaded = false;
    failed = false;
    me = null;
    _orgs.clear();
    _levels.clear();
    _units.clear();
    _children.clear();
    _roles = const [];
    _kinds.clear();
    _programmes = const [];
    _answers.clear();
    _party = const [];
    _partyProgrammes = const [];
    _notes = const [];
    _campaigns = const [];
    _memberCounts = const {};
    _photoUrls.clear();
    notifyListeners();
  }

  // ----------------------------------------------------------------- reading

  MoOrg? org(String id) => _orgs[id];
  String orgShort(String id) => _orgs[id]?.short ?? id.toUpperCase();
  bool hasUnit(String id) => _units.containsKey(id);
  MoUnit unit(String id) => _units[id]!;
  MoLevel? levelOf(MoUnit u) => _levels['${u.orgId}/${u.levelKey}'];
  String levelName(MoUnit u) => levelOf(u)?.name ?? '';
  List<MoUnit> childrenOf(String id) => [for (final c in _children[id] ?? const <String>[]) _units[c]!];

  /// Every committee and unit under [id] (not [id] itself).
  List<MoUnit> below(String id) => [for (final u in _units.values) if (u.id != id && u.ancestors.contains(id)) u];

  /// "Malappuram › Edappal Block › Tavanur Mekhala", without the State.
  String pathOf(MoUnit u) => [
        for (final a in u.ancestors.skip(1))
          if (a != u.id && _units[a] != null) _units[a]!.label,
      ].join(' › ');

  List<MoRole> rolesAt(String unitId) => [for (final r in _roles) if (r.unitId == unitId) r];

  MoRole? holder(String unitId, MoRoleKind kind) =>
      _roles.where((r) => r.unitId == unitId && r.kind == kind).firstOrNull;

  /// Office-bearers first (secretary, president, reporter).
  List<MoRole> officeAt(String unitId) => [
        for (final k in const [MoRoleKind.secretary, MoRoleKind.president, MoRoleKind.reporter])
          if (holder(unitId, k) case final r?) r,
      ];

  List<MoRole> membersAt(String unitId) =>
      [for (final r in _roles) if (r.unitId == unitId && r.kind == MoRoleKind.member) r]
        ..sort((a, b) => a.person.name.compareTo(b.person.name));

  /// Members in [unitId] and every unit below it that this person can see.
  int membersUnder(String unitId) {
    final ids = {unitId, for (final u in below(unitId)) u.id};
    return _roles.where((r) => r.kind == MoRoleKind.member && ids.contains(r.unitId)).length;
  }

  /// The signed-in person's own roles, highest committee first.
  List<MoRole> get myRoles {
    final id = me?.id;
    if (id == null) return const [];
    return [for (final r in _roles) if (r.person.id == id && _units.containsKey(r.unitId)) r]
      ..sort((a, b) {
        final d = _units[a.unitId]!.ancestors.length.compareTo(_units[b.unitId]!.ancestors.length);
        return d != 0 ? d : b.kind.index.compareTo(a.kind.index);
      });
  }

  bool get hasMyRoles => myRoles.isNotEmpty;

  /// The committees this person belongs to, once each, highest first.
  List<MoUnit> get myUnits {
    final seen = <String>{};
    return [for (final r in myRoles) if (seen.add(r.unitId)) _units[r.unitId]!];
  }

  List<MoRoleKind> myKindsAt(String unitId) =>
      [for (final r in myRoles) if (r.unitId == unitId) r.kind];

  /// "DYFI · Vattamkulam Unit" for the first committee, for short labels.
  String get myHeadline {
    final u = myUnits.firstOrNull;
    return u == null ? '' : '${orgShort(u.orgId)} · ${u.label}';
  }

  /// Secretary of [unitId] or of a committee above it: adds members and names
  /// the reporter (the server checks the same).
  bool canManage(String unitId) {
    final u = _units[unitId];
    if (u == null) return false;
    return myRoles.any((r) => r.kind == MoRoleKind.secretary && u.ancestors.contains(r.unitId));
  }

  /// Secretary of a committee above [unitId]: records a new secretary or
  /// president after a conference.
  bool canSetOffice(String unitId) {
    final u = _units[unitId];
    if (u == null) return false;
    return myRoles.any((r) => r.kind == MoRoleKind.secretary && r.unitId != unitId && u.ancestors.contains(r.unitId));
  }

  /// Holds an office (not only member) in [unitId] or above: sees what is below.
  bool seesBelow(String unitId) {
    final u = _units[unitId];
    if (u == null) return false;
    return myRoles.any((r) => r.kind.isOffice && u.ancestors.contains(r.unitId));
  }

  /// A person's name, if this person may see them (themselves, or someone
  /// whose role is loaded).
  String? personName(String id) {
    if (me?.id == id) return me!.name;
    for (final r in _roles) {
      if (r.person.id == id) return r.person.name;
    }
    return null;
  }

  /// People already in [unitId] or below it: who can be named reporter.
  List<MoPerson> peopleUnder(String unitId) {
    final ids = {unitId, for (final u in below(unitId)) u.id};
    final out = <String, MoPerson>{};
    for (final r in _roles) {
      if (ids.contains(r.unitId)) out[r.person.id] = r.person;
    }
    return out.values.toList()..sort((a, b) => a.name.compareTo(b.name));
  }

  // -------------------------------------------------------------- programmes

  List<MoKind> kindsFor(String orgId) => _kinds[orgId] ?? const [];
  MoKind? kind(String orgId, String key) => kindsFor(orgId).where((k) => k.key == key).firstOrNull;
  String kindLabel(MoProgramme p) => kind(p.orgId, p.kind)?.label ?? p.kind;

  bool hasProgramme(String id) => programme(id) != null;
  MoProgramme? programme(String id) =>
      _programmes.where((p) => p.id == id).firstOrNull ?? _partyProgrammes.where((p) => p.id == id).firstOrNull;

  /// Programmes of this committee, the committees above it and everything
  /// below it that this person can see: what matters to someone here.
  List<MoProgramme> _around(String unitId) {
    final u = _units[unitId];
    if (u == null) return const [];
    return [
      for (final p in _programmes)
        if (u.ancestors.contains(p.unitId) || (_units[p.unitId]?.ancestors.contains(unitId) ?? false)) p,
    ];
  }

  /// Still to come, soonest first.
  List<MoProgramme> upcomingFor(String unitId) =>
      [for (final p in _around(unitId)) if (p.isOpen) p]..sort((a, b) => a.startsAt.compareTo(b.startsAt));

  /// Held or over, newest first (last 60 days).
  List<MoProgramme> pastFor(String unitId) {
    final from = DateTime.now().subtract(const Duration(days: 60));
    return [
      for (final p in _around(unitId))
        if (!p.isOpen && !p.isCancelled && p.startsAt.isAfter(from)) p,
    ]..sort((a, b) => b.startsAt.compareTo(a.startsAt));
  }

  /// Over and waiting for what happened, where this person can add it.
  List<MoProgramme> needingOutcome(String unitId) =>
      [for (final p in _around(unitId)) if (p.needsOutcome && !p.isMeeting && canLog(p.unitId)) p];

  /// Secretary, president or reporter of [unitId] or above: plans programmes
  /// and adds what happened (the server checks the same).
  bool canLog(String unitId) {
    final u = _units[unitId];
    if (u == null) return false;
    return myRoles.any((r) => r.kind.isOffice && u.ancestors.contains(r.unitId));
  }

  /// In this programme's committee or a unit below it: may answer.
  bool isInvited(MoProgramme p) =>
      myRoles.any((r) => _units[r.unitId]?.ancestors.contains(p.unitId) ?? false);

  /// 'yes', 'no' or null.
  String? myAnswer(MoProgramme p) {
    final id = me?.id;
    if (id == null) return null;
    final a = (_answers[p.id] ?? const <MoAnswer>[]).where((a) => a.personId == id).firstOrNull;
    return a == null ? null : (a.yes ? 'yes' : 'no');
  }

  /// Who answered, for office-bearers (the server shows them only below them).
  List<MoAnswer> answersFor(String programmeId) =>
      [...?_answers[programmeId]]..sort((a, b) => a.name.compareTo(b.name));

  /// A programme of the same type on the same day in this committee already.
  MoProgramme? sameDay(String unitId, String kindKey, DateTime day, {String? except}) => _programmes
      .where((p) =>
          p.id != except &&
          p.unitId == unitId &&
          p.kind == kindKey &&
          !p.isCancelled &&
          p.startsAt.year == day.year &&
          p.startsAt.month == day.month &&
          p.startsAt.day == day.day)
      .firstOrNull;

  /// A programme photo's bytes, for sharing.
  Future<Uint8List?> photoBytes(String path) async {
    try {
      return await _db.storage.from(photoBucket).download(path);
    } catch (_) {
      return null;
    }
  }

  // Posts shared from this phone (Media tab), kept between launches.
  static const _sharedKey = 'mo_shared_posts';
  Set<String>? _shared;

  Future<void> _loadShared() async {
    if (_shared != null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      _shared = {...?prefs.getStringList(_sharedKey)};
    } catch (_) {
      _shared = {};
    }
  }

  bool wasShared(String key) => _shared?.contains(key) ?? false;

  Future<void> markShared(String key) async {
    (_shared ??= {}).add(key);
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = _shared!.toList();
      // Keep the newest few hundred.
      await prefs.setStringList(_sharedKey, list.length > 400 ? list.sublist(list.length - 400) : list);
    } catch (_) {}
  }

  final Map<String, String> _photoUrls = {};

  /// A short-lived link to a programme photo.
  Future<String?> photoUrl(String path) async {
    final cached = _photoUrls[path];
    if (cached != null) return cached;
    try {
      final url = await _db.storage.from(photoBucket).createSignedUrl(path, 60 * 60);
      _photoUrls[path] = url;
      return url;
    } catch (_) {
      return null;
    }
  }

  // -------------------------------------------------------------- party side

  /// Party Area Committees whose DYFI / SFI this person follows, by name.
  List<MoPartyAccess> get partyAccess => _party;
  bool get hasPartyView => _party.isNotEmpty;

  /// One entry per area, in name order.
  List<MoPartyAccess> get partyAreas {
    final seen = <String>{};
    return [for (final a in _party) if (seen.add(a.areaId)) a];
  }

  List<MoPartyAccess> partyOrgsIn(String areaId) => [for (final a in _party) if (a.areaId == areaId) a];

  /// Reads [orgId] in [areaId] in full (office-bearers, outcomes, photos).
  bool partyFull(String areaId, String orgId) =>
      _party.any((a) => a.areaId == areaId && a.orgId == orgId && a.full);

  /// The block / area committees that report to [areaId].
  List<MoUnit> partyTopUnits(String areaId, String orgId) {
    final keys = {for (final l in _levels.values) if (l.orgId == orgId && l.reportsToParty) l.key};
    return [
      for (final u in _units.values)
        if (u.orgId == orgId && u.partyUnitId == areaId && keys.contains(u.levelKey)) u,
    ]..sort((a, b) => a.name.compareTo(b.name));
  }

  /// Programmes of [unitId] and everything below it, as the party side reads
  /// them (newest list from the server).
  List<MoProgramme> partyProgrammesUnder(String unitId) => [
        for (final p in _partyProgrammes)
          if (p.unitId == unitId || (_units[p.unitId]?.ancestors.contains(unitId) ?? false)) p,
      ];

  /// Every programme the party side may see, for the area calendar.
  List<MoProgramme> get partyProgrammes => _partyProgrammes;

  // --------------------------------------------------------------- campaigns

  MoCampaign? campaign(String id) => _campaigns.where((c) => c.id == id).firstOrNull;

  /// Campaigns this committee takes part in (started above it or by it), and
  /// for office-bearers those started by committees below.
  List<MoCampaign> campaignsFor(String unitId) {
    final u = _units[unitId];
    if (u == null) return const [];
    final below = seesBelow(unitId);
    return [
      for (final c in _campaigns)
        if (u.ancestors.contains(c.unitId) || (below && (_units[c.unitId]?.ancestors.contains(unitId) ?? false))) c,
    ]..sort((a, b) {
        if (a.isEnded != b.isEnded) return a.isEnded ? 1 : -1;
        return a.endsOn.compareTo(b.endsOn);
      });
  }

  /// Running on [day] and open to a programme of [unitId].
  List<MoCampaign> campaignsForPlanning(String unitId, DateTime day) {
    final u = _units[unitId];
    if (u == null) return const [];
    return [for (final c in _campaigns) if (c.orgId == u.orgId && u.ancestors.contains(c.unitId) && c.covers(day)) c];
  }

  /// Secretary or president of a committee with blocks / areas below it.
  bool canStartCampaign(String unitId) =>
      hasReportingBelow(unitId) &&
      myRoles.any((r) => r.unitId == unitId && (r.kind == MoRoleKind.secretary || r.kind == MoRoleKind.president));

  /// Members of [unitId] and every unit below it (a number only; office-
  /// bearers of the committee or above). Null when not known to this person.
  int? memberCount(String unitId) {
    if (!seesBelow(unitId) && !canSeeMembers(unitId)) return null;
    var n = 0;
    _memberCounts.forEach((id, c) {
      if (id == unitId || (_units[id]?.ancestors.contains(unitId) ?? false)) n += c;
    });
    return n;
  }

  /// Every committee and unit at [levelKey] below [unitId].
  List<MoUnit> unitsAtLevel(String unitId, String levelKey) => [
        for (final u in _units.values)
          if (u.levelKey == levelKey && u.id != unitId && u.ancestors.contains(unitId)) u,
      ]..sort((a, b) => a.name.compareTo(b.name));

  /// The levels below [unitId]'s children (for "Further down").
  List<MoLevel> levelsFurtherDown(String unitId) {
    final u = _units[unitId];
    final l = u == null ? null : levelOf(u);
    if (l == null) return const [];
    return [
      for (final x in _levels.values)
        if (x.orgId == u!.orgId && x.rank > l.rank + 1) x,
    ]..sort((a, b) => a.rank.compareTo(b.rank));
  }

  /// Members of [unitId] and below whose names this person may see.
  List<MoRole> memberRolesUnder(String unitId) => [
        for (final r in _roles)
          if (r.kind == MoRoleKind.member && (r.unitId == unitId || (_units[r.unitId]?.ancestors.contains(unitId) ?? false))) r,
      ];

  /// Office-bearers of [unitId] and every committee below it.
  List<MoRole> officeUnder(String unitId) => [
        for (final r in _roles)
          if (r.kind.isOffice && (r.unitId == unitId || (_units[r.unitId]?.ancestors.contains(unitId) ?? false))) r,
      ];

  /// A State or district committee: leads blocks / areas, does not report
  /// to the party itself.
  bool isLeadership(String unitId) => hasReportingBelow(unitId) && !isReportingUnit(unitId);

  /// Members' names and phones are seen by the office-bearers of the unit
  /// and of the committee just above it (the server checks the same).
  bool canSeeMembers(String unitId) {
    final u = _units[unitId];
    if (u == null) return false;
    return myRoles.any((r) => r.kind.isOffice && (r.unitId == unitId || r.unitId == u.parentId));
  }

  bool hasReportingBelow(String unitId) =>
      _units.values.any((u) => u.id != unitId && u.ancestors.contains(unitId) && (levelOf(u)?.reportsToParty ?? false));

  /// The blocks / areas below a State or district committee.
  List<MoUnit> reportingBelow(String unitId) => [
        for (final u in _units.values)
          if (u.id != unitId && u.ancestors.contains(unitId) && (levelOf(u)?.reportsToParty ?? false)) u,
      ]..sort((a, b) => a.name.compareTo(b.name));

  List<MoProgramme> campaignProgrammes(String campaignId) {
    final seen = <String>{};
    return [
      for (final p in [..._programmes, ..._partyProgrammes])
        if (p.campaignId == campaignId && !p.isCancelled && seen.add(p.id)) p,
    ]..sort((a, b) => b.startsAt.compareTo(a.startsAt));
  }

  /// Every programme of [unitId] and below that this person can see.
  List<MoProgramme> programmesUnder(String unitId) {
    final seen = <String>{};
    return [
      for (final p in [..._programmes, ..._partyProgrammes])
        if ((p.unitId == unitId || (_units[p.unitId]?.ancestors.contains(unitId) ?? false)) && seen.add(p.id)) p,
    ];
  }

  Future<MoCampaignResults> campaignResults(String id) async {
    try {
      final v = await _db.rpc('mo_campaign_results', params: {'p_id': id});
      return MoCampaignResults(Map<String, dynamic>.from(v as Map));
    } on PostgrestException catch (e) {
      throw MemberActionError(e.code == 'P0001' ? e.message : 'Could not load the results. Please try again.');
    } catch (_) {
      throw const MemberActionError('Could not load the results. Check your connection and try again.');
    }
  }

  static String _day(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> startCampaign({
    required String unitId,
    required String title,
    String description = '',
    String? kind,
    required DateTime starts,
    required DateTime ends,
  }) =>
      _run('mo_start_campaign', {
        'p_unit': unitId,
        'p_title': title,
        'p_description': description,
        'p_kind': kind,
        'p_starts': _day(starts),
        'p_ends': _day(ends),
      });

  Future<void> endCampaign(MoCampaign c) => _run('mo_end_campaign', {'p_id': c.id});

  // ------------------------------------------------- meetings and reports

  /// A block (DYFI) or area (SFI): the committees linked to a party Area
  /// Committee.
  bool isReportingUnit(String unitId) {
    final u = _units[unitId];
    return u != null && (levelOf(u)?.reportsToParty ?? false);
  }

  /// The secretary or president of [unitId]: writes the note after its
  /// meetings (the server checks the same).
  bool canWriteNote(String unitId) => myRoles.any((r) =>
      r.unitId == unitId && (r.kind == MoRoleKind.secretary || r.kind == MoRoleKind.president));

  /// Office-bearers of [unitId] or of the committee just above it: mark
  /// attendance and see who came (the server checks the same).
  bool canMark(String unitId) => canSeeMembers(unitId);

  MoNote? noteFor(String programmeId) => _notes.where((n) => n.programmeId == programmeId).firstOrNull;

  /// Notes of [unitId] and every committee below it, newest first.
  List<MoNote> notesUnder(String unitId, {int days = 200}) {
    final from = DateTime.now().subtract(Duration(days: days));
    return [
      for (final n in _notes)
        if ((n.unitId == unitId || (_units[n.unitId]?.ancestors.contains(unitId) ?? false)) && n.createdAt.isAfter(from)) n,
    ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  /// The latest note of [unitId] itself.
  MoNote? latestNote(String unitId) =>
      ([for (final n in _notes) if (n.unitId == unitId) n]..sort((a, b) => b.createdAt.compareTo(a.createdAt))).firstOrNull;

  /// Help asked by the committees directly below [unitId] (the party's rule:
  /// a request for help goes to the committee directly above), last 30 days.
  List<MoNote> helpFromBelow(String unitId) {
    final from = DateTime.now().subtract(const Duration(days: 30));
    return [
      for (final n in _notes)
        if (n.asksHelp && n.createdAt.isAfter(from) && _units[n.unitId]?.parentId == unitId) n,
    ];
  }

  /// Serious notes anywhere below [unitId], last 30 days.
  List<MoNote> seriousBelow(String unitId) {
    final from = DateTime.now().subtract(const Duration(days: 30));
    return [
      for (final n in _notes)
        if (n.isSerious && n.createdAt.isAfter(from) && n.unitId != unitId && (_units[n.unitId]?.ancestors.contains(unitId) ?? false)) n,
    ];
  }

  /// The last meeting held by [unitId] itself.
  MoProgramme? lastMeeting(String unitId) {
    final list = [for (final p in programmesUnder(unitId)) if (p.unitId == unitId && p.isMeeting && p.isHeld) p]
      ..sort((a, b) => b.startsAt.compareTo(a.startsAt));
    return list.firstOrNull;
  }

  /// This committee's meetings that are over and still need attendance or
  /// the note, where this person can do it.
  List<MoProgramme> meetingsNeedingWork(String unitId) => [
        for (final p in programmesUnder(unitId))
          if (p.unitId == unitId &&
              p.isMeeting &&
              !p.isCancelled &&
              p.startsAt.isBefore(DateTime.now().subtract(const Duration(hours: 1))) &&
              p.startsAt.isAfter(DateTime.now().subtract(const Duration(days: 7))) &&
              ((!p.hasAttendance && canMark(p.unitId)) || (noteFor(p.id) == null && canWriteNote(p.unitId))))
            p,
      ]..sort((a, b) => b.startsAt.compareTo(a.startsAt));

  /// Figures for [unitId] and below over the last [days] days.
  MoStats statsFor(String unitId, {int days = 30}) {
    final now = DateTime.now();
    final from = now.subtract(Duration(days: days));
    final all = [for (final p in programmesUnder(unitId)) if (!p.isCancelled) p];
    final held = [for (final p in all) if (p.isHeld && p.startsAt.isAfter(from) && p.startsAt.isBefore(now)) p];
    final meetings = [for (final p in held) if (p.isMeeting) p];
    final marked = [for (final p in meetings) if (p.hasAttendance) p];
    final units = [for (final u in below(unitId)) if (u.isUnit) u, if (_units[unitId]?.isUnit ?? false) _units[unitId]!];
    final active = {for (final p in held) p.unitId};
    return MoStats(
      meetings: meetings.length,
      meetingsWithAttendance: marked.length,
      came: marked.fold(0, (s, p) => s + (p.attended ?? 0)),
      expected: marked.fold(0, (s, p) => s + (p.expected ?? 0)),
      programmes: held.length - meetings.length,
      tookPart: held.where((p) => !p.isMeeting).fold(0, (s, p) => s + (p.attended ?? 0)),
      comingUp: all.where((p) => p.isOpen).length,
      unitsTotal: units.length,
      unitsActive: units.where((u) => active.contains(u.id)).length,
    );
  }

  /// Committees and units below [unitId] (any depth) with no meeting held in
  /// the last [days] days.
  List<MoUnit> noMeetingBelow(String unitId, {int days = 60}) {
    final from = DateTime.now().subtract(Duration(days: days));
    final met = {
      for (final p in programmesUnder(unitId))
        if (p.isMeeting && p.isHeld && p.startsAt.isAfter(from)) p.unitId,
    };
    // Only committees that are set up (have office-bearers); the others are
    // listed as "without a secretary".
    return [for (final u in below(unitId)) if (!met.contains(u.id) && officeAt(u.id).isNotEmpty) u];
  }

  /// Meetings below [unitId] that are over but were never marked held.
  List<MoProgramme> meetingsNotMarked(String unitId) => [
        for (final p in programmesUnder(unitId))
          if (p.isMeeting && p.isPlanned && p.startsAt.isBefore(DateTime.now().subtract(const Duration(days: 1)))) p,
      ];

  /// Committees below [unitId] with no secretary.
  List<MoUnit> noSecretaryBelow(String unitId) =>
      [for (final u in below(unitId)) if (holder(u.id, MoRoleKind.secretary) == null) u];

  /// Units below [unitId] with nothing held in 30 days.
  List<MoUnit> quietUnitsBelow(String unitId) {
    final from = DateTime.now().subtract(const Duration(days: 30));
    final active = {
      for (final p in programmesUnder(unitId))
        if (p.isHeld && p.startsAt.isAfter(from)) p.unitId,
    };
    return [for (final u in below(unitId)) if (u.isUnit && !active.contains(u.id)) u];
  }

  Future<List<MoAttendee>> attendance(String programmeId) async {
    try {
      final v = await _db.rpc('mo_meeting_attendance', params: {'p_id': programmeId});
      return [for (final r in v as List) MoAttendee.fromRow(Map<String, dynamic>.from(r as Map))];
    } on PostgrestException catch (e) {
      throw MemberActionError(e.code == 'P0001' ? e.message : 'Could not load attendance. Please try again.');
    } catch (_) {
      throw const MemberActionError('Could not load attendance. Check your connection and try again.');
    }
  }

  Future<void> markAttendance(String programmeId, {required List<String> absent, required List<String> leave}) =>
      _run('mo_mark_attendance', {'p_id': programmeId, 'p_absent': absent, 'p_leave': leave});

  Future<void> saveNote(String programmeId,
          {required String mood, String work = '', String issues = '', String help = ''}) =>
      _run('mo_save_note', {'p_id': programmeId, 'p_mood': mood, 'p_work': work, 'p_issues': issues, 'p_help': help});

  // ----------------------------------------------------------------- writing

  Future<void> _run(String function, Map<String, dynamic> params) async {
    try {
      await _db.rpc(function, params: params);
    } on PostgrestException catch (e) {
      throw MemberActionError(e.code == 'P0001' ? e.message : 'Could not save. Please try again.');
    } catch (_) {
      throw const MemberActionError('Could not save. Check your connection and try again.');
    }
    await load();
  }

  // ---------------------------------------------------------- my profile

  static const peopleBucket = 'mass-org-people';

  /// Details of someone in a unit this person leads (or their own).
  Future<MoDetails?> detailsOf(String personId) async {
    try {
      final d = await _db.from('mass_org_person_details').select().eq('person_id', personId).maybeSingle();
      return d == null ? null : MoDetails.fromRow(d);
    } catch (_) {
      return null;
    }
  }

  final Map<String, String> _personPhotos = {};

  /// A short-lived link to a person's photo.
  Future<String?> personPhotoUrl(String path) async {
    final cached = _personPhotos[path];
    if (cached != null) return cached;
    try {
      final url = await _db.storage.from(peopleBucket).createSignedUrl(path, 60 * 60);
      _personPhotos[path] = url;
      return url;
    } catch (_) {
      return null;
    }
  }

  Future<void> updateMyProfile(MoDetails d) => _run('mo_update_my_profile', {
        'p_birth': d.birthDate == null ? null : _day(d.birthDate!),
        'p_gender': d.gender,
        'p_blood': d.bloodGroup,
        'p_occupation': d.occupation,
        'p_education': d.education,
        'p_email': d.email,
        'p_address': d.address,
      });

  /// Uploads a new photo into the person's own folder and uses it.
  Future<void> setMyPhoto(Uint8List bytes) async {
    final id = me?.id;
    if (id == null) throw const MemberActionError('Sign in again and try.');
    final old = me?.photoPath;
    final path = '$id/${DateTime.now().millisecondsSinceEpoch}.jpg';
    try {
      await _db.storage.from(peopleBucket).uploadBinary(
            path,
            bytes,
            fileOptions: const FileOptions(contentType: 'image/jpeg', upsert: true),
          );
    } catch (_) {
      throw const MemberActionError('Could not upload the photo. Check your connection and try again.');
    }
    await _run('mo_set_my_photo', {'p_path': path});
    if (old != null) {
      try {
        await _db.storage.from(peopleBucket).remove([old]);
      } catch (_) {}
    }
  }

  Future<void> removeMyPhoto() async {
    final old = me?.photoPath;
    await _run('mo_set_my_photo', {'p_path': null});
    if (old != null) {
      try {
        await _db.storage.from(peopleBucket).remove([old]);
      } catch (_) {}
    }
  }

  Future<void> addMember(String unitId, {required String name, required String phone, required bool adult}) =>
      _run('mo_add_member', {'p_unit': unitId, 'p_name': name, 'p_phone': phone, 'p_adult': adult});

  Future<void> removeMember(MoRole role) => _run('mo_remove_member', {'p_role': role.id});

  Future<void> setReporter(String unitId, String? personId) =>
      _run('mo_set_reporter', {'p_unit': unitId, 'p_person': personId});

  Future<String?> planProgramme({
    required String unitId,
    required String kind,
    required String title,
    required DateTime startsAt,
    String venue = '',
    String campaign = '',
    String notes = '',
    bool notify = true,
    String? id,
    String? campaignId,
  }) async {
    String? out;
    try {
      out = await _db.rpc('mo_plan_programme', params: {
        'p_unit': unitId,
        'p_kind': kind,
        'p_title': title,
        'p_starts_at': startsAt.toUtc().toIso8601String(),
        'p_venue': venue,
        'p_campaign': campaign,
        'p_notes': notes,
        'p_notify': notify,
        'p_id': id,
        'p_campaign_id': campaignId,
      }) as String?;
    } on PostgrestException catch (e) {
      throw MemberActionError(e.code == 'P0001' ? e.message : 'Could not save. Please try again.');
    } catch (_) {
      throw const MemberActionError('Could not save. Check your connection and try again.');
    }
    await load();
    return out;
  }

  Future<void> respond(MoProgramme p, String? answer) =>
      _run('mo_respond', {'p_programme': p.id, 'p_answer': answer});

  Future<void> cancelProgramme(MoProgramme p, String reason) =>
      _run('mo_cancel_programme', {'p_id': p.id, 'p_reason': reason});

  /// Uploads one photo for [programmeId]; returns its path.
  Future<String> uploadPhoto(String programmeId, Uint8List bytes) async {
    final path = '$programmeId/${const Uuid().v4()}.jpg';
    try {
      await _db.storage.from(photoBucket).uploadBinary(
            path,
            bytes,
            fileOptions: const FileOptions(contentType: 'image/jpeg', upsert: false),
          );
    } catch (_) {
      throw const MemberActionError('Could not upload the photo. Check your connection and try again.');
    }
    return path;
  }

  Future<void> logProgramme(MoProgramme p,
          {required int attended, int? kindCount, String outcome = '', List<String> photos = const []}) =>
      _run('mo_log_programme', {
        'p_id': p.id,
        'p_attended': attended,
        'p_kind_count': kindCount,
        'p_outcome': outcome,
        'p_photos': photos,
      });

  Future<void> setOffice(String unitId, MoRoleKind kind,
          {required String name, required String phone, required bool adult}) =>
      _run('mo_set_office', {
        'p_unit': unitId,
        'p_role': kind.code,
        'p_name': name,
        'p_phone': phone,
        'p_adult': adult,
      });
}
