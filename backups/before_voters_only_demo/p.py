import re,os,shutil
D='lib/geography/voters/'
def r(s,a,b,n=1):
    assert s.count(a)==n,(a[:90],s.count(a)); return s.replace(a,b)
def rd(f): return open(D+f,encoding='utf-8').read()
def wr(f,s): open(D+f,'w',encoding='utf-8').write(s)
# ---- labels and switch away
shutil.copy('backups/before_voters_demo_all/voter_update_screen.dart',D+'voter_update_screen.dart')
shutil.copy('backups/before_voters_demo_all/geo_ui.dart','lib/geography/geo_ui.dart')
for f in sorted(os.listdir(D)):
    if not f.endswith('.dart') or f=='voter_demo_bar.dart': continue
    s=o=rd(f)
    s=re.sub(r"^ *tag: const DemoTag\(\),\n","",s,flags=re.M)
    s=re.sub(r"^ *const DemoTag\(\),\n","",s,flags=re.M)
    s=re.sub(r"^ *actions: const \[DemoTag\(\)(, SizedBox\(width: 16\))?\],\n","",s,flags=re.M)
    s=re.sub(r",\n *actions: const \[DemoTag\(\)\]\)",")",s)
    s=re.sub(r"^import 'voter_demo_bar\.dart'[^\n]*\n","",s,flags=re.M)
    s=s.replace("              const Padding(padding: EdgeInsets.fromLTRB(20, 0, 12, 0), child: VoterDemoLine()),\n","")
    if s!=o: wr(f,s)
os.rename(D+'voter_demo_bar.dart','backups/before_voters_only_demo/voter_demo_bar_removed.dart')
# ---- direct calls now go the one way
for f in ['booth_pick_screens.dart','voter_people_screens.dart','polling_day_screen.dart']:
    s=rd(f)
    s=re.sub(r"Backend\.db\.rpc\(","voterRpc(",s)
    s=re.sub(r"^import '../../backend/backend\.dart';\n","",s,flags=re.M)
    i=[m.end() for m in re.finditer(r"^import '[^']+'.*;\n",s,re.M)][-1]
    s=s[:i]+"import 'voter_demo.dart' show voterRpc;\n"+s[i:]
    wr(f,s)
# ---- dashboard: the booth's own cards too
s=rd('voter_dashboard_screen.dart')
s=r(s,"    // A demo booth is not in the database: nothing to ask it.\n    if (part != null && !VoterDemo.instance.active) {","    if (part != null) {")
s=s.replace("import 'voter_demo.dart' show VoterDemo, voterRpc;","import 'voter_demo.dart' show voterRpc;")
wr('voter_dashboard_screen.dart',s)
# ---- tab
s=rd('voters_tab.dart')
s=r(s,"  void initState() {\n    super.initState();\n    VoterDemo.instance.addListener(_switched);\n","  void initState() {\n    super.initState();\n")
i=s.index("  @override\n  void dispose() {\n    VoterDemo.instance.removeListener(_switched);");j=s.index("  Future<void> _load() async {",i)
s=s[:i]+s[j:]
s=r(s,"        // Setting up booths and people is for the real page only.\n","")
s=s.replace("_access.pickBranches.isNotEmpty && !_demo)","_access.pickBranches.isNotEmpty)")
s=s.replace("_access.booths.isNotEmpty && !_demo)","_access.booths.isNotEmpty)")
s=s.replace("_access.level == 'branch' && !_demo)","_access.level == 'branch')")
s=s.replace("_access.boothLead && !_demo)","_access.boothLead)")
s=r(s,"        if (!_branchOnly && !_demo)","        // Uploading a real roll waits for the live version.\n        if (!_branchOnly && !_demo)")
for k in ['mine','weeks','picture','tree']:
    s=s.replace("ValueKey('%s-$_demo')"%k,"const ValueKey('%s')"%k)
