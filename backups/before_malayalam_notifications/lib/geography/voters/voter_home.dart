import 'dart:async';

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;
import 'package:flutter/services.dart';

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
import 'voter_widgets.dart' show voterNum, voterPct;
import 'voter_work_cards.dart' show VisitRing;

// The Voters page of a branch or a booth, for those who work with its voters.
// Three things only: this evening's walk, where all the voters stand in five
// groups that add up, and a few doors. Everything else is behind a door.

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
    if (w == null) {
      return _failed
          ? PaperCard(
              onTap: _load,
              child: const EmptyHint(icon: Icons.cloud_off_rounded, message: 'Could not load. Tap to try again.'),
            )
          : const SkeletonList();
    }
    if (w.voters == 0) {
      return const PaperCard(
        child: EmptyHint(
          icon: Icons.how_to_vote_outlined,
          message: 'No voters here yet. They show once the roll is loaded and houses are linked.',
        ),
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _hero(w),
      const SizedBox(height: 32),
      _GroupsCard(walk: w, onOpen: (g) => _go(VoterGroupScreen(scope: widget.scope, title: widget.name, group: g))),
      const SizedBox(height: 24),
      _doors(w),
    ]);
  }

  // ------------------------------------------------------------------ hero

  Widget _hero(VoterWalk w) {
    final now = DateTime.now();
    final by = {for (final h in w.houses) h.id: h};
    final begun = [for (final id in _begun?.ids ?? const <String>[]) if (by[id] case final h?) h];
    final done = begun.where((h) => h.goneToday(now)).length;
    final fresh = begun.isEmpty ? w.pick(_size, at: now) : null;
    final stops = begun.isEmpty ? fresh!.stops : begun;
    final first = stops.where((h) => h.first).length;
    return _HeroFrame(
      eyebrow: widget.eyebrow,
      name: widget.name,
      line: widget.line,
      visited: w.visited,
      total: w.voters,
      child: !_visits
          ? Row(children: [
              for (final (v, l) in [
                (voterNum(w.voters), 'Voters'),
                (voterNum(w.houses.length), 'Houses'),
                (voterNum(w.ofSide(VoterSide.ours)), 'Ours'),
              ])
                Expanded(child: _Figure(v, l)),
            ])
          : begun.isNotEmpty && done >= begun.length
              ? _HeroSay(
                  title: 'Walk done for today',
                  line: '${voterNum(done)} ${done == 1 ? 'house' : 'houses'}. Well done.',
                  button: 'Go to more houses',
                  icon: Icons.add_rounded,
                  onTap: _more,
                )
              : begun.isNotEmpty
                  ? _HeroSay(
                      title: 'Go on with your walk',
                      line: '$done of ${begun.length} houses done',
                      progress: done / begun.length,
                      button: tr('Next: ${stops.firstWhere((h) => !h.goneToday(now)).label}'),
                      raw: true,
                      icon: Icons.arrow_forward_rounded,
                      onTap: () => _start(stops),
                      other: 'Choose other houses',
                      onOther: _more,
                    )
                  : stops.isEmpty
                      ? _HeroSay(
                          title: 'Nothing to visit today',
                          line: w.nextDue == null
                              ? 'Every house is visited.'
                              : 'The next second visits are due on ${formatDate(w.nextDue!)}.',
                        )
                      : _HeroSay(
                          title: '${stops.length} ${stops.length == 1 ? 'house' : 'houses'} for this evening',
                          line: [
                            if (first > 0) '$first ${first == 1 ? 'first visit' : 'first visits'}',
                            if (stops.length > first) '${stops.length - first} to talk again',
                            if (fresh!.helping && w.shared) 'yours are done, these are your team\'s',
                          ].join(' · '),
                          sizes: _size,
                          onSize: (n) {
                            HapticFeedback.selectionClick();
                            setState(() => _size = n);
                            unawaited(EveningWalk.setSize(n));
                          },
                          button: 'Start walking',
                          icon: Icons.directions_walk_rounded,
                          onTap: () => _start(stops),
                        ),
    );
  }

  // ----------------------------------------------------------------- doors

  Widget _doors(VoterWalk w) {
    final ours = w.ofSide(VoterSide.ours);
    final (rival, most) = [
      for (final s in const [VoterSide.udf, VoterSide.bjp, VoterSide.other]) (s, w.ofSide(s)),
    ].reduce((a, b) => b.$2 > a.$2 ? b : a);
    final lead = ours - most;
    final walkers = {for (final t in w.teams) for (final (i, x) in t.members.indexed) if (t.parts[i] > 0) x.id};
    final mine = w.houses.where((h) => h.owner?.isMe ?? false).length;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _ReportDoor(
        title: w.sideNoted < 50
            ? 'Report'
            : lead > 0
                ? 'We are ahead by ${voterNum(lead)}'
                : lead < 0
                    ? '${rival.label} is ahead by ${voterNum(-lead)}'
                    : 'It is level',
        line: w.sideNoted < 50
            ? 'Clearer after 50 voters are noted'
            : 'Open the report: where we stand, the work, the people',
        onTap: () => _go(VoterReportScreen(scope: widget.scope, title: widget.name)),
      ),
      const SizedBox(height: 14),
      PaperCard(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(children: [
          for (final (i, d) in [
            _Door(Icons.grid_view_rounded, 'All houses', 'Every house on one page, ${voterNum(w.houses.length)}',
                () => _go(HousesScreen(scope: widget.scope, title: widget.name))),
            _Door(Icons.people_alt_outlined, 'All voters', 'Search and filter ${voterNum(w.voters)} names',
                () => _go(VoterListScreen(scope: widget.scope, title: widget.name))),
            if (w.teams.isNotEmpty || widget.team.isNotEmpty)
              _Door(
                  Icons.groups_2_outlined,
                  'Team',
                  walkers.length > 1
                      ? '${walkers.length} people share the houses${mine > 0 ? ', ${voterNum(mine)} are yours' : ''}'
                      : 'Who works with these voters',
                  () => _go(VoterTeamScreen(scope: widget.scope, title: widget.name, tiles: widget.team))),
            if (widget.checks.isNotEmpty)
              _Door(Icons.fact_check_outlined, 'Checks and dates', 'Duplicates, latest visits, birthdays',
                  () => _go(VoterTilesScreen(title: 'Checks and dates', subtitle: widget.name, tiles: widget.checks)),
                  count: widget.checkCount),
          ].indexed) ...[
            if (i > 0) const Divider(height: 1, color: Pal.edge, indent: 66),
            d,
          ],
        ]),
      ),
    ]);
  }
}

