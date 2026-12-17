import 'package:flutter/material.dart' hide Text;

import '../data/org_models.dart';
import '../data/org_session.dart';
import '../org_ui.dart';
import 'account_actions.dart';
import 'luxe.dart';
import '../../l10n/l10n.dart';

/// "Ernakulam", "Kerala" etc. for the signed-in committee.
String scopeName(OrgUnit unit) => unit.level == OrgLevel.state ? 'Kerala' : unit.place;

/// Red header used by the Meetings, Tasks and Profile tabs, with a chip
/// showing who the app is being viewed as.
class OrgPageHeader extends StatelessWidget {
  const OrgPageHeader({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    this.bottom,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Widget? bottom;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final me = OrgSession.instance.me;
    final below = bottom;
    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: OrgColors.header,
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(28)),
        boxShadow: [
          BoxShadow(color: OrgColors.deepRed.withValues(alpha: 0.25), blurRadius: 24, offset: const Offset(0, 10)),
        ],
      ),
      child: Stack(
        children: [
          // The rally with flags, in dark red, at the bottom right.
          Positioned(
            right: -10,
            bottom: -6,
            width: 210,
            child: Opacity(
              opacity: 0.55,
              child: Image.asset(
                'assets/images/home/rally_sketch.webp',
                color: const Color(0xFF7E0A10),
                colorBlendMode: BlendMode.multiply,
              ),
            ),
          ),
          Padding(
      padding: EdgeInsets.fromLTRB(20, top + 12, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // Opened as a page (from Home or the Party tab): a way back.
              if (Navigator.of(context).canPop()) ...[
                IconButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  style: IconButton.styleFrom(backgroundColor: Colors.white.withValues(alpha: 0.12)),
                  icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
                ),
                const SizedBox(width: 6),
              ],
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.15),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.3)),
                ),
                child: Icon(icon, color: Colors.white, size: 23),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: Lux.serif(size: 26, color: Colors.white, weight: FontWeight.w600),
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.8),
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
              Material(
                color: Colors.white.withValues(alpha: 0.14),
                shape: StadiumBorder(
                  side: BorderSide(color: Colors.white.withValues(alpha: 0.4)),
                ),
                child: InkWell(
                  customBorder: const StadiumBorder(),
                  onTap: () => openProfile(context),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(4, 4, 10, 4),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        InitialsAvatar(member: me, size: 30, onDark: true),
                        const SizedBox(width: 2),
                        const Icon(Icons.chevron_right_rounded, color: Colors.white, size: 18),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (below != null) ...[const SizedBox(height: 18), below],
        ],
      ),
          ),
        ],
      ),
    );
  }
}
