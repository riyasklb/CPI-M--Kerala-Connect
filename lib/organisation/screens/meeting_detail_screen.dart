import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../../home/party_style.dart' show Pal;
import '../../l10n/l10n.dart';
import '../data/org_models.dart';
import '../data/org_repository.dart';
import '../data/org_session.dart';
import '../org_forms.dart';
import '../org_tiles.dart';
import '../org_ui.dart';
import '../utils/org_format.dart';
import '../widgets/meeting_attendance.dart';
import '../widgets/meeting_report_card.dart';
import '../widgets/move_meeting.dart';
import '../widgets/report_kit.dart';
import 'record_minutes_screen.dart';

/// One meeting. Before it: when and where, "will you come?" and the agenda.
/// After it: a short list of what the secretary still has to do, then what
/// was discussed. Decisions and tasks are optional; they show only when
/// there are any.
class MeetingDetailScreen extends StatefulWidget {
  const MeetingDetailScreen({super.key, required this.meetingId});

  final String meetingId;

  @override
  State<MeetingDetailScreen> createState() => _MeetingDetailScreenState();
}

class _MeetingDetailScreenState extends State<MeetingDetailScreen> {
  @override
  void initState() {
    super.initState();
    OverviewStore.instance.load(widget.meetingId);
  }

  Future<void> _writeMinutes() async {
    final tasks = await Navigator.of(context).push<int>(
      MaterialPageRoute(builder: (_) => RecordMinutesScreen(meetingId: widget.meetingId)),
    );
    if (tasks == null || !mounted) return;
    showOrgSnack(
      context,
      switch (tasks) {
        0 => 'Minutes saved.',
        1 => 'Minutes saved. 1 task was given.',
        _ => 'Minutes saved. $tasks tasks were given.',
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: ListenableBuilder(
        listenable: Listenable.merge([repo, OverviewStore.instance]),
        builder: (context, _) {
          final meeting = repo.meeting(widget.meetingId);
          final unit = repo.unit(meeting.unitId);
          final tasks = repo.actionsFromMeeting(meeting.id);
          // Only the secretary of this meeting's own committee.
          final isSecretary = OrgSession.instance.runs(meeting.unitId);
          final begun = meetingStarted(meeting) || daysFromToday(meeting.startsAt) <= 0;
          // Still to come, nothing recorded: it can be moved or cancelled.
          final canChange = isSecretary &&
              !meeting.isHeld &&
              !meeting.attendanceMarked &&
              meeting.startsAt.isAfter(DateTime.now());
          return Scaffold(
            backgroundColor: OrgColors.background,
            appBar: AppBar(
              backgroundColor: OrgColors.background,
              surfaceTintColor: Colors.transparent,
              title: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(meeting.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Pal.serif(size: 19, weight: FontWeight.w600)),
                  Text(
                    unit.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontFamily: Pal.sansFont,
                        fontFamilyFallback: Pal.sansFallback,
                        color: OrgColors.muted,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w400),
                  ),
                ],
              ),
            ),
            body: ListView(
              padding: EdgeInsets.fromLTRB(16, 6, 16, 32 + MediaQuery.paddingOf(context).bottom),
              children: [
                _WhenCard(
                  meeting: meeting,
                  onMove: canChange ? () => showMoveMeetingSheet(context, meeting) : null,
                  onCancel: canChange ? () => confirmCancelMeeting(context, meeting) : null,
                ),
                const SizedBox(height: 16),
                // "Will you come?", and a general body's attendance by branch.
                MeetingAttendancePanel(key: ValueKey('att-${meeting.id}'), meeting: meeting),
                if (begun || meeting.isHeld) ...[
                  const SizedBox(height: 8),
                  const OrgSectionTitle('After the meeting'),
                  const SizedBox(height: 12),
                  _AfterCard(meeting: meeting, unit: unit, isSecretary: isSecretary, onMinutes: _writeMinutes),
                  const SizedBox(height: 26),
                ],
                if (meeting.isHeld) MeetingReportCard(key: ValueKey('rep-${meeting.id}'), meeting: meeting),
                if (meeting.agenda.isNotEmpty) ...[
                  OrgSectionTitle(meeting.isHeld ? 'What was discussed' : 'Agenda'),
                  const SizedBox(height: 12),
                  OrgCard(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final (i, title) in meeting.agenda.indexed) ...[
                          if (i > 0) const Divider(height: 1, thickness: 0.6, color: OrgColors.line),
                          _AgendaPoint(
                            number: i + 1,
                            title: title,
                            note: meeting.noteFor(i),
                            decision: meeting.decisionFor(i),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
                if (meeting.isHeld && meeting.minutes.isNotEmpty) ...[
                  const SizedBox(height: 26),
                  const OrgSectionTitle('Summary'),
                  const SizedBox(height: 12),
                  OrgCard(
                    padding: const EdgeInsets.all(16),
                    child: Text(meeting.minutes,
                        style: const TextStyle(color: OrgColors.text, fontSize: 14, height: 1.45)),
                  ),
                ],
                if (meeting.isHeld && (tasks.isNotEmpty || isSecretary)) ...[
                  const SizedBox(height: 26),
                  OrgSectionTitle(
                    'Tasks',
                    trailing: tasks.isEmpty
                        ? null
                        : Text(tr('${tasks.where((a) => a.isDone).length} of ${tasks.length} done'),
                            style: const TextStyle(color: OrgColors.muted, fontSize: 13, fontWeight: FontWeight.w600)),
                  ),
                  const SizedBox(height: 12),
                  for (final a in tasks)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: ActionTile(action: a, showOrigin: false),
                    ),
                  if (isSecretary)
                    OutlinedButton.icon(
                      onPressed: () => showAddActionSheet(context, unit, meetingId: meeting.id),
                      style: orgOutlinedButton,
                      icon: const Icon(Icons.add_rounded, size: 20),
                      label: Text(tasks.isEmpty ? 'Give a task (optional)' : 'Give another task'),
                    ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Date, time, place and how the meeting stands, like the next meeting card
/// on Home.
class _WhenCard extends StatelessWidget {
  const _WhenCard({required this.meeting, this.onMove, this.onCancel});

  final Meeting meeting;
  final VoidCallback? onMove;
  final VoidCallback? onCancel;

  Widget _link(String label, Color color, VoidCallback onTap, {int flex = 2}) => Flexible(
        flex: flex,
        child: TextButton(
          onPressed: onTap,
          style: TextButton.styleFrom(foregroundColor: color, padding: const EdgeInsets.symmetric(horizontal: 4)),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(label, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final d = meeting.startsAt;
    final (String status, Color color) = meeting.isHeld
        ? ('Minutes written', OrgColors.success)
        : daysFromToday(d) < 0
            ? ('Minutes not written yet', OrgColors.brandRed)
            : (relativeDay(d), OrgColors.brandRed);
    Widget line(IconData icon, String text) => Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(padding: const EdgeInsets.only(top: 2), child: Icon(icon, size: 16, color: Pal.muted)),
              const SizedBox(width: 8),
              Expanded(child: Text(text, style: const TextStyle(color: Pal.inkSoft, fontSize: 13.5, height: 1.4))),
            ],
          ),
        );
    return OrgCard(
      padding: EdgeInsets.fromLTRB(14, 16, 16, onMove == null && onCancel == null ? 16 : 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          IntrinsicHeight(
            child: Row(
              children: [
                SizedBox(
                  width: 54,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(monthShort(d).toUpperCase(), style: Pal.eyebrow(color: Pal.red, size: 11)),
                      Text('${d.day}', style: Pal.serif(size: 30, weight: FontWeight.w600, height: 1.1)),
                      Text(weekdayShort(d), style: const TextStyle(color: Pal.inkSoft, fontSize: 12)),
                    ],
                  ),
                ),
                Container(width: 0.8, margin: const EdgeInsets.symmetric(horizontal: 15), color: Pal.line),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(status, style: TextStyle(color: color, fontSize: 14.5, fontWeight: FontWeight.w600)),
                      line(Icons.schedule_rounded, formatTime(d)),
                      if (meeting.venue.isNotEmpty) line(Icons.location_on_outlined, meeting.venue),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (onMove != null || onCancel != null) ...[
            const SizedBox(height: 14),
            const Divider(height: 1, thickness: 0.6, color: OrgColors.line),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                if (onMove != null) _link('Change time or place', OrgColors.brandRed, onMove!, flex: 3),
                const SizedBox(width: 8),
                if (onCancel != null) _link('Cancel meeting', OrgColors.muted, onCancel!),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Attendance, minutes and (below the State) the report to the committees
/// above: what is done, and one clear button for what comes next.
class _AfterCard extends StatelessWidget {
  const _AfterCard({
    required this.meeting,
    required this.unit,
    required this.isSecretary,
    required this.onMinutes,
  });

  final Meeting meeting;
  final OrgUnit unit;
  final bool isSecretary;
  final VoidCallback onMinutes;

  @override
  Widget build(BuildContext context) {
    final m = meeting;
    final store = OverviewStore.instance;
    final report = store.of(m.id);
    final canMark = !m.isGeneralBody && OrgSession.instance.manages(m.unitId) && meetingStarted(m);
    final pct = m.attendancePct;
    final steps = [
      // A general body is marked branch by branch, in its own card.
      if (!m.isGeneralBody)
        (
          title: 'Attendance',
          detail: m.attendanceMarked
              ? '${m.presentCount} ${tr('of')} ${m.invitedCount} ${tr('present')}${pct == null ? '' : ' · $pct%'}'
              : tr('Not marked yet'),
          done: m.attendanceMarked,
          action: !canMark ? null : (m.attendanceMarked ? 'Change' : 'Mark attendance'),
          onTap: () => openAttendance(context, m.id),
        ),
      (
        title: 'Minutes',
        detail: m.isHeld ? tr('Written') : tr('Not written yet'),
        done: m.isHeld,
        action: isSecretary && !m.isHeld ? 'Write minutes' : null,
        onTap: onMinutes,
      ),
      // Nobody is above the State Committee to report to.
      if (unit.parentId != null || report != null)
        (
          title: "Secretary's report",
          detail: report != null
              ? '${tr('Written')} · ${tr(report.health.label)}'
              : m.isHeld
                  ? tr(isSecretary ? 'For the committee above' : 'Not written yet')
                  : tr('After the minutes'),
          done: report != null,
          action: !isSecretary || !m.isHeld || !store.has(m.id)
              ? null
              : report != null
                  ? 'Change'
                  : 'Write report',
          onTap: () => writeMeetingReport(context, m.id),
        ),
    ];
    final next = steps.indexWhere((s) => !s.done && s.action != null);
    return OrgCard(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, s) in steps.indexed) ...[
            if (i > 0) const Divider(height: 1, thickness: 0.6, color: OrgColors.line),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(
                        s.done ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                        color: s.done ? OrgColors.success : OrgColors.muted.withValues(alpha: 0.55),
                        size: 24,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(s.title,
                                style: const TextStyle(
                                    color: OrgColors.text, fontSize: 14.5, fontWeight: FontWeight.w600, height: 1.3)),
                            Text(s.detail, style: const TextStyle(color: OrgColors.muted, fontSize: 12.5, height: 1.4)),
                          ],
                        ),
                      ),
                      if (s.action != null && i != next)
                        TextButton(
                          onPressed: s.onTap,
                          style: TextButton.styleFrom(foregroundColor: OrgColors.brandRed),
                          child: Text(s.action!, style: const TextStyle(fontWeight: FontWeight.w600)),
                        ),
                    ],
                  ),
                  // The next thing to do is the only solid button.
                  if (i == next) ...[
                    const SizedBox(height: 12),
                    FilledButton(onPressed: s.onTap, style: orgFilledButton, child: Text(s.action!)),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _AgendaPoint extends StatelessWidget {
  const _AgendaPoint({required this.number, required this.title, required this.note, required this.decision});

  final int number;
  final String title;
  final String note;
  final String decision;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AgendaNumber(number),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(title,
                        style: const TextStyle(
                            color: OrgColors.text, fontSize: 14.5, fontWeight: FontWeight.w600, height: 1.35)),
                  ),
                  if (note.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(note, style: const TextStyle(color: OrgColors.muted, fontSize: 13.5, height: 1.4)),
                    ),
                  if (decision.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text.rich(
                        TextSpan(children: [
                          TextSpan(
                              text: '${tr('Decision')}: ',
                              style: const TextStyle(color: OrgColors.success, fontWeight: FontWeight.w600)),
                          TextSpan(text: tr(decision)),
                        ]),
                        style: const TextStyle(color: OrgColors.text, fontSize: 13.5, height: 1.4),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      );
}
