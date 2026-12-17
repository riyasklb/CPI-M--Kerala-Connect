import 'dart:math' as math;

import 'package:flutter/material.dart' hide Text;

import '../l10n/l10n.dart';

// The app's look, shared by Home and the module tabs (Party, Voters, Study,
// Media): white pages, white cards with a fine edge and a soft shadow, serif headings,
// party red for the emblem, headers, section marks and what needs attention,
// and a red wave along the bottom.

class Pal {
  Pal._();

  /// The page behind everything.
  static const Color page = Color(0xFFFFFFFF);

  /// Cards and sheets.
  static const Color paper = Color(0xFFFFFFFF);

  /// The fine edge that lifts a white card off the white page.
  static const Color edge = Color(0xFFEFE8E4);

  /// Boxes, chips and picture placeholders inside a card.
  static const Color cream = Color(0xFFF7F3F1);
  static const Color line = Color(0xFFEBDDD2);
  static const Color ink = Color(0xFF17110F);
  static const Color inkSoft = Color(0xFF3E3430);
  static const Color muted = Color(0xFF6F625B);
  static const Color red = Color(0xFFB3121B);
  static const Color redDeep = Color(0xFF7E0A0F);
  static const Color redSoft = Color(0xFFF7E3DF);
  static const Color gold = Color(0xFFC0892F);
  static const Color goldLight = Color(0xFFE9BE72);
  static const Color goldSoft = Color(0xFFF6E8D3);

  /// Deep party red for the one strong card on a screen.
  static const LinearGradient hero = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF6E070C), Color(0xFF960C13), Color(0xFFC21A22)],
  );

  /// Module colours, used on small icons.
  static const Color party = Color(0xFFB3121B);
  static const Color voters = Color(0xFF2F5F7E);
  static const Color study = Color(0xFF8A6526);
  static const Color media = Color(0xFF9B1C3C);

  static List<BoxShadow> get soft => [
        BoxShadow(color: const Color(0xFF7A3A2A).withValues(alpha: 0.08), blurRadius: 26, offset: const Offset(0, 11)),
      ];

  /// The heading font, for a const TextStyle; elsewhere use [serif].
  static const String serifFont = 'Fraunces';
  static const List<String> serifFallback = ['NotoSerifMalayalam', 'NotoSansMalayalam'];

  /// The plain font, for a line under a page title (titles set the serif).
  static const String sansFont = 'Inter';
  static const List<String> sansFallback = ['NotoSansMalayalam'];

  // One set of text rules for every tab (as on Home and Study):
  //   page title  serif 32 w600        section     serif 20.5 w600
  //   tile        serif 18 w600        card title  serif 15-18 w600
  //   row title   Inter 14-15 w600     line under  Inter 12.5 w400
  //   big number  Inter 17+ w700       nothing heavier than w700

  /// Serif for headings, in English and Malayalam.
  static TextStyle serif({double size = 20, Color color = ink, FontWeight weight = FontWeight.w600, double? height}) =>
      TextStyle(
        fontFamily: serifFont,
        fontFamilyFallback: serifFallback,
        fontSize: size,
        fontWeight: weight,
        color: color,
        height: height,
        letterSpacing: -0.3,
      );

  /// Big numbers: always in the plain font (a date's day keeps the serif).
  static TextStyle number({double size = 22, Color color = ink, double? height}) =>
      TextStyle(fontSize: size, fontWeight: FontWeight.w700, color: color, height: height);

  /// Small spaced capitals for labels ("NEXT MEETING", "BRANCH").
  static TextStyle eyebrow({Color color = muted, double size = 10.5}) => TextStyle(
        color: color,
        fontSize: size,
        fontWeight: FontWeight.w600,
        letterSpacing: 1.8,
      );
}

/// The hammer, sickle and star, in any colour (from the white emblem PNG).
class PartyEmblem extends StatelessWidget {
  const PartyEmblem({super.key, this.size = 28, this.color = Pal.red});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      'assets/images/cpim_emblem.png',
      width: size,
      height: size * 379 / 480,
      color: color,
      colorBlendMode: BlendMode.srcIn,
      filterQuality: FilterQuality.medium,
    );
  }
}

/// A five-pointed star, drawn.
class PartyStar extends StatelessWidget {
  const PartyStar({super.key, this.size = 12, this.color = Pal.red});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _StarPainter(color));
}

