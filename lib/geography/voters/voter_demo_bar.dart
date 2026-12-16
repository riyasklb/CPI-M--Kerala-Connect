import 'package:flutter/material.dart' hide Text;

import '../../l10n/l10n.dart';
import '../../organisation/org_ui.dart';
import '../geo_ui.dart';
import 'voter_demo.dart';

/// On the State's Voters page: whether these are demo or real numbers, and
/// the button for the other.
class VoterDemoBar extends StatelessWidget {
  const VoterDemoBar({super.key, required this.loaded});

  /// Constituencies with voters in what is shown now.
  final int loaded;

  @override
  Widget build(BuildContext context) {
    final demo = VoterDemo.instance;
    final on = demo.active;
    if (!demo.offered) return GeoNote('Voter lists are loaded for $loaded of 140 constituencies.');
    final color = on ? OrgColors.warning : OrgColors.muted;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(on ? Icons.slideshow_rounded : Icons.info_outline_rounded, size: 19, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              on ? 'Demo data. These are not real voters.' : 'Voter lists are loaded for $loaded of 140 constituencies.',
              style: const TextStyle(color: OrgColors.text, fontSize: 12.5, fontWeight: FontWeight.w600, height: 1.3),
            ),
          ),
          TextButton(
            onPressed: () => demo.set(!on),
            child: Text(on ? 'Show real' : 'Show demo',
                style: const TextStyle(color: OrgColors.brandRed, fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
  }
}

/// A small "Demo" on the pages below, so a made-up number is never taken for
/// a real one.
class DemoTag extends StatelessWidget {
  const DemoTag({super.key});

  @override
  Widget build(BuildContext context) => !VoterDemo.instance.active
      ? const SizedBox.shrink()
      : const Padding(
          padding: EdgeInsets.only(right: 8),
          child: Align(
            widthFactor: 1,
            heightFactor: 1,
            child: TextPill(text: 'Demo', color: OrgColors.warning),
          ),
        );
}
