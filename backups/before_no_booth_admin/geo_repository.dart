import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../l10n/l10n.dart';

import '../backend/backend.dart';
import '../organisation/data/org_repository.dart';
import '../organisation/data/org_session.dart';
import 'geo_models.dart';
import 'voters/voter_demo.dart' show VoterDemo;

/// Booths and wards for the signed-in person, plus what they may change.
///
/// Who may do what (the database checks the same rules):
///   * State office: everything, everywhere.
///   * Local body role (e.g. Nasar, Edappal): edits that local body's wards,
///     SEC stations, booths and roll PDFs; suggests ward–booth links.
///   * Constituency role (e.g. Arif, Thavanur): the same for every local body
///     in the constituency and all its booths. With "can verify" they also
///     mark records verified.
/// What a committee secretary may do with the voters of their branches.
/// People with a voter role (admin, team lead, coordinator) are separate:
/// see [GeoRepository.roles].
class VoterAccess {
  const VoterAccess._()
      : secretary = false,
        unitName = null,
        level = null,
        canLink = false,
        canUpdate = false,
        seesNames = false,
        boothLead = false,
        uploadAcs = const {},
        adminBranches = const [],
        pickBranches = const [],
        booths = const [],
        adminBooths = const [];

  VoterAccess.fromJson(Map<String, dynamic> r)
      : secretary = r['secretary'] as bool? ?? false,
        unitName = r['unit_name'] as String?,
        level = r['level'] as String?,
        canLink = r['can_link'] as bool? ?? false,
        canUpdate = r['can_update'] as bool? ?? false,
        seesNames = r['sees_names'] as bool? ?? true,
        boothLead = r['booth_lead'] as bool? ?? false,
        uploadAcs = {for (final n in (r['upload_acs'] as List? ?? const [])) (n as num).toInt()},
        adminBranches = [
          for (final b in (r['admin_branches'] as List? ?? const []))
            AdminBranch((b as Map)['id'] as String, b['name'] as String? ?? '', b['given_by'] as String?),
        ],
        pickBranches = [
          for (final b in (r['pick_branches'] as List? ?? const []))
            AdminBranch((b as Map)['id'] as String, b['name'] as String? ?? '', null),
        ],
        booths = [
          for (final b in (r['booths'] as List? ?? const []))
            BoothJob(
              (b as Map)['id'] as String,
              (b['part_number'] as num?)?.toInt() ?? 0,
              (b['ac_number'] as num?)?.toInt() ?? 0,
              b['station'] as String? ?? '',
              b['local_body_id'] as String?,
              b['given_by'] as String?,
              shared: b['shared'] as bool? ?? false,
              toSettle: (b['to_settle'] as num?)?.toInt() ?? 0,
              adminId: b['admin_id'] as String?,
              adminName: b['admin_name'] as String?,
            ),
        ],
        adminBooths = [
          for (final b in (r['booth_admin_of'] as List? ?? const []))
            BoothJob(
              (b as Map)['id'] as String,
              (b['part_number'] as num?)?.toInt() ?? 0,
              (b['ac_number'] as num?)?.toInt() ?? 0,
              b['station'] as String? ?? '',
              b['local_body_id'] as String?,
              b['given_by'] as String?,
            ),
        ];

  static const VoterAccess none = VoterAccess._();

  final bool secretary;
  final String? unitName;

  /// 'branch', 'local', 'area' or 'district'.
  final String? level;

  /// A committee above the branch (kept for older screens; linking houses is
  /// now the booth secretary's job, decided booth by booth in the database).
  final bool canLink;

  /// May note house visits: the branch secretary and the booth secretary, each
  /// with one voter admin. The local secretary and those above only look.
  final bool canUpdate;

  /// Sees voter names: branch and local committees, voter admins, booth
  /// secretaries. Area and district secretaries see numbers only.
  final bool seesNames;

  /// A branch secretary: chooses the booth secretary of the booths the branch
  /// picked first.
  final bool boothLead;

  /// Constituency numbers this person may upload rolls for.
  final Set<int> uploadAcs;

