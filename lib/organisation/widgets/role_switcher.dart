import 'package:flutter/material.dart' hide Text;

import '../data/org_models.dart';
import '../data/org_repository.dart';
import '../data/org_session.dart';
import '../org_ui.dart';
import '../../l10n/l10n.dart';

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
            'and nothing above. A branch member sees only their own branch.',
            style: TextStyle(color: OrgColors.muted, fontSize: 13, height: 1.35),
          ),
          const SizedBox(height: 18),
          const _GroupLabel('Not signed in'),
          const _VisitorRow(),
          const SizedBox(height: 8),
          const _GroupLabel('Secretaries'),
          for (var i = 0; i < ids.length; i++) _RoleRow(unitId: ids[i], depth: i),
          const SizedBox(height: 8),
          const _GroupLabel('Party member'),
          const _MemberRoleRow(),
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
    final selected = session.isSecretary && session.unitId == unitId;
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

class _GroupLabel extends StatelessWidget {
  const _GroupLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        tr(text).toUpperCase(),
        style: const TextStyle(
          color: OrgColors.muted,
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.8,
        ),
      ),
    );
  }
}

/// An ordinary branch member, to show what members can and cannot do.
class _MemberRoleRow extends StatelessWidget {
  const _MemberRoleRow();

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final session = OrgSession.instance;
    final member = OrgSession.demoMember();
    const branchId = OrgSession.demoMemberBranchId;
    final branch = repo.unit(branchId);
    final selected = !session.isGuest && !session.isSecretary;
    return OrgCard(
      borderColor: selected ? OrgColors.brandRed : null,
      padding: const EdgeInsets.all(12),
      onTap: () {
        final messenger = ScaffoldMessenger.of(context);
        session.signInAsMember(member.id, branchId);
        Navigator.of(context).pop();
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('Now viewing as ${member.name}, member of ${branch.name}'),
          ));
      },
      child: Row(
        children: [
          InitialsAvatar(member: member, size: 44),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  member.name,
                  style: const TextStyle(
                    color: OrgColors.text,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  'Branch Member, ${branch.name}',
                  style: const TextStyle(color: OrgColors.muted, fontSize: 12),
                ),
                const SizedBox(height: 6),
                const TextPill(text: 'Member view', color: OrgColors.info),
              ],
            ),
          ),
          Icon(
            selected ? Icons.check_circle_rounded : Icons.chevron_right_rounded,
            color: selected ? OrgColors.brandRed : OrgColors.muted,
          ),
        ],
      ),
    );
  }
}

/// Signs out to the public visitor view.
class _VisitorRow extends StatelessWidget {
  const _VisitorRow();

  @override
  Widget build(BuildContext context) {
    final session = OrgSession.instance;
    final selected = session.isGuest;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: OrgCard(
        borderColor: selected ? OrgColors.brandRed : null,
        padding: const EdgeInsets.all(12),
        onTap: () {
          final messenger = ScaffoldMessenger.of(context);
          session.signOut();
          Navigator.of(context).pop();
          messenger
            ..hideCurrentSnackBar()
            ..showSnackBar(const SnackBar(
              behavior: SnackBarBehavior.floating,
              content: Text('Signed out. Now viewing as a public visitor.'),
            ));
        },
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: OrgColors.muted.withValues(alpha: 0.12),
              ),
              child: const Icon(Icons.public_rounded, color: OrgColors.muted),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Public visitor',
                    style: TextStyle(
                      color: OrgColors.text,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    'News, programmes, donate and apply for membership',
                    style: TextStyle(color: OrgColors.muted, fontSize: 12),
                  ),
                ],
              ),
            ),
            Icon(
              selected ? Icons.check_circle_rounded : Icons.logout_rounded,
              color: selected ? OrgColors.brandRed : OrgColors.muted,
            ),
          ],
        ),
      ),
    );
  }
}
