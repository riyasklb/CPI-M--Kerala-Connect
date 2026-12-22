D='lib/geography/voters/'
def r(s,a,b,n=1):
    assert s.count(a)==n,(a[:90],s.count(a)); return s.replace(a,b)
def rd(f): return open(D+f,encoding='utf-8').read()
def wr(f,s): open(D+f,'w',encoding='utf-8').write(s)
s=rd('voter_demo.dart')
s=r(s,"database is neither read nor written. Only the State office has it.","""database is neither read nor written. Everyone who works with voters has it,
// cut to their own committee, branch or booth: they see as much as they would
// see of the real voters, never more.""") if "database is neither read nor written. Only the State office has it." in s else s
s=r(s,"""  bool get offered =>
      AppFeatures.voterDemo && OrgRepository.instance.isStateOffice(OrgSession.instance.memberId);""","""  bool get offered {
    final me = OrgSession.instance.memberId;
    if (!AppFeatures.voterDemo || me == null) return false;
    final geo = GeoRepository.instance;
    return OrgRepository.instance.isStateOffice(me) ||
        geo.voterAccess.byBranch ||
        geo.voterAccess.booths.isNotEmpty ||
        geo.roles.isNotEmpty;
  }""")
s=r(s,"    await _ensureBooths();\n    switch (name) {","    await _ensureBooths();\n    _findMine();\n    switch (name) {")
s=r(s,"_Rows(_all.length, (i) => _all[i].overview)","_Rows(_mine.length, (i) => _mine[i].overview)")
s=r(s,"_Rows(_all.length, (i) => _all[i].offRoll)","_Rows(_mine.length, (i) => _mine[i].offRoll)")
s=r(s,"""      case 'voter_today':
        return null;
      case 'voter_overview_wards' ||
            'voter_recent_updates' ||
""","""      case 'voter_today':
        return _today();
      case 'voter_recent_updates':
        return _recent(p['p_limit'] as int? ?? 30);
      case 'voter_life_events':
        return _events();
      case 'voter_branch_overview':
        return _slices(p['p_local_body_id'] as String?);
      case 'voter_overview_wards' ||
""")
s=r(s,"            'voter_life_events' ||\n            'voter_branch_overview' ||\n","")
# big picture over mine
i=s.index("  Map<String, dynamic> _bigPicture() {");j=s.index("  // ---------------------------------------------------------------- booths",i)
s=s[:i]+s[i:j].replace("_all","_mine")+s[j:]
i=s.index("  List<Map<String, dynamic>> _workers() {");j=s.index("  static Map<String, dynamic> _summary",i)
s=s[:i]+s[i:j].replace("_all","_mine")+s[j:]
s=s.replace("_checked = [for (final b in made) if (b.dups > 0) b];\n    _nodes.clear();","_nodes.clear();\n    _mineFor = null;")
s=r(s,"  List<_Booth> _checked = const [];\n","""  List<_Booth> _checked = const [];

  /// The booths of the person signed in, and their committee (null for the
  /// State, and for those who have places and not a committee).
  List<_Booth> _mine = const [];
  _Node? _home;
  String? _mineFor;

  void _findMine() {
    final me = OrgSession.instance.memberId;
    final geo = GeoRepository.instance;
    final access = geo.voterAccess;
    final key = '$me|${access.level}|${access.adminBranches.length}|${access.booths.length}|${geo.roles.length}';
    if (_mineFor == key || _all.isEmpty) return;
    _mineFor = key;
    _notes.clear();
    _nodes.clear();
    _home = null;
    final repo = OrgRepository.instance;
    if (repo.isStateOffice(me)) {
      _mine = _all;
    } else {
      final seat = me == null
          ? null
          : repo.seatsOf(me).where((s) => s.role == CommitteeRole.secretary && s.unit.level.name == access.level).firstOrNull;
      if (access.secretary && seat != null) {
        final home = _nodeOf(seat.unit.id);
        _home = home;
        _mine = home?.booths ?? const [];
      } else {
        // A real booth stands for the demo booth with its number.
        for (final b in access.booths) {
          final d = _byId['demo-${b.acNumber}-${b.partNumber}'] ??
              _all.where((x) => x.ac.number == b.acNumber).firstOrNull;
          if (d != null) _byId[b.id] = d;
        }
        final acs = {for (final x in geo.roles) if (x.acId != null) x.acId!};
        final bodies = {for (final x in geo.roles) if (x.localBodyId != null) x.localBodyId!};
        _mine = {
          for (final a in access.adminBranches) ...?_nodeOf(a.id)?.booths,
          for (final b in access.booths) if (_byId[b.id] case final d?) d,
          if (acs.isNotEmpty || bodies.isNotEmpty)
            for (final b in _all) if (acs.contains(b.ac.id) || bodies.contains(b.body?.id)) b,
        }.toList();
      }
    }
    _checked = [for (final b in _mine) if (b.dups > 0) b];
  }

  /// A committee in the demo tree, by going down to it from the State. One the
  /// tree has no room for takes a share of the booths of the one above it.
  _Node? _nodeOf(String unitId) {
    final repo = OrgRepository.instance;
    final path = <OrgUnit>[];
    for (String? id = unitId; id != null && repo.hasUnit(id); id = path.last.parentId) {
      path.add(repo.unit(id));
    }
    var node = _rootNode();
    for (final u in path.reversed) {
      if (u.id == node.id) continue;
      final under = _open(node);
      var next = under.where((n) => n.id == u.id).firstOrNull;
      if (next == null || next.booths.isEmpty) {
        final above = node.booths.isEmpty ? _all : node.booths;
        final at = u.id.codeUnits.fold<int>(0, (a, c) => (a * 31 + c) & 0xffff) % above.length;
        final many = switch (u.level) {
          OrgLevel.branch => 1,
          OrgLevel.local => 16,
          _ => 160,
        };
        next = _Node(u.id, u.name, u.level, above.skip(math.min(at, math.max(0, above.length - many))).take(many).toList());
        node.under = [for (final n in under) if (n.id != u.id) n, next];
        _nodes[u.id] = next;
      }
      node = next;
    }
    return node.id == unitId ? node : null;
  }

  // ------------------------------------------------------- one's own work

  /// Few enough booths to read house by house at once.
  List<_Booth> get _near => _mine.take(4).toList();

  /// Today's work, for those who visit houses.
  Map<String, dynamic>? _today() {
    if (!GeoRepository.instance.voterAccess.canUpdate) return null;
    final rows = [
      for (final b in _near)
        for (final id in _people(b).houses.keys) _householdRow(id),
    ];
    final visit = [for (final h in rows) if ((h['updated'] as int) < (h['members'] as int)) h];
    // A family somebody has started comes first, then the order of the roll.
    final begun = [for (final h in visit) if (h['updated'] != 0) h], fresh = [for (final h in visit) if (h['updated'] == 0) h];
    final again = [for (final h in rows) if (h['follow_up'] != 0) h];
    Map<String, dynamic> house(String list, Map<String, dynamic> h) => {
          'list': list, 'id': h['id'], 'label': h['label_ml'], 'part_id': h['ac_part_id'], 'part_number': h['part_number'],
          'members': h['members'], 'todo': (h['members'] as int) - (h['updated'] as int), 'names': h['member_names'],
        };
    final events = _events();
    final today = DateTime.now().toIso8601String().substring(0, 10);
    final kinds = <String, int>{};
    for (final e in events.where((e) => e['kind'] != 'death')) {
      kinds[e['kind'] as String] = (kinds[e['kind']] ?? 0) + 1;
    }
    return {
      'families': rows.length, 'visit': visit.length, 'again': again.length, 'match': 0,
      'dups': _checked.fold(0, (a, b) => a + b.dups), 'flags': _checked.fold(0, (a, b) => a + b.flags),
      'sees_events': true, 'events': kinds,
      'events_today': events.where((e) => e['on_date'] == today && e['kind'] != 'death').length,
      'done_by_me': _notes.length,
      'houses': [
        for (final h in [...begun, ...fresh].take(30)) house('visit', h),
        for (final h in again.take(30)) house('again', h),
      ],
    };
  }

  /// The last voters noted, newest first.
  List<Map<String, dynamic>> _recent(int limit) {
    final seen = [
      for (final b in _near)
        for (final raw in _people(b).voters)
          if (_noted(raw) case final v when v['updated_at'] != null) {...v, 'voter_id': v['id'], 'part_id': b.id},
    ]..sort((a, b) => '${b['updated_at']}'.compareTo('${a['updated_at']}'));
    return seen.take(limit).toList();
  }

  /// Birthdays, weddings and the like: a few in each booth, over this week.
  List<Map<String, dynamic>> _events() {
    final now = DateTime.now();
    final out = <Map<String, dynamic>>[];
    for (final b in _near) {
      final people = _people(b);
      final all = people.voters;
      if (all.isEmpty) continue;
      final r = math.Random(b.ac.number * 733 + b.number * 17 + now.day);
      for (final (kind, day) in const [
        ('birthday', 0), ('birthday', 1), ('anniversary', 2), ('birthday', 4), ('wedding', 5), ('anniversary', 6), ('death', -3),
      ]) {
        final v = all.skip(r.nextInt(all.length)).firstWhere(
              (v) => switch (kind) {
                'wedding' => (v['age'] as int) < 32,
                'anniversary' => (v['age'] as int) > 38,
                'death' => (v['age'] as int) > 68,
                _ => v['status'] != 'died',
              },
              orElse: () => all.first,
            );
        final age = v['age'] as int;
        out.add({
          'kind': kind,
          'on_date': DateTime(now.year, now.month, now.day + day).toIso8601String().substring(0, 10),
          'years': switch (kind) { 'birthday' => age + 1, 'anniversary' => age - 26, _ => null },
          'name': v['name_ml'], 'phone': null, 'off_roll': false, 'household_id': v['household_id'],
          'household_label': v['household_label'], 'part_id': b.id, 'part_number': b.number, 'branch_name': null,
        });
      }
    }
    return out..sort((a, b) => '${a['on_date']}'.compareTo('${b['on_date']}'));
  }

  /// The voters of each branch, for a branch or local committee.
  List<Map<String, dynamic>> _slices(String? body) {
    final home = _home;
    final branches = switch (home?.level) {
      OrgLevel.branch => [home!],
      OrgLevel.local => _open(home!),
      _ => [
          for (final a in GeoRepository.instance.voterAccess.adminBranches)
            if (_nodes[a.id] case final n?) n,
        ],
    };
    return [
      for (final n in branches)
        for (final b in n.booths)
          if (body == null || b.body?.id == body)
            {
              'part_id': b.id, 'part_number': b.number, 'station_name': b.station, 'can_link': false, 'branch_id': n.id,
              'branch_name': n.name, 'voters': b.total, 'families': b.households, 'updated': b.updated,
              'with_us': b.supporter + b.leaningUs,
            },
    ];
  }
""")
s=r(s,"""  Map<String, dynamic>? _tree(String? id) {
    final repo = OrgRepository.instance;
    final root = _nodes.putIfAbsent(repo.root.id, () => _Node(repo.root.id, repo.root.name, OrgLevel.state, _all));
    final node = id == null ? root : _nodes[id];
    if (node == null) return null;
    final under = node.under ??= _under(node);
    for (final u in under) {
      _nodes[u.id] = u;
    }
    return {""","""  _Node _rootNode() {
    final root = OrgRepository.instance.root;
    return _nodes.putIfAbsent(root.id, () => _Node(root.id, root.name, OrgLevel.state, _all));
  }

  /// The committees under this one, known by their id from then on.
  List<_Node> _open(_Node node) {
    final under = node.under ??= _under(node);
    for (final u in under) {
      _nodes[u.id] = u;
    }
    return under;
  }

  /// Null id: the person's own committee.
  Map<String, dynamic>? _tree(String? id) {
    final node = id == null ? _home ?? _rootNode() : _nodes[id];
    if (node == null) return null;
    final under = _open(node);
    return {""")
