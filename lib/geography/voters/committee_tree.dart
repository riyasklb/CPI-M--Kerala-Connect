import 'dart:async';

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;

import '../../home/party_style.dart';
import 'committee_picture.dart' show openCommittee;
import 'voter_atlas.dart' show atlasGreen;
import 'voter_demo.dart';
import '../../l10n/l10n.dart';
import '../../organisation/data/org_models.dart';
import '../../organisation/data/org_repository.dart';
import '../../organisation/org_ui.dart';
import '../../organisation/widgets/member_sheet.dart' show showMemberSheet;
import 'voter_dashboard_screen.dart';
import 'voter_data.dart';
import 'voter_widgets.dart';

// The voters by party committee, for those who look on from above: State ›
// District › Area › Local › Branch. One question at a time (field work, with
// us, this week…), the committee that needs help first. Tapping a committee
// opens the committees under it, joined by lines, as many as wanted; "Map and
// graphs" opens its own page, and a branch shows its figures. Numbers only; names start at
// the branch's own voter list.

int _i(Object? v) => (v as num?)?.toInt() ?? 0;

class TreeUnit {
  TreeUnit.fromJson(Map<String, dynamic> r)
      : id = r['id'] as String,
        name = r['name'] as String,
        level = OrgLevel.values.firstWhere((l) => l.name == r['level'], orElse: () => OrgLevel.branch),
        branches = _i(r['branches']),
        started = _i(r['started']),
        active = _i(r['active']),
        voters = _i(r['voters']),
        families = _i(r['families']),
        updated = _i(r['updated']),
        withUs = _i(r['with_us']),
        undecided = _i(r['undecided']),
        against = _i(r['against']),
        firstTime = _i(r['first_time']),
        seniors = _i(r['seniors']),
        away = _i(r['away']),
        died = _i(r['died']),
        moved = _i(r['moved']),
        notOnList = _i(r['not_on_list']),
        turning18 = _i(r['turning18']),
        children = _i(r['children']),
        transport = _i(r['transport']),
        homeVote = _i(r['home_vote']),
        followUp = _i(r['follow_up']),
        week = _i(r['week']),
        lastUpdate = DateTime.tryParse(r['last_update'] as String? ?? '')?.toLocal(),
        noBranch = _i(r['no_branch']),
        duplicates = _i(r['dups']),
        suspicious = _i(r['flags']);

  final String id;
  final String name;
  final OrgLevel level;

  /// Branches under it, how many have voters, and how many worked this week.
  final int branches;
  final int started;
  final int active;

  /// Voters whose house is linked to one of its branches.
  final int voters;
  final int families;
  final int updated;
  final int withUs;
  final int undecided;
  final int against;
  final int firstTime;
  final int seniors;

  /// Abroad or elsewhere in India.
  final int away;

  /// Still on the voters list; moved is shifted or married away.
  final int died;
  final int moved;

  /// In its families but not on the list: adults, and those under 18.
  final int notOnList;
  final int turning18;
  final int children;
  final int transport;
  final int homeVote;
  final int followUp;

  /// Voters updated in the last 7 days.
  final int week;
  final DateTime? lastUpdate;

  /// Voters on its booths whose house is not linked to any branch yet.
  final int noBranch;
  final int duplicates;
  final int suspicious;

  int get marked => withUs + undecided + against;
  int get toAdd => notOnList + turning18;
  int get toTakeOff => died + moved;
  int get toCheck => duplicates + suspicious;
  int get pollingDay => transport + homeVote + away + followUp;
  double get updatedRate => voters == 0 ? 0 : updated / voters;
  double? get withUsRate => marked == 0 ? null : withUs / marked;

  /// Shares are compared only from 50 voters marked, so a committee that has
  /// just started is not shown as weak (or strong).
  static const int fair = 50;
  double? get fairWithUs => marked < fair ? null : withUs / marked;
  double? get fairNeutral => marked < fair ? null : undecided / marked;
  bool get isQuiet => voters > 0 && week == 0 && updated < voters;

  /// Nothing to show yet: no voters, and none waiting for a branch.
  bool get isEmpty => voters == 0 && noBranch == 0;
}

class TreeLevel {
  TreeLevel.fromJson(Map<String, dynamic> r)
      : unit = TreeUnit.fromJson((r['unit'] as Map).cast<String, dynamic>()),
        children = [
          for (final c in r['children'] as List? ?? const []) TreeUnit.fromJson((c as Map).cast<String, dynamic>()),
        ];

