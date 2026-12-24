import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../data/org_models.dart';
import '../data/org_repository.dart';
import '../data/org_session.dart';
import '../org_forms.dart';
import '../org_routes.dart';
import '../org_tiles.dart';
import '../org_ui.dart';
import '../utils/org_format.dart';
import '../widgets/member_manage.dart';
import '../widgets/member_sheet.dart';
import '../../l10n/l10n.dart';
import '../../app_features.dart';
import '../../home/visitor/district_identity.dart';
import '../data/party_strength.dart';
import 'circular_compose_screen.dart';
import 'polls_screen.dart';
import 'reports_screen.dart';
import 'task_list_screen.dart';

enum CommitteeTab { structure, members, meetings, polls, tasks, circulars }

/// One committee or branch: where it sits, who is on it, its meetings and tasks.
class CommitteeDetailScreen extends StatelessWidget {
  const CommitteeDetailScreen({
    super.key,
    required this.unitId,
    this.initialTab = CommitteeTab.structure,
  });

  final String unitId;
  final CommitteeTab initialTab;

  static String _label(CommitteeTab tab) => switch (tab) {
        CommitteeTab.structure => 'Structure',
        CommitteeTab.members => 'Members',
        CommitteeTab.meetings => 'Meetings',
        CommitteeTab.polls => 'Polls',
        CommitteeTab.tasks => 'Tasks',
        CommitteeTab.circulars => 'Circulars',
      };

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final unit = repo.unit(unitId);
    final tabs = [
      if (unit.level != OrgLevel.branch) CommitteeTab.structure,
      CommitteeTab.members,
      if (AppFeatures.meetings) CommitteeTab.meetings,
      CommitteeTab.polls,
      if (AppFeatures.tasks) CommitteeTab.tasks,
      if (OrgSession.instance.receivesCirculars) CommitteeTab.circulars,
    ];
    final initialIndex = tabs.contains(initialTab) ? tabs.indexOf(initialTab) : 0;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: DefaultTabController(
        length: tabs.length,
        initialIndex: initialIndex,
        child: Scaffold(
          backgroundColor: OrgColors.background,
          body: ListenableBuilder(
            listenable: repo,
            builder: (context, _) => Column(
              children: [
                _CommitteeHeader(unit: unit),
                TabBar(
                  labelColor: Colors.white,
                  unselectedLabelColor: OrgColors.muted,
                  indicator: BoxDecoration(
                    color: OrgColors.brandRed,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  indicatorSize: TabBarIndicatorSize.tab,
                  splashBorderRadius: BorderRadius.circular(20),
                  padding: const EdgeInsets.fromLTRB(10, 10, 10, 2),
                  labelPadding: const EdgeInsets.symmetric(horizontal: 16),
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  unselectedLabelStyle:
                      const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  tabs: [for (final t in tabs) Tab(text: tr(_label(t)))],
                ),
                Expanded(
                  child: TabBarView(
                    children: [
                      for (final t in tabs)
                        switch (t) {
                          CommitteeTab.structure => _StructureTab(unit: unit),
                          CommitteeTab.members => _MembersTab(unit: unit),
                          CommitteeTab.meetings => _MeetingsTab(unit: unit),
                          CommitteeTab.polls => _PollsTab(unit: unit),
                          CommitteeTab.tasks => _TasksTab(unit: unit),
                          CommitteeTab.circulars => _CircularsTab(unit: unit),
                        },
                    ],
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

EdgeInsets _tabPadding(BuildContext context) =>
    EdgeInsets.fromLTRB(16, 14, 16, 32 + MediaQuery.paddingOf(context).bottom);

class _CommitteeHeader extends StatelessWidget {
  const _CommitteeHeader({required this.unit});

  final OrgUnit unit;

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final path = repo.pathTo(unit.id);
    final ancestors = path.sublist(0, path.length - 1);
    final crumbs = crumbLabels(path);
    final secretary = repo.secretaryOf(unit.id);
    final rate = repo.decisionRate(unit.id);
    final top = MediaQuery.paddingOf(context).top;
    final isBranch = unit.level == OrgLevel.branch;

    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: OrgColors.header,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(26)),
      ),
      padding: EdgeInsets.fromLTRB(4, top + 2, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconButton(
                tooltip: tr('Back'),
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
              ),
              // Breadcrumb: tap any level above to jump to it.
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  reverse: true,
                  child: Row(
                    children: [
                      for (var i = 0; i < ancestors.length; i++) ...[
                        if (i > 0)
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 16,
                            color: Colors.white.withValues(alpha: 0.6),
                          ),
                        InkWell(
                          onTap: OrgSession.instance.canSee(ancestors[i].id)
                              ? () => openCommittee(context, ancestors[i].id, replace: true)
                              : null,
                          borderRadius: BorderRadius.circular(8),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                            child: Text(
                              crumbs[i],
                              style: TextStyle(
                                color: Colors.white.withValues(
                                  alpha: OrgSession.instance.canSee(ancestors[i].id)
                                      ? 0.85
                                      : 0.45,
                                ),
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(left: 12, top: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    LevelBadge(level: unit.level, onDark: true, long: true),
                    if (unit.id == OrgSession.instance.unitId) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Text(
                          'YOUR COMMITTEE',
                          style: TextStyle(
                            color: OrgColors.brandRed,
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        unit.name,
                        style: const TextStyle(
                          fontFamily: 'Fraunces',
                          fontFamilyFallback: ['NotoSerifMalayalam', 'NotoSansMalayalam'],
                          color: Color(0xFFFBF5EC),
                          fontSize: 26,
                          fontWeight: FontWeight.w600,
                          height: 1.15,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    // The party emblem for the State; a district's own mark
                    // for a district; the level's icon below that.
                    Container(
                      width: 58,
                      height: 58,
                      padding: EdgeInsets.all(unit.level == OrgLevel.state ? 11 : 0),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withValues(alpha: 0.14),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.35), width: 1.5),
                      ),
                      child: unit.level == OrgLevel.state
                          ? Image.asset('assets/images/cpim_emblem.png', fit: BoxFit.contain)
                          : Icon(
                              unit.level == OrgLevel.district ? districtIdentity(unit.id).icon : unit.level.icon,
                              color: Colors.white,
                              size: 26,
                            ),
                    ),
                  ],
                ),
                if (unit.level == OrgLevel.district && districtIdentity(unit.id).tagline.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      districtIdentity(unit.id).tagline,
                      style: const TextStyle(color: Color(0xFFFFD27A), fontSize: 12.5, fontWeight: FontWeight.w600),
                    ),
                  ),
                if (secretary != null) ...[
                  const SizedBox(height: 12),
                  InkWell(
                    onTap: () =>
                        showMemberSheet(context, secretary.id, currentUnitId: unit.id),
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          InitialsAvatar(member: secretary, size: 48, onDark: true),
                          const SizedBox(width: 10),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isBranch ? 'Branch Secretary' : 'Secretary',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.75),
                                  fontSize: 11,
                                ),
                              ),
                              Text(
                                secretary.name,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                _HeaderStats(
                  children: [
                    if (unit.level == OrgLevel.state) ...[
                      // The party's own figures for Kerala.
                      _HeaderStat(
                        value: compactCount(repo.membershipOf(unit.id)),
                        label: 'Members',
                        icon: Icons.groups_rounded,
                      ),
                      for (final l in const [OrgLevel.district, OrgLevel.local, OrgLevel.branch])
                        _HeaderStat(
                          value: compactCount(PartyStrength.committeesAt(l)),
                          label: switch (l) {
                            OrgLevel.district => 'Districts',
                            OrgLevel.local => 'Locals',
                            _ => 'Branches',
                          },
                          icon: l.icon,
                        ),
                    ] else ...[
                      _HeaderStat(
                        value: '${unit.seats.length}',
                        label: isBranch ? 'Members' : 'In committee',
                      ),
                      _HeaderStat(
                        value: compactCount(repo.membershipOf(unit.id)),
                        label: 'Members',
                      ),
                    ],
                    if (AppFeatures.meetings)
                      _HeaderStat(
                        value: rate == null ? '–' : '${(rate * 100).round()}%',
                        label: 'Tasks done',
                      ),
                    if (AppFeatures.tasks)
                      _HeaderStat(
                        value: '${repo.openActionCount(unit.id)}',
                        label: 'Open tasks',
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The numbers in the header: up to four in a row, more in rows of three, so
/// that every label can be read.
class _HeaderStats extends StatelessWidget {
  const _HeaderStats({required this.children});

  final List<_HeaderStat> children;

  @override
  Widget build(BuildContext context) {
    // Malayalam words are longer: four stand two by two.
    final perRow = switch (children.length) {
      > 4 => 3,
      4 when AppLanguage.instance.isMalayalam => 2,
      final n => n,
    };
    return Column(
      children: [
        for (var i = 0; i < children.length; i += perRow) ...[
          if (i > 0) const SizedBox(height: 8),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (n, stat) in children.skip(i).take(perRow).indexed) ...[
                  if (n > 0) const SizedBox(width: 8),
                  stat,
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _HeaderStat extends StatelessWidget {
  const _HeaderStat({required this.value, required this.label, this.icon});

  final String value;
  final String label;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          children: [
            if (icon != null) ...[
              Icon(icon, size: 15, color: const Color(0xFFFFD27A)),
              const SizedBox(height: 4),
            ],
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 11, height: 1.25),
            ),
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ Structure

/// "Things to watch" at the top of a committee's page: next meeting, tasks
/// past their date (here and below), the last attendance. Secretaries above
/// get the way into the reports for this committee.
class _WatchCard extends StatelessWidget {
  const _WatchCard({required this.unit});

  final OrgUnit unit;

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final session = OrgSession.instance;
    final next = AppFeatures.meetings ? repo.nextMeetingFor(unit.id) : null;
    final late = AppFeatures.tasks ? repo.overdueWithin(unit.id) : 0;
    final last = AppFeatures.meetings ? repo.lastMarkedMeeting(unit.id) : null;
    final canReport = session.manages(unit.id) && unit.level != OrgLevel.branch;
    if (next == null && late == 0 && last == null && !canReport) return const SizedBox.shrink();
    Widget row(IconData icon, Color color, String text, VoidCallback? onTap) => InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(
              children: [
                Icon(icon, size: 18, color: color),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(text, style: const TextStyle(color: OrgColors.text, fontSize: 13, fontWeight: FontWeight.w600)),
                ),
                if (onTap != null) const Icon(Icons.chevron_right_rounded, size: 18, color: OrgColors.muted),
              ],
            ),
          ),
        );
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (next != null || late > 0 || last != null)
            Container(
              padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF8EA),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFF1DCB4)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('Things to watch',
                      style: TextStyle(color: OrgColors.warning, fontWeight: FontWeight.w600, fontSize: 13)),
                  const SizedBox(height: 4),
                  if (next != null)
                    row(
                      Icons.event_rounded,
                      OrgColors.info,
                      '${tr('Next meeting')}: ${formatDayMonth(next.startsAt)}, ${formatTime(next.startsAt)}'
                          '${next.unitId == unit.id ? '' : ' · ${repo.unit(next.unitId).name}'}',
                      () => openMeeting(context, next.id),
                    ),
                  if (late > 0)
                    row(
                      Icons.assignment_late_rounded,
                      OrgColors.brandRed,
                      '$late ${tr(late == 1 ? 'task past its date' : 'tasks past their date')}',
                      () => Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) => TaskListScreen(
                          title: tr('Late tasks'),
                          subtitle: '${unit.name} and below',
                          load: () => repo.actionsAll
                              .where((a) => a.isOverdue && repo.isWithin(a.unitId, unit.id))
                              .toList()
                            ..sort((a, b) => a.due.compareTo(b.due)),
                        ),
                      )),
                    ),
                  if (last != null)
                    row(
                      Icons.how_to_reg_rounded,
                      OrgColors.success,
                      '${tr('Last meeting')}: ${last.attendancePct}% ${tr('attendance')} (${formatDayMonth(last.startsAt)})',
                      () => openMeeting(context, last.id),
                    ),
                ],
              ),
            ),
          if (canReport) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => openReports(context, unit.id),
                style: orgOutlinedButton,
                icon: const Icon(Icons.summarize_rounded, size: 18),
                label: const Text('Reports'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _StructureTab extends StatelessWidget {
  const _StructureTab({required this.unit});

  final OrgUnit unit;

  @override
  Widget build(BuildContext context) {
    final kids = OrgRepository.instance.childrenOf(unit.id);
    final below = unit.level.below!;
    final noun = (kids.length == 1 ? below.title : below.plural).toLowerCase();
    return ListView(
      padding: _tabPadding(context),
      children: [
        _WatchCard(unit: unit),
        Text(
          kids.isEmpty
              ? 'No ${below.plural.toLowerCase()} added yet'
              : '${kids.length} $noun ${kids.length == 1 ? 'reports' : 'report'} to this committee',
          style: const TextStyle(color: OrgColors.muted, fontSize: 13),
        ),
        const SizedBox(height: 12),
        if (kids.isEmpty)
          const EmptyHint(
            icon: Icons.account_tree_outlined,
            message: 'Units under this committee will appear here once they are added.',
          )
        else
          for (var i = 0; i < kids.length; i++)
            _TreeRow(isLast: i == kids.length - 1, child: ChildUnitCard(unit: kids[i])),
      ],
    );
  }
}

/// Draws the tree connector to the left of each child card.
class _TreeRow extends StatelessWidget {
  const _TreeRow({required this.isLast, required this.child});

  final bool isLast;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(width: 18, child: CustomPaint(painter: _TreeLinePainter(isLast: isLast))),
          Expanded(
            child: Padding(padding: const EdgeInsets.only(bottom: 10), child: child),
          ),
        ],
      ),
    );
  }
}

class _TreeLinePainter extends CustomPainter {
  const _TreeLinePainter({required this.isLast});

  final bool isLast;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = OrgColors.line
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    const x = 6.0;
    final mid = (size.height - 10) / 2;
    canvas.drawLine(const Offset(x, 0), Offset(x, isLast ? mid : size.height), paint);
    canvas.drawLine(Offset(x, mid), Offset(size.width, mid), paint);
  }

  @override
  bool shouldRepaint(_TreeLinePainter oldDelegate) => oldDelegate.isLast != isLast;
}

// -------------------------------------------------------------------- Members

class _MembersTab extends StatelessWidget {
  const _MembersTab({required this.unit});

  final OrgUnit unit;

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final isBranch = unit.level == OrgLevel.branch;
    final manages = OrgSession.instance.manages(unit.id);
    final secretary = unit.seats.where((s) => s.role == CommitteeRole.secretary).toList();
    final secretariat = unit.seats.where((s) => s.role == CommitteeRole.secretariat).toList();
    final rest = unit.seats.where((s) => s.role == CommitteeRole.member).toList()
      ..sort((a, b) => repo.member(a.memberId).name.compareTo(repo.member(b.memberId).name));
    final former = manages && isBranch
        ? repo.inactiveMembersWithin(unit.id).where((m) => m.homeBranchId == unit.id).toList()
        : const <Member>[];

    Widget heading(String text, {int? count}) => Padding(
          padding: const EdgeInsets.only(top: 18, bottom: 8),
          child: Row(
            children: [
              Text(
                tr(text).toUpperCase(),
                style: const TextStyle(
                  color: OrgColors.muted,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.8,
                ),
              ),
              if (count != null) ...[
                const SizedBox(width: 6),
                Text('$count', style: const TextStyle(color: OrgColors.muted, fontSize: 11.5)),
              ],
            ],
          ),
        );

    return ListView(
      padding: _tabPadding(context),
      children: [
        if (isBranch) _WatchCard(unit: unit),
        Row(
          children: [
            Expanded(
              child: Text(
                '${unit.seats.length} ${isBranch ? 'members in this branch' : 'members on this committee'}',
                style: const TextStyle(color: OrgColors.muted, fontSize: 13),
              ),
            ),
            if (manages)
              FilledButton.icon(
                onPressed: () => isBranch
                    ? showMemberForm(context, branchId: unit.id)
                    : showAddToCommitteeSheet(context, unit),
                style: FilledButton.styleFrom(
                  backgroundColor: OrgColors.brandRed,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                  shape: const StadiumBorder(),
                  textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                icon: Icon(isBranch ? Icons.person_add_alt_1_rounded : Icons.group_add_rounded, size: 18),
                label: Text(isBranch ? 'Add member' : 'Add to committee'),
              ),
          ],
        ),
        if (secretary.isNotEmpty || secretariat.isNotEmpty) ...[
          heading('Office-bearers'),
          _OfficeBearers(unit: unit, seats: [...secretary, ...secretariat]),
        ],
        if (rest.isNotEmpty) ...[
          heading(isBranch ? 'Branch members' : 'Committee members', count: rest.length),
          for (final s in rest)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _MemberTile(memberId: s.memberId, unit: unit),
            ),
        ],
        if (unit.seats.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 24),
            child: EmptyHint(icon: Icons.groups_outlined, message: 'No one is on the rolls here yet.'),
          ),
        if (former.isNotEmpty) ...[
          heading('Former members', count: former.length),
          for (final m in former)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _MemberTile(memberId: m.id, unit: unit, former: true),
            ),
        ],
      ],
    );
  }
}

/// The secretary and secretariat, in one card with their positions.
class _OfficeBearers extends StatelessWidget {
  const _OfficeBearers({required this.unit, required this.seats});

  final OrgUnit unit;
  final List<Seat> seats;

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: OrgColors.line.withValues(alpha: 0.8)),
        boxShadow: [
          BoxShadow(color: OrgColors.deepRed.withValues(alpha: 0.05), blurRadius: 14, offset: const Offset(0, 6)),
        ],
      ),
      child: Column(
        children: [
          for (final (i, s) in seats.indexed)
            InkWell(
              onTap: () => showMemberSheet(context, s.memberId, currentUnitId: unit.id),
              child: Container(
                padding: EdgeInsets.fromLTRB(14, i == 0 ? 14 : 10, 10, 10),
                decoration: BoxDecoration(
                  gradient: s.role == CommitteeRole.secretary
                      ? LinearGradient(
                          begin: Alignment.centerLeft,
                          end: Alignment.centerRight,
                          colors: [const Color(0xFFF3EAD8).withValues(alpha: 0.7), const Color(0xFFFFFFFF)],
                        )
                      : null,
                  border: i == seats.length - 1
                      ? null
                      : const Border(bottom: BorderSide(color: OrgColors.line)),
                ),
                child: Row(
                  children: [
                    InitialsAvatar(member: repo.member(s.memberId), size: s.role == CommitteeRole.secretary ? 50 : 42),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tr(s.role.labelAt(unit.level)).toUpperCase(),
                            style: TextStyle(
                              color: const Color(0xFFA98142),
                              fontSize: 9.5,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 1.4,
                            ),
                          ),
                          Text(
                            repo.member(s.memberId).name,
                            style: TextStyle(
                              color: OrgColors.text,
                              fontSize: s.role == CommitteeRole.secretary ? 16 : 14.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (repo.member(s.memberId).occupation.isNotEmpty)
                            Text(
                              repo.member(s.memberId).occupation,
                              style: const TextStyle(color: OrgColors.muted, fontSize: 12),
                            ),
                        ],
                      ),
                    ),
                    _CallButton(member: repo.member(s.memberId)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Round call button; hidden for yourself and when there is no number.
class _CallButton extends StatelessWidget {
  const _CallButton({required this.member});

  final Member member;

  @override
  Widget build(BuildContext context) {
    if (member.localPhone.isEmpty || member.id == OrgSession.instance.memberId) {
      return const SizedBox(width: 8);
    }
    return IconButton(
      tooltip: tr('Call'),
      onPressed: () => contactMember(context, member, ContactMethod.call),
      style: IconButton.styleFrom(
        backgroundColor: const Color(0xFFFFFFFF),
        side: const BorderSide(color: Color(0xFFE6DCCB), width: 0.8),
      ),
      icon: const Icon(Icons.call_outlined, color: OrgColors.brandRed, size: 18),
    );
  }
}

class _MemberTile extends StatelessWidget {
  const _MemberTile({required this.memberId, required this.unit, this.former = false});

  final String memberId;
  final OrgUnit unit;

  /// No longer active: shown faded, with their status.
  final bool former;

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final member = repo.member(memberId);
    final others = repo.seatsOf(memberId).where((s) => s.unit.id != unit.id).toList();
    final higher = others.where((s) => s.unit.level.index < unit.level.index).toList()
      ..sort((a, b) => a.unit.level.index.compareTo(b.unit.level.index));
    return Opacity(
      opacity: former ? 0.7 : 1,
      child: OrgCard(
        onTap: () => showMemberSheet(context, memberId, currentUnitId: unit.id),
        padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
        child: Row(
          children: [
            InitialsAvatar(member: member, size: 42),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    member.name,
                    style: const TextStyle(color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    former
                        ? [member.status.label, if (member.statusNote.isNotEmpty) member.statusNote].join(' · ')
                        : [
                            if (member.occupation.isNotEmpty) member.occupation,
                            if (member.memberSince > 0) 'since ${member.memberSince}',
                          ].join(' · '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: former ? OrgColors.warning : OrgColors.muted, fontSize: 12),
                  ),
                ],
              ),
            ),
            if (higher.isNotEmpty) ...[
              TextPill(text: higher.first.unit.level.short, color: higher.first.unit.level.color),
              const SizedBox(width: 2),
            ],
            if (!former) _CallButton(member: member),
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------- Meetings

class _MeetingsTab extends StatelessWidget {
  const _MeetingsTab({required this.unit});

  final OrgUnit unit;

  Future<void> _schedule(BuildContext context) async {
    final meeting = await showScheduleMeetingSheet(context, unit);
    if (meeting != null && context.mounted) openMeeting(context, meeting.id);
  }

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final upcoming = repo.upcomingMeetings(unitId: unit.id);
    final held = repo.heldMeetings(unit.id);
    return ListView(
      padding: _tabPadding(context),
      children: [
        if (OrgSession.instance.runs(unit.id)) ...[
          FilledButton.icon(
            onPressed: () => _schedule(context),
            style: orgFilledButton,
            icon: const Icon(Icons.add_rounded),
            label: const Text('Schedule a meeting'),
          ),
          const SizedBox(height: 20),
        ],
        const OrgSectionTitle('Upcoming'),
        const SizedBox(height: 10),
        if (upcoming.isEmpty)
          const EmptyHint(icon: Icons.event_busy_rounded, message: 'No meetings scheduled.')
        else
          for (final m in upcoming)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: MeetingTile(meeting: m),
            ),
        const SizedBox(height: 10),
        const OrgSectionTitle('Held'),
        const SizedBox(height: 10),
        if (held.isEmpty)
          const EmptyHint(icon: Icons.history_rounded, message: 'No meetings held yet.')
        else
          for (final m in held)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: MeetingTile(meeting: m),
            ),
      ],
    );
  }
}

// ---------------------------------------------------------------------- Polls

/// The committee's polls: committee-only questions and polls for everyone
/// below. The secretary starts one here.
class _PollsTab extends StatefulWidget {
  const _PollsTab({required this.unit});

  final OrgUnit unit;

  @override
  State<_PollsTab> createState() => _PollsTabState();
}

class _PollsTabState extends State<_PollsTab> {
  final _polls = Polls.instance;

  @override
  void initState() {
    super.initState();
    _polls.load();
  }

  @override
  Widget build(BuildContext context) {
    final unit = widget.unit;
    final runs = OrgSession.instance.runs(unit.id);
    return ListenableBuilder(
      listenable: _polls,
      builder: (context, _) {
        final list = _polls.ofUnit(unit.id);
        final open = list.where((p) => p.isOpen).toList();
        final closed = list.where((p) => !p.isOpen).toList();
        return RefreshIndicator(
          color: OrgColors.brandRed,
          onRefresh: _polls.load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: _tabPadding(context),
            children: [
              if (runs) ...[
                FilledButton.icon(
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => NewPollForm(unitId: unit.id, committee: unit.level != OrgLevel.branch),
                  )),
                  style: orgFilledButton,
                  icon: const Icon(Icons.how_to_vote_rounded),
                  label: const Text('Ask the committee'),
                ),
                const SizedBox(height: 6),
                const Text(
                  'A quick vote among committee members, or among all members below.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: OrgColors.muted, fontSize: 12.5),
                ),
                const SizedBox(height: 20),
              ],
              if (!_polls.loaded && _polls.loading)
                const SkeletonList(count: 2)
              else if (list.isEmpty)
                const EmptyHint(icon: Icons.poll_outlined, message: 'No polls in this committee yet.')
              else ...[
                if (open.isNotEmpty) ...[
                  OrgSectionTitle(trAs('Open', 'poll')),
                  const SizedBox(height: 10),
                  for (final p in open)
                    Padding(padding: const EdgeInsets.only(bottom: 12), child: PollCard(poll: p)),
                ],
                if (closed.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  const OrgSectionTitle('Closed'),
                  const SizedBox(height: 10),
                  for (final p in closed)
                    Padding(padding: const EdgeInsets.only(bottom: 12), child: PollCard(poll: p)),
                ],
              ],
            ],
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------- Tasks

enum _TaskFilter { all, open, overdue, done }

class _TasksTab extends StatefulWidget {
  const _TasksTab({required this.unit});

  final OrgUnit unit;

  @override
  State<_TasksTab> createState() => _TasksTabState();
}

class _TasksTabState extends State<_TasksTab> {
  _TaskFilter _filter = _TaskFilter.all;

  static List<ActionItem> _apply(List<ActionItem> all, _TaskFilter f) => switch (f) {
        _TaskFilter.all => all,
        _TaskFilter.open => all.where((a) => !a.isDone).toList(),
        _TaskFilter.overdue => all.where((a) => a.isOverdue).toList(),
        _TaskFilter.done => all.where((a) => a.isDone).toList(),
      };

  static String _label(_TaskFilter f) => switch (f) {
        _TaskFilter.all => 'All',
        _TaskFilter.open => trAs('Open', 'tasks'),
        _TaskFilter.overdue => 'Overdue',
        _TaskFilter.done => trAs('Done', 'list'),
      };

  Future<void> _add() async {
    final action = await showAddActionSheet(context, widget.unit);
    if (action != null && mounted) showOrgSnack(context, 'Task added.');
  }

  @override
  Widget build(BuildContext context) {
    final all = OrgRepository.instance.actionsOf(widget.unit.id);
    final shown = _apply(all, _filter);
    return ListView(
      padding: _tabPadding(context),
      children: [
        Row(
          children: [
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final f in _TaskFilter.values)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text('${_label(f)} ${_apply(all, f).length}'),
                          selected: _filter == f,
                          showCheckmark: false,
                          onSelected: (_) => setState(() => _filter = f),
                          backgroundColor: Colors.white,
                          selectedColor: OrgColors.brandRed.withValues(alpha: 0.12),
                          side: BorderSide(
                            color: _filter == f ? OrgColors.brandRed : OrgColors.line,
                          ),
                          labelStyle: TextStyle(
                            color: _filter == f ? OrgColors.brandRed : OrgColors.text,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (OrgSession.instance.runs(widget.unit.id)) const SizedBox(width: 6),
            if (OrgSession.instance.runs(widget.unit.id))
            IconButton.filled(
              tooltip: tr('Add task'),
              onPressed: _add,
              style: IconButton.styleFrom(
                backgroundColor: OrgColors.brandRed,
                foregroundColor: Colors.white,
              ),
              icon: const Icon(Icons.add_rounded),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (shown.isEmpty)
          const EmptyHint(icon: Icons.task_alt_rounded, message: 'Nothing in this list.')
        else
          for (final a in shown)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: ActionTile(action: a),
            ),
        const SizedBox(height: 4),
        const Text(
          'Tap the circle on a task to move it to the next status.',
          textAlign: TextAlign.center,
          style: TextStyle(color: OrgColors.muted, fontSize: 11.5),
        ),
      ],
    );
  }
}

// ------------------------------------------------------------------ Circulars

class _CircularsTab extends StatelessWidget {
  const _CircularsTab({required this.unit});

  final OrgUnit unit;

  // Only the State office issues circulars; they go to every committee
  // secretary at the levels it picks.
  Future<void> _issue(BuildContext context) => openCircularCompose(context);

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final received = repo.circularsTo(unit.id);
    final sent = repo.circularsFrom(unit.id);
    final canIssue = repo.childrenOf(unit.id).isNotEmpty;
    final isMine = unit.parentId == null && repo.isStateOffice(OrgSession.instance.memberId);
    return ListView(
      padding: _tabPadding(context),
      children: [
        if (canIssue && isMine) ...[
          FilledButton.icon(
            onPressed: () => _issue(context),
            style: orgFilledButton,
            icon: const Icon(Icons.edit_note_rounded),
            label: const Text('Write a circular'),
          ),
          const SizedBox(height: 20),
        ],
        if (unit.parentId != null) ...[
          const OrgSectionTitle('Received'),
          const SizedBox(height: 10),
          if (received.isEmpty)
            const EmptyHint(icon: Icons.inbox_rounded, message: 'No circulars received.')
          else
            for (final c in received)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: CircularTile(circular: c, viewingUnitId: unit.id),
              ),
          const SizedBox(height: 10),
        ],
        if (canIssue) ...[
          const OrgSectionTitle('Sent'),
          const SizedBox(height: 10),
          if (sent.isEmpty)
            const EmptyHint(icon: Icons.outbox_rounded, message: 'No circulars sent yet.')
          else
            for (final c in sent)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: CircularTile(circular: c, viewingUnitId: unit.id),
              ),
        ],
      ],
    );
  }
}
