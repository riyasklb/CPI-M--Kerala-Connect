import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../../home/party_style.dart';
import 'election_model.dart';
import 'election_ui.dart';

// The graphs of one constituency, drawn with fl_chart.

const TextStyle _label = TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Pal.ink);
const TextStyle _axis = TextStyle(fontSize: 12, color: Pal.muted);

/// Our share of votes since 2016 as a red line, UDF and NDA since 2021
/// paler, and the two Lok Sabha elections dashed in grey. Every point has
/// its number.
class ShareTrendChart extends StatelessWidget {
  const ShareTrendChart({super.key, required this.seat});

  final Seat seat;

  static const _years = {2016: 0.0, 2019: 3.0, 2021: 5.0, 2024: 8.0, 2026: 10.0};

  @override
  Widget build(BuildContext context) {
    final s = seat.shares, s21 = seat.shares21;
    final ours = [FlSpot(_years[2016]!, seat.share16), FlSpot(_years[2021]!, s21[ldf]), FlSpot(_years[2026]!, s[ldf])];
    final udfS = [FlSpot(_years[2021]!, s21[udf]), FlSpot(_years[2026]!, s[udf])];
    final ndaS = [FlSpot(_years[2021]!, s21[nda]), FlSpot(_years[2026]!, s[nda])];
    final lok = [FlSpot(_years[2019]!, seat.share19), FlSpot(_years[2024]!, seat.share24)];
    final top = [...ours, ...udfS, ...ndaS, ...lok].map((p) => p.y).reduce(math.max);
    final maxY = (top / 10).ceil() * 10 + 10.0;

    LineChartBarData line(List<FlSpot> spots, Color color, double width, {bool dashed = false, bool hollow = false}) => LineChartBarData(
          spots: spots,
          color: color,
          barWidth: width,
          isCurved: false,
          dashArray: dashed ? [5, 6] : null,
          dotData: FlDotData(
            show: true,
            getDotPainter: (spot, _, bar, __) => FlDotCirclePainter(
              radius: 5,
              color: hollow ? Colors.white : color,
              strokeColor: hollow ? color : Colors.white,
              strokeWidth: 2.2,
            ),
          ),
        );

    final bars = [
      line(udfS, udfColor.withValues(alpha: 0.7), 2.5),
      line(ndaS, ndaColor.withValues(alpha: 0.8), 2.5),
      line(lok, const Color(0xFF8A7D76), 2, dashed: true, hollow: true),
      line(ours, ldfColor, 3.5),
    ];
    final showing = [
      for (final (i, b) in bars.indexed)
        for (final p in b.spots) ShowingTooltipIndicators([LineBarSpot(b, i, p)]),
    ];

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(
        height: 220,
        child: LineChart(
          LineChartData(
            minX: -0.6,
            maxX: 10.6,
            minY: 0,
            maxY: maxY,
            lineBarsData: bars,
            showingTooltipIndicators: showing,
            lineTouchData: LineTouchData(
              enabled: false,
              touchTooltipData: LineTouchTooltipData(
                getTooltipColor: (_) => Colors.transparent,
                tooltipPadding: EdgeInsets.zero,
                tooltipMargin: 8,
                getTooltipItems: (spots) => [
                  for (final p in spots)
                    LineTooltipItem('${p.y.round()}', _label.copyWith(color: p.barIndex == 3 ? Pal.ink : p.barIndex == 2 ? const Color(0xFF6F625B) : p.bar.color?.withValues(alpha: 1))),
                ],
              ),
            ),
            gridData: FlGridData(
              show: true,
              drawVerticalLine: false,
              horizontalInterval: 10,
              getDrawingHorizontalLine: (_) => const FlLine(color: Pal.line, strokeWidth: 1),
            ),
            borderData: FlBorderData(show: false),
            titlesData: FlTitlesData(
              topTitles: const AxisTitles(),
              rightTitles: const AxisTitles(),
              leftTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  interval: 10,
                  reservedSize: 30,
                  getTitlesWidget: (v, meta) => v == 0 || v >= maxY ? const SizedBox.shrink() : Text('${v.toInt()}', style: _axis),
                ),
              ),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  interval: 1,
                  reservedSize: 26,
                  getTitlesWidget: (v, meta) {
                    final y = _years.entries.where((e) => e.value == v).map((e) => e.key).firstOrNull;
                    return y == null ? const SizedBox.shrink() : Padding(padding: const EdgeInsets.only(top: 6), child: Text('$y', style: _axis));
                  },
                ),
              ),
            ),
          ),
          duration: Duration.zero,
        ),
      ),
      const SizedBox(height: 6),
      Wrap(spacing: 14, runSpacing: 4, children: [
        _key(ldfColor, L('LDF', 'എൽഡിഎഫ്')),
        _key(udfColor.withValues(alpha: 0.7), L('UDF', 'യുഡിഎഫ്')),
        _key(ndaColor.withValues(alpha: 0.8), L('NDA', 'എൻഡിഎ')),
        _key(const Color(0xFF8A7D76), L('Lok Sabha', 'ലോക്സഭ'), dashed: true),
      ]),
    ]);
  }

  Widget _key(Color c, String name, {bool dashed = false}) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 16,
          height: dashed ? 0 : 3,
          decoration: BoxDecoration(color: dashed ? null : c, borderRadius: BorderRadius.circular(2), border: dashed ? Border(top: BorderSide(color: c, width: 2)) : null),
        ),
        const SizedBox(width: 6),
        Text(name, style: const TextStyle(fontSize: 12, color: Pal.inkSoft)),
      ]);
}

