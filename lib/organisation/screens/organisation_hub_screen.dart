import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../../app_features.dart';
import '../../backend/backend.dart';
import '../data/org_models.dart';
import '../data/org_repository.dart';
import '../data/org_session.dart';
import '../data/party_strength.dart';
import '../org_routes.dart';
import '../org_tiles.dart';
import '../org_ui.dart';
import '../utils/org_format.dart';
import '../widgets/account_actions.dart';
import '../widgets/circular_card.dart';
import '../widgets/circular_extras.dart';
import '../widgets/kerala_reading_map.dart';
import '../widgets/org_visuals.dart';
import 'circular_compose_screen.dart';
import 'circular_detail_screen.dart' show openCircularSeenBy;
import 'circulars_screen.dart';
import 'committee_detail_screen.dart';
import 'level_list_screen.dart';
import 'member_home_screen.dart';
import 'members_directory_screen.dart';
import 'membership_screen.dart';
import 'org_search_screen.dart';
import 'task_list_screen.dart';
import '../../l10n/l10n.dart';

/// Personal dashboard for whoever is signed in (see [OrgSession]): their
/// committee at a glance, the circulars, quick ways in, and which units
/// below are behind on reading circulars.
class OrganisationHubScreen extends StatefulWidget {
  const OrganisationHubScreen({super.key});

  @override
  State<OrganisationHubScreen> createState() => _OrganisationHubScreenState();
}

