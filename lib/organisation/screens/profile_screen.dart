import 'package:flutter/material.dart' hide Text;

import '../../access/access_hub_screen.dart' show AccessService;
import '../../access/my_access.dart';
import 'package:flutter/services.dart';

import '../data/org_models.dart';
import '../data/org_repository.dart';
import '../data/org_session.dart';
import '../org_routes.dart';
import '../org_ui.dart';
import '../widgets/party_record.dart';
import '../widgets/org_visuals.dart';
import '../widgets/account_actions.dart';
import '../../l10n/language_picker.dart';
import '../../l10n/l10n.dart';
import '../../app_features.dart';
import '../../geography/geo_repository.dart';
import '../../backend/backend.dart';
import '../data/org_api.dart';
import '../widgets/member_photo.dart';
import '../widgets/my_profile_edit.dart';

/// Profile of the logged-in member: photo, their own details (which they
/// can change), positions, party record, language and sign out.
class OrgProfileScreen extends StatefulWidget {
  const OrgProfileScreen({super.key});

  @override
  State<OrgProfileScreen> createState() => _OrgProfileScreenState();
}

class _OrgProfileScreenState extends State<OrgProfileScreen> {
  Future<MemberDetails?>? _details;
  MemberDetails? _lastDetails;
  String? _loadedFor;

  void _load(String memberId) {
    _loadedFor = memberId;
    _details = OrgApi.memberDetails(memberId).then<MemberDetails?>((d) => d, onError: (_) => null);
  }

