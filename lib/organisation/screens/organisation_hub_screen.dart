import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../../access/access_hub_screen.dart' show AccessService;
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
import '../widgets/luxe.dart';
import '../widgets/org_visuals.dart';
import 'circular_compose_screen.dart';
import 'circular_detail_screen.dart' show openCircularSeenBy;
import 'circulars_screen.dart';
import 'committee_detail_screen.dart';
import 'level_list_screen.dart';
import 'member_home_screen.dart';
import 'members_directory_screen.dart';
import 'public_issues_screen.dart';
import 'org_search_screen.dart';
import 'task_list_screen.dart';
import '../../l10n/l10n.dart';
import '../../geography/geo_repository.dart';
import '../../home/visitor/explore_org_screen.dart' show ExploreOrganisationScreen;
import 'share_kit_screen.dart';
import 'local_issues_screen.dart';
import 'study_library_screen.dart';
import 'polls_screen.dart';
import 'birthdays_screen.dart';

/// Personal dashboard for whoever is signed in (see [OrgSession]): their
/// committee at a glance, the circulars, quick ways in, and which units
/// below are behind on reading circulars.
class OrganisationHubScreen extends StatefulWidget {
  const OrganisationHubScreen({super.key});

  @override
  State<OrganisationHubScreen> createState() => _OrganisationHubScreenState();
}

class _OrganisationHubScreenState extends State<OrganisationHubScreen> {
  /// Units listed on the tab before "See all".
  static const _shownChildren = 6;

  @override
  void initState() {
    super.initState();
    // The State office sees its unsent drafts on the circulars card.
    if (OrgRepository.instance.isStateOffice(OrgSession.instance.memberId)) {
      Backend.loadCircularDrafts();
    }
    AccessService.canGive.addListener(_onAccess);
    AccessService.refresh();
  }

