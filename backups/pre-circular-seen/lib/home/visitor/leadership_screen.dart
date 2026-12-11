import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../../organisation/data/org_repository.dart';
import '../../organisation/org_ui.dart';
import '../../l10n/l10n.dart';
import '../public_content.dart';
import '../public_post_forms.dart' show pickOnePhoto;
import 'explore_org_screen.dart' show openCommittee;
import 'visitor_widgets.dart';

// Who leads the party in Kerala: the Polit Bureau members from Kerala, the
// State Secretariat, the State Control Commission and the 14 district
// secretaries with their offices. From cpimkerala.org/leadership.

const String keralaLeadershipUrl = 'https://www.cpimkerala.org/index.php/leadership?committe=24';

/// [group] picks the first tab: secretariat, pb, district or
/// control_commission.
void openLeadership(BuildContext context, [String group = 'secretariat']) {
  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => LeadershipScreen(initialGroup: group)));
}

class LeadershipScreen extends StatefulWidget {
  const LeadershipScreen({super.key, this.initialGroup = 'secretariat'});

  final String initialGroup;

  @override
  State<LeadershipScreen> createState() => _LeadershipScreenState();
}

/// The bodies shown as tabs, in order.
const _tabs = [
  (group: 'secretariat', label: 'State Secretariat', icon: Icons.groups_2_rounded),
  (group: 'pb', label: 'Polit Bureau', icon: Icons.star_rounded),
  (group: 'central_committee', label: 'Central Committee', icon: Icons.account_balance_rounded),
  (group: 'district', label: 'District secretaries', icon: Icons.location_city_rounded),
  (group: 'control_commission', label: 'Control Commission', icon: Icons.balance_rounded),
];

/// "Polit Bureau member" and the like, for a body.
String leaderGroupLabel(String group) => switch (group) {
      'pb' => 'Polit Bureau',
      'central_committee' => 'Central Committee',
      'secretariat' => 'State Secretariat',
      'control_commission' => 'State Control Commission',
      'district' => 'District Committee',
      _ => '',
    };

String _memberLabel(String group) => switch (group) {
      'pb' => 'Polit Bureau member',
      'central_committee' => 'Central Committee member',
      'secretariat' => 'Secretariat member',
      'control_commission' => 'Commission member',
      _ => '',
    };

class _LeadershipScreenState extends State<LeadershipScreen> {
  late String _group = widget.initialGroup;
  final _chipKeys = {for (final t in _tabs) t.group: GlobalKey()};

