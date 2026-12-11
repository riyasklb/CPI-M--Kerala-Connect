import 'dart:math' as math;

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../l10n/l10n.dart';

/// Colour of the phone's own launch screen (iOS LaunchScreen and Android
/// launch_background). The splash starts in exactly this colour so the
/// switch from the native screen to Flutter can't be seen.
const Color splashNativeRed = Color(0xFFB00909);

/// The first screen: the party emblem rises out of a red sunburst, the name
/// comes in, and a loading bar runs while the app reaches the server. If it
/// cannot connect, the bar turns into a "Try again" button.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, required this.failed, required this.onRetry});

  final bool failed;
  final VoidCallback onRetry;

  /// How long the opening animation takes; the app waits at least this long
  /// before moving on, so it is never cut off.
  static const Duration introLength = Duration(milliseconds: 2200);

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with TickerProviderStateMixin {
  late final AnimationController _intro =
      AnimationController(vsync: this, duration: SplashScreen.introLength);

  /// Drives the things that keep moving: rays, rings, embers, loading bar.
  late final AnimationController _loop =
      AnimationController(vsync: this, duration: const Duration(seconds: 6));

  @override
  void initState() {
    super.initState();
    _intro.forward();
    _loop.repeat();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // People who turned off animations in the phone's settings get the
    // finished picture straight away.
    if (MediaQuery.of(context).disableAnimations) {
      _intro.value = 1;
      _loop.stop();
    }
  }

  @override
  void dispose() {
    _intro.dispose();
    _loop.dispose();
    super.dispose();
  }

  /// Progress of the intro between [start] and [end] seconds, eased.
  double _phase(double start, double end, [Curve curve = Curves.easeOutCubic]) {
    final total = SplashScreen.introLength.inMilliseconds / 1000;
    final t = (_intro.value * total - start) / (end - start);
    return curve.transform(t.clamp(0.0, 1.0));
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(statusBarColor: Colors.transparent),
      child: Scaffold(
        backgroundColor: splashNativeRed,
        body: AnimatedBuilder(
          animation: Listenable.merge([_intro, _loop]),
          builder: (context, _) => LayoutBuilder(builder: _frame),
        ),
      ),
    );
  }

  Widget _frame(BuildContext context, BoxConstraints box) {
    final size = box.biggest;
    final loop = _loop.value;
    final padding = MediaQuery.paddingOf(context);

    // The emblem starts exactly where the native launch screen drew it
    // (centre, 120 wide), then rises to make room for the name.
    const emblemWidth = 120.0;
    final rise = _phase(0.55, 1.25);
    final centre = Offset(size.width / 2, size.height / 2 - 78 * rise);
    final pop = 1 + 0.08 * math.sin(math.pi * _phase(0.15, 0.6, Curves.easeInOut));

    final background = _phase(0.0, 0.6, Curves.easeOut);
    final rays = _phase(0.2, 1.1);
    final title = _phase(1.0, 1.6);
    final tagline = _phase(1.35, 1.95);
    final skyline = _phase(0.8, 1.7);
    final status = _phase(1.6, 2.2);

    return Stack(
      fit: StackFit.expand,
      children: [
        // Deep red, brightest behind the emblem. Fades in over the flat
        // native colour.
        Opacity(
          opacity: background,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: Alignment(0, (centre.dy / size.height) * 2 - 1),
                radius: 1.05,
                colors: const [Color(0xFFD8160F), Color(0xFF9A0707), Color(0xFF3E0202)],
                stops: const [0.0, 0.55, 1.0],
              ),
            ),
          ),
        ),

        // Sunburst turning slowly behind the emblem, and pulse rings.
        CustomPaint(
          painter: _BurstPainter(
            centre: centre,
            reveal: rays,
            spin: loop,
            ringRadius: emblemWidth * 0.62,
          ),
        ),

        // Embers drifting up.
        CustomPaint(painter: _EmberPainter(progress: loop, visibility: rays)),

        // Kerala skyline along the bottom.
        Positioned(
          left: 0,
          right: 0,
          bottom: padding.bottom + 70 - 30 * (1 - skyline),
          child: Opacity(
            opacity: 0.22 * skyline,
            child: ColorFiltered(
              colorFilter: const ColorFilter.mode(Colors.white, BlendMode.srcIn),
              child: Image.asset(
                'assets/images/kerala_skyline.png',
                fit: BoxFit.fitWidth,
                height: 64,
              ),
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: padding.bottom + 74,
          child: const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x003E0202), Color(0xFF3E0202)],
              ),
            ),
          ),
        ),

        // Soft glow, then the emblem.
        Positioned(
          left: centre.dx - 110,
          top: centre.dy - 110,
          width: 220,
          height: 220,
          child: Opacity(
            opacity: 0.55 * rays,
            child: const DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [Color(0x66FFD9C2), Color(0x00FFD9C2)],
                ),
              ),
            ),
          ),
        ),
        Positioned(
          left: centre.dx - emblemWidth / 2,
          top: centre.dy - emblemWidth * 379 / 480 / 2,
          width: emblemWidth,
          child: Transform.scale(
            scale: pop,
            child: Image.asset(
              'assets/images/cpim_emblem.png',
              width: emblemWidth,
              filterQuality: FilterQuality.medium,
            ),
          ),
        ),

        // Name and tagline.
        Positioned(
          left: 24,
          right: 24,
          top: centre.dy + 72,
          child: Column(
            children: [
              _RisingWord('CPI(M)', progress: title),
              const SizedBox(height: 6),
              Opacity(
                opacity: title,
                child: Text(
                  'KERALA CONNECT',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.92),
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 2 + 5 * title,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Container(
                width: 56 * tagline,
                height: 2,
                decoration: BoxDecoration(
                  color: const Color(0xFFFFD27A),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 14),
              Opacity(
                opacity: tagline,
                child: Transform.translate(
                  offset: Offset(0, 8 * (1 - tagline)),
                  child: Column(
                    children: [
                      Text(
                        'Communist Party of India (Marxist)',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.88),
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Kerala State Committee',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.65),
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),

        // Loading bar, or what to do when there is no connection.
        Positioned(
          left: 32,
          right: 32,
          bottom: padding.bottom + 28,
          child: Opacity(
            opacity: status,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 350),
              child: widget.failed
                  ? _Offline(key: const ValueKey('offline'), onRetry: widget.onRetry)
                  : _Loading(key: const ValueKey('loading'), progress: loop),
            ),
          ),
        ),
      ],
    );
  }
}

/// "CPI(M)" with each letter rising into place one after another.
class _RisingWord extends StatelessWidget {
  const _RisingWord(this.word, {required this.progress});

  final String word;
  final double progress;

  @override
  Widget build(BuildContext context) {
    final letters = word.characters.toList();
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < letters.length; i++)
          Builder(builder: (context) {
            final start = i / (letters.length + 2);
            final t = ((progress - start) / (1 - start) * 1.6).clamp(0.0, 1.0);
            final eased = Curves.easeOutBack.transform(t);
            return Opacity(
              opacity: t,
              child: Transform.translate(
                offset: Offset(0, 22 * (1 - eased)),
                child: Text(
                  letters[i],
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 44,
                    height: 1.05,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1,
                    shadows: [Shadow(color: Color(0x55000000), blurRadius: 18, offset: Offset(0, 4))],
                  ),
                ),
              ),
            );
          }),
      ],
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading({super.key, required this.progress});

  final double progress;

  @override
  Widget build(BuildContext context) {
    // A bright segment sweeping across a faint track, three times per loop.
    final sweep = (progress * 3) % 1.0;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 132,
          height: 3,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: CustomPaint(painter: _SweepPainter(sweep)),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'Connecting…',
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.75),
            fontSize: 12.5,
            letterSpacing: 0.3,
          ),
        ),
      ],
    );
  }
}

