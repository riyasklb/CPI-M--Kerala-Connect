import 'package:flutter/material.dart' hide Text;

import '../data/org_models.dart';
import '../data/org_repository.dart';
import '../data/org_session.dart';
import '../org_routes.dart';
import '../org_ui.dart';
import '../../l10n/l10n.dart';

enum ContactMethod {
  call('Call', Icons.call_rounded),
  whatsapp('WhatsApp', Icons.chat_rounded),
  sms('SMS', Icons.sms_outlined);

  const ContactMethod(this.label, this.icon);

  final String label;
  final IconData icon;
}

/// Calls or messages a member. The sample members have no real phone
/// numbers, so this only explains what will happen once they do.
void contactMember(BuildContext context, Member member, ContactMethod method) {
  final action = switch (method) {
    ContactMethod.call => 'call ${member.name} from your phone',
    ContactMethod.whatsapp => 'open a WhatsApp chat with ${member.name}',
    ContactMethod.sms => 'start a text message to ${member.name}',
  };
  showOrgSnack(
    context,
    'With real member records this will $action. Sample members have no phone numbers.',
  );
}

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

  void _contact(BuildContext context, Member member, ContactMethod method) {
    Navigator.of(context).pop();
    contactMember(hostContext, member, method);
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
      padding: const EdgeInsets.symmetric(horizontal: 6),
      textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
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
              for (final method in ContactMethod.values) ...[
                if (method != ContactMethod.call) const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _contact(context, member, method),
                    style: buttonStyle,
                    icon: Icon(method.icon, size: 18),
                    label: Text(method.label),
                  ),
                ),
              ],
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
