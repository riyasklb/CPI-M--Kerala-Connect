import 'dart:math' as math;

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;

import '../../home/party_style.dart';
import '../../l10n/l10n.dart';
import 'voter_widgets.dart' show voterNum;

// Small pieces of the branch and booth pages: the ring of visits, and groups
// of voters as tiles.

/// How many are visited, white on the red card.
class VisitRing extends StatelessWidget {
  const VisitRing({super.key, required this.share, required this.label, this.size = 92});

  final double share;
  final String label;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: share.clamp(0.0, 1.0)),
          duration: const Duration(milliseconds: 900),
          curve: Curves.easeOutCubic,
          builder: (context, v, child) => CustomPaint(painter: _RingPainter(v), child: child),
          child: Center(
            child: Padding(
              padding: EdgeInsets.all(size * 0.15),
              child: FittedBox(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  m.Text(label,
                      style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w700, height: 1.1)),
                  m.Text(tr('visited'),
                      style: const TextStyle(color: Color(0xFFF6D9D6), fontSize: 11.5, fontWeight: FontWeight.w500)),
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
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Pal.muted, fontSize: 12.5, height: 1.2)),
            ]),
          ),
        ]),
      );
}
