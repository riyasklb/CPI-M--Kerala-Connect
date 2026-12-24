import 'dart:async';

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;
import 'package:flutter/services.dart';

import '../../home/look.dart';
import '../../home/page_bar.dart';
import '../../home/party_style.dart';
import '../../l10n/l10n.dart';
import '../../organisation/org_ui.dart';
import '../../organisation/utils/org_format.dart' show formatDate;
import '../geo_repository.dart';
import 'house_visit_screen.dart';
import 'voter_data.dart';
import 'voter_group_screen.dart';
import 'voter_house_wall.dart';
import 'voter_list_screen.dart';
import 'voter_report_screen.dart';
import 'voter_team_screen.dart';
import 'voter_walk.dart';
import 'voter_widgets.dart' show voterNum;

// The Voters page of a branch or a booth, for those who work with its voters.
// Three things only: this evening's walk, where all the voters stand in five
// groups that add up, and a few doors. Everything else is behind a door.
// In the new look (home/look.dart): one red block, thin lines, no cards.

class VoterHome extends StatefulWidget {
  const VoterHome({
    super.key,
    required this.scope,
    required this.name,
    this.eyebrow = '',
    this.line = '',
    this.reload = 0,
    this.team = const [],
    this.checks = const [],
    this.checkCount = 0,
    this.onChanged,
    this.page = false,
  });

  final VoterScope scope;
  final String name;
  final String eyebrow;

  /// The polling station, under the name.
  final String line;

  /// Changes when the page above is refreshed.
  final int reload;

  /// Tiles for the "Team" and "Check the list" pages; without any, no door.
  final List<Widget> team;
  final List<Widget> checks;

  /// Things waiting under "Check the list".
  final int checkCount;
  final VoidCallback? onChanged;

  /// The whole width of the page is this widget's: it keeps its own margins
  /// (the Voters tab). False inside a page that already has margins.
  final bool page;

  @override
  State<VoterHome> createState() => _VoterHomeState();
}

class _VoterHomeState extends State<VoterHome> {
  VoterWalk? _w;
  EveningWalk? _begun;
  int _size = 15;
  bool _failed = false;

  bool get _visits => GeoRepository.instance.canUpdateVoters;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(VoterHome old) {
    super.didUpdateWidget(old);
    if (old.reload != widget.reload ||
        old.scope.partId != widget.scope.partId ||
        old.scope.branchId != widget.scope.branchId) {
      _load();
    }
  }

  Future<void> _load() async {
    if (_failed) setState(() => _failed = false);
    try {
      final w = await VoterWalk.load(widget.scope);
      final begun = await EveningWalk.read(widget.scope);
      final size = await EveningWalk.size();
      if (!mounted) return;
      setState(() {
        _w = w;
        _begun = begun;
        _size = size;
      });
    } catch (e) {
      debugPrint('voter home: $e');
      if (mounted) setState(() => _failed = _w == null);
    }
  }

  void _again() => widget.onChanged == null ? _load() : widget.onChanged!();

