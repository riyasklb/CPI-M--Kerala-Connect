def r(s,a,b):
    assert s.count(a)==1,(a[:80],s.count(a)); return s.replace(a,b)
p='lib/geography/voters/committee_tree.dart';s=open(p,encoding='utf-8').read()
s=r(s,"import 'voter_demo.dart';\nimport","import '../../home/party_style.dart';\nimport 'voter_atlas.dart' show atlasGreen;\nimport 'voter_demo.dart';\nimport")
s=r(s,"""us, this week…), the committee that needs help first. Tapping a committee
// opens its figures and the committees under it, in the same tree. Numbers
// only; names start at the branch's own voter list.""","""us, this week…), the committee that needs help first. Tapping a committee
// opens the committees under it, joined by lines, as many as wanted; "Details"
// (or tapping a branch) brings its figures up. Numbers only; names start at
// the branch's own voter list.""")
# state
i=s.index("  /// One open at a time on each level, so the list stays short.")
j=s.index("  @override\n  Widget build(BuildContext context) {\n    final root = _root;")
s=s[:i]+"""  /// Any number may be open at once, so the whole tree can be seen.
  void _toggle(TreeUnit u) {
    final wasOpen = _open.contains(u.id);
    setState(() => wasOpen ? _open.remove(u.id) : _open.add(u.id));
    if (!wasOpen && !_under.containsKey(u.id)) unawaited(_loadUnder(u.id));
  }

  /// While only one committee on a level has voters, there is nothing to
  /// choose: open it, down to where the tree spreads.
  Future<void> _openOnlyPath(List<TreeUnit> units) async {
    var level = units;
    while (mounted) {
      final busy = [for (final u in level) if (!u.isEmpty) u];
      if (busy.length != 1 || busy.first.level == OrgLevel.branch) return;
      final id = busy.first.id;
      setState(() => _open.add(id));
      await _loadUnder(id);
      level = _under[id] ?? const [];
    }
  }

  /// Its figures and its secretary. A branch goes on to its dashboard:
  /// numbers for everyone; the lists behind it only for those who see names
  /// (the dashboard checks).
  Future<void> _details(TreeUnit u) async {
    final go = await showOrgSheet<bool>(
      context,
      Builder(
        builder: (context) => OrgSheet(
          title: u.name,
          subtitle: u.level.title,
          children: [_Figures(unit: u, onVoters: () => Navigator.of(context).pop(true))],
        ),
      ),
    );
    if (go != true || !mounted) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => VoterDashboardScreen(scope: VoterScope.branch(null, u.id), title: u.name)));
  }

"""+s[j:]
s=r(s,"""      final r = await TreeLevel.load(null);
      if (!mounted) return;
""","""      final r = await TreeLevel.load(null);
      if (!mounted) return;
      final first = !_loaded;
""")
s=r(s,"        unawaited(_loadUnder(id));\n      }\n    } catch","        unawaited(_loadUnder(id));\n      }\n      if (first && r != null) unawaited(_openOnlyPath(r.children));\n    } catch")
i=s.index("    final u = root.unit;\n    return Column(\n      crossAxisAlignment: CrossAxisAlignment.stretch,\n      children: [\n        _Attention(")
j=s.index("class _UnitRow extends StatelessWidget")
s=s[:i]+"""    final u = root.unit;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 38,
          child: ListView(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            children: [
              for (final v in TreeMeasure.values)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: SoftChip(label: v.label, selected: v == _measure, onTap: () => setState(() => _measure = v)),
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Text(_measure.order, style: const TextStyle(color: Pal.muted, fontSize: 12.5)),
        const SizedBox(height: 4),
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _UnitRow(
                unit: u,
                measure: _measure,
                place: const _Place.root(),
                open: true,
                onTap: null,
                onDetails: () => _details(u),
              ),
              ..._rows(u.id, root.children, const [], noBranch: u.noBranch),
            ],
          ),
        ),
        const SizedBox(height: 18),
        _Attention(level: root, onOpen: _details),
      ],
    );
  }

  /// The committees under [parent]. [guides]: for each level above, whether
  /// its line goes on past these rows.
  List<Widget> _rows(String parent, List<TreeUnit> units, List<bool> guides, {int noBranch = 0}) {
    final empty = [for (final u in units) if (u.isEmpty) u]..sort((a, b) => b.branches.compareTo(a.branches));
    final busy = _measure.sorted([for (final u in units) if (!u.isEmpty) u]);
    // A few with no voters yet are simply shown; a long run of them is folded.
    final fold = empty.length > _foldFrom;
    final all = _showEmpty.contains(parent);
    final shown = [...busy, if (!fold || all) ...empty];
    final after = (fold ? 1 : 0) + (noBranch > 0 ? 1 : 0);
    return [
      for (final (i, u) in shown.indexed) ...[
        _UnitRow(
          unit: u,
          measure: _measure,
          place: _Place(guides, last: after == 0 && i == shown.length - 1),
          open: _open.contains(u.id),
          onTap: u.level == OrgLevel.branch ? () => _details(u) : () => _toggle(u),
          onDetails: () => _details(u),
        ),
        if (u.level != OrgLevel.branch && _open.contains(u.id))
          ..._inside(u, [...guides, after > 0 || i < shown.length - 1]),
      ],
      if (fold)
        _Leaf(
          place: _Place(guides, last: noBranch == 0),
          icon: all ? Icons.expand_less_rounded : Icons.expand_more_rounded,
          text: tr('${empty.length} committees have no voters yet'),
          onTap: () => setState(() => all ? _showEmpty.remove(parent) : _showEmpty.add(parent)),
        ),
      if (noBranch > 0)
        _Leaf(
          place: _Place(guides, last: true),
          icon: Icons.link_off_rounded,
          color: OrgColors.warning,
          text: tr('${voterNum(noBranch)} voters have no branch yet'),
          sub: 'Link their houses to a branch, so somebody visits them',
          onTap: widget.onLink,
        ),
    ];
  }

  static const int _foldFrom = 12;

  /// What is under an open committee.
  List<Widget> _inside(TreeUnit u, List<bool> guides) {
    final under = _under[u.id];
    final place = _Place(guides, last: true);
    if (_failedUnits.contains(u.id)) {
      return [
        _Leaf(
          place: place,
          icon: Icons.refresh_rounded,
          text: tr('Could not load. Tap to try again.'),
          onTap: () => _loadUnder(u.id),
        ),
      ];
    }
    if (under == null) {
      return [_Leaf(place: place, icon: Icons.more_horiz_rounded, text: tr('Loading…'))];
    }
    if (under.isEmpty) {
      return [_Leaf(place: place, icon: Icons.remove_rounded, text: tr('No committees added under this one yet.'))];
    }
    return _rows(u.id, under, guides);
  }
}

/// Where a row sits in the tree, for the lines that join it to its parent.
class _Place {
  const _Place(this.guides, {required this.last}) : root = false;
  const _Place.root()
      : guides = const [],
        last = true,
        root = true;

  /// For each level above the parent: whether its line goes on below.
  final List<bool> guides;

  /// The last one under its parent: the line stops here.
  final bool last;
  final bool root;

  int get depth => root ? 0 : guides.length + 1;
}

/// The lines of the tree: down from each open committee, with a turn to each
/// one under it.
class _Branches extends StatelessWidget {
  const _Branches({required this.place, required this.open, required this.child});

  final _Place place;

  /// Rows follow under this one: its own line starts below its icon.
  final bool open;
  final Widget child;

  static const double step = 24;
  static const double icon = 30;

  /// The middle of the icon, from the top of the row.
  static const double middle = 26;

  @override
  Widget build(BuildContext context) => CustomPaint(
        painter: _LinePainter(place, open),
        child: Padding(padding: EdgeInsets.only(left: place.depth * step), child: child),
      );
}

class _LinePainter extends CustomPainter {
  const _LinePainter(this.place, this.open);

  final _Place place;
  final bool open;

  static double _x(int depth) => depth * _Branches.step + _Branches.icon / 2;

  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()
      ..color = const Color(0xFFD3C5BE)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    for (final (i, on) in place.guides.indexed) {
      if (on) canvas.drawLine(Offset(_x(i), 0), Offset(_x(i), size.height), pen);
    }
    const y = _Branches.middle;
    if (!place.root) {
      final x = _x(place.depth - 1);
      const bend = 7.0;
      canvas.drawPath(
        Path()
          ..moveTo(x, 0)
          ..lineTo(x, y - bend)
          ..quadraticBezierTo(x, y, x + bend, y)
          ..lineTo(place.depth * _Branches.step, y),
        pen,
      );
      if (!place.last) canvas.drawLine(Offset(x, y - bend), Offset(x, size.height), pen);
    }
    if (open) {
      final x = _x(place.depth);
      canvas.drawLine(Offset(x, y + _Branches.icon / 2), Offset(x, size.height), pen);
    }
  }

  @override
  bool shouldRepaint(_LinePainter old) => old.place != place || old.open != open;
}

/// A line of the tree that is not a committee.
class _Leaf extends StatelessWidget {
  const _Leaf({required this.place, required this.icon, required this.text, this.sub, this.color, this.onTap});

  final _Place place;
  final IconData icon;

  /// Already in the reader's language.
  final String text;
  final String? sub;
  final Color? color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => _Branches(
        place: place,
        open: false,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(0, 11, 0, 11),
            child: Row(
              children: [
                Container(
                  width: _Branches.icon,
                  height: _Branches.icon,
                  decoration: BoxDecoration(
                    color: Color.alphaBlend((color ?? Pal.muted).withValues(alpha: 0.12), Colors.white),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, size: 17, color: color ?? Pal.muted),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      m.Text(text,
                          style: TextStyle(
                              color: color == null ? Pal.muted : Pal.ink, fontSize: 13.5, fontWeight: FontWeight.w600)),
                      if (sub != null) Text(sub!, style: const TextStyle(color: Pal.muted, fontSize: 12)),
                    ],
                  ),
                ),
                if (onTap != null && color != null) const Icon(Icons.chevron_right_rounded, color: Pal.muted, size: 20),
              ],
            ),
          ),
        ),
      );
}

"""+s[j:]
# row
s=r(s,"""  const _UnitRow({required this.unit, required this.measure, required this.depth, required this.open, required this.onTap});
""","""  const _UnitRow({
    required this.unit,
    required this.measure,
    required this.place,
    required this.open,
    required this.onTap,
    required this.onDetails,
  });
""")
s=r(s,"  final int depth;\n  final bool open;\n\n  /// Null for the person's own committee at the top.\n  final VoidCallback? onTap;\n","  final _Place place;\n  final bool open;\n\n  /// Null for the person's own committee at the top.\n  final VoidCallback? onTap;\n  final VoidCallback onDetails;\n")
i=s.index("  static Color _rateColor");j=s.index("  @override",i);s=s[:i]+s[j:]
s=r(s,"_rateColor(u.updatedRate)","atlasGreen")
s=r(s,": tr('No voters yet'),\n          )","""
                : u.level != OrgLevel.branch && u.branches > 0
                    ? '${tr('No voters yet')} · ${tr(u.branches == 1 ? '1 branch' : '${u.branches} branches')}'
                    : tr('No voters yet'),
          )""")