  /// Branches a secretary chose this person to look after the voters of.
  final List<AdminBranch> adminBranches;

  /// Branches whose booths this person picks: the branch secretary's own
  /// branch, and for a local secretary branches with no secretary.
  final List<AdminBranch> pickBranches;

  /// Booths this person is booth secretary of: every voter in them.
  final List<BoothJob> booths;

  /// Booths whose booth secretary chose this person as the voter admin: every
  /// voter in them too, but not which branch has which street.
  final List<BoothJob> adminBooths;

  List<BoothJob> get allBooths => [...booths, ...adminBooths];

  /// Has voters by branch: as a secretary, or as a chosen voter admin.
  bool get byBranch => secretary || adminBranches.isNotEmpty;
}

/// A booth someone is booth secretary of.
class BoothJob {
  const BoothJob(this.id, this.partNumber, this.acNumber, this.station, this.localBodyId, this.givenBy,
      {this.shared = false, this.toSettle = 0, this.adminId, this.adminName});

  final String id;
  final int partNumber;
  final int acNumber;
  final String station;
  final String? localBodyId;
  final String? givenBy;

  /// Picked by more than one branch.
  final bool shared;

  /// Streets several branches asked for, still to give to one.
  final int toSettle;

  /// The one voter admin the booth secretary chose, if any.
  final String? adminId;
  final String? adminName;
}

class AdminBranch {
  const AdminBranch(this.id, this.name, this.givenBy);

  final String id;
  final String name;
  final String? givenBy;
}

class GeoRepository extends ChangeNotifier {
  GeoRepository._();

  static final GeoRepository instance = GeoRepository._();

  static const String rollBucket = 'electoral-rolls';
  static const String eciRollPortal = 'https://voters.eci.gov.in/download-eroll?stateCode=S11';

  SupabaseClient get _db => Backend.db;

  bool _loaded = false;
  bool get loaded => _loaded;

  List<GeoRole> _roles = const [];
  VoterAccess _access = VoterAccess.none;

  /// Voter work that comes with being a committee secretary.
  VoterAccess get voterAccess => _access;

  /// Every active role this person may see (all of them for the State office).
  List<GeoRole> _allRoles = const [];
  Map<String, GeoLocalBody> _localBodies = const {};
  Map<String, GeoConstituency> _acs = const {};
  /// Where each local body lies. [partOnly]: a city or town split between
  /// constituencies; such a link gives a constituency role nothing in it.
  List<({String localBodyId, String acId, bool partOnly})> _lbAcs = const [];
  Map<String, GeoWard> _wards = const {};
  Map<String, GeoStation> _stations = const {};
  Map<String, GeoPart> _parts = const {};
  List<GeoSection> _sections = const [];
  Map<String, GeoMapping> _mappings = const {};
  Map<String, GeoRollDoc> _rolls = const {};
  Map<String, GeoSource> _sources = const {};
  Map<String, String> _districts = const {};

  // ------------------------------------------------------------- loading

  /// Every row of a list. The server sends at most 1,000 rows at a time, and
  /// Kerala has 1,034 local bodies.
  Future<List<Map<String, dynamic>>> _all(PostgrestTransformBuilder<PostgrestList> Function() query) async {
    const step = 1000;
    final out = <Map<String, dynamic>>[];
    while (true) {
      final page = await query().range(out.length, out.length + step - 1);
      out.addAll(page);
      if (page.length < step) return out;
    }
  }

