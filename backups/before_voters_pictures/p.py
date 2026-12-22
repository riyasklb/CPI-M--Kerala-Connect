import re
def r(s,a,b,n=1):
    assert s.count(a)==n,(a[:80],s.count(a)); return s.replace(a,b)
D='lib/geography/voters/'
def rd(f): return open(D+f,encoding='utf-8').read()
def wr(f,s): open(D+f,'w',encoding='utf-8').write(s)
# atlas
s=rd('voter_atlas.dart')
s=r(s,"    this.layer = AtlasLayer.visits,\n  });\n\n  final List<AcStat> stats;\n  final ValueChanged<AcStat> onOpenAc;","""    this.layer = AtlasLayer.visits,
    this.layers = AtlasLayer.values,
    this.chosen,
    this.compare = true,
    this.inset = 20,
  });

  final List<AcStat> stats;

  /// Null: a constituency shows its figures and leads nowhere.
  final ValueChanged<AcStat>? onOpenAc;
  final List<AtlasLayer> layers;

  /// This constituency is chosen from the start.
  final int? chosen;

  /// Kerala's figure under each of the place's.
  final bool compare;

  /// Room at the sides; 0 where the page already leaves it.
  final double inset;""")
s=r(s,"    _ac = widget.ac;\n","    _ac = widget.ac ?? widget.chosen;\n")
s=r(s,"""        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: AtlasSwitch<AtlasLayer>(
            values: [for (final l in AtlasLayer.values) (l, l.label)],
            selected: _layer,
            onChanged: _pick,
          ),
        ),
        const SizedBox(height: 10),""","""        if (widget.layers.length > 1) ...[
          Padding(
            padding: EdgeInsets.symmetric(horizontal: widget.inset),
            child: AtlasSwitch<AtlasLayer>(
              values: [for (final l in widget.layers) (l, l.label)],
              selected: _layer,
              onChanged: _pick,
            ),
          ),
          const SizedBox(height: 10),
        ],""")
s=r(s,"          return ClipRect(\n            child: SizedBox(\n              height: widget.height,","          return ClipRRect(\n            borderRadius: BorderRadius.circular(widget.inset == 0 ? 20 : 0),\n            child: SizedBox(\n              height: widget.height,")
s=r(s,"Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: _LegendBar(items: _legend(_layer)))","Padding(padding: EdgeInsets.symmetric(horizontal: widget.inset), child: _LegendBar(items: _legend(_layer)))")
s=r(s,"Padding(padding: const EdgeInsets.fromLTRB(20, 14, 20, 0), child: _panel(all))","Padding(padding: EdgeInsets.fromLTRB(widget.inset, 14, widget.inset, 0), child: _panel(all))")
s=r(s,"kerala: widget.ac != null ? null : all,","kerala: widget.ac != null || !widget.compare ? null : all,")
s=r(s,"onOpen: a == null || widget.ac != null ? null : () => widget.onOpenAc(a),","onOpen: a == null || widget.ac != null || widget.onOpenAc == null ? null : () => widget.onOpenAc!(a),")
s=r(s,"kerala: widget.district != null ? null : all,","kerala: widget.district != null || !widget.compare ? null : all,")
s=r(s,"const BoothWall({super.key, required this.booths, required this.onOpen});","const BoothWall({super.key, required this.booths, required this.onOpen, this.visitsOnly = false});\n\n  /// Who is with us is not known booth by booth here.\n  final bool visitsOnly;")
s=r(s,"""      AtlasSwitch<bool>(
        values: const [(false, 'Visited'), (true, 'With us')],
        selected: _withUs,
        onChanged: (v) => setState(() => _withUs = v),
      ),
      const SizedBox(height: 12),
""","""      if (!widget.visitsOnly) ...[
        AtlasSwitch<bool>(
          values: const [(false, 'Visited'), (true, 'With us')],
          selected: _withUs,
          onChanged: (v) => setState(() => _withUs = v),
        ),
        const SizedBox(height: 12),
      ],
""")
s=r(s,"            PlaceSummary(name: '', line: '${voterNum(b.total)} ${tr('voters')} · ${voterNum(b.households)} ${tr('houses')}', t: OverviewTotals([b])),","""            if (widget.visitsOnly)
              m.Text('${voterNum(b.updated)} ${tr('of')} ${voterNum(b.total)} ${tr("of this committee's voters visited")}',
                  style: const TextStyle(color: Pal.inkSoft, fontSize: 14.5))
            else
              PlaceSummary(name: '', line: '${voterNum(b.total)} ${tr('voters')} · ${voterNum(b.households)} ${tr('houses')}', t: OverviewTotals([b])),""")
