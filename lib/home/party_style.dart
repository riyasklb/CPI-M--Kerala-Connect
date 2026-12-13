import 'dart:math' as math;

import 'package:flutter/material.dart' hide Text;

import '../l10n/l10n.dart';

// The app's look: warm ivory, white paper cards drawn with a hairline,
// deep ink type, serif headings, and the party red kept for the emblem and
// for what needs attention. Gold appears only in small details.
// Shared by Home and the module tabs (Party, Voters, Study, Media).

class Pal {
  Pal._();

  static const Color ivory = Color(0xFFF5F0E8);
  static const Color paper = Color(0xFFFFFDF9);
  static const Color cream = Color(0xFFF0E9DD);
  static const Color line = Color(0xFFE6DCCB);
  static const Color ink = Color(0xFF1A1412);
  static const Color inkSoft = Color(0xFF3B302B);
  static const Color muted = Color(0xFF857A70);
  static const Color red = Color(0xFFB3121B);
  static const Color redSoft = Color(0xFFF8E9E6);
  static const Color gold = Color(0xFFA98142);
  static const Color goldLight = Color(0xFFD9B878);
  static const Color goldSoft = Color(0xFFF3EAD8);

  /// Deep oxblood for the one dark card on a screen.
  static const LinearGradient hero = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF1E1513), Color(0xFF2E1916), Color(0xFF4A1A16)],
  );

  /// Module colours: one quiet hue each, used only on small icons.
  static const Color party = Color(0xFFB3121B);
  static const Color voters = Color(0xFF2F5F7E);
  static const Color study = Color(0xFF8A6526);
  static const Color media = Color(0xFF86304F);

  static List<BoxShadow> get soft => [
        BoxShadow(color: const Color(0xFF3A2414).withValues(alpha: 0.045), blurRadius: 24, offset: const Offset(0, 10)),
      ];

  /// Serif for headings, in English and Malayalam.
  static TextStyle serif({double size = 20, Color color = ink, FontWeight weight = FontWeight.w600, double? height}) =>
      TextStyle(
        fontFamily: 'Fraunces',
        fontFamilyFallback: const ['NotoSerifMalayalam', 'NotoSansMalayalam'],
        fontSize: size,
        fontWeight: weight,
        color: color,
        height: height,
        letterSpacing: -0.2,
      );

  /// Small spaced capitals for labels ("TODAY", "KERALA CONNECT").
  static TextStyle eyebrow({Color color = muted, double size = 10.5}) => TextStyle(
        color: color,
        fontSize: size,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.6,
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

/// Section title: a serif heading with a small gold star, and an optional
/// quiet link on the right ("See all").
class StarTitle extends StatelessWidget {
  const StarTitle(this.title, {super.key, this.action, this.onAction});

  final String title;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const PartyStar(size: 8, color: Pal.gold),
          const SizedBox(width: 8),
          Expanded(
            child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: Pal.serif(size: 19)),
          ),
          if (action != null)
            InkWell(
              onTap: onAction,
              borderRadius: BorderRadius.circular(20),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(action!,
                        style: const TextStyle(color: Pal.inkSoft, fontWeight: FontWeight.w600, fontSize: 12.5)),
                    const SizedBox(width: 3),
                    const Icon(Icons.arrow_forward_rounded, size: 14, color: Pal.inkSoft),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Paper card: a hairline and the faintest shadow.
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
          splashColor: Pal.gold.withValues(alpha: 0.06),
          highlightColor: Pal.cream.withValues(alpha: 0.5),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(borderRadius: r, border: Border.all(color: Pal.line, width: 0.8)),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// A small icon on a soft cream disc, tinted with the module's colour.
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
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Color.alphaBlend(color.withValues(alpha: 0.06), Pal.cream.withValues(alpha: 0.6)),
      ),
      child: emblem
          ? PartyEmblem(size: size * 0.52, color: color)
          : Icon(icon, color: color.withValues(alpha: 0.92), size: size * 0.46),
    );
  }
}

/// A tile for one module or action: icon, serif title, one quiet line,
/// and a count when something waits.
class ModuleTile extends StatelessWidget {
  const ModuleTile({
    super.key,
    this.icon,
    this.emblem = false,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.count = 0,
    this.alert = false,
  });

