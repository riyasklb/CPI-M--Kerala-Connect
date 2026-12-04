import 'package:flutter/material.dart';

import '../data/org_repository.dart';
import '../data/org_session.dart';
import '../org_routes.dart';
import '../org_ui.dart';

/// Profile sheet: contact buttons and every committee the person sits on.
Future<void> showMemberSheet(
  BuildContext context,
  String memberId, {
  String? currentUnitId,
}) {
  return showOrgSheet<void>(
    context,
    _MemberSheet(memberId: memberId, currentUnitId: currentUnitId, hostContext: context),
  );
}

class _MemberSheet extends StatelessWidget {
  const _MemberSheet({
    required this.memberId,
    required this.currentUnitId,
    required this.hostContext,
  });

  final String memberId;
  final String? currentUnitId;
  final BuildContext hostContext;

  void _demoOnly(BuildContext context, String what) {
    Navigator.of(context).pop();
    showOrgSnack(hostContext, '$what is turned off in the demo.');
  }

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final member = repo.member(memberId);
    final seats = repo.seatsOf(memberId);
    final buttonStyle = OutlinedButton.styleFrom(
      foregroundColor: OrgColors.brandRed,
      side: const BorderSide(color: OrgColors.line),
      backgroundColor: Colors.white,
      minimumSize: const Size.fromHeight(44),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    );
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SheetHandle(),
          const SizedBox(height: 16),
          InitialsAvatar(member: member, size: 68),
          const SizedBox(height: 10),
          Text(
            member.name,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: OrgColors.text,
              fontSize: 20,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '${member.occupation} · Party member since ${member.memberSince}',
            textAlign: TextAlign.center,
            style: const TextStyle(color: OrgColors.muted, fontSize: 13),
          ),
          const SizedBox(height: 2),
          Text(
            member.maskedPhone,
            style: const TextStyle(color: OrgColors.muted, fontSize: 13),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _demoOnly(context, 'Calling'),
                  style: buttonStyle,
                  icon: const Icon(Icons.call_rounded),
                  label: const Text('Call'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _demoOnly(context, 'Messaging'),
                  style: buttonStyle,
                  icon: const Icon(Icons.chat_bubble_outline_rounded),
                  label: const Text('Message'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          const OrgSectionTitle('Positions held'),
          const SizedBox(height: 10),
          for (final seat in seats)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: OrgCard(
                padding: const EdgeInsets.all(12),
                onTap: !OrgSession.instance.canSee(seat.unit.id)
                    ? null
                    : () {
                        Navigator.of(context).pop();
                        if (seat.unit.id != currentUnitId) {
                          openCommittee(hostContext, seat.unit.id);
                        }
                      },
                child: Row(
                  children: [
                    LevelBadge(level: seat.unit.level),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            seat.unit.name,
                            style: const TextStyle(
                              color: OrgColors.text,
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            seat.role.labelAt(seat.unit.level),
                            style: const TextStyle(color: OrgColors.muted, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      seat.unit.id == currentUnitId
                          ? Icons.check_rounded
                          : OrgSession.instance.canSee(seat.unit.id)
                              ? Icons.chevron_right_rounded
                              : Icons.lock_outline_rounded,
                      color: OrgColors.muted,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
