import 'dart:math' as math;

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;
import 'package:share_plus/share_plus.dart';

import '../../home/party_style.dart';
import '../../l10n/l10n.dart';
import '../../organisation/org_ui.dart';
import '../../organisation/utils/org_format.dart' show formatDate;
import 'voter_atlas.dart';
import 'voter_big_picture.dart';
import 'voter_data.dart';
import 'voter_demo.dart';
import 'voter_widgets.dart';

// The State Committee's Overview, in the order the office works: where Kerala
// stands (the map), where to send people first, what is stuck, when the house
// visits will be done at this pace, how the constituencies are spread, who
// the voters are, and the booths behind it all. Numbers only, no names.

class StateOverview extends StatefulWidget {
  const StateOverview({
    super.key,
    required this.stats,
    required this.onOpenAc,
    required this.onOpenDistrict,
    required this.onTree,
  });

  final List<AcStat> stats;
  final ValueChanged<AcStat> onOpenAc;

  /// By map key ('d-malappuram').
  final ValueChanged<String> onOpenDistrict;
  final VoidCallback onTree;

  @override
  State<StateOverview> createState() => _StateOverviewState();
}

class _StateOverviewState extends State<StateOverview> {
  BigPicture? _p;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _failed = false);
    try {
      final p = await BigPicture.load();
      if (mounted) setState(() => _p = p);
    } catch (e) {
      debugPrint('voter_big_picture: $e');
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _p;
    Widget pad(Widget w) => Padding(padding: const EdgeInsets.fromLTRB(20, 40, 20, 0), child: w);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KeralaAtlas(
          stats: widget.stats,
          onOpenAc: widget.onOpenAc,
          onOpenDistrict: widget.onOpenDistrict,
          aside: p == null || p.weeks.length < 2 ? null : _WeekPulse(weeks: p.weeks),
        ),
        pad(_GoFirst(stats: widget.stats, onOpen: widget.onOpenAc)),
        if (p == null)
          pad(_failed
              ? PaperCard(
                  onTap: _load,
                  child: const EmptyHint(icon: Icons.cloud_off_rounded, message: 'Could not load. Tap to try again.'),
                )
              : const Center(child: CircularProgressIndicator(color: Pal.red, strokeWidth: 2.5)))
        else ...[
          pad(_Attention(p: p, stats: widget.stats, onOpenAc: widget.onOpenAc, onOpenDistrict: widget.onOpenDistrict, onTree: widget.onTree)),
          if (p.voters > p.visited) pad(_Planner(p: p)),
          pad(_Spread(p: p, stats: widget.stats, onOpen: widget.onOpenAc)),
          pad(_People(p: p)),
          pad(_Booths(p: p, onTree: widget.onTree)),
        ],
      ],
    );
  }
}

/// A heading and its one-line answer; no box around it.
class _Section extends StatelessWidget {
  const _Section({required this.title, this.line, this.action, required this.child});

  final String title;
  final String? line;
  final Widget? action;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: Pal.serif(size: 22, height: 1.15)),
                if (line != null) ...[
                  const SizedBox(height: 4),
                  m.Text(line!, style: const TextStyle(color: Pal.muted, fontSize: 13.5, height: 1.4)),
                ],
              ]),
            ),
            if (action != null) action!,
          ]),
          const SizedBox(height: 14),
          child,
        ],
      );
}

/// This week's visits with the weeks before, for the map's empty corner.
class _WeekPulse extends StatelessWidget {
  const _WeekPulse({required this.weeks});

  final List<({DateTime start, int visits})> weeks;

  @override
  Widget build(BuildContext context) {
    final last = weeks.last.visits;
    final before = weeks[weeks.length - 2].visits;
    final change = before == 0 ? null : ((last - before) * 100 / before).round();
    return Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
      m.Text(bigNum(last),
          style: const TextStyle(color: Pal.ink, fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: -0.5, height: 1.1)),
      const SizedBox(height: 2),
      m.Text(
        '${tr('visited this week')}${change == null ? '' : '\n${signed(change)}% ${tr('on last week')}'}',
        textAlign: TextAlign.right,
        style: const TextStyle(color: Pal.muted, fontSize: 12.5, height: 1.35),
      ),
      const SizedBox(height: 8),
      SizedBox(
        width: 104,
        height: 34,
        child: CustomPaint(painter: _PulsePainter([for (final w in weeks) w.visits])),
      ),
    ]);
  }
}

class _PulsePainter extends CustomPainter {
  _PulsePainter(this.v);

  final List<int> v;