  final TreeUnit unit;
  final List<TreeUnit> children;

  /// Null id: the person's own committee. Null answer: they have none.
  static Future<TreeLevel?> load(String? unitId) async {
    final r = await voterRpc('voter_tree', params: {'p_unit_id': unitId});
    return r == null ? null : TreeLevel.fromJson((r as Map).cast<String, dynamic>());
  }
}

/// What the tree shows on the right, and how it is sorted.
enum TreeMeasure {
  fieldWork('House visits', 'Least visited first'),
  withUs('With us', 'Weakest first, among those with 50 or more marked'),
  neutral('Neutral', 'Most neutral first, among those with 50 or more marked'),
  week('This week', 'Quiet committees first'),
  votersList('Voters list', 'Most to add or take off first'),
  pollingDay('Polling day', 'Most help needed first'),
  toCheck('To check', 'Most duplicates and suspicious votes first');

  const TreeMeasure(this.label, this.order);

  final String label;
  final String order;

  List<TreeUnit> sorted(List<TreeUnit> units) {
    int by(TreeUnit a, TreeUnit b) => switch (this) {
          fieldWork => a.updatedRate.compareTo(b.updatedRate),
          // Nobody marked yet: after those with something to compare.
          withUs => (a.fairWithUs ?? 2).compareTo(b.fairWithUs ?? 2),
          neutral => (b.fairNeutral ?? -1).compareTo(a.fairNeutral ?? -1),
          week => a.week.compareTo(b.week),
          votersList => (b.toAdd + b.toTakeOff).compareTo(a.toAdd + a.toTakeOff),
          pollingDay => b.pollingDay.compareTo(a.pollingDay),
          toCheck => b.toCheck.compareTo(a.toCheck),
        };
    return [...units]..sort((a, b) {
        // Those with no linked voters have nothing to compare either.
        if ((a.voters == 0) != (b.voters == 0)) return a.voters == 0 ? 1 : -1;
        final c = by(a, b);
        return c != 0 ? c : b.voters.compareTo(a.voters);
      });
  }
}

class CommitteeTree extends StatefulWidget {
  const CommitteeTree({super.key, required this.reload, this.onLink});

  /// Changes when the page is refreshed: the tree loads again, and stays open
  /// where it was.
  final int reload;

  /// Opens "link houses to branches"; null where this person does not do that.
  final VoidCallback? onLink;

  @override
  State<CommitteeTree> createState() => _CommitteeTreeState();
}

class _CommitteeTreeState extends State<CommitteeTree> {
  TreeLevel? _root;
  bool _loaded = false;
  bool _failed = false;
  final Map<String, List<TreeUnit>> _under = {};
  final Set<String> _open = {};
  final Set<String> _failedUnits = {};

  /// Committees whose empty ones are shown too.
  final Set<String> _showEmpty = {};
  TreeMeasure _measure = TreeMeasure.fieldWork;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(CommitteeTree old) {
    super.didUpdateWidget(old);
    if (old.reload != widget.reload) _load();
  }

  Future<void> _load() async {
    try {
      final r = await TreeLevel.load(null);
      if (!mounted) return;
      final first = !_loaded;
      setState(() {
        _root = r;
        _loaded = true;
        _failed = false;
      });
      for (final id in _open.where(_under.containsKey).toList()) {
        unawaited(_loadUnder(id));
      }
      if (first && r != null) unawaited(_openOnlyPath(r.children));
    } catch (e) {
      debugPrint('voter_tree: $e');
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _loadUnder(String id) async {
    setState(() => _failedUnits.remove(id));
    try {
      final r = await TreeLevel.load(id);
      if (mounted && r != null) setState(() => _under[id] = r.children);
    } catch (e) {
      debugPrint('voter_tree $id: $e');
      if (mounted) setState(() => _failedUnits.add(id));
    }
  }

  /// Any number may be open at once, so the whole tree can be seen.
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

  /// Its own page, with map and graphs. A branch shows its figures and its
  /// secretary first, and goes on to its dashboard:
  /// numbers for everyone; the lists behind it only for those who see names
  /// (the dashboard checks).
  Future<void> _details(TreeUnit u) async {
    if (u.level != OrgLevel.branch) return openCommittee(context, u);
    final go = await showOrgSheet<bool>(
      context,
      Builder(
        builder: (context) => OrgSheet(
          title: u.name,
          subtitle: u.level.title,
          children: [CommitteeFigures(unit: u, onVoters: () => Navigator.of(context).pop(true))],
        ),
      ),
    );
    if (go != true || !mounted) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => VoterDashboardScreen(scope: VoterScope.branch(null, u.id), title: u.name)));
  }

