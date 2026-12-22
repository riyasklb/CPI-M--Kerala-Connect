import re,os,shutil,sys
root=sys.argv[1]; L=root+'/lib/'; V=L+'geography/voters/'
bk=root+'/backups/before_voters_atlas'; os.makedirs(bk,exist_ok=True)
for f in ['state_voters_view.dart','voter_big_picture.dart','voter_overview_screen.dart','voter_field_map.dart']:
    if not os.path.exists(bk+'/'+f): shutil.copy2(V+f,bk+'/'+f)
if not os.path.exists(bk+'/ml_strings_geo.dart'): shutil.copy2(L+'l10n/ml_strings_geo.dart',bk)
rd=lambda p:open(p,encoding='utf-8').read()
def wr(p,s):
    with open(p,'w',encoding='utf-8') as f:f.write(s)
def cut(s,a,b):
    i=s.index(a); j=s.index(b,i+1); return s[:i]+s[j:]
# ---- big picture: the numbers only
s=rd(bk+'/voter_big_picture.dart')
s=s[:s.index('/// One constituency, as house visits show it')].rstrip()+'\n'
s=cut(s,"String _pct(int part","class BigPicture {")
s=s[s.index('// Kerala at a glance'):]
s="import '../../organisation/utils/org_format.dart' show formatIndian;\nimport 'voter_data.dart';\nimport 'voter_demo.dart' show voterRpc;\n\n"+s
s=s.replace('as charts. Numbers','the numbers behind the charts. Numbers')
wr(V+'voter_big_picture.dart',s)
# ---- field map: only the key and the number format are still used
s=rd(bk+'/voter_field_map.dart')
k=s[s.index("/// Map key for a district name"):s.index("// Colours keep the app's meaning")]
wr(V+'voter_field_map.dart',"import 'voter_widgets.dart';\n\n"+k+s[s.index('/// Indian grouping: 1,23,456.'):])
# ---- state page
s=rd(bk+'/state_voters_view.dart')
s=s.replace("import 'dart:math' as math;\n",'')
s=s.replace("import 'voter_big_picture.dart';","import 'voter_atlas.dart';").replace("import 'voter_overview_screen.dart';","import 'voter_overview_screen.dart';\nimport 'voter_state_overview.dart';")
s=s.replace("""/// go to a place, the red card with Kerala's numbers, then one of three: the
/// people (not on the list, died, new voters…), the places (map and districts)
/// or the committees (the tree). Every line opens one level down, to a booth.""","""/// search, then one of four: the overview (Kerala's map and what to do next),
/// the people (not on the list, died, new voters…), the districts, or the
/// committees (the tree). Every line opens one level down, to a booth.""")
s=cut(s,"  int get against =>","  double get updatedRate =>")
s=cut(s,"  /// Points ahead (+)","  BoothOverview get first")
s=cut(s,"enum _Watch {","class _StateVotersViewState")
s=s.replace("places(Icons.place_rounded, 'Places')","places(Icons.place_rounded, 'Districts')")
for i in ['overview(Icons.insights_rounded, ','people(Icons.groups_rounded, ','places(Icons.place_rounded, ','committees(Icons.account_tree_rounded, ']:
    s=s.replace(i,i.split('(')[0]+'(')
s=s.replace("  const _View(this.icon, this.label);\n  final IconData icon;","  const _View(this.label);")
s=s.replace("  FieldMapMetric _metric = FieldMapMetric.updated;\n  _Watch _watch = _Watch.close;\n","  List<AcStat> _stats = const [];\n\n  /// Districts by how many are with us, rather than by visits.\n  bool _byWithUs = false;\n")
s=s.replace("        _acs = _group(booths, district: false);\n","        _acs = _group(booths, district: false);\n        _stats = AcStat.from(booths);\n")
i=s.index("  /// A page for one tile, made"); j=s.index("  @override\n  Widget build",i); s=s[:i]+s[j:]
s=s.replace("""              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                child: booths == null
                    ? (_failed""","""              if (booths != null)
                _content(t, reveal)
              else
                Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                child: _failed""")
s=s.replace("""                          )
                        : const SkeletonList())
                    : _content(t, reveal),""","""                          )
                        : const SkeletonList(),""")