  /// Reads everything this person may see. Safe to call again to refresh.
  Future<void> load() async {
    final memberId = OrgSession.instance.memberId;
    final rows = await Future.wait([
      // Old geo_admins rows and the new access grants, in one shape.
      _db.from('geo_roles').select().eq('active', true),
      _all(() => _db
          .from('local_bodies')
          .select('id, district_id, name, name_ml, sec_code, body_type, block, taluk, ward_count')
          .order('id')),
      _db.from('assembly_constituencies').select(),
      _all(() => _db
          .from('local_body_constituencies')
          .select('local_body_id, ac_id, part_only')
          .order('local_body_id')
          .order('ac_id')),
      _all(() => _db.from('wards').select().eq('is_current', true).order('ward_number').order('id')),
      _all(() => _db.from('polling_stations').select().order('station_code').order('id')),
      _all(() => _db.from('ac_polling_parts').select().order('part_number').order('id')),
      _all(() => _db.from('ac_part_sections').select().order('section_number').order('id')),
      _all(() => _db.from('ward_polling_station_mappings').select().order('id')),
      _all(() => _db.from('electoral_roll_documents').select().order('created_at', ascending: false).order('id')),
      _db.from('data_sources').select().order('created_at'),
      _db.from('districts').select('id, name'),
    ]);
    _allRoles = [for (final r in rows[0]) GeoRole.fromRow(r)];
    _roles = [
      for (final r in _allRoles)
        if (memberId == null || r.memberId == memberId) r,
    ];
    _localBodies = {for (final r in rows[1]) r['id'] as String: GeoLocalBody.fromRow(r)};
    _acs = {for (final r in rows[2]) r['id'] as String: GeoConstituency.fromRow(r)};
    _lbAcs = [
      for (final r in rows[3])
        (
          localBodyId: r['local_body_id'] as String,
          acId: r['ac_id'] as String,
          partOnly: r['part_only'] as bool? ?? false,
        ),
    ];
    _wards = {for (final r in rows[4]) r['id'] as String: GeoWard.fromRow(r)};
    _stations = {for (final r in rows[5]) r['id'] as String: GeoStation.fromRow(r)};
    _parts = {for (final r in rows[6]) r['id'] as String: GeoPart.fromRow(r)};
    _sections = [for (final r in rows[7]) GeoSection.fromRow(r)];
    _mappings = {for (final r in rows[8]) r['id'] as String: GeoMapping.fromRow(r)};
    _rolls = {for (final r in rows[9]) r['id'] as String: GeoRollDoc.fromRow(r)};
    _sources = {for (final r in rows[10]) r['id'] as String: GeoSource.fromRow(r)};
    _districts = {for (final r in rows[11]) r['id'] as String: r['name'] as String};
    try {
      _access = VoterAccess.fromJson((await _db.rpc('voter_my_access') as Map).cast<String, dynamic>());
    } catch (e) {
      debugPrint('voter_my_access: $e');
    }
    _loaded = true;
    notifyListeners();
  }

  /// Only the person's own roles, before the rest is loaded (used at login).
  Future<bool> hasRole(String memberId) async {
    final rows = await _db
        .from('geo_roles')
        .select('id')
        .eq('member_id', memberId)
        .eq('active', true)
        .limit(1);
    return rows.isNotEmpty;
  }

  void clear() {
    _loaded = false;
    _access = VoterAccess.none;
    _roles = const [];
    _allRoles = const [];
    _localBodies = const {};
    _acs = const {};
    _lbAcs = const [];
    _wards = const {};
    _stations = const {};
    _parts = const {};
    _sections = const [];
    _mappings = const {};
    _rolls = const {};
    _sources = const {};
    _districts = const {};
    notifyListeners();
  }

  // -------------------------------------------------------------- rights

  bool get _isOffice => OrgRepository.instance.isStateOffice(OrgSession.instance.memberId);

  List<GeoRole> get roles => _roles;

  /// Someone's Booths & wards roles (the State office sees everyone's).
  List<GeoRole> rolesOf(String memberId) => [for (final r in _allRoles) if (r.memberId == memberId) r];

  /// Ids of everyone with a Booths & wards role.
  Set<String> get roleHolders => {for (final r in _allRoles) r.memberId};

  /// "Edappal (grama panchayat)" or "47 Thavanur".
  String roleAreaName(GeoRole r) {
    if (r.localBodyId != null) return localBody(r.localBodyId)?.name ?? tr('Local body');
    final ac = constituency(r.acId);
    return ac == null ? tr('Constituency') : '${ac.number} ${ac.name}';
  }

  /// All local bodies and constituencies.
  List<GeoLocalBody> get allLocalBodies => _localBodies.values.toList()..sort((a, b) => a.name.compareTo(b.name));
  List<GeoConstituency> get allConstituencies => _acs.values.toList()..sort((a, b) => a.number.compareTo(b.number));

