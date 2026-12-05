import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../data/org_models.dart';
import '../data/org_repository.dart';
import '../data/org_session.dart';
import '../org_routes.dart';
import '../org_tiles.dart';
import '../org_ui.dart';
import '../utils/org_format.dart';
import '../widgets/org_visuals.dart';
import '../widgets/account_actions.dart';
import 'circulars_screen.dart';
import 'committee_detail_screen.dart';
import 'level_list_screen.dart';
import 'member_home_screen.dart';
import 'members_directory_screen.dart';
import 'membership_screen.dart';
import 'org_search_screen.dart';
import 'task_list_screen.dart';
import '../../l10n/l10n.dart';
import '../../app_features.dart';

/// Personal dashboard for whoever is signed in (see [OrgSession]): their
/// committee, what needs their attention, and how the units below are doing.
class OrganisationHubScreen extends StatelessWidget {
  const OrganisationHubScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final session = OrgSession.instance;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: ListenableBuilder(
        listenable: Listenable.merge([repo, session]),
        builder: (context, _) {
          // Branch members get their own, simpler Party tab. Secretaries
          // and committee members get the dashboard; committee members
          // without the buttons that change things.
          if (session.isBranchMember) return const MemberHomeScreen();
          final runsIt = session.isSecretary;
          final myTasks = runsIt
              ? const <ActionItem>[]
              : (repo.actionsAssignedTo(session.me.id).where((a) => !a.isDone).toList()
                ..sort((a, b) => a.due.compareTo(b.due)));
          final unit = session.unit;
          final subtree = repo.subtreeOf(unit.id);
          final inScope = {for (final u in subtree) u.id};
          final health = repo.subtreeHealth(unit.id);
          final children = repo.childrenOf(unit.id)
            ..sort((a, b) => repo
                .subtreeHealth(a.id)
                .score
                .compareTo(repo.subtreeHealth(b.id).score));
          bool isPending(Circular c) =>
              c.responseOf(unit.id).status == ResponseStatus.pending;
          final inbox = repo.circularsTo(unit.id)
            ..sort((a, b) => (isPending(a) ? 0 : 1).compareTo(isPending(b) ? 0 : 1));
          final sent = repo.circularsFrom(unit.id);
          final openTasks = repo.actionsOf(unit.id).where((a) => !a.isDone).length;
          List<ActionItem> overdueInScope() =>
              repo.overdueActions().where((a) => inScope.contains(a.unitId)).toList();
          final overdue = overdueInScope().length;
          final upcoming = repo
              .upcomingMeetings()
              .where((m) => inScope.contains(m.unitId) && daysFromToday(m.startsAt) >= 0)
              .toList();
          final next = upcoming.where((m) => m.unitId == unit.id).firstOrNull;
          final isTop = unit.parentId == null;
          final awaitingReplies =
              sent.fold<int>(0, (sum, c) => sum + c.count(ResponseStatus.pending));
          final pendingInbox = inbox.where(isPending).length;

          var step = 0;
          Widget reveal(Widget child) => FadeSlideIn(index: step++, child: child);

          // Red behind the top of the list, so pulling down past the top
          // (iOS bounce) shows header colour instead of a pale gap.
          return DecoratedBox(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: [0, 0.18, 0.18],
                colors: [Color(0xFF5D0000), Color(0xFF6E0505), Color(0x00000000)],
              ),
            ),
            child: ListView(
            key: ValueKey(unit.id),
            padding: const EdgeInsets.only(bottom: 130),
            children: [
              _DashboardHeader(unit: unit, health: health, unitCount: subtree.length),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    reveal(SizedBox(
                      height: 128,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (AppFeatures.circulars) ...[
                          Expanded(
                            child: _AttentionTile(
                              icon: isTop
                                  ? Icons.forward_to_inbox_rounded
                                  : Icons.mark_email_unread_rounded,
                              value: isTop ? awaitingReplies : pendingInbox,
                              label: isTop ? 'Replies awaited' : 'Circulars to answer',
                              color: OrgColors.warning,
                              onTap: () => openCommittee(context, unit.id,
                                  tab: CommitteeTab.circulars),
                            ),
                          ),
                          const SizedBox(width: 10),
                          ],
                          Expanded(
                            child: _AttentionTile(
                              icon: Icons.task_alt_rounded,
                              value: openTasks,
                              label: 'Open tasks',
                              color: OrgColors.info,
                              onTap: () =>
                                  openCommittee(context, unit.id, tab: CommitteeTab.tasks),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _AttentionTile(
                              icon: Icons.warning_amber_rounded,
                              value: overdue,
                              label: children.isEmpty ? 'Overdue tasks' : 'Overdue below you',
                              color: OrgColors.brandRed,
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => TaskListScreen(
                                    title: 'Overdue tasks',
                                    subtitle: 'In ${unit.name} and the units below it.',
                                    load: overdueInScope,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    )),
                    const SizedBox(height: 10),
                    reveal(Row(
                      children: [
                        Expanded(
                          child: _QuickLink(
                            icon: Icons.contacts_rounded,
                            title: 'Members',
                            subtitle: 'Contact ${repo.membersWithin(unit.id).length}',
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const MembersDirectoryScreen(),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _QuickLink(
                            icon: Icons.how_to_reg_rounded,
                            title: 'Membership',
                            subtitle: switch (runsIt ? repo.pendingApplicationsWithin(unit.id) : 0) {
                              0 => 'Apply · renew',
                              final n => '$n to review',
                            },
                            highlight: runsIt && repo.pendingApplicationsWithin(unit.id) > 0,
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(builder: (_) => const MembershipScreen()),
                            ),
                          ),
                        ),
                      ],
                    )),
                    if (!runsIt) ...[
                      const SizedBox(height: 12),
                      reveal(_FollowNote(unitName: unit.name)),
                      const SizedBox(height: 20),
                      reveal(OrgSectionTitle(
                        'My tasks',
                        trailing: TextPill(
                          text: '${myTasks.length} open',
                          color: OrgColors.info,
                        ),
                      )),
                      const SizedBox(height: 10),
                      if (myTasks.isEmpty)
                        reveal(const EmptyHint(
                          icon: Icons.task_alt_rounded,
                          message: 'Nothing assigned to you right now.',
                        ))
                      else
                        for (final a in myTasks.take(4))
                          reveal(Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: ActionTile(action: a, showCommittee: true),
                          )),
                    ],
                    if (next != null) ...[
                      const SizedBox(height: 16),
                      reveal(_NextMeetingCard(meeting: next)),
                    ],
                    const SizedBox(height: 24),
                    reveal(const OrgSectionTitle('Your committee')),
                    const SizedBox(height: 10),
                    reveal(ChildUnitCard(unit: unit)),
                    if (children.isNotEmpty) ...[
                      const SizedBox(height: 24),
                      reveal(OrgSectionTitle(
                        '${unit.level.below!.plural} under you',
                        trailing: const Text(
                          'Weakest first',
                          style: TextStyle(color: OrgColors.muted, fontSize: 12),
                        ),
                      )),
                      const SizedBox(height: 4),
                      reveal(const Text(
                        'Health combines meeting decisions carried out, replies to '
                        'circulars and tasks done on time.',
                        style: TextStyle(color: OrgColors.muted, fontSize: 12.5),
                      )),
                      const SizedBox(height: 12),
                      for (final c in children)
                        reveal(Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: _UnitHealthRow(unit: c),
                        )),
                    ],
                    if (AppFeatures.circulars && (inbox.isNotEmpty || sent.isNotEmpty)) ...[
                      const SizedBox(height: 22),
                      reveal(OrgSectionTitle(
                        'Circulars',
                        trailing: TextButton(
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(builder: (_) => const CircularsScreen()),
                          ),
                          style: TextButton.styleFrom(foregroundColor: OrgColors.brandRed),
                          child: const Text('View all'),
                        ),
                      )),
                      const SizedBox(height: 6),
                      for (final c in [...inbox.take(2), ...sent.take(2)])
                        reveal(Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: CircularTile(circular: c, viewingUnitId: unit.id),
                        )),
                    ],
                    if (children.isNotEmpty) ...[
                      const SizedBox(height: 22),
                      reveal(const OrgSectionTitle('Structure')),
                      const SizedBox(height: 4),
                      const Text(
                        'Tap a level to see every unit at that level.',
                        style: TextStyle(color: OrgColors.muted, fontSize: 12.5),
                      ),
                      const SizedBox(height: 12),
                      reveal(_StructureLadder(unit: unit, subtree: subtree)),
                    ],
                    if (upcoming.isNotEmpty) ...[
                      const SizedBox(height: 24),
                      reveal(const OrgSectionTitle('Coming up')),
                      const SizedBox(height: 10),
                      for (final m in upcoming.take(3))
                        reveal(Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: MeetingTile(meeting: m, showCommittee: true),
                        )),
                    ],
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
          ),
          );
        },
      ),
    );
  }
}

