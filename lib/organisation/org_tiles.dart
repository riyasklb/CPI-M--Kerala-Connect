import 'package:flutter/material.dart' hide Text;

import 'data/org_models.dart';
import 'data/org_repository.dart';
import 'data/org_session.dart';
import 'org_routes.dart';
import 'org_ui.dart';
import 'utils/org_format.dart';
import '../l10n/l10n.dart';

/// "Ernakulam › Kochi" for a unit (skips the State Committee and the unit).
String? unitPathLabel(OrgUnit unit) {
  final path = OrgRepository.instance.pathTo(unit.id);
  if (path.length <= 2) return null;
  return path.sublist(1, path.length - 1).map((u) => u.place).join(' › ');
}

/// A committee or branch in a list: secretary, size, units below, next meeting.
class ChildUnitCard extends StatelessWidget {
  const ChildUnitCard({super.key, required this.unit, this.subtitle});

  final OrgUnit unit;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final secretary = repo.secretaryOf(unit.id);
    final kids = repo.childrenOf(unit.id);
    final below = unit.level.below;
    final next = repo
        .upcomingMeetings(unitId: unit.id)
        .where((m) => daysFromToday(m.startsAt) >= 0)
        .firstOrNull;
    return OrgCard(
      onTap: () => openCommittee(context, unit.id),
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: unit.level.color.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(unit.level.icon, color: unit.level.color, size: 21),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  unit.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: OrgColors.text,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: unit.level.color,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                if (secretary != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      'Secretary: ${secretary.name}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: OrgColors.muted, fontSize: 12),
                    ),
                  ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  children: [
                    MetaText(
                      icon: Icons.people_outline_rounded,
                      text: '${formatIndian(repo.membershipOf(unit.id))} members',
                    ),
                    if (below != null && kids.isNotEmpty)
                      MetaText(
                        icon: below.icon,
                        text: '${kids.length} '
                            '${(kids.length == 1 ? below.title : below.plural).toLowerCase()}',
                      ),
                    if (next != null)
                      MetaText(
                        icon: Icons.event_outlined,
                        text: 'Meets ${relativeDay(next.startsAt).toLowerCase()}',
                      ),
                  ],
                ),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
          ),
        ],
      ),
    );
  }
}

/// "2 of 3 decisions done" bar for a meeting whose minutes are recorded.
class DecisionProgress extends StatelessWidget {
  const DecisionProgress({super.key, required this.meetingId});

  final String meetingId;

  @override
  Widget build(BuildContext context) {
    final p = OrgRepository.instance.decisionProgress(meetingId);
    if (p.total == 0) {
      return const TextPill(text: 'Minutes recorded', color: OrgColors.success);
    }
    final allDone = p.done == p.total;
    return ProgressLine(
      value: p.done / p.total,
      label: p.total == 1
          ? (allDone ? 'Decision done' : 'Decision not done yet')
          : allDone
              ? 'All ${p.total} decisions done'
              : '${p.done} of ${p.total} decisions done',
      color: allDone ? OrgColors.success : OrgColors.info,
    );
  }
}

/// Meeting row with a date block, like the home screen's event card.
class MeetingTile extends StatelessWidget {
  const MeetingTile({super.key, required this.meeting, this.showCommittee = false});

  final Meeting meeting;
  final bool showCommittee;