  /// Shows the Voters tab: voter roles, every committee secretary, the voter
  /// admins they choose, and the State office.
  bool get hasAccess => _roles.isNotEmpty || _isOffice || _access.byBranch || _access.allBooths.isNotEmpty;

  /// Family events are for those close to the families: branch and local
  /// secretaries, voter admins, and the electoral admin of one panchayat.
  /// Nobody above the local committee (the database checks the same).
  bool get seesFamilyEvents =>
      _access.allBooths.isNotEmpty ||
      _access.level == 'branch' ||
      _access.level == 'local' ||
      _access.adminBranches.isNotEmpty ||
      _roles.any((r) => r.localBodyId != null);

  /// May note house visits and change families: the branch secretary and the
  /// booth secretary, each with one voter admin. The local secretary, those
  /// above and electoral admins only look (the database refuses their
  /// changes). The State office tries it out on the demo voters only.
  bool get canUpdateVoters => _access.canUpdate || (_isOffice && VoterDemo.instance.active);

  /// Voter names, lists and families; false: numbers and charts only (area and
  /// district secretaries). The database checks the same.
  bool get seesVoterNames => _access.seesNames || _isOffice || _roles.isNotEmpty;

  /// Looks after the roll and nothing else: linking houses comes first for them.
  bool get isElectoralAdmin => _roles.isNotEmpty && !canUpdateVoters && !_access.secretary;

  /// May report a suspicious vote and decide on duplicates: the same people,
  /// and the electoral admins, whose work is the roll.
  bool get canCheckRoll => canUpdateVoters || _roles.isNotEmpty || _isOffice;

  /// May mark something verified somewhere.
  bool get isVerifier => _isOffice || _roles.any((r) => r.canVerify);

  Set<String> _acScope(bool verify) => _isOffice
      ? _acs.keys.toSet()
      : {
          for (final r in _roles)
            if (r.acId != null && (r.canVerify || !verify)) r.acId!,
        };

  Set<String> _lbScope(bool verify) {
    if (_isOffice) return _localBodies.keys.toSet();
    final acs = _acScope(verify);
    return {
      for (final r in _roles)
        if (r.localBodyId != null && (r.canVerify || !verify)) r.localBodyId!,
      for (final l in _lbAcs)
        if (!l.partOnly && acs.contains(l.acId)) l.localBodyId,
    };
  }

  bool canEditLocalBody(String id) => _lbScope(false).contains(id);
  bool canVerifyLocalBody(String id) => _lbScope(true).contains(id);

  bool _partIn(GeoPart p, bool verify) =>
      _acScope(verify).contains(p.acId) ||
      (p.localBodyId != null && _lbScope(verify).contains(p.localBodyId));

  bool canEditPart(GeoPart p) => _partIn(p, false);
  bool canVerifyPart(GeoPart p) => _partIn(p, true);

  /// New booths can be added in a constituency role, or for a local body.
  bool canAddBoothIn(String acId) => _acScope(false).contains(acId) || _lbScope(false).isNotEmpty;

  /// The whole constituency, not only one panchayat in it.
  bool canAddBoothAnywhereIn(String acId) => _acScope(false).contains(acId);

  bool canEditMapping(GeoMapping m) {
    final w = _wards[m.wardId];
    final p = _parts[m.partId];
    return (w != null && canEditLocalBody(w.localBodyId)) || (p != null && canEditPart(p));
  }

  bool canVerifyMapping(GeoMapping m) {
    final w = _wards[m.wardId];
    final p = _parts[m.partId];
    return (w != null && canVerifyLocalBody(w.localBodyId)) || (p != null && canVerifyPart(p));
  }

  /// "Edappal" or "Thavanur constituency": the areas this person looks after.
  List<String> get areaNames {
    if (_isOffice) return const ['All of Kerala'];
    return [
      for (final r in _roles)
        if (r.localBodyId != null)
          _localBodies[r.localBodyId]?.name ?? 'Local body'
        else
          '${_acs[r.acId]?.name ?? 'Assembly'} constituency',
    ];
  }

