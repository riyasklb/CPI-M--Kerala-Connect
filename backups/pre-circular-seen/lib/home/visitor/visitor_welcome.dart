import 'dart:math' as math;

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../l10n/l10n.dart';

/// The way into the app for people who do not log in: a red wave grows
/// out of the "Explore as a visitor" card, the emblem and a welcome come
/// up, then it lifts away to show the visitor's Home. Tap to hurry it.
///
/// [onEnter] is called while the screen is still covered, so the app can
/// switch to the visitor Home underneath before it is revealed.
Future<void> playVisitorWelcome(
  BuildContext context, {
  required Offset origin,
  required VoidCallback onEnter,
}) {
  HapticFeedback.mediumImpact();
  return Navigator.of(context, rootNavigator: true).push(PageRouteBuilder<void>(
    opaque: false,
    barrierColor: Colors.transparent,
    transitionDuration: Duration.zero,
    reverseTransitionDuration: Duration.zero,
    // Material gives the text the app's font and style (without it Flutter
    // shows the yellow-underlined debug text).
    pageBuilder: (_, __, ___) => Material(
      type: MaterialType.transparency,
      child: _VisitorWelcome(origin: origin, onEnter: onEnter),
    ),
  ));
}

class _VisitorWelcome extends StatefulWidget {
  const _VisitorWelcome({required this.origin, required this.onEnter});

  final Offset origin;
  final VoidCallback onEnter;

  @override
  State<_VisitorWelcome> createState() => _VisitorWelcomeState();
}

class _VisitorWelcomeState extends State<_VisitorWelcome> with TickerProviderStateMixin {
  static const Color _red = Color(0xFFC0100F);
  static const Color _deep = Color(0xFF6E0303);