i=s.index("  Widget _content(OverviewTotals t"); j=s.index("  List<_Agg> _sortedDistricts()")
s=s[:i]+'''  Widget _content(OverviewTotals t, Widget Function(Widget) reveal) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Tabs(selected: _view, onChanged: (v) => setState(() => _view = v)),
          const SizedBox(height: 16),
          if (_view == _View.overview)
            StateOverview(
              key: ValueKey('overview-${VoterDemo.instance.active}-$_loads'),
              stats: _stats,
              onOpenAc: (a) => _push(VoterOverviewScreen(startAc: a.id)),
              onOpenDistrict: (key) => _push(VoterOverviewScreen(startDistrict: key)),
              onTree: () => setState(() => _view = _View.committees),
            )
          else
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: switch (_view) {
                  _View.overview => const [],
                  _View.people => [VoterGroupCards(booths: _booths ?? const [], name: 'Kerala', wholeArea: true)],
                  _View.places => [
                      reveal(AtlasSwitch<bool>(
                        values: const [(false, 'Visited'), (true, 'With us')],
                        selected: _byWithUs,
                        onChanged: (v) => setState(() => _byWithUs = v),
                      )),
                      const SizedBox(height: 14),
                      reveal(_DistrictList(
                        districts: _sortedDistricts(),
                        stats: _stats,
                        byWithUs: _byWithUs,
                        onTap: _openDistrict,
                      )),
                    ],
                  _View.committees => [CommitteeTree(key: ValueKey(VoterDemo.instance.active), reload: _loads)],
                },
              ),
            ),
          if (!VoterDemo.instance.active)
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 32, 16, 0),
              child: GeoNote(
                'Numbers come only from house visits and the voter roll. "With us" is what workers saw or heard '
                'in person, never guessed from a name or community.',
                icon: Icons.lock_outline_rounded,
              ),
            ),
        ],
      );

'''+s[j:]
i=s.index("  List<_Agg> _sortedDistricts()"); j=s.index("/// Jump to a district or constituency by name.")
s=s[:i]+'''  List<_Agg> _sortedDistricts() => [..._districts]..sort((a, b) => _byWithUs
      ? (a.withUsRate ?? 2).compareTo(b.withUsRate ?? 2)
      : a.updatedRate.compareTo(b.updatedRate));
}

/// Every district with its own outline, its constituencies coloured inside:
/// the lowest first.
class _DistrictList extends StatelessWidget {
  const _DistrictList({required this.districts, required this.stats, required this.byWithUs, required this.onTap});

  final List<_Agg> districts;
  final List<AcStat> stats;
  final bool byWithUs;
  final ValueChanged<_Agg> onTap;

  @override
  Widget build(BuildContext context) {
    final colours = {for (final a in stats) a.number: byWithUs ? withUsColour(a.withUs) : visitColour(a.visited)};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          byWithUs ? 'Weakest first, among voters noted' : 'Least visited first',
          style: const TextStyle(color: Pal.muted, fontSize: 13.5),
        ),
        const SizedBox(height: 4),
        for (final (i, d) in districts.indexed) ...[
          if (i > 0) const Divider(height: 1, color: Pal.edge, indent: 68),
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => onTap(d),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                children: [
                  DistrictShape(district: fieldMapKey(d.first.districtName), colours: colours, size: 52),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(d.name,
                            style: const TextStyle(color: Pal.ink, fontSize: 16, fontWeight: FontWeight.w600, height: 1.2)),
                        const SizedBox(height: 2),
                        Text(
                          byWithUs
                              ? '${voterCompact(d.t.assessed)} ${tr('voters noted')}'
                              : '${voterCompact(d.t.total - d.t.updated)} ${tr('not visited yet')}',
                          style: const TextStyle(color: Pal.muted, fontSize: 13),
                        ),
                        CheckPills(parts: {for (final b in d.booths) b.partId}),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    !byWithUs
                        ? '${(d.updatedRate * 100).round()}%'
                        : d.withUsRate == null
                            ? '–'
                            : '${(d.withUsRate! * 100).round()}%',
                    style: TextStyle(
                        color: byWithUs ? Pal.red : atlasGreen,
                        fontSize: 21,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.5),
                  ),
                  const Icon(Icons.chevron_right_rounded, color: Pal.muted, size: 22),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

'''+s[j:]
s=s.replace("const Color _line = Color(0xFFEFE7E3);\n","")
i=s.index("/// Kerala in one card"); s=s[:i]+'''/// Four words in a row, the chosen one underlined.
class _Tabs extends StatelessWidget {
  const _Tabs({required this.selected, required this.onChanged});

  final _View selected;
  final ValueChanged<_View> onChanged;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Pal.edge))),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              for (final v in _View.values)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: v == selected,
                    child: InkWell(
                      onTap: () => onChanged(v),
                      child: Container(
                        height: 46,
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          border: Border(
                            bottom: BorderSide(color: v == selected ? Pal.red : const Color(0x00FFFFFF), width: 2.5),
                          ),
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(v.label,
                              style: TextStyle(
                                color: v == selected ? Pal.ink : Pal.muted,
                                fontSize: 14.5,
                                fontWeight: v == selected ? FontWeight.w600 : FontWeight.w500,
                              )),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
}
'''
s=s.replace("const TextStyle(color: Pal.ink, fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: -0.6, height: 1.1)","Pal.serif(size: 32, height: 1.1)").replace("const Text('Voters',\n                    style: Pal","Text('Voters',\n                    style: Pal")
s=s.replace("EdgeInsets.fromLTRB(20, 8, 16, 14)","EdgeInsets.fromLTRB(20, 8, 16, 8)")
wr(V+'state_voters_view.dart',s)
# ---- district, constituency, panchayat page
s=rd(bk+'/voter_overview_screen.dart')
s=s.replace("import 'voter_data.dart';","import 'voter_atlas.dart';\nimport 'voter_data.dart';")
s=s.replace("  List<WorkerBooth> _workers = const [];","  List<AcStat> _stats = const [];\n  List<WorkerBooth> _workers = const [];")
s=s.replace("        _all = all;\n","        _all = all;\n        _stats = AcStat.from(all);\n")
s=s.replace('''    return ListView(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 40 + MediaQuery.paddingOf(context).bottom),
      children: [
        _Trail(trail: _trail, onTap: _widen, onPick: () => _pickArea(all)),
        const SizedBox(height: 12),
        _Headline(t: t),
        if (_scope.level == _Level.state) ...[
          const SizedBox(height: 12),
          _mapCard(all),
        ],
''','''    final scope = _scope.level;
    final onMap = scope == _Level.state || scope == _Level.district || scope == _Level.ac;
    final below = [
        if (!onMap) ...[PlaceSummary(name: '', line: '', t: t), const SizedBox(height: 22)],
        PlaceFacts(t: t),
        if (scope == _Level.ac || scope == _Level.localBody) ...[
          const SizedBox(height: 34),
          BoothWall(
            key: ValueKey('wall-${_scope.id}'),
            booths: booths,
            onOpen: (b) => _openBooth(b.partId, b.partNumber, sample: b.isSample),
          ),
          const SizedBox(height: 22),
        ],
''')
s=s.replace('''        const GeoNote('Counts cover every booth whose roll is loaded in your area.', icon: Icons.lock_outline_rounded),
      ],
    );
  }
''','''        const GeoNote('Counts cover every booth whose roll is loaded in your area.', icon: Icons.lock_outline_rounded),
    ];
    return ListView(
      padding: EdgeInsets.only(bottom: 40 + MediaQuery.paddingOf(context).bottom),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: _Trail(trail: _trail, onTap: _widen, onPick: () => _pickArea(all)),
        ),
        const SizedBox(height: 14),
        // The same map all the way down: it moves in with each step.
        if (onMap) ...[
          KeralaAtlas(
            key: const ValueKey('atlas'),
            stats: _stats,
            district: scope == _Level.district ? fieldMapKey(_scope.name) : null,
            ac: scope == _Level.ac ? booths.firstOrNull?.acNumber : null,
            height: scope == _Level.state ? 480 : scope == _Level.district ? 340 : 280,
            onOpenAc: (a) => _narrow(_Scope(_Level.ac, a.id, '${a.number} ${a.name}')),
            onOpenDistrict: _openDistrictKey,
          ),
          const SizedBox(height: 24),
        ],
        for (final w in below) Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: w),
      ],
    );
  }

  void _openDistrictKey(String key) {
    final b = _source.where((b) => fieldMapKey(b.districtName) == key).firstOrNull;
    if (b?.districtId != null) _narrow(_Scope(_Level.district, b!.districtId, b.districtName ?? ''));
  }
''')
s=cut(s,"  Widget _mapCard(","  Future<void> _pickArea(")
s=cut(s,"/// The big numbers: voters, how much is done","class _BoothRow extends")
wr(V+'voter_overview_screen.dart',s)
