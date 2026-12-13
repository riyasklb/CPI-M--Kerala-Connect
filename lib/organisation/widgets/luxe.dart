import 'package:flutter/material.dart' hide Text;

import '../../l10n/l10n.dart';

/// The "premium" look of the Party and Circulars screens: deep wine and
/// crimson, gold foil accents, warm ivory paper and a serif for headings.
class Lux {
  Lux._();

  static const Color wine = Color(0xFF2B0303);
  static const Color maroon = Color(0xFF560606);
  static const Color crimson = Color(0xFF8E0909);
  static const Color ruby = Color(0xFFB80F0F);
  static const Color gold = Color(0xFFC9A24B);
  static const Color goldLight = Color(0xFFF1D894);
  static const Color goldDeep = Color(0xFF9A7428);
  static const Color ivory = Color(0xFFF7EFE8);
  static const Color paper = Color(0xFFFFFBF8);
  static const Color hairline = Color(0xFFEBDDD2);
  static const Color ink = Color(0xFF17110F);
  static const Color mutedInk = Color(0xFF6F625B);

  /// Gold foil, for big numbers and fine lines.
  static const LinearGradient foil = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFF6E2A6), Color(0xFFC9A24B), Color(0xFFF2D68C), Color(0xFFB0852F)],
    stops: [0, 0.38, 0.62, 1],
  );

  /// Night crimson, for the dark "card" surfaces.
  static const LinearGradient night = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF240202), Color(0xFF4F0505), Color(0xFF7E0808)],
  );

  /// Serif for titles, with Malayalam falling back to Noto.
  static TextStyle serif({double size = 20, Color color = ink, FontWeight weight = FontWeight.w700, double? height}) =>
      TextStyle(
        fontFamily: 'Fraunces',
        fontFamilyFallback: const ['NotoSerifMalayalam', 'NotoSansMalayalam'],
        fontSize: size,
        color: color,
        fontWeight: weight,
        height: height,
        letterSpacing: -0.3,
      );

  static List<BoxShadow> softShadow([double strength = 1]) => [
        BoxShadow(
          color: const Color(0xFF5A2A10).withValues(alpha: 0.07 * strength),
          blurRadius: 22,
          offset: const Offset(0, 10),
        ),
      ];
}

/// Text painted in gold foil.
class GoldText extends StatelessWidget {
  const GoldText(this.text, {super.key, required this.style, this.maxLines});

  final String text;
  final TextStyle style;
  final int? maxLines;

  @override
  Widget build(BuildContext context) {
    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (r) => Lux.foil.createShader(r),
      child: Text(text, style: style.copyWith(color: Colors.white), maxLines: maxLines),
    );
  }
}

/// A thin gold rule that fades out at both ends.
class GoldRule extends StatelessWidget {
  const GoldRule({super.key, this.width, this.height = 1});

  final double? width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0x00C9A24B), Color(0xFFE6C878), Color(0xFFC9A24B), Color(0x00C9A24B)],
          stops: [0, 0.3, 0.7, 1],
        ),
      ),
    );
  }
}

/// The header backdrop: a rally photo under a deep crimson veil, the party
/// emblem as a watermark, and a gold line along the rounded bottom edge.
class LuxHeroBackdrop extends StatelessWidget {
  const LuxHeroBackdrop({
    super.key,
    required this.child,
    this.image = 'assets/images/hero_rally_sunrise.jpg',
    this.radius = 32,
  });

  final Widget child;
  final String image;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final shape = BorderRadius.vertical(bottom: Radius.circular(radius));
    return Container(
      decoration: BoxDecoration(
        borderRadius: shape,
        boxShadow: [
          BoxShadow(color: Lux.wine.withValues(alpha: 0.35), blurRadius: 24, offset: const Offset(0, 10)),
        ],
      ),
      child: ClipRRect(
        borderRadius: shape,
        child: Stack(
          children: [
            Positioned.fill(
              child: Image.asset(
                image,
                fit: BoxFit.cover,
                alignment: Alignment.topCenter,
                errorBuilder: (_, __, ___) => const SizedBox.shrink(),
              ),
            ),
            // Crimson veil: darker at the top for the status bar, warmer
            // towards the bottom.
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Lux.wine.withValues(alpha: 0.94),
                      Lux.maroon.withValues(alpha: 0.86),
                      Lux.crimson.withValues(alpha: 0.90),
                    ],
                  ),
                ),
              ),
            ),
            // A warm glow in the top right.
            Positioned(
              right: -80,
              top: -60,
              child: Container(
                width: 260,
                height: 260,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [const Color(0xFFE0A84A).withValues(alpha: 0.22), const Color(0x00E0A84A)],
                  ),
                ),
              ),
            ),
            Positioned(
              right: -30,
              top: top + 8,
              child: Opacity(
                opacity: 0.08,
                child: Image.asset('assets/images/cpim_emblem.png', width: 200, height: 200),
              ),
            ),
            child,
            const Positioned(left: 40, right: 40, bottom: 0, child: GoldRule(height: 1.4)),
          ],
        ),
      ),
    );
  }
}