  @override
  void initState() {
    super.initState();
    // Bring the starting tab into view when it is off to the right.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _chipKeys[_group]?.currentContext;
      if (ctx != null) Scrollable.ensureVisible(ctx, alignment: 0.5);
    });
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: OrgColors.background,
        body: ListenableBuilder(
          listenable: PublicContent.instance,
          builder: (context, _) {
            final c = PublicContent.instance;
            final office = c.leadersIn('public_office');
            final people = c.leadersIn(_group);
            // The body's head (State Secretary, General Secretary,
            // Chairman) gets the big card; everyone else the grid.
            final head = people.where((l) => l.role.isNotEmpty).firstOrNull;
            final rest = [for (final l in people) if (!identical(l, head)) l];
            return ListView(
              padding: EdgeInsets.only(bottom: 32 + MediaQuery.paddingOf(context).bottom),
              children: [
                _Header(top: top),
                for (final l in office)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                    child: _PublicOfficeCard(leader: l),
                  ),
                const SizedBox(height: 14),
                SizedBox(
                  height: 42,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: _tabs.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (context, i) {
                      final t = _tabs[i];
                      final on = t.group == _group;
                      final count = c.leadersIn(t.group).length;
                      return GestureDetector(
                        key: _chipKeys[t.group],
                        onTap: () => setState(() => _group = t.group),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          padding: const EdgeInsets.only(left: 12, right: 6),
                          decoration: BoxDecoration(
                            color: on ? OrgColors.brandRed : Colors.white,
                            borderRadius: BorderRadius.circular(21),
                            border: Border.all(color: on ? OrgColors.brandRed : OrgColors.line),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(t.icon, size: 16, color: on ? Colors.white : OrgColors.brandRed),
                              const SizedBox(width: 6),
                              Text(
                                t.label,
                                style: TextStyle(
                                  color: on ? Colors.white : OrgColors.text,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                constraints: const BoxConstraints(minWidth: 24),
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                                decoration: BoxDecoration(
                                  color: on
                                      ? Colors.white.withValues(alpha: 0.22)
                                      : OrgColors.brandRed.withValues(alpha: 0.08),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  '$count',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: on ? Colors.white : OrgColors.brandRed,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 14),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  child: KeyedSubtree(
                    key: ValueKey(_group),
                    child: people.isEmpty
                        ? const Padding(
                            padding: EdgeInsets.all(24),
                            child: EmptyHint(icon: Icons.groups_outlined, message: 'Nothing here yet.'),
                          )
                        : _group == 'district'
                            ? Column(
                                children: [
                                  for (final l in people)
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                                      child: _DistrictSecretaryCard(leader: l),
                                    ),
                                ],
                              )
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (head != null)
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                                      child: _HeadCard(leader: head, group: _group, total: people.length),
                                    ),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 16),
                                    child: GridView.builder(
                                      padding: EdgeInsets.zero,
                                      shrinkWrap: true,
                                      physics: const NeverScrollableScrollPhysics(),
                                      itemCount: rest.length,
                                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                        crossAxisCount: 2,
                                        mainAxisSpacing: 10,
                                        crossAxisSpacing: 10,
                                        mainAxisExtent: 186,
                                      ),
                                      itemBuilder: (context, i) => _LeaderCard(leader: rest[i], group: _group),
                                    ),
                                  ),
                                ],
                              ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                  child: OutlinedButton.icon(
                    onPressed: () => openLink(context, keralaLeadershipUrl),
                    style: orgOutlinedButton,
                    icon: const Icon(Icons.open_in_new_rounded, size: 18),
                    label: const Text('Leadership on cpimkerala.org'),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.top});

  final double top;

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: const BoxDecoration(
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFD01414), Color(0xFF8E0606), Color(0xFF4E0202)],
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            right: -30,
            bottom: -40,
            child: Opacity(
              opacity: 0.12,
              child: Image.asset('assets/images/cpim_emblem.png', width: 200),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(4, top + 2, 20, 22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                IconButton(
                  tooltip: tr('Back'),
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
                ),
                const Padding(
                  padding: EdgeInsets.only(left: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Leadership',
                        style: TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Who leads the party in Kerala, and how to reach your district office.',
                        style: TextStyle(color: Colors.white70, fontSize: 13.5, height: 1.4),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Round red initials badge.
class InitialsBadge extends StatelessWidget {
  const InitialsBadge({super.key, required this.initials, this.size = 56, this.onDark = false});

  final String initials;
  final double size;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: onDark ? Colors.white.withValues(alpha: 0.16) : null,
        gradient: onDark
            ? null
            : const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFFE02020), Color(0xFF8E0606)],
              ),
        border: onDark ? Border.all(color: Colors.white.withValues(alpha: 0.6), width: 1.5) : null,
      ),
      child: Text(
        initials,
        style: TextStyle(color: Colors.white, fontSize: size * 0.32, fontWeight: FontWeight.w800),
      ),
    );
  }
}

/// The leader's official photo when the party has uploaded one, otherwise
/// their initials. Photos come only from the party, through the app.
class LeaderAvatar extends StatelessWidget {
  const LeaderAvatar({super.key, required this.leader, this.size = 56, this.onDark = false});

  final PublicLeader leader;
  final double size;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final photo = PublicContent.instance.photoOf(leader);
    final badge = InitialsBadge(initials: leader.initials, size: size, onDark: onDark);
    if (photo == null) return badge;
    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(2.5),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: onDark
            ? null
            : const LinearGradient(colors: [Color(0xFFE02020), Color(0xFFF2B233)]),
        color: onDark ? Colors.white.withValues(alpha: 0.7) : null,
      ),
      child: ClipOval(
        child: PublicImage(
          photo,
          alignment: Alignment.topCenter,
          cacheWidth: (size * 3).round(),
          fallback: badge,
        ),
      ),
    );
  }
}

/// Small round Facebook / X buttons for a leader's official pages.
class _SocialDots extends StatelessWidget {
  const _SocialDots({required this.leader, this.onDark = false});