  @override
  void paint(Canvas canvas, Size size) {
    final top = math.max(1, v.reduce(math.max));
    const gap = 4.0;
    final w = (size.width - gap * (v.length - 1)) / v.length;
    for (final (i, n) in v.indexed) {
      final h = math.max(2.0, size.height * n / top);
      canvas.drawRRect(
        RRect.fromRectAndCorners(Rect.fromLTWH(i * (w + gap), size.height - h, w, h),
            topLeft: const Radius.circular(2.5), topRight: const Radius.circular(2.5)),
        Paint()..color = i == v.length - 1 ? atlasGreen : const Color(0xFFB0D9C1),
      );
    }
  }

  @override
  bool shouldRepaint(_PulsePainter old) => old.v != v;
}

// ------------------------------------------------------------------ go first

class _GoFirst extends StatefulWidget {
  const _GoFirst({required this.stats, required this.onOpen});

  final List<AcStat> stats;
  final ValueChanged<AcStat> onOpen;

  @override
  State<_GoFirst> createState() => _GoFirstState();
}

class _GoFirstState extends State<_GoFirst> {
  bool _more = false;

  String _standing(AcStat a) {
    final x = a.margin;
    if (x == null) return tr('Too few noted to compare');
    if (x == 0) return tr('Level');
    return x > 0 ? '${tr('Ahead by')} $x' : '${tr('Behind by')} ${-x}';
  }

  /// Places and visits only: how we stand never leaves the app.
  Future<void> _share(List<AcStat> list) async {
    final box = context.findRenderObject() as RenderBox?;
    final text = [
      tr('House visits: go here first'),
      if (VoterDemo.instance.active) tr('Demo data, not real numbers'),
      '',
      for (final (i, a) in list.indexed)
        '${i + 1}. ${a.number} ${tr(a.name)}, ${tr(a.district)}: ${voterCompact(a.left)} ${tr('not visited yet')}',
    ].join('\n');
    await SharePlus.instance.share(ShareParams(
      text: text,
      sharePositionOrigin: box == null ? null : box.localToGlobal(Offset.zero) & box.size,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final order = AcStat.order(widget.stats);
    final list = [for (final a in widget.stats) if (order[a.number] != null) a]
      ..sort((a, b) => order[a.number]!.compareTo(order[b.number]!));
    if (list.isEmpty) return const SizedBox.shrink();
    final shown = list.take(_more ? 15 : 5).toList();
    return _Section(
      title: 'Where to go first',
      line: tr('Close contests with the most people still to meet or undecided'),
      action: IconButton(
        tooltip: tr('Share this list'),
        onPressed: () => _share(shown),
        icon: const Icon(Icons.ios_share_rounded, size: 21, color: Pal.ink),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final (i, a) in shown.indexed) ...[
          if (i > 0) const Divider(height: 1, color: Pal.edge, indent: 40),
          InkWell(
            onTap: () => widget.onOpen(a),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(children: [
                Container(
                  width: 26,
                  height: 26,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: i < 5 ? Pal.ink : const Color(0xFFF3EFEC), shape: BoxShape.circle),
                  child: m.Text('${i + 1}',
                      style: TextStyle(color: i < 5 ? Colors.white : Pal.ink, fontSize: 12.5, fontWeight: FontWeight.w700)),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    m.Text('${a.number} ${tr(a.name)}',
                        style: const TextStyle(color: Pal.ink, fontSize: 15.5, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 2),
                    m.Text('${tr(a.district)} · ${_standing(a)}',
                        style: const TextStyle(color: Pal.muted, fontSize: 12.5, height: 1.35)),
                  ]),
                ),
                const SizedBox(width: 10),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  m.Text(voterCompact(a.left),
                      style: const TextStyle(color: atlasGold, fontSize: 17, fontWeight: FontWeight.w700)),
                  const Text('to visit', style: TextStyle(color: Pal.muted, fontSize: 12)),
                ]),
              ]),
            ),
          ),
        ],
        if (list.length > 5)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => setState(() => _more = !_more),
              style: TextButton.styleFrom(foregroundColor: Pal.red, padding: EdgeInsets.zero),
              child: Text(_more ? 'Show 5' : 'Show 15',
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            ),
          ),
      ]),
    );
  }
}

// ----------------------------------------------------------------- attention

class _Attention extends StatefulWidget {
  const _Attention({
    required this.p,
    required this.stats,
    required this.onOpenAc,
    required this.onOpenDistrict,
    required this.onTree,
  });

  final BigPicture p;
  final List<AcStat> stats;
  final ValueChanged<AcStat> onOpenAc;
  final ValueChanged<String> onOpenDistrict;
  final VoidCallback onTree;

  @override
  State<_Attention> createState() => _AttentionState();
}