  @override
  Widget build(BuildContext context) {
    final root = _root;
    if (root == null) {
      if (_failed) {
        return OrgCard(
          onTap: _load,
          child: const EmptyHint(icon: Icons.cloud_off_rounded, message: 'Could not load. Tap to try again.'),
        );
      }
      return _loaded ? const SizedBox.shrink() : const SkeletonList(count: 3);
    }
    final u = root.unit;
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
                onDetails: null,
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
          sub: widget.onLink == null
              ? 'Their houses are not linked to a branch'
              : 'Link their houses to a branch, so somebody visits them',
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

class _UnitRow extends StatelessWidget {
  const _UnitRow({
    required this.unit,
    required this.measure,
    required this.place,
    required this.open,
    required this.onTap,
    required this.onDetails,
  });

  final TreeUnit unit;
  final TreeMeasure measure;
  final _Place place;
  final bool open;

  /// Null for the person's own committee at the top.
  final VoidCallback? onTap;

  /// Null for the person's own committee: that is the Overview.
  final VoidCallback? onDetails;

  @override
  Widget build(BuildContext context) {
    final u = unit;
    final none = u.voters == 0;
    final voters = tr('${voterNum(u.voters)} voters');

    final (String value, Color color, String sub) = none
        ? (
            '–',
            OrgColors.muted,
            u.noBranch > 0 ? tr('${voterNum(u.noBranch)} voters have no branch yet') 
                : u.level != OrgLevel.branch && u.branches > 0
                    ? '${tr('No voters yet')} · ${tr(u.branches == 1 ? '1 branch' : '${u.branches} branches')}'
                    : tr('No voters yet'),
          )
        : switch (measure) {
            TreeMeasure.fieldWork => (
                '${voterPct(u.updated, u.voters)}%',
                atlasGreen,
                u.level == OrgLevel.branch
                    ? '$voters · ${tr('${voterNum(u.families)} families')}'
                    : '$voters · ${tr('${u.started} of ${u.branches} branches')}',
              ),
            // A percentage of a handful misleads: the count until 50 are marked.
            TreeMeasure.withUs => (
                u.marked == 0
                    ? '–'
                    : u.marked < 50
                        ? voterNum(u.withUs)
                        : '${voterPct(u.withUs, u.marked)}%',
                u.marked == 0 ? OrgColors.muted : VoterLeaning.supporter.color,
                u.marked == 0 ? tr('Nobody marked yet') : tr('${voterNum(u.marked)} marked'),
              ),
            TreeMeasure.week => (
                u.week > 0 ? voterNum(u.week) : (u.isQuiet ? tr('Quiet') : '–'),
                u.week > 0 ? OrgColors.success : (u.isQuiet ? OrgColors.brandRed : OrgColors.muted),
                u.week > 0 && u.level != OrgLevel.branch
                    ? tr('${u.active} of ${u.branches} branches at work')
                    : u.lastUpdate == null
                        ? tr('No house visits yet')
                        : '${tr('Last visit')}: ${tr(voterDay(u.lastUpdate!))}',
              ),
            TreeMeasure.votersList => (
                voterNum(u.toAdd + u.toTakeOff),
                u.toAdd + u.toTakeOff > 0 ? OrgColors.brandRed : OrgColors.muted,
                '${tr('To add')} ${voterNum(u.toAdd)} · ${tr('Died or moved')} ${voterNum(u.toTakeOff)}',
              ),
            TreeMeasure.neutral => (
                u.marked == 0
                    ? '–'
                    : u.marked < TreeUnit.fair
                        ? voterNum(u.undecided)
                        : '${voterPct(u.undecided, u.marked)}%',
                u.marked == 0 ? OrgColors.muted : VoterLeaning.undecided.color,
                u.marked == 0 ? tr('Nobody marked yet') : tr('${voterNum(u.marked)} marked'),
              ),
            TreeMeasure.pollingDay => (
                voterNum(u.pollingDay),
                u.pollingDay > 0 ? OrgColors.info : OrgColors.muted,
                '${tr('Transport')} ${u.transport} · ${tr('Home voting')} ${u.homeVote} · ${tr('Away')} ${u.away}',
              ),
            TreeMeasure.toCheck => (
                voterNum(u.toCheck),
                u.toCheck > 0 ? OrgColors.warning : OrgColors.success,
                u.toCheck == 0
                    ? tr('Nothing to check')
                    : [
                        if (u.duplicates > 0) tr(u.duplicates == 1 ? '1 duplicate' : '${voterNum(u.duplicates)} duplicates'),
                        if (u.suspicious > 0) tr('${voterNum(u.suspicious)} suspicious'),
                      ].join(' · '),
              ),
          };

    final branch = u.level == OrgLevel.branch;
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
                    if (open && !branch && onDetails != null)
                      InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: onDetails,
                        child: const Padding(
                          padding: EdgeInsets.fromLTRB(0, 9, 16, 9),
                          child: Text('Map and graphs',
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

/// With us, undecided, against: shares of the voters marked so far.
class _SplitBar extends StatelessWidget {
  const _SplitBar({required this.unit});

  final TreeUnit unit;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: SizedBox(
          height: 6,
          child: Row(
            children: [
              for (final (n, c) in [
                (unit.withUs, VoterLeaning.supporter.color),
                (unit.undecided, VoterLeaning.undecided.color),
                (unit.against, VoterLeaning.leaningAway.color),
              ])
                if (n > 0) Expanded(flex: n, child: ColoredBox(color: c, child: const SizedBox.expand())),
            ],
          ),
        ),
      );
}

/// Everything about one committee, and whom to call about it.
class CommitteeFigures extends StatelessWidget {
  const CommitteeFigures({super.key, required this.unit, required this.onVoters});

  final TreeUnit unit;
  final VoidCallback onVoters;

  @override
  Widget build(BuildContext context) {
    final u = unit;
    final repo = OrgRepository.instance;
    final secretary = repo.hasUnit(u.id) ? repo.secretaryOf(u.id) : null;
    final facts = <(String, int, Color)>[
      ('Voters', u.voters, OrgColors.text),
      ('Families', u.families, OrgColors.text),
      ('Still to visit', u.voters - u.updated, OrgColors.brandRed),
      ('With us', u.withUs, VoterLeaning.supporter.color),
      ('Undecided', u.undecided, VoterLeaning.undecided.color),
      ('Against', u.against, VoterLeaning.leaningAway.color),
      ('Age 18 to 21', u.firstTime, OrgColors.info),
      ('Age 60 and above', u.seniors, OrgColors.info),
      if (u.away > 0) ('Abroad or away', u.away, OrgColors.warning),
      if (u.notOnList > 0) ('Adults to add', u.notOnList, OrgColors.brandRed),
      if (u.turning18 > 0) ('Turning 18', u.turning18, OrgColors.warning),
      if (u.children > 0) ('Children', u.children, OrgColors.info),
      if (u.died > 0) ('Died', u.died, OrgColors.text),
      if (u.moved > 0) ('Moved away', u.moved, OrgColors.warning),
      if (u.transport > 0) ('Need transport', u.transport, OrgColors.info),
      if (u.homeVote > 0) ('Home voting', u.homeVote, OrgColors.info),
      if (u.followUp > 0) ('Visit again', u.followUp, OrgColors.brandRed),
      if (u.noBranch > 0) ('No branch yet', u.noBranch, OrgColors.warning),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 2, 0, 8),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: OrgColors.fill, borderRadius: BorderRadius.circular(14)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LayoutBuilder(
              builder: (context, box) {
                final columns = box.maxWidth >= 250 ? 3 : 2;
                final width = (box.maxWidth - 8 * (columns - 1)) / columns;
                return Wrap(
                  spacing: 8,
                  runSpacing: 10,
                  children: [
                    for (final (label, n, color) in facts)
                      SizedBox(
                        width: width,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: m.Text(voterNum(n),
                                  style: TextStyle(
                                      color: n == 0 ? OrgColors.muted : color,
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600)),
                            ),
                            Text(label, style: const TextStyle(color: OrgColors.muted, fontSize: 11)),
                          ],
                        ),
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: 10),
            if (secretary != null)
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => showMemberSheet(context, secretary.id, currentUnitId: u.id),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      InitialsAvatar(member: secretary, size: 30),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(secretary.name,
                                style: const TextStyle(
                                    color: OrgColors.text, fontSize: 13, fontWeight: FontWeight.w600)),
                            const Text('Secretary', style: TextStyle(color: OrgColors.muted, fontSize: 11.5)),
                          ],
                        ),
                      ),
                      const Icon(Icons.call_rounded, color: OrgColors.success, size: 20),
                    ],
                  ),
                ),
              )
            else
              const Text('No secretary added in the app yet.',
                  style: TextStyle(color: OrgColors.muted, fontSize: 12.5)),
            if (u.level == OrgLevel.branch && u.voters > 0) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: onVoters,
                icon: const Icon(Icons.space_dashboard_outlined),
                label: const Text('Open its dashboard'),
                style: orgOutlinedButton,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Plain sentences first: what this secretary should act on.
class _Attention extends StatelessWidget {
  const _Attention({required this.level, required this.onOpen});

