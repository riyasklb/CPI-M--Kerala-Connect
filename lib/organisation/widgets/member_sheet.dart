import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/org_models.dart';
import '../data/org_repository.dart';
import '../data/org_session.dart';
import '../org_routes.dart';
import '../org_ui.dart';
import 'member_manage.dart';
import '../../l10n/l10n.dart';

enum ContactMethod {
  call('Call', Icons.call_rounded),
  whatsapp('WhatsApp', Icons.chat_rounded),
  sms('SMS', Icons.sms_outlined);

  const ContactMethod(this.label, this.icon);

  final String label;
  final IconData icon;
}

/// Calls or messages a member from the phone: the dialler, WhatsApp or the
/// messages app.
Future<void> contactMember(BuildContext context, Member member, ContactMethod method) async {
  final local = member.localPhone;
  if (local.isEmpty) {
    showOrgSnack(context, 'No mobile number on record for ${member.name}.');
    return;
  }
  final uri = switch (method) {
    ContactMethod.call => Uri(scheme: 'tel', path: '+91$local'),
    ContactMethod.whatsapp => Uri.parse('https://wa.me/91$local'),
    ContactMethod.sms => Uri(scheme: 'sms', path: '+91$local'),
  };
  final opened = await launchUrl(uri, mode: LaunchMode.externalApplication).catchError((_) => false);
  if (!opened && context.mounted) {
    showOrgSnack(
      context,
      method == ContactMethod.whatsapp
          ? 'Could not open WhatsApp on this phone.'
          : 'This device cannot ${method == ContactMethod.call ? 'make calls' : 'send messages'}.',
    );
  }
}