class _AttentionState extends State<_Attention> {
  bool _all = false;

  Future<void> _list(String title, bool Function(int) test) async {
    final l = [for (final a in widget.stats) if (a.margin != null && test(a.margin!)) a]
      ..sort((a, b) => a.margin!.compareTo(b.margin!));
    final a = await showAcSheet(context, title, l);
    if (a != null) widget.onOpenAc(a);
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.p;
    final items = <(String, String, Color, VoidCallback?)>[];
    final byKey = {for (final d in AcShapes.byDistrict.keys) d: [for (final a in widget.stats) if (AcShapes.districtOf(a.number) == d) a]}
      ..removeWhere((_, v) => v.isEmpty);
    double rate(List<AcStat> l) => OverviewTotals.sum(l.map((a) => a.t)).let((t) => t.total == 0 ? 0 : t.updated / t.total);
    if (byKey.length > 1) {
      final low = byKey.entries.reduce((a, b) => rate(a.value) <= rate(b.value) ? a : b);
      items.add((
        '${tr(low.value.first.district)}: ${(rate(low.value) * 100).round()}% ${tr('visited')}',
        tr('Fewest house visits of all districts. Call the district secretary.'),
        atlasGreen,
        () => widget.onOpenDistrict(low.key),
      ));
    }
    final w = p.weeks;
    // The week now running is not over, so the two full weeks before it.
    if (w.length >= 3 && w[w.length - 3].visits > 0 && w[w.length - 2].visits < w[w.length - 3].visits) {
      final a = w[w.length - 3].visits, b = w[w.length - 2].visits;
      items.add((
        '${tr('Visits fell')} ${((a - b) * 100 / a).round()}% ${tr('last week')}',
        '${bigNum(b)} ${tr('against')} ${bigNum(a)} ${tr('the week before')}',
        atlasGreen,
        widget.onTree,
      ));
    }
    final close = widget.stats.where((a) => a.margin != null && a.margin!.abs() < 3).length;
    if (close > 0) {
      items.add((
        '$close ${tr(close == 1 ? 'close fight' : 'close fights')}',
        tr('Constituencies within 3 points among voters noted'),
        const Color(0xFFB9ADA6),
        () => _list('Close fights', (x) => x.abs() < 3),
      ));
    }
    final behind = widget.stats.where((a) => a.margin != null && a.margin! <= -3).length;
    if (behind > 0) {
      items.add((
        '${tr('Behind in')} $behind ${tr('constituencies')}',
        tr('Where UDF and BJP are ahead among voters noted'),
        atlasBlue,
        () => _list('Behind', (x) => x <= -3),
      ));
    }
    final b = p.booths;
    final noBranch = (b['total'] ?? 0) - (b['picked'] ?? 0);
    if (noBranch > 0) {
      items.add((
        '${voterNum(noBranch)} ${tr('booths have no branch')}',
        '${bigNum(b['no_branch_voters'] ?? 0)} ${tr('voters nobody is visiting yet')}',
        atlasGold,
        widget.onTree,
      ));
    }
    if ((b['to_settle'] ?? 0) > 0) {
      items.add((
        '${voterNum(b['to_settle']!)} ${tr('streets to settle')}',
        tr('Two branches asked for the same street; the booth secretary decides'),
        atlasGold,
        null,
      ));
    }
    final noSec = (b['total'] ?? 0) - (b['with_secretary'] ?? 0);
    if (noSec > 0) {
      items.add((
        '${voterNum(noSec)} ${tr('booths without a booth secretary')}',
        tr('Local secretaries choose them'),
        atlasGold,
        widget.onTree,
      ));
    }
    if (items.isEmpty) return const SizedBox.shrink();
    final shown = _all ? items : items.take(4).toList();
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 18, 14, 8),
      decoration: BoxDecoration(color: const Color(0xFFFBF3F1), borderRadius: BorderRadius.circular(20)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Needs attention', style: Pal.serif(size: 22, height: 1.15)),
        const SizedBox(height: 6),
        for (final (title, sub, colour, onTap) in shown)
          InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(10),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 11),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(
                  width: 10,
                  height: 10,
                  margin: const EdgeInsets.only(top: 5, right: 13),
                  decoration: BoxDecoration(color: colour, shape: BoxShape.circle),
                ),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    m.Text(title,
                        style: const TextStyle(color: Pal.ink, fontSize: 15, fontWeight: FontWeight.w600, height: 1.3)),
                    const SizedBox(height: 1),
                    m.Text(sub, style: const TextStyle(color: Pal.muted, fontSize: 13, height: 1.35)),
                  ]),
                ),
                if (onTap != null) const Icon(Icons.chevron_right_rounded, color: Pal.muted, size: 22),
              ]),
            ),
          ),
        if (items.length > 4)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => setState(() => _all = !_all),
              style: TextButton.styleFrom(foregroundColor: Pal.red, padding: const EdgeInsets.only(left: 23)),
              child: m.Text(_all ? tr('Show less') : '${tr('Show all')} ${items.length}',
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            ),
          )
        else
          const SizedBox(height: 6),
      ]),
    );
  }
}