  final TreeLevel level;
  final ValueChanged<TreeUnit> onOpen;

  static String _names(List<TreeUnit> list) => [
        ...list.take(3).map((u) => tr(u.name)),
        if (list.length > 3) tr('${list.length - 3} more'),
      ].join(', ');

  @override
  Widget build(BuildContext context) {
    final u = level.unit;
    final quiet = [for (final c in level.children) if (c.isQuiet) c]..sort((a, b) => b.voters.compareTo(a.voters));
    final waiting = u.branches - u.started;
    // Only where enough voters are marked for a share to mean something.
    final strong = [for (final c in level.children) if (c.marked >= 50) c]
      ..sort((a, b) => b.withUsRate!.compareTo(a.withUsRate!));
    String share(TreeUnit c) => '${voterPct(c.withUs, c.marked)}% ${tr('with us')}';

    final rows = <(IconData, Color, String, String, VoidCallback?)>[
      if (waiting > 0)
        (
          Icons.hourglass_empty_rounded,
          OrgColors.warning,
          tr('$waiting of ${u.branches} branches have no voters yet'),
          tr('No houses are linked to them'),
          null,
        ),
      if (quiet.isNotEmpty)
        (
          Icons.notifications_paused_outlined,
          OrgColors.brandRed,
          '${tr('Quiet this week')}: ${_names(quiet)}',
          tr('No house visits in the last 7 days'),
          () => onOpen(quiet.first),
        ),
      if (strong.length > 1) ...[
        (
          Icons.emoji_events_outlined,
          OrgColors.success,
          tr('Strongest: ${strong.first.name}'),
          share(strong.first),
          () => onOpen(strong.first),
        ),
        (
          Icons.warning_amber_rounded,
          OrgColors.brandRed,
          tr('Weakest: ${strong.last.name}'),
          share(strong.last),
          () => onOpen(strong.last),
        ),
      ],
      if (u.undecided > 0)
        (
          Icons.help_outline_rounded,
          VoterLeaning.undecided.color,
          tr('${voterNum(u.undecided)} undecided voters'),
          tr('Worth another visit'),
          null,
        ),
    ];
    if (rows.isEmpty) {
      return OrgCard(
        child: EmptyHint(
          icon: u.voters == 0 ? Icons.how_to_vote_outlined : Icons.verified_rounded,
          message: u.voters == 0 ? 'No voters are linked to your committees yet.' : 'Every committee is at work this week.',
        ),
      );
    }
    return OrgCard(
      padding: const EdgeInsets.fromLTRB(14, 6, 8, 6),
      child: Column(
        children: [
          for (final (i, r) in rows.indexed) ...[
            if (i > 0) const Divider(height: 1, color: OrgColors.line, indent: 48),
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: r.$5,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration:
                          BoxDecoration(color: r.$2.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10)),
                      child: Icon(r.$1, size: 19, color: r.$2),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          m.Text(r.$3,
                              style:
                                  const TextStyle(color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w600)),
                          m.Text(r.$4, style: const TextStyle(color: OrgColors.muted, fontSize: 12)),
                        ],
                      ),
                    ),
                    if (r.$5 != null) const Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
