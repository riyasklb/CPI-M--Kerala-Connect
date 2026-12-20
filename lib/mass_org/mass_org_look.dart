import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'mass_org_logos.dart';

import '../home/party_style.dart';

// How a DYFI or SFI screen looks.
//
// DYFI: party red, its big cards filled with red.
// SFI: its flag — white with a red star and red words. Big cards are white
// with a red border, a red star and dark red words, so SFI is easy to tell
// from DYFI and the party without using a colour that isn't SFI's.

const Color sfiRed = Color(0xFFD32F2F);

class MoLook {
  const MoLook._(this.light, this.accent);

  factory MoLook.of(String orgId) => orgId == 'sfi' ? const MoLook._(true, sfiRed) : const MoLook._(false, Pal.red);

  /// From a screen's accent colour (SFI red or party red).
  factory MoLook.ofColor(Color accent) => accent == sfiRed ? const MoLook._(true, sfiRed) : MoLook._(false, accent);

  /// White cards (SFI) rather than filled ones (DYFI).
  final bool light;

  /// Buttons, tabs, marks.
  final Color accent;

  static const Color _ink = Color(0xFF5C1212);
  static const Color _soft = Color(0xFFA32D2D);
  static const Color _tint = Color(0xFFFCEBEB);

  /// A big card: the committee card, the next programme, this month.
  BoxDecoration hero({double radius = 22, bool shadow = true}) => light
      ? BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: sfiRed.withValues(alpha: 0.55), width: 1.4),
          boxShadow: shadow ? Pal.soft : null,
        )
      : BoxDecoration(
          gradient: LinearGradient(
            colors: [accent, Color.lerp(accent, Colors.black, 0.3)!],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(radius),
          boxShadow: shadow ? Pal.soft : null,
        );

  /// A full-width band with no corners (profile header, posters).
  BoxDecoration band() => light
      ? const BoxDecoration(
          color: Colors.white,
          border: Border(bottom: BorderSide(color: sfiRed, width: 3)),
        )
      : BoxDecoration(
          gradient: LinearGradient(
            colors: [accent, Color.lerp(accent, Colors.black, 0.35)!],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        );

  /// Main words on a big card.
  Color get ink => light ? _ink : Colors.white;

  /// Second line on a big card.
  Color get soft => light ? _soft : Colors.white.withValues(alpha: 0.86);

  /// Boxes and chips inside a big card.
  Color get tint => light ? _tint : Colors.white.withValues(alpha: 0.15);

  /// Numbers, bars and icons on a big card.
  Color get strong => light ? sfiRed : Colors.white;

  /// A chosen button on a big card, and its words.
  Color get chosenFill => light ? sfiRed : Colors.white;
  Color get chosenInk => light ? Colors.white : accent;

  /// The SFI flag before a card's first line. Nothing for DYFI.
  Widget mark({double size = 18}) => light
      ? Padding(
          padding: const EdgeInsets.only(right: 6),
          child: MoLogo.sfi(height: size),
        )
      : const SizedBox.shrink();
}

/// The SFI flag as a small emblem: a white flag with a red star on a pole.
/// [onColor] draws it in white for a red badge; otherwise the flag has a red
/// edge and a dark pole, for white cards.
class SfiEmblem extends StatelessWidget {
  const SfiEmblem({super.key, this.size = 24, this.onColor = false});

  final double size;
  final bool onColor;

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: size,
        child: CustomPaint(painter: _SfiFlagPainter(onColor: onColor)),
      );
}

class _SfiFlagPainter extends CustomPainter {
  const _SfiFlagPainter({required this.onColor});

  final bool onColor;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final pole = onColor ? Colors.white : const Color(0xFF5C1212);
    // Pole and knob.
    canvas.drawLine(
      Offset(0.16 * s, 0.12 * s),
      Offset(0.16 * s, 0.94 * s),
      Paint()
        ..color = pole
        ..strokeWidth = 0.09 * s
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(Offset(0.16 * s, 0.08 * s), 0.065 * s, Paint()..color = pole);
    // The flag, waving.
    final flag = Path()
      ..moveTo(0.2 * s, 0.14 * s)
      ..cubicTo(0.4 * s, 0.02 * s, 0.68 * s, 0.3 * s, 0.95 * s, 0.14 * s)
      ..lineTo(0.95 * s, 0.64 * s)
      ..cubicTo(0.68 * s, 0.8 * s, 0.4 * s, 0.52 * s, 0.2 * s, 0.64 * s)
      ..close();
    canvas.drawPath(flag, Paint()..color = Colors.white);
    if (!onColor) {
      canvas.drawPath(
        flag,
        Paint()
          ..color = sfiRed
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.06 * s
          ..strokeJoin = StrokeJoin.round,
      );
    }
    // The red star at the top left of the flag.
    canvas.drawPath(_star(Offset(0.42 * s, 0.3 * s), 0.14 * s, 0.058 * s), Paint()..color = sfiRed);
  }

  static Path _star(Offset c, double outer, double inner) {
    final p = Path();
    for (var i = 0; i < 10; i++) {
      final r = i.isEven ? outer : inner;
      final a = -math.pi / 2 + i * math.pi / 5;
      final pt = Offset(c.dx + r * math.cos(a), c.dy + r * math.sin(a));
      if (i == 0) {
        p.moveTo(pt.dx, pt.dy);
      } else {
        p.lineTo(pt.dx, pt.dy);
      }
    }
    return p..close();
  }

  @override
  bool shouldRepaint(_SfiFlagPainter old) => old.onColor != onColor;
}

/// The organisation's own logo: SFI's red "SFI" with the star, DYFI's
/// "DYFI KERALA" wordmark (white letters on dark backgrounds, dark on light).
class MoLogo extends StatelessWidget {
  const MoLogo({super.key, required this.orgId, this.height = 28, this.onDark = false});

  /// Just the SFI logo, at a height.
  const MoLogo.sfi({super.key, this.height = 28})
      : orgId = 'sfi',
        onDark = false;

  final String orgId;
  final double height;
  final bool onDark;

  @override
  Widget build(BuildContext context) => Image.memory(
        orgId == 'sfi' ? sfiLogoBytes : (onDark ? dyfiLogoOnDarkBytes : dyfiLogoOnLightBytes),
        height: height,
        gaplessPlayback: true,
        filterQuality: FilterQuality.medium,
      );
}