class _OrganisationHubScreenState extends State<OrganisationHubScreen> {
  @override
  void initState() {
    super.initState();
    // The State office sees its unsent drafts on the circulars card.
    if (OrgRepository.instance.isStateOffice(OrgSession.instance.memberId)) {
      Backend.loadCircularDrafts();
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
          // Branch members get their own, simpler Party tab. Secretaries
          // and committee members get the dashboard; committee members
          // without the buttons that change things.
          if (session.isBranchMember) return const MemberHomeScreen();
          final runsIt = session.isSecretary;
          final office = repo.isStateOffice(session.memberId);
          final unit = session.unit;
          final subtree = repo.subtreeOf(unit.id);
          final inScope = {for (final u in subtree) u.id};
          final children = repo.childrenOf(unit.id);
          final myTasks = runsIt
              ? const <ActionItem>[]
              : (repo.actionsAssignedTo(session.me.id).where((a) => !a.isDone).toList()
                ..sort((a, b) => a.due.compareTo(b.due)));
          final openTasks = repo.actionsOf(unit.id).where((a) => !a.isDone).length;
          List<ActionItem> overdueInScope() =>
              repo.overdueActions().where((a) => inScope.contains(a.unitId)).toList();
          final upcoming = repo
              .upcomingMeetings()
              .where((m) => inScope.contains(m.unitId) && daysFromToday(m.startsAt) >= 0)
              .toList();
          final next = upcoming.where((m) => m.unitId == unit.id).firstOrNull;
          final toReview = runsIt ? repo.pendingApplicationsWithin(unit.id) : 0;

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
                _DashboardHeader(unit: unit, subtree: subtree),
                if (AppFeatures.circulars)
                  const NewCircularBanner(padding: EdgeInsets.fromLTRB(16, 16, 16, 0)),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (AppFeatures.circulars) ...[
                        reveal(_SectionHead(
                          title: 'Circulars',
                          action: 'All circulars',
                          onAction: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(builder: (_) => const CircularsScreen()),
                          ),
                        )),
                        const SizedBox(height: 10),
                        reveal(office ? const _OfficeCircularCard() : _MyCircularsCard(unit: unit)),
                        const SizedBox(height: 22),
                      ],
                      reveal(const _SectionHead(title: 'Quick actions')),
                      const SizedBox(height: 10),
                      reveal(_ActionGrid(
                        actions: [
                          if (AppFeatures.circulars)
                            office
                                ? _Action(
                                    icon: Icons.edit_note_rounded,
                                    title: 'Write a circular',
                                    subtitle: 'To every secretary',
                                    primary: true,
                                    onTap: () => openCircularCompose(context),
                                  )
                                : _Action(
                                    icon: Icons.mark_email_unread_rounded,
                                    title: 'Circulars',
                                    subtitle: switch (newCircularsForMe().length) {
                                      0 => 'All read',
                                      1 => '1 new',
                                      final n => '$n new',
                                    },
                                    highlight: newCircularsForMe().isNotEmpty,
                                    onTap: () => Navigator.of(context).push(
                                      MaterialPageRoute<void>(builder: (_) => const CircularsScreen()),
                                    ),
                                  ),
                          _Action(
                            icon: Icons.contacts_rounded,
                            title: 'Members',
                            subtitle: '${compactCount(repo.membersWithin(unit.id).length)} to contact',
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(builder: (_) => const MembersDirectoryScreen()),
                            ),
                          ),
                          _Action(
                            icon: Icons.how_to_reg_rounded,
                            title: 'Membership',
                            subtitle: toReview == 0 ? 'Join · renew' : '$toReview waiting for review',
                            highlight: toReview > 0,
                            badge: toReview,
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(builder: (_) => const MembershipScreen()),
                            ),
                          ),
                          _Action(
                            icon: Icons.account_tree_rounded,
                            title: 'Committees',
                            subtitle: children.isEmpty ? unit.name : 'Browse the structure',
                            onTap: () => openCommittee(context, unit.id),
                          ),
                        ],
                      )),
                      if (AppFeatures.tasks) ...[
                        const SizedBox(height: 10),
                        reveal(SizedBox(
                          height: 118,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(
                                child: _AttentionTile(
                                  icon: Icons.task_alt_rounded,
                                  value: openTasks,
                                  label: 'Open tasks',
                                  color: OrgColors.info,
                                  onTap: () => openCommittee(context, unit.id, tab: CommitteeTab.tasks),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: _AttentionTile(
                                  icon: Icons.warning_amber_rounded,
                                  value: overdueInScope().length,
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
                      ],
                      if (!runsIt) ...[
                        const SizedBox(height: 12),
                        reveal(_FollowNote(unitName: unit.name)),
                      ],
                      if (!runsIt && AppFeatures.tasks) ...[
                        const SizedBox(height: 20),
                        reveal(OrgSectionTitle(
                          'My tasks',
                          trailing: TextPill(text: '${myTasks.length} open', color: OrgColors.info),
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
                      if (AppFeatures.meetings && next != null) ...[
                        const SizedBox(height: 16),
                        reveal(_NextMeetingCard(meeting: next)),
                      ],
                      if (AppFeatures.circulars && children.isNotEmpty) ...[
                        const SizedBox(height: 24),
                        reveal(_SectionHead(
                          title: 'Reading by ${unit.level.below!.short.toLowerCase()}',
                          subtitle: 'State circulars opened by the committees in each. Lowest first.',
                        )),
                        const SizedBox(height: 10),
                        if (unit.level == OrgLevel.state) ...[
                          reveal(KeralaReadingMap(
                            readings: districtReadings(),
                            title: 'Circulars opened across Kerala',
                            subtitle: 'Every State circular so far, by district',
                            onAction: (id) => openCommittee(context, id),
                          )),
                          const SizedBox(height: 12),
                        ],
                        reveal(_ReadingBoard(units: children)),
                      ],
                      const SizedBox(height: 24),
                      reveal(const _SectionHead(title: 'Your committee')),
                      const SizedBox(height: 10),
                      reveal(ChildUnitCard(unit: unit)),
                      if (children.isNotEmpty && unit.level != OrgLevel.state) ...[
                        const SizedBox(height: 22),
                        reveal(const _SectionHead(
                          title: 'Structure',
                          subtitle: 'Tap a level to see every unit at that level.',
                        )),
                        const SizedBox(height: 10),
                        reveal(_StructureLadder(unit: unit, subtree: subtree)),
                      ],
                      if (AppFeatures.meetings && upcoming.isNotEmpty) ...[
                        const SizedBox(height: 24),
                        reveal(const OrgSectionTitle('Coming up')),
                        const SizedBox(height: 10),
                        for (final m in upcoming.take(3))
                          reveal(Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: MeetingTile(meeting: m, showCommittee: true),
                          )),
                      ],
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

// ------------------------------------------------------------------- header

class _DashboardHeader extends StatelessWidget {
  const _DashboardHeader({required this.unit, required this.subtree});

  final OrgUnit unit;
  final List<OrgUnit> subtree;

  static const double _cardHeight = 178;
  static const double _overlap = 88;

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
    final searchHint = unit.level == OrgLevel.state ? 'Search committees and members' : 'Search within $place';
    return Stack(
      children: [
        Column(
          children: [
            Container(
              width: double.infinity,
              clipBehavior: Clip.antiAlias,
              decoration: const BoxDecoration(
                gradient: OrgColors.header,
                borderRadius: BorderRadius.vertical(bottom: Radius.circular(30)),
              ),
              child: Stack(
                children: [
                  Positioned(
                    right: -34,
                    top: top - 6,
                    child: Opacity(
                      opacity: 0.07,
                      child: Image.asset('assets/images/cpim_emblem.png', width: 190, height: 190),
                    ),
                  ),
                  Padding(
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
                                  border: Border.all(color: Colors.white.withValues(alpha: 0.6), width: 1.5),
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
                                    style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 13),
                                  ),
                                  Text(
                                    me.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800),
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
          child: _StrengthCard(unit: unit, subtree: subtree),
        ),
      ],
    );
  }
}

/// The committee at a glance: members, and how many committees sit below
/// it at each level. For the State, the party's own count.
class _StrengthCard extends StatelessWidget {
  const _StrengthCard({required this.unit, required this.subtree});

  final OrgUnit unit;
  final List<OrgUnit> subtree;

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final isState = unit.level == OrgLevel.state;
    final levels = OrgLevel.values.where((l) => l.index > unit.level.index).toList();
    int countAt(OrgLevel l) =>
        isState ? PartyStrength.committeesAt(l) : subtree.where((u) => u.level == l).length;
    final members = repo.membershipOf(unit.id);
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(color: OrgColors.deepRed.withValues(alpha: 0.16), blurRadius: 26, offset: const Offset(0, 10)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isState ? 'KERALA AT A GLANCE' : unit.name.toUpperCase(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: circularGold,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        AnimatedCount(
                          value: members,
                          format: compactCount,
                          style: const TextStyle(
                            color: OrgColors.text,
                            fontSize: 32,
                            fontWeight: FontWeight.w800,
                            height: 1.05,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Padding(
                          padding: const EdgeInsets.only(bottom: 2),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'members',
                                style: TextStyle(color: OrgColors.text, fontSize: 13.5, fontWeight: FontWeight.w700, height: 1.1),
                              ),
                              Text(
                                formatIndian(members),
                                style: const TextStyle(color: OrgColors.muted, fontSize: 11, fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Container(
                width: 42,
                height: 42,
                padding: const EdgeInsets.all(8),
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(colors: [Color(0xFFD01414), Color(0xFF8E0606)]),
                ),
                child: Image.asset('assets/images/cpim_emblem.png', fit: BoxFit.contain),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (levels.isEmpty)
            const Text(
              'Your branch is the party’s primary unit.',
              style: TextStyle(color: OrgColors.muted, fontSize: 12.5),
            )
          else
            Expanded(
              child: Row(
                children: [
                  for (final (i, l) in levels.indexed) ...[
                    if (i > 0) Container(width: 1, margin: const EdgeInsets.symmetric(vertical: 6), color: OrgColors.line),
                    Expanded(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(builder: (_) => LevelListScreen(level: l)),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(l.icon, size: 17, color: l.color),
                            const SizedBox(height: 3),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                compactCount(countAt(l)),
                                style: TextStyle(color: l.color, fontSize: 18, fontWeight: FontWeight.w800),
                              ),
                            ),
                            Text(
                              switch (l) {
                                OrgLevel.district => 'Districts',
                                OrgLevel.area => 'Areas',
                                OrgLevel.local => 'Locals',
                                OrgLevel.branch => 'Branches',
                                OrgLevel.state => 'State',
                              },
                              maxLines: 1,
                              style: const TextStyle(color: OrgColors.muted, fontSize: 11),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          if (isState) ...[
            const SizedBox(height: 4),
            const Row(
              children: [
                Icon(Icons.verified_rounded, size: 12, color: circularGold),
                SizedBox(width: 4),
                Expanded(
                  child: Text(
                    'Party figures · ${PartyStrength.source}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: OrgColors.muted, fontSize: 10.5),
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

// ---------------------------------------------------------------- circulars

class _SectionHead extends StatelessWidget {
  const _SectionHead({required this.title, this.subtitle, this.action, this.onAction});

  final String title;
  final String? subtitle;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Container(
          width: 4,
          height: subtitle == null ? 20 : 34,
          margin: const EdgeInsets.only(right: 10),
          decoration: BoxDecoration(color: OrgColors.brandRed, borderRadius: BorderRadius.circular(2)),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(color: OrgColors.text, fontSize: 17.5, fontWeight: FontWeight.w800)),
              if (subtitle != null)
                Text(subtitle!, style: const TextStyle(color: OrgColors.muted, fontSize: 12, height: 1.3)),
            ],
          ),
        ),
        if (action != null)
          TextButton(
            onPressed: onAction,
            style: TextButton.styleFrom(
              foregroundColor: OrgColors.brandRed,
              visualDensity: VisualDensity.compact,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(action!, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                const Icon(Icons.chevron_right_rounded, size: 18),
              ],
            ),
          ),
      ],
    );
  }
}

/// State office: the latest circular and who has opened it, in words.
class _OfficeCircularCard extends StatelessWidget {
  const _OfficeCircularCard();

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final state = [for (final c in repo.allCirculars()) if (c.fromUnitId == repo.root.id) c];
    if (state.isEmpty) {
      return _CardShell(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'No circulars yet',
              style: TextStyle(color: OrgColors.text, fontSize: 16, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            const Text(
              'Write the first one. Every committee secretary you choose gets it in the app.',
              style: TextStyle(color: OrgColors.muted, fontSize: 13, height: 1.4),
            ),
            const SizedBox(height: 14),
            _CardButton(label: 'Write a circular', icon: Icons.edit_note_rounded, filled: true, onTap: () => openCircularCompose(context)),
          ],
        ),
      );
    }
    final c = state.first;
    final t = circularTally(c);
    final pct = t.total == 0 ? 0 : (t.seen * 100 / t.total).round();
    final current = state.where(circularIsOpen).length;
    return _CardShell(
      onTap: () => openCircular(context, c.id),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Text(
                'LATEST',
                style: TextStyle(color: circularGold, fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 1),
              ),
              const SizedBox(width: 8),
              CircularCategoryChip(category: c.category),
              const SizedBox(width: 6),
              if (c.isSample) ...[const SamplePill(), const SizedBox(width: 6)],
              if (c.isUrgent) const UrgentPill(),
              const Spacer(),
              Text(c.refNo, style: const TextStyle(color: OrgColors.muted, fontSize: 11.5, fontWeight: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            c.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: OrgColors.text, fontSize: 16, fontWeight: FontWeight.w800, height: 1.3),
          ),
          const SizedBox(height: 4),
          Text(
            'Sent ${relativeDay(c.issuedAt).toLowerCase()} · ${circularDueText(c)}',
            style: const TextStyle(color: OrgColors.muted, fontSize: 12.5),
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '$pct%',
                style: const TextStyle(color: Color(0xFF1E8E4E), fontSize: 26, fontWeight: FontWeight.w800, height: 1),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Text(
                    '${t.seen} of ${t.total} committees have opened it',
                    style: const TextStyle(color: OrgColors.text, fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          DeliveryBar(circular: c, height: 10),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _CardButton(
                  label: t.unseen == 0 ? 'Seen by all' : 'See who hasn’t',
                  icon: Icons.groups_rounded,
                  onTap: () => openCircularSeenBy(context, c.id),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _CardButton(
                  label: 'Write new',
                  icon: Icons.edit_note_rounded,
                  filled: true,
                  onTap: () => openCircularCompose(context),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Divider(height: 1, color: OrgColors.line),
          const SizedBox(height: 10),
          ValueListenableBuilder(
            valueListenable: Backend.circularDrafts,
            builder: (context, drafts, _) => Wrap(
              spacing: 14,
              runSpacing: 6,
              children: [
                _Fact(icon: Icons.mark_email_read_rounded, text: '${state.length} sent this year'),
                _Fact(icon: Icons.schedule_rounded, text: '$current still current'),
                if (drafts.isNotEmpty)
                  _Fact(
                    icon: Icons.edit_document,
                    text: drafts.length == 1 ? '1 draft waiting' : '${drafts.length} drafts waiting',
                    color: circularGold,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A secretary or committee member: the circulars for their committee.
class _MyCircularsCard extends StatelessWidget {
  const _MyCircularsCard({required this.unit});

  final OrgUnit unit;

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final mine = [
      for (final c in repo.allCirculars())
        if (c.fromUnitId == repo.root.id && c.targetIds.contains(unit.id)) c,
    ];
    final fresh = newCircularsForMe();
    if (mine.isEmpty) {
      return const _CardShell(
        child: Row(
          children: [
            Icon(Icons.inbox_rounded, color: OrgColors.muted),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'No circulars for your committee yet. New ones from the State Committee appear here.',
                style: TextStyle(color: OrgColors.muted, fontSize: 13, height: 1.4),
              ),
            ),
          ],
        ),
      );
    }
    return _CardShell(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: (fresh.isEmpty ? const Color(0xFF1E8E4E) : OrgColors.brandRed).withValues(alpha: 0.1),
                ),
                child: Icon(
                  fresh.isEmpty ? Icons.done_all_rounded : Icons.mark_email_unread_rounded,
                  color: fresh.isEmpty ? const Color(0xFF1E8E4E) : OrgColors.brandRed,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      fresh.isEmpty
                          ? 'All read'
                          : fresh.length == 1
                              ? '1 new circular'
                              : '${fresh.length} new circulars',
                      style: const TextStyle(color: OrgColors.text, fontSize: 15.5, fontWeight: FontWeight.w800),
                    ),
                    Text(
                      '${mine.length} from the State Committee · ${mine.where(circularIsOpen).length} still current',
                      style: const TextStyle(color: OrgColors.muted, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (final c in mine.take(3))
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => openCircular(context, c.id),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    Icon(circularCategoryIcon(c.category), size: 18, color: circularCategoryColor(c.category)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            c.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: OrgColors.text,
                              fontSize: 13.5,
                              fontWeight: circularSeenBy(c, unit.id) ? FontWeight.w600 : FontWeight.w800,
                            ),
                          ),
                          Text(
                            '${c.refNo} · ${circularDueText(c)}',
                            style: const TextStyle(color: OrgColors.muted, fontSize: 11.5),
                          ),
                        ],
                      ),
                    ),
                    if (!circularSeenBy(c, unit.id))
                      Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(shape: BoxShape.circle, color: OrgColors.brandRed),
                      )
                    else
                      const Icon(Icons.chevron_right_rounded, color: OrgColors.muted, size: 20),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _CardShell extends StatelessWidget {
  const _CardShell({required this.child, this.onTap});

  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(color: OrgColors.deepRed.withValues(alpha: 0.07), blurRadius: 18, offset: const Offset(0, 8)),
        ],
      ),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: OrgColors.line.withValues(alpha: 0.8)),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _CardButton extends StatelessWidget {
  const _CardButton({required this.label, required this.icon, required this.onTap, this.filled = false});

  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final style = ButtonStyle(
      padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(vertical: 12, horizontal: 8)),
      shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
      textStyle: const WidgetStatePropertyAll(TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
    );
    final text = FittedBox(fit: BoxFit.scaleDown, child: Text(label));
    return filled
        ? FilledButton.icon(
            onPressed: onTap,
            style: style.copyWith(backgroundColor: const WidgetStatePropertyAll(OrgColors.brandRed)),
            icon: Icon(icon, size: 18),
            label: text,
          )
        : OutlinedButton.icon(
            onPressed: onTap,
            style: style.copyWith(
              foregroundColor: const WidgetStatePropertyAll(OrgColors.brandRed),
              side: WidgetStatePropertyAll(BorderSide(color: OrgColors.brandRed.withValues(alpha: 0.35))),
            ),
            icon: Icon(icon, size: 18),
            label: text,
          );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.icon, required this.text, this.color = OrgColors.muted});

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: color),
        const SizedBox(width: 5),
        Text(text, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600)),
      ],
    );
  }
}

// ------------------------------------------------------------ quick actions

class _Action {
  const _Action({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.primary = false,
    this.highlight = false,
    this.badge = 0,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  /// Solid red: the main thing to do here.
  final bool primary;

  /// Subtitle in red: something waits.
  final bool highlight;
  final int badge;
}

class _ActionGrid extends StatelessWidget {
  const _ActionGrid({required this.actions});

  final List<_Action> actions;

  @override
  Widget build(BuildContext context) {
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      padding: EdgeInsets.zero,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 1.75,
      children: [for (final a in actions) _ActionTile(action: a)],
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({required this.action});

  final _Action action;

  @override
  Widget build(BuildContext context) {
    final a = action;
    final onRed = a.primary;
    final radius = BorderRadius.circular(20);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: (onRed ? OrgColors.brandRed : OrgColors.deepRed).withValues(alpha: onRed ? 0.28 : 0.06),
            blurRadius: onRed ? 16 : 12,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            HapticFeedback.selectionClick();
            a.onTap();
          },
          child: Ink(
            padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
            decoration: BoxDecoration(
              borderRadius: radius,
              color: onRed ? null : Colors.white,
              gradient: onRed
                  ? const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFF8E0606), Color(0xFFD01414)],
                    )
                  : null,
              border: onRed ? null : Border.all(color: OrgColors.line.withValues(alpha: 0.8)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(11),
                        color: onRed ? Colors.white.withValues(alpha: 0.18) : OrgColors.brandRed.withValues(alpha: 0.09),
                      ),
                      child: Icon(a.icon, size: 19, color: onRed ? Colors.white : OrgColors.brandRed),
                    ),
                    const Spacer(),
                    if (a.badge > 0)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(color: OrgColors.brandRed, borderRadius: BorderRadius.circular(10)),
                        child: Text(
                          '${a.badge}',
                          style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800),
                        ),
                      )
                    else
                      Icon(Icons.arrow_outward_rounded, size: 16, color: onRed ? Colors.white70 : OrgColors.muted),
                  ],
                ),
                const Spacer(),
                Text(
                  a.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: onRed ? Colors.white : OrgColors.text,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  a.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: onRed
                        ? Colors.white.withValues(alpha: 0.8)
                        : a.highlight
                            ? OrgColors.brandRed
                            : OrgColors.muted,
                    fontSize: 12,
                    fontWeight: a.highlight ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------ reading board

/// Each unit below: how many State circulars the committees in it have
/// opened, lowest first, so the ones to call stand out.
class _ReadingBoard extends StatelessWidget {
  const _ReadingBoard({required this.units});

  final List<OrgUnit> units;

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final state = [for (final c in repo.allCirculars()) if (c.fromUnitId == repo.root.id) c];
    final rows = [
      for (final u in units)
        () {
          final ids = {for (final s in repo.subtreeOf(u.id)) s.id};
          var delivered = 0, seen = 0;
          for (final c in state) {
            for (final t in c.targetIds) {
              if (!ids.contains(t)) continue;
              delivered++;
              if (circularSeenBy(c, t)) seen++;
            }
          }
          return (unit: u, delivered: delivered, seen: seen);
        }(),
    ]..sort((a, b) {
        double r(int s, int d) => d == 0 ? 2 : s / d;
        final byRate = r(a.seen, a.delivered).compareTo(r(b.seen, b.delivered));
        return byRate != 0 ? byRate : a.unit.name.compareTo(b.unit.name);
      });
    return _CardShell(
      child: Column(
        children: [
          for (final (i, r) in rows.indexed) ...[
            if (i > 0) const Divider(height: 1, color: OrgColors.line),
            InkWell(
              onTap: () => openCommittee(context, r.unit.id),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  children: [
                    SizedBox(
                      width: 26,
                      child: Text(
                        '${i + 1}',
                        style: const TextStyle(color: OrgColors.muted, fontSize: 12, fontWeight: FontWeight.w700),
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  r.unit.place.isNotEmpty ? r.unit.place : r.unit.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w700),
                                ),
                              ),
                              Text(
                                r.delivered == 0 ? '–' : '${(r.seen * 100 / r.delivered).round()}%',
                                style: TextStyle(
                                  color: r.delivered == 0 ? OrgColors.muted : _rateColor(r.seen / r.delivered),
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: r.delivered == 0 ? 0 : r.seen / r.delivered,
                              minHeight: 6,
                              backgroundColor: const Color(0xFFF1E4E4),
                              color: r.delivered == 0 ? OrgColors.line : _rateColor(r.seen / r.delivered),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            r.delivered == 0
                                ? 'No circulars sent here yet'
                                : 'Opened ${r.seen} of ${r.delivered} circulars sent',
                            style: const TextStyle(color: OrgColors.muted, fontSize: 11.5),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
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

  static Color _rateColor(double r) => r >= 0.75
      ? const Color(0xFF1E8E4E)
      : r >= 0.4
          ? OrgColors.warning
          : OrgColors.brandRed;
}

// ------------------------------------------------------------- kept pieces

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
              AppFeatures.meetings
                  ? 'You can follow everything in $unitName. The secretary schedules '
                      'meetings, records minutes and reads the State circulars.'
                  : 'You can follow everything in $unitName. The secretary receives '
                      'the State circulars and keeps the member records.',
              style: const TextStyle(color: OrgColors.text, fontSize: 12.5, height: 1.4),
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

