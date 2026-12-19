import 'package:flutter/material.dart';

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

  /// The red star of the SFI flag, before a card's first line. Nothing for DYFI.
  Widget mark({double size = 16}) => light
      ? Padding(
          padding: const EdgeInsets.only(right: 6),
          child: Icon(Icons.star_rounded, color: sfiRed, size: size),
        )
      : const SizedBox.shrink();
}