wr('voters_tab.dart',s)
# ---- state view
s=rd('state_voters_view.dart')
s=re.sub(r"^ *VoterDemo\.instance\.(add|remove)Listener\(_switched\);\n","",s,flags=re.M)
wr('state_voters_view.dart',s)
# ---- demo
s=rd('voter_demo.dart')
s=r(s,"  if (demo.active) return demo._answer","  if (demo.active) return demo._answer")
s=r(s,"  await demo.ready();\n  if (demo.active)","  if (demo.active)")
i=s.index("class VoterDemo extends ChangeNotifier {");j=s.index("  static const _noChange =",i)
s=s[:i]+"""class VoterDemo {
  VoterDemo._();

  static final VoterDemo instance = VoterDemo._();

  /// Everything is demo until the live version: [AppFeatures.voterDemo] is the
  /// one place that decides, for everyone alike.
  bool get active => AppFeatures.voterDemo && OrgSession.instance.memberId != null;

  /// For changes that do not go through [voterRpc] (a photo).
  Future<void> refuseChange() async {
    if (active) throw _noChange;
  }

"""+s[j:]
s=re.sub(r"message: 'This is demo data\. Nothing is changed\.'","message: 'This will work with the real voters list.'",s)
s=s.replace("import 'package:shared_preferences/shared_preferences.dart';\n","")
s=r(s,"      case 'voter_overview_wards' ||\n","""      case 'branch_booth_choices':
        return _choices(p['p_branch'] as String, p['p_search'] as String?);
      case 'branch_booth_pick':
        return _pick(p['p_branch'] as String, p['p_part'] as String, (p['p_sections'] as List?)?.cast<int>());
      case 'branch_booth_drop':
        return _drop(p['p_branch'] as String, p['p_part'] as String);
      case 'booth_split':
        return _split(p['p_part'] as String);
      case 'booth_section_set':
        final b = _byId[p['p_part']];
        if (b != null) {
          _settled['${b.id}/${p['p_section']}'] = p['p_branch'] as String;
          _applyPicks();
        }
        return null;
      case 'branch_voter_admin_list':
        return _adminList();
      case 'access_give':
        for (final id in p['p_places'] as List? ?? const []) {
          _admins['$id'] = (p['p_member'] as String?, DateTime.now());
        }
        return null;
      case 'access_remove':
        _admins['${p['p_id']}'.replaceFirst('demo-grant:', '')] = (null, DateTime.now());
        return null;
      case 'booth_secretary_list':
        return _secretaryList();
      case 'booth_secretary_set':
        _secretaries[p['p_part'] as String] = p['p_member'] as String?;
        return null;
      case 'booth_secretary_remove':
        _secretaries[p['p_part'] as String] = null;
        return null;
      case 'booth_poll':
        return _poll(p);
      case 'voter_mark_voted':
        final id = p['p_voter_id'] as String;
        p['p_voted'] == true ? _voted[id] = DateTime.now() : _voted.remove(id);
        return null;
      case 'voter_overview_wards' ||
""")
s=r(s,"    _notes.clear();\n    _nodes.clear();\n    _home = null;\n    final repo","    for (final m in [_notes, _nodes, _cache, _picks, _settled, _admins, _secretaries, _voted]) {\n      m.clear();\n    }\n    for (final b in _all) {\n      b.only = null;\n    }\n    _home = null;\n    final repo")
s=r(s,"  List<_Booth> _mine = const [];\n","  List<_Booth> _mine = const [];\n")
s=r(s,"    final p = _cache.remove(b.id) ?? _People(b);","    final p = _cache.remove(b.id) ?? (_People(b)..keep(b.only));")
# counts of a part of a booth
i=s.index("  /// A booth's numbers with what was noted in the demo, so a visit moves them.");j=s.index("  /// Voters first visited during the demo.",i)
s=s[:i]+"""  /// A booth's numbers with what was noted in the demo, so a visit moves them;
  /// only the branch's streets where it has not the whole booth.
  Map<String, dynamic> _overviewOf(_Booth b) {
    if (b.only == null && (_notes.isEmpty || !_touched(b))) return b.overview;
    final people = _people(b);
    final v = [for (final raw in people.voters) _noted(raw)];
    int n(bool Function(Map<String, dynamic>) f) => v.where(f).length;
    return {
      ...b.overview,
      'total': v.length,
      'men': n((x) => x['gender'] == 'male'),
      'women': n((x) => x['gender'] == 'female'),
      'first_time': n((x) => (x['age'] as int) <= 21),
      'seniors': n((x) => (x['age'] as int) >= 60),
      'households': people.houses.length,
      'updated': n((x) => x['updated_at'] != null),
      for (final l in const ['supporter', 'leaning_us', 'undecided', 'leaning_away', 'opposed'])
        l: n((x) => x['leaning'] == l),
      for (final st in const ['abroad', 'away', 'shifted', 'married', 'died']) st: n((x) => x['status'] == st),
      for (final nd in const ['transport', 'home_vote', 'correction', 'follow_up'])
        nd: n((x) => (x['needs'] as List? ?? const []).contains(nd)),
    };
  }

  // ------------------------------------------------- booths, admins, polling

  /// The booths a branch picked, as long as the app is open.
  final Map<String, List<_Pick>> _picks = {};

  /// 'booth/street' -> the branch the booth secretary gave it to.
  final Map<String, String> _settled = {};
  final Map<String, (String?, DateTime)> _admins = {};
  final Map<String, String?> _secretaries = {};
  final Map<String, DateTime> _voted = {};

  static const _streetNames = ['School Road', 'Library Road', 'Market Road', 'Canal Road'];
  static const _streets = [1, 2, 3, 4];

  /// What a branch has: at first the booths of its place in the tree.
  List<_Pick> _picksOf(String branch) => _picks.putIfAbsent(
      branch, () => [for (final b in _nodeOf(branch)?.booths ?? const <_Booth>[]) _Pick(b.id, null, first: true)]);

  String _branchName(String id) => _nodes[id]?.name ?? '';

  /// Another, made-up branch that has the booth already; some have none yet.
  (String, String, Set<int>?)? _neighbour(_Booth b) {
    if (_picks.values.any((l) => l.any((x) => x.first && x.booth == b.id))) return null;
    if (b.number % 3 == 0) return null;
    return ('demo-branch-${b.id}', '${_places[b.number % _places.length]} Branch', b.number % 3 == 1 ? null : {1, 2});
  }

  /// Everyone who asked for a street, who came first first.
  List<(String, String)> _claims(_Booth b, int street) {
    final mine = [
      for (final e in _picks.entries)
        for (final x in e.value)
          if (x.booth == b.id && (x.streets?.contains(street) ?? true)) (x.first, e.key),
    ];
    final other = _neighbour(b);
    return [
      for (final m in mine) if (m.$1) (m.$2, _branchName(m.$2)),
      if (other != null && (other.$3?.contains(street) ?? true)) (other.$1, other.$2),
      for (final m in mine) if (!m.$1) (m.$2, _branchName(m.$2)),
    ];
  }

  String? _ownerOf(_Booth b, int street) => _settled['${b.id}/$street'] ?? _claims(b, street).firstOrNull?.$1;

  bool _toSettle(_Booth b, int street) => _claims(b, street).length > 1 && !_settled.containsKey('${b.id}/$street');

  /// After a pick: the branch's voters are those of the streets it has now.
  void _applyPicks() {
    for (final e in _picks.entries) {
      final old = _nodes[e.key];
      if (old == null) continue;
      final booths = <_Booth>[];
      for (final x in e.value) {
        final b = _byId[x.booth];
        if (b == null) continue;
        final own = {for (final s in _streets) if (_ownerOf(b, s) == e.key) s};
        final only = own.length == _streets.length ? null : own;
        _cache.remove(b.id);
        b.only = only;
        if (own.isNotEmpty) booths.add(b);
      }
      final node = _Node(old.id, old.name, old.level, booths);
      _nodes[old.id] = node;
      if (_home?.id == old.id) {
        _home = node;
        _mine = booths;
      } else if (_home?.under case final under?) {
        _home!.under = [for (final n in under) n.id == node.id ? node : n];
      }
    }
    _checked = [for (final b in _mine) if (b.dups > 0) b];
  }

  /// Street by street, over the whole booth.
  List<Map<String, dynamic>> _streetsOf(_Booth b) {
    final whole = b.only == null ? _people(b) : _People(b);
    final voters = <int, int>{}, houses = <int, Set<String>>{};
    for (final v in whole.voters) {
      final s = v['section_number'] as int;
      voters[s] = (voters[s] ?? 0) + 1;
      houses.putIfAbsent(s, () => {}).add(v['household_id'] as String);
    }
    return [
      for (final s in _streets)
        {'number': s, 'name': _streetNames[s - 1], 'voters': voters[s] ?? 0, 'houses': houses[s]?.length ?? 0},
    ];
  }

  Future<List<Map<String, dynamic>>> _choices(String branch, String? search) async {
    final picks = _picksOf(branch);
    final mine = [for (final x in picks) if (_byId[x.booth] case final b?) b];
    final q = (search ?? '').trim().toLowerCase();
    final at = mine.firstOrNull ?? _mine.firstOrNull ?? _all.first;
    final near = q.isEmpty
        ? ([for (final b in _all) if (b.ac.number == at.ac.number) b]
              ..sort((a, b) => (a.number - at.number).abs().compareTo((b.number - at.number).abs())))
            .take(16)
        : [
            for (final b in _all)
              if (b.districtName == at.districtName && ('${b.number}' == q || b.station.toLowerCase().contains(q))) b,
          ].take(16);
    final list = [...mine, for (final b in near.toList()..sort((a, b) => a.number.compareTo(b.number))) if (!mine.contains(b)) b];
    final out = <Map<String, dynamic>>[];
    for (final (i, b) in list.indexed) {
      if (i % 3 == 2) await Future<void>.delayed(Duration.zero);
      final own = picks.where((x) => x.booth == b.id).firstOrNull;
      final other = _neighbour(b);
      out.add({
        'part_id': b.id, 'part_number': b.number, 'ac_number': b.ac.number, 'station': b.station,
        'local_body': b.body?.name, 'mine': own != null, 'my_sections': own?.streets?.toList(),
        'voters': b.total, 'houses': b.households, 'sections': _streetsOf(b),
        'others': [if (other != null) {'id': other.$1, 'name': other.$2, 'sections': other.$3?.toList()}],
        'to_settle': own == null ? 0 : _streets.where((s) => _toSettle(b, s)).length,
        'has_secretary': b.number % 4 != 0,
      });
    }
    return out;
  }

  Map<String, dynamic> _pick(String branch, String part, List<int>? streets) {
    final b = _byId[part];
    if (b == null) throw _noChange;
    final l = _picksOf(branch);
    final i = l.indexWhere((x) => x.booth == b.id);
    final now = _Pick(b.id, streets?.toSet(), first: i >= 0 && l[i].first);
    i >= 0 ? l[i] = now : l.add(now);
    _applyPicks();
    return {'to_settle': _streets.where((s) => _toSettle(b, s)).length, 'shared': _neighbour(b) != null};
  }

  void _drop(String branch, String part) {
    final id = _byId[part]?.id;
    _picksOf(branch).removeWhere((x) => x.booth == id);
    if (_byId[part] case final b?) {
      _cache.remove(b.id);
      b.only = null;
    }
    _applyPicks();
  }

  Map<String, dynamic>? _split(String part) {
    final b = _byId[part];
    if (b == null) return null;
    final access = GeoRepository.instance.voterAccess;
    final canPick = {for (final x in access.pickBranches) x.id};
    for (final id in canPick) {
      _picksOf(id);
    }
    final streets = _streetsOf(b);
    int sum(String key, bool Function(int) f) =>
        streets.where((s) => f(s['number'] as int)).fold(0, (a, s) => a + (s[key] as int));
    final all = <String, String>{for (final s in _streets) for (final (id, name) in _claims(b, s)) id: name};
    return {
      'part_id': b.id, 'part_number': b.number, 'station': b.station, 'local_body': b.body?.name,
      'can_settle': access.booths.any((x) => _byId[x.id]?.id == b.id) ||
          OrgRepository.instance.isStateOffice(OrgSession.instance.memberId),
      'can_link': false,
      'secretary': b.number % 4 == 0 ? null : _workerNames[b.number % _workerNames.length],
      'voters': b.total, 'houses': b.households,
      'no_branch': sum('houses', (s) => _ownerOf(b, s) == null),
      'no_branch_voters': sum('voters', (s) => _ownerOf(b, s) == null),
      'by_hand': 0, 'no_street': 0,
      'branches': [
        for (final e in all.entries)
          {
            'id': e.key, 'name': e.value, 'can_pick': canPick.contains(e.key),
            'sections': () {
              final own = [for (final s in _streets) if (_claims(b, s).any((c) => c.$1 == e.key)) s];
              return own.length == _streets.length ? null : own;
            }(),
            'voters': sum('voters', (s) => _ownerOf(b, s) == e.key),
            'houses': sum('houses', (s) => _ownerOf(b, s) == e.key),
          },
      ],
      'sections': [
        for (final s in streets)
          () {
            final n = s['number'] as int;
            final owner = _ownerOf(b, n);
            return {
              ...s,
              'claims': [for (final (id, name) in _claims(b, n)) {'id': id, 'name': name}],
              'owner_id': owner, 'owner_name': all[owner],
              'decided': _settled.containsKey('${b.id}/$n'), 'settle': _toSettle(b, n),
            };
          }(),
      ],
    };
  }

  /// Each branch's one voter admin. Until chosen, a member of the branch.
  List<Map<String, dynamic>> _adminList() {
    final repo = OrgRepository.instance;
    final home = _home;
    if (home == null || home.level != OrgLevel.branch) return const [];
    if (!_admins.containsKey(home.id)) {
      final me = OrgSession.instance.memberId;
      final first = repo.hasUnit(home.id)
          ? repo.peopleWithin(home.id).where((m) => m.isActive && m.id != me).firstOrNull
          : null;
      _admins[home.id] = (first?.id, DateTime.now().subtract(const Duration(days: 24)));
    }
    final (id, since) = _admins[home.id]!;
    final known = id != null && repo.knowsMember(id);
    return [
      {
        'branch_id': home.id, 'branch_name': home.name, 'grant_id': known ? 'demo-grant:${home.id}' : null,
        'member_id': known ? id : null, 'member_name': known ? repo.member(id).name : null,
        'since': known ? since.toIso8601String() : null,
        'updated': known && DateTime.now().difference(since).inDays > 1 ? _mine.fold(0, (a, b) => a + b.updated) ~/ 3 : 0,
      },
    ];
  }

  /// The booths of a local committee, about two in three with a secretary.
  List<Map<String, dynamic>> _secretaryList() {
    final home = _home;
    if (home == null || home.level != OrgLevel.local) return const [];
    final repo = OrgRepository.instance;
    final people = repo.hasUnit(home.id) ? [for (final m in repo.peopleWithin(home.id)) if (m.isActive) m] : const <Member>[];
    final out = <Map<String, dynamic>>[];
    for (final n in _open(home)) {
      for (final b in n.booths) {
        if (!_secretaries.containsKey(b.id)) {
          _secretaries[b.id] = people.isEmpty || out.length % 3 == 2 ? null : people[out.length % people.length].id;
        }
        final id = _secretaries[b.id];
        final has = id != null && repo.knowsMember(id);
        out.add({
          'part_id': b.id, 'ac_number': b.ac.number, 'ac_name': b.ac.name, 'part_number': b.number, 'station': b.station,
          'local_id': home.id, 'voters': b.total, 'visited': b.updated, 'branches': n.name,
          'member_id': has ? id : null, 'member_name': has ? repo.member(id).name : null, 'member_branch': n.name,
        });
      }
    }
    return out;
  }

  /// Polling day: nobody has voted until it is ticked.
  Map<String, dynamic> _poll(Map<String, dynamic> p) {
    final b = _byId[p['p_part']];
    final canMark = GeoRepository.instance.canUpdateVoters;
    final seen = b == null ? const <Map<String, dynamic>>[] : [for (final v in _people(b).voters) _noted(v)];
    int n(String? side, bool votedOnly) => seen
        .where((v) => (side == null || v['side'] == side) && (!votedOnly || _voted.containsKey(v['id'])))
        .length;
    final show = p['p_show'] as String? ?? 'ours';
    final want = p['p_voted'] as bool?;
    final q = (p['p_search'] as String? ?? '').trim().toLowerCase();
    final found = [
      for (final v in seen)
        if ((show == 'all' || v['side'] == show) &&
            (want == null || _voted.containsKey(v['id']) == want) &&
            (q.isEmpty ||
                '${v['serial_no']}' == q ||
                (int.tryParse(q) == null && '${v['name_ml']} ${v['name_en']} ${v['house_raw']}'.toLowerCase().contains(q))))
          v,
    ];
    return {
      'can_mark': canMark,
      'counts': {
        'voters': seen.length, 'voted': n(null, true), 'ours': n('ours', false), 'ours_voted': n('ours', true),
        'can_win': n('can_win', false), 'can_win_voted': n('can_win', true),
      },
      'total': found.length,
      'rows': [
        for (final v in found.skip(p['p_offset'] as int? ?? 0).take(p['p_limit'] as int? ?? 200))
          {
            'id': v['id'], 'serial_no': v['serial_no'], 'name': v['name_ml'], 'name_en': v['name_en'], 'house': v['house_raw'],
            'age': v['age'], 'gender': v['gender'], 'side': v['side'], 'voted_at': _voted[v['id']]?.toIso8601String(),
            'can_mark': canMark,
          },
      ],
    };
  }

"""+s[j:]
# slices use live counts
i=s.index("            {\n              'part_id': b.id, 'part_number': b.number, 'station_name': b.station, 'can_link': false, 'branch_id': n.id,")
j=s.index("            },\n    ];\n  }",i)
s=s[:i]+"""            if (_overviewOf(b) case final o)
              {
                'part_id': b.id, 'part_number': b.number, 'station_name': b.station, 'can_link': false, 'branch_id': n.id,
                'branch_name': n.name, 'voters': o['total'], 'families': o['households'], 'updated': o['updated'],
                'with_us': (o['supporter'] as int) + (o['leaning_us'] as int),
              },
    ];
  }"""+s[j+len("            },\n    ];\n  }"):]
