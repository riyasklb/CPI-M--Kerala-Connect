import 'package:flutter/material.dart';

import '../data/org_models.dart';
import '../data/org_repository.dart';
import '../data/org_session.dart';
import '../org_ui.dart';

/// "View the app as..." sheet: one secretary at each level of the hierarchy.
Future<void> showRoleSwitcher(BuildContext context) =>
    showOrgSheet<void>(context, const _RoleSwitcher());

class _RoleSwitcher extends StatelessWidget {
  const _RoleSwitcher();

  @override
  Widget build(BuildContext context) {
    const ids = OrgSession.demoUnitIds;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SheetHandle(),
          const SizedBox(height: 14),
          const Text(
            'View the app as…',
            style: TextStyle(color: OrgColors.text, fontSize: 21, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          const Text(
            'Each secretary sees their own committee and every unit below it, '
            'and nothing above.',
            style: TextStyle(color: OrgColors.muted, fontSize: 13, height: 1.35),
          ),
          const SizedBox(height: 18),
          for (var i = 0; i < ids.length; i++) _RoleRow(unitId: ids[i], depth: i),
        ],
      ),
    );
  }
}

class _RoleRow extends StatelessWidget {
  const _RoleRow({required this.unitId, required this.depth});

  final String unitId;
  final int depth;

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final session = OrgSession.instance;
    final unit = repo.unit(unitId);
    final secretary = repo.secretaryOf(unitId)!;
    final selected = session.unitId == unitId;
    return Padding(
      padding: EdgeInsets.only(left: depth * 14.0, bottom: 8),
      child: OrgCard(
        borderColor: selected ? OrgColors.brandRed : null,
        padding: const EdgeInsets.all(12),
        onTap: () {
          final messenger = ScaffoldMessenger.of(context);
          session.signInAs(unitId);
          Navigator.of(context).pop();
          messenger
            ..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(
              behavior: SnackBarBehavior.floating,
              content: Text('Now viewing as ${secretary.name}, ${unit.name}'),
            ));
        },
        child: Row(
          children: [
            InitialsAvatar(member: secretary, size: 44),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    secretary.name,
                    style: const TextStyle(
                      color: OrgColors.text,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    '${CommitteeRole.secretary.labelAt(unit.level)}, ${unit.name}',
                    style: const TextStyle(color: OrgColors.muted, fontSize: 12),
                  ),
                  const SizedBox(height: 6),
                  LevelBadge(level: unit.level),
                ],
              ),
            ),
            Icon(
              selected ? Icons.check_circle_rounded : Icons.chevron_right_rounded,
              color: selected ? OrgColors.brandRed : OrgColors.muted,
            ),
          ],
        ),
      ),
    );
  }
}