  Future<void> _go(Widget page) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
    if (mounted) _again();
  }

  Future<void> _start(List<WalkHouse> stops) async {
    if (_begun == null) await EveningWalk.begin(widget.scope, stops);
    if (!mounted) return;
    await HouseVisitScreen.open(context, widget.scope, stops: [for (final h in stops) h.id]);
    if (mounted) _again();
  }

  Future<void> _more() async {
    await EveningWalk.clear(widget.scope);
    if (mounted) setState(() => _begun = null);
  }

  @override
  Widget build(BuildContext context) {
    final w = _w;
    final side = EdgeInsets.symmetric(horizontal: widget.page ? 24 : 0);
    if (w == null) {
      return Padding(
        padding: side,
        child: _failed
            ? PaperCard(
                onTap: _load,
                child: const EmptyHint(icon: Icons.cloud_off_rounded, message: 'Could not load. Tap to try again.'),
              )
            : const SkeletonList(),
      );
    }
    if (w.voters == 0) {
      return Padding(
        padding: side,
        child: const PaperCard(
          child: EmptyHint(
            icon: Icons.how_to_vote_outlined,
            message: 'No voters here yet. They show once the roll is loaded and houses are linked.',
          ),
        ),
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(padding: EdgeInsets.symmetric(horizontal: widget.page ? 16 : 0), child: _hero(w)),
      const SizedBox(height: 44),
      Padding(
        padding: side,
        child: _GroupsCard(walk: w, onOpen: (g) => _go(VoterGroupScreen(scope: widget.scope, title: widget.name, group: g))),
      ),
      const SizedBox(height: 44),
      Padding(padding: side, child: _report(w)),
      const SizedBox(height: 18),
      Padding(padding: side, child: _doors(w)),
    ]);
  }

  // ------------------------------------------------------------------ hero

  /// The red block: how many houses are visited, every house as a dot, and
  /// this evening's walk with its one button.
  Widget _hero(VoterWalk w) {
    final t = WalkToday(w, _begun, _size);
    final walking = _visits && (t.state == WalkState.fresh || t.state == WalkState.going);
    final tonight = walking ? {for (final h in t.stops) if (!h.goneToday(t.now)) h.id} : const <String>{};
    final houses = w.houses.length;
    return LxHero(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        LxBigFigure(
          figure: voterNum(w.housesSeen),
          word: '${tr('of')} ${voterNum(houses)} ${tr(houses == 1 ? 'house' : 'houses')}',
          line: tr('visited so far'),
          size: 104,
        ),
        const SizedBox(height: 22),
        HouseDots(houses: w.houses, tonight: tonight),
        const SizedBox(height: 14),
        _Legend(tonight: tonight.isNotEmpty),
        const SizedBox(height: 20),
        if (_visits) ...[
          Container(height: 1, color: Lx.redLine),
          const SizedBox(height: 18),
          ..._walkWords(t),
        ] else
          LxStats(
            [
              (voterNum(w.voters), tr('Voters')),
              (voterNum(houses), tr('Houses')),
              (voterNum(w.ofSide(VoterSide.ours)), tr('Ours')),
            ],
            onRed: true,
          ),
      ]),
    );
  }

  /// What to do about the walk right now.
  List<Widget> _walkWords(WalkToday t) {
    final n = t.stops.length;
    Widget title(String s) => Text(s, style: Lx.serif(30, color: Colors.white, italic: true, height: 1.05));
    Widget line(String s) => Padding(
          padding: const EdgeInsets.only(top: 5),
          child: m.Text(s, style: const TextStyle(color: Lx.tint, fontSize: 13.5, height: 1.35)),
        );
    switch (t.state) {
      case WalkState.done:
        return [
          title('Walk done for today'),
          line('${voterNum(t.done)} ${tr(t.done == 1 ? 'house' : 'houses')}. ${tr('Well done.')}'),
          const SizedBox(height: 18),
          LxButton('Go to more houses', fill: LxFill.white, wide: true, onTap: _more),
        ];
      case WalkState.going:
        return [
          title('Go on with your walk'),
          line('${t.done} ${tr('of')} $n ${tr('houses done')}'),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: LinearProgressIndicator(
                value: t.done / n, minHeight: 3, color: Colors.white, backgroundColor: Lx.redLine),
          ),
          const SizedBox(height: 18),
          LxButton('${tr('Next')}: ${t.next?.label ?? ''}',
              raw: true, fill: LxFill.white, wide: true, onTap: () => _start(t.stops)),
          TextButton(
            onPressed: _more,
            style: TextButton.styleFrom(foregroundColor: Colors.white, minimumSize: const Size.fromHeight(44)),
            child: const Text('Choose other houses', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
          ),
        ];
      case WalkState.none:
        return [
          title('Nothing to visit today'),
          line(t.nextDue == null
              ? tr('Every house is visited.')
              : '${tr('The next second visits are due on')} ${formatDate(t.nextDue!)}.'),
        ];
      case WalkState.fresh:
        final first = t.first;
        return [
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Houses this evening',
                    style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w500)),
                const SizedBox(height: 2),
                m.Text(
                  [
                    if (first > 0) '$first ${tr(first == 1 ? 'first visit' : 'first visits')}',
                    if (n > first) '${n - first} ${tr('to talk again')}',
                    if (t.helping) tr('yours are done, these are your team\'s'),
                  ].join(', '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Lx.tint, fontSize: 13, height: 1.3),
                ),
              ]),
            ),
            for (final k in const [10, 15, 20])
              _SizeChip(
                k,
                picked: k == _size,
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() => _size = k);
                  unawaited(EveningWalk.setSize(k));
                },
              ),
          ]),
          const SizedBox(height: 18),
          LxButton('Start walking', fill: LxFill.white, wide: true, onTap: () => _start(t.stops)),
        ];
    }
  }

  // ---------------------------------------------------------------- report

  /// Who is ahead, on the way in to the report.
  Widget _report(VoterWalk w) {
    final ours = w.ofSide(VoterSide.ours);
    final others = [
      for (final s in const [VoterSide.udf, VoterSide.bjp, VoterSide.other]) (s, w.ofSide(s)),
    ];
    final (rival, most) = others.reduce((a, b) => b.$2 > a.$2 ? b : a);
    final lead = ours - most;
    final enough = w.sideNoted >= 50;
    final top = ours > most ? ours : most;
    void open() => _go(VoterReportScreen(scope: widget.scope, title: widget.name));
    Widget bar(String label, int v, Color c) => SizedBox(
          height: 30,
          child: Row(children: [
            SizedBox(width: 52, child: Text(label, style: const TextStyle(color: Lx.ink, fontSize: 14))),
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: top == 0 ? 0.03 : (v / top).clamp(0.03, 1.0).toDouble(),
                  child: Container(
                    height: 6,
                    decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3)),
                  ),
                ),
              ),
            ),
            SizedBox(
              width: 48,
              child: m.Text(voterNum(v),
                  textAlign: TextAlign.right,
                  style: const TextStyle(color: Lx.ink, fontSize: 14, fontWeight: FontWeight.w600)),
            ),
          ]),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      LxTitle('Report', action: 'Open', onAction: open),
      const SizedBox(height: 10),
      InkWell(
        onTap: open,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
          decoration: BoxDecoration(border: Border.all(color: Lx.line), borderRadius: BorderRadius.circular(20)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
              !enough
                  ? 'Clearer after 50 voters are noted'
                  : lead > 0
                      ? 'We are ahead by ${voterNum(lead)}'
                      : lead < 0
                          ? '${rival.label} is ahead by ${voterNum(-lead)}'
                          : 'It is level',
              style: Lx.serif(enough ? 34 : 26, height: 1.05),
            ),
            const SizedBox(height: 8),
            Text(
              enough ? 'Among the voters whose side is noted. Not a forecast.' : 'Where we stand, the work, the people',
              style: const TextStyle(color: Lx.muted, fontSize: 13.5, height: 1.35),
            ),
            if (enough) ...[
              const SizedBox(height: 14),
              bar(VoterSide.ours.label, ours, Lx.red),
              for (final (s, v) in others) bar(s.label, v, Lx.ink),
            ],
          ]),
        ),
      ),
    ]);
  }

  // ----------------------------------------------------------------- doors

  Widget _doors(VoterWalk w) {
    final walkers = {for (final t in w.teams) for (final (i, x) in t.members.indexed) if (t.parts[i] > 0) x.id};
    final doors = <(String, String, bool, VoidCallback)>[
      ('All houses', voterNum(w.houses.length), false, () => _go(HousesScreen(scope: widget.scope, title: widget.name))),
      ('All voters', voterNum(w.voters), false, () => _go(VoterListScreen(scope: widget.scope, title: widget.name))),
      if (w.teams.isNotEmpty || widget.team.isNotEmpty)
        (
          'Team',
          walkers.length > 1 ? '${walkers.length} ${tr('people')}' : '',
          false,
          () => _go(VoterTeamScreen(scope: widget.scope, title: widget.name, tiles: widget.team)),
        ),
      if (widget.checks.isNotEmpty)
        (
          'Checks and dates',
          widget.checkCount > 0 ? '${widget.checkCount} ${tr('to check')}' : '',
          widget.checkCount > 0,
          () => _go(VoterTilesScreen(title: 'Checks and dates', subtitle: widget.name, tiles: widget.checks)),
        ),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final (i, (title, meta, alert, onTap)) in doors.indexed)
        LxRow(title: title, meta: meta, alert: alert, last: i == doors.length - 1, onTap: onTap),
    ]);
  }
}