/// Section heading: a small gold eyebrow over a serif title, with an
/// optional gold action on the right.
class LuxSectionHead extends StatelessWidget {
  const LuxSectionHead({super.key, required this.title, this.eyebrow, this.subtitle, this.action, this.onAction});

  final String title;
  final String? eyebrow;
  final String? subtitle;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (eyebrow != null) ...[
                Row(
                  children: [
                    Container(width: 18, height: 1.4, color: Lux.gold),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        tr(eyebrow!).toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Lux.goldDeep,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.6,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
              ],
              Text(title, style: Lux.serif(size: 19)),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(subtitle!, style: const TextStyle(color: Lux.mutedInk, fontSize: 12, height: 1.35)),
              ],
            ],
          ),
        ),
        if (action != null)
          InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: onAction,
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Lux.gold.withValues(alpha: 0.55)),
                color: Lux.paper,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    action!,
                    style: const TextStyle(color: Lux.crimson, fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(width: 2),
                  const Icon(Icons.chevron_right_rounded, size: 17, color: Lux.goldDeep),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Ivory paper card with a fine gold edge; [dark] turns it night crimson.
class LuxCard extends StatelessWidget {
  const LuxCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(16),
    this.dark = false,
    this.radius = 24,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final bool dark;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final shape = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: shape,
        boxShadow: dark
            ? [BoxShadow(color: Lux.wine.withValues(alpha: 0.35), blurRadius: 22, offset: const Offset(0, 10))]
            : Lux.softShadow(),
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          splashColor: Colors.transparent,
          highlightColor: (dark ? Colors.white : Lux.gold).withValues(alpha: 0.06),
          child: Ink(
            decoration: BoxDecoration(
              borderRadius: shape,
              color: dark ? null : Lux.paper,
              gradient: dark ? Lux.night : null,
              border: Border.all(
                color: dark ? Lux.gold.withValues(alpha: 0.45) : Lux.hairline,
                width: dark ? 1 : 1.1,
              ),
            ),
            child: Padding(padding: padding, child: child),
          ),
        ),
      ),
    );
  }
}

/// An icon in a gold-ringed medallion.
class LuxMedallion extends StatelessWidget {
  const LuxMedallion({super.key, required this.icon, this.size = 44, this.onDark = false});

  final IconData icon;
  final double size;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(1.6),
      decoration: const BoxDecoration(shape: BoxShape.circle, gradient: Lux.foil),
      child: Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: onDark
              ? const LinearGradient(colors: [Color(0xFF5A0606), Color(0xFF2B0303)])
              : const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFFFFFBF2), Color(0xFFF5E9D2)],
                ),
        ),
        child: Icon(icon, size: size * 0.46, color: onDark ? Lux.goldLight : Lux.crimson),
      ),
    );
  }
}

/// A ring that fills in gold-to-green with a share, the % in the middle.
class LuxRing extends StatelessWidget {
  const LuxRing({super.key, required this.value, this.size = 76, this.onDark = false, this.caption});

  final double value;
  final double size;
  final bool onDark;
  final String? caption;

  @override
  Widget build(BuildContext context) {
    final color = value >= 0.7
        ? const Color(0xFF2FA866)
        : value >= 0.4
            ? const Color(0xFFD99A1E)
            : Lux.ruby;
    return SizedBox(
      width: size,
      height: size,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value.clamp(0, 1)),
        duration: const Duration(milliseconds: 900),
        curve: Curves.easeOutCubic,
        builder: (context, v, _) => Stack(
          fit: StackFit.expand,
          children: [
            CircularProgressIndicator(
              value: 1,
              strokeWidth: 7,
              color: onDark ? Colors.white.withValues(alpha: 0.12) : const Color(0xFFF0E5D3),
            ),
            CircularProgressIndicator(
              value: v,
              strokeWidth: 7,
              strokeCap: StrokeCap.round,
              color: color,
            ),
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${(v * 100).round()}%',
                    style: TextStyle(
                      color: onDark ? Colors.white : Lux.ink,
                      fontSize: size * 0.24,
                      fontWeight: FontWeight.w800,
                      height: 1,
                    ),
                  ),
                  if (caption != null)
                    Text(
                      caption!,
                      style: TextStyle(
                        color: onDark ? Colors.white60 : Lux.mutedInk,
                        fontSize: size * 0.12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