  // ------------------------------------------------------------- reading

  List<GeoLocalBody> get localBodiesInScope {
    final scope = _lbScope(false);
    return _localBodies.values.where((l) => scope.contains(l.id)).toList()
      ..sort((a, b) => a.name.compareTo(b.name));
  }

  List<GeoConstituency> get constituenciesInScope {
    final scope = _acScope(false);
    final viaLocalBody = {
      for (final l in _lbAcs)
        if (_lbScope(false).contains(l.localBodyId)) l.acId,
    };
    return _acs.values
        .where((a) => scope.contains(a.id) || viaLocalBody.contains(a.id))
        .toList()
      ..sort((a, b) => a.number.compareTo(b.number));
  }

  /// Every local body lying in a constituency, split cities included.
  List<GeoLocalBody> localBodiesOf(String acId) => [
        for (final l in _lbAcs)
          if (l.acId == acId && _localBodies[l.localBodyId] != null) _localBodies[l.localBodyId]!,
      ]..sort((a, b) => a.name.compareTo(b.name));

  /// "Grama Panchayat · Ernakulam": tells apart places with the same name.
  String localBodyDetail(GeoLocalBody lb) =>
      [lb.bodyType, _districts[lb.districtId]].whereType<String>().join(' · ');

  /// Local bodies whose English or Malayalam name has [query] in it.
  static bool localBodyMatches(GeoLocalBody lb, String query) =>
      lb.name.toLowerCase().contains(query) || (lb.nameMl ?? '').contains(query);

  GeoLocalBody? localBody(String? id) => id == null ? null : _localBodies[id];
  GeoConstituency? constituency(String? id) => id == null ? null : _acs[id];
  GeoConstituency? constituencyByNumber(int number) => _acs.values.where((a) => a.number == number).firstOrNull;

  /// "Ernakulam" for a constituency in that district.
  String? districtOf(GeoConstituency? ac) => _districts[ac?.districtId];
  GeoWard? ward(String id) => _wards[id];
  GeoPart? part(String id) => _parts[id];
  GeoSource? source(String? id) => id == null ? null : _sources[id];
  List<GeoSource> get sources => _sources.values.toList();

  List<GeoConstituency> constituenciesOf(String localBodyId) => [
        for (final l in _lbAcs)
          if (l.localBodyId == localBodyId && _acs[l.acId] != null) _acs[l.acId]!,
      ];

  List<GeoWard> wardsOf(String localBodyId) =>
      _wards.values.where((w) => w.localBodyId == localBodyId).toList()
        ..sort((a, b) => a.number.compareTo(b.number));

  List<GeoStation> stationsOf(String wardId) =>
      _stations.values.where((s) => s.wardId == wardId).toList()
        ..sort((a, b) => a.code.compareTo(b.code));

  int stationCountIn(String localBodyId) {
    final ids = {for (final w in wardsOf(localBodyId)) w.id};
    return _stations.values.where((s) => ids.contains(s.wardId)).length;
  }

  /// Booths this person may see: in their constituencies or local bodies.
  List<GeoPart> boothsIn(String acId) {
    final lbs = _lbScope(false);
    final whole = _acScope(false).contains(acId);
    return _parts.values
        .where((p) => p.acId == acId && (whole || lbs.contains(p.localBodyId)))
        .toList()
      ..sort((a, b) => a.partNumber.compareTo(b.partNumber));
  }

  List<GeoPart> boothsOfLocalBody(String localBodyId) =>
      _parts.values.where((p) => p.localBodyId == localBodyId).toList()
        ..sort((a, b) => a.partNumber.compareTo(b.partNumber));

  List<GeoSection> sectionsOf(String partId) =>
      _sections.where((s) => s.partId == partId).toList()
        ..sort((a, b) => a.number.compareTo(b.number));

  List<GeoMapping> linksOfWard(String wardId) =>
      _mappings.values.where((m) => m.wardId == wardId && m.status != GeoStatus.rejected).toList();

  List<GeoMapping> linksOfBooth(String partId) =>
      _mappings.values.where((m) => m.partId == partId && m.status != GeoStatus.rejected).toList();

