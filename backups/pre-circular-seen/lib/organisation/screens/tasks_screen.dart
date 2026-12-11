import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../data/org_models.dart';
import '../data/org_repository.dart';
import '../data/org_session.dart';
import '../org_forms.dart';
import '../org_routes.dart';
import '../org_tiles.dart';
import '../org_ui.dart';
import '../widgets/org_visuals.dart';
import '../widgets/page_header.dart';
import 'committee_detail_screen.dart';
import '../../l10n/l10n.dart';

/// Tasks tab: what is assigned to the signed-in secretary, their committee's
/// open tasks, everything overdue below them, and what has been done.
class OrgTasksScreen extends StatefulWidget {
  const OrgTasksScreen({super.key});

  @override
  State<OrgTasksScreen> createState() => _OrgTasksScreenState();
}

class _OrgTasksScreenState extends State<OrgTasksScreen> {
  /// Null until the user picks a view: then the first non-empty one shows.
  int? _tab;

  Future<void> _add() async {
    final action = await showAddActionSheet(context, OrgSession.instance.unit);
    if (action != null && mounted) showOrgSnack(context, 'Task added.');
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
          final unit = session.unit;
          final all = repo.actionsWithin(unit.id);
          final mine = repo.actionsAssignedTo(session.me.id);
          final committee = repo.actionsOf(unit.id).where((a) => !a.isDone).toList();
          final overdue = all.where((a) => a.isOverdue).toList();
          final done = all.where((a) => a.isDone).toList();
          final lists = <List<ActionItem>>[mine, committee, overdue, done];
          final firstWithItems = lists.indexWhere((l) => l.isNotEmpty);
          final tab = _tab ?? (firstWithItems < 0 ? 0 : firstWithItems);
          final shown = lists[tab];
          final total = all.length;
          final completion = total == 0 ? 0 : (done.length / total * 100).round();

          return ListView(
            key: ValueKey('${unit.id}-$tab'),
            padding: const EdgeInsets.only(bottom: 130),
            children: [
              OrgPageHeader(
                title: 'Tasks',
                subtitle:
                    '${total - done.length} open · ${overdue.length} overdue · ${scopeName(unit)}',
                icon: Icons.task_alt_rounded,
                bottom: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
                  ),
                  child: Row(
                    children: [
                      HealthRing(
                        score: completion,
                        size: 74,
                        stroke: 8,
                        onDark: true,
                        label: 'done',
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${done.length} of $total tasks completed',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 15.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Across ${repo.subtreeOf(unit.id).length} units in ${scopeName(unit)}',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.8),
                                fontSize: 12.5,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                _HeaderCount(value: mine.length, label: 'Mine'),
                                _HeaderCount(value: committee.length, label: 'Committee'),
                                _HeaderCount(value: overdue.length, label: 'Overdue'),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    PillToggle(
                      labels: [
                        'Mine ${mine.length}',
                        'Committee ${committee.length}',
                        'Overdue ${overdue.length}',
                        'Done ${done.length}',
                      ],
                      index: tab,
                      onChanged: (i) => setState(() => _tab = i),
                    ),
                    if (session.isSecretary) ...[
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: _add,
                      style: orgFilledButton,
                      icon: const Icon(Icons.add_rounded),
                      label: Text(
                        unit.level == OrgLevel.branch
                            ? 'Add a task for your branch'
                            : 'Add a task for your committee',
                      ),
                    ),
                    ],
                    const SizedBox(height: 14),
                    if (shown.isEmpty)
                      EmptyHint(
                        icon: Icons.task_alt_rounded,
                        message: switch (tab) {
                          0 => 'Nothing assigned to you right now.',
                          1 => 'Your committee has no open tasks.',
                          2 => 'Nothing overdue. Well done.',
                          _ => 'No completed tasks yet.',
                        },
                      )
                    else
                      for (var i = 0; i < shown.length; i++)
                        FadeSlideIn(
                          index: i,
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: ActionTile(
                              action: shown[i],
                              showCommittee: true,
                              // Decisions open their meeting; other tasks
                              // open the committee's task list.
                              onTap: shown[i].meetingId != null
                                  ? () => openMeeting(context, shown[i].meetingId!)
                                  : session.canSee(shown[i].unitId)
                                      ? () => openCommittee(context, shown[i].unitId,
                                          tab: CommitteeTab.tasks)
                                      : null,
                            ),
                          ),
                        ),
                    const SizedBox(height: 4),
                    Text(
                      session.isSecretary
                          ? 'Tap the circle on a task to move it to the next status.'
                          : 'Tap the circle on your own task to update it.',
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

class _HeaderCount extends StatelessWidget {
  const _HeaderCount({required this.value, required this.label});

  final int value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AnimatedCount(
            value: value,
            style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800),
          ),
          Text(
            label,
            style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 11),
          ),
        ],
      ),
    );
  }
}