  final PublicLeader leader;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    Widget dot(IconData icon, Color color, String url, String tip) => Tooltip(
          message: tr(tip),
          child: InkResponse(
            radius: 20,
            onTap: () => openLink(context, url),
            child: Container(
              width: 30,
              height: 30,
              margin: const EdgeInsets.symmetric(horizontal: 3),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: onDark ? Colors.white.withValues(alpha: 0.16) : color.withValues(alpha: 0.10),
              ),
              child: Icon(icon, size: 16, color: onDark ? Colors.white : color),
            ),
          ),
        );
    final fb = leader.facebook;
    final tw = leader.twitter;
    if ((fb ?? '').isEmpty && (tw ?? '').isEmpty) return const SizedBox(height: 30);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (fb != null && fb.isNotEmpty) dot(Icons.facebook_rounded, const Color(0xFF1877F2), fb, 'Facebook'),
        if (tw != null && tw.isNotEmpty) dot(Icons.alternate_email_rounded, const Color(0xFF141414), tw, 'X'),
      ],
    );
  }
}

class _PublicOfficeCard extends StatelessWidget {
  const _PublicOfficeCard({required this.leader});

  final PublicLeader leader;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFF2A0707),
      borderRadius: BorderRadius.circular(20),
      elevation: 0,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        splashColor: Colors.transparent,
        onTap: () => showLeaderSheet(context, leader),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              LeaderAvatar(leader: leader, size: 62, onDark: true),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE8231F),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Text(
                        'In public office',
                        style: TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w800),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      leader.displayName,
                      style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      leader.displayRole,
                      style: const TextStyle(color: Colors.white70, fontSize: 12.5, height: 1.35),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The body's head: wide red card with a big avatar.
class _HeadCard extends StatelessWidget {
  const _HeadCard({required this.leader, required this.group, required this.total});

  final PublicLeader leader;
  final String group;
  final int total;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        splashColor: Colors.transparent,
        onTap: () => showLeaderSheet(context, leader),
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFC81212), Color(0xFF6E0303)],
            ),
          ),
          child: Stack(
            children: [
              Positioned(
                right: -18,
                bottom: -26,
                child: Opacity(
                  opacity: 0.10,
                  child: Image.asset('assets/images/cpim_emblem.png', width: 130),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    LeaderAvatar(leader: leader, size: 76, onDark: true),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            leader.displayRole.toUpperCase(),
                            style: const TextStyle(
                              color: Color(0xFFFFD27A),
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.8,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            leader.displayName,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                              height: 1.15,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${leaderGroupLabel(group)} · $total members',
                            style: const TextStyle(color: Colors.white70, fontSize: 12),
                          ),
                          const SizedBox(height: 8),
                          _SocialDots(leader: leader, onDark: true),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LeaderCard extends StatelessWidget {
  const _LeaderCard({required this.leader, required this.group});

  final PublicLeader leader;
  final String group;

  @override
  Widget build(BuildContext context) {
    final role = leader.role.isNotEmpty ? leader.displayRole : tr(_memberLabel(group));
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        splashColor: Colors.transparent,
        highlightColor: OrgColors.brandRed.withValues(alpha: 0.04),
        onTap: () => showLeaderSheet(context, leader),
        child: Container(
          padding: const EdgeInsets.fromLTRB(10, 16, 10, 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: OrgColors.line),
          ),
          child: Column(
            children: [
              LeaderAvatar(leader: leader, size: 68),
              const SizedBox(height: 10),
              Expanded(
                child: Column(
                  children: [
                    Text(
                      leader.displayName,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: OrgColors.text,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      role,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: OrgColors.muted, fontSize: 11.5),
                    ),
                  ],
                ),
              ),
              _SocialDots(leader: leader),
            ],
          ),
        ),
      ),
    );
  }
}

/// District secretary with the district office: call, map, open the
/// district's page.
class _DistrictSecretaryCard extends StatelessWidget {
  const _DistrictSecretaryCard({required this.leader});