// -------------------------------------------------------------------- hero

/// 10, 15 or 20 houses for the evening.
class _SizeChip extends StatelessWidget {
  const _SizeChip(this.n, {required this.picked, required this.onTap});

  final int n;
  final bool picked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: picked,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.only(left: 8),
            child: Container(
              width: 46,
              height: 46,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: picked ? Colors.white : Colors.transparent,
                border: Border.all(color: Colors.white),
              ),
              child: m.Text('$n',
                  style: TextStyle(color: picked ? Lx.ink : Colors.white, fontSize: 15, fontWeight: FontWeight.w600)),
            ),
          ),
        ),
      );
}

/// Every house as a dot, in the order of the roll: white once somebody there
/// has been met, a ring for this evening's houses, faint for the rest. With
/// very many houses, one thin line instead.
class HouseDots extends StatelessWidget {
  const HouseDots({super.key, required this.houses, this.tonight = const {}});

  final List<WalkHouse> houses;

  /// Ids of the houses still to go to this evening.
  final Set<String> tonight;

  static const _most = 1200;

  @override
  Widget build(BuildContext context) {
    final n = houses.length;
    final seen = houses.where((h) => h.seen).length;
    final label = '$seen ${tr('of')} $n ${tr('houses visited')}';
    if (n == 0) return const SizedBox.shrink();
    if (n > _most) {
      return Semantics(
        label: label,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: LinearProgressIndicator(
              value: seen / n, minHeight: 4, color: Colors.white, backgroundColor: Lx.redLine),
        ),
      );
    }
    final cols = n <= 300 ? 23 : n <= 700 ? 36 : 46;
    return Semantics(
      label: label,
      child: LayoutBuilder(builder: (context, c) {
        final pitch = c.maxWidth / (cols - 0.38);
        final rows = (n / cols).ceil();
        return SizedBox(
          height: rows * pitch - pitch * 0.38,
          child: CustomPaint(painter: _DotsPainter(houses, tonight, cols, pitch)),
        );
      }),
    );
  }
}