wr('voter_demo.dart',s)

s=rd('voter_demo_bar.dart')
s=r(s,"/// A small \"Demo\" on the pages below","""/// For everyone below the State: says these are demo numbers, and switches.
/// Always on the page, so a real house visit is never noted in the demo.
class VoterDemoLine extends StatelessWidget {
  const VoterDemoLine({super.key});

  @override
  Widget build(BuildContext context) {
    final demo = VoterDemo.instance;
    if (!demo.offered) return const SizedBox.shrink();
    final on = demo.active;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(children: [
        if (on) ...[const TextPill(text: 'Demo', color: OrgColors.warning), const SizedBox(width: 9)],
        Expanded(
          child: Text(on ? 'Not real voters. Nothing noted here is kept.' : 'Real voters',
              style: const TextStyle(color: OrgColors.muted, fontSize: 13, height: 1.3)),
        ),
        TextButton(
          onPressed: () => demo.set(!on),
          style: TextButton.styleFrom(
              foregroundColor: OrgColors.brandRed, padding: const EdgeInsets.symmetric(horizontal: 8), minimumSize: const Size(44, 44)),
          child: Text(on ? 'Show real' : 'Show demo', style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
        ),
      ]),
    );
  }
}

/// A small "Demo" on the pages below""")
wr('voter_demo_bar.dart',s)

