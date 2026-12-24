import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;

import '../l10n/l10n.dart';
import 'party_style.dart' show PartyEmblem;

// The new look (December 2026), first on Home and on the Voters page of a
// branch or booth: white pages, one deep red block for the most important
// thing on the screen, Instrument Serif for titles and big numbers, thin
// lines in place of cards, round white or black buttons. The other tabs
// still use party_style.dart (Pal) until they are moved over.

class Lx {
  Lx._();

  static const Color page = Color(0xFFFFFFFF);
  static const Color ink = Color(0xFF141212);
  static const Color muted = Color(0xFF6B6664);
  static const Color faint = Color(0xFF8A8583);
  static const Color line = Color(0xFFECE9E7);
  static const Color soft = Color(0xFFD9D5D3);
  static const Color red = Color(0xFFA8121A);

  /// The quieter words on the red block.
  static const Color tint = Color(0xFFF3D9DA);

  /// Thin lines and "not yet" marks on the red block.
  static const Color redLine = Color(0xFFC4555B);

  static const String serifFont = 'InstrumentSerif';

  /// Fraunces until the new font is in the build; then Malayalam.
  static const List<String> serifFallback = ['Fraunces', 'NotoSerifMalayalam', 'NotoSansMalayalam'];

  /// Titles and big numbers. One weight only: the font has no bold.
  static TextStyle serif(double size,
          {Color color = ink, bool italic = false, double height = 1.05, double spacing = -0.3}) =>
      TextStyle(
        fontFamily: serifFont,
        fontFamilyFallback: serifFallback,
        fontSize: size,
        fontWeight: FontWeight.w400,
        fontStyle: italic ? FontStyle.italic : FontStyle.normal,
        color: color,
        height: height,
        letterSpacing: spacing,
      );

  static const Widget chevron = Icon(Icons.chevron_right_rounded, size: 20, color: faint);
}

/// The one red block of a screen.
class LxHero extends StatelessWidget {
  const LxHero({super.key, required this.child, this.padding = const EdgeInsets.all(24)});

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Container(
        padding: padding,
        decoration: BoxDecoration(color: Lx.red, borderRadius: BorderRadius.circular(24)),
        child: child,
      );
}

enum LxFill { white, black, line, onRed }

/// A round-ended button. [wide]: the one main action, across the block.
class LxButton extends StatelessWidget {
  const LxButton(
    this.label, {
    super.key,
    required this.onTap,
    this.fill = LxFill.line,
    this.wide = false,
    this.raw = false,
    this.icon,
    this.height,
  });

  final String label;
  final VoidCallback? onTap;
  final LxFill fill;
  final bool wide;

  /// The label carries a name: not to be translated.
  final bool raw;
  final IconData? icon;
  final double? height;

  @override
  Widget build(BuildContext context) {
    final (Color bg, Color fg, BorderSide side) = switch (fill) {
      LxFill.white => (Colors.white, Lx.ink, BorderSide.none),
      LxFill.black => (Lx.ink, Colors.white, BorderSide.none),
      LxFill.line => (Colors.white, Lx.ink, const BorderSide(color: Lx.ink)),
      LxFill.onRed => (Colors.transparent, Colors.white, const BorderSide(color: Colors.white)),
    };
    final style = TextStyle(color: fg, fontSize: wide ? 16 : 14.5, fontWeight: FontWeight.w600);
    return Opacity(
      opacity: onTap == null ? 0.55 : 1,
      child: Material(
        color: bg,
        shape: StadiumBorder(side: side),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            height: height ?? (wide ? 54 : 44),
            padding: EdgeInsets.symmetric(horizontal: wide ? 18 : 20),
            alignment: wide ? Alignment.center : null,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (icon != null) ...[Icon(icon, size: 18, color: fg), const SizedBox(width: 6)],
                Flexible(
                  child: raw
                      ? m.Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: style)
                      : Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: style),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The name of a tab at the top of its page, with one plain line under it.
class LxPageTitle extends StatelessWidget {
  const LxPageTitle({super.key, required this.title, this.subtitle = '', this.trailing});

  final String title;

  /// Already in the reader's language.
  final String subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 14, 12, 24),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: Lx.serif(46, height: 1.0, spacing: -0.5)),
                  if (subtitle.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    m.Text(subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Lx.muted, fontSize: 14.5, height: 1.35)),
                  ],
                ],
              ),
            ),
            if (trailing != null) trailing! else const SizedBox(width: 12),
          ],
        ),
      );
}

/// A section's name, with an optional red link on the right.
class LxTitle extends StatelessWidget {
  const LxTitle(this.title, {super.key, this.action, this.onAction});

  final String title;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Expanded(child: Text(title, style: Lx.serif(30, height: 1.1))),
          if (action != null)
            InkWell(
              onTap: onAction,
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                child: Text(action!, style: const TextStyle(color: Lx.red, fontSize: 14.5, fontWeight: FontWeight.w600)),
              ),
            ),
        ],
      );
}

/// A big number with a word in italics beside it, on one line of type, and a
/// small line under the word. On the red block by default.
class LxBigFigure extends StatelessWidget {
  const LxBigFigure({
    super.key,
    required this.figure,
    required this.word,
    this.line = '',
    this.size = 120,
    this.color = Colors.white,
    this.soft = Lx.tint,
  });

  /// All three are shown as given (already in the reader's language).
  final String figure;
  final String word;
  final String line;
  final double size;
  final Color color;
  final Color soft;

