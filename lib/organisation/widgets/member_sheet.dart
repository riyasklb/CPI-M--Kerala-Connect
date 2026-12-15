import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/org_models.dart';
import '../data/org_repository.dart';
import '../data/org_session.dart';
import '../org_routes.dart';
import '../org_ui.dart';
import '../screens/journey_screen.dart' show openJourney;
import 'party_record.dart';
import 'member_photo.dart';
import '../data/org_api.dart';
import '../utils/org_format.dart';
import 'member_manage.dart';
import '../../geography/geo_models.dart';
import '../../geography/geo_repository.dart';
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
      listenable: Listenable.merge([repo, GeoRepository.instance]),
      builder: (context, _) {
        final member = repo.member(memberId);
        final seats = repo.seatsOf(memberId);
        final home = member.homeBranchId != null && repo.hasUnit(member.homeBranchId!)
            ? repo.unit(member.homeBranchId!)
            : null;
        final current = currentUnitId != null && repo.hasUnit(currentUnitId!) ? repo.unit(currentUnitId!) : null;
        final isMe = memberId == session.memberId;
        final office = repo.isStateOffice(session.memberId);
        // In no branch and on no committee: a Booths & wards admin, say.
        final unattached = home == null && seats.isEmpty;
        final canManage = !isMe &&
            session.isSecretary &&
            ((home != null && session.manages(home.id)) ||
                seats.any((s) => session.manages(s.unit.id)) ||
                (office && unattached));
        final geo = GeoRepository.instance;
        final geoRoles = geo.rolesOf(memberId);
        final canSetPosition = current != null && session.manages(current.id) && !isMe;
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              const SheetHandle(),
              const SizedBox(height: 16),
              Center(
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    GestureDetector(
                      onTap: member.photoPath != null
                          ? () => showMemberPhoto(context, member)
                          : (canManage || isMe)
                              ? () => showPhotoOptions(context, member)
                              : null,
                      child: Hero(
                        tag: 'member-photo-${member.id}',
                        child: InitialsAvatar(member: member, size: 88),
                      ),
                    ),
                    if (canManage || isMe)
                      Positioned(
                        right: -4,
                        bottom: 0,
                        child: Material(
                          color: OrgColors.brandRed,
                          shape: const CircleBorder(side: BorderSide(color: Colors.white, width: 2)),
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: () => showPhotoOptions(context, member),
                            child: const Padding(
                              padding: EdgeInsets.all(6),
                              child: Icon(Icons.photo_camera_rounded, size: 15, color: Colors.white),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Text(
                member.name,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: 'Fraunces',
                  fontFamilyFallback: ['NotoSerifMalayalam', 'NotoSansMalayalam'],
                  color: OrgColors.text,
                  fontSize: 23,
                  fontWeight: FontWeight.w700,
                ),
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
              if (isMe || canManage || office) _PersonalDetails(memberId: memberId),
              PartyRecord(
                memberId: memberId,
                canSee: isMe || canManage || office,
                canManage: canManage || (office && !isMe),
                onOpenJourney: (id) => _thenOnHost(context, (host) => openJourney(host, id)),
              ),
              if (unattached) ...[
                const SizedBox(height: 12),
                _UnattachedCard(
                  member: member,
                  canAct: office && !isMe && member.isActive,
                  onBranch: () => _thenOnHost(context, (host) => transferMember(host, member)),
                  onCommittee: () => _thenOnHost(context, (host) async {
                    final unit = await _pickCommittee(host);
                    if (unit != null && host.mounted) await showPositionSheet(host, unit, member);
                  }),
                ),
              ],
              if (geoRoles.isNotEmpty || (office && !isMe)) ...[
                const SizedBox(height: 20),
                _GeoRolesSection(member: member, roles: geoRoles, canManage: office && !isMe),
              ],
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
              if (canManage || canSetPosition || (office && !isMe && member.isActive && !unattached)) ...[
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
                      if (office && !isMe && member.isActive && !unattached)
                        _ManageRow(
                          icon: Icons.group_add_outlined,
                          title: 'Add to a committee',
                          detail: 'Any committee in Kerala',
                          onTap: () => _thenOnHost(context, (host) async {
                            final unit = await _pickCommittee(host);
                            if (unit != null && host.mounted) await showPositionSheet(host, unit, member);
                          }),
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

/// Email, address, blood group, education and birthday: shown to the member
/// and their secretaries only (the server returns nothing to anyone else).
class _PersonalDetails extends StatefulWidget {
  const _PersonalDetails({required this.memberId});

  final String memberId;

  @override
  State<_PersonalDetails> createState() => _PersonalDetailsState();
}

class _PersonalDetailsState extends State<_PersonalDetails> {
  late final Future<MemberDetails?> _future =
      OrgApi.memberDetails(widget.memberId).then<MemberDetails?>((d) => d, onError: (_) => null);

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<MemberDetails?>(
      future: _future,
      builder: (context, snap) {
        final d = snap.data;
        if (d == null) return const SizedBox.shrink();
        final rows = <Widget>[
          if (d.email.isNotEmpty) _Detail(icon: Icons.mail_outline_rounded, label: 'Email', value: d.email),
          if (d.birthDate != null) _Detail(icon: Icons.cake_outlined, label: 'Date of birth', value: formatDate(d.birthDate!)),
          if (d.bloodGroup.isNotEmpty) _Detail(icon: Icons.bloodtype_outlined, label: 'Blood group', value: d.bloodGroup),
          if (d.education.isNotEmpty) _Detail(icon: Icons.school_outlined, label: 'Education', value: d.education),
          if (d.address.isNotEmpty) _Detail(icon: Icons.home_outlined, label: 'Address', value: d.address),
        ];
        if (rows.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: OrgColors.line),
            ),
            child: Column(children: rows),
          ),
        );
      },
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


/// "Not in a branch or committee yet", with the State office's fixes.
class _UnattachedCard extends StatelessWidget {
  const _UnattachedCard({
    required this.member,
    required this.canAct,
    required this.onBranch,
    required this.onCommittee,
  });

  final Member member;
  final bool canAct;
  final VoidCallback onBranch;
  final VoidCallback onCommittee;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: OrgColors.warning.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: OrgColors.warning.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              Icon(Icons.info_outline_rounded, size: 18, color: OrgColors.warning),
              SizedBox(width: 8),
              Expanded(
                child: Text('Not in a branch or committee yet',
                    style: TextStyle(color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w800)),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            canAct
                ? 'Uses the app for booths and wards only. If ${member.name} is a party member, put them in '
                    'their branch; if they sit on a committee, add them there. Their booth work stays as it is.'
                : 'Uses the app for booths and wards only.',
            style: const TextStyle(color: OrgColors.muted, fontSize: 12.5, height: 1.35),
          ),
          if (canAct) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: onBranch,
                    icon: const Icon(Icons.home_work_outlined, size: 18),
                    label: const Text('Put in a branch'),
                    style: orgOutlinedButton,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: onCommittee,
                    icon: const Icon(Icons.group_add_outlined, size: 18),
                    label: const Text('Add to committee'),
                    style: orgOutlinedButton,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Booths & wards areas someone looks after; the State office can change them.
class _GeoRolesSection extends StatelessWidget {
  const _GeoRolesSection({required this.member, required this.roles, required this.canManage});

  final Member member;
  final List<GeoRole> roles;
  final bool canManage;

  Future<void> _run(BuildContext context, Future<void> Function() action, String done) async {
    try {
      await action();
      if (context.mounted) showOrgSnack(context, done);
    } catch (_) {
      if (context.mounted) showOrgSnack(context, 'Could not save. Check your connection and try again.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final geo = GeoRepository.instance;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const OrgSectionTitle('Booths & wards'),
        const SizedBox(height: 10),
        if (roles.isEmpty)
          const Text('No booth or ward areas.', style: TextStyle(color: OrgColors.muted, fontSize: 13)),
        for (final r in roles)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: OrgCard(
              padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
              child: Row(
                children: [
                  Icon(r.localBodyId != null ? Icons.location_city_rounded : Icons.how_to_vote_rounded,
                      color: OrgColors.brandRed),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(geo.roleAreaName(r),
                            style: const TextStyle(color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w700)),
                        Text(
                          r.canVerify ? 'Can add, edit and approve' : 'Can add and edit · someone else approves',
                          style: TextStyle(
                            color: r.canVerify ? OrgColors.success : OrgColors.muted,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (canManage)
                    PopupMenuButton<String>(
                      icon: const Icon(Icons.more_vert_rounded, color: OrgColors.muted),
                      onSelected: (v) => switch (v) {
                        'approve' => _run(context, () => geo.setRoleCanVerify(r, !r.canVerify),
                            r.canVerify ? '${member.name} can no longer approve.' : '${member.name} can now approve.'),
                        _ => _run(context, () => geo.removeRole(r), 'Area removed.'),
                      },
                      itemBuilder: (_) => [
                        PopupMenuItem(
                          value: 'approve',
                          child: Text(r.canVerify ? 'Stop approving' : 'Allow approving'),
                        ),
                        const PopupMenuItem(value: 'remove', child: Text('Remove this area')),
                      ],
                    ),
                ],
              ),
            ),
          ),
        if (canManage)
          OutlinedButton.icon(
            onPressed: () async {
              final picked = await showOrgSheet<(String?, String?, bool)>(context, const _AreaPickSheet());
              if (picked == null || !context.mounted) return;
              await _run(
                context,
                () => geo.assignRole(member.id, localBodyId: picked.$1, acId: picked.$2, canVerify: picked.$3),
                'Area given to ${member.name}.',
              );
            },
            icon: const Icon(Icons.add_location_alt_outlined),
            label: const Text('Give a booth or ward area'),
            style: orgOutlinedButton,
          ),
      ],
    );
  }
}

/// Pick a local body or constituency, and whether they may approve.
class _AreaPickSheet extends StatefulWidget {
  const _AreaPickSheet();

  @override
  State<_AreaPickSheet> createState() => _AreaPickSheetState();
}

class _AreaPickSheetState extends State<_AreaPickSheet> {
  String _q = '';
  bool _approve = false;

  @override
  Widget build(BuildContext context) {
    final geo = GeoRepository.instance;
    final q = _q.trim().toLowerCase();
    // Over a thousand places: a few at a time, and search for the rest.
    final lbs = geo.allLocalBodies.where((l) => q.isEmpty || GeoRepository.localBodyMatches(l, q)).take(20).toList();
    final acs = geo.allConstituencies
        .where((a) => q.isEmpty || a.name.toLowerCase().contains(q) || '${a.number}' == q)
        .take(20)
        .toList();
    return OrgSheet(
      title: 'Give an area',
      subtitle: 'They can then add and fix wards, booths and roll PDFs there',
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _approve,
          activeColor: OrgColors.brandRed,
          onChanged: (v) => setState(() => _approve = v),
          title: const Text('Can also approve', style: TextStyle(fontWeight: FontWeight.w700)),
          subtitle: const Text('Off: someone else checks their work'),
        ),
        TextField(
          onChanged: (v) => setState(() => _q = v),
          decoration: orgInput('Search local body or constituency', icon: Icons.search_rounded),
        ),
        const SizedBox(height: 8),
        if (lbs.isEmpty && acs.isEmpty)
          const EmptyHint(icon: Icons.map_outlined, message: 'No area matches.'),
        for (final l in lbs)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.location_city_rounded, color: OrgColors.brandRed),
            title: Text(l.name, style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text(geo.localBodyDetail(l)),
            onTap: () => Navigator.of(context).pop((l.id, null, _approve)),
          ),
        for (final a in acs)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.how_to_vote_rounded, color: OrgColors.brandRed),
            title: Text('${a.number} ${a.name}', style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: const Text('Assembly constituency'),
            onTap: () => Navigator.of(context).pop((null, a.id, _approve)),
          ),
      ],
    );
  }
}

/// Any committee in Kerala, by name or place.
Future<OrgUnit?> _pickCommittee(BuildContext context) =>
    showOrgSheet<OrgUnit>(context, const _CommitteePickSheet());

class _CommitteePickSheet extends StatefulWidget {
  const _CommitteePickSheet();

  @override
  State<_CommitteePickSheet> createState() => _CommitteePickSheetState();
}

class _CommitteePickSheetState extends State<_CommitteePickSheet> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final units = _q.trim().isEmpty ? const <OrgUnit>[] : repo.search(_q).units;
    return OrgSheet(
      title: 'Add to which committee?',
      children: [
        TextField(
          autofocus: true,
          onChanged: (v) => setState(() => _q = v),
          decoration: orgInput('Committee name or place', icon: Icons.search_rounded),
        ),
        const SizedBox(height: 8),
        if (_q.trim().isEmpty)
          const Text('Type a district, area, local or branch name.',
              style: TextStyle(color: OrgColors.muted, fontSize: 12.5))
        else if (units.isEmpty)
          const EmptyHint(icon: Icons.search_off_rounded, message: 'No committee matches.'),
        for (final u in units)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: LevelBadge(level: u.level),
            title: Text(u.name, style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text(u.place),
            onTap: () => Navigator.of(context).pop(u),
          ),
      ],
    );
  }
}