  final PublicLeader leader;

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final unitId = leader.unitId;
    final unit = unitId != null && repo.hasUnit(unitId) ? repo.unit(unitId) : null;
    final office = unit?.office;
    Widget action(IconData icon, String label, VoidCallback onTap) => Expanded(
          child: OutlinedButton.icon(
            onPressed: onTap,
            style: OutlinedButton.styleFrom(
              foregroundColor: OrgColors.brandRed,
              side: const BorderSide(color: OrgColors.line),
              padding: const EdgeInsets.symmetric(vertical: 9),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
            ),
            icon: Icon(icon, size: 16),
            label: Text(label),
          ),
        );
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        splashColor: Colors.transparent,
        onTap: unit == null ? null : () => openCommittee(context, unit),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: OrgColors.line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  GestureDetector(
                    onTap: () => showLeaderSheet(context, leader),
                    child: LeaderAvatar(leader: leader, size: 52),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          unit?.place ?? '',
                          style: const TextStyle(
                            color: OrgColors.brandRed,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.3,
                          ),
                        ),
                        Text(
                          leader.displayName,
                          style: const TextStyle(color: OrgColors.text, fontSize: 16, fontWeight: FontWeight.w800),
                        ),
                        Text(
                          leader.displayRole,
                          style: const TextStyle(color: OrgColors.muted, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
                ],
              ),
              if (office != null && !office.isEmpty) ...[
                const SizedBox(height: 10),
                MetaText(
                  icon: Icons.apartment_rounded,
                  text: [office.name, office.address].where((s) => s.isNotEmpty).join(', '),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    if (office.phone.isNotEmpty)
                      action(Icons.call_rounded, office.phone,
                          () => openLink(context, 'tel:${office.phone.replaceAll(' ', '')}')),
                    if (office.phone.isNotEmpty && office.address.isNotEmpty) const SizedBox(width: 8),
                    if (office.address.isNotEmpty)
                      action(
                        Icons.map_outlined,
                        'Map',
                        () => openLink(
                          context,
                          'https://www.google.com/maps/search/?api=1&query='
                          '${Uri.encodeComponent('CPI(M) ${office.name}, ${office.address}')}',
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------ leader sheet

/// A leader's profile: photo, every body they sit on, official pages, and
/// for the State Committee secretary a way to add the official photo.
Future<void> showLeaderSheet(BuildContext context, PublicLeader leader) {
  return showOrgSheet<void>(context, _LeaderSheet(leader: leader));
}

class _LeaderSheet extends StatefulWidget {
  const _LeaderSheet({required this.leader});

  final PublicLeader leader;

  @override
  State<_LeaderSheet> createState() => _LeaderSheetState();
}

class _LeaderSheetState extends State<_LeaderSheet> {
  bool _uploading = false;

  Future<void> _changePhoto() async {
    final photo = await pickOnePhoto(context);
    if (photo == null || !mounted) return;
    setState(() => _uploading = true);
    try {
      await PublicContent.instance.setLeaderPhoto(widget.leader, photo);
      if (mounted) showOrgSnack(context, 'Photo updated.');
    } catch (_) {
      if (mounted) showOrgSnack(context, 'Could not save the photo. Please try again.');
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: PublicContent.instance,
      builder: (context, _) {
        final c = PublicContent.instance;
        final l = widget.leader;
        final rows = c.rowsFor(l.name).where((r) => r.group != 'top').toList();
        final hasPhoto = c.photoOf(l) != null;
        final fb = rows.map((r) => r.facebook).nonNulls.firstOrNull ?? l.facebook;
        final tw = rows.map((r) => r.twitter).nonNulls.firstOrNull ?? l.twitter;
        return SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
            child: Column(
              children: [
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(color: OrgColors.line, borderRadius: BorderRadius.circular(2)),
                ),
                const SizedBox(height: 18),
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    LeaderAvatar(leader: l, size: 112),
                    if (c.canSetLeaderPhoto(l))
                      Positioned(
                        right: -2,
                        bottom: -2,
                        child: Material(
                          color: OrgColors.brandRed,
                          shape: const CircleBorder(side: BorderSide(color: Colors.white, width: 3)),
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: _uploading ? null : _changePhoto,
                            child: Padding(
                              padding: const EdgeInsets.all(8),
                              child: _uploading
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                    )
                                  : const Icon(Icons.photo_camera_rounded, color: Colors.white, size: 18),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  l.displayName,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: OrgColors.text, fontSize: 22, fontWeight: FontWeight.w800),
                ),
                if (l.nameMl.isNotEmpty && l.nameMl != l.displayName) ...[
                  const SizedBox(height: 2),
                  Text(l.nameMl, style: const TextStyle(color: OrgColors.muted, fontSize: 14)),
                ],
                const SizedBox(height: 18),
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: OrgColors.line),
                  ),
                  child: Column(
                    children: [
                      for (final (i, r) in rows.indexed) ...[
                        if (i > 0) const Divider(height: 1, indent: 56, color: OrgColors.line),
                        ListTile(
                          leading: Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: OrgColors.brandRed.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(_groupIcon(r.group), size: 19, color: OrgColors.brandRed),
                          ),
                          title: Text(
                            r.group == 'public_office' || r.group == 'district'
                                ? r.displayRole
                                : tr(leaderGroupLabel(r.group)),
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                          ),
                          subtitle: r.group == 'public_office'
                              ? null
                              : Text(
                                  r.group == 'district'
                                      ? (r.unitId != null && OrgRepository.instance.hasUnit(r.unitId!)
                                          ? OrgRepository.instance.unit(r.unitId!).name
                                          : '')
                                      : (r.role.isNotEmpty ? r.displayRole : tr('Member')),
                                  style: const TextStyle(color: OrgColors.muted, fontSize: 12.5),
                                ),
                        ),
                      ],
                    ],
                  ),
                ),
                if ((fb ?? '').isNotEmpty || (tw ?? '').isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      if ((fb ?? '').isNotEmpty)
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: () => openLink(context, fb!),
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFF1877F2),
                              padding: const EdgeInsets.symmetric(vertical: 13),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            ),
                            icon: const Icon(Icons.facebook_rounded, size: 19),
                            label: const Text('Facebook'),
                          ),
                        ),
                      if ((fb ?? '').isNotEmpty && (tw ?? '').isNotEmpty) const SizedBox(width: 10),
                      if ((tw ?? '').isNotEmpty)
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: () => openLink(context, tw!),
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFF141414),
                              padding: const EdgeInsets.symmetric(vertical: 13),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            ),
                            icon: const Icon(Icons.alternate_email_rounded, size: 18),
                            label: const Text('X (Twitter)'),
                          ),
                        ),
                    ],
                  ),
                ],
                if (c.canSetLeaderPhoto(l)) ...[
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _uploading ? null : _changePhoto,
                    style: orgOutlinedButton,
                    icon: const Icon(Icons.add_a_photo_outlined, size: 18),
                    label: Text(hasPhoto ? 'Change official photo' : 'Add official photo'),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Use a photo the party has the right to publish. It shows everywhere this leader appears.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: OrgColors.muted, fontSize: 11.5, height: 1.4),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

