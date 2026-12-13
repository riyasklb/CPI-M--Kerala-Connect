import 'package:flutter/material.dart' hide Text;

import '../../l10n/l10n.dart';

// Loading placeholders: soft blocks in the shape of what is coming, with a
// gentle light sweeping across them. Used instead of a lone spinner when a
// page or list is loading.

const Color _base = Color(0xFFF1E6DC);
const Color _shine = Color(0xFFFBF5EF);

/// Sweeps a soft light across [child] (whose shapes should be painted in
/// a solid colour, e.g. [SkeletonBox]).
class Shimmer extends StatefulWidget {
  const Shimmer({super.key, required this.child});

  final Widget child;

  @override
  State<Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<Shimmer> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1300))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (context, child) => ShaderMask(
        blendMode: BlendMode.srcATop,
        shaderCallback: (rect) => LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: const [_base, _shine, _base],
          stops: const [0.35, 0.5, 0.65],
          transform: _Slide(_c.value),
        ).createShader(rect),
        child: child,
      ),
    );
  }
}

class _Slide extends GradientTransform {
  const _Slide(this.t);

  final double t;

  @override
  Matrix4? transform(Rect bounds, {TextDirection? textDirection}) =>
      Matrix4.translationValues(bounds.width * (t * 2 - 1), 0, 0);
}

/// A rounded block of placeholder colour.
class SkeletonBox extends StatelessWidget {
  const SkeletonBox({super.key, this.width, this.height = 12, this.radius = 8, this.circle = false});

  final double? width;
  final double height;
  final double radius;
  final bool circle;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: circle ? height : width,
      height: height,
      decoration: BoxDecoration(
        color: _base,
        shape: circle ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: circle ? null : BorderRadius.circular(radius),
      ),
    );
  }
}

/// One card-shaped placeholder: a round or square mark and three lines.
class SkeletonCard extends StatelessWidget {
  const SkeletonCard({super.key, this.square = false, this.lines = 3});

  final bool square;
  final int lines;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBF8),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white, width: 1.2),
        boxShadow: [
          BoxShadow(color: const Color(0xFF7A3A2A).withValues(alpha: 0.05), blurRadius: 18, offset: const Offset(0, 8)),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          square ? const SkeletonBox(width: 54, height: 60, radius: 14) : const SkeletonBox(height: 44, circle: true),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SkeletonBox(width: 90, height: 10),
                const SizedBox(height: 9),
                const SkeletonBox(height: 14, radius: 7),
                if (lines > 2) ...[
                  const SizedBox(height: 9),
                  FractionallySizedBox(widthFactor: 0.6, child: const SkeletonBox(height: 10)),
                ],
                if (lines > 3) ...[
                  const SizedBox(height: 9),
                  FractionallySizedBox(widthFactor: 0.4, child: const SkeletonBox(height: 18, radius: 9)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A list of placeholder cards while a list loads, with an optional line
/// saying what is being fetched.
class SkeletonList extends StatelessWidget {
  const SkeletonList({super.key, this.count = 5, this.square = false, this.message, this.padding = EdgeInsets.zero});

  final int count;
  final bool square;
  final String? message;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Semantics(
        label: tr('Loading'),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (message != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12, left: 2),
                child: Row(
                  children: [
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFFB3121B)),
                    ),
                    const SizedBox(width: 10),
                    Text(message!, style: const TextStyle(color: Color(0xFF6F625B), fontSize: 13)),
                  ],
                ),
              ),
            Shimmer(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < count; i++) ...[
                    if (i > 0) const SizedBox(height: 10),
                    SkeletonCard(square: square, lines: i.isEven ? 3 : 4),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A placeholder block of a given height (for a card or a picture).
class SkeletonBlock extends StatelessWidget {
  const SkeletonBlock({super.key, this.height = 120, this.radius = 20});

  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) =>
      Shimmer(child: SkeletonBox(height: height, radius: radius, width: double.infinity));
}