s=rd('voter_dashboard_screen.dart')
s=r(s,"  const VoterDashboardScreen({super.key, required this.scope, required this.title});\n\n  final VoterScope scope;\n  final String title;\n","""  const VoterDashboardScreen({super.key, required this.scope, required this.title})
      : embedded = false,
        reload = 0,
        onChanged = null;

  /// On the Voters tab of someone with one branch or one booth: only what is
  /// under the top, without a page of its own.
  const VoterDashboardScreen.embedded({
    super.key,
    required this.scope,
    required this.title,
    required this.reload,
    required VoidCallback this.onChanged,
  }) : embedded = true;

  final VoterScope scope;
  final String title;
  final bool embedded;

  /// Changes when the tab is refreshed.
  final int reload;

  /// Something was noted: the tab loads again, and this with it.
  final VoidCallback? onChanged;
""")
s=r(s,"  Future<void> _go(Widget page) async {\n    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));\n    if (mounted) _load();\n  }","""  @override
  void didUpdateWidget(VoterDashboardScreen old) {
    super.didUpdateWidget(old);
    if (old.reload != widget.reload || old.scope.partId != widget.scope.partId || old.scope.branchId != widget.scope.branchId) {
      _load();
    }
  }

  void _again() => widget.onChanged == null ? _load() : widget.onChanged!();

  Future<void> _go(Widget page) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
    if (mounted) _again();
  }""")
