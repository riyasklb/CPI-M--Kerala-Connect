import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../data/org_api.dart' show MeetingOverview;
import '../data/org_models.dart';
import '../data/org_repository.dart';
import '../data/org_session.dart';
import '../org_forms.dart';
import '../org_tiles.dart';
import '../org_ui.dart';
import '../utils/org_format.dart';
import 'record_minutes_screen.dart';
import '../widgets/meeting_attendance.dart';
import '../widgets/move_meeting.dart';
import '../widgets/meeting_report_card.dart';
import '../widgets/report_kit.dart';
import '../../l10n/l10n.dart';

/// A single meeting: agenda, minutes, and the decisions taken with how far
/// each has been carried out.
class MeetingDetailScreen extends StatelessWidget {
  const MeetingDetailScreen({super.key, required this.meetingId});

  final String meetingId;

  Future<void> _recordMinutes(BuildContext context) async {
    final saved = await Navigator.of(context).push<int>(
      MaterialPageRoute(builder: (_) => RecordMinutesScreen(meetingId: meetingId)),
    );
    if (saved == null || !context.mounted) return;
    showOrgSnack(
      context,
      saved == 0
          ? 'Minutes saved.'
          : 'Minutes saved. $saved ${saved == 1 ? 'decision was' : 'decisions were'} '
              'sent to members as tasks.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: OrgColors.background,
        body: StatusBarScrim(
          child: ListenableBuilder(
            listenable: repo,
            builder: (context, _) {
              final meeting = repo.meeting(meetingId);
              final unit = repo.unit(meeting.unitId);
              final decisions = repo.actionsFromMeeting(meeting.id);
              final progress = repo.decisionProgress(meeting.id);
              final general = decisions.where((a) => a.agendaIndex == null).toList();
              final hasPassed = daysFromToday(meeting.startsAt) <= 0;
              // Only the secretary of this meeting's own committee.
              final isSecretary = OrgSession.instance.runs(meeting.unitId);
              // Still to come, nothing recorded: it can be moved or cancelled.
              final canChange = isSecretary &&
                  !meeting.isHeld &&
                  !meeting.attendanceMarked &&
                  meeting.startsAt.isAfter(DateTime.now());
              return ListView(
                padding:
                    EdgeInsets.only(bottom: 32 + MediaQuery.paddingOf(context).bottom),
                children: [
                  _MeetingHeader(
                    meeting: meeting,
                    unit: unit,
                    onMove: canChange ? () => showMoveMeetingSheet(context, meeting) : null,
                    onCancel: canChange ? () => confirmCancelMeeting(context, meeting) : null,
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ListenableBuilder(
                          listenable: OverviewStore.instance,
                          builder: (context, _) => _FlowSteps(
                            meeting: meeting,
                            done: progress.done,
                            total: progress.total,
                            report: OverviewStore.instance.of(meeting.id),
                            hasParent: unit.parentId != null,
                          ),
                        ),
                        const SizedBox(height: 16),
                        if (meeting.isHeld) MeetingReportCard(key: ValueKey('rep-${meeting.id}'), meeting: meeting),
                        MeetingAttendancePanel(key: ValueKey('att-${meeting.id}'), meeting: meeting),
                        if (!meeting.isHeld) ...[
                          if (isSecretary)
                            _MinutesPrompt(
                              hasPassed: hasPassed,
                              onRecord: () => _recordMinutes(context),
                            )
                          else
                            const OrgCard(
                              child: Row(
                                children: [
                                  Icon(Icons.info_outline_rounded, color: OrgColors.info),
                                  SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      'The secretary records the minutes after the '
                                      'meeting. Decisions will appear here.',
                                      style: TextStyle(
                                        color: OrgColors.text,
                                        fontSize: 13.5,
                                        height: 1.35,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          const SizedBox(height: 22),
                        ],
                        const OrgSectionTitle('Agenda'),
                        const SizedBox(height: 10),
                        for (var i = 0; i < meeting.agenda.length; i++)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: _AgendaItemCard(
                              number: i + 1,
                              title: meeting.agenda[i],
                              note: meeting.noteFor(i),
                              decision: meeting.decisionFor(i),
                              decisions:
                                  decisions.where((a) => a.agendaIndex == i).toList(),
                            ),
                          ),
                        if (meeting.isHeld) ...[
                          if (meeting.minutes.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            const OrgSectionTitle('Summary'),
                            const SizedBox(height: 10),
                            OrgCard(
                              child: Text(
                                meeting.minutes,
                                style: const TextStyle(
                                  color: OrgColors.text,
                                  fontSize: 14,
                                  height: 1.45,
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(height: 22),
                          OrgSectionTitle(
                            'Decisions & follow-up',
                            trailing: !isSecretary ? null : TextButton.icon(
                              onPressed: () =>
                                  showAddActionSheet(context, unit, meetingId: meeting.id),
                              style:
                                  TextButton.styleFrom(foregroundColor: OrgColors.brandRed),
                              icon: const Icon(Icons.add_rounded, size: 18),
                              label: const Text('Add'),
                            ),
                          ),
                          const SizedBox(height: 10),
                          if (decisions.isEmpty)
                            const EmptyHint(
                              icon: Icons.gavel_rounded,
                              message: 'No decisions recorded for this meeting.',
                            )
                          else ...[
                            OrgCard(
                              child: DecisionProgress(meetingId: meeting.id),
                            ),
                            const SizedBox(height: 10),
                            for (final a in general)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: ActionTile(action: a, showOrigin: false),
                              ),
                            if (general.length < decisions.length)
                              Text(
                                general.isEmpty
                                    ? 'Each decision is listed under its agenda item above.'
                                    : 'Other decisions are listed under their agenda items above.',
                                style: const TextStyle(color: OrgColors.muted, fontSize: 12),
                              ),
                          ],
                        ],
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _MeetingHeader extends StatelessWidget {
  const _MeetingHeader({required this.meeting, required this.unit, this.onMove, this.onCancel});

  final Meeting meeting;
  final OrgUnit unit;
  final VoidCallback? onMove;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final d = meeting.startsAt;
    final days = daysFromToday(d);
    final status = meeting.isHeld
        ? 'Minutes recorded'
        : days < 0
            ? 'Awaiting minutes'
            : 'Scheduled · ${relativeDay(d)}';
    return Container(
      decoration: const BoxDecoration(
        gradient: OrgColors.header,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(26)),
      ),
      padding: EdgeInsets.fromLTRB(4, top + 2, 16, 18),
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
              Expanded(
                child: Text(
                  unit.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.85),
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (onMove != null || onCancel != null)
                PopupMenuButton<String>(
                  tooltip: tr('Change or cancel'),
                  icon: const Icon(Icons.more_vert_rounded, color: Colors.white),
                  color: OrgColors.cardTop,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  onSelected: (v) => v == 'move' ? onMove?.call() : onCancel?.call(),
                  itemBuilder: (_) => [
                    if (onMove != null)
                      const PopupMenuItem(
                        value: 'move',
                        child: ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(Icons.edit_calendar_rounded, color: OrgColors.text),
                          title: Text('Change time or place'),
                        ),
                      ),
                    if (onCancel != null)
                      const PopupMenuItem(
                        value: 'cancel',
                        child: ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(Icons.event_busy_rounded, color: OrgColors.brandRed),
                          title: Text('Cancel meeting', style: TextStyle(color: OrgColors.brandRed)),
                        ),
                      ),
                  ],
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(left: 12, top: 2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
                  ),
                  child: Text(
                    status,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  meeting.title,
                  style: const TextStyle(
                    fontFamily: 'Fraunces',
                    fontFamilyFallback: ['NotoSerifMalayalam', 'NotoSansMalayalam'],
                    color: Colors.white,
                    fontSize: 26,
                    fontWeight: FontWeight.w700,
                    height: 1.15,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _HeaderChip(icon: Icons.event_rounded, text: formatDate(d)),
                    _HeaderChip(icon: Icons.schedule_rounded, text: formatTime(d)),
                    _HeaderChip(icon: Icons.place_outlined, text: meeting.venue),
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

class _HeaderChip extends StatelessWidget {
  const _HeaderChip({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: Colors.white),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              text,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Scheduled → Minutes → Decisions → Follow-up, ticked off as the meeting
/// moves along.
class _FlowSteps extends StatelessWidget {
  const _FlowSteps({
    required this.meeting,
    required this.done,
    required this.total,
    required this.report,
    required this.hasParent,
  });

  final Meeting meeting;
  final int done;
  final int total;
  final MeetingOverview? report;
  final bool hasParent;

  @override
  Widget build(BuildContext context) {
    final held = meeting.isHeld;
    final steps = [
      (label: 'Scheduled', detail: formatDayMonth(meeting.startsAt), state: 2),
      (
        label: 'Minutes',
        detail: held ? '$total ${total == 1 ? 'decision' : 'decisions'}' : 'Pending',
        state: held ? 2 : 1,
      ),
      if (hasParent)
        (
          label: 'Report',
          detail: report != null ? report!.health.label : (held ? 'To write' : '–'),
          state: report != null ? 2 : (held ? 1 : 0),
        )
      else
        (
          label: 'Decisions',
          detail: held ? '$total taken' : '–',
          state: held ? (total > 0 ? 2 : 1) : 0,
        ),
      (
        label: 'Follow-up',
        detail: total == 0 ? '–' : '$done of $total done',
        state: total == 0 ? 0 : (done == total ? 2 : 1),
      ),
    ];
    return OrgCard(
      padding: const EdgeInsets.fromLTRB(8, 12, 8, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < steps.length; i++)
            Expanded(
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Container(
                          height: 2,
                          color: i == 0
                              ? Colors.transparent
                              : steps[i].state > 0
                                  ? OrgColors.success
                                  : OrgColors.line,
                        ),
                      ),
                      _StepDot(state: steps[i].state),
                      Expanded(
                        child: Container(
                          height: 2,
                          color: i == steps.length - 1
                              ? Colors.transparent
                              : steps[i + 1].state > 0
                                  ? OrgColors.success
                                  : OrgColors.line,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    steps[i].label,
                    style: const TextStyle(
                      color: OrgColors.text,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    steps[i].detail,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: OrgColors.muted, fontSize: 11),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _StepDot extends StatelessWidget {
  const _StepDot({required this.state});

  /// 0 = not started, 1 = in progress, 2 = done.
  final int state;

  @override
  Widget build(BuildContext context) {
    final color = switch (state) {
      2 => OrgColors.success,
      1 => OrgColors.warning,
      _ => OrgColors.line,
    };
    return Container(
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: state == 2 ? color : Colors.white,
        border: Border.all(color: color, width: 2),
      ),
      child: state == 2
          ? const Icon(Icons.check_rounded, size: 14, color: Colors.white)
          : state == 1
              ? Center(
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: color),
                  ),
                )
              : null,
    );
  }
}

class _MinutesPrompt extends StatelessWidget {
  const _MinutesPrompt({required this.hasPassed, required this.onRecord});

  final bool hasPassed;
  final VoidCallback onRecord;

  @override
  Widget build(BuildContext context) {
    return OrgCard(
      borderColor: hasPassed ? OrgColors.warning.withValues(alpha: 0.6) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                hasPassed ? Icons.edit_note_rounded : Icons.event_available_rounded,
                color: hasPassed ? OrgColors.warning : OrgColors.info,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  hasPassed
                      ? 'Record what was discussed and the decisions taken. '
                          'Each decision goes to the member responsible as a task.'
                      : 'After the meeting, record the minutes here. Decisions '
                          'become tasks for the members responsible.',
                  style: const TextStyle(color: OrgColors.text, fontSize: 13.5, height: 1.35),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (hasPassed)
            FilledButton.icon(
              onPressed: onRecord,
              style: orgFilledButton,
              icon: const Icon(Icons.edit_note_rounded),
              label: const Text('Record minutes & decisions'),
            )
          else
            OutlinedButton.icon(
              onPressed: onRecord,
              style: orgOutlinedButton,
              icon: const Icon(Icons.edit_note_rounded),
              label: const Text('Record minutes'),
            ),
        ],
      ),
    );
  }
}

class _AgendaItemCard extends StatelessWidget {
  const _AgendaItemCard({
    required this.number,
    required this.title,
    required this.note,
    this.decision = '',
    required this.decisions,
  });

  final int number;
  final String title;
  final String note;
  final String decision;
  final List<ActionItem> decisions;

  @override
  Widget build(BuildContext context) {
    return OrgCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AgendaNumber(number),
              const SizedBox(width: 10),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    title,
                    style: const TextStyle(
                      color: OrgColors.text,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      height: 1.35,
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (note.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 34, top: 6),
              child: Text(
                note,
                style: const TextStyle(color: OrgColors.muted, fontSize: 13, height: 1.4),
              ),
            ),
          if (decision.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(left: 34, top: 8),
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
              decoration: BoxDecoration(
                color: const Color(0xFFE8F5EC),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.gavel_rounded, size: 16, color: OrgColors.success),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      decision,
                      style: const TextStyle(color: OrgColors.text, fontSize: 13, height: 1.35, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
          for (final a in decisions)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: ActionTile(action: a, showOrigin: false),
            ),
        ],
      ),
    );
  }
}