extension<T> on T {
  R let<R>(R Function(T) f) => f(this);
}

/// Constituencies in a sheet, with how far ahead or behind; returns the one
/// tapped.
Future<AcStat?> showAcSheet(BuildContext context, String title, List<AcStat> list) => showOrgSheet<AcStat>(
      context,
      OrgSheet(
        title: title,
        subtitle: '${list.length} ${tr('constituencies')}',
        children: [
          for (final a in list)
            Builder(
              builder: (context) => ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Container(
                    width: 12, height: 12, decoration: BoxDecoration(color: leadColour(a.margin), shape: BoxShape.circle)),
                minLeadingWidth: 12,
                title: m.Text('${a.number} ${tr(a.name)}', style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: m.Text('${tr(a.district)} · ${(a.visited * 100).round()}% ${tr('visited')}'),
                trailing: m.Text(a.margin == null ? '–' : signed(a.margin!),
                    style: TextStyle(
                        color: (a.margin ?? 0) < 0 ? atlasBlue : Pal.red, fontSize: 15, fontWeight: FontWeight.w700)),
                onTap: () => Navigator.of(context).pop(a),
              ),
            ),
        ],
      ),
    );

// ------------------------------------------------------------------- planner

/// When will every voter be visited? The line so far, where this pace leads,
/// and a finish date to try: the pace it needs, down to one booth.
class _Planner extends StatefulWidget {
  const _Planner({required this.p});

  final BigPicture p;

  @override
  State<_Planner> createState() => _PlannerState();
}

class _PlannerState extends State<_Planner> {
  static const _min = 4, _max = 52;
  int? _weeks;

  @override
  Widget build(BuildContext context) {
    final p = widget.p;
    final left = p.voters - p.visited;
    // Full weeks only: the one now running would pull the pace down.
    final w = [for (final x in p.weeks) x.visits];
    final full = w.length > 1 ? w.sublist(0, w.length - 1) : w;
    final recent = full.length > 3 ? full.sublist(full.length - 3) : full;
    final pace = recent.isEmpty ? 0 : recent.fold(0, (a, b) => a + b) ~/ recent.length;
    final atPace = pace == 0 ? null : (left / pace).ceil();
    final weeks = _weeks ?? ((atPace ?? 16) * 0.75).round().clamp(_min, _max);
    final now = DateTime.now();
    DateTime after(int n) => now.add(Duration(days: 7 * n));
    final perWeek = (left / weeks).ceil();
    final booths = math.max(1, p.booths['total'] ?? 1);
    final perBooth = (perWeek / booths).ceil();
    final times = pace == 0 ? null : perWeek / pace;
    return _Section(
      title: 'When will we finish?',
      line: atPace == null
          ? tr('No full week of visits yet')
          : atPace > 104
              ? tr('At this pace, more than two years')
              : '${tr('At this pace, every voter is visited by')} ${formatDate(after(atPace))}',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          height: 190,
          child: CustomPaint(
            painter: _PlanPainter(
              weekly: w,
              visited: p.visited,
              voters: p.voters,
              pace: pace,
              weeks: weeks,
              today: tr('Today'),
              paceLabel: tr('this pace'),
              planLabel: tr('your plan'),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Finish by', style: TextStyle(color: Pal.muted, fontSize: 13)),
              m.Text(formatDate(after(weeks)),
                  style: const TextStyle(color: Pal.ink, fontSize: 21, fontWeight: FontWeight.w700, letterSpacing: -0.4)),
            ]),
          ),
          m.Text('$weeks ${tr('weeks')}', style: const TextStyle(color: Pal.muted, fontSize: 13.5)),
        ]),
        SliderTheme(
          data: SliderThemeData(
            activeTrackColor: atlasGreen,
            inactiveTrackColor: const Color(0xFFDDEFE4),
            thumbColor: atlasGreen,
            overlayColor: atlasGreen.withValues(alpha: 0.12),
            trackHeight: 5,
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 22),
          ),
          child: Slider(
            value: weeks.toDouble(),
            min: _min.toDouble(),
            max: _max.toDouble(),
            divisions: _max - _min,
            semanticFormatterCallback: (v) => '${v.round()} ${tr('weeks')}',
            onChanged: (v) => setState(() => _weeks = v.round()),
          ),
        ),
        const SizedBox(height: 4),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final (v, l) in [
            (bigNum(perWeek), tr('visits a week, all Kerala')),
            (voterNum(perBooth), tr('a week in each booth')),
            (times == null ? '–' : '${times.toStringAsFixed(1)}×', tr("today's pace")),
          ])
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(right: 10),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: m.Text(v,
                        style: const TextStyle(color: atlasGreen, fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: -0.5)),
                  ),
                  const SizedBox(height: 2),
                  m.Text(l, style: const TextStyle(color: Pal.inkSoft, fontSize: 12.5, height: 1.3)),
                ]),
              ),
            ),
        ]),
        const SizedBox(height: 12),
        const Text('Pace is the average of the last three full weeks. Moving the date saves nothing.',
            style: TextStyle(color: Pal.muted, fontSize: 12.5, height: 1.4)),
      ]),
    );
  }
}