  void _onAccess() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    AccessService.canGive.removeListener(_onAccess);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final session = OrgSession.instance;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: ListenableBuilder(
        listenable: Listenable.merge([repo, session, GeoRepository.instance, MemberIssues.instance, Polls.instance]),
        builder: (context, _) {
          // Secretaries: count members' open local issues for the tile.
          final issues = MemberIssues.instance..forgetIfOtherUser();
          if (session.isSecretary && !issues.loaded && !issues.loading) {
            WidgetsBinding.instance.addPostFrameCallback((_) => issues.load());
          }
          final polls = Polls.instance..forgetIfOtherUser();
          if (!polls.loaded && !polls.loading && !polls.failed) {
            WidgetsBinding.instance.addPostFrameCallback((_) => polls.load());
          }
          // Branch members get their own, simpler Party tab. Secretaries
          // and committee members get the dashboard; committee members
          // without the buttons that change things.
          // Booths & wards admins without a committee position.
          // Their voter work is all on the Voters tab; here they explore
          // the organisation like everyone else.
          if (session.isDataAdmin) return const ExploreOrganisationScreen();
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
          final fromPublic = runsIt ? repo.openIssuesWithin(unit.id) : 0;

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
                colors: [Lux.wine, Lux.wine, Color(0x00000000)],
              ),
            ),
            child: ListView(
              key: ValueKey(unit.id),
              padding: const EdgeInsets.only(bottom: 130),
              children: [
                _DashboardHeader(unit: unit, subtree: subtree),
                if (session.receivesCirculars)
                  const NewCircularBanner(padding: EdgeInsets.fromLTRB(16, 16, 16, 0)),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (session.receivesCirculars) ...[
                        reveal(_SectionHead(
                          eyebrow: 'From the State Committee',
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
                      reveal(const _SectionHead(eyebrow: 'Shortcuts', title: 'Quick actions')),
                      const SizedBox(height: 10),
                      reveal(_ActionGrid(
                        actions: [
                          if (session.receivesCirculars)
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
                          if (session.isSecretary)
                            _Action(
                            icon: Icons.report_problem_rounded,
                            title: 'Public issues',
                            subtitle: fromPublic == 0 ? 'Reported by the public' : '$fromPublic open to follow up',
                            highlight: fromPublic > 0,
                            badge: fromPublic,
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(builder: (_) => const PublicIssuesScreen()),
                            ),
                          ),
                          _Action(
                            icon: Icons.forum_rounded,
                            title: 'Local issues',
                            subtitle: session.isSecretary && MemberIssues.instance.openToUs > 0
                                ? '${MemberIssues.instance.openToUs} open from members'
                                : 'Report a problem',
                            highlight: session.isSecretary && MemberIssues.instance.openToUs > 0,
                            badge: session.isSecretary ? MemberIssues.instance.openToUs : 0,
                            onTap: () => openLocalIssues(context),
                          ),
                          _Action(
                            icon: Icons.how_to_vote_rounded,
                            title: 'Quick polls',
                            subtitle: polls.waiting > 0
                                ? '${polls.waiting} waiting for your vote'
                                : session.isSecretary ? 'Ask your members' : 'Vote on questions',
                            highlight: polls.waiting > 0,
                            badge: polls.waiting,
                            onTap: () => openPolls(context),
                          ),
                          _Action(
                            icon: Icons.local_library_rounded,
                            title: 'Party study',
                            subtitle: 'Classes, documents, books',
                            onTap: () => openStudyLibrary(context),
                          ),
                          _Action(
                            icon: Icons.campaign_rounded,
                            title: 'Posters & videos',
                            subtitle: 'Share on social media',
                            onTap: () => openShareKit(context),
                          ),
                          if (AccessService.canGive.value)
                            _Action(
                              icon: Icons.key_rounded,
                              title: 'Access',
                              subtitle: 'Who can do what',
                              onTap: () => AccessService.open(context),
                            ),
                          if (unit.level == OrgLevel.state)
                            _Action(
                              icon: Icons.account_tree_rounded,
                              title: 'Committees',
                              subtitle: 'Browse the structure',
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
                      const BirthdaysCard(padding: EdgeInsets.only(top: 20)),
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
                      if (session.receivesCirculars && children.isNotEmpty) ...[
                        const SizedBox(height: 24),
                        reveal(_SectionHead(
                          eyebrow: unit.level == OrgLevel.state ? 'Across Kerala' : 'Below you',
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
                      // Your committee is the card at the top (tap it to open).
                      // Here: the units that report to it, once, and deeper
                      // levels only for district and area committees.
                      if (children.isNotEmpty && unit.level != OrgLevel.state) ...[
                        const SizedBox(height: 24),
                        reveal(_SectionHead(
                          eyebrow: 'Under ${unit.place}',
                          title: unit.level.below!.plural,
                          subtitle: children.length == 1
                              ? '1 reports to this committee.'
                              : '${children.length} report to this committee.',
                          action: 'Open committee',
                          onAction: () => openCommittee(context, unit.id),
                        )),
                        const SizedBox(height: 10),
                        for (final c in children.take(_shownChildren))
                          reveal(Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: ChildUnitCard(unit: c),
                          )),
                        if (children.length > _shownChildren)
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton(
                              onPressed: () => openCommittee(context, unit.id),
                              child: Text('See all ${children.length} ${unit.level.below!.plural.toLowerCase()}',
                                  style: const TextStyle(color: OrgColors.brandRed, fontWeight: FontWeight.w700)),
                            ),
                          ),
                        if (unit.level.index + 2 < OrgLevel.values.length) ...[
                          const SizedBox(height: 14),
                          reveal(const _SectionHead(
                            title: 'Further down',
                            subtitle: 'Every unit at each level below.',
                          )),
                          const SizedBox(height: 10),
                          reveal(_StructureLadder(unit: unit, subtree: subtree)),
                        ],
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

  static const double _cardHeight = 196;
  static const double _overlap = 96;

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
    final role = (OrgSession.instance.isSecretary ? CommitteeRole.secretary : CommitteeRole.member).labelAt(unit.level);
    return Stack(
      children: [
        Column(
          children: [
            LuxHeroBackdrop(
              child: Padding(
                padding: EdgeInsets.fromLTRB(20, top + 14, 16, _overlap + 22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        GestureDetector(
                          onTap: () => openProfile(context),
                          child: Container(
                            padding: const EdgeInsets.all(2.2),
                            decoration: const BoxDecoration(shape: BoxShape.circle, gradient: Lux.foil),
                            child: Container(
                              padding: const EdgeInsets.all(2),
                              decoration: const BoxDecoration(shape: BoxShape.circle, color: Lux.wine),
                              child: InitialsAvatar(member: me, size: 50, onDark: true),
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${_greeting()},',
                                style: TextStyle(
                                  color: Lux.goldLight.withValues(alpha: 0.95),
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 0.4,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                me.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Lux.serif(size: 22, color: Colors.white),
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
                        Container(width: 4, height: 4, decoration: const BoxDecoration(shape: BoxShape.circle, color: Lux.gold)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '$role · $place',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.88),
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.2,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Material(
                      color: Colors.white.withValues(alpha: 0.10),
                      shape: StadiumBorder(side: BorderSide(color: Lux.gold.withValues(alpha: 0.45))),
                      child: InkWell(
                        customBorder: const StadiumBorder(),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(builder: (_) => const OrgSearchScreen()),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                          child: Row(
                            children: [
                              const Icon(Icons.search_rounded, color: Lux.goldLight, size: 21),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  searchHint,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 14),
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

/// The committee at a glance, as a dark "membership card" with gold foil:
/// members, and how many committees sit below it at each level. For the
/// State, the party's own count.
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
    Widget stat(String value, String label, IconData icon, VoidCallback onTap) => Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onTap,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 16, color: Lux.gold),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    value,
                    style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800, height: 1.1),
                  ),
                ),
                Text(label, maxLines: 1, style: TextStyle(color: Colors.white.withValues(alpha: 0.6), fontSize: 11)),
              ],
            ),
          ),
        );
    Widget divider() => Container(
          width: 1,
          margin: const EdgeInsets.symmetric(vertical: 10),
          color: Colors.white.withValues(alpha: 0.12),
        );
    return GestureDetector(
      onTap: isState ? null : () => openCommittee(context, unit.id),
      child: Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: Lux.night,
        border: Border.all(color: Lux.gold.withValues(alpha: 0.55)),
        boxShadow: [
          BoxShadow(color: Lux.wine.withValues(alpha: 0.38), blurRadius: 28, offset: const Offset(0, 14)),
        ],
      ),
      child: Stack(
        children: [
          Positioned(
            right: -34,
            bottom: -46,
            child: Opacity(
              opacity: 0.07,
              child: Image.asset('assets/images/cpim_emblem.png', width: 190, height: 190),
            ),
          ),
          Positioned(
            left: -70,
            top: -90,
            child: Container(
              width: 240,
              height: 240,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [const Color(0xFFE0A84A).withValues(alpha: 0.16), const Color(0x00E0A84A)],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 15, 18, 11),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  isState ? 'KERALA AT A GLANCE' : unit.name.toUpperCase(),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Lux.goldLight,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 1.6,
                                  ),
                                ),
                              ),
                              if (!isState)
                                const Icon(Icons.chevron_right_rounded, size: 16, color: Lux.goldLight),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              ShaderMask(
                                blendMode: BlendMode.srcIn,
                                shaderCallback: (r) => Lux.foil.createShader(r),
                                child: AnimatedCount(
                                  value: members,
                                  format: compactCount,
                                  style: Lux.serif(size: 34, color: Colors.white, height: 1.05),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Padding(
                                padding: const EdgeInsets.only(bottom: 3),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'members',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                        height: 1.1,
                                      ),
                                    ),
                                    Text(
                                      formatIndian(members),
                                      style: TextStyle(
                                        color: Lux.goldLight.withValues(alpha: 0.8),
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                      ),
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
                      width: 50,
                      height: 50,
                      padding: const EdgeInsets.all(1.8),
                      decoration: const BoxDecoration(shape: BoxShape.circle, gradient: Lux.foil),
                      child: Container(
                        padding: const EdgeInsets.all(9),
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(colors: [Color(0xFFD01414), Color(0xFF7E0606)]),
                        ),
                        child: Image.asset('assets/images/cpim_emblem.png', fit: BoxFit.contain),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                const GoldRule(),
                const SizedBox(height: 4),
                if (levels.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Text(
                      'Your branch is the party’s primary unit.',
                      style: TextStyle(color: Colors.white70, fontSize: 12.5),
                    ),
                  )
                else
                  Expanded(
                    child: Row(
                      children: [
                        if (!isState) ...[
                          stat('${unit.seats.length}', 'In committee', Icons.groups_rounded,
                              () => openCommittee(context, unit.id, tab: CommitteeTab.members)),
                          divider(),
                        ],
                        for (final (i, l) in levels.indexed) ...[
                          if (i > 0) divider(),
                          stat(
                            compactCount(countAt(l)),
                            switch (l) {
                              OrgLevel.district => 'Districts',
                              OrgLevel.area => 'Areas',
                              OrgLevel.local => 'Locals',
                              OrgLevel.branch => 'Branches',
                              OrgLevel.state => 'State',
                            },
                            l.icon,
                            () {
                              if (l == unit.level.below && !isState) {
                                openCommittee(context, unit.id);
                              } else {
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(builder: (_) => LevelListScreen(level: l)),
                                );
                              }
                            },
                          ),
                        ],
                      ],
                    ),
                  ),
                if (isState)
                  Row(
                    children: [
                      const Icon(Icons.verified_rounded, size: 12, color: Lux.gold),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          'Party figures · ${PartyStrength.source}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: Colors.white.withValues(alpha: 0.55), fontSize: 10.5),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
      ),
    );
  }
}

// ---------------------------------------------------------------- circulars

class _SectionHead extends StatelessWidget {
  const _SectionHead({required this.title, this.eyebrow, this.subtitle, this.action, this.onAction});

  final String title;
  final String? eyebrow;
  final String? subtitle;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => LuxSectionHead(
        title: title,
        eyebrow: eyebrow,
        subtitle: subtitle,
        action: action,
        onAction: onAction,
      );
}

/// State office: the latest circular and who has opened it.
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
            Text('No circulars yet', style: Lux.serif(size: 17)),
            const SizedBox(height: 4),
            const Text(
              'Write the first one. Every committee secretary you choose gets it in the app.',
              style: TextStyle(color: Lux.mutedInk, fontSize: 13, height: 1.4),
            ),
            const SizedBox(height: 14),
            _CardButton(label: 'Write a circular', icon: Icons.edit_note_rounded, filled: true, onTap: () => openCircularCompose(context)),
          ],
        ),
      );
    }
    final c = state.first;
    final t = circularTally(c);
    final current = state.where(circularIsOpen).length;
    return _CardShell(
      onTap: () => openCircular(context, c.id),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  gradient: Lux.night,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text(
                  'LATEST',
                  style: TextStyle(color: Lux.goldLight, fontSize: 9.5, fontWeight: FontWeight.w800, letterSpacing: 1.4),
                ),
              ),
              const SizedBox(width: 8),
              CircularCategoryChip(category: c.category),
              const SizedBox(width: 6),
              if (c.isSample) ...[const SamplePill(), const SizedBox(width: 6)],
              if (c.isUrgent) const UrgentPill(),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  c.refNo,
                  textAlign: TextAlign.right,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Lux.goldDeep, fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: 0.3),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            c.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Lux.serif(size: 17, height: 1.4),
          ),
          const SizedBox(height: 4),
          Text(
            'Sent ${relativeDay(c.issuedAt).toLowerCase()} · ${circularDueText(c)}',
            style: const TextStyle(color: Lux.mutedInk, fontSize: 12.5),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Lux.ivory,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Lux.hairline),
            ),
            child: Row(
              children: [
                LuxRing(value: t.total == 0 ? 0 : t.seen / t.total, size: 70),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Opened by',
                        style: TextStyle(color: Lux.goldDeep, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 0.8),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${t.seen} of ${t.total} committees',
                        style: const TextStyle(color: Lux.ink, fontSize: 15.5, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 8),
                      DeliveryBar(circular: c, height: 6),
                      const SizedBox(height: 5),
                      Text(
                        t.unseen == 0 ? 'Every committee has opened it' : '${t.unseen} still to open it',
                        style: const TextStyle(color: Lux.mutedInk, fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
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
          const SizedBox(height: 12),
          const GoldRule(),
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
                    color: Lux.goldDeep,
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
  Widget build(BuildContext context) => LuxCard(onTap: onTap, child: child);
}

class _CardButton extends StatelessWidget {
  const _CardButton({required this.label, required this.icon, required this.onTap, this.filled = false});

  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(14);
    final fg = filled ? Colors.white : Lux.crimson;
    return Material(
      type: MaterialType.transparency,
      borderRadius: radius,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: Ink(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
          decoration: BoxDecoration(
            borderRadius: radius,
            gradient: filled ? const LinearGradient(colors: [Color(0xFFB80F0F), Color(0xFF7E0808)]) : null,
            color: filled ? null : Lux.paper,
            border: Border.all(color: filled ? Lux.gold.withValues(alpha: 0.6) : Lux.gold.withValues(alpha: 0.55)),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 18, color: filled ? Lux.goldLight : Lux.goldDeep),
                const SizedBox(width: 6),
                Text(label, style: TextStyle(color: fg, fontSize: 13.5, fontWeight: FontWeight.w800)),
              ],
            ),
          ),
        ),
      ),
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

/// Way into Booths & wards for committee people who also look after them
/// (and the State office).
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
      childAspectRatio: 1.62,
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
    final dark = a.primary;
    return LuxCard(
      dark: dark,
      radius: 22,
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      onTap: () {
        HapticFeedback.selectionClick();
        a.onTap();
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              LuxMedallion(icon: a.icon, size: 38, onDark: dark),
              const Spacer(),
              if (a.badge > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(color: Lux.ruby, borderRadius: BorderRadius.circular(10)),
                  child: Text(
                    '${a.badge}',
                    style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800),
                  ),
                )
              else
                Icon(Icons.arrow_outward_rounded, size: 16, color: dark ? Lux.goldLight : Lux.goldDeep),
            ],
          ),
          const Spacer(),
          Text(
            a.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: dark ? Colors.white : Lux.ink,
              fontSize: 14.5,
              fontWeight: FontWeight.w800,
            ),
          ),
          Text(
            a.subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: dark
                  ? Lux.goldLight.withValues(alpha: 0.85)
                  : a.highlight
                      ? Lux.ruby
                      : Lux.mutedInk,
              fontSize: 12,
              fontWeight: a.highlight ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------ reading board

/// Each unit below: how many State circulars the committees in it have
/// opened, lowest first, so the ones to call stand out. Shows the five
/// lowest until asked for all.
class _ReadingBoard extends StatefulWidget {
  const _ReadingBoard({required this.units});

  final List<OrgUnit> units;

  @override
  State<_ReadingBoard> createState() => _ReadingBoardState();
}

class _ReadingBoardState extends State<_ReadingBoard> {
  static const int _few = 5;
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final state = [for (final c in repo.allCirculars()) if (c.fromUnitId == repo.root.id) c];
    final rows = [
      for (final u in widget.units)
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
    final shown = _all || rows.length <= _few + 1 ? rows : rows.take(_few).toList();
    return _CardShell(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.phone_in_talk_rounded, size: 16, color: Lux.goldDeep),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  _all ? 'All, lowest first' : 'Lowest first · worth a call',
                  style: const TextStyle(color: Lux.goldDeep, fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          for (final (i, r) in shown.indexed) ...[
            if (i > 0) const Divider(height: 1, color: Lux.hairline),
            InkWell(
              onTap: () => openCommittee(context, r.unit.id),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  children: [
                    Container(
                      width: 26,
                      height: 26,
                      alignment: Alignment.center,
                      margin: const EdgeInsets.only(right: 10),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: i < 3 && r.delivered > 0 ? Lux.crimson : Lux.ivory,
                        border: Border.all(color: i < 3 && r.delivered > 0 ? Lux.gold : Lux.hairline),
                      ),
                      child: Text(
                        '${i + 1}',
                        style: TextStyle(
                          color: i < 3 && r.delivered > 0 ? Lux.goldLight : Lux.mutedInk,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                        ),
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
                                  style: const TextStyle(color: Lux.ink, fontSize: 14, fontWeight: FontWeight.w700),
                                ),
                              ),
                              Text(
                                r.delivered == 0 ? '–' : '${(r.seen * 100 / r.delivered).round()}%',
                                style: TextStyle(
                                  color: r.delivered == 0 ? Lux.mutedInk : _rateColor(r.seen / r.delivered),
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
                              minHeight: 5,
                              backgroundColor: const Color(0xFFF1E6D6),
                              color: r.delivered == 0 ? Lux.hairline : _rateColor(r.seen / r.delivered),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            r.delivered == 0
                                ? 'No circulars sent here yet'
                                : 'Opened ${r.seen} of ${r.delivered} circulars sent',
                            style: const TextStyle(color: Lux.mutedInk, fontSize: 11.5),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    const Icon(Icons.chevron_right_rounded, color: Lux.goldDeep),
                  ],
                ),
              ),
            ),
          ],
          if (rows.length > _few + 1) ...[
            const SizedBox(height: 4),
            _CardButton(
              label: _all ? 'Show fewer' : 'Show all ${rows.length}',
              icon: _all ? Icons.expand_less_rounded : Icons.expand_more_rounded,
              onTap: () => setState(() => _all = !_all),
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
    final shape = StadiumBorder(side: BorderSide(color: Lux.gold.withValues(alpha: 0.6)));
    return Material(
      color: Colors.white.withValues(alpha: 0.08),
      shape: shape,
      child: InkWell(
        customBorder: shape,
        onTap: onTap,
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.person_outline_rounded, color: Lux.goldLight, size: 18),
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
    final levels = OrgLevel.values.where((l) => l.index > unit.level.index + 1).toList();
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
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => LevelListScreen(level: levels[i]),
              )),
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