/// Profile sheet: contact buttons, the member's record, every committee
/// they sit on, and (for the secretary of their area) ways to keep the
/// record up to date.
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

  /// Closes the sheet, then runs [then] on the screen below it.
  void _thenOnHost(BuildContext context, void Function(BuildContext host) then) {
    Navigator.of(context).pop();
    if (hostContext.mounted) then(hostContext);
  }

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final session = OrgSession.instance;
    return ListenableBuilder(
      listenable: repo,
      builder: (context, _) {
        final member = repo.member(memberId);
        final seats = repo.seatsOf(memberId);
        final home = member.homeBranchId != null && repo.hasUnit(member.homeBranchId!)
            ? repo.unit(member.homeBranchId!)
            : null;
        final current = currentUnitId != null && repo.hasUnit(currentUnitId!) ? repo.unit(currentUnitId!) : null;
        final isMe = memberId == session.memberId;
        final canManage = !isMe &&
            session.isSecretary &&
            ((home != null && session.manages(home.id)) || seats.any((s) => session.manages(s.unit.id)));
        final canSetPosition = current != null && session.manages(current.id) && !isMe;
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              const SheetHandle(),
              const SizedBox(height: 16),
              Center(child: InitialsAvatar(member: member, size: 76)),
              const SizedBox(height: 10),
              Text(
                member.name,
                textAlign: TextAlign.center,
                style: const TextStyle(color: OrgColors.text, fontSize: 21, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 2),
              Text(
                [
                  if (member.occupation.isNotEmpty) member.occupation,
                  if (member.memberSince > 0) 'Member since ${member.memberSince}',
                ].join(' · '),
                textAlign: TextAlign.center,
                style: const TextStyle(color: OrgColors.muted, fontSize: 13),
              ),
              if (!member.isActive) ...[
                const SizedBox(height: 8),
                Center(
                  child: TextPill(
                    text: [member.status.label, if (member.statusNote.isNotEmpty) member.statusNote].join(' · '),
                    color: OrgColors.warning,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              if (!isMe && member.localPhone.isNotEmpty)
                Row(
                  children: [
                    for (final method in ContactMethod.values) ...[
                      if (method != ContactMethod.call) const SizedBox(width: 8),
                      Expanded(
                        child: _ContactButton(
                          method: method,
                          primary: method == ContactMethod.call,
                          onTap: () => contactMember(context, member, method),
                        ),
                      ),
                    ],
                  ],
                ),
              const SizedBox(height: 16),
              // The record.
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: OrgColors.line),
                ),
                child: Column(
                  children: [
                    _Detail(
                      icon: Icons.phone_outlined,
                      label: 'Mobile',
                      value: member.displayPhone,
                      onLongPress: member.localPhone.isEmpty
                          ? null
                          : () {
                              Clipboard.setData(ClipboardData(text: '+91${member.localPhone}'));
                              showOrgSnack(context, 'Number copied.');
                            },
                    ),
                    if (home != null)
                      _Detail(icon: Icons.home_work_outlined, label: 'Branch', value: home.name),
                    if (member.membershipNumber.isNotEmpty)
                      _Detail(icon: Icons.badge_outlined, label: 'Membership no.', value: member.membershipNumber),
                  ],
                ),
              ),
              if (seats.isNotEmpty) ...[
                const SizedBox(height: 20),
                const OrgSectionTitle('Positions held'),
                const SizedBox(height: 10),
                for (final seat in seats)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: OrgCard(
                      padding: const EdgeInsets.all(12),
                      onTap: !session.canSee(seat.unit.id)
                          ? null
                          : () => _thenOnHost(context, (host) {
                                if (seat.unit.id != currentUnitId) openCommittee(host, seat.unit.id);
                              }),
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
                                  style: TextStyle(
                                    color: seat.role == CommitteeRole.member ? OrgColors.muted : OrgColors.brandRed,
                                    fontSize: 12,
                                    fontWeight: seat.role == CommitteeRole.member ? FontWeight.w400 : FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            seat.unit.id == currentUnitId
                                ? Icons.check_rounded
                                : session.canSee(seat.unit.id)
                                    ? Icons.chevron_right_rounded
                                    : Icons.lock_outline_rounded,
                            color: OrgColors.muted,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
              if (canManage || canSetPosition) ...[
                const SizedBox(height: 20),
                const OrgSectionTitle('Keep the record'),
                const SizedBox(height: 10),
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: OrgColors.line),
                  ),
                  child: Column(
                    children: [
                      if (canSetPosition && member.isActive)
                        _ManageRow(
                          icon: Icons.star_outline_rounded,
                          title: 'Position on ${current.name}',
                          detail: current.seats
                                  .where((s) => s.memberId == memberId)
                                  .firstOrNull
                                  ?.role
                                  .labelAt(current.level) ??
                              'Not on this committee',
                          onTap: () => _thenOnHost(context, (host) => showPositionSheet(host, current, member)),
                        ),
                      if (canManage) ...[
                        _ManageRow(
                          icon: Icons.edit_outlined,
                          title: 'Edit details',
                          detail: 'Name, mobile, occupation, membership no.',
                          onTap: () => _thenOnHost(context, (host) => showMemberForm(host, member: member)),
                        ),
                        if (member.isActive)
                          _ManageRow(
                            icon: Icons.move_down_rounded,
                            title: 'Transfer to another branch',
                            detail: home == null ? '' : 'Now in ${home.name}',
                            onTap: () => _thenOnHost(context, (host) => transferMember(host, member)),
                          ),
                        _ManageRow(
                          icon: Icons.verified_user_outlined,
                          title: 'Membership status',
                          detail: member.status.label,
                          last: true,
                          onTap: () => _thenOnHost(context, (host) => showStatusSheet(host, member)),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _ContactButton extends StatelessWidget {
  const _ContactButton({required this.method, required this.primary, required this.onTap});

  final ContactMethod method;
  final bool primary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = method == ContactMethod.whatsapp ? const Color(0xFF1FA855) : OrgColors.brandRed;
    return Material(
      color: primary ? color : color.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: () {
          HapticFeedback.lightImpact();
          onTap();
        },
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            children: [
              Icon(method.icon, color: primary ? Colors.white : color, size: 22),
              const SizedBox(height: 4),
              Text(
                method.label,
                style: TextStyle(
                  color: primary ? Colors.white : color,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Detail extends StatelessWidget {
  const _Detail({required this.icon, required this.label, required this.value, this.onLongPress});

  final IconData icon;
  final String label;
  final String value;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onLongPress: onLongPress,
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        child: Row(
          children: [
            Icon(icon, size: 18, color: OrgColors.muted),
            const SizedBox(width: 10),
            SizedBox(
              width: 112,
              child: Text(label, style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
            ),
            Expanded(
              child: Text(
                value,
                textAlign: TextAlign.end,
                style: const TextStyle(color: OrgColors.text, fontSize: 13.5, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ManageRow extends StatelessWidget {
  const _ManageRow({
    required this.icon,
    required this.title,
    required this.detail,
    required this.onTap,
    this.last = false,
  });

  final IconData icon;
  final String title;
  final String detail;
  final VoidCallback onTap;
  final bool last;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
        decoration: BoxDecoration(
          border: last ? null : const Border(bottom: BorderSide(color: OrgColors.line)),
        ),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: OrgColors.brandRed.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 18, color: OrgColors.brandRed),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                  if (detail.isNotEmpty)
                    Text(detail, style: const TextStyle(color: OrgColors.muted, fontSize: 12)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
          ],
        ),
      ),
    );
  }
}