class _PlanPainter extends CustomPainter {
  _PlanPainter({
    required this.weekly,
    required this.visited,
    required this.voters,
    required this.pace,
    required this.weeks,
    required this.today,
    required this.paceLabel,
    required this.planLabel,
  });

  final List<int> weekly;
  final int visited;
  final int voters;
  final int pace;
  final int weeks;
  final String today;
  final String paceLabel;
  final String planLabel;

  TextPainter _t(String s, Color c, [FontWeight w = FontWeight.w500]) => TextPainter(
        text: TextSpan(
            text: s,
            style: TextStyle(
                fontFamily: Pal.sansFont, fontFamilyFallback: Pal.sansFallback, color: c, fontSize: 12, fontWeight: w)),
        textDirection: TextDirection.ltr,
      )..layout();

  @override
  void paint(Canvas canvas, Size size) {
    const l = 38.0, top = 18.0, bottom = 24.0;
    final h = size.height - top - bottom;
    final past = weekly.length.toDouble();
    // The scale stays put while the date moves, so the lines can be compared.
    const ahead = 54.0;
    double x(double week) => l + (size.width - l - 4) * (week + past) / (past + ahead);
    double y(double share) => top + h * (1 - share);
    final grid = Paint()
      ..color = Pal.edge
      ..strokeWidth = 1;
    for (final g in const [0.0, 0.5, 1.0]) {
      canvas.drawLine(Offset(l, y(g)), Offset(size.width, y(g)), grid);
      final t = _t('${(g * 100).round()}%', Pal.muted);
      t.paint(canvas, Offset(l - t.width - 7, y(g) - t.height / 2));
    }
    final v = math.max(1, voters);
    final start = visited / v;
    // Back from today, taking off each week's visits.
    final line = Path()..moveTo(x(0), y(start));
    var at = visited;
    for (var i = weekly.length - 1; i >= 0; i--) {
      at = math.max(0, at - weekly[i]);
      line.lineTo(x(-(weekly.length - i).toDouble()), y(at / v));
    }
    final from = Offset(x(0), y(start));
    canvas.drawLine(Offset(from.dx, top), Offset(from.dx, top + h), grid);
    final td = _t(today, Pal.muted);
    td.paint(canvas, Offset(math.max(l, from.dx - td.width / 2), top + h + 6));

    final end = Offset(x(weeks.toDouble()), y(1));
    canvas.drawPath(
      Path()
        ..moveTo(from.dx, from.dy)
        ..lineTo(end.dx, end.dy)
        ..lineTo(end.dx, y(0))
        ..lineTo(from.dx, y(0))
        ..close(),
      Paint()..color = const Color(0x1237916B),
    );
    if (pace > 0) {
      final need = (voters - visited) / pace;
      final n = math.min(need, ahead);
      final to = Offset(x(n), y(math.min(1, start + (1 - start) * n / need)));
      final d = to - from;
      final len = d.distance;
      final dash = Paint()
        ..color = Pal.muted
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round;
      for (var k = 0.0; k < len; k += 9) {
        canvas.drawLine(from + d * (k / len), from + d * (math.min(k + 4, len) / len), dash);
      }
      final t = _t(paceLabel, Pal.muted);
      final p = from + d * 0.5;
      // Below the slower line, whichever it is.
      final slower = need >= weeks;
      t.paint(canvas, Offset(p.dx + (slower ? 8 : -t.width - 8), p.dy + (slower ? 3 : -t.height - 3)));
      final u = _t(planLabel, atlasGreen, FontWeight.w600);
      final q = from + (end - from) * 0.5;
      u.paint(canvas, Offset(math.max(l, q.dx + (slower ? -u.width - 8 : 8)), q.dy + (slower ? -u.height - 3 : 3)));
    }
    Paint stroke(Color c, double w) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = c;
    canvas.drawLine(from, end, stroke(atlasGreen, 2.8));
    canvas.drawPath(line, stroke(Pal.ink, 2.8));
    for (final (o, c) in [(from, Pal.ink), (end, atlasGreen)]) {
      canvas.drawCircle(o, 6, Paint()..color = Colors.white);
      canvas.drawCircle(o, 4.2, Paint()..color = c);
    }
  }

