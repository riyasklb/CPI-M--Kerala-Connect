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
import '../widgets/member_sheet.dart';
import '../widgets/org_visuals.dart';
import '../../l10n/l10n.dart';
import '../../app_features.dart';

enum CommitteeTab { structure, members, meetings, tasks, circulars }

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
      CommitteeTab.meetings,
      CommitteeTab.tasks,
      if (AppFeatures.circulars) CommitteeTab.circulars,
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
                  labelColor: OrgColors.brandRed,
                  unselectedLabelColor: OrgColors.muted,
                  indicator: BoxDecoration(
                    color: OrgColors.brandRed.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  indicatorSize: TabBarIndicatorSize.tab,
                  splashBorderRadius: BorderRadius.circular(20),
                  padding: const EdgeInsets.fromLTRB(10, 10, 10, 2),
                  labelPadding: const EdgeInsets.symmetric(horizontal: 16),
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  dividerColor: Colors.transparent,
                  labelStyle: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                  unselectedLabelStyle:
                      const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                  tabs: [for (final t in tabs) Tab(text: _label(t))],
                ),
                Expanded(
                  child: TabBarView(
                    children: [
                      for (final t in tabs)
                        switch (t) {
                          CommitteeTab.structure => _StructureTab(unit: unit),
                          CommitteeTab.members => _MembersTab(unit: unit),
                          CommitteeTab.meetings => _MeetingsTab(unit: unit),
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

  static String _crumb(OrgUnit u) => u.level == OrgLevel.state ? 'Kerala' : u.place;

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final path = repo.pathTo(unit.id);
    final ancestors = path.sublist(0, path.length - 1);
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
                              _crumb(ancestors[i]),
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
                            fontWeight: FontWeight.w800,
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
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          height: 1.15,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    HealthRing(
                      score: repo.subtreeHealth(unit.id).score,
                      size: 62,
                      stroke: 6,
                      onDark: true,
                      showLabel: false,
                    ),
                  ],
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
                          InitialsAvatar(member: secretary, size: 34, onDark: true),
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
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w700,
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
                Row(
                  children: [
                    _HeaderStat(
                      value: '${unit.seats.length}',
                      label: isBranch ? 'Members' : 'In committee',
                    ),
                    const SizedBox(width: 8),
                    _HeaderStat(
                      value: formatIndian(repo.membershipOf(unit.id)),
                      label: 'Members',
                    ),
                    const SizedBox(width: 8),
                    _HeaderStat(
                      value: rate == null ? '–' : '${(rate * 100).round()}%',
                      label: 'Decisions',
                    ),
                    const SizedBox(width: 8),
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

class _HeaderStat extends StatelessWidget {
  const _HeaderStat({required this.value, required this.label});

  final String value;
  final String label;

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
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 10.5),
            ),
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ Structure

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
    final isBranch = unit.level == OrgLevel.branch;
    final groups = <(String, CommitteeRole)>[
      (isBranch ? 'Branch secretary' : 'Secretary', CommitteeRole.secretary),
      ('Secretariat', CommitteeRole.secretariat),
      (isBranch ? 'Branch members' : 'Committee members', CommitteeRole.member),
    ];
    final children = <Widget>[
      Text(
        '${unit.seats.length} ${isBranch ? 'members in this branch' : 'members on this committee'}',
        style: const TextStyle(color: OrgColors.muted, fontSize: 13),
      ),
    ];
    for (final (title, role) in groups) {
      final seats = unit.seats.where((s) => s.role == role).toList();
      if (seats.isEmpty) continue;
      children
        ..add(Padding(
          padding: const EdgeInsets.only(top: 16, bottom: 8),
          child: Text(
            tr(title).toUpperCase(),
            style: const TextStyle(
              color: OrgColors.muted,
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
            ),
          ),
        ))
        ..addAll(seats.map((s) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _MemberTile(memberId: s.memberId, unit: unit),
            )));
    }
    return ListView(padding: _tabPadding(context), children: children);
  }
}

class _MemberTile extends StatelessWidget {
  const _MemberTile({required this.memberId, required this.unit});

  final String memberId;
  final OrgUnit unit;

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final member = repo.member(memberId);
    final others = repo.seatsOf(memberId).where((s) => s.unit.id != unit.id).toList();
    return OrgCard(
      onTap: () => showMemberSheet(context, memberId, currentUnitId: unit.id),
      padding: const EdgeInsets.all(12),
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
                  style: const TextStyle(
                    color: OrgColors.text,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${member.occupation} · since ${member.memberSince}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: OrgColors.muted, fontSize: 12),
                ),
              ],
            ),
          ),
          if (others.isNotEmpty)
            TextPill(
              text: 'Also ${others.first.unit.level.short}',
              color: others.first.unit.level.color,
            ),
        ],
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
    if (meeting != null && context.mounted) {
      showOrgSnack(context, 'Meeting scheduled for ${formatDate(meeting.startsAt)}.');
    }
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
        _TaskFilter.open => 'Open',
        _TaskFilter.overdue => 'Overdue',
        _TaskFilter.done => 'Done',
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

  Future<void> _issue(BuildContext context) async {
    final circular = await showIssueCircularSheet(context, unit);
    if (circular != null && context.mounted) {
      final noun = unit.level.below!.plural.toLowerCase();
      showOrgSnack(context, 'Circular sent to ${circular.targetIds.length} $noun.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final received = repo.circularsTo(unit.id);
    final sent = repo.circularsFrom(unit.id);
    final canIssue = repo.childrenOf(unit.id).isNotEmpty;
    final isMine = OrgSession.instance.runs(unit.id);
    final pending = repo.pendingCircularsFor(unit.id);
    return ListView(
      padding: _tabPadding(context),
      children: [
        if (canIssue && isMine) ...[
          FilledButton.icon(
            onPressed: () => _issue(context),
            style: orgFilledButton,
            icon: const Icon(Icons.campaign_rounded),
            label: const Text('Issue a circular'),
          ),
          const SizedBox(height: 20),
        ],
        if (unit.parentId != null) ...[
          OrgSectionTitle(
            'Received',
            trailing: pending > 0
                ? TextPill(text: '$pending awaiting reply', color: OrgColors.warning)
                : null,
          ),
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