wr('voter_atlas.dart',s)
# state overview
s=rd('voter_state_overview.dart')
s=re.sub(r'\b_Planner\b','VisitPlanner',s); s=re.sub(r'\b_People\b','PeopleChart',s)
s=r(s,"const VisitPlanner({required this.p});\n\n  final BigPicture p;","const VisitPlanner({super.key, required this.p, this.where = 'visits a week, all Kerala'});\n\n  final BigPicture p;\n  final String where;")
s=r(s,"tr('visits a week, all Kerala')","tr(widget.where)")
s=r(s,"const PeopleChart({required this.p});","const PeopleChart({super.key, required this.p});")
wr('voter_state_overview.dart',s)
# word tabs
s=rd('state_voters_view.dart')
i=s.index("/// Four words in a row, the chosen one underlined.");s=s[:i].rstrip()+"\n"
s=r(s,"_Tabs(selected: _view, onChanged: (v) => setState(() => _view = v))","WordTabs<_View>(\n            values: [for (final v in _View.values) (v, v.label)],\n            selected: _view,\n            onChanged: (v) => setState(() => _view = v),\n          )")
if "voters_ui.dart'" not in s: s=r(s,"import 'voter_widgets.dart';","import 'voter_widgets.dart';\nimport 'voters_ui.dart';")
wr('state_voters_view.dart',s)
s=rd('voters_ui.dart')
s=s.rstrip()+"""

/// A few words in a row, the chosen one underlined.
class WordTabs<T> extends StatelessWidget {
  const WordTabs({super.key, required this.values, required this.selected, required this.onChanged, this.inset = 12});

  final List<(T, String)> values;
  final T selected;
  final ValueChanged<T> onChanged;
  final double inset;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Pal.edge))),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: inset),
          child: Row(
            children: [
              for (final (v, label) in values)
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
                          child: Text(label,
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
"""
s=r(s,"""        Text(eyebrow,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Pal.muted, fontSize: 13.5, fontWeight: FontWeight.w500)),
        const SizedBox(height: 2),
""","""        // "District Committee" over "Ernakulam District Committee" says it twice.
        if (eyebrow.isNotEmpty && !name.contains(eyebrow)) ...[
          Text(eyebrow,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Pal.muted, fontSize: 13.5, fontWeight: FontWeight.w500)),
          const SizedBox(height: 2),
        ],
""")
wr('voters_ui.dart',s)
# tree
s=rd('committee_tree.dart')
s=re.sub(r'\b_Figures\b','CommitteeFigures',s)
s=r(s,"const CommitteeFigures({required this.unit","const CommitteeFigures({super.key, required this.unit")
s=r(s,"import 'voter_atlas.dart' show","import 'committee_picture.dart' show openCommittee;\nimport 'voter_atlas.dart' show")
s=r(s,"  Future<void> _details(TreeUnit u) async {\n","  Future<void> _details(TreeUnit u) async {\n    if (u.level != OrgLevel.branch) return openCommittee(context, u);\n")
s=r(s,"  /// Its figures and its secretary. A branch goes on","  /// Its own page, with map and graphs. A branch shows its figures and its\n  /// secretary first, and goes on")
s=r(s,"                onDetails: () => _details(u),\n              ),\n              ..._rows(","                onDetails: null,\n              ),\n              ..._rows(")
s=r(s,"  final VoidCallback onDetails;\n","\n  /// Null for the person's own committee: that is the Overview.\n  final VoidCallback? onDetails;\n")
s=r(s,"                    if (open && !branch)\n","                    if (open && !branch && onDetails != null)\n")
s=r(s,"child: Text('Details',","child: Text('Map and graphs',")
s=s.replace('joined by lines, as many as wanted; "Details"\n// (or tapping a branch) brings its figures up.','joined by lines, as many as wanted; "Map and\n// graphs" opens its own page, and a branch shows its figures.')
s=r(s,"import '../../organisation/widgets/member_sheet.dart' show showMemberSheet;\nimport 'voter_dashboard_screen.dart';","import '../../organisation/widgets/member_sheet.dart' show showMemberSheet;\nimport 'voter_dashboard_screen.dart';")
wr('committee_tree.dart',s)
# tab
s=rd('voters_tab.dart')
s=r(s,"import 'committee_tree.dart';","import 'committee_picture.dart' show MyPicture;\nimport 'committee_tree.dart';")
s=r(s,"class VotersTab extends StatefulWidget","enum _View {\n  overview('Overview'),\n  committees('Committees'),\n  places('Places');\n\n  const _View(this.label);\n  final String label;\n}\n\nclass VotersTab extends StatefulWidget") if False else s
s=r(s,"/// One panchayat (or the booths not yet in one) and its booths.","""/// What a committee with others under it looks at.
enum _View {
  overview('Overview'),
  committees('Committees'),
  places('Places');

  const _View(this.label);
  final String label;
}

/// One panchayat (or the booths not yet in one) and its booths.""")
s=r(s,"  bool _place = false;\n","  bool _place = false;\n  _View _view = _View.overview;\n")
s=r(s,"/// 4. Where: by branch (or the committee tree, for area and district\n///    secretaries) or by place. One list at a time.\n","/// 4. Committees with others under them: Overview (map and graphs) ·\n///    Committees (the tree) · Places. A single branch or booth: its map and\n///    graphs. Others: by branch or by place. One list at a time.\n")
s=r(s,"        if (single == null && !_boothOnly) ...[","""        if (_seesTree && booths.isNotEmpty) ...[
          WordTabs<_View>(
            values: [for (final v in _View.values) if (v != _View.places || areas.isNotEmpty) (v, v.label)],
            selected: _view,
            inset: 0,
            onChanged: (v) => setState(() => _view = v),
          ),
          const SizedBox(height: 20),
          switch (_view) {
            _View.overview => MyPicture(booths: booths, reload: _loads, tree: true),
            _View.committees =>
              CommitteeTree(reload: _loads, onLink: _canLink ? _link : _names ? _openNoBranch : null),
            _View.places => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: _placeCards(areas, (w) => w),
              ),
          },
          const SizedBox(height: 32),
        ] else if (booths.isNotEmpty && (single != null || _boothOnly)) ...[
          MyPicture(booths: booths, reload: _loads, tree: false),
          const SizedBox(height: 32),
        ] else if (single == null && !_boothOnly) ...[""")
wr('voters_tab.dart',s)