  @override
  bool shouldRepaint(_PlanPainter old) => old.weeks != weeks || old.visited != visited || old.pace != pace || old.today != today;
}

// -------------------------------------------------------------------- spread

/// Every constituency as a dot, from furthest behind to furthest ahead.
class _Spread extends StatefulWidget {
  const _Spread({required this.p, required this.stats, required this.onOpen});

  final BigPicture p;
  final List<AcStat> stats;
  final ValueChanged<AcStat> onOpen;

  @override
  State<_Spread> createState() => _SpreadState();
}

class _SpreadState extends State<_Spread> {
  AcStat? _at;

  @override
  Widget build(BuildContext context) {
    final acs = [for (final a in widget.stats) if (a.margin != null) a]..sort((a, b) => a.margin!.compareTo(b.margin!));
    final p = widget.p;
    final noted = p.noted;
    final ahead = acs.where((a) => a.margin! >= 3).length;
    final behind = acs.where((a) => a.margin! <= -3).length;
    final a = _at;
    Widget jump(String label, int n, Color c, bool Function(int) test) => Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: n == 0
                ? null
                : () async {
                    final a = await showAcSheet(context, label, [for (final a in acs) if (test(a.margin!)) a]);
                    if (a != null) widget.onOpen(a);
                  },
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                m.Text('$n', style: TextStyle(color: c, fontSize: 24, fontWeight: FontWeight.w700, height: 1.1)),
                Row(children: [
                  Flexible(child: Text(label, style: const TextStyle(color: Pal.ink, fontSize: 13))),
                  if (n > 0) const Icon(Icons.chevron_right_rounded, size: 17, color: Pal.muted),
                ]),
              ]),
            ),
          ),
        );
    return _Section(
      title: 'How the constituencies stand',
      line: tr('Among voters noted on house visits. Not a forecast.'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (acs.isEmpty)
          const Text('Shows once a constituency has 50 voters noted.', style: TextStyle(color: Pal.muted, fontSize: 13.5))
        else ...[
          LayoutBuilder(builder: (context, box) {
            final layout = _DotLayout(acs, box.maxWidth);
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (d) => setState(() => _at = layout.near(d.localPosition)),
              child: CustomPaint(
                size: Size(box.maxWidth, layout.height),
                painter: _DotPainter(layout, a, tr('behind'), tr('ahead')),
              ),
            );
          }),
          const SizedBox(height: 6),
          SizedBox(
            height: 44,
            child: a == null
                ? const Align(
                    alignment: Alignment.centerLeft,
                    child: Text('Each dot is a constituency. Tap one.', style: TextStyle(color: Pal.muted, fontSize: 13)),
                  )
                : InkWell(
                    onTap: () => widget.onOpen(a),
                    child: Row(children: [
                      Expanded(
                        child: m.Text('${a.number} ${tr(a.name)}, ${tr(a.district)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Pal.ink, fontSize: 14.5, fontWeight: FontWeight.w600)),
                      ),
                      m.Text(signed(a.margin!),
                          style: TextStyle(
                              color: a.margin! < 0 ? atlasBlue : Pal.red, fontSize: 15, fontWeight: FontWeight.w700)),
                      const Icon(Icons.chevron_right_rounded, color: Pal.muted),
                    ]),
                  ),
          ),
          Row(children: [
            jump('Behind', behind, atlasBlue, (x) => x <= -3),
            jump('Close fights', acs.length - ahead - behind, Pal.inkSoft, (x) => x.abs() < 3),
            jump('In front', ahead, Pal.red, (x) => x >= 3),
          ]),
        ],
        if (noted > 0) ...[
          const SizedBox(height: 20),
          m.Text('${tr('Voters noted so far')}: ${bigNum(noted)}',
              style: const TextStyle(color: Pal.ink, fontSize: 14.5, fontWeight: FontWeight.w600)),
          const SizedBox(height: 10),
          SizedBox(
            height: 26,
            child: Row(children: [
              for (final s in VoterSide.values)
                if ((p.side[s.db] ?? 0) > 0)
                  Expanded(
                    flex: math.max(1, p.side[s.db]! * 1000 ~/ noted),
                    child: Container(margin: const EdgeInsets.only(right: 2), color: s.color),
                  ),
            ]),
          ),
          const SizedBox(height: 10),
          Wrap(spacing: 16, runSpacing: 7, children: [
            for (final s in VoterSide.values)
              Row(mainAxisSize: MainAxisSize.min, children: [
                Container(width: 9, height: 9, color: s.color),
                const SizedBox(width: 6),
                m.Text('${tr(s.label)} ${noted < 50 ? voterNum(p.side[s.db] ?? 0) : '${voterPct(p.side[s.db] ?? 0, noted)}%'}',
                    style: const TextStyle(color: Pal.inkSoft, fontSize: 13)),
              ]),
          ]),
        ],
      ]),
    );
  }
}

