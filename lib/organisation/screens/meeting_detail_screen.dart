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
                const SizedBox(height: 8),
                _MeetingFlow(
                  meeting: meeting,
                  unit: unit,
                  begun: begun,
                  tasks: tasks,
                  isSecretary: isSecretary,
                  onMinutes: _writeMinutes,
                ),
                const SizedBox(height: 26),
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

enum _Step { done, now, later }

/// The whole life of a meeting as one line of steps: called, the day,
/// attendance, minutes, the report for the committee above, and the tasks.
/// Done steps are ticked green; the next one glows red and has the only
/// solid button; the rest wait in grey, so everyone sees what comes next.
class _MeetingFlow extends StatelessWidget {
  const _MeetingFlow({
    required this.meeting,
    required this.unit,
    required this.begun,
    required this.tasks,
    required this.isSecretary,
    required this.onMinutes,
  });

  final Meeting meeting;
  final OrgUnit unit;
  final bool begun;
  final List<ActionItem> tasks;
  final bool isSecretary;
  final VoidCallback onMinutes;

  @override
  Widget build(BuildContext context) {
    final m = meeting;
    final repo = OrgRepository.instance;
    final store = OverviewStore.instance;
    final report = store.of(m.id);
    final days = daysFromToday(m.startsAt);
    final invited = m.invitedCount > 0
        ? m.invitedCount
        : m.isGeneralBody
            ? repo.membersHomedWithin(unit.id, activeOnly: true).length
            : unit.seats.where((s) => repo.member(s.memberId).isActive).length;
    final canMark = !m.isGeneralBody && OrgSession.instance.manages(m.unitId) && meetingStarted(m);
    final tasksDone = tasks.where((a) => a.isDone).length;

    final steps = <_StepData>[
      _StepData(
        icon: Icons.campaign_rounded,
        title: 'Meeting called',
        detail: '${m.isGeneralBody ? tr('$invited members of every branch') : tr('$invited committee members')} · '
            '${tr('reminders at 6 pm and 7 am')}',
        done: true,
        open: true,
      ),
      _StepData(
        icon: Icons.event_rounded,
        title: 'Meeting day',
        detail: begun
            ? '${formatDayMonth(m.startsAt)} · ${formatTime(m.startsAt)}'
            : '${relativeDay(m.startsAt)} · ${weekdayShort(m.startsAt)} ${formatDayMonth(m.startsAt)}, ${formatTime(m.startsAt)}',
        done: begun,
        open: true,
      ),
      _StepData(
        icon: Icons.how_to_reg_rounded,
        title: 'Attendance',
        detail: m.attendanceMarked
            ? '${m.presentCount} ${tr('of')} ${m.invitedCount} ${tr('present')}'
            : m.isGeneralBody
                ? tr('Each branch secretary marks their branch')
                : begun
                    ? tr('Not marked yet')
                    : tr('Marked at the meeting'),
        done: m.attendanceMarked,
        open: begun,
        bar: m.attendanceMarked && m.invitedCount > 0 ? m.presentCount / m.invitedCount : null,
        trailing: m.attendancePct == null ? null : '${m.attendancePct}%',
        action: !canMark ? null : (m.attendanceMarked ? 'Change' : 'Mark attendance'),
        onTap: () => openAttendance(context, m.id),
      ),
      _StepData(
        icon: Icons.edit_note_rounded,
        title: 'Minutes',
        detail: m.isHeld
            ? tr('Written')
            : days < 0
                ? tr('Not written yet')
                : tr('Written after the meeting'),
        done: m.isHeld,
        open: begun,
        action: isSecretary && !m.isHeld ? 'Write minutes' : null,
        onTap: onMinutes,
      ),
      // Nobody is above the State Committee to report to.
      if (unit.parentId != null || report != null)
        _StepData(
          icon: Icons.summarize_rounded,
          title: "Secretary's report",
          detail: report != null
              ? '${tr('Written')} · ${tr(report.health.label)}'
              : m.isHeld
                  ? tr(isSecretary ? 'For the committee above' : 'Not written yet')
                  : tr('For the committee above'),
          done: report != null,
          open: m.isHeld,
          action: !isSecretary || !m.isHeld || !store.has(m.id)
              ? null
              : report != null
                  ? 'Change'
                  : 'Write report',
          onTap: () => writeMeetingReport(context, m.id),
        ),
      // Tasks are optional: a step only when there are some.
      if (tasks.isNotEmpty)
        _StepData(
          icon: Icons.assignment_turned_in_rounded,
          title: 'Tasks',
          detail: tr('$tasksDone of ${tasks.length} done'),
          done: tasksDone == tasks.length,
          open: true,
          bar: tasksDone / tasks.length,
          optional: true,
        ),
    ];
    // The next thing to do: the first step not done that can be done now.
    final next = steps.indexWhere((s) => !s.done && s.open && !s.optional);
    final done = steps.where((s) => s.done).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OrgSectionTitle(
          'Meeting flow',
          trailing: Text(tr('$done of ${steps.length} done'),
              style: const TextStyle(color: OrgColors.muted, fontSize: 13, fontWeight: FontWeight.w600)),
        ),
        const SizedBox(height: 12),
        OrgCard(
          padding: const EdgeInsets.fromLTRB(14, 16, 16, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, s) in steps.indexed)
                _StepRow(
                  step: s,
                  state: s.done
                      ? _Step.done
                      : i == next || (s.optional && s.open)
                          ? _Step.now
                          : _Step.later,
                  isNext: i == next,
                  last: i == steps.length - 1,
                  lineDone: s.done && i + 1 < steps.length && (steps[i + 1].done || i + 1 == next),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StepData {
  const _StepData({
    required this.icon,
    required this.title,
    required this.detail,
    required this.done,
    required this.open,
    this.bar,
    this.trailing,
    this.action,
    this.onTap,
    this.optional = false,
  });

  final IconData icon;
  final String title;
  final String detail;
  final bool done;

  /// Whether it can be done now (the meeting has begun, the minutes exist).
  final bool open;
  final double? bar;
  final String? trailing;
  final String? action;
  final VoidCallback? onTap;
  final bool optional;
}

class _StepRow extends StatelessWidget {
  const _StepRow({
    required this.step,
    required this.state,
    required this.isNext,
    required this.last,
    required this.lineDone,
  });

  final _StepData step;
  final _Step state;
  final bool isNext;
  final bool last;
  final bool lineDone;

  @override
  Widget build(BuildContext context) {
    final s = step;
    final later = state == _Step.later;
    final barColor = (s.bar ?? 0) >= 0.75
        ? OrgColors.success
        : (s.bar ?? 0) >= 0.5
            ? OrgColors.warning
            : OrgColors.brandRed;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 34,
            child: Column(
              children: [
                _Dot(icon: s.icon, state: state, pulse: isNext, optional: s.optional),
                if (!last)
                  Expanded(
                    child: Container(
                      width: 2.5,
                      margin: const EdgeInsets.symmetric(vertical: 3),
                      decoration: BoxDecoration(
                        color: lineDone ? OrgColors.success : OrgColors.line,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(top: 3, bottom: last ? 10 : 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(s.title,
                            style: TextStyle(
                              color: later ? OrgColors.muted : OrgColors.text,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              height: 1.3,
                            )),
                      ),
                      if (s.trailing != null)
                        Text(s.trailing!, style: Pal.number(size: 16).copyWith(color: barColor)),
                      if (s.action != null && !isNext)
                        Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: InkWell(
                            onTap: s.onTap,
                            borderRadius: BorderRadius.circular(8),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                              child: Text(s.action!,
                                  style: const TextStyle(
                                      color: OrgColors.brandRed, fontSize: 13.5, fontWeight: FontWeight.w600)),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(s.detail,
                      style: TextStyle(
                        color: later ? OrgColors.muted.withValues(alpha: 0.8) : OrgColors.muted,
                        fontSize: 12.5,
                        height: 1.4,
                      )),
                  if (s.bar != null) ...[
                    const SizedBox(height: 8),
                    _GrowBar(value: s.bar!, color: barColor),
                  ],
                  if (isNext && s.action != null) ...[
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: s.onTap,
                      style: orgFilledButton,
                      icon: Icon(s.icon, size: 20),
                      label: Text(s.action!),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A step's circle: a green tick when done, red with a soft glow for the
/// next one, grey for those still to come.
class _Dot extends StatefulWidget {
  const _Dot({required this.icon, required this.state, required this.pulse, this.optional = false});

  /// Tasks under way: amber, not the red of the next thing to do.
  final bool optional;

  final IconData icon;
  final _Step state;
  final bool pulse;

  @override
  State<_Dot> createState() => _DotState();
}

class _DotState extends State<_Dot> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(_Dot old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    final go = widget.pulse && !MediaQuery.disableAnimationsOf(context);
    if (go && !_c.isAnimating) _c.repeat();
    if (!go && _c.isAnimating) _c.stop();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final (Color bg, Color fg, Color? edge) = switch (widget.state) {
      _Step.done => (OrgColors.success, Colors.white, null),
      _Step.now => (widget.optional ? OrgColors.warning : OrgColors.brandRed, Colors.white, null),
      _Step.later => (Colors.white, OrgColors.muted.withValues(alpha: 0.6), OrgColors.line),
    };
    final dot = Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        color: bg,
        shape: BoxShape.circle,
        border: edge == null ? null : Border.all(color: edge, width: 1.6),
      ),
      child: Icon(widget.state == _Step.done ? Icons.check_rounded : widget.icon, size: 17, color: fg),
    );
    if (!widget.pulse) return dot;
    return SizedBox(
      width: 32,
      height: 32,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          AnimatedBuilder(
            animation: _c,
            builder: (_, __) => Container(
              width: 32 + 14 * _c.value,
              height: 32 + 14 * _c.value,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: OrgColors.brandRed.withValues(alpha: 0.22 * (1 - _c.value)),
              ),
            ),
          ),
          dot,
        ],
      ),
    );
  }
}

/// A thin bar that fills from the left when it first shows.
class _GrowBar extends StatelessWidget {
  const _GrowBar({required this.value, required this.color});

  final double value;
  final Color color;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: MediaQuery.disableAnimationsOf(context) ? value : 0, end: value),
        duration: const Duration(milliseconds: 700),
        curve: Curves.easeOutCubic,
        builder: (_, v, __) => ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: v.clamp(0, 1).toDouble(),
            minHeight: 6,
            color: color,
            backgroundColor: OrgColors.fill,
          ),
        ),
      );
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