s=r(s,"filter: filter),\n    ));\n    if (mounted) _load();","filter: filter),\n    ));\n    if (mounted) _again();")
s=r(s,"          version: _loads,\n          onChanged: _load,","          version: _loads,\n          onChanged: _again,")
s=r(s,"    final d = _d;\n    return Scaffold(","""    final d = _d;
    if (widget.embedded) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: d == null ? _waiting() : _content(d),
      );
    }
    return Scaffold(""")
i=s.index("          children: d == null\n              ? [");j=s.index("              : _content(d),",i)
s=s[:i]+"          children: d == null\n              ? _waiting()\n"+s[j:]
s=r(s,"  List<Widget> _content(VoterDashboard d) {","""  List<Widget> _waiting() => [
        if (_failed)
          PaperCard(
            onTap: _load,
            child: const EmptyHint(icon: Icons.cloud_off_rounded, message: 'Could not load. Tap to try again.'),
          )
        else
          const Padding(
            padding: EdgeInsets.only(top: 80, bottom: 80),
            child: Center(child: CircularProgressIndicator(color: Pal.red)),
          ),
      ];

  List<Widget> _content(VoterDashboard d) {""")
s=r(s,"      _Top(d: d, enough: _enough),\n      if (_names) ...[\n        const SizedBox(height: 20),","      if (!widget.embedded) ...[_Top(d: d, enough: _enough), if (_names) const SizedBox(height: 20)],\n      if (_names) ...[")
s=r(s,"      const SizedBox(height: 20),\n      Padding(\n        padding: const EdgeInsets.symmetric(horizontal: 4),","      // The tab has its own note at the end.\n      if (!widget.embedded) const SizedBox(height: 20),\n      if (!widget.embedded) Padding(\n        padding: const EdgeInsets.symmetric(horizontal: 4),")
wr('voter_dashboard_screen.dart',s)

