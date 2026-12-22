import 'dart:async';

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;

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
// opens its figures and the committees under it, in the same tree. Numbers
// only; names start at the branch's own voter list.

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
      setState(() {
        _root = r;
        _loaded = true;
        _failed = false;
      });
      for (final id in _open.where(_under.containsKey).toList()) {
        unawaited(_loadUnder(id));
      }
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

  /// One open at a time on each level, so the list stays short.
  void _toggle(TreeUnit u, List<TreeUnit> siblings) {
    final wasOpen = _open.contains(u.id);
    setState(() {
      _open.removeAll([for (final s in siblings) s.id]);
      if (!wasOpen) _open.add(u.id);
    });
    if (!wasOpen && u.level != OrgLevel.branch && !_under.containsKey(u.id)) unawaited(_loadUnder(u.id));
  }

  /// A branch opens its dashboard: numbers for everyone; the lists behind it
  /// only for those who see names (the dashboard checks).
  void _openVoters(TreeUnit u) => Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => VoterDashboardScreen(scope: VoterScope.branch(null, u.id), title: u.name)));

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
        _Attention(
          level: root,
          onLink: widget.onLink,
          onOpen: (c) {
            if (!_open.contains(c.id)) _toggle(c, root.children);
          },
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 38,
          child: ListView(
            scrollDirection: Axis.horizontal,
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
        OrgCard(
          padding: const EdgeInsets.fromLTRB(10, 10, 12, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _UnitRow(unit: u, measure: _measure, depth: 0, open: true, onTap: null),
              const Divider(height: 12, color: OrgColors.line),
              Text(_measure.order, style: const TextStyle(color: OrgColors.muted, fontSize: 12)),
              ..._rows(u.id, root.children, 0),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _rows(String parent, List<TreeUnit> units, int depth) {
    final empty = [for (final u in units) if (u.isEmpty) u];
    final shown = _measure.sorted([for (final u in units) if (!u.isEmpty) u]);
    final all = _showEmpty.contains(parent);
    return [
      for (final u in [...shown, if (all) ...empty]) ...[
        _UnitRow(
          unit: u,
          measure: _measure,
          depth: depth,
          open: _open.contains(u.id),
          onTap: () => _toggle(u, units),
        ),
        if (_open.contains(u.id)) ..._inside(u, depth + 1),
      ],
      if (empty.isNotEmpty)
        _Indent(
          depth: depth,
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => setState(() => all ? _showEmpty.remove(parent) : _showEmpty.add(parent)),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 11),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      empty.length == 1 ? '1 committee has no voters yet' : '${empty.length} committees have no voters yet',
                      style: const TextStyle(color: OrgColors.muted, fontSize: 12.5, fontWeight: FontWeight.w600),
                    ),
                  ),
                  Icon(all ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: OrgColors.muted, size: 20),
                ],
              ),
            ),
          ),
        ),
    ];
  }

  /// An open committee: its figures, then the committees under it.
  List<Widget> _inside(TreeUnit u, int depth) {
    final under = _under[u.id];
    return [
      _Indent(depth: depth, child: _Figures(unit: u, onVoters: () => _openVoters(u))),
      if (u.level != OrgLevel.branch)
        if (_failedUnits.contains(u.id))
          _Indent(
            depth: depth,
            child: InkWell(
              onTap: () => _loadUnder(u.id),
              child: const Padding(
                padding: EdgeInsets.all(12),
                child: Text('Could not load. Tap to try again.', style: TextStyle(color: OrgColors.muted, fontSize: 13)),
              ),
            ),
          )
        else if (under == null)
          _Indent(
            depth: depth,
            child: const Padding(
              padding: EdgeInsets.symmetric(vertical: 14),
              child: LinearProgressIndicator(minHeight: 3, color: OrgColors.brandRed, backgroundColor: OrgColors.line),
            ),
          )
        else if (under.isEmpty)
          _Indent(
            depth: depth,
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 6, vertical: 10),
              child: Text('No committees added under this one yet.',
                  style: TextStyle(color: OrgColors.muted, fontSize: 12.5)),
            ),
          )
        else
          ..._rows(u.id, under, depth),
    ];
  }
}

/// The line down the left that makes it read as a tree.
class _Indent extends StatelessWidget {
  const _Indent({required this.depth, required this.child});

  final int depth;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    var out = child;
    for (var i = 0; i < depth; i++) {
      out = Container(
        margin: const EdgeInsets.only(left: 10),
        padding: const EdgeInsets.only(left: 6),
        decoration: const BoxDecoration(border: Border(left: BorderSide(color: OrgColors.line, width: 1.5))),
        child: out,
      );
    }
    return out;
  }
}

class _UnitRow extends StatelessWidget {
  const _UnitRow({required this.unit, required this.measure, required this.depth, required this.open, required this.onTap});

  final TreeUnit unit;
  final TreeMeasure measure;
  final int depth;
  final bool open;

  /// Null for the person's own committee at the top.
  final VoidCallback? onTap;

  static Color _rateColor(double r) => r >= 0.5
      ? OrgColors.success
      : r >= 0.2
          ? OrgColors.warning
          : OrgColors.brandRed;

  @override
  Widget build(BuildContext context) {
    final u = unit;
    final none = u.voters == 0;
    final voters = tr('${voterNum(u.voters)} voters');

    final (String value, Color color, String sub) = none
        ? (
            '–',
            OrgColors.muted,
            u.noBranch > 0 ? tr('${voterNum(u.noBranch)} voters have no branch yet') : tr('No voters yet'),
          )
        : switch (measure) {
            TreeMeasure.fieldWork => (
                '${voterPct(u.updated, u.voters)}%',
                _rateColor(u.updatedRate),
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

    return _Indent(
      depth: depth,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 9),
          child: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: u.level.color.withValues(alpha: open ? 1 : 0.10),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(u.level.icon, size: 17, color: open ? Colors.white : u.level.color),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(u.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w600)),
                    m.Text(sub, style: const TextStyle(color: OrgColors.muted, fontSize: 12)),
                    if (!none && measure == TreeMeasure.fieldWork) ...[
                      const SizedBox(height: 5),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: u.updatedRate,
                          minHeight: 5,
                          backgroundColor: OrgColors.line,
                          color: color,
                        ),
                      ),
                    ],
                    if (!none && measure == TreeMeasure.withUs && u.marked > 0) ...[
                      const SizedBox(height: 5),
                      _SplitBar(unit: u),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 10),
              m.Text(value, style: TextStyle(color: color, fontSize: 15, fontWeight: FontWeight.w600)),
              if (onTap != null)
                Icon(open ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: OrgColors.muted, size: 20),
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
class _Figures extends StatelessWidget {
  const _Figures({required this.unit, required this.onVoters});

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
  const _Attention({required this.level, required this.onLink, required this.onOpen});

  final TreeLevel level;
  final VoidCallback? onLink;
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
      if (u.noBranch > 0)
        (
          Icons.link_off_rounded,
          OrgColors.warning,
          tr('${voterNum(u.noBranch)} voters have no branch yet'),
          tr('Link their houses to a branch, so somebody visits them'),
          onLink,
        ),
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
