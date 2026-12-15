import 'package:flutter/material.dart' hide Text;

import '../../l10n/l10n.dart';
import '../../organisation/org_ui.dart';
import 'crowded_houses_screen.dart';
import 'duplicate_voters_screen.dart';
import 'suspicious_votes.dart';

/// Cleaning the roll: possible duplicates, crowded houses and the suspicious
/// votes someone reported. For one local body, or everything a person sees.
class RollChecks extends StatelessWidget {
  const RollChecks({super.key, required this.localBodyId, required this.name, required this.onOpen});

  final String? localBodyId;
  final String name;
  final void Function(Widget page) onOpen;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _CheckCard(
            icon: Icons.people_alt_outlined,
            title: 'Possible duplicates',
            subtitle: 'Same name, relative and age listed twice',
            onTap: () => onOpen(DuplicateVotersScreen(localBodyId: localBodyId, name: name)),
          ),
          const SizedBox(height: 10),
          _CheckCard(
            icon: Icons.holiday_village_outlined,
            title: 'Crowded houses',
            subtitle: 'Many voters on one house number',
            onTap: () => onOpen(CrowdedHousesScreen(localBodyId: localBodyId, name: name)),
          ),
          const SizedBox(height: 10),
          _CheckCard(
            icon: Icons.flag_outlined,
            title: 'Suspicious votes',
            subtitle: 'Reported entries, from checking to Form 7',
            onTap: () => onOpen(SuspiciousVotesScreen(localBodyId: localBodyId, name: name)),
          ),
        ],
      );
}

/// A roll check to open: possible duplicates, crowded houses.
class _CheckCard extends StatelessWidget {
  const _CheckCard({required this.icon, required this.title, required this.subtitle, required this.onTap});

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: OrgColors.cardTop,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: OrgColors.line),
          ),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: OrgColors.warning.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(icon, color: OrgColors.warning, size: 19),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: const TextStyle(color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w700)),
                    Text(subtitle, style: const TextStyle(color: OrgColors.muted, fontSize: 12)),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
            ],
          ),
        ),
      ),
    );
  }
}