class _DotLayout {
  _DotLayout(this.acs, this.width) {
    final lo = math.min(-4, acs.first.margin!), hi = math.max(4, acs.last.margin!);
    // Columns wide enough for a dot; each holds one or more points of lead.
    final columns = (width / 11).floor();
    step = math.max(1, ((hi - lo + 1) / columns).ceil());
    // Floor division, so 0 always starts a column.
    first = (lo / step).floor();
    final n = (hi / step).floor() - first + 1;
    cell = math.min(width / n, 15);
    left = (width - cell * n) / 2;
    final count = <int, int>{};
    for (final a in acs) {
      final c = (a.margin! / step).floor() - first;
      final k = count[c] = (count[c] ?? 0) + 1;
      spots.add((a, c, k - 1));
    }
    final tall = count.values.fold(1, math.max);
    rise = math.min(cell, 200 / tall);
    height = tall * rise + 26;
  }

  final List<AcStat> acs;
  final double width;
  late final int step;
  late final int first;
  late final double cell;
  late final double left;
  late final double rise;
  late final double height;
  final List<(AcStat, int, int)> spots = [];

  double get base => height - 22;
  double get zero => left + cell * -first;
  Offset at((AcStat, int, int) s) => Offset(left + cell * (s.$2 + 0.5), base - rise * (s.$3 + 0.5));

  AcStat near(Offset p) => spots.reduce((a, b) => (at(a) - p).distance <= (at(b) - p).distance ? a : b).$1;
}

class _DotPainter extends CustomPainter {
  _DotPainter(this.l, this.chosen, this.behind, this.ahead);

  final _DotLayout l;
  final AcStat? chosen;
  final String behind;
  final String ahead;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawLine(Offset(0, l.base + 1), Offset(size.width, l.base + 1), Paint()..color = Pal.line..strokeWidth = 1);
    canvas.drawLine(Offset(l.zero, 0), Offset(l.zero, l.base + 6), Paint()..color = Pal.ink..strokeWidth = 1.2);
    TextPainter t(String s, Color c) => TextPainter(
          text: TextSpan(
              text: s,
              style: TextStyle(
                  fontFamily: Pal.sansFont, fontFamilyFallback: Pal.sansFallback, color: c, fontSize: 12, fontWeight: FontWeight.w600)),
          textDirection: TextDirection.ltr,
        )..layout();
    final b = t(behind, atlasBlue), a = t(ahead, Pal.red);
    b.paint(canvas, Offset(math.max(0, l.zero - b.width - 8), l.base + 6));
    a.paint(canvas, Offset(math.min(size.width - a.width, l.zero + 8), l.base + 6));
    final r = math.min(l.cell, l.rise) * 0.43;
    for (final s in l.spots) {
      final o = l.at(s);
      canvas.drawCircle(o, r, Paint()..color = leadColour(s.$1.margin));
      if (s.$1.number == chosen?.number) {
        canvas.drawCircle(o, r + 2.5, Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = Pal.ink);
      }
    }
  }

  @override
  bool shouldRepaint(_DotPainter old) => true;
}

// -------------------------------------------------------------------- people

enum _Who {
  age('Age'),
  gender('Gender'),
  job('Jobs'),
  community('Community');

  const _Who(this.label);
  final String label;
}

class _People extends StatefulWidget {
  const _People({required this.p});

  final BigPicture p;

  @override
  State<_People> createState() => _PeopleState();
}

class _PeopleState extends State<_People> {
  _Who _who = _Who.age;

