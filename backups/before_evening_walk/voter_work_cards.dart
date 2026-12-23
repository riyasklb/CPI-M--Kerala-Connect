import 'dart:math' as math;

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;

import '../../home/party_style.dart';
import '../../l10n/l10n.dart';
import 'todays_work.dart' show WorkHouse;
import 'voter_widgets.dart' show voterNum, voterPct;

// The page of a branch or booth secretary: where the visits stand and the
// next house to go to, then the voters who still need something from us.

/// Whose voters, how many are visited, and one button: the next house.
class VoterWorkHero extends StatelessWidget {
  const VoterWorkHero({
    super.key,
    required this.eyebrow,
    required this.name,
    this.line = '',
    required this.visited,
    required this.total,
    required this.stats,
    this.canVisit = false,
    this.next,
    this.housesLeft = 0,
    this.doneToday = 0,
    this.onNext,
  });

  final String eyebrow;
  final String name;

  /// The polling station, under the name.
  final String line;
  final int visited;
  final int total;

  /// Value and label, at most three.
  final List<(String, String)> stats;

  /// This person notes visits: the button, or that all is done.
  final bool canVisit;
  final WorkHouse? next;
  final int housesLeft;
  final int doneToday;
  final VoidCallback? onNext;

  static const _soft = Color(0xFFF6D9D6);

  @override
  Widget build(BuildContext context) {
    final under = [
      if (housesLeft > 0) '${voterNum(housesLeft)} ${tr(housesLeft == 1 ? 'house left' : 'houses left')}',
      if (doneToday > 0) '${voterNum(doneToday)} ${tr('visited today')}',
    ].join(' · ');
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(color: Pal.redDeep.withValues(alpha: 0.26), blurRadius: 30, offset: const Offset(0, 14)),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: DecoratedBox(
          decoration: const BoxDecoration(gradient: Pal.hero),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if (eyebrow.isNotEmpty && !name.contains(eyebrow)) ...[
                      Text(eyebrow, style: const TextStyle(color: _soft, fontSize: 13, fontWeight: FontWeight.w500)),
                      const SizedBox(height: 4),
                    ],
                    Text(name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Pal.serif(size: 28, color: Colors.white, height: 1.12)),
                    if (line.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      m.Text(line,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: _soft, fontSize: 13, height: 1.35)),
                    ],
                  ]),
                ),
                const SizedBox(width: 14),
                _Ring(share: total == 0 ? 0 : visited / total, label: '${voterPct(visited, total)}%'),
              ]),
              const SizedBox(height: 18),
              Container(height: 1, color: Colors.white.withValues(alpha: 0.16)),
              const SizedBox(height: 14),
              Row(children: [
                for (final (value, label) in stats)
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: m.Text(value,
                            style: const TextStyle(
                                color: Colors.white, fontSize: 21, fontWeight: FontWeight.w700, height: 1.15)),
                      ),
                      Text(label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: _soft, fontSize: 12.5)),
                    ]),
                  ),
              ]),
              if (canVisit) ...[
                const SizedBox(height: 18),
                if (next case final h?)
                  FilledButton(
                    onPressed: onNext,
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: Pal.red,
                      minimumSize: const Size.fromHeight(58),
                      padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                    ),
                    child: Row(children: [
                      const Icon(Icons.directions_walk_rounded, size: 24),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          const Text('Go to the next house',
                              style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700)),
                          m.Text(h.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Pal.inkSoft, fontSize: 13, fontWeight: FontWeight.w500)),
                        ]),
                      ),
                      const Icon(Icons.arrow_forward_rounded, size: 22),
                    ]),
                  )
                else
                  const Row(children: [
                    Icon(Icons.verified_rounded, color: Colors.white, size: 20),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text('Every house is visited',
                          style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600)),
                    ),
                  ]),
                if (under.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  m.Text(under,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: _soft, fontSize: 12.5, fontWeight: FontWeight.w500)),
                ],
              ],
            ]),
          ),
        ),
      ),
    );
  }
}

class _Ring extends StatelessWidget {
  const _Ring({required this.share, required this.label});

  final double share;
  final String label;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 92,
        height: 92,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: share.clamp(0.0, 1.0)),
          duration: const Duration(milliseconds: 900),
          curve: Curves.easeOutCubic,
          builder: (context, v, child) => CustomPaint(painter: _RingPainter(v), child: child),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: FittedBox(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  m.Text(label,
                      style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w700, height: 1.1)),
                  m.Text(tr('visited'),
                      style: const TextStyle(color: VoterWorkHero._soft, fontSize: 11.5, fontWeight: FontWeight.w500)),
                ]),
              ),
            ),
          ),
        ),
      );
}

class _RingPainter extends CustomPainter {
  const _RingPainter(this.share);

  final double share;

  @override
  void paint(Canvas canvas, Size size) {
    const w = 8.0;
    final box = (Offset.zero & size).deflate(w / 2);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(box, 0, math.pi * 2, false, p..color = Colors.white.withValues(alpha: 0.18));
    if (share > 0) canvas.drawArc(box, -math.pi / 2, math.pi * 2 * share, false, p..color = Colors.white);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.share != share;
}

/// One group of voters who need something: tap for their list.
class VoterTask {
  const VoterTask(this.icon, this.color, this.label, this.count, this.onTap);

  final IconData icon;
  final Color color;
  final String label;
  final int count;
  final VoidCallback onTap;
}

/// The groups side by side, two in a row; empty ones are left out.
class VoterTaskGrid extends StatelessWidget {
  const VoterTaskGrid({super.key, required this.tasks});

  final List<VoterTask> tasks;

  @override
  Widget build(BuildContext context) {
    final shown = [for (final t in tasks) if (t.count > 0) t];
    return LayoutBuilder(builder: (context, box) {
      final half = (box.maxWidth - 12) / 2;
      return Wrap(spacing: 12, runSpacing: 12, children: [
        for (final (i, t) in shown.indexed)
          // The last of an odd number takes the whole row.
          SizedBox(width: i == shown.length - 1 && i.isEven ? box.maxWidth : half, child: _TaskTile(task: t)),
      ]);
    });
  }
}

class _TaskTile extends StatelessWidget {
  const _TaskTile({required this.task});

  final VoterTask task;

  @override
  Widget build(BuildContext context) => PaperCard(
        onTap: task.onTap,
        padding: const EdgeInsets.fromLTRB(14, 14, 10, 14),
        radius: 20,
        child: Row(children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
                color: task.color.withValues(alpha: 0.11), borderRadius: BorderRadius.circular(14)),
            child: Icon(task.icon, color: task.color, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              m.Text(voterNum(task.count),
                  style: const TextStyle(
                      color: Pal.ink, fontSize: 21, fontWeight: FontWeight.w700, height: 1.1, letterSpacing: -0.4)),
              const SizedBox(height: 2),
              Text(task.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Pal.muted, fontSize: 12.5)),
            ]),
          ),
        ]),
      );
}