class _Offline extends StatelessWidget {
  const _Offline({super.key, required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.wifi_off_rounded, color: Colors.white.withValues(alpha: 0.9), size: 18),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                'Could not connect. Check your internet connection and try again.',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.9),
                  fontSize: 13,
                  height: 1.35,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        SizedBox(
          width: double.infinity,
          height: 46,
          child: FilledButton.icon(
            onPressed: onRetry,
            style: FilledButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: const Color(0xFFB00909),
              shape: const StadiumBorder(),
              textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Try again'),
          ),
        ),
      ],
    );
  }
}

class _SweepPainter extends CustomPainter {
  _SweepPainter(this.t);

  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0x33FFFFFF));
    final w = size.width * 0.4;
    final x = -w + (size.width + w) * Curves.easeInOut.transform(t);
    final rect = Rect.fromLTWH(x, 0, w, size.height);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0x00FFFFFF), Color(0xFFFFFFFF), Color(0x00FFFFFF)],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_SweepPainter old) => old.t != t;
}

/// Rays of light around the emblem plus two rings pulsing outwards.
class _BurstPainter extends CustomPainter {
  _BurstPainter({
    required this.centre,
    required this.reveal,
    required this.spin,
    required this.ringRadius,
  });

  final Offset centre;
  final double reveal;
  final double spin;
  final double ringRadius;