class _StarPainter extends CustomPainter {
  _StarPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    final path = Path();
    for (var i = 0; i < 10; i++) {
      final rad = (i.isEven ? r : r * 0.42);
      final a = -1.5708 + i * 0.6283185;
      final p = c + Offset(rad * math.cos(a), rad * math.sin(a));
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    path.close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_StarPainter old) => old.color != color;
}

/// Section title: a short red bar, a serif heading, and an optional red
/// link on the right ("See all →").
class StarTitle extends StatelessWidget {
  const StarTitle(this.title, {super.key, this.action, this.onAction});

  final String title;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 3.5,
          height: 20,
          decoration: BoxDecoration(color: Pal.red, borderRadius: BorderRadius.circular(2)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: Pal.serif(size: 20.5)),
        ),
        if (action != null)
          InkWell(
            onTap: onAction,
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(action!, style: const TextStyle(color: Pal.red, fontWeight: FontWeight.w600, fontSize: 13)),
                  const SizedBox(width: 4),
                  const Icon(Icons.chevron_right_rounded, size: 19, color: Pal.red),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// White card with a soft warm shadow.
class PaperCard extends StatelessWidget {
  const PaperCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(16),
    this.radius = 22,
    this.color = Pal.paper,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(borderRadius: r, boxShadow: Pal.soft),
      child: Material(
        color: color,
        borderRadius: r,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            padding: padding,
            decoration: BoxDecoration(borderRadius: r, border: Border.all(color: Pal.edge)),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// An icon on a soft disc of the module's colour.
class ModuleBadge extends StatelessWidget {
  const ModuleBadge({super.key, this.icon, this.emblem = false, required this.color, this.size = 42});

  final IconData? icon;
  final bool emblem;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(shape: BoxShape.circle, color: color.withValues(alpha: 0.13)),
      child: emblem ? PartyEmblem(size: size * 0.56, color: color) : Icon(icon, color: color, size: size * 0.52),
    );
  }
}

/// A small round chevron: soft red on light cards, outlined on red ones.
class ChevronDot extends StatelessWidget {
  const ChevronDot({super.key, this.onDark = false, this.size = 30, this.icon = Icons.chevron_right_rounded});

  final bool onDark;
  final double size;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: onDark ? Colors.transparent : Pal.redSoft.withValues(alpha: 0.7),
        border: onDark ? Border.all(color: Colors.white.withValues(alpha: 0.75), width: 1.2) : null,
      ),
      child: Icon(icon, color: onDark ? Colors.white : Pal.red, size: size * 0.6),
    );
  }
}

/// A tile for one module or action: icon, chevron, serif title, one line,
/// a count when something waits, and an optional faint sketch.
class ModuleTile extends StatelessWidget {
  const ModuleTile({
    super.key,
    this.icon,
    this.emblem = false,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.count = 0,
    this.alert = false,
    this.sketch,
    this.wide = false,
  });

  final IconData? icon;
  final bool emblem;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final int count;

  /// Show the subtitle in red (something waits).
  final bool alert;

  /// A soft drawing tucked into the lower right corner (an asset path).
  final String? sketch;

  /// One tile on a row of its own: the icon beside the words, as the Voters
  /// card on Home. [TileGrid] does this for a tile left over.
  final bool wide;

  ModuleTile asWide() => ModuleTile(
        key: key,
        icon: icon,
        emblem: emblem,
        title: title,
        subtitle: subtitle,
        onTap: onTap,
        count: count,
        alert: alert,
        sketch: sketch,
        wide: true,
      );