/// The three fronts in 2021 (pale) and 2026 (full), side by side, with the
/// share on top of every bar.
class ResultBarChart extends StatelessWidget {
  const ResultBarChart({super.key, required this.seat});

  final Seat seat;

  @override
  Widget build(BuildContext context) {
    final s = seat.shares, s21 = seat.shares21, names = frontNames();
    final maxY = ([...s, ...s21].reduce(math.max) / 10).ceil() * 10 + 10.0;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(
        height: 200,
        child: BarChart(
          BarChartData(
            maxY: maxY,
            alignment: BarChartAlignment.spaceAround,
            groupsSpace: 24,
            barGroups: [
              for (var i = 0; i < 3; i++)
                BarChartGroupData(
                  x: i,
                  barsSpace: 4,
                  showingTooltipIndicators: const [0, 1],
                  barRods: [
                    BarChartRodData(toY: s21[i], color: frontColors[i].withValues(alpha: 0.35), width: 22, borderRadius: const BorderRadius.vertical(top: Radius.circular(6))),
                    BarChartRodData(toY: s[i], color: frontColors[i], width: 22, borderRadius: const BorderRadius.vertical(top: Radius.circular(6))),
                  ],
                ),
            ],
            barTouchData: BarTouchData(
              enabled: false,
              touchTooltipData: BarTouchTooltipData(
                getTooltipColor: (_) => Colors.transparent,
                tooltipPadding: EdgeInsets.zero,
                tooltipMargin: 4,
                getTooltipItem: (group, gi, rod, ri) => BarTooltipItem(
                  rod.toY.toStringAsFixed(ri == 1 ? 1 : 0),
                  ri == 1 ? _label : _label.copyWith(color: Pal.muted, fontWeight: FontWeight.w600, fontSize: 11.5),
                ),
              ),
            ),
            gridData: FlGridData(
              show: true,
              drawVerticalLine: false,
              horizontalInterval: 10,
              getDrawingHorizontalLine: (_) => const FlLine(color: Pal.line, strokeWidth: 1),
            ),
            borderData: FlBorderData(show: false),
            titlesData: FlTitlesData(
              topTitles: const AxisTitles(),
              rightTitles: const AxisTitles(),
              leftTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  interval: 10,
                  reservedSize: 30,
                  getTitlesWidget: (v, meta) => v == 0 || v >= maxY ? const SizedBox.shrink() : Text('${v.toInt()}', style: _axis),
                ),
              ),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 28,
                  getTitlesWidget: (v, meta) => Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(names[v.toInt()], style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Pal.ink)),
                  ),
                ),
              ),
            ),
          ),
          duration: Duration.zero,
        ),
      ),
      const SizedBox(height: 6),
      Row(children: [
        Container(width: 14, height: 14, decoration: BoxDecoration(color: Pal.ink.withValues(alpha: 0.25), borderRadius: BorderRadius.circular(4))),
        const SizedBox(width: 6),
        const Text('2021', style: TextStyle(fontSize: 12, color: Pal.inkSoft)),
        const SizedBox(width: 14),
        Container(width: 14, height: 14, decoration: BoxDecoration(color: Pal.ink, borderRadius: BorderRadius.circular(4))),
        const SizedBox(width: 6),
        const Text('2026', style: TextStyle(fontSize: 12, color: Pal.inkSoft)),
        const Spacer(),
        Text(L('in every 100 votes', '100 വോട്ടിൽ'), style: const TextStyle(fontSize: 12, color: Pal.muted)),
      ]),
    ]);
  }
}
