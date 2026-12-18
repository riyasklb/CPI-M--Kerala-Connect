import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../data/org_models.dart';
import '../data/org_repository.dart';
import '../data/org_session.dart';
import '../org_forms.dart';
import '../org_tiles.dart';
import '../org_ui.dart';
import '../widgets/org_visuals.dart';
import '../widgets/my_task_card.dart';
import '../widgets/page_header.dart';
import '../widgets/responsibilities_panel.dart';
import '../../home/page_bar.dart';
import '../../home/party_style.dart';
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
    final bottom = MediaQuery.paddingOf(context).bottom;
    return ListenableBuilder(
        listenable: Listenable.merge([repo, session, AppLanguage.instance]),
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
          final units = repo.subtreeOf(unit.id).length;

          return Scaffold(
            backgroundColor: Pal.page,
            appBar: palAppBar(
              'Tasks',
              subtitle: units > 1 ? '${tr(unit.name)} ${tr('and below')}' : tr(unit.name),
            ),
            floatingActionButton: !session.isSecretary
                ? null
                : FloatingActionButton.extended(
                    heroTag: 'new-task',
                    onPressed: _add,
                    backgroundColor: Pal.red,
                    foregroundColor: Colors.white,
                    elevation: 4,
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('New task', style: TextStyle(fontWeight: FontWeight.w600)),
                  ),
            body: ListView(
              key: ValueKey('${unit.id}-$tab'),
              padding: EdgeInsets.fromLTRB(16, 4, 16, 110 + bottom),
              children: [
                _Progress(
                  done: done.length,
                  total: total,
                  overdue: overdue.length,
                  units: units,
                  place: scopeName(unit),
                  onOverdue: () => setState(() => _tab = 2),
                ),
                const SizedBox(height: 10),
                LineTabs(
                  labels: const ['Mine', 'Committee', 'Overdue', 'Done'],
                  counts: [mine.length, committee.length, overdue.length, done.length],
                  index: tab,
                  alert: const {2},
                  onTap: (i) => setState(() => _tab = i),
                ),
                const SizedBox(height: 16),
                if (tab == 0 && session.memberId != null)
                  MyResponsibilities(memberId: session.memberId!),
                if (tab == 1) CommitteeResponsibilities(unitId: unit.id),
                if (tab <= 1 && shown.isNotEmpty) ...[
                  OrgSectionTitle(tab == 0 ? 'My tasks' : 'Open tasks'),
                  const SizedBox(height: 8),
                ],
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
                        child: tab == 0
                            ? MyTaskCard(action: shown[i])
                            : ActionTile(action: shown[i], showCommittee: true),
                      ),
                    ),
                const SizedBox(height: 4),
                Text(
                  tab == 0
                      ? 'Set how each task is going. Whoever gave it sees your progress.'
                      : 'Tap a task to see it, update it or add a note.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Pal.muted, fontSize: 11.5),
                ),
              ],
            ),
          );
        },
    );
  }
}

/// How far the tasks have got: a ring, "x of y done", and the overdue ones.
class _Progress extends StatelessWidget {
  const _Progress({
    required this.done,
    required this.total,
    required this.overdue,
    required this.units,
    required this.place,
    required this.onOverdue,
  });

  final int done;
  final int total;
  final int overdue;
  final int units;
  final String place;
  final VoidCallback onOverdue;

  @override
  Widget build(BuildContext context) {
    final pct = total == 0 ? 0 : (done / total * 100).round();
    return PaperCard(
      padding: EdgeInsets.zero,
      child: Stack(
        children: [
          Positioned(
            right: 4,
            bottom: 0,
            width: 96,
            child: Opacity(opacity: 0.28, child: Image.asset('assets/images/home/tile_tasks.webp')),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
            child: Row(
              children: [
                HealthRing(score: pct, size: 66, stroke: 7, label: 'done'),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('$done of $total tasks completed',
                          style: Pal.serif(size: 17, weight: FontWeight.w600, height: 1.25)),
                      const SizedBox(height: 3),
                      Text(
                        units > 1 ? 'Across $units units in $place' : place,
                        style: const TextStyle(color: Pal.muted, fontSize: 12.5),
                      ),
                      if (overdue > 0) ...[
                        const SizedBox(height: 8),
                        InkWell(
                          onTap: onOverdue,
                          borderRadius: BorderRadius.circular(14),
                          child: Container(
                            padding: const EdgeInsets.fromLTRB(8, 4, 10, 4),
                            decoration: BoxDecoration(
                              color: Pal.redSoft,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.schedule_rounded, size: 14, color: Pal.red),
                                const SizedBox(width: 5),
                                Flexible(
                                  child: Text('$overdue overdue',
                                      style: const TextStyle(color: Pal.red, fontSize: 12.5, fontWeight: FontWeight.w600)),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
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
