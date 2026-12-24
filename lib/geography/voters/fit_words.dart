import 'package:flutter/material.dart';

/// How wide each word is and one size for all of them, for tabs and switches:
/// long Malayalam words must not make one tab smaller than the next.
class FitWords {
  const FitWords(this.widths, this.scale);

  /// Of each word, at [scale].
  final List<double> widths;

  /// 1 when all words fit in the room, else smaller: the same for every word.
  final double scale;

  double get total => widths.fold(0, (a, b) => a + b);

  /// [words] as they are shown (already in the app's language), in [style],
  /// side by side in [room].
  static FitWords of(BuildContext context, List<String> words, TextStyle style, double room) {
    final base = DefaultTextStyle.of(context).style.merge(style);
    final scaler = MediaQuery.textScalerOf(context);
    final locale = Localizations.maybeLocaleOf(context);
    final widths = <double>[];
    for (final w in words) {
      final tp = TextPainter(
        text: TextSpan(text: w, style: base),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
        locale: locale,
        maxLines: 1,
      )..layout();
      // One more, so rounding never wraps a word.
      widths.add(tp.width.ceilToDouble() + 1);
      tp.dispose();
    }
    final all = widths.fold<double>(0, (a, b) => a + b);
    final scale = all <= room || all == 0 ? 1.0 : room / all;
    return FitWords([for (final w in widths) w * scale], scale);
  }
}