s=r(s,"    final week = sum((b) => b.week);","    final week = sum((b) => b.week * (b.only?.length ?? 4) ~/ 4);")
s=r(s,"  int dups = 0;\n","\n  /// Only these streets belong to the branch signed in; null: the whole booth.\n  Set<int>? only;\n  int dups = 0;\n")
s=r(s,"class _Node {","""/// A booth a branch picked, whole or only some of its streets.
class _Pick {
  const _Pick(this.booth, this.streets, {required this.first});

  final String booth;
  final Set<int>? streets;

  /// Its own from the start: before anyone else asked.
  final bool first;
}

class _Node {""")
s=r(s,"  void _make() {\n    final b = booth;","""  /// Leaves only the voters of these streets.
  void keep(Set<int>? streets) {
    if (streets == null) return;
    voters.removeWhere((v) => !streets.contains(v['section_number']));
    final here = {for (final v in voters) v['household_id']};
    houses.removeWhere((id, _) => !here.contains(id));
    others.removeWhere((id, _) => !here.contains(id));
    dups.removeWhere((pair) => pair.any((v) => !here.contains(v['household_id'])));
    flagged.removeWhere((v) => !here.contains(v['household_id']));
  }

  void _make() {
    final b = booth;""")
wr('voter_demo.dart',s)
p='lib/app_features.dart';s=open(p,encoding='utf-8').read()
i=s.index("  /// Voters for everyone who works with them");j=s.index("  static const bool voterDemo",i)
s=s[:i]+"""  /// Voters are made up on the phone for everyone, each with their own part;
  /// the real voter lists are neither read nor written, and nothing on screen
  /// says so. For the live version, with the correct voters list: false.
"""+s[j:]
open(p,'w',encoding='utf-8').write(s)