  @override
  Widget build(BuildContext context) => Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.bottomLeft,
              child: m.Text(figure, maxLines: 1, style: Lx.serif(size, color: color, height: 1.0, spacing: -2)),
            ),
          ),
          const SizedBox(width: 14),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 176),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                m.Text(word, style: Lx.serif(32, color: color, italic: true, height: 1.0)),
                if (line.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  m.Text(line, style: TextStyle(color: soft, fontSize: 13.5, height: 1.35)),
                ],
              ],
            ),
          ),
        ],
      );
}

/// Two or three numbers in a row, each with a word under it.
class LxStats extends StatelessWidget {
  const LxStats(this.items, {super.key, this.onRed = false, this.rule = true, this.onTap});

  /// Number and word, shown as given.
  final List<(String, String)> items;
  final bool onRed;

  /// A thin line above.
  final bool rule;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final row = Container(
      padding: EdgeInsets.only(top: rule ? 18 : 0),
      decoration: rule
          ? BoxDecoration(border: Border(top: BorderSide(color: onRed ? Lx.redLine : Lx.line)))
          : null,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (i, (value, label)) in items.indexed) ...[
            if (i > 0) const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: m.Text(value,
                        maxLines: 1, style: Lx.serif(36, color: onRed ? Colors.white : Lx.ink, height: 1.0)),
                  ),
                  const SizedBox(height: 5),
                  m.Text(label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: onRed ? Lx.tint : Lx.muted, fontSize: 13, height: 1.3)),
                ],
              ),
            ),
          ],
        ],
      ),
    );
    return onTap == null ? row : GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap, child: row);
  }
}

/// One line of a list: a name, what waits there on the right, an arrow.
class LxRow extends StatelessWidget {
  const LxRow({super.key, required this.title, this.meta = '', this.alert = false, this.last = false, required this.onTap});

  final String title;

  /// Shown as given.
  final String meta;

  /// Something waits: the right side in red.
  final bool alert;
  final bool last;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 60),
          decoration: last ? null : const BoxDecoration(border: Border(bottom: BorderSide(color: Lx.line))),
          child: Row(
            children: [
              Expanded(
                child: Text(title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Lx.ink, fontSize: 16, fontWeight: FontWeight.w500)),
              ),
              if (meta.isNotEmpty) ...[
                const SizedBox(width: 12),
                // Not flexible: the name takes what is left, so the arrow
                // stays at the right edge.
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 170),
                  child: m.Text(meta,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          color: alert ? Lx.red : Lx.muted,
                          fontSize: 14.5,
                          fontWeight: alert ? FontWeight.w600 : FontWeight.w400)),
                ),
              ],
              const SizedBox(width: 6),
              Lx.chevron,
            ],
          ),
        ),
      );
}

/// One thing that waits: a number or a day on the left, what it is, and its
/// one button on the right.
class LxFigRow extends StatelessWidget {
  const LxFigRow({
    super.key,
    required this.figure,
    this.caption = '',
    required this.title,
    this.subtitle = '',
    this.trailing,
    this.below,
    this.onTap,
    this.alert = false,
    this.last = false,
  });

  /// Shown as given.
  final String figure;
  final String caption;
  final String title;

  /// Shown as given.
  final String subtitle;
  final Widget? trailing;

  /// Under the words: answer buttons.
  final Widget? below;
  final VoidCallback? onTap;

  /// Late: the caption in red.
  final bool alert;
  final bool last;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 18),
          decoration: last ? null : const BoxDecoration(border: Border(bottom: BorderSide(color: Lx.line))),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  SizedBox(
                    width: 62,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: m.Text(figure, maxLines: 1, style: Lx.serif(32, height: 1.0)),
                        ),
                        if (caption.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(caption,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  color: alert ? Lx.red : Lx.muted,
                                  fontSize: 12.5,
                                  fontWeight: alert ? FontWeight.w600 : FontWeight.w400)),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Lx.ink, fontSize: 16, fontWeight: FontWeight.w600, height: 1.25)),
                        if (subtitle.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          m.Text(subtitle,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Lx.muted, fontSize: 13.5, height: 1.3)),
                        ],
                      ],
                    ),
                  ),
                  if (trailing != null) ...[const SizedBox(width: 12), trailing!],
                ],
              ),
              if (below != null) Padding(padding: const EdgeInsets.only(left: 78, top: 14), child: below),
            ],
          ),
        ),
      );
}

/// The members' bottom bar: flat and white, thin icons, the open tab in red.
class LxNavBar extends StatelessWidget {
  const LxNavBar({super.key, required this.tabs, required this.selected, required this.onTap});

  final List<String> tabs;
  final int selected;
  final ValueChanged<int> onTap;

  static IconData _icon(String tab) => switch (tab) {
        'Home' => Icons.home_outlined,
        'Voters' => Icons.how_to_vote_outlined,
        'Study' => Icons.menu_book_outlined,
        'Media' => Icons.campaign_outlined,
        _ => Icons.account_tree_outlined,
      };

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white,
        child: Container(
        padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
        decoration: const BoxDecoration(border: Border(top: BorderSide(color: Lx.line))),
        child: SizedBox(
          height: 62,
          child: Row(
            children: [
              for (final (i, tab) in tabs.indexed)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: i == selected,
                    child: InkResponse(
                      onTap: () => onTap(i),
                      radius: 40,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          SizedBox(
                            height: 26,
                            child: Center(
                              child: tab == 'Party'
                                  ? PartyEmblem(size: 25, color: i == selected ? Lx.red : Lx.muted)
                                  : Icon(_icon(tab), size: 25, color: i == selected ? Lx.red : Lx.muted),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(tab,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  color: i == selected ? Lx.red : Lx.muted,
                                  fontSize: 11.5,
                                  height: 1.1,
                                  fontWeight: i == selected ? FontWeight.w600 : FontWeight.w500)),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        ),
      );
}