  /// Wave, emblem, words and chips.
  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1900),
  );

  /// Lifting away to show Home.
  late final AnimationController _outro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 650),
  );

  bool _entered = false;
  bool _leaving = false;

  Animation<double> _part(double begin, double end, [Curve curve = Curves.easeOutCubic]) =>
      CurvedAnimation(parent: _intro, curve: Interval(begin, end, curve: curve));

  late final Animation<double> _wave = _part(0.0, 0.34, Curves.easeInOutCubic);
  late final Animation<double> _emblem = _part(0.18, 0.5, Curves.easeOutBack);
  late final Animation<double> _title = _part(0.32, 0.6);
  late final Animation<double> _subtitle = _part(0.42, 0.7);
  late final List<Animation<double>> _chips = [
    for (var i = 0; i < 3; i++) _part(0.52 + i * 0.08, 0.78 + i * 0.07, Curves.easeOutBack),
  ];

  @override
  void initState() {
    super.initState();
    _intro.forward().whenComplete(_leave);
  }

  @override
  void dispose() {
    _intro.dispose();
    _outro.dispose();
    super.dispose();
  }

  /// Switch the app to the visitor Home underneath (once).
  void _enter() {
    if (_entered) return;
    _entered = true;
    widget.onEnter();
  }

  Future<void> _leave() async {
    if (_leaving || !mounted) return;
    _leaving = true;
    // A tap during the wave: finish it first so Home is never half-shown.
    if (_intro.value < 0.34) await _intro.animateTo(0.34, duration: const Duration(milliseconds: 220));
    _enter();
    // Let Home settle under the red before lifting it.
    await Future<void>.delayed(const Duration(milliseconds: 450));
    if (!mounted) return;
    await _outro.forward();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final o = widget.origin;
    // Far enough to cover the furthest corner from where the tap was.
    final maxRadius = [
      Offset.zero,
      Offset(size.width, 0),
      Offset(0, size.height),
      Offset(size.width, size.height),
    ].map((c) => (c - o).distance).reduce(math.max);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _leave,
      child: AnimatedBuilder(
        animation: Listenable.merge([_intro, _outro]),
        builder: (context, _) {
          final out = Curves.easeInCubic.transform(_outro.value);
          return Opacity(
            opacity: 1 - out,
            child: Transform.scale(
              scale: 1 + out * 0.08,
              child: ClipPath(
                clipper: _CircleReveal(o, maxRadius * _wave.value),
                child: _content(size),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _content(Size size) {
    final top = MediaQuery.paddingOf(context).top;
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(0, -0.25),
          radius: 1.15,
          colors: [Color(0xFFD61A16), _red, _deep],
          stops: [0, 0.45, 1],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Rally photo, very faint, for depth.
          Opacity(
            opacity: 0.13,
            child: Image.asset('assets/images/hero_rally_sunrise.jpg', fit: BoxFit.cover),
          ),
          // Slow rays behind the emblem.
          Center(
            child: Transform.translate(
              offset: Offset(0, -size.height * 0.09),
              child: Transform.rotate(
                angle: _intro.value * 0.6,
                child: Opacity(
                  opacity: 0.55 * _emblem.value.clamp(0.0, 1.0),
                  child: CustomPaint(size: Size.square(size.width * 1.3), painter: _Rays()),
                ),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(28, top + 20, 28, 40),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Spacer(flex: 3),
                Transform.scale(
                  scale: 0.55 + 0.45 * _emblem.value,
                  child: Opacity(
                    opacity: _emblem.value.clamp(0.0, 1.0),
                    child: Container(
                      width: 108,
                      height: 108,
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withValues(alpha: 0.12),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.55), width: 1.4),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFFFF6A4D).withValues(alpha: 0.35),
                            blurRadius: 40,
                            spreadRadius: 4,
                          ),
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.22),
                            blurRadius: 24,
                            offset: const Offset(0, 12),
                          ),
                        ],
                      ),
                      child: Image.asset('assets/images/cpim_emblem.png', fit: BoxFit.contain),
                    ),
                  ),
                ),
                const SizedBox(height: 28),
                _rise(
                  _title,
                  Text(
                    'Welcome',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.libreBaskerville(
                      color: Colors.white,
                      fontSize: 34,
                      fontWeight: FontWeight.w700,
                      height: 1.1,
                      shadows: const [Shadow(color: Color(0x55000000), blurRadius: 12, offset: Offset(0, 3))],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                _rise(
                  _subtitle,
                  const Text(
                    'See what the party is doing across Kerala, find programmes near you, and get involved.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Color(0xF2FFFFFF),
                      fontSize: 15,
                      height: 1.5,
                      fontWeight: FontWeight.w500,
                      shadows: [Shadow(color: Color(0x44000000), blurRadius: 8, offset: Offset(0, 2))],
                    ),
                  ),
                ),
                const SizedBox(height: 26),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _chip(_chips[0], Icons.newspaper_rounded, 'Latest news'),
                    _chip(_chips[1], Icons.event_available_rounded, 'Events & programmes'),
                    _chip(_chips[2], Icons.volunteer_activism_rounded, 'Get involved'),
                  ],
                ),
                const Spacer(flex: 4),
                Opacity(
                  opacity: _chips[2].value.clamp(0.0, 1.0) * 0.75,
                  child: const Text(
                    'Tap to continue',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.6,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _rise(Animation<double> a, Widget child) {
    final v = a.value.clamp(0.0, 1.0);
    return Opacity(
      opacity: v,
      child: Transform.translate(offset: Offset(0, 18 * (1 - v)), child: child),
    );
  }

  Widget _chip(Animation<double> a, IconData icon, String label) {
    final v = a.value;
    return Opacity(
      opacity: v.clamp(0.0, 1.0),
      child: Transform.scale(
        scale: 0.7 + 0.3 * v,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(30),
            border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: Colors.white, size: 16),
              const SizedBox(width: 6),
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CircleReveal extends CustomClipper<Path> {
  _CircleReveal(this.center, this.radius);

  final Offset center;
  final double radius;

  @override
  Path getClip(Size size) => Path()..addOval(Rect.fromCircle(center: center, radius: radius));

  @override
  bool shouldReclip(_CircleReveal old) => old.radius != radius || old.center != center;
}

/// Sun-ray wedges, drawn in white (the parent sets the opacity).
class _Rays extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    // Fades out from the centre, so the rays glow rather than look cut out.
    final paint = Paint()
      ..shader = RadialGradient(
        colors: [
          Colors.white.withValues(alpha: 0.22),
          Colors.white.withValues(alpha: 0.08),
          Colors.white.withValues(alpha: 0),
        ],
        stops: const [0.15, 0.55, 1],
      ).createShader(Rect.fromCircle(center: c, radius: r));
    const count = 24;
    for (var i = 0; i < count; i++) {
      final a = i * 2 * math.pi / count;
      const half = math.pi / count / 3;
      final path = Path()
        ..moveTo(c.dx, c.dy)
        ..lineTo(c.dx + r * math.cos(a - half), c.dy + r * math.sin(a - half))
        ..lineTo(c.dx + r * math.cos(a + half), c.dy + r * math.sin(a + half))
        ..close();
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(_Rays old) => false;
}