IconData _groupIcon(String group) => switch (group) {
      'public_office' => Icons.account_balance_rounded,
      'pb' => Icons.star_rounded,
      'central_committee' => Icons.flag_rounded,
      'secretariat' => Icons.groups_2_rounded,
      'control_commission' => Icons.balance_rounded,
      'district' => Icons.location_city_rounded,
      _ => Icons.person_rounded,
    };

// ---------------------------------------------------------------- documents

IconData documentIcon(String kind) => switch (kind) {
      'manifesto' => Icons.campaign_rounded,
      'report' => Icons.insights_rounded,
      'resolution' => Icons.gavel_rounded,
      'vision' => Icons.auto_awesome_rounded,
      _ => Icons.how_to_vote_rounded,
    };

String documentKindLabel(String kind) => switch (kind) {
      'manifesto' => 'Manifesto',
      'report' => 'Progress report',
      'resolution' => 'Resolution',
      'vision' => 'Vision',
      _ => 'Election',
    };

/// One party document: icon by kind, title, opens on cpimkerala.org.
class DocumentTile extends StatelessWidget {
  const DocumentTile({super.key, required this.doc});

  final PublicDocument doc;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => openLink(context, doc.url),
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: OrgColors.line),
            ),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 50,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    gradient: const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xFFD01414), Color(0xFF8E0606)],
                    ),
                  ),
                  child: Icon(documentIcon(doc.kind), color: Colors.white, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr(documentKindLabel(doc.kind)).toUpperCase(),
                        style: const TextStyle(
                          color: OrgColors.brandRed,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.6,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        doc.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: OrgColors.text,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          height: 1.3,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                const Icon(Icons.arrow_outward_rounded, size: 18, color: OrgColors.muted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class DocumentsScreen extends StatelessWidget {
  const DocumentsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final docs = PublicContent.instance.documents;
    return Scaffold(
      backgroundColor: OrgColors.background,
      appBar: AppBar(
        backgroundColor: OrgColors.background,
        surfaceTintColor: Colors.transparent,
        title: const Text('Party documents', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 4, 16, 24 + MediaQuery.paddingOf(context).bottom),
        children: [
          for (final d in docs) DocumentTile(doc: d),
          const SizedBox(height: 6),
          OutlinedButton.icon(
            onPressed: () => openLink(context, 'https://www.cpimkerala.org/index.php/documents'),
            style: orgOutlinedButton,
            icon: const Icon(Icons.open_in_new_rounded, size: 18),
            label: const Text('All documents on cpimkerala.org'),
          ),
        ],
      ),
    );
  }
}