  Future<void> _edit(Member me) async {
    final saved = await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => EditMyProfileScreen(member: me, details: _lastDetails),
    ));
    if (saved == true && mounted) {
      setState(() => _load(me.id));
      try {
        await Backend.refresh();
      } catch (_) {}
    }
  }

  void _photo(Member me) {
    if (me.photoPath != null) {
      showMemberPhoto(context, me);
    } else {
      showPhotoOptions(context, me);
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final session = OrgSession.instance;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: ListenableBuilder(
        listenable: Listenable.merge([repo, session]),
        builder: (context, _) {
          final me = session.me;
          final unit = session.unit;
          final seats = repo.seatsOf(me.id);
          final myOpen = repo.actionsAssignedTo(me.id).length;
          final received = repo.circularsFor(me.id);
          final top = MediaQuery.paddingOf(context).top;
          final memberId = session.memberId;
          if (memberId != null && memberId != _loadedFor) _load(memberId);

          return PullToRefreshList(
            key: ValueKey(unit.id),
            padding: const EdgeInsets.only(bottom: 130),
            children: [
              Container(
                decoration: const BoxDecoration(
                  gradient: OrgColors.header,
                  borderRadius: BorderRadius.vertical(bottom: Radius.circular(30)),
                ),
                padding: EdgeInsets.fromLTRB(20, top + 24, 20, 24),
                child: Column(
                  children: [
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        GestureDetector(
                          onTap: memberId == null ? null : () => _photo(me),
                          child: Hero(
                            tag: 'member-photo-${me.id}',
                            child: Container(
                              padding: const EdgeInsets.all(3),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(color: const Color(0xFFE9BE72), width: 2),
                              ),
                              child: InitialsAvatar(member: me, size: 100, onDark: true),
                            ),
                          ),
                        ),
                        if (memberId != null)
                          Positioned(
                            right: -2,
                            bottom: 2,
                            child: Material(
                              color: Colors.white,
                              shape: const CircleBorder(),
                              elevation: 2,
                              child: InkWell(
                                customBorder: const CircleBorder(),
                                onTap: () => showPhotoOptions(context, me),
                                child: const Padding(
                                  padding: EdgeInsets.all(7),
                                  child: Icon(Icons.photo_camera_rounded, size: 18, color: OrgColors.brandRed),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      me.name,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontFamily: 'Fraunces',
                        fontFamilyFallback: ['NotoSerifMalayalam', 'NotoSansMalayalam'],
                        color: Colors.white,
                        fontSize: 26,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      session.isDataAdmin
                          ? 'Booths & wards · ${GeoRepository.instance.areaNames.join(', ')}'
                          : '${(session.isSecretary ? CommitteeRole.secretary : CommitteeRole.member).labelAt(unit.level)}, ${unit.name}',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 13),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (!session.isDataAdmin) LevelBadge(level: unit.level, onDark: true, long: true),
                        if (me.occupation.isNotEmpty) _Chip(icon: Icons.work_outline_rounded, text: me.occupation),
                        if (me.memberSince > 0) _Chip(icon: Icons.badge_outlined, text: 'Member since ${me.memberSince}'),
                        _Chip(icon: Icons.call_outlined, text: me.displayPhone),
                      ],
                    ),
                    if (memberId != null) ...[
                      const SizedBox(height: 14),
                      OutlinedButton.icon(
                        onPressed: () => _edit(me),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: BorderSide(color: Colors.white.withValues(alpha: 0.7)),
                          shape: const StadiumBorder(),
                          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                        ),
                        icon: const Icon(Icons.edit_rounded, size: 17),
                        label: const Text('Edit profile'),
                      ),
                    ],
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Only when there is something to count: with meetings and
                    // tasks off, someone who gets no circulars has no tiles.
                    if (AppFeatures.tasks || OrgSession.instance.receivesCirculars)
                    FadeSlideIn(
                      index: 0,
                      child: SizedBox(
                        height: 118,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Meeting attendance is in the party record below.
                            if (AppFeatures.tasks) ...[
                            Expanded(
                              child: _StatTile(
                                value: '$myOpen',
                                label: 'Tasks on you',
                                color: OrgColors.info,
                                icon: Icons.task_alt_rounded,
                              ),
                            ),
                            ],
                            if (OrgSession.instance.receivesCirculars && AppFeatures.tasks)
                              const SizedBox(width: 10),
                            if (OrgSession.instance.receivesCirculars)
                            Expanded(
                              child: _StatTile(
                                value: '${received.length}',
                                label: 'Circulars received',
                                color: OrgColors.warning,
                                icon: Icons.mark_email_read_rounded,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (AppFeatures.tasks || OrgSession.instance.receivesCirculars)
                      const SizedBox(height: 38),
                    const FadeSlideIn(index: 2, child: WhatICanDoCard()),
                    ValueListenableBuilder<bool>(
                      valueListenable: AccessService.canGive,
                      builder: (context, canGive, _) => !canGive
                          ? const SizedBox.shrink()
                          : Padding(
                              padding: const EdgeInsets.only(top: 10),
                              child: OutlinedButton.icon(
                                onPressed: () => AccessService.open(context),
                                style: orgOutlinedButton,
                                icon: const Icon(Icons.key_rounded),
                                label: ValueListenableBuilder<int>(
                                  valueListenable: AccessService.review,
                                  builder: (context, n, _) =>
                                      Text(n == 0 ? 'Manage access' : 'Manage access · $n to check'),
                                ),
                              ),
                            ),
                    ),
                    if (memberId != null) ...[
                      const SizedBox(height: 24),
                      OrgSectionTitle(
                        'About me',
                        trailing: TextButton.icon(
                          onPressed: () => _edit(me),
                          style: TextButton.styleFrom(foregroundColor: OrgColors.brandRed),
                          icon: const Icon(Icons.edit_rounded, size: 16),
                          label: const Text('Edit'),
                        ),
                      ),
                      const SizedBox(height: 10),
                      FutureBuilder<MemberDetails?>(
                        future: _details,
                        builder: (context, snap) {
                          if (snap.hasData) _lastDetails = snap.data;
                          return AboutMeCard(member: me, details: snap.data, onEdit: () => _edit(me));
                        },
                      ),
                      const SizedBox(height: 24),
                    ],
                    if (seats.isNotEmpty) ...[
                      const FadeSlideIn(index: 2, child: OrgSectionTitle('Positions held')),
                      const SizedBox(height: 10),
                    ],
                    for (var i = 0; i < seats.length; i++)
                      FadeSlideIn(
                        index: 3 + i,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: _PositionTile(seat: seats[i]),
                        ),
                      ),
                    if (OrgSession.instance.memberId != null)
                      PartyRecord(
                        memberId: OrgSession.instance.memberId!,
                        canSee: true,
                        canManage: false,
                      ),
                    const SizedBox(height: 24),
                    const OrgSectionTitle('Settings'),
                    const SizedBox(height: 10),
                    OrgCard(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Column(
                        children: [
                          _SettingRow(
                            icon: Icons.translate_rounded,
                            title: 'Language',
                            value: AppLanguage.instance.lang.label,
                            onTap: () => showLanguagePicker(context),
                          ),
                          const Divider(height: 1, indent: 52, color: OrgColors.line),
                          const _SettingRow(
                            icon: Icons.notifications_none_rounded,
                            title: 'Notifications',
                            value: AppFeatures.circulars ? 'Circulars' : 'Meetings, tasks',
                          ),
                          const Divider(height: 1, indent: 52, color: OrgColors.line),
                          const _SettingRow(
                            icon: Icons.lock_outline_rounded,
                            title: 'Privacy',
                            value: 'Phone numbers hidden',
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: () => confirmSignOut(context),
                      style: orgOutlinedButton,
                      icon: const Icon(Icons.logout_rounded),
                      label: const Text('Sign out'),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Sample data for demonstration. All names are fictional.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: OrgColors.muted, fontSize: 11.5),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: Colors.white),
          const SizedBox(width: 5),
          Text(
            text,
            style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.value,
    required this.label,
    required this.color,
    required this.icon,
  });

  final String value;
  final String label;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return OrgCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 20),
          const Spacer(),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(color: color, fontSize: 22, fontWeight: FontWeight.w700),
            ),
          ),
          Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: OrgColors.muted, fontSize: 11.5, height: 1.2),
          ),
        ],
      ),
    );
  }
}

class _PositionTile extends StatelessWidget {
  const _PositionTile({required this.seat});

  final SeatInfo seat;

  @override
  Widget build(BuildContext context) {
    final canOpen = OrgSession.instance.canSee(seat.unit.id);
    return OrgCard(
      onTap: canOpen ? () => openCommittee(context, seat.unit.id) : null,
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: seat.unit.level.color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(seat.unit.level.icon, color: seat.unit.level.color, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  seat.unit.name,
                  style: const TextStyle(
                    color: OrgColors.text,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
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
            canOpen ? Icons.chevron_right_rounded : Icons.lock_outline_rounded,
            color: OrgColors.muted,
          ),
        ],
      ),
    );
  }
}

class _SettingRow extends StatelessWidget {
  const _SettingRow({
    required this.icon,
    required this.title,
    required this.value,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final row = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Icon(icon, color: OrgColors.brandRed, size: 22),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                color: OrgColors.text,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(value, textAlign: TextAlign.end, style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
          ),
          if (onTap != null)
            const Icon(Icons.chevron_right_rounded, color: OrgColors.muted, size: 20),
        ],
      ),
    );
    return onTap == null ? row : InkWell(onTap: onTap, child: row);
  }
}