class _DotsPainter extends CustomPainter {
  _DotsPainter(this.houses, this.tonight, this.cols, this.pitch);

  final List<WalkHouse> houses;
  final Set<String> tonight;
  final int cols;
  final double pitch;

  @override
  void paint(Canvas canvas, Size size) {
    final r = pitch * 0.31;
    final white = Paint()..color = Colors.white;
    final faint = Paint()..color = Lx.redLine;
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = r > 3 ? 1.5 : 1.1
      ..color = Colors.white;
    for (final (i, h) in houses.indexed) {
      final c = Offset((i % cols) * pitch + r, (i ~/ cols) * pitch + r);
      if (tonight.contains(h.id)) {
        canvas.drawCircle(c, r - ring.strokeWidth / 2, ring);
      } else {
        canvas.drawCircle(c, r, h.seen ? white : faint);
      }
    }
  }

  @override
  bool shouldRepaint(_DotsPainter old) => true;
}

class _Legend extends StatelessWidget {
  const _Legend({required this.tonight});

  /// Some houses are picked for this evening.
  final bool tonight;

  @override
  Widget build(BuildContext context) {
    Widget item(String label, {Color? fill, bool ring = false}) => Row(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 9,
            height: 9,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: fill,
              border: ring ? Border.all(color: Colors.white, width: 1.4) : null,
            ),
          ),
          const SizedBox(width: 7),
          Text(label, style: const TextStyle(color: Lx.tint, fontSize: 13)),
        ]);
    return Wrap(spacing: 18, runSpacing: 6, children: [
      item('Visited', fill: Colors.white),
      if (tonight) item('This evening', ring: true),
      item('Not yet', fill: Lx.redLine),
    ]);
  }
}

// ------------------------------------------------------------------ groups