i=s.index("    return _Indent(\n      depth: depth,");j=s.index("/// With us, undecided, against: shares")
s=s[:i]+"""    final branch = u.level == OrgLevel.branch;
    final tint = none ? Pal.muted : u.level.color;
    return _Branches(
      place: place,
      open: open && !branch,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: _Branches.middle - _Branches.icon / 2),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: _Branches.icon,
                height: _Branches.icon,
                decoration: BoxDecoration(
                  // Solid, so the lines never show through.
                  color: open ? tint : Color.alphaBlend(tint.withValues(alpha: 0.12), Colors.white),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(u.level.icon, size: 16, color: open ? Colors.white : tint),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(u.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: none ? Pal.inkSoft : Pal.ink,
                            fontSize: place.root ? 16 : 14.5,
                            height: 1.25,
                            fontWeight: place.root ? FontWeight.w700 : FontWeight.w600)),
                    const SizedBox(height: 1),
                    m.Text(sub, style: const TextStyle(color: Pal.muted, fontSize: 12.5)),
                    if (!none && measure == TreeMeasure.fieldWork) ...[
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(3),
                        child: LinearProgressIndicator(
                          value: u.updatedRate,
                          minHeight: 5,
                          backgroundColor: const Color(0xFFE4F0E9),
                          color: color,
                        ),
                      ),
                    ],
                    if (!none && measure == TreeMeasure.withUs && u.marked > 0) ...[
                      const SizedBox(height: 6),
                      _SplitBar(unit: u),
                    ],
                    if (open && !branch)
                      InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: onDetails,
                        child: const Padding(
                          padding: EdgeInsets.fromLTRB(0, 9, 16, 9),
                          child: Text('Details',
                              style: TextStyle(color: Pal.red, fontSize: 13, fontWeight: FontWeight.w600)),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Padding(
                padding: const EdgeInsets.only(top: 5),
                child: Row(children: [
                  if (!none)
                    m.Text(value, style: TextStyle(color: color, fontSize: 15, fontWeight: FontWeight.w700)),
                  SizedBox(
                    width: 22,
                    child: onTap == null
                        ? null
                        : Icon(
                            branch
                                ? Icons.chevron_right_rounded
                                : open
                                    ? Icons.expand_less_rounded
                                    : Icons.expand_more_rounded,
                            color: Pal.muted,
                            size: 20),
                  ),
                ]),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

"""+s[j:]
# attention: no-branch now sits in the tree
s=r(s,"required this.level, required this.onLink, required this.onOpen","required this.level, required this.onOpen")
i=s.index("class _Attention");t=s[i:]
t=r(t,"  final VoidCallback? onLink;\n","")
a=t.index("      if (u.noBranch > 0)\n");b=t.index("      if (waiting > 0)");t=t[:a]+t[b:]
t=r(t,"          null,\n        ),\n      if (quiet.isNotEmpty)","          null,\n        ),\n      if (quiet.isNotEmpty)")
s=s[:i]+t
open(p,'w',encoding='utf-8').write(s)

p='lib/geography/voters/voters_tab.dart';s=open(p,encoding='utf-8').read()
s=r(s,"""  /// Looks on from above: committees first, not single branches.
  bool get _seesTree => _access.secretary && (_access.level == 'area' || _access.level == 'district');""","""  /// Has committees under it: they show as a tree. A local committee's tree is
  /// its branches; with no voters at all yet it gets the first step instead.
  bool get _seesTree =>
      _access.secretary &&
      (_access.level == 'area' || _access.level == 'district' || (_access.level == 'local' && _slices.isNotEmpty));""")
s=r(s,"CommitteeTree(reload: _loads, onLink: _canLink ? _link : null)","CommitteeTree(reload: _loads, onLink: _canLink ? _link : _names ? _openNoBranch : null)")
s=r(s,"  bool get _canLink => _slices","""  void _openNoBranch() =>
      _push(const VoterListScreen(scope: VoterScope.branch(null, VoterScope.noBranch), title: 'No branch yet'));

  bool get _canLink => _slices""")
open(p,'w',encoding='utf-8').write(s)