  Widget get _corner => count > 0
      ? Container(
          constraints: const BoxConstraints(minWidth: 24),
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
          decoration: BoxDecoration(color: Pal.red, borderRadius: BorderRadius.circular(20)),
          child: Text(count > 99 ? '99+' : '$count',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 11.5)),
        )
      : const ChevronDot();

  Widget get _name => tr(title).contains(' ')
      ? Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: Pal.serif(size: 18, height: 1.2))
      // One long word gets a little smaller instead of breaking.
      : FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(title, maxLines: 1, style: Pal.serif(size: 18, height: 1.2)),
        );

  Widget get _line => Text(subtitle,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: alert ? Pal.red : Pal.inkSoft,
        fontSize: 12.5,
        height: 1.3,
        fontWeight: alert ? FontWeight.w600 : FontWeight.w400,
      ));

  Widget _drawing({required double right, required double bottom, required double width, required double height}) =>
      Positioned(
        right: right,
        bottom: bottom,
        width: width,
        height: height,
        child: IgnorePointer(
          child: Opacity(
            opacity: 0.62,
            child: Image.asset(
              sketch!,
              fit: BoxFit.contain,
              alignment: Alignment.bottomRight,
              cacheWidth: 280,
              errorBuilder: (_, __, ___) => const SizedBox.shrink(),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final badge = ModuleBadge(icon: icon, emblem: emblem, color: Pal.red, size: 42);
    return PaperCard(
      onTap: onTap,
      padding: EdgeInsets.zero,
      radius: 20,
      child: Stack(
        children: [
          if (sketch != null)
            wide
                ? _drawing(right: 50, bottom: -8, width: 74, height: 62)
                : _drawing(right: 0, bottom: -8, width: 74, height: 62),
          Padding(
            padding: EdgeInsets.fromLTRB(14, 14, 12, wide ? 14 : 16),
            child: wide
                ? Row(
                    children: [
                      badge,
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [_name, const SizedBox(height: 2), _line],
                        ),
                      ),
                      SizedBox(width: sketch == null ? 10 : 80),
                      _corner,
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [badge, const Spacer(), _corner],
                      ),
                      const SizedBox(height: 14),
                      _name,
                      const SizedBox(height: 2),
                      // Clear of the drawing.
                      Padding(padding: EdgeInsets.only(right: sketch == null ? 0 : 44), child: _line),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

/// Two tiles per row; one left over takes the whole row.
class TileGrid extends StatelessWidget {
  const TileGrid({super.key, required this.children, this.gap = 12});

  final List<Widget> children;
  final double gap;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i += 2) {
      if (i + 1 == children.length) {
        final last = children[i];
        rows.add(last is ModuleTile ? last.asWide() : last);
        break;
      }
      rows.add(IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: children[i]),
            SizedBox(width: gap),
            Expanded(child: children[i + 1]),
          ],
        ),
      ));
      if (i + 2 < children.length) rows.add(SizedBox(height: gap));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows);
  }
}

/// The less used pages as one quiet list: icon, name, one line, arrow.
/// Keeps a tab to a few tiles with pictures (as on Study).
class ModuleList extends StatelessWidget {
  const ModuleList({super.key, required this.items});

  /// The same data as the tiles; the drawings are not shown.
  final List<ModuleTile> items;

  @override
  Widget build(BuildContext context) {
    return PaperCard(
      padding: EdgeInsets.zero,
      radius: 20,
      child: Column(
        children: [
          for (final (i, t) in items.indexed) ...[
            if (i > 0) const Divider(height: 1, thickness: 0.6, indent: 66, color: Pal.line),
            InkWell(
              onTap: t.onTap,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 13, 12, 13),
                child: Row(
                  children: [
                    ModuleBadge(icon: t.icon, emblem: t.emblem, color: Pal.red, size: 38),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(t.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Pal.ink, fontSize: 14.5, fontWeight: FontWeight.w600)),
                          const SizedBox(height: 1),
                          Text(t.subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: t.alert ? Pal.red : Pal.muted, fontSize: 12.5)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    t.count > 0 ? t._corner : const Icon(Icons.chevron_right_rounded, size: 22, color: Pal.red),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Page header for the module tabs, the same as on Study: the emblem and
/// "CPI(M) KERALA", a serif title, a short red rule and a line in italics, with the party flag fading in on the
/// right and an optional round action (search) over it.
class LightHeader extends StatelessWidget {
  const LightHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.color = Pal.red,
    this.trailing,
    this.illustration = 'assets/images/home/hero_flag.webp',
  });

  final String title;
  final String? subtitle;

  /// Kept for older callers; the header always shows the emblem.
  final IconData? icon;
  final Color color;
  final Widget? trailing;
  final String? illustration;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final width = MediaQuery.sizeOf(context).width;
    final canPop = Navigator.of(context).canPop();
    return SizedBox(
      height: top + 196,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (illustration != null)
            Positioned(
              right: -width * 0.12,
              top: top - 6,
              width: width * 0.70,
              child: ShaderMask(
                blendMode: BlendMode.dstIn,
                shaderCallback: (r) => const LinearGradient(
                  colors: [Color(0x00000000), Color(0xAA000000), Color(0xFF000000)],
                  stops: [0.0, 0.35, 0.6],
                ).createShader(r),
                child: ShaderMask(
                  blendMode: BlendMode.dstIn,
                  shaderCallback: (r) => const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xFF000000), Color(0xFF000000), Color(0x00000000)],
                    stops: [0.0, 0.70, 1.0],
                  ).createShader(r),
                  child: Opacity(opacity: 0.9, child: Image.asset(illustration!, fit: BoxFit.contain)),
                ),
              ),
            ),
          Positioned(
            left: canPop ? 10 : 20,
            top: top + 12,
            right: width * 0.36,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (canPop) ...[
                      HairlineButton(icon: Icons.arrow_back_rounded, size: 36, onTap: () => Navigator.of(context).maybePop()),
                      const SizedBox(width: 10),
                    ],
                    const PartyEmblem(size: 28),
                    const SizedBox(width: 10),
                    Container(width: 1.2, height: 24, color: Pal.red.withValues(alpha: 0.8)),
                    const SizedBox(width: 10),
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text('CPI(M) KERALA', maxLines: 1, style: Pal.eyebrow(color: Pal.inkSoft, size: 10)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(title, maxLines: 1, style: Pal.serif(size: 32, height: 1.05)),
                ),
                const SizedBox(height: 10),
                Container(width: 30, height: 2, color: Pal.red),
                if (subtitle != null) ...[
                  const SizedBox(height: 10),
                  Text(subtitle!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Pal.serif(size: 12.5, color: Pal.inkSoft, weight: FontWeight.w400)
                          .copyWith(fontStyle: FontStyle.italic, letterSpacing: 0)),
                ],
              ],
            ),
          ),
          if (trailing != null) Positioned(right: 18, top: top + 130, child: trailing!),
        ],
      ),
    );
  }
}

