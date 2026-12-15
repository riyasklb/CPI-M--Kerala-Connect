import 'package:flutter/material.dart' hide Text;

import '../../l10n/l10n.dart';
import '../../organisation/org_ui.dart';
import '../geo_repository.dart';

// Voter admins look after the voters of one or more branches. They are chosen
// on the Access screen; these are the cards about it on the Voters tab.

class VoterAdminsCard extends StatelessWidget {
  const VoterAdminsCard({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => OrgCard(
        onTap: onTap,
        child: const Row(
          children: [
            Icon(Icons.manage_accounts_rounded, color: OrgColors.brandRed),
            SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Voter admins',
                      style: TextStyle(color: OrgColors.text, fontSize: 15.5, fontWeight: FontWeight.w800)),
                  Text('Choose members to look after the voters of your branches',
                      style: TextStyle(color: OrgColors.muted, fontSize: 12.5)),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
          ],
        ),
      );
}

/// Shown to a voter admin on the Voters tab: what they were given, by whom.
class MyVoterAdminNote extends StatelessWidget {
  const MyVoterAdminNote({super.key, required this.branches});

  final List<AdminBranch> branches;

  @override
  Widget build(BuildContext context) {
    final givers = {for (final b in branches) if (b.givenBy != null) b.givenBy!}.join(', ');
    return OrgCard(
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.verified_user_rounded, color: OrgColors.brandRed, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('You are a voter admin',
                    style: TextStyle(color: OrgColors.text, fontSize: 14.5, fontWeight: FontWeight.w800)),
                const SizedBox(height: 2),
                Text([for (final b in branches) tr(b.name)].join(' · '),
                    style: const TextStyle(color: OrgColors.text, fontSize: 13)),
                if (givers.isNotEmpty)
                  Text('Given by $givers', style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
                const SizedBox(height: 6),
                const Text('You can see and update the voters of these houses. Keep what you see private.',
                    style: TextStyle(color: OrgColors.muted, fontSize: 12.5, height: 1.35)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