s=rd('todays_work.dart')
s=r(s,"'${tr('Next')}: ${next.label}'","'${tr('Next')}: ${[next.label, next.names.split(', ').first].where((x) => x.isNotEmpty).join(' · ')}'")
wr('todays_work.dart',s)

s=rd('committee_picture.dart')
s=s.replace("_Weeks(p: p)","WeekChart(p: p)")
s=r(s,"class _Weeks extends StatelessWidget {\n  const _Weeks({required this.p});","class WeekChart extends StatelessWidget {\n  const WeekChart({super.key, required this.p});")
s=r(s,"/// One committee: its map, its graphs, and the committees under it.","""/// House visits by week for one branch or booth, under its own dashboard.
class MyWeeks extends StatefulWidget {
  const MyWeeks({super.key, required this.reload});

  final int reload;

  @override
  State<MyWeeks> createState() => _MyWeeksState();
}

class _MyWeeksState extends State<MyWeeks> {
  BigPicture? _p;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(MyWeeks old) {
    super.didUpdateWidget(old);
    if (old.reload != widget.reload) _load();
  }

  Future<void> _load() async {
    try {
      final p = await BigPicture.load();
      if (mounted) setState(() => _p = p);
    } catch (e) {
      // The page is whole without it.
      debugPrint('my weeks: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _p;
    return p == null || p.weeks.isEmpty
        ? const SizedBox.shrink()
        : Padding(padding: const EdgeInsets.only(top: 38), child: WeekChart(p: p));
  }
}

/// One committee: its map, its graphs, and the committees under it.""")
wr('committee_picture.dart',s)

s=rd('voters_tab.dart')
s=r(s,"import 'committee_picture.dart' show MyPicture;","import 'committee_picture.dart' show MyPicture, MyWeeks;")
s=r(s,"import 'voter_data.dart';","import 'voter_data.dart';\nimport 'voter_demo.dart';\nimport 'voter_demo_bar.dart';")
s=r(s,"  void initState() {\n    super.initState();\n    _load();\n  }","""  void initState() {
    super.initState();
    VoterDemo.instance.addListener(_switched);
    _load();
  }

  @override
  void dispose() {
    VoterDemo.instance.removeListener(_switched);
    super.dispose();
  }

  /// Demo or real numbers now: never one over the other.
  void _switched() {
    if (!mounted || _isOffice) return;
    setState(() {
      _booths = null;
      _slices = const [];
      _today = null;
    });
    _load();
  }""")