  @override
  Widget build(BuildContext context) {
    final p = widget.p;
    final (rows, note) = switch (_who) {
      _Who.age => ([for (final a in const ['18-25', '26-40', '41-55', '56-70', '71+']) (a, p.age[a] ?? 0)], tr('From the voters list')),
      _Who.gender => (
          [
            (tr('Women'), p.gender['female'] ?? 0),
            (tr('Men'), p.gender['male'] ?? 0),
            if ((p.gender['third_gender'] ?? 0) > 0) (tr('Third gender'), p.gender['third_gender']!),
          ],
          tr('From the voters list'),
        ),
      _Who.job => (
          ([
            for (final j in VoterJob.values) (tr(j.label), p.job[j.db] ?? 0),
          ]..sort((a, b) => b.$2.compareTo(a.$2)))
            ..add((tr('Other'), p.job['other'] ?? 0)),
          tr('From house visits'),
        ),
      _Who.community => (
          [
            for (final (k, l) in const [
              ('hindu', 'Hindu'), ('muslim', 'Muslim'), ('christian', 'Christian'), ('other', 'Other'), ('not_told', 'Not told'),
            ])
              (tr(l), p.community[k] ?? 0),
          ],
          tr('Only as people told us, never guessed'),
        ),
    };
    final total = rows.fold(0, (a, r) => a + r.$2);
    final top = rows.fold(1, (a, r) => math.max(a, r.$2));
    return _Section(
      title: 'Who the voters are',
      line: '${bigNum(p.voters)} ${tr('voters')}, ${bigNum(p.houses)} ${tr('houses')}',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AtlasSwitch<_Who>(
          values: [for (final w in _Who.values) (w, w.label)],
          selected: _who,
          onChanged: (w) => setState(() => _who = w),
        ),
        const SizedBox(height: 16),
        if (total == 0)
          const Text('Nothing noted yet.', style: TextStyle(color: Pal.muted, fontSize: 13.5))
        else
          for (final (label, n) in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(children: [
                SizedBox(
                  width: 98,
                  child: m.Text(label,
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Pal.ink, fontSize: 14)),
                ),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(end: n / top),
                      duration: const Duration(milliseconds: 380),
                      curve: Curves.easeOutCubic,
                      builder: (context, f, _) => FractionallySizedBox(
                        widthFactor: f.clamp(0.006, 1),
                        child: Container(
                          height: 14,
                          decoration: const BoxDecoration(
                              color: Color(0xFF3F6B8C), borderRadius: BorderRadius.horizontal(right: Radius.circular(4))),
                        ),
                      ),
                    ),
                  ),
                ),
                SizedBox(
                  width: 46,
                  child: m.Text(total < 50 ? voterNum(n) : '${voterPct(n, total)}%',
                      textAlign: TextAlign.right,
                      style: const TextStyle(color: Pal.ink, fontSize: 14, fontWeight: FontWeight.w600)),
                ),
              ]),
            ),
        const SizedBox(height: 8),
        m.Text(total == 0 ? note : '$note · ${bigNum(total)}', style: const TextStyle(color: Pal.muted, fontSize: 12.5)),
      ]),
    );
  }
}

// -------------------------------------------------------------------- booths

class _Booths extends StatelessWidget {
  const _Booths({required this.p, required this.onTree});

  final BigPicture p;
  final VoidCallback onTree;

  @override
  Widget build(BuildContext context) {
    final b = p.booths;
    final total = b['total'] ?? 0;
    final started = p.branches['started'] ?? 0;
    Widget step(String label, int n, int of) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(child: Text(label, style: const TextStyle(color: Pal.ink, fontSize: 14))),
              m.Text(voterNum(n), style: const TextStyle(color: Pal.ink, fontSize: 14, fontWeight: FontWeight.w600)),
              SizedBox(
                width: 48,
                child: m.Text('${voterPct(n, of)}%',
                    textAlign: TextAlign.right, style: const TextStyle(color: Pal.muted, fontSize: 13.5)),
              ),
            ]),
            const SizedBox(height: 7),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: of == 0 ? 0 : (n / of).clamp(0.0, 1.0),
                minHeight: 6,
                color: atlasGold,
                backgroundColor: const Color(0xFFF3EBDD),
              ),
            ),
          ]),
        );
    return _Section(
      title: 'Booths and branches',
      line: '${voterNum(total)} ${tr('booths')}, ${voterNum(started)} ${tr('branches working on voters')}',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        step('Booths with a branch', b['picked'] ?? 0, total),
        step('Have a booth secretary', b['with_secretary'] ?? 0, total),
        step('Branches at work this week', p.branches['active_week'] ?? 0, started),
        step('Branches with a voter admin', p.branches['voter_admins'] ?? 0, started),
        const SizedBox(height: 10),
        OutlinedButton(
          onPressed: onTree,
          style: OutlinedButton.styleFrom(
            foregroundColor: Pal.ink,
            minimumSize: const Size.fromHeight(48),
            side: const BorderSide(color: Pal.line),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          child: const Text('See it committee by committee', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
        ),
      ]),
    );
  }
}
