import 'package:flutter/material.dart';

import '../../../home/party_style.dart';
import 'election_model.dart';
import 'election_picture_screen.dart';
import 'election_ui.dart';

/// The card that opens the election picture, on the State's Voters page and
/// a district secretary's page. Nobody else gets it.
class ElectionPictureCard extends StatelessWidget {
  const ElectionPictureCard({super.key, this.district});

  /// English district name for a district secretary, null for the State.
  final String? district;

  @override
  Widget build(BuildContext context) {
    final p = ElectionPicture.instance;
    final f = p.forecast(0);
    final reach = p.inGroup(SeatGroup.reach, district: district).length;
    final risk = p.inGroup(SeatGroup.risk, district: district).length;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(26),
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ElectionPictureScreen(district: district))),
        child: DarkCard(
          padding: const EdgeInsets.fromLTRB(18, 16, 14, 16),
          child: Row(children: [
            ChanceRing(value: f.majority, size: 84),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(L('Election picture', 'തിരഞ്ഞെടുപ്പ് ചിത്രം'),
                    style: Pal.serif(size: 18, color: Colors.white, height: 1.2)),
                const SizedBox(height: 4),
                Text(
                  L('Chance of a majority next time, and where work would change the result. $reach within reach, $risk at risk.',
                      'അടുത്ത തവണ ഭൂരിപക്ഷത്തിനുള്ള സാധ്യതയും പ്രവർത്തിക്കേണ്ട മണ്ഡലങ്ങളും. പിടിക്കാവുന്നവ $reach, നഷ്ടമാകാവുന്നവ $risk.'),
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 12.5, height: 1.45),
                ),
              ]),
            ),
            const SizedBox(width: 6),
            Icon(Icons.chevron_right_rounded, color: Colors.white.withValues(alpha: 0.8)),
          ]),
        ),
      ),
    );
  }
}
