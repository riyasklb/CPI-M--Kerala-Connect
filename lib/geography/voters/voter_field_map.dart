import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../../home/visitor/kerala_map.dart' show KeralaShapes;
import '../../home/visitor/kerala_map_data.dart';
import '../../l10n/l10n.dart';
import '../../organisation/org_ui.dart';
import 'voter_data.dart';
import 'voter_widgets.dart';
import '../../home/party_style.dart' show Pal;

/// What the map colours districts by.
enum FieldMapMetric {
  updated('Visited', 'VISITED', 'of voters visited'),
  withUs('With us', 'WITH US', 'of marked voters with us');

  const FieldMapMetric(this.label, this.legendTitle, this.caption);

  final String label;
  final String legendTitle;
  final String caption;
}

/// Map key for a district name: 'Malappuram' -> 'd-malappuram'.
String fieldMapKey(String? districtName) =>
    'd-${(districtName ?? '').toLowerCase().replaceAll(RegExp('[^a-z]'), '')}';

const Color _good = Color(0xFF3BB273);
const Color _fair = Color(0xFFF2B233);
const Color _poor = Color(0xFFFF5A4F);
const Color _gold = Color(0xFFFFD27A);

/// Bands per metric: (good from, fair from) as fractions.
(double, double) _bands(FieldMapMetric m) => switch (m) {
      FieldMapMetric.updated => (0.5, 0.2),
      FieldMapMetric.withUs => (0.5, 0.4),
    };

double? _rate(OverviewTotals t, FieldMapMetric m) => switch (m) {
      FieldMapMetric.updated => t.total == 0 ? null : t.updated / t.total,
      // A share of a handful of people misleads.
      FieldMapMetric.withUs => t.assessed < 50 ? null : t.withUs / t.assessed,
    };

Color _colour(double? rate, FieldMapMetric m) {
  if (rate == null) return Colors.white.withValues(alpha: 0.14);
  final (good, fair) = _bands(m);
  return rate >= good ? _good : rate >= fair ? _fair : _poor;
}

/// Kerala, each district coloured by field work (or by leaning). Tap a
/// district for its figures and open it.
class VoterFieldMap extends StatefulWidget {
  const VoterFieldMap({
    super.key,
    required this.districts,
    required this.names,
    required this.onOpen,
    this.sample = false,
    this.metric,
    this.onMetric,
  });

  /// Chosen outside, so a list beside the map can follow it.
  final FieldMapMetric? metric;
  final ValueChanged<FieldMapMetric>? onMetric;

  /// Map key ('d-malappuram') -> totals over that district's booths.
  final Map<String, OverviewTotals> districts;

  /// Map key -> district name as shown.
  final Map<String, String> names;
  final ValueChanged<String> onOpen;
  final bool sample;

  @override
  State<VoterFieldMap> createState() => _VoterFieldMapState();
}

class _VoterFieldMapState extends State<VoterFieldMap> with SingleTickerProviderStateMixin {
  late final AnimationController _intro =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..forward();
  String? _selected;
  FieldMapMetric _own = FieldMapMetric.updated;
  FieldMapMetric get _metric => widget.metric ?? _own;

  @override
  void dispose() {
    _intro.dispose();
    super.dispose();
  }

  void _tap(String? id) {
    HapticFeedback.selectionClick();
    setState(() => _selected = id == _selected ? null : id);
  }

  void _setMetric(FieldMapMetric m) {
    if (m == _metric) return;
    HapticFeedback.selectionClick();
    setState(() => _own = m);
    widget.onMetric?.call(m);
    _intro.forward(from: 0.35);
  }

