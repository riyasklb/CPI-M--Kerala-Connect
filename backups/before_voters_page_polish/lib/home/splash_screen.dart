import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show PathMetric;

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../l10n/l10n.dart';
import 'party_style.dart';
import 'visitor/kerala_map_data.dart';

/// Colour of the phone's own launch screen (iOS LaunchScreen and Android
/// launch_background). The splash starts in exactly this colour so the
/// switch from the native screen to Flutter can't be seen.
const Color splashNativeRed = Color(0xFFB00909);

/// The first screen, drawing the app's name: Kerala, connected. The emblem
/// stands where the phone's launch screen drew it; behind it the 14 districts
/// light up from Kasaragod to Thiruvananthapuram and join into one line.
/// While the app reaches the server a light keeps running down that line, so
/// there is no loading bar. If it cannot connect, "Try again" comes up.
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

  /// Drives the light that runs down the line.
  late final AnimationController _loop =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 2600));

  /// "Connecting…" is said only when it takes longer than usual.
  Timer? _slowTimer;
  bool _slow = false;

  @override
  void initState() {
    super.initState();
    _intro.forward().whenComplete(() {
      if (mounted && !MediaQuery.of(context).disableAnimations) _loop.repeat();
    });
    _slowTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _slow = true);
    });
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
  void didUpdateWidget(SplashScreen old) {
    super.didUpdateWidget(old);
    if (old.failed && !widget.failed) _slow = true; // "Try again" was tapped
  }

  @override
  void dispose() {
    _slowTimer?.cancel();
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
        body: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.3,
          child: AnimatedBuilder(
            animation: _intro,
            builder: (context, _) => LayoutBuilder(builder: _frame),
          ),
        ),
      ),
    );
  }

  Widget _frame(BuildContext context, BoxConstraints box) {
    final size = box.biggest;
    final padding = MediaQuery.paddingOf(context);

    // The emblem starts exactly where the native launch screen drew it
    // (centre, 120 wide), then rises to make room for the name.
    const emblemWidth = 120.0;
    const emblemHeight = emblemWidth * 379 / 480;
    final rise = _phase(0.35, 1.15, Curves.easeInOutCubic);
    final centre = Offset(size.width / 2, size.height / 2 - 62 * rise);
    final name = _phase(0.95, 1.5);
    final app = _phase(1.15, 1.7);
    final foot = _phase(1.5, 2.1);

    return Stack(
      fit: StackFit.expand,
      children: [
        // Depth: the flat launch colour opens into light behind the emblem.
        Opacity(
          opacity: _phase(0, 0.9, Curves.easeOut),
          child: const DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: Alignment(0, -0.16),
                radius: 1.15,
                colors: [Color(0xFFC5161B), Color(0xFFA60B10), Color(0xFF6E070C)],
                stops: [0, 0.48, 1],
              ),
            ),
          ),
        ),

        ExcludeSemantics(
          child: RepaintBoundary(
            child: CustomPaint(
              painter: _KeralaPainter(
                intro: _intro,
                loop: _loop,
                seconds: SplashScreen.introLength.inMilliseconds / 1000,
                quiet: widget.failed,
              ),
            ),
          ),
        ),

        Positioned(
          left: centre.dx - emblemWidth / 2,
          top: centre.dy - emblemHeight / 2,
          child: const PartyEmblem(size: emblemWidth, color: Colors.white),
        ),

        // The name. Always one word: a letter by itself would be translated
        // by itself ("M" is also "male"), and Malayalam letters join.
        Positioned(
          left: 24,
          right: 24,
          top: centre.dy + emblemHeight / 2 + 30,
          child: Column(
            children: [
              _Reveal(
                progress: name,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    'CPI(M)',
                    maxLines: 1,
                    style: TextStyle(
                      color: Colors.white,
                      // The Malayalam name is twice as long.
                      fontSize: AppLanguage.instance.isMalayalam ? 35 : 44,
                      height: 1.3,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              _Reveal(
                progress: app,
                child: const FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Padding(
                    // Spacing also follows the last letter; this centres it.
                    padding: EdgeInsets.only(left: 4),
                    child: Text(
                      'KERALA CONNECT',
                      maxLines: 1,
                      style: TextStyle(
                        color: Pal.goldLight,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 4,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),

        // Whose app it is, or what to do when there is no connection.
        Positioned(
          left: 32,
          right: 32,
          bottom: padding.bottom + 24,
          child: Opacity(
            opacity: foot,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 350),
              child: widget.failed
                  ? _Offline(key: const ValueKey('offline'), onRetry: widget.onRetry)
                  : _Signature(key: const ValueKey('party'), connecting: _slow),
            ),
          ),
        ),
      ],
    );
  }
}

/// Comes up from behind an edge, as if from under the line above it.
class _Reveal extends StatelessWidget {
  const _Reveal({required this.progress, required this.child});

  final double progress;
  final Widget child;

  @override
  Widget build(BuildContext context) => ClipRect(
        child: Opacity(
          opacity: progress,
          child: FractionalTranslation(translation: Offset(0, 0.7 * (1 - progress)), child: child),
        ),
      );
}

/// The party's full name, with "Connecting…" under it when that takes long.
class _Signature extends StatelessWidget {
  const _Signature({super.key, required this.connecting});

  final bool connecting;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text(
          'Communist Party of India (Marxist)',
          textAlign: TextAlign.center,
          style: TextStyle(color: Color(0xF2FFFFFF), fontSize: 14, height: 1.4, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 2),
        const Text(
          'Kerala State Committee',
          textAlign: TextAlign.center,
          style: TextStyle(color: Color(0xCCFFFFFF), fontSize: 13, height: 1.4),
        ),
        const SizedBox(height: 14),
        Semantics(
          liveRegion: connecting,
          child: AnimatedOpacity(
            opacity: connecting ? 1 : 0,
            duration: const Duration(milliseconds: 400),
            child: const Text(
              'Connecting…',
              style: TextStyle(color: Pal.goldLight, fontSize: 12.5, height: 1.4),
            ),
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

/// Kerala behind the emblem: its districts, a point in each, and the line
/// that joins them from north to south.
class _KeralaPainter extends CustomPainter {
  _KeralaPainter({required this.intro, required this.loop, required this.seconds, required this.quiet})
      : super(repaint: Listenable.merge([intro, loop]));

  final Animation<double> intro;
  final Animation<double> loop;
  final double seconds;

  /// No connection: the line dims.
  final bool quiet;

  @override
  void paint(Canvas canvas, Size size) {
    double at(double from, double to, [Curve c = Curves.easeOut]) =>
        c.transform(((intro.value * seconds - from) / (to - from)).clamp(0.0, 1.0));

    final map = _Map.of(size);
    final line = map.line;

    canvas.saveLayer(Offset.zero & size, Paint());

    final shown = at(0.1, 1.0);
    canvas.drawPath(map.land, Paint()..color = Colors.white.withValues(alpha: 0.045 * shown));
    canvas.drawPath(
      map.land,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..strokeJoin = StrokeJoin.round
        ..color = Colors.white.withValues(alpha: 0.13 * shown),
    );

    final drawn = at(0.3, 1.75, Curves.easeInOutSine);
    final dim = quiet ? 0.45 : 1.0;
    canvas.drawPath(
      line.extractPath(0, line.length * drawn),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..strokeCap = StrokeCap.round
        ..color = Pal.goldLight.withValues(alpha: 0.5 * dim),
    );

    // Each district lights as the line reaches it.
    for (final (p, along) in map.points) {
      final t = ((line.length * drawn - along) / (map.width * 0.16) + 0.1).clamp(0.0, 1.0);
      if (t == 0 || drawn == 0) continue;
      final flare = math.sin(t * math.pi);
      _light(canvas, p, 2.6 + 1.6 * flare, (0.55 + 0.45 * flare) * dim, t);
    }

    // Still connecting: a light runs from north to south, again and again.
    if (loop.value > 0 && !quiet) {
      final t = Curves.easeInOutSine.transform(loop.value);
      final fade = math.sin(loop.value * math.pi);
      final head = line.length * t;
      final tail = math.max(0.0, head - line.length * 0.12);
      canvas.drawPath(
        line.extractPath(tail, head),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8
          ..strokeCap = StrokeCap.round
          ..color = Colors.white.withValues(alpha: 0.75 * fade),
      );
      final pos = line.getTangentForOffset(head)?.position;
      if (pos != null) _light(canvas, pos, 3.4, fade, 1, Colors.white);
    }

    // Room for the emblem and the name: the map steps back behind them.
    final calm = Rect.fromCenter(
      center: Offset(size.width / 2, size.height / 2),
      width: math.min(size.width * 1.02, 430),
      height: 330,
    );
    canvas.drawRect(
      calm,
      Paint()
        ..blendMode = BlendMode.dstOut
        ..shader = RadialGradient(
          colors: [
            Colors.black.withValues(alpha: 0.86 * at(0.3, 1.1)),
            Colors.black.withValues(alpha: 0.7 * at(0.3, 1.1)),
            Colors.transparent,
          ],
          stops: const [0, 0.55, 1],
          transform: _Oval(calm),
        ).createShader(calm),
    );
    canvas.restore();
  }

  void _light(Canvas canvas, Offset p, double r, double strength, double shown, [Color color = Pal.goldLight]) {
    canvas.drawCircle(
      p,
      r * 4,
      Paint()
        ..shader = RadialGradient(
          colors: [color.withValues(alpha: 0.42 * strength * shown), color.withValues(alpha: 0)],
        ).createShader(Rect.fromCircle(center: p, radius: r * 4)),
    );
    canvas.drawCircle(p, r, Paint()..color = color.withValues(alpha: shown * (0.45 + 0.55 * strength)));
  }

  @override
  bool shouldRepaint(_KeralaPainter old) => old.quiet != quiet;
}

/// The map worked out for one screen size, once.
class _Map {
  _Map._(this.size, this.width, this.land, this.line, this.points);

  static _Map? _last;
  static _Map of(Size size) => _last?.size == size ? _last! : _last = _Map._build(size);

  final Size size;
  final double width;
  final Path land;
  final PathMetric line;

  /// Each district's point, and how far along the line it is.
  final List<(Offset, double)> points;

  static _Map _build(Size size) {
    // As large as the screen allows, a little over its sides, clear of the
    // status bar above and the party's name below.
    final width = math.min(size.width * 1.1, size.height * 0.8 * keralaMapAspect);
    final height = width / keralaMapAspect;
    final origin = Offset((size.width - width) / 2, (size.height - height) / 2 - size.height * 0.03);
    Offset place(double x, double y) => origin + Offset(x * width, y * height);

    final land = Path()..fillType = PathFillType.evenOdd;
    for (final r in keralaDistrictRings.values.expand((rings) => rings)) {
      land.addPolygon([for (var i = 0; i < r.length; i += 2) place(r[i], r[i + 1])], true);
    }

    // North to south, through every district, in soft curves.
    final pts = [for (final (x, y) in keralaDistrictCentres.values) place(x, y)]
      ..sort((a, b) => a.dy.compareTo(b.dy));
    final line = Path()..moveTo(pts.first.dx, pts.first.dy);
    final along = [0.0];
    for (var i = 0; i < pts.length - 1; i++) {
      final a = pts[math.max(0, i - 1)], b = pts[i], c = pts[i + 1], d = pts[math.min(pts.length - 1, i + 2)];
      final c1 = b + (c - a) / 8, c2 = c - (d - b) / 8;
      line.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, c.dx, c.dy);
      along.add(line.computeMetrics().first.length);
    }
    return _Map._(size, width, land, line.computeMetrics().first, [
      for (var i = 0; i < pts.length; i++) (pts[i], along[i]),
    ]);
  }
}

/// Stretches a round gradient to fill [box].
class _Oval extends GradientTransform {
  const _Oval(this.box);

  final Rect box;

  @override
  Matrix4 transform(Rect bounds, {TextDirection? textDirection}) {
    // RadialGradient's radius is half the shorter side.
    final short = math.min(box.width, box.height);
    return Matrix4.identity()
      ..translateByDouble(box.center.dx, box.center.dy, 0, 1)
      ..scaleByDouble(box.width / short, box.height / short, 1, 1)
      ..translateByDouble(-box.center.dx, -box.center.dy, 0, 1);
  }
}