/// Every voter once: a thin bar, and a line for each group with what is in it.
class _GroupsCard extends StatelessWidget {
  const _GroupsCard({required this.walk, required this.onOpen});

  final VoterWalk walk;
  final ValueChanged<VoterGroup> onOpen;

  String _line(VoterGroup g) {
    final p = [for (final x in walk.people) if (x.group == g) x];
    String part(int n, String one) => n == 0 ? '' : '$one ${voterNum(n)}';
    final parts = switch (g) {
      VoterGroup.talk => [
          part(p.where((x) => x.side == VoterSide.canWin).length, 'Can win'),
          part(p.where((x) => x.side == VoterSide.neutral).length, 'Neutral'),
          part(p.where((x) => x.side == null).length, 'Not known'),
          part(p.where((x) => x.side != null && x.side != VoterSide.canWin && x.side != VoterSide.neutral).length, 'Asked again'),
        ],
      VoterGroup.rest => [
          for (final s in const [VoterSide.udf, VoterSide.bjp, VoterSide.other])
            part(p.where((x) => x.side == s).length, s.label),
        ],
      _ => [g.line],
    };
    return parts.where((x) => x.isNotEmpty).join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final shown = [for (final g in VoterGroup.values) if (walk.groups[g]! > 0) g];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Where our ${voterNum(walk.voters)} voters stand', style: Lx.serif(30, height: 1.1)),
      const SizedBox(height: 18),
      ExcludeSemantics(
        child: SizedBox(
          height: 8,
          child: Row(children: [
            for (final g in shown)
              Expanded(
                flex: walk.groups[g]!,
                child: Container(
                  margin: EdgeInsets.only(right: g == shown.last ? 0 : 3),
                  decoration: BoxDecoration(color: g.color, borderRadius: BorderRadius.circular(4)),
                ),
              ),
          ]),
        ),
      ),
      const SizedBox(height: 6),
      for (final g in shown)
        InkWell(
          onTap: () => onOpen(g),
          child: Container(
            constraints: const BoxConstraints(minHeight: 70),
            decoration:
                g == shown.last ? null : const BoxDecoration(border: Border(bottom: BorderSide(color: Lx.line))),
            child: Row(children: [
              Container(width: 10, height: 10, decoration: BoxDecoration(color: g.color, shape: BoxShape.circle)),
              const SizedBox(width: 14),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(g.label, style: const TextStyle(color: Lx.ink, fontSize: 16, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 2),
                    Text(_line(g),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Lx.muted, fontSize: 13.5, height: 1.3)),
                  ]),
                ),
              ),
              const SizedBox(width: 10),
              m.Text(voterNum(walk.groups[g]!), style: Lx.serif(30, height: 1.0)),
              const SizedBox(width: 4),
              Lx.chevron,
            ]),
          ),
        ),
    ]);
  }
}

/// Every house as a square, on a page of its own.
class HousesScreen extends StatefulWidget {
  const HousesScreen({super.key, required this.scope, required this.title});

  final VoterScope scope;
  final String title;

  @override
  State<HousesScreen> createState() => _HousesScreenState();
}

class _HousesScreenState extends State<HousesScreen> {
  int _version = 0;

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Pal.page,
        appBar: palAppBar('All houses', subtitle: widget.title),
        body: ListView(
          padding: EdgeInsets.fromLTRB(20, 10, 20, 40 + MediaQuery.paddingOf(context).bottom),
          children: [
            HouseWall(
              scope: widget.scope,
              canVisit: false,
              version: _version,
              onChanged: () => setState(() => _version++),
            ),
          ],
        ),
      );
}

/// A few tiles on a page of their own.
class VoterTilesScreen extends StatelessWidget {
  const VoterTilesScreen({super.key, required this.title, required this.subtitle, required this.tiles});

  final String title;
  final String subtitle;
  final List<Widget> tiles;

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Pal.page,
        appBar: palAppBar(title, subtitle: subtitle),
        body: ListView(
          padding: EdgeInsets.fromLTRB(20, 14, 20, 40 + MediaQuery.paddingOf(context).bottom),
          children: [TileGrid(children: tiles)],
        ),
      );
}