# tools that go straight to the real database
s=r(s,"  List<Widget> _tools(List<BoothOverview> booths) => [\n        if (_access.pickBranches.isNotEmpty)","  List<Widget> _tools(List<BoothOverview> booths) => [\n        // Setting up booths and people is for the real page only.\n        if (_access.pickBranches.isNotEmpty && !_demo)")
s=r(s,"        if (_access.booths.isNotEmpty)\n          ModuleTile(","        if (_access.booths.isNotEmpty && !_demo)\n          ModuleTile(")
s=r(s,"        if (_access.secretary && _access.level == 'branch')\n","        if (_access.secretary && _access.level == 'branch' && !_demo)\n")
s=r(s,"        if (_access.boothLead)\n","        if (_access.boothLead && !_demo)\n")
s=r(s,"        if (!_branchOnly)\n          ModuleTile(\n            icon: Icons.upload_file_rounded,","        if (!_branchOnly && !_demo)\n          ModuleTile(\n            icon: Icons.upload_file_rounded,")
s=r(s,"  int get _toSettle =>","  bool get _demo => VoterDemo.instance.active;\n\n  int get _toSettle =>")
s=r(s,"              Padding(\n                padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),\n                child: booths == null","              const Padding(padding: EdgeInsets.fromLTRB(20, 0, 12, 0), child: VoterDemoLine()),\n              Padding(\n                padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),\n                child: booths == null")
s=r(s,"""        child: RefreshIndicator(
          color: Pal.red,
          edgeOffset: MediaQuery.paddingOf(context).top,""","""        child: Stack(children: [
          RefreshIndicator(
          color: Pal.red,
          edgeOffset: MediaQuery.paddingOf(context).top,""")
s=r(s,"""                    : _content(booths, t, reveal),
              ),
            ],
          ),
        ),
      ),""","""                    : _content(booths, t, reveal),
              ),
            ],
          ),
        ),
          // The clock stays readable over the page.
          Positioned(
              left: 0, right: 0, top: 0, height: MediaQuery.paddingOf(context).top, child: const ColoredBox(color: Pal.page)),
        ]),
      ),""")
s=r(s,"""              (voterNum(t.total), 'Voters'),
              ('${t.booths}', t.booths == 1 ? 'Booth' : 'Booths'),""","""              (voterNum(t.total), 'Voters'),
              if (alone != null)
                (voterNum(t.households), 'Houses')
              else
                ('${t.booths}', t.booths == 1 ? 'Booth' : 'Booths'),""")
i=s.index("            button: single != null || (_boothOnly");j=s.index("          )),\n          const SizedBox(height: 22),",i)
s=s[:i]+"            button: alone == null && electoral && _canLink ? 'Link houses to branches' : null,\n            onButton: _link,\n"+s[j:]
s=r(s,"    final tools = _tools(booths);","""    final tools = _tools(booths);
    // One branch or one booth: its dashboard is the page, nothing to open.
    final alone = single?.branchId != null
        ? VoterScope.branch(null, single!.branchId!)
        : _boothOnly && _access.booths.length == 1
            ? VoterScope.booth(_access.booths.first.id)
            : null;""")
s=r(s,"        ] else if (booths.isNotEmpty && (single != null || _boothOnly)) ...[","""        ] else if (booths.isNotEmpty && alone != null) ...[
          VoterDashboardScreen.embedded(
            key: ValueKey('mine-$_demo'),
            scope: alone,
            title: _heroName,
            reload: _loads,
            onChanged: _load,
          ),
          MyWeeks(key: ValueKey('weeks-$_demo'), reload: _loads),
          const SizedBox(height: 38),
        ] else if (booths.isNotEmpty && _boothOnly) ...[""")
s=r(s,"MyPicture(booths: booths, reload: _loads, tree: true)","MyPicture(key: ValueKey('picture-$_demo'), booths: booths, reload: _loads, tree: true)")
s=r(s,"CommitteeTree(reload: _loads, onLink: _canLink ? _link : _names ? _openNoBranch : null),\n            _View.places","CommitteeTree(\n                key: ValueKey('tree-$_demo'),\n                reload: _loads,\n                onLink: _canLink ? _link : _names ? _openNoBranch : null),\n            _View.places")
s=r(s,"Committees (the tree) · Places. A single branch or booth: its map and\n///    graphs.","Committees (the tree) · Places. A single branch or booth: its own\n///    dashboard, house by house.")
wr('voters_tab.dart',s)
