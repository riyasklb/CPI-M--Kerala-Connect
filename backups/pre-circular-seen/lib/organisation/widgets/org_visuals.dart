import 'dart:math' as math;

import 'package:flutter/material.dart' hide Text;

import '../data/org_models.dart';
import '../org_ui.dart';
import '../../l10n/l10n.dart';

Color healthColor(int score) => score >= 75
    ? OrgColors.success
    : score >= 55
        ? OrgColors.warning
        : OrgColors.brandRed;

String healthLabel(int score) => score >= 75
    ? 'Healthy'
    : score >= 55
        ? 'Needs attention'
        : 'Lagging';

String percent(double? value) => value == null ? '–' : '${(value * 100).round()}%';

/// Circular score gauge that sweeps up to [score] (0-100) when it appears.
class HealthRing extends StatelessWidget {
  const HealthRing({
    super.key,
    required this.score,
    this.size = 88,
    this.stroke = 9,
    this.onDark = false,
    this.showLabel = true,
    this.label = 'health',
  });

  final int score;
  final String label;
  final double size;
  final double stroke;
  final bool onDark;
  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    final color = onDark ? Colors.white : healthColor(score);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: score / 100),
      duration: const Duration(milliseconds: 1100),
      curve: Curves.easeOutCubic,
      builder: (context, t, _) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _RingPainter(
            progress: t,
            color: color,
            track: onDark ? Colors.white.withValues(alpha: 0.18) : OrgColors.line,
            stroke: stroke,
          ),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${(t * 100).round()}',
                  style: TextStyle(
                    color: onDark ? Colors.white : OrgColors.text,
                    fontSize: size * 0.3,
                    fontWeight: FontWeight.w800,
                    height: 1,
                  ),
                ),
                if (showLabel && size >= 70)
                  Text(
                    label,
                    style: TextStyle(
                      color: onDark
                          ? Colors.white.withValues(alpha: 0.75)
                          : OrgColors.muted,
                      fontSize: size * 0.12,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({
    required this.progress,
    required this.color,
    required this.track,
    required this.stroke,
  });

  final double progress;
  final Color color;
  final Color track;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(stroke / 2);
    final base = Paint()
      ..color = track
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    canvas.drawArc(rect, 0, math.pi * 2, false, base);
    if (progress <= 0) return;
    final arc = Paint()
      ..shader = SweepGradient(
        colors: [color.withValues(alpha: 0.55), color],
        transform: const GradientRotation(-math.pi / 2),
      ).createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = stroke;
    canvas.drawArc(rect, -math.pi / 2, math.pi * 2 * progress, false, arc);
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.progress != progress || old.color != color || old.track != track;
}

/// A number that counts up to [value].
class AnimatedCount extends StatelessWidget {
  const AnimatedCount({super.key, required this.value, required this.style, this.format});

  final int value;
  final TextStyle style;
  final String Function(int)? format;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value.toDouble()),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (context, v, _) {
        final n = v.round();
        return Text(format?.call(n) ?? '$n', style: style);
      },
    );
  }
}

/// Thin labelled bar that fills up to [value] (0-1).
class MetricBar extends StatelessWidget {
  const MetricBar({super.key, required this.label, required this.value});

  final String label;
  final double? value;

  @override
  Widget build(BuildContext context) {
    final v = value ?? 0;
    return Row(
      children: [
        SizedBox(
          width: 84,
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: OrgColors.muted, fontSize: 11.5),
          ),
        ),
        Expanded(
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: v),
            duration: const Duration(milliseconds: 1000),
            curve: Curves.easeOutCubic,
            builder: (context, t, _) => ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: t,
                minHeight: 6,
                color: healthColor((v * 100).round()),
                backgroundColor: OrgColors.line,
              ),
            ),
          ),
        ),
        SizedBox(
          width: 38,
          child: Text(
            percent(value),
            textAlign: TextAlign.right,
            style: const TextStyle(
              color: OrgColors.text,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

/// Fades and slides its child in, [index] steps after it first appears.
class FadeSlideIn extends StatefulWidget {
  const FadeSlideIn({super.key, required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  State<FadeSlideIn> createState() => _FadeSlideInState();
}

class _FadeSlideInState extends State<FadeSlideIn>
    with SingleTickerProviderStateMixin, AutomaticKeepAliveClientMixin {
  late final AnimationController _controller =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 480));
  late final Animation<double> _t =
      CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic);

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    final delay = 40 + math.min(widget.index, 10) * 60;
    Future<void>.delayed(Duration(milliseconds: delay), () {
      if (mounted) _controller.forward();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return AnimatedBuilder(
      animation: _t,
      child: widget.child,
      builder: (context, child) => Opacity(
        opacity: _t.value,
        child: Transform.translate(offset: Offset(0, 18 * (1 - _t.value)), child: child),
      ),
    );
  }
}

/// Overlapping circles with members' initials, plus "+N".
class AvatarStack extends StatelessWidget {
  const AvatarStack({
    super.key,
    required this.members,
    this.max = 5,
    this.size = 30,
    this.onDark = false,
  });

  final List<Member> members;
  final int max;
  final double size;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final shown = members.take(max).toList();
    final extra = members.length - shown.length;
    final count = shown.length + (extra > 0 ? 1 : 0);
    final step = size * 0.64;
    final fill = onDark ? const Color(0xFF8A0808) : Colors.white;
    final ink = onDark ? Colors.white : OrgColors.brandRed;
    final edge = onDark ? Colors.white.withValues(alpha: 0.7) : OrgColors.line;
    Widget circle(String text) => Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: fill,
            border: Border.all(color: edge, width: 1.5),
          ),
          child: Text(
            text,
            style: TextStyle(color: ink, fontSize: size * 0.33, fontWeight: FontWeight.w800),
          ),
        );
    return SizedBox(
      height: size,
      width: count == 0 ? 0 : size + (count - 1) * step,
      child: Stack(
        children: [
          for (var i = 0; i < shown.length; i++)
            Positioned(left: i * step, child: circle(shown[i].initials)),
          if (extra > 0) Positioned(left: shown.length * step, child: circle('+$extra')),
        ],
      ),
    );
  }
}

/// Segmented control: a white track with a sliding red pill.
class PillToggle extends StatelessWidget {
  const PillToggle({
    super.key,
    required this.labels,
    required this.index,
    required this.onChanged,
  });

  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 46,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: OrgColors.line),
      ),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOut,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: i == index ? OrgColors.brandRed : Colors.transparent,
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: i == index
                        ? [
                            BoxShadow(
                              color: OrgColors.brandRed.withValues(alpha: 0.28),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ]
                        : null,
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Text(
                        labels[i],
                        maxLines: 1,
                        style: TextStyle(
                          color: i == index ? Colors.white : OrgColors.text,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