  @override
  Widget build(BuildContext context) {
    final unit = OrgRepository.instance.unit(meeting.unitId);
    final d = meeting.startsAt;
    final days = daysFromToday(d);
    return OrgCard(
      onTap: () => openMeeting(context, meeting.id),
      padding: const EdgeInsets.fromLTRB(0, 12, 8, 12),
      child: Row(
        children: [
          SizedBox(
            width: 66,
            child: Column(
              children: [
                Text(
                  monthShort(d).toUpperCase(),
                  style: const TextStyle(
                    color: OrgColors.brandRed,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                  ),
                ),
                Text(
                  twoDigits(d.day),
                  style: const TextStyle(
                    color: OrgColors.brandRed,
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    height: 1.1,
                  ),
                ),
                Text(
                  weekdayShort(d),
                  style: const TextStyle(color: OrgColors.muted, fontSize: 11.5),
                ),
              ],
            ),
          ),
          Container(width: 1, height: 52, color: OrgColors.line),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (showCommittee)
                  Text(
                    unit.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: unit.level.color,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                Text(
                  meeting.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: OrgColors.text,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                MetaText(
                  icon: Icons.schedule_rounded,
                  text: '${formatTime(d)} · ${meeting.venue}',
                ),
                const SizedBox(height: 6),
                if (meeting.isHeld)
                  DecisionProgress(meetingId: meeting.id)
                else
                  TextPill(
                    text: days < 0 ? 'Awaiting minutes' : relativeDay(d),
                    color: days < 0 ? OrgColors.warning : OrgColors.info,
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

/// Task row. Tapping the circle moves it Open -> In progress -> Done.
class ActionTile extends StatelessWidget {
  const ActionTile({
    super.key,
    required this.action,
    this.showCommittee = false,
    this.showOrigin = true,
    this.onTap,
  });

  final ActionItem action;
  final bool showCommittee;

  /// Shows "Decided at the ... meeting" for tasks that came from a meeting.
  final bool showOrigin;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final unit = repo.unit(action.unitId);
    final assignee = repo.member(action.assigneeId);
    final overdue = action.isOverdue;
    final meetingId = showOrigin ? action.meetingId : null;
    // The committee's own secretary updates any of its tasks; everyone
    // else only the tasks assigned to them.
    final session = OrgSession.instance;
    final canUpdate = session.runs(action.unitId) || action.assigneeId == session.me.id;
    final origin = meetingId == null ? null : repo.meeting(meetingId);
    return OrgCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(4, 8, 12, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconButton(
            tooltip: tr(canUpdate
                ? 'Mark as ${action.status.next.label.toLowerCase()}'
                : action.status.label),
            // Someone who may not update it is told who can, rather than
            // the tap doing nothing.
            onPressed: canUpdate
                ? () => repo.advanceAction(action.id)
                : () => showOrgSnack(
                      context,
                      'Only {0} or the {1} secretary can update this task.'
                          .replaceFirst('{0}', assignee.name)
                          .replaceFirst('{1}', unit.name),
                    ),
            icon: Icon(
              action.status.icon,
              color: canUpdate
                  ? action.status.color
                  : action.status.color.withValues(alpha: 0.4),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (showCommittee)
                    Text(
                      unit.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: unit.level.color,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  Text(
                    action.title,
                    style: TextStyle(
                      color: action.isDone ? OrgColors.muted : OrgColors.text,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      decoration: action.isDone ? TextDecoration.lineThrough : null,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Wrap(
                    spacing: 12,
                    runSpacing: 4,
                    children: [
                      MetaText(icon: Icons.person_outline_rounded, text: assignee.name),
                      MetaText(
                        icon: Icons.event_outlined,
                        text: overdue
                            ? 'Overdue · due ${formatDayMonth(action.due)}'
                            : 'Due ${formatDayMonth(action.due)}',
                        color: overdue ? OrgColors.brandRed : null,
                      ),
                    ],
                  ),
                  if (origin != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: MetaText(
                        icon: Icons.gavel_rounded,
                        text: 'Decided at the ${formatDayMonth(origin.startsAt)} meeting',
                        color: OrgColors.deepRed,
                      ),
                    ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: TextPill(text: action.status.label, color: action.status.color),
          ),
        ],
      ),
    );
  }
}

/// Circular in a list: who sent it, deadline, and how many have replied
/// (or, when viewed by a recipient, that committee's own reply).
class CircularTile extends StatelessWidget {
  const CircularTile({super.key, required this.circular, this.viewingUnitId});

  final Circular circular;
  final String? viewingUnitId;

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final from = repo.unit(circular.fromUnitId);
    final total = circular.targetIds.length;
    final responded = circular.respondedCount;
    final viewer = viewingUnitId;
    final mine = viewer != null && circular.targetIds.contains(viewer)
        ? circular.responseOf(viewer)
        : null;
    final extraReach = repo.reachOf(circular.id) - total;
    final parentId = circular.forwardedFromId;
    return OrgCard(
      onTap: () => openCircular(context, circular.id, viewingUnitId: viewingUnitId),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.campaign_rounded, size: 16, color: from.level.color),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'From ${from.name}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: from.level.color,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (circular.isUrgent)
                const TextPill(text: 'Urgent', color: OrgColors.brandRed),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            circular.title,
            style: const TextStyle(
              color: OrgColors.text,
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (parentId != null)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: MetaText(
                icon: Icons.subdirectory_arrow_right_rounded,
                text:
                    'Passed on from ${repo.unit(repo.circular(parentId).fromUnitId).name}',
              ),
            ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            children: [
              MetaText(
                icon: Icons.schedule_rounded,
                text: 'Issued ${relativeDay(circular.issuedAt).toLowerCase()}',
              ),
              MetaText(
                icon: Icons.flag_outlined,
                text: 'Reply by ${formatDayMonth(circular.dueBy)}',
                color: circular.isOverdue ? OrgColors.brandRed : null,
              ),
              if (extraReach > 0)
                MetaText(
                  icon: Icons.account_tree_outlined,
                  text: 'Passed down to $extraReach more units',
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (mine != null)
            Row(
              children: [
                const Text(
                  'Your reply: ',
                  style: TextStyle(color: OrgColors.muted, fontSize: 12),
                ),
                TextPill(text: mine.status.label, color: mine.status.color),
              ],
            )
          else
            ProgressLine(
              value: total == 0 ? 0 : responded / total,
              label: '$responded of $total replied',
            ),
        ],
      ),
    );
  }
}
