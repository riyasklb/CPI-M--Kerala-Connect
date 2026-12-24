import 'package:flutter/material.dart' hide Text;

import '../../organisation/data/org_models.dart';
import '../../organisation/data/org_repository.dart';
import '../../organisation/org_ui.dart';
import '../../l10n/l10n.dart';
import '../public_content.dart';
import 'explore_org_screen.dart' show openCommittee;
import 'kerala_map.dart' show KeralaLocator;
import 'leadership_screen.dart' show LeaderAvatar;
import 'visitor_widgets.dart';

/// What each district is known for: a motif, a short line and a colour, so
/// the 14 district cards look different at a glance.
typedef DistrictIdentity = ({IconData icon, String tagline, Color color});

const Map<String, DistrictIdentity> _districts = {
  'd-thiruvananthapuram': (icon: Icons.account_balance_rounded, tagline: 'The capital', color: Color(0xFFB80A0A)),
  'd-kollam': (icon: Icons.anchor_rounded, tagline: 'Cashew & coast', color: Color(0xFFA0522D)),
  'd-pathanamthitta': (icon: Icons.forest_rounded, tagline: 'Rivers & forests', color: Color(0xFF1B7A5A)),
  'd-alappuzha': (icon: Icons.sailing_rounded, tagline: 'Backwaters', color: Color(0xFF0E7C86)),
  'd-kottayam': (icon: Icons.menu_book_rounded, tagline: 'Letters & latex', color: Color(0xFF6A4C93)),
  'd-idukki': (icon: Icons.landscape_rounded, tagline: 'High ranges', color: Color(0xFF2E7D32)),
  'd-ernakulam': (icon: Icons.directions_boat_filled_rounded, tagline: 'Port city', color: Color(0xFF1F4E79)),
  'd-thrissur': (icon: Icons.celebration_rounded, tagline: 'Cultural capital', color: Color(0xFFD35400)),
  'd-palakkad': (icon: Icons.grass_rounded, tagline: 'Rice bowl', color: Color(0xFF558B2F)),
  'd-malappuram': (icon: Icons.sports_soccer_rounded, tagline: 'Football heartland', color: Color(0xFF1565C0)),
  'd-kozhikode': (icon: Icons.waves_rounded, tagline: 'Malabar coast', color: Color(0xFF00838F)),
  'd-wayanad': (icon: Icons.coffee_rounded, tagline: 'Coffee hills', color: Color(0xFF6D4C41)),
  'd-kannur': (icon: Icons.theater_comedy_rounded, tagline: 'Looms & Theyyam', color: Color(0xFF9C2A2A)),
  'd-kasaragod': (icon: Icons.castle_rounded, tagline: 'Forts & coast', color: Color(0xFF5E35B1)),
};

DistrictIdentity districtIdentity(String unitId) =>
    _districts[unitId] ?? (icon: OrgLevel.district.icon, tagline: '', color: OrgLevel.district.color);

/// A district committee in the party's own style: the secretary's photo,
/// what the district is known for, where it lies in Kerala, and a call
/// button for the district office.
class DistrictCard extends StatelessWidget {
  const DistrictCard({super.key, required this.unit});

  final OrgUnit unit;

  static const Color _gold = Color(0xFFB7832F);

  @override
  Widget build(BuildContext context) {
    final id = districtIdentity(unit.id);
    final secretary = PublicContent.instance.secretaryOf(unit.id);
    final areas = OrgRepository.instance.childrenOf(unit.id).length;
    final phone = unit.office.phone;
    final radius = BorderRadius.circular(20);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: OrgColors.deepRed.withValues(alpha: 0.07),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => openCommittee(context, unit),
          splashColor: Colors.transparent,
          highlightColor: OrgColors.brandRed.withValues(alpha: 0.04),
          child: Ink(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: radius,
              border: Border.all(color: OrgColors.line.withValues(alpha: 0.7)),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
              child: Row(
                children: [
                  if (secretary != null)
                    LeaderAvatar(leader: secretary, size: 58)
                  else
                    Container(
                      width: 58,
                      height: 58,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: OrgColors.brandRed.withValues(alpha: 0.08),
                      ),
                      child: const Icon(Icons.location_city_rounded, color: OrgColors.brandRed),
                    ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            unit.place,
                            maxLines: 1,
                            style: const TextStyle(
                              color: OrgColors.text,
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        if (id.tagline.isNotEmpty)
                          Text(
                            id.tagline.toUpperCase(),
                            style: const TextStyle(
                              color: _gold,
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.9,
                            ),
                          ),
                        const SizedBox(height: 6),
                        if (secretary != null)
                          Text(
                            secretary.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: OrgColors.text,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        Text(
                          secretary != null
                              ? 'District Secretary · ${areas == 1 ? '1 area' : '$areas areas'}'
                              : (areas == 1 ? '1 area committee' : '$areas area committees'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: OrgColors.muted, fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  KeralaLocator(unitId: unit.id, height: 60),
                  const SizedBox(width: 10),
                  if (phone.isNotEmpty)
                    Tooltip(
                      message: tr('Call the district office'),
                      child: Material(
                        color: OrgColors.brandRed.withValues(alpha: 0.08),
                        shape: const CircleBorder(),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: () => openLink(context, 'tel:${phone.replaceAll(' ', '')}'),
                          child: const Padding(
                            padding: EdgeInsets.all(10),
                            child: Icon(Icons.call_rounded, color: OrgColors.brandRed, size: 19),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
