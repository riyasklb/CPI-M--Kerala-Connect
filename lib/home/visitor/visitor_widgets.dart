import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../organisation/org_ui.dart';
import '../../l10n/l10n.dart';

/// Opens [url] in the browser (or the phone dialer for `tel:` links).
/// If that is not possible, the link is copied so it can be pasted.
Future<void> openLink(BuildContext context, String url) async {
  try {
    final opened = await launchUrl(
      Uri.parse(url),
      mode: LaunchMode.externalApplication,
    );
    if (opened) return;
  } catch (_) {
    // Plugin not loaded yet (needs a full rebuild) or nothing can open it.
  }
  final text = url.startsWith('tel:') ? url.substring(4) : url;
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) showOrgSnack(context, 'Copied: $text');
}

/// Large photo header used by the visitor tabs (News, Join, Voter).
class VisitorHeader extends StatelessWidget {
  const VisitorHeader({
    super.key,
    required this.eyebrow,
    required this.title,
    required this.subtitle,
    this.image,
    this.icon,
    this.height = 236,
    this.trailing,
  });

  final String eyebrow;
  final String title;
  final String subtitle;

  /// Background photo. Without one, a red gradient with [icon] is drawn.
  final String? image;
  final IconData? icon;
  final double height;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(30)),
        // At least [height] tall; grows when the text needs more room
        // (Malayalam lines are taller), keeping the text at the bottom.
        child: Stack(
            alignment: Alignment.bottomLeft,
            children: [
              SizedBox(width: double.infinity, height: height + top),
              if (image != null)
                Positioned.fill(
                  child: Image.asset(image!, fit: BoxFit.cover, alignment: Alignment.topCenter),
                )
              else
                const Positioned.fill(child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFFD01414), Color(0xFF8E0606), Color(0xFF4E0202)],
                    ),
                  ),
                )),
              if (image == null && icon != null)
                Positioned(
                  right: -30,
                  bottom: -26,
                  child: Icon(icon, size: 210, color: Colors.white.withValues(alpha: 0.08)),
                ),
              // Legibility: darken the top a little and the bottom a lot.
              Positioned.fill(child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const [0, 0.3, 0.62, 1],
                    colors: [
                      Colors.black.withValues(alpha: image == null ? 0 : 0.38),
                      const Color(0xFF5A0303).withValues(alpha: image == null ? 0 : 0.12),
                      const Color(0xFF4A0202).withValues(alpha: image == null ? 0.1 : 0.72),
                      const Color(0xFF3A0101).withValues(alpha: image == null ? 0.2 : 0.95),
                    ],
                  ),
                ),
              )),
              Positioned(
                left: 20,
                right: 20,
                top: top + 14,
                child: Row(
                  children: [
                    Image.asset('assets/images/cpim_emblem.png', width: 30, height: 30),
                    const SizedBox(width: 8),
                    const Text(
                      'CPI(M) Kerala',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                    const Spacer(),
                    if (trailing != null) trailing!,
                  ],
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(20, top + 60, 20, 22),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
                      ),
                      child: Text(
                        tr(eyebrow).toUpperCase(),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.4,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 27,
                        height: 1.12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.86),
                        fontSize: 13.5,
                        height: 1.4,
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

/// Bold section heading with an optional action on the right.
class VisitorSectionTitle extends StatelessWidget {
  const VisitorSectionTitle(this.title, {super.key, this.action, this.onAction});

  final String title;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 22, 12, 10),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 18,
            decoration: BoxDecoration(
              color: OrgColors.brandRed,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                color: OrgColors.text,
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          if (action != null)
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(foregroundColor: OrgColors.brandRed),
              child: Text(action!, style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
        ],
      ),
    );
  }
}

/// Red tile with the party emblem, used where an item has no photo.
class EmblemTile extends StatelessWidget {
  const EmblemTile({super.key, this.label});

  final String? label;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFD51616), Color(0xFF7A0404)],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            right: -18,
            bottom: -18,
            child: Opacity(
              opacity: 0.18,
              child: Image.asset('assets/images/cpim_emblem.png', width: 110),
            ),
          ),
          if (label != null)
            Positioned(
              left: 10,
              top: 10,
              child: Text(
                label!,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                  letterSpacing: 0.4,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