  /// Roll PDFs for a booth, newest first.
  List<GeoRollDoc> rollsOf(String partId) =>
      _rolls.values.where((r) => r.partId == partId).toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  GeoRollDoc? latestRoll(String partId) => rollsOf(partId).firstOrNull;

  /// Everything the person may verify that is not verified yet.
  List<GeoReviewItem> get reviewQueue {
    final out = <GeoReviewItem>[];
    for (final w in _wards.values) {
      if (w.status.needsReview && canVerifyLocalBody(w.localBodyId)) {
        out.add(GeoReviewItem(
          kind: GeoItemKind.ward,
          id: w.id,
          title: 'Ward ${w.number} · ${w.name}',
          subtitle: _localBodies[w.localBodyId]?.name ?? '',
          status: w.status,
          wardId: w.id,
        ));
      }
    }
    for (final s in _stations.values) {
      final w = _wards[s.wardId];
      if (w != null && s.status.needsReview && canVerifyLocalBody(w.localBodyId)) {
        out.add(GeoReviewItem(
          kind: GeoItemKind.station,
          id: s.id,
          title: 'Polling station ${s.code} · ${w.name}',
          subtitle: s.building ?? s.name,
          status: s.status,
          wardId: w.id,
        ));
      }
    }
    for (final p in _parts.values) {
      if (p.status.needsReview && canVerifyPart(p)) {
        out.add(GeoReviewItem(
          kind: GeoItemKind.booth,
          id: p.id,
          title: 'Booth ${p.partNumber}',
          subtitle: p.title,
          status: p.status,
          partId: p.id,
        ));
      }
    }
    for (final m in _mappings.values) {
      final w = _wards[m.wardId];
      final p = _parts[m.partId];
      if (w != null && p != null && m.status.needsReview && canVerifyMapping(m)) {
        out.add(GeoReviewItem(
          kind: GeoItemKind.link,
          id: m.id,
          title: 'Ward ${w.number} ${w.name} ↔ Booth ${p.partNumber}',
          subtitle: p.title,
          status: m.status,
          detail: m.evidence,
          wardId: w.id,
        ));
      }
    }
    for (final r in _rolls.values) {
      final p = _parts[r.partId];
      if (p != null && r.status.needsReview && canVerifyPart(p)) {
        out.add(GeoReviewItem(
          kind: GeoItemKind.roll,
          id: r.id,
          title: 'Roll PDF · Booth ${p.partNumber}',
          subtitle: '${r.rollType} · ${r.language}',
          status: r.status,
          partId: p.id,
        ));
      }
    }
    return out;
  }

  // ------------------------------------------------------------- writing
  //
  // Each change is saved, then everything is read again so the screens show
  // what the database really holds. Errors go back to the screen.

  static String _table(GeoItemKind kind) => switch (kind) {
        GeoItemKind.ward => 'wards',
        GeoItemKind.station => 'polling_stations',
        GeoItemKind.booth => 'ac_polling_parts',
        GeoItemKind.link => 'ward_polling_station_mappings',
        GeoItemKind.roll => 'electoral_roll_documents',
      };

  /// Marks a record verified or rejected (verifiers), or back to not checked.
  /// A ward–booth link needs the official source that confirms it.
  Future<void> setStatus(GeoItemKind kind, String id, GeoStatus status, {String? sourceId}) async {
    final values = <String, dynamic>{'status': status.db};
    if (kind == GeoItemKind.link && sourceId != null) values['source_id'] = sourceId;
    await _db.from(_table(kind)).update(values).eq('id', id);
    await load();
  }

  /// Saves the ward's Malayalam name. Someone who cannot verify sends a
  /// verified ward back for checking.
  Future<void> setWardNameMl(GeoWard ward, String nameMl) async {
    final values = <String, dynamic>{'ward_name_ml': nameMl.trim().isEmpty ? null : nameMl.trim()};
    if (ward.status == GeoStatus.verified && !canVerifyLocalBody(ward.localBodyId)) {
      values['status'] = GeoStatus.unverified.db;
    }
    await _db.from('wards').update(values).eq('id', ward.id);
    await load();
  }