  static const int _rays = 16;

  @override
  void paint(Canvas canvas, Size size) {
    if (reveal <= 0) return;
    final reach = size.longestSide;

    // Rays: 16-fold, turned by one ray-step per loop so the loop is seamless.
    final step = 2 * math.pi / _rays;
    final angle = spin * step;
    final rayPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          Colors.white.withValues(alpha: 0.10 * reveal),
          Colors.white.withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromCircle(center: centre, radius: reach * 0.75 * (0.4 + 0.6 * reveal)));
    final path = Path();
    for (var i = 0; i < _rays; i++) {
      final a = angle + i * step;
      path
        ..moveTo(centre.dx, centre.dy)
        ..lineTo(centre.dx + reach * math.cos(a - step * 0.22),
            centre.dy + reach * math.sin(a - step * 0.22))
        ..lineTo(centre.dx + reach * math.cos(a + step * 0.22),
            centre.dy + reach * math.sin(a + step * 0.22))
        ..close();
    }
    canvas.drawPath(path, rayPaint);

    // Two rings, half a beat apart, three beats per loop.
    for (final offset in [0.0, 0.5]) {
      final t = (spin * 3 + offset) % 1.0;
      final radius = ringRadius * (1 + 1.4 * Curves.easeOut.transform(t));
      canvas.drawCircle(
        centre,
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6 * (1 - t) + 0.4
          ..color = Colors.white.withValues(alpha: 0.35 * (1 - t) * reveal),
      );
    }
  }

  @override
  bool shouldRepaint(_BurstPainter old) =>
      old.centre != centre || old.reveal != reveal || old.spin != spin;
}

/// Small sparks rising and fading, like embers from a torch.
class _EmberPainter extends CustomPainter {
  _EmberPainter({required this.progress, required this.visibility});

  final double progress;
  final double visibility;

  static final List<({double x, double phase, double size, double sway, int speed})> _embers = () {
    final random = math.Random(1920);
    return [
      for (var i = 0; i < 26; i++)
        (
          x: random.nextDouble(),
          phase: random.nextDouble(),
          size: 0.8 + random.nextDouble() * 1.8,
          sway: 6 + random.nextDouble() * 14,
          speed: 1 + random.nextInt(2), // 1 or 2 trips per loop: stays seamless
        ),
    ];
  }();

  @override
  void paint(Canvas canvas, Size size) {
    if (visibility <= 0) return;
    for (final e in _embers) {
      final t = (progress * e.speed + e.phase) % 1.0;
      final y = size.height * (1.05 - 1.1 * t);
      final x = size.width * e.x + e.sway * math.sin((t * 2 + e.phase) * math.pi * 2);
      final fade = math.sin(math.pi * t); // in at the bottom, out at the top
      canvas.drawCircle(
        Offset(x, y),
        e.size,
        Paint()
          ..color = const Color(0xFFFFC27A).withValues(alpha: 0.55 * fade * visibility)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.2),
      );
    }
  }

  @override
  bool shouldRepaint(_EmberPainter old) =>
      old.progress != progress || old.visibility != visibility;
}