  final IconData? icon;
  final bool emblem;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final int count;

  /// Show the subtitle in red (something waits).
  final bool alert;

  @override
  Widget build(BuildContext context) {
    return PaperCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(16, 16, 14, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ModuleBadge(icon: icon, emblem: emblem, color: color, size: 40),
              const Spacer(),
              if (count > 0)
                Container(
                  constraints: const BoxConstraints(minWidth: 22),
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(color: Pal.red, borderRadius: BorderRadius.circular(20)),
                  child: Text(count > 99 ? '99+' : '$count',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 11)),
                )
              else
                Icon(Icons.north_east_rounded, size: 14, color: Pal.muted.withValues(alpha: 0.55)),
            ],
          ),
          const SizedBox(height: 18),
          Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: Pal.serif(size: 17)),
          const SizedBox(height: 3),
          Text(subtitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: alert ? Pal.red : Pal.muted,
                fontSize: 12.2,
                height: 1.35,
                fontWeight: alert ? FontWeight.w600 : FontWeight.w400,
              )),
        ],
      ),
    );
  }
}

/// Two tiles per row.
class TileGrid extends StatelessWidget {
  const TileGrid({super.key, required this.children, this.gap = 12});

  final List<Widget> children;
  final double gap;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i += 2) {
      rows.add(IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: children[i]),
            SizedBox(width: gap),
            Expanded(child: i + 1 < children.length ? children[i + 1] : const SizedBox()),
          ],
        ),
      ));
      if (i + 2 < children.length) rows.add(SizedBox(height: gap));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows);
  }
}

/// Page header for the module tabs: a large serif title, a quiet line
/// under it, and an optional action on the right. A back arrow when the
/// screen was opened as a page.
class LightHeader extends StatelessWidget {
  const LightHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.color = Pal.red,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final IconData? icon;
  final Color color;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final canPop = Navigator.of(context).canPop();
    return Padding(
      padding: EdgeInsets.fromLTRB(canPop ? 8 : 20, top + 14, 16, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (canPop) ...[
            HairlineButton(icon: Icons.arrow_back_rounded, onTap: () => Navigator.of(context).maybePop()),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (icon == null)
                      PartyEmblem(size: 13, color: color)
                    else
                      Icon(icon, size: 13, color: color),
                    const SizedBox(width: 6),
                    Text('CPI(M) KERALA', style: Pal.eyebrow(size: 9.5)),
                  ],
                ),
                const SizedBox(height: 4),
                Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: Pal.serif(size: 30, height: 1.1)),
                if (subtitle != null) ...[
                  const SizedBox(height: 3),
                  Text(subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Pal.muted, fontSize: 12.8)),
                ],
              ],
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

/// A round icon button drawn with a hairline, with an optional count.
class HairlineButton extends StatelessWidget {
  const HairlineButton({super.key, required this.icon, required this.onTap, this.badge = 0, this.tooltip, this.size = 40});

  final IconData icon;
  final VoidCallback onTap;
  final int badge;
  final String? tooltip;
  final double size;

  @override
  Widget build(BuildContext context) {
    final button = Material(
      color: Pal.paper,
      shape: const CircleBorder(side: BorderSide(color: Pal.line, width: 0.8)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          width: size,
          height: size,
          child: Badge(
            isLabelVisible: badge > 0,
            smallSize: 8,
            label: Text(badge > 99 ? '99+' : '$badge'),
            backgroundColor: Pal.red,
            offset: const Offset(-6, 6),
            alignment: Alignment.topRight,
            child: Center(child: Icon(icon, size: size * 0.45, color: Pal.ink)),
          ),
        ),
      ),
    );
    return tooltip == null ? button : Tooltip(message: tooltip!, child: button);
  }
}

/// Opens a tab-style screen (one that draws its own header) as a page,
/// with a back button supplied by its header.
void openAsPage(BuildContext context, Widget screen, {Color background = Pal.ivory}) {
  Navigator.of(context).push(MaterialPageRoute<void>(
    builder: (_) => Scaffold(backgroundColor: background, body: screen),
  ));
}