  @override
  Widget build(BuildContext context) {
    final all = OverviewTotals.sum(widget.districts.values);
    final rate = _rate(all, _metric);
    final sel = _selected;
    final selTotals = sel == null ? null : widget.districts[sel];
    final rates = {for (final e in widget.districts.entries) e.key: _rate(e.value, _metric)};
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF3D0000), Color(0xFF6E0505), Color(0xFF8E0606)],
        ),
        boxShadow: [
          BoxShadow(color: OrgColors.deepRed.withValues(alpha: 0.3), blurRadius: 22, offset: const Offset(0, 10)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'House visits across Kerala',
                      style: TextStyle(fontFamily: Pal.serifFont, fontFamilyFallback: Pal.serifFallback, letterSpacing: -0.3, color: Colors.white, fontSize: 17, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'House visits by district · tap one',
                      style: TextStyle(color: Colors.white.withValues(alpha: 0.72), fontSize: 12, height: 1.3),
                    ),
                  ],
                ),
              ),
              if (rate != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    children: [
                      Text(
                        '${(rate * 100).round()}%',
                        style: const TextStyle(color: _gold, fontSize: 18, fontWeight: FontWeight.w700, height: 1.1),
                      ),
                      Text('Kerala', style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 10.5)),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              for (final m in FieldMapMetric.values)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: _MetricChip(label: m.label, selected: m == _metric, onTap: () => _setMetric(m)),
                ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 300,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  flex: 11,
                  child: LayoutBuilder(
                    builder: (context, box) {
                      final size = Size(box.maxWidth, box.maxHeight);
                      return GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTapUp: (d) => _tap(KeralaShapes.hit(d.localPosition, size)),
                        child: AnimatedBuilder(
                          animation: _intro,
                          builder: (context, _) => CustomPaint(
                            size: size,
                            painter: _FieldPainter(
                              rates: rates,
                              metric: _metric,
                              selected: sel,
                              intro: Curves.easeOutCubic.transform(_intro.value),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 10,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 250),
                    child: sel == null
                        ? _Legend(key: ValueKey('legend-$_metric'), rates: rates, metric: _metric)
                        : _Panel(
                            key: ValueKey('$sel-$_metric'),
                            name: widget.names[sel] ?? tr('Not loaded'),
                            t: selTotals,
                            metric: _metric,
                            onOpen: selTotals == null ? null : () => widget.onOpen(sel),
                            onClose: () => _tap(null),
                          ),
                  ),
                ),
              ],
            ),
          ),
          if (widget.onMetric == null && widget.districts.length > 1) ...[
            const SizedBox(height: 12),
            _Lowest(
              rates: rates,
              names: widget.names,
              metric: _metric,
              onTap: (id) => setState(() => _selected = id),
            ),
          ],
        ],
      ),
    );
  }
}

class _MetricChip extends StatelessWidget {
  const _MetricChip({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: selected ? Colors.white : Colors.white.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white.withValues(alpha: selected ? 1 : 0.25)),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? OrgColors.deepRed : Colors.white,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      );
}

class _FieldPainter extends CustomPainter {
  _FieldPainter({required this.rates, required this.metric, required this.selected, required this.intro});

  final Map<String, double?> rates;
  final FieldMapMetric metric;
  final String? selected;
  final double intro;

  @override
  void paint(Canvas canvas, Size size) {
    final (s, o) = KeralaShapes.fit(size);
    canvas.save();
    canvas.translate(o.dx, o.dy);
    canvas.scale(s);
    final ids = KeralaShapes.paths.keys.toList();
    for (var i = 0; i < ids.length; i++) {
      final id = ids[i];
      final path = KeralaShapes.paths[id]!;
      final t = ((intro * 1.5) - i / ids.length * 0.5).clamp(0.0, 1.0);
      final colour = Color.lerp(Colors.white.withValues(alpha: 0.08), _colour(rates[id], metric), t)!;
      final on = id == selected;
      if (on) {
        canvas.drawPath(
          path,
          Paint()
            ..color = _gold.withValues(alpha: 0.7)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, 7 / s),
        );
      }
      canvas.drawPath(path, Paint()..color = on ? colour : colour.withValues(alpha: colour.a * 0.88));
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = (on ? 2.6 : 1.1) / s
          ..color = on ? _gold : const Color(0xFF3D0000).withValues(alpha: 0.85),
      );
    }
    final c = selected == null ? null : keralaDistrictCentres[selected];
    if (c != null) {
      final p = Offset(c.$1 * KeralaShapes.width, c.$2 * KeralaShapes.height);
      canvas.drawCircle(p, 8 / s, Paint()..color = Colors.white);
      canvas.drawCircle(p, 4.5 / s, Paint()..color = const Color(0xFF8E0606));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_FieldPainter old) =>
      old.selected != selected || old.intro != intro || old.rates != rates || old.metric != metric;
}

class _Legend extends StatelessWidget {
  const _Legend({super.key, required this.rates, required this.metric});

  final Map<String, double?> rates;
  final FieldMapMetric metric;