// -------------------------------------------------------------------- hero

class _HeroFrame extends StatelessWidget {
  const _HeroFrame({
    required this.eyebrow,
    required this.name,
    required this.line,
    required this.visited,
    required this.total,
    required this.child,
  });

  final String eyebrow;
  final String name;
  final String line;
  final int visited;
  final int total;
  final Widget child;

  static const soft = Color(0xFFF6D9D6);

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          gradient: Pal.hero,
          boxShadow: [BoxShadow(color: Pal.redDeep.withValues(alpha: 0.26), blurRadius: 30, offset: const Offset(0, 14))],
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (eyebrow.isNotEmpty) ...[
                    Text(eyebrow, style: const TextStyle(color: soft, fontSize: 12.5, fontWeight: FontWeight.w500)),
                    const SizedBox(height: 2),
                  ],
                  Text(name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Pal.serif(size: 21, color: Colors.white, height: 1.15)),
                  if (line.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    m.Text(line,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: soft, fontSize: 12.5, height: 1.35)),
                  ],
                ]),
              ),
              const SizedBox(width: 14),
              VisitRing(share: total == 0 ? 0 : visited / total, label: '${voterPct(visited, total)}%', size: 76),
            ]),
            const SizedBox(height: 16),
            Container(height: 1, color: Colors.white.withValues(alpha: 0.16)),
            const SizedBox(height: 16),
            child,
          ]),
        ),
      );
}

class _Figure extends StatelessWidget {
  const _Figure(this.value, this.label);

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        m.Text(value, style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w700, height: 1.15)),
        Text(label, style: const TextStyle(color: _HeroFrame.soft, fontSize: 12.5)),
      ]);
}

/// One thing to do now, large, with one button.
class _HeroSay extends StatelessWidget {
  const _HeroSay({
    required this.title,
    required this.line,
    this.button,
    this.raw = false,
    this.icon,
    this.onTap,
    this.progress,
    this.sizes,
    this.onSize,
    this.other,
    this.onOther,
  });

  final String title;
  final String line;
  final String? button;

  /// The button carries a house name: not to be translated.
  final bool raw;
  final IconData? icon;
  final VoidCallback? onTap;
  final double? progress;

