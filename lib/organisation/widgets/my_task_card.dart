import 'package:flutter/material.dart' hide Text;

import '../../l10n/l10n.dart';
import '../data/org_models.dart';
import '../data/org_repository.dart';
import '../org_ui.dart';
import '../utils/org_format.dart';
import 'task_sheet.dart';
import 'top_toast.dart';

/// Icon for each kind of party work.
IconData taskKindIcon(TaskKind k) => switch (k) {
      TaskKind.voterUpdate => Icons.how_to_vote_outlined,
      TaskKind.houseVisit => Icons.home_work_outlined,
      TaskKind.posters => Icons.campaign_outlined,
      TaskKind.fund => Icons.currency_rupee_rounded,
      TaskKind.other => Icons.task_alt_rounded,
    };

/// "Jaseena · Branch Secretary": who gave a task, with their seat in the
/// committee the task belongs to. Null when the giver is not known.
String? taskGiverLine(ActionItem a) {
  final repo = OrgRepository.instance;
  final id = a.givenBy;
  if (id == null || !repo.hasMember(id)) return null;
  final unit = repo.unit(a.unitId);
  final seat = unit.seats.where((s) => s.memberId == id).firstOrNull;
  final name = repo.member(id).name;
  if (seat == null) return name;
  final role = seat.role == CommitteeRole.secretary && unit.level != OrgLevel.branch
      ? 'Secretary, ${unit.name}'
      : seat.role.labelAt(unit.level);
  return '$name · ${tr(role)}';
}

/// One of the signed-in member's own tasks, laid out like the concept
/// note's "My tasks": what, by when, who gave it and why, and three
/// buttons to say how it is going.
class MyTaskCard extends StatelessWidget {
  const MyTaskCard({super.key, required this.action});

  final ActionItem action;

  void _set(BuildContext context, ActionStatus st) {
    if (st == action.status) return;
    OrgRepository.instance.setActionStatus(action.id, st);
    if (st == ActionStatus.done) {
      showOrgSnack(context, 'Marked done. Whoever gave it will be told.', kind: ToastKind.success);
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final a = action;
    final unit = repo.unit(a.unitId);
    final giver = taskGiverLine(a);
    final together = a.groupId == null
        ? const <ActionItem>[]
        : repo.actionsAll.where((x) => x.groupId == a.groupId && x.id != a.id).toList();
    final origin = a.meetingId == null || !repo.hasMeeting(a.meetingId!) ? null : repo.meeting(a.meetingId!);
    final accent = a.isDone ? OrgColors.success : (a.isOverdue ? OrgColors.brandRed : OrgColors.deepRed);

    return OrgCard(
      onTap: () => showTaskSheet(context, a.id),
      padding: EdgeInsets.zero,
      borderColor: a.isOverdue ? OrgColors.brandRed.withValues(alpha: 0.45) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.09),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(taskKindIcon(a.kind), color: accent, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        a.kind == TaskKind.other ? unit.name : '${tr(a.kind.label)} · ${unit.name}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: unit.level.color, fontSize: 11.5, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        a.title,
                        style: TextStyle(
                          color: a.isDone ? OrgColors.muted : OrgColors.text,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          height: 1.25,
                          decoration: a.isDone ? TextDecoration.lineThrough : null,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                DuePill(action: a),
              ],
            ),
          ),
          if (a.details.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(68, 6, 14, 0),
              child: Text(
                a.details,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: OrgColors.muted, fontSize: 13, height: 1.35),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(68, 8, 14, 0),
            child: Wrap(
              spacing: 12,
              runSpacing: 5,
              children: [
                if (giver != null) MetaText(icon: Icons.person_pin_outlined, text: 'Given by $giver'),
                if (together.isNotEmpty)
                  MetaText(
                    icon: Icons.group_outlined,
                    text: 'With ${together.map((x) => repo.member(x.assigneeId).name).join(', ')}',
                  ),
                if (origin != null)
                  MetaText(
                    icon: Icons.gavel_rounded,
                    text: 'From the ${formatDayMonth(origin.startsAt)} meeting',
                    color: OrgColors.deepRed,
                  ),
              ],
            ),
          ),
          if (a.progressNote.isNotEmpty)
            Container(
              margin: const EdgeInsets.fromLTRB(68, 10, 14, 0),
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
              decoration: BoxDecoration(
                color: OrgColors.info.withValues(alpha: 0.07),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.trending_up_rounded, size: 16, color: OrgColors.info),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      a.progressNote,
                      style: const TextStyle(color: OrgColors.text, fontSize: 12.5, height: 1.35),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          const Divider(height: 1, color: OrgColors.line),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 4),
            child: StatusSwitch(value: a.status, onChanged: (st) => _set(context, st)),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => showTaskSheet(context, a.id),
              style: TextButton.styleFrom(
                foregroundColor: OrgColors.deepRed,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                visualDensity: VisualDensity.compact,
              ),
              icon: const Icon(Icons.edit_note_rounded, size: 19),
              label: Text(a.progressNote.isEmpty ? 'Add a progress note' : 'Update progress'),
            ),
          ),
          const SizedBox(height: 4),
        ],
      ),
    );
  }
}

/// Not started · In progress · Done, side by side; the current one filled.
class StatusSwitch extends StatelessWidget {
  const StatusSwitch({super.key, required this.value, required this.onChanged});

  final ActionStatus value;
  final ValueChanged<ActionStatus> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: OrgColors.fill,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: OrgColors.line),
      ),
      child: Row(
        children: [
          for (final st in ActionStatus.values)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(st),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOut,
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  decoration: BoxDecoration(
                    color: st == value ? st.color : Colors.transparent,
                    borderRadius: BorderRadius.circular(11),
                    boxShadow: st == value
                        ? [BoxShadow(color: st.color.withValues(alpha: 0.3), blurRadius: 8, offset: const Offset(0, 3))]
                        : null,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(st.icon, size: 15, color: st == value ? Colors.white : OrgColors.muted),
                      const SizedBox(width: 5),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            st.label,
                            maxLines: 1,
                            style: TextStyle(
                              color: st == value ? Colors.white : OrgColors.muted,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// "Due 15 Dec", "Due today", "Overdue · 10 Dec" or "Done".
class DuePill extends StatelessWidget {
  const DuePill({super.key, required this.action});

  final ActionItem action;

  @override
  Widget build(BuildContext context) {
    final days = daysFromToday(action.due);
    final (text, color) = action.isDone
        ? ('Done', OrgColors.success)
        : days < 0
            ? ('Overdue · ${formatDayMonth(action.due)}', OrgColors.brandRed)
            : days == 0
                ? ('Due today', OrgColors.warning)
                : days == 1
                    ? ('Due tomorrow', OrgColors.warning)
                    : ('Due ${formatDayMonth(action.due)}', OrgColors.muted);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        text,
        style: TextStyle(color: color, fontSize: 11.5, fontWeight: FontWeight.w600),
      ),
    );
  }
}