  @override
  Widget build(BuildContext context) {
    final (good, fair) = _bands(metric);
    int count(bool Function(double) f) => rates.values.whereType<double>().where(f).length;
    final g = (good * 100).round(), f = (fair * 100).round();
    final rows = [
      (_good, '$g% or more', count((r) => r >= good)),
      (_fair, '$f to ${g - 1}%', count((r) => r >= fair && r < good)),
      (_poor, 'Under $f%', count((r) => r < fair)),
      (Colors.white.withValues(alpha: 0.25), 'No data yet', 14 - rates.values.whereType<double>().length),
    ];
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          metric.legendTitle,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.6),
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            letterSpacing: 1,
          ),
        ),
        const SizedBox(height: 8),
        for (final (color, label, n) in rows)
          Padding(
            padding: const EdgeInsets.only(bottom: 9),
            child: Row(
              children: [
                Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(4)),
                ),
                const SizedBox(width: 8),
                Expanded(child: Text(label, style: const TextStyle(color: Colors.white, fontSize: 12.5))),
                Text(
                  '${n < 0 ? 0 : n}',
                  style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.8), fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
        const SizedBox(height: 6),
        Row(
          children: [
            const Icon(Icons.touch_app_rounded, size: 16, color: _gold),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                'Tap a district',
                style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 12, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({
    super.key,
    required this.name,
    required this.t,
    required this.metric,
    required this.onOpen,
    required this.onClose,
  });

  final String name;
  final OverviewTotals? t;
  final FieldMapMetric metric;
  final VoidCallback? onOpen;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final t = this.t;
    final rate = t == null ? null : _rate(t, metric);
    final colour = rate == null ? Colors.white54 : _colour(rate, metric);
    final acs = t?.constituencies ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.12),
                border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
              ),
              child: const Icon(Icons.how_to_vote_rounded, size: 18, color: Colors.white),
            ),
            const Spacer(),
            InkWell(
              onTap: onClose,
              customBorder: const CircleBorder(),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(Icons.close_rounded, size: 18, color: Colors.white.withValues(alpha: 0.7)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          name,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600, height: 1.15),
        ),
        if (t != null)
          Text(
            '${fieldNumber(t.total)} voters · ${acs == 1 ? '1 constituency' : '$acs constituencies'}',
            maxLines: 2,
            style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 11.5, fontWeight: FontWeight.w600),
          ),
        const Spacer(),
        Text(
          rate == null ? '–' : '${(rate * 100).round()}%',
          style: TextStyle(color: colour, fontSize: 30, fontWeight: FontWeight.w700, height: 1),
        ),
        const SizedBox(height: 2),
        Text(
          t == null
              ? 'No voter lists here yet'
              : metric == FieldMapMetric.updated
                  ? 'Visited ${fieldNumber(t.updated)} of ${fieldNumber(t.total)}'
                  : 'With us ${fieldNumber(t.withUs)} of ${fieldNumber(t.assessed)} marked',
          style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 12, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: rate ?? 0,
            minHeight: 6,
            backgroundColor: Colors.white.withValues(alpha: 0.15),
            color: colour,
          ),
        ),
        const SizedBox(height: 10),
        if (onOpen != null)
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: onOpen,
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: OrgColors.deepRed,
                padding: const EdgeInsets.symmetric(vertical: 10),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: const FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('Open district', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
              ),
            ),
          ),
      ],
    );
  }
}

/// The three districts furthest behind, worth a call.
class _Lowest extends StatelessWidget {
  const _Lowest({required this.rates, required this.names, required this.metric, required this.onTap});

  final Map<String, double?> rates;
  final Map<String, String> names;
  final FieldMapMetric metric;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    final list = [
      for (final e in rates.entries)
        if (e.value != null) (e.key, e.value!),
    ]..sort((a, b) => a.$2.compareTo(b.$2));
    final low = list.take(3).toList();
    if (low.isEmpty) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Lowest first · worth a call',
            style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 11.5, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          for (final (id, r) in low)
            InkWell(
              onTap: () => onTap(id),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(color: _colour(r, metric), shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        names[id] ?? id,
                        style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                    ),
                    Text(
                      '${(r * 100).round()}% ${tr(metric == FieldMapMetric.updated ? 'visited' : 'with us')}',
                      style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 12.5),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Indian grouping: 1,23,456.
String fieldNumber(int n) => voterNum(n);