/// Tells a committee member what they can and cannot do here.
class _FollowNote extends StatelessWidget {
  const _FollowNote({required this.unitName});

  final String unitName;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: OrgColors.info.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: OrgColors.info.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.visibility_rounded, color: OrgColors.info, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'You can follow everything in $unitName. The secretary schedules '
              'meetings, records minutes and replies to circulars; you update '
              'the tasks given to you.',
              style: const TextStyle(color: OrgColors.text, fontSize: 12.5, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}

class _DashboardHeader extends StatelessWidget {
  const _DashboardHeader({required this.unit, required this.health, required this.unitCount});

  final OrgUnit unit;
  final UnitHealth health;
  final int unitCount;

  static const double _cardHeight = 146;
  static const double _overlap = 74;

  static String _greeting() {
    final h = DateTime.now().hour;
    return h < 12
        ? 'Good morning'
        : h < 17
            ? 'Good afternoon'
            : 'Good evening';
  }

  @override
  Widget build(BuildContext context) {
    final me = OrgSession.instance.me;
    final top = MediaQuery.paddingOf(context).top;
    final place = unit.level == OrgLevel.state ? 'Kerala' : unit.place;
    final searchHint = unit.level == OrgLevel.state
        ? 'Search the organisation'
        : 'Search within $place';
    return Stack(
      children: [
        Column(
          children: [
            Container(
              width: double.infinity,
              decoration: const BoxDecoration(
                gradient: OrgColors.header,
                borderRadius: BorderRadius.vertical(bottom: Radius.circular(30)),
              ),
              padding: EdgeInsets.fromLTRB(20, top + 12, 16, _overlap + 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      GestureDetector(
                        onTap: () => openProfile(context),
                        child: Container(
                          padding: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.6),
                              width: 1.5,
                            ),
                          ),
                          child: InitialsAvatar(member: me, size: 46, onDark: true),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${_greeting()},',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.8),
                                fontSize: 13,
                              ),
                            ),
                            Text(
                              me.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 21,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                      _SwitchButton(onTap: () => openProfile(context)),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      LevelBadge(level: unit.level, onDark: true, long: true),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${(OrgSession.instance.isSecretary ? CommitteeRole.secretary : CommitteeRole.member).labelAt(unit.level)} · $place',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.85),
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Material(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(30),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(30),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(builder: (_) => const OrgSearchScreen()),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                        child: Row(
                          children: [
                            const Icon(Icons.search_rounded, color: OrgColors.muted),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                searchHint,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: OrgColors.muted, fontSize: 14),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: _cardHeight - _overlap),
          ],
        ),
        Positioned(
          left: 16,
          right: 16,
          bottom: 0,
          height: _cardHeight,
          child: _PulseCard(health: health, unitCount: unitCount),
        ),
      ],
    );
  }
}

class _QuickLink extends StatelessWidget {
  const _QuickLink({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.highlight = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return OrgCard(
      onTap: onTap,
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: OrgColors.brandRed.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, color: OrgColors.brandRed, size: 19),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: OrgColors.text,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: highlight ? OrgColors.brandRed : OrgColors.muted,
                    fontSize: 11.5,
                    fontWeight: highlight ? FontWeight.w600 : FontWeight.w400,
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

class _SwitchButton extends StatelessWidget {
  const _SwitchButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final shape = StadiumBorder(
      side: BorderSide(color: Colors.white.withValues(alpha: 0.45)),
    );
    return Material(
      color: Colors.white.withValues(alpha: 0.14),
      shape: shape,
      child: InkWell(
        customBorder: shape,
        onTap: onTap,
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.person_outline_rounded, color: Colors.white, size: 18),
              SizedBox(width: 4),
              Text(
                'Profile',
                style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// White card over the header: health ring plus the three parts of the score.
class _PulseCard extends StatelessWidget {
  const _PulseCard({required this.health, required this.unitCount});

  final UnitHealth health;
  final int unitCount;

  @override
  Widget build(BuildContext context) {
    final score = health.score;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: OrgColors.deepRed.withValues(alpha: 0.16),
            blurRadius: 26,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Row(
        children: [
          HealthRing(score: score, size: 104, stroke: 10),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  unitCount > 1 ? 'Organisation health' : 'Branch health',
                  style: const TextStyle(
                    color: OrgColors.text,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: healthColor(score),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '${healthLabel(score)} · $unitCount ${unitCount == 1 ? 'unit' : 'units'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: OrgColors.muted, fontSize: 12),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                MetricBar(label: 'Decisions', value: health.decisions),
                const SizedBox(height: 6),
                if (AppFeatures.circulars) ...[
                  MetricBar(label: 'Replies', value: health.replies),
                  const SizedBox(height: 6),
                ],
                MetricBar(label: 'Tasks on time', value: health.tasksOnTrack),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AttentionTile extends StatelessWidget {
  const _AttentionTile({
    required this.icon,
    required this.value,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final int value;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return OrgCard(
      onTap: onTap,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color.withValues(alpha: 0.12),
            ),
            child: Icon(icon, color: color, size: 18),
          ),
          const Spacer(),
          AnimatedCount(
            value: value,
            style: TextStyle(
              color: value > 0 ? color : OrgColors.text,
              fontSize: 25,
              fontWeight: FontWeight.w800,
              height: 1,
            ),
          ),
          const SizedBox(height: 4),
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

/// Dark red card for the signed-in committee's next meeting.
class _NextMeetingCard extends StatelessWidget {
  const _NextMeetingCard({required this.meeting});

  final Meeting meeting;

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final unit = repo.unit(meeting.unitId);
    final members = [for (final s in unit.seats) repo.member(s.memberId)];
    final d = meeting.startsAt;
    final radius = BorderRadius.circular(22);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => openMeeting(context, meeting.id),
        borderRadius: radius,
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: radius,
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF6E0505), Color(0xFFB80A0A), Color(0xFFD4231F)],
            ),
            boxShadow: [
              BoxShadow(
                color: OrgColors.brandRed.withValues(alpha: 0.32),
                blurRadius: 20,
                offset: const Offset(0, 9),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  width: 64,
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
                  ),
                  child: Column(
                    children: [
                      Text(
                        monthShort(d).toUpperCase(),
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.8),
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        twoDigits(d.day),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 26,
                          fontWeight: FontWeight.w800,
                          height: 1.1,
                        ),
                      ),
                      Text(
                        weekdayShort(d),
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.8),
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            'NEXT MEETING',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.75),
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              relativeDay(d),
                              style: const TextStyle(
                                color: OrgColors.brandRed,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      Text(
                        meeting.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${formatTime(d)} · ${meeting.venue}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.85),
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 10),
                      AvatarStack(members: members, size: 28, onDark: true),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded, color: Colors.white),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A unit below the signed-in committee, with its health score.
class _UnitHealthRow extends StatelessWidget {
  const _UnitHealthRow({required this.unit});

  final OrgUnit unit;

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final health = repo.subtreeHealth(unit.id);
    final overdue =
        repo.overdueActions().where((a) => repo.isWithin(a.unitId, unit.id)).length;
    return OrgCard(
      onTap: () => openCommittee(context, unit.id),
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          HealthRing(score: health.score, size: 50, stroke: 5, showLabel: false),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  unit.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: OrgColors.text,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 10,
                  runSpacing: 2,
                  children: [
                    MetaText(
                      icon: Icons.gavel_rounded,
                      text: 'Decisions ${percent(health.decisions)}',
                    ),
                    if (AppFeatures.circulars)
                      MetaText(
                        icon: Icons.mark_email_read_rounded,
                        text: 'Replies ${percent(health.replies)}',
                      ),
                    if (overdue > 0)
                      MetaText(
                        icon: Icons.warning_amber_rounded,
                        text: '$overdue overdue',
                        color: OrgColors.brandRed,
                      ),
                  ],
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
        ],
      ),
    );
  }
}

/// The signed-in level and every level below it, with unit counts.
class _StructureLadder extends StatelessWidget {
  const _StructureLadder({required this.unit, required this.subtree});

  final OrgUnit unit;
  final List<OrgUnit> subtree;

  static String _subtitle(OrgLevel level) => switch (level) {
        OrgLevel.state => 'Highest body in the state',
        OrgLevel.district => 'One for each district',
        OrgLevel.area => 'Guide the local committees',
        OrgLevel.local => 'Guide the branches',
        OrgLevel.branch => 'Primary units of the party',
      };

  @override
  Widget build(BuildContext context) {
    final levels = OrgLevel.values.where((l) => l.index >= unit.level.index).toList();
    return OrgCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Column(
        children: [
          for (var i = 0; i < levels.length; i++) ...[
            if (i > 0)
              Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  margin: const EdgeInsets.only(left: 18),
                  width: 2,
                  height: 10,
                  color: OrgColors.line,
                ),
              ),
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () {
                if (levels[i] == unit.level) {
                  openCommittee(context, unit.id);
                } else {
                  Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => LevelListScreen(level: levels[i]),
                  ));
                }
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: levels[i].color.withValues(alpha: 0.12),
                        border: Border.all(color: levels[i].color.withValues(alpha: 0.3)),
                      ),
                      child: Icon(levels[i].icon, color: levels[i].color, size: 19),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            levels[i].plural,
                            style: const TextStyle(
                              color: OrgColors.text,
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            _subtitle(levels[i]),
                            style: const TextStyle(color: OrgColors.muted, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      '${subtree.where((u) => u.level == levels[i]).length}',
                      style: TextStyle(
                        color: levels[i].color,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