  /// How many houses, when it can still be chosen.
  final int? sizes;
  final ValueChanged<int>? onSize;
  final String? other;
  final VoidCallback? onOther;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(title, style: Pal.serif(size: 27, color: Colors.white, height: 1.12)),
        const SizedBox(height: 5),
        Text(line, style: const TextStyle(color: _HeroFrame.soft, fontSize: 14, height: 1.35)),
        if (progress != null) ...[
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
                value: progress, minHeight: 7, color: Colors.white, backgroundColor: Colors.white.withValues(alpha: 0.2)),
          ),
        ],
        if (sizes != null) ...[
          const SizedBox(height: 14),
          Row(children: [
            const Expanded(
              child: Text('How many houses?', style: TextStyle(color: _HeroFrame.soft, fontSize: 13, fontWeight: FontWeight.w500)),
            ),
            for (final n in const [10, 15, 20])
              Semantics(
                button: true,
                selected: n == sizes,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onSize!(n),
                  child: Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: Container(
                      width: 52,
                      height: 44,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: n == sizes ? Colors.white : Colors.white.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: m.Text('$n',
                          style: TextStyle(
                              color: n == sizes ? Pal.red : Colors.white, fontSize: 15.5, fontWeight: FontWeight.w700)),
                    ),
                  ),
                ),
              ),
          ]),
        ],
        if (button != null) ...[
          const SizedBox(height: 16),
          FilledButton(
            onPressed: onTap,
            style: FilledButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: Pal.red,
              minimumSize: const Size.fromHeight(56),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            ),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              if (icon != null && icon != Icons.arrow_forward_rounded) ...[Icon(icon, size: 23), const SizedBox(width: 9)],
              Flexible(
                child: m.Text(raw ? button! : tr(button!),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700)),
              ),
              if (icon == Icons.arrow_forward_rounded) ...[const SizedBox(width: 9), Icon(icon, size: 22)],
            ]),
          ),
        ],
        if (other != null)
          TextButton(
            onPressed: onOther,
            style: TextButton.styleFrom(foregroundColor: Colors.white, minimumSize: const Size.fromHeight(44)),
            child: Text(other!, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
          ),
      ]);
}

// ------------------------------------------------------------------ groups

/// Every voter once: a bar, and a row for each group with what is in it.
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
      Text('Where our ${voterNum(walk.voters)} voters stand', style: Pal.serif(size: 21, height: 1.2)),
      const SizedBox(height: 14),
      ExcludeSemantics(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(9),
          child: SizedBox(
            height: 18,
            child: Row(children: [
              for (final g in shown)
                Expanded(
                  flex: walk.groups[g]!,
                  child: Container(margin: EdgeInsets.only(right: g == shown.last ? 0 : 2), color: g.color),
                ),
            ]),
          ),
        ),
      ),
      const SizedBox(height: 14),
      PaperCard(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(children: [
          for (final g in shown) ...[
            if (g != shown.first) const Divider(height: 1, color: Pal.edge, indent: 66),
            InkWell(
              onTap: () => onOpen(g),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 13, 12, 13),
                child: Row(children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(color: g.color.withValues(alpha: 0.13), borderRadius: BorderRadius.circular(12)),
                    child: Icon(g.icon, color: Color.lerp(g.color, Colors.black, 0.18), size: 20),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(g.label, style: const TextStyle(color: Pal.ink, fontSize: 15.5, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 1),
                      Text(_line(g),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Pal.muted, fontSize: 12.5, height: 1.3)),
                    ]),
                  ),
                  const SizedBox(width: 10),
                  m.Text(voterNum(walk.groups[g]!),
                      style: const TextStyle(color: Pal.ink, fontSize: 21, fontWeight: FontWeight.w700, letterSpacing: -0.4)),
                  const SizedBox(width: 2),
                  const Icon(Icons.chevron_right_rounded, color: Pal.muted, size: 22),
                ]),
              ),
            ),
          ],
        ]),
      ),
    ]);
  }
}

// ------------------------------------------------------------------- doors

class _Door extends StatelessWidget {
  const _Door(this.icon, this.title, this.line, this.onTap, {this.count = 0});

  final IconData icon;
  final String title;
  final String line;
  final VoidCallback onTap;
  final int count;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 13, 12, 13),
          child: Row(children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(color: Pal.cream, borderRadius: BorderRadius.circular(12)),
              child: Icon(icon, color: Pal.inkSoft, size: 20),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(color: Pal.ink, fontSize: 15.5, fontWeight: FontWeight.w600)),
                const SizedBox(height: 1),
                Text(line,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Pal.muted, fontSize: 12.5, height: 1.3)),
              ]),
            ),
            if (count > 0)
              Container(
                constraints: const BoxConstraints(minWidth: 24),
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3.5),
                decoration: BoxDecoration(color: Pal.red, borderRadius: BorderRadius.circular(20)),
                child: m.Text('$count',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12)),
              ),
            const Icon(Icons.chevron_right_rounded, color: Pal.muted, size: 22),
          ]),
        ),
      );
}

/// The report's own headline on the way in, so one look is often enough.
class _ReportDoor extends StatelessWidget {
  const _ReportDoor({required this.title, required this.line, required this.onTap});

  final String title;
  final String line;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => VoterReportCard(title: title, line: line, onTap: onTap);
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