/// A round white button with a soft shadow, with an optional count.
class HairlineButton extends StatelessWidget {
  const HairlineButton({super.key, required this.icon, required this.onTap, this.badge = 0, this.tooltip, this.size = 46});

  final IconData icon;
  final VoidCallback onTap;
  final int badge;
  final String? tooltip;
  final double size;

  @override
  Widget build(BuildContext context) {
    final button = DecoratedBox(
      decoration: BoxDecoration(shape: BoxShape.circle, boxShadow: Pal.soft),
      child: Material(
        color: Colors.white,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: size,
            height: size,
            child: Badge(
              isLabelVisible: badge > 0,
              label: Text(badge > 99 ? '99+' : '$badge'),
              backgroundColor: Pal.red,
              offset: const Offset(-6, 6),
              alignment: Alignment.topRight,
              child: Center(child: Icon(icon, size: size * 0.48, color: Pal.ink)),
            ),
          ),
        ),
      ),
    );
    return tooltip == null ? button : Tooltip(message: tooltip!, child: button);
  }
}

/// The page behind a module tab: white, a red wave along the bottom
/// (behind the bottom bar) and a band that keeps the status bar readable.
class RedWavePage extends StatelessWidget {
  const RedWavePage({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(color: Pal.page),
      child: Stack(
        children: [
          const Positioned(left: 0, right: 0, bottom: 0, height: 70, child: RedWave()),
          Positioned.fill(child: child),
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: MediaQuery.paddingOf(context).top,
            child: const ColoredBox(color: Color(0xF5FFFFFF)),
          ),
        ],
      ),
    );
  }
}

/// A soft red wave along the bottom of the screen.
class RedWave extends StatelessWidget {
  const RedWave({super.key});

  @override
  Widget build(BuildContext context) => const CustomPaint(painter: _WavePainter());
}

class _WavePainter extends CustomPainter {
  const _WavePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final back = Path()
      ..moveTo(0, h * 0.62)
      ..cubicTo(w * 0.30, h * 0.30, w * 0.62, h * 0.95, w, h * 0.18)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(back, Paint()..color = Pal.red.withValues(alpha: 0.18));
    final front = Path()
      ..moveTo(0, h * 0.82)
      ..cubicTo(w * 0.35, h * 0.55, w * 0.70, h * 1.05, w, h * 0.45)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(
      front,
      Paint()..shader = const LinearGradient(colors: [Color(0xFFC8232A), Pal.redDeep]).createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(_WavePainter oldDelegate) => false;
}

/// Opens a tab-style screen (one that draws its own header) as a page,
/// with a back button supplied by its header.
void openAsPage(BuildContext context, Widget screen, {Color background = Pal.page}) {
  Navigator.of(context).push(MaterialPageRoute<void>(
    builder: (_) => Scaffold(backgroundColor: background, body: screen),
  ));
}
