import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../l10n/l10n.dart';

/// Colour of the phone's own launch screen (iOS LaunchScreen and Android
/// launch_background). The splash starts in exactly this colour so the
/// switch from the native screen to Flutter can't be seen.
const Color splashNativeRed = Color(0xFFB00909);

/// The first screen: the party emblem on plain red, the name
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

  /// Drives the loading bar.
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
    final title = _phase(1.0, 1.6);
    final tagline = _phase(1.35, 1.95);
    final status = _phase(1.6, 2.2);

    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned(
          left: centre.dx - emblemWidth / 2,
          top: centre.dy - emblemWidth * 379 / 480 / 2,
          width: emblemWidth,
          child: Image.asset(
              'assets/images/cpim_emblem.png',
              width: emblemWidth,
              filterQuality: FilterQuality.medium,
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
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1,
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