  /// Suggests that a ward's voters vote at a booth (or several booths).
  Future<void> suggestLink(String wardId, String partId, String evidence) async {
    await _db.from('ward_polling_station_mappings').upsert({
      'ward_id': wardId,
      'ac_part_id': partId,
      'status': GeoStatus.candidate.db,
      'evidence': evidence.trim(),
    }, onConflict: 'ward_id,ac_part_id');
    await load();
  }

  Future<void> addBooth({
    required String acId,
    required int partNumber,
    required String nameMl,
    String? nameEn,
    String? localBodyId,
  }) async {
    await _db.from('ac_polling_parts').insert({
      'ac_id': acId,
      'part_number': partNumber,
      'polling_station_number': partNumber,
      'polling_station_name_ml': nameMl.trim(),
      if (nameEn != null && nameEn.trim().isNotEmpty) 'polling_station_name_en': nameEn.trim(),
      'local_body_id': localBodyId,
      'status': GeoStatus.unverified.db,
    });
    await load();
  }

  /// Adds an official source (title and link) that a verifier can cite.
  Future<String> addSource({required String title, required String publisher, String? url}) async {
    final row = await _db
        .from('data_sources')
        .insert({
          'code': 'APP_${DateTime.now().millisecondsSinceEpoch}',
          'title': title.trim(),
          'publisher': publisher.trim(),
          if (url != null && url.trim().isNotEmpty) 'url': url.trim(),
          'accessed_on': DateTime.now().toIso8601String().substring(0, 10),
        })
        .select('id')
        .single();
    await load();
    return row['id'] as String;
  }

  /// Uploads an official roll PDF for a booth with its cover details and
  /// totals. Returns true when it is an Election Commission roll for this
  /// booth, which is then queued so its voters are added automatically.
  Future<bool> addRoll({
    required GeoPart part,
    required Uint8List bytes,
    required String fileName,
    required int revisionYear,
    required String rollType,
    required String language,
    int? male,
    int? female,
    int? thirdGender,
    DateTime? publishedDate,
  }) async {
    final ac = _acs[part.acId];
    final safeName = fileName.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final path = '${ac?.number ?? 'ac'}/${part.partNumber}/$safeName';
    await _db.storage.from(rollBucket).uploadBinary(
          path,
          bytes,
          fileOptions: const FileOptions(contentType: 'application/pdf'),
        );
    final total = (male == null && female == null && thirdGender == null)
        ? null
        : (male ?? 0) + (female ?? 0) + (thirdGender ?? 0);
    await _db.from('electoral_roll_documents').insert({
      'ac_part_id': part.id,
      'revision_year': revisionYear,
      'roll_type': rollType.trim(),
      'language': language,
      'with_images': true,
      'file_name': fileName,
      'storage_path': path,
      'source_url': eciRollPortal,
      'electors_male': male,
      'electors_female': female,
      'electors_third_gender': thirdGender,
      'electors_total': total,
      if (publishedDate != null) 'published_date': publishedDate.toIso8601String().substring(0, 10),
      'status': GeoStatus.unverified.db,
    });
    // An Election Commission roll for this booth: queue it so the voters load too.
    final named = RegExp(r'^\d{4}-(?:[A-Z]+-)?EROLLGEN-S11-(\d+)-.*-(\d+)-W[IO]\.pdf$').firstMatch(fileName);
    final queued =
        named != null && int.parse(named.group(1)!) == ac?.number && int.parse(named.group(2)!) == part.partNumber;
    if (queued) {
      await _db.from('roll_import_jobs').insert({
        'ac_number': ac!.number,
        'part_number': part.partNumber,
        'file_name': fileName,
        'storage_path': path,
      });
    }
    await load();
    return queued;
  }

  /// A short-lived link to open an uploaded roll PDF.
  Future<String?> rollLink(GeoRollDoc roll) async {
    final path = roll.storagePath;
    if (path == null) return roll.sourceUrl;
    return _db.storage.from(rollBucket).createSignedUrl(path, 600);
  }
}
