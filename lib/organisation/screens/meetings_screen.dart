import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../../home/party_style.dart';
import '../../l10n/l10n.dart';
import '../data/org_api.dart';
import '../data/org_models.dart';
import '../data/org_repository.dart';
import '../data/org_session.dart';
import '../org_forms.dart';
import '../org_routes.dart';
import '../org_tiles.dart';
import '../org_ui.dart';
import '../utils/org_format.dart';
import '../widgets/meeting_attendance.dart' show isCalledTo;
import '../widgets/page_header.dart' show scopeName;

const _months = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December',
];

const Color _gbColor = Color(0xFFC0892F);
const Color _taskColor = Color(0xFF2F5F7E);

bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

enum _Tab { coming, minutes, held }

/// Meetings in the signed-in committee and below it, as a list (coming up,
/// needing minutes, held) or as a month calendar with the member's task
/// deadlines.
class OrgMeetingsScreen extends StatefulWidget {
  const OrgMeetingsScreen({super.key});

  @override
  State<OrgMeetingsScreen> createState() => _OrgMeetingsScreenState();
}

class _OrgMeetingsScreenState extends State<OrgMeetingsScreen> {
  bool _calendar = false;
  _Tab _tab = _Tab.coming;
  DateTime? _stripDay;
  late DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  late DateTime _calDay = dateOnly(DateTime.now());
  Map<String, MeetingReply> _replies = const {};

  @override
  void initState() {
    super.initState();
    OrgApi.myReplies().then((r) {
      if (mounted) setState(() => _replies = r);
    }, onError: (_) {});
  }

  Future<void> _schedule({DateTime? on}) async {
    final meeting = await showScheduleMeetingSheet(context, OrgSession.instance.unit, date: on);
    if (meeting != null && mounted) {
      showOrgSnack(context, 'Meeting scheduled for ${formatDate(meeting.startsAt)}.');
      openMeeting(context, meeting.id);
    }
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
          final now = DateTime.now();
          final today = dateOnly(now);
          // Every meeting this person may see: their tree, and any meeting
          // they are called to.
          final all = repo
              .meetingsBetween(DateTime(2000), DateTime(2100))
              .where((m) => session.canSee(m.unitId) || isCalledTo(m))
              .toList();
          final coming = all.where((m) => !m.isHeld && !m.startsAt.isBefore(today)).toList();
          final needMinutes = all.where((m) => !m.isHeld && m.startsAt.isBefore(today)).toList().reversed.toList();
          final held = all.where((m) => m.isHeld).toList().reversed.toList();
          final myTasks = session.memberId == null
              ? <ActionItem>[]
              : repo.actionsAssignedTo(session.memberId!).where((a) => !a.isDone).toList();

          final canSchedule = session.isSecretary;
          final bottom = MediaQuery.paddingOf(context).bottom;
          return Stack(
            children: [
              PullToRefreshList(
                padding: EdgeInsets.only(bottom: 110 + bottom),
                children: [
                  _Header(
                    subtitle: '${coming.length} ${tr('coming up')} · ${scopeName(unit)}',
                    calendar: _calendar,
                    onView: (c) => setState(() => _calendar = c),
                    strip: _calendar
                        ? null
                        : _WeekStrip(
                            today: today,
                            selected: _stripDay,
                            marks: (d) => _marksOn(d, all, myTasks),
                            onSelect: (d) => setState(() {
                              _tab = _Tab.coming;
                              _stripDay = _stripDay != null && _sameDay(_stripDay!, d) ? null : d;
                            }),
                          ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                    child: _calendar
                        ? _calendarView(all, myTasks, canSchedule, today)
                        : _listView(coming, needMinutes, held, myTasks, today),
                  ),
                ],
              ),
              if (canSchedule)
                Positioned(
                  right: 18,
                  bottom: 22 + bottom,
                  child: FloatingActionButton.extended(
                    heroTag: 'schedule-meeting',
                    onPressed: () => _schedule(on: _calendar && !_calDay.isBefore(today) ? _calDay : null),
                    backgroundColor: Pal.red,
                    foregroundColor: Colors.white,
                    elevation: 4,
                    icon: const Icon(Icons.add_rounded),
                    label: Text(
                      unit.level == OrgLevel.local ? 'Meeting or GB' : 'Schedule',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  /// One dot for each kind on a day: meeting, general body, my task.
  List<Color> _marksOn(DateTime d, List<Meeting> all, List<ActionItem> tasks) {
    final onDay = all.where((m) => _sameDay(m.startsAt, d));
    return [
      if (onDay.any((m) => m.kind != MeetingKind.generalBody)) Pal.red,
      if (onDay.any((m) => m.kind == MeetingKind.generalBody)) _gbColor,
      if (tasks.any((a) => _sameDay(a.due, d))) _taskColor,
    ];
  }

  // ------------------------------------------------------------- list

  Widget _listView(
    List<Meeting> coming,
    List<Meeting> needMinutes,
    List<Meeting> held,
    List<ActionItem> myTasks,
    DateTime today,
  ) {
    final day = _stripDay;
    final List<Meeting> shown = switch (_tab) {
      _Tab.coming => day == null ? coming : coming.where((m) => _sameDay(m.startsAt, day)).toList(),
      _Tab.minutes => needMinutes,
      _Tab.held => held,
    };
    final tasksShown = _tab != _Tab.coming
        ? <ActionItem>[]
        : day == null
            ? (myTasks.where((a) => daysFromToday(a.due) >= 0 && daysFromToday(a.due) <= 7).toList()
              ..sort((a, b) => a.due.compareTo(b.due)))
            : myTasks.where((a) => _sameDay(a.due, day)).toList();

    String group(Meeting m) => switch (_tab) {
          _Tab.coming => switch (daysFromToday(m.startsAt)) {
              <= 0 => 'Today',
              1 => 'Tomorrow',
              <= 7 => 'This week',
              _ => 'Later',
            },
          _Tab.minutes => 'Waiting for minutes',
          _Tab.held => '${tr(_months[m.startsAt.month - 1])} ${m.startsAt.year}',
        };

    final children = <Widget>[];
    String? last;
    for (final m in shown) {
      final g = group(m);
      if (g != last) {
        children.add(_GroupLabel(g));
        last = g;
      }
      children.add(Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: _MeetingCard(meeting: m, reply: _replies[m.id]),
      ));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Tabs(
          tab: _tab,
          counts: {_Tab.coming: shown.length, _Tab.minutes: needMinutes.length, _Tab.held: held.length},
          comingCount: coming.length,
          onTab: (t) => setState(() {
            _tab = t;
            _stripDay = null;
          }),
        ),
        if (day != null && _tab == _Tab.coming)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(_longDate(day), style: Pal.serif(size: 18, weight: FontWeight.w600)),
                ),
                TextButton(
                  onPressed: () => setState(() => _stripDay = null),
                  style: TextButton.styleFrom(foregroundColor: Pal.red),
                  child: const Text('Show all'),
                ),
              ],
            ),
          ),
        if (tasksShown.isNotEmpty) ...[
          _GroupLabel(day == null ? 'My tasks this week' : 'My tasks', color: _taskColor),
          for (final a in tasksShown)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: ActionTile(action: a, showCommittee: true),
            ),
        ],
        if (shown.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 24),
            child: EmptyHint(
              icon: _tab == _Tab.minutes ? Icons.task_alt_rounded : Icons.event_available_rounded,
              message: switch (_tab) {
                _Tab.coming => day == null ? 'No meetings coming up.' : 'No meetings on this day.',
                _Tab.minutes => 'Every meeting has its minutes.',
                _Tab.held => 'No meetings held yet.',
              },
            ),
          )
        else
          ...children,
      ],
    );
  }

  // --------------------------------------------------------- calendar

  Widget _calendarView(List<Meeting> all, List<ActionItem> myTasks, bool canSchedule, DateTime today) {
    final day = _calDay;
    final meetings = all.where((m) => _sameDay(m.startsAt, day)).toList();
    final tasks = myTasks.where((a) => _sameDay(a.due, day)).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _MonthCalendar(
          month: _month,
          selected: day,
          today: today,
          marks: (d) => _marksOn(d, all, myTasks),
          onMonth: (m) => setState(() => _month = m),
          onSelect: (d) => setState(() {
            _calDay = d;
            if (d.month != _month.month || d.year != _month.year) _month = DateTime(d.year, d.month);
          }),
          onToday: () => setState(() {
            _calDay = today;
            _month = DateTime(today.year, today.month);
          }),
        ),
        const SizedBox(height: 10),
        const _Legend(),
        const SizedBox(height: 20),
        Row(
          children: [
            Container(
              width: 3.5,
              height: 20,
              decoration: BoxDecoration(color: Pal.red, borderRadius: BorderRadius.circular(2)),
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(_longDate(day), style: Pal.serif(size: 19))),
            if (_sameDay(day, today))
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(color: Pal.redSoft, borderRadius: BorderRadius.circular(20)),
                child: const Text('Today', style: TextStyle(color: Pal.red, fontWeight: FontWeight.w700, fontSize: 12)),
              ),
          ],
        ),
        const SizedBox(height: 12),
        for (final m in meetings)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _MeetingCard(meeting: m, reply: _replies[m.id]),
          ),
        for (final a in tasks)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: ActionTile(action: a, showCommittee: true),
          ),
        if (meetings.isEmpty && tasks.isEmpty)
          PaperCard(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
            child: Column(
              children: [
                const Icon(Icons.event_available_rounded, color: Pal.muted, size: 30),
                const SizedBox(height: 6),
                const Text('Nothing on this day.', style: TextStyle(color: Pal.muted, fontSize: 14)),
                if (canSchedule && !day.isBefore(today)) ...[
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () => _schedule(on: day),
                    style: orgOutlinedButton,
                    icon: const Icon(Icons.add_rounded, size: 20),
                    label: const Text('Schedule on this day'),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }

  String _longDate(DateTime d) => '${weekdayShort(d)}, ${d.day} ${tr(_months[d.month - 1])}';
}

// ------------------------------------------------------------- header

class _Header extends StatelessWidget {
  const _Header({required this.subtitle, required this.calendar, required this.onView, this.strip});

  final String subtitle;
  final bool calendar;
  final ValueChanged<bool> onView;
  final Widget? strip;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final canPop = Navigator.of(context).canPop();
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: OrgColors.header,
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(28)),
        boxShadow: [
          BoxShadow(color: OrgColors.deepRed.withValues(alpha: 0.25), blurRadius: 24, offset: const Offset(0, 10)),
        ],
      ),
      child: Stack(
        children: [
          Positioned(
            right: -10,
            bottom: -6,
            width: 210,
            child: Opacity(
              opacity: 0.5,
              child: Image.asset(
                'assets/images/home/rally_sketch.webp',
                color: const Color(0xFF7E0A10),
                colorBlendMode: BlendMode.multiply,
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(canPop ? 8 : 20, top + 8, 16, strip == null ? 22 : 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (canPop)
                      IconButton(
                        tooltip: tr('Back'),
                        onPressed: () => Navigator.of(context).maybePop(),
                        icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
                      ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Meetings', style: Pal.serif(size: 28, color: Colors.white, weight: FontWeight.w700)),
                          Text(subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 13)),
                        ],
                      ),
                    ),
                    _ViewSwitch(calendar: calendar, onChanged: onView),
                  ],
                ),
                if (strip != null) ...[const SizedBox(height: 16), strip!],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// List | Calendar.
class _ViewSwitch extends StatelessWidget {
  const _ViewSwitch({required this.calendar, required this.onChanged});

  final bool calendar;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget seg(bool cal, IconData icon, String tip) {
      final on = calendar == cal;
      return Tooltip(
        message: tr(tip),
        child: GestureDetector(
          onTap: () => onChanged(cal),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: 42,
            height: 36,
            decoration: BoxDecoration(
              color: on ? Colors.white : Colors.transparent,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Icon(icon, size: 20, color: on ? Pal.red : Colors.white),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(21),
        border: Border.all(color: Colors.white.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          seg(false, Icons.view_agenda_rounded, 'List'),
          seg(true, Icons.calendar_month_rounded, 'Calendar'),
        ],
      ),
    );
  }
}

/// The next two weeks; dots for meetings, general bodies and my tasks.
class _WeekStrip extends StatelessWidget {
  const _WeekStrip({required this.today, required this.selected, required this.marks, required this.onSelect});

  final DateTime today;
  final DateTime? selected;
  final List<Color> Function(DateTime) marks;
  final ValueChanged<DateTime> onSelect;

  @override
  Widget build(BuildContext context) {
    final days = [for (var i = 0; i < 14; i++) DateTime(today.year, today.month, today.day + i)];
    return SizedBox(
      height: 74,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: days.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final d = days[i];
          final on = selected != null && _sameDay(selected!, d);
          final dots = marks(d);
          final fg = on ? Pal.red : Colors.white;
          return GestureDetector(
            onTap: () => onSelect(d),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 50,
              decoration: BoxDecoration(
                color: on ? Colors.white : Colors.white.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white.withValues(alpha: i == 0 ? 0.85 : 0.22)),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(i == 0 ? 'Today' : weekdayShort(d),
                      maxLines: 1,
                      style: TextStyle(color: fg.withValues(alpha: 0.85), fontSize: 10.5, fontWeight: FontWeight.w600)),
                  Text('${d.day}', style: TextStyle(color: fg, fontSize: 19, fontWeight: FontWeight.w800, height: 1.2)),
                  const SizedBox(height: 3),
                  SizedBox(
                    height: 6,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (final c in dots)
                          Container(
                            width: 6,
                            height: 6,
                            margin: const EdgeInsets.symmetric(horizontal: 1.5),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: on ? c : Colors.white,
                              border: on ? null : Border.all(color: c.withValues(alpha: 0.5), width: 0.5),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _Tabs extends StatelessWidget {
  const _Tabs({required this.tab, required this.counts, required this.comingCount, required this.onTab});

  final _Tab tab;
  final Map<_Tab, int> counts;
  final int comingCount;
  final ValueChanged<_Tab> onTab;

  @override
  Widget build(BuildContext context) {
    Widget seg(_Tab t, String label, int count, {bool alert = false}) {
      final on = tab == t;
      return Expanded(
        child: GestureDetector(
          onTap: () => onTab(t),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: on ? Pal.red : Colors.transparent,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              children: [
                Text('$count',
                    style: Pal.serif(
                      size: 19,
                      weight: FontWeight.w700,
                      color: on ? Colors.white : (alert && count > 0 ? Pal.red : Pal.ink),
                      height: 1.1,
                    )),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(label,
                      maxLines: 1,
                      style: TextStyle(
                        color: on ? Colors.white.withValues(alpha: 0.9) : Pal.muted,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      )),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return PaperCard(
      padding: const EdgeInsets.all(5),
      radius: 20,
      child: Row(
        children: [
          seg(_Tab.coming, 'Coming up', comingCount),
          seg(_Tab.minutes, 'Needs minutes', counts[_Tab.minutes] ?? 0, alert: true),
          seg(_Tab.held, 'Held', counts[_Tab.held] ?? 0),
        ],
      ),
    );
  }
}

class _GroupLabel extends StatelessWidget {
  const _GroupLabel(this.text, {this.color = Pal.muted});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 10, left: 2),
      child: Text(tr(text).toUpperCase(), style: Pal.eyebrow(color: color, size: 11)),
    );
  }
}

// ----------------------------------------------------------- the card

class _MeetingCard extends StatelessWidget {
  const _MeetingCard({required this.meeting, this.reply});

  final Meeting meeting;
  final MeetingReply? reply;

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final unit = repo.unit(meeting.unitId);
    final d = meeting.startsAt;
    final days = daysFromToday(d);
    final gb = meeting.kind == MeetingKind.generalBody;
    final needsMinutes = !meeting.isHeld && days < 0;
    final accent = needsMinutes ? Pal.red : (gb ? _gbColor : Pal.red);

    final chips = <Widget>[
      if (meeting.isHeld)
        const _Chip(text: 'Minutes recorded', color: OrgColors.success, icon: Icons.check_circle_rounded)
      else if (needsMinutes)
        const _Chip(text: 'Needs minutes', color: Pal.red, icon: Icons.edit_note_rounded)
      else
        _Chip(
          text: days == 0 ? 'Today' : relativeDay(d),
          color: days <= 1 ? Pal.red : _taskColor,
          icon: Icons.schedule_rounded,
          filled: days <= 1,
        ),
      if (!meeting.isHeld && !needsMinutes && reply != null)
        reply!.coming
            ? const _Chip(text: 'You are coming', color: OrgColors.success, icon: Icons.thumb_up_alt_rounded)
            : const _Chip(text: 'Can’t attend', color: Pal.muted, icon: Icons.event_busy_rounded),
      if (meeting.attendanceMarked && meeting.invitedCount > 0)
        _Chip(
          text: '${meeting.presentCount}/${meeting.invitedCount} ${tr('present')}',
          color: Pal.inkSoft,
          icon: Icons.how_to_reg_rounded,
        ),
    ];

    return PaperCard(
      onTap: () => openMeeting(context, meeting.id),
      padding: EdgeInsets.zero,
      radius: 20,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // A thin stripe in the meeting's colour.
            Container(width: 4, color: accent.withValues(alpha: meeting.isHeld ? 0.35 : 0.9)),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 14, 0, 14),
              child: Container(
                width: 56,
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(monthShort(d).toUpperCase(), style: Pal.eyebrow(color: accent, size: 10.5)),
                    Text('${d.day}', style: Pal.serif(size: 24, weight: FontWeight.w700, height: 1.1)),
                    Text(weekdayShort(d), style: const TextStyle(color: Pal.muted, fontSize: 11.5)),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 13),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(unit.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: unit.level.color, fontSize: 11.5, fontWeight: FontWeight.w700)),
                        ),
                        if (gb) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1.5),
                            decoration: BoxDecoration(
                              color: _gbColor.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Text('General body',
                                style: TextStyle(color: _gbColor, fontSize: 10, fontWeight: FontWeight.w800)),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(meeting.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Pal.ink, fontSize: 15.5, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        const Icon(Icons.schedule_rounded, size: 14, color: Pal.muted),
                        const SizedBox(width: 5),
                        Text(formatTime(d), style: const TextStyle(color: Pal.inkSoft, fontSize: 12.5)),
                        if (meeting.venue.isNotEmpty) ...[
                          const SizedBox(width: 10),
                          const Icon(Icons.location_on_outlined, size: 14, color: Pal.muted),
                          const SizedBox(width: 3),
                          Expanded(
                            child: Text(meeting.venue,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Pal.inkSoft, fontSize: 12.5)),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (meeting.isHeld)
                      DecisionProgress(meetingId: meeting.id)
                    else
                      Wrap(spacing: 6, runSpacing: 6, children: chips),
                    if (meeting.isHeld && chips.length > 1) ...[
                      const SizedBox(height: 6),
                      Wrap(spacing: 6, runSpacing: 6, children: chips.skip(1).toList()),
                    ],
                  ],
                ),
              ),
            ),
            const Padding(
              padding: EdgeInsets.only(right: 8, left: 4),
              child: Center(child: Icon(Icons.chevron_right_rounded, color: Pal.muted)),
            ),
          ],
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.text, required this.color, this.icon, this.filled = false});

  final String text;
  final Color color;
  final IconData? icon;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final fg = filled ? Colors.white : color;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
      decoration: BoxDecoration(
        color: filled ? color : color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 12.5, color: fg), const SizedBox(width: 4)],
          Text(text, style: TextStyle(color: fg, fontSize: 11.5, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------ calendar

class _MonthCalendar extends StatelessWidget {
  const _MonthCalendar({
    required this.month,
    required this.selected,
    required this.today,
    required this.marks,
    required this.onMonth,
    required this.onSelect,
    required this.onToday,
  });

  final DateTime month;
  final DateTime selected;
  final DateTime today;
  final List<Color> Function(DateTime) marks;
  final ValueChanged<DateTime> onMonth;
  final ValueChanged<DateTime> onSelect;
  final VoidCallback onToday;

  void _shift(int by) => onMonth(DateTime(month.year, month.month + by));

  @override
  Widget build(BuildContext context) {
    // Weeks start on Sunday, as on Kerala wall calendars.
    final first = DateTime(month.year, month.month, 1);
    final start = first.subtract(Duration(days: first.weekday % 7));
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final weeks = ((first.weekday % 7) + daysInMonth + 6) ~/ 7;
    final isThisMonth = month.year == today.year && month.month == today.month;
    return PaperCard(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
      child: GestureDetector(
        // Swipe left or right for the next or previous month.
        onHorizontalDragEnd: (d) {
          final v = d.primaryVelocity ?? 0;
          if (v < -150) _shift(1);
          if (v > 150) _shift(-1);
        },
        child: Column(
          children: [
            Row(
              children: [
                IconButton(
                  tooltip: tr('Previous month'),
                  onPressed: () => _shift(-1),
                  icon: const Icon(Icons.chevron_left_rounded, color: Pal.ink),
                ),
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '${tr(_months[month.month - 1])} ${month.year}',
                      textAlign: TextAlign.center,
                      style: Pal.serif(size: 20, weight: FontWeight.w700),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: tr('Next month'),
                  onPressed: () => _shift(1),
                  icon: const Icon(Icons.chevron_right_rounded, color: Pal.ink),
                ),
                // Back to today, without moving the grid.
                AnimatedOpacity(
                  duration: const Duration(milliseconds: 150),
                  opacity: !isThisMonth || !_sameDay(selected, today) ? 1 : 0,
                  child: IgnorePointer(
                    ignoring: isThisMonth && _sameDay(selected, today),
                    child: IconButton(
                      tooltip: tr('Today'),
                      onPressed: onToday,
                      style: IconButton.styleFrom(backgroundColor: Pal.redSoft),
                      icon: const Icon(Icons.today_rounded, size: 18, color: Pal.red),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                for (var i = 0; i < 7; i++)
                  Expanded(
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          weekdayShort(start.add(Duration(days: i))),
                          style: TextStyle(
                            color: i == 0 ? Pal.red : Pal.muted,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            for (var w = 0; w < weeks; w++)
              Row(
                children: [
                  for (var i = 0; i < 7; i++)
                    Expanded(
                      child: _DayCell(
                        day: DateTime(start.year, start.month, start.day + w * 7 + i),
                        inMonth: DateTime(start.year, start.month, start.day + w * 7 + i).month == month.month,
                        isToday: _sameDay(DateTime(start.year, start.month, start.day + w * 7 + i), today),
                        isSelected: _sameDay(DateTime(start.year, start.month, start.day + w * 7 + i), selected),
                        isSunday: i == 0,
                        marks: marks(DateTime(start.year, start.month, start.day + w * 7 + i)),
                        onTap: onSelect,
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.inMonth,
    required this.isToday,
    required this.isSelected,
    required this.isSunday,
    required this.marks,
    required this.onTap,
  });

  final DateTime day;
  final bool inMonth;
  final bool isToday;
  final bool isSelected;
  final bool isSunday;
  final List<Color> marks;
  final ValueChanged<DateTime> onTap;

  @override
  Widget build(BuildContext context) {
    final color = isSelected
        ? Colors.white
        : !inMonth
            ? Pal.muted.withValues(alpha: 0.45)
            : isSunday
                ? Pal.red
                : Pal.ink;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => onTap(day),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Column(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              width: 38,
              height: 38,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isSelected ? Pal.red : (isToday ? Pal.redSoft : Colors.transparent),
                border: isToday && !isSelected ? Border.all(color: Pal.red, width: 1.4) : null,
              ),
              child: Text(
                '${day.day}',
                style: TextStyle(
                  color: color,
                  fontSize: 15,
                  fontWeight: isToday || isSelected ? FontWeight.w800 : FontWeight.w500,
                ),
              ),
            ),
            const SizedBox(height: 3),
            SizedBox(
              height: 6,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final c in marks)
                    Container(
                      width: 5.5,
                      height: 5.5,
                      margin: const EdgeInsets.symmetric(horizontal: 1.2),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: inMonth ? c : c.withValues(alpha: 0.4),
                      ),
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

class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) {
    Widget item(Color c, String label) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(width: 8, height: 8, decoration: BoxDecoration(shape: BoxShape.circle, color: c)),
            const SizedBox(width: 6),
            Text(label, style: const TextStyle(color: Pal.inkSoft, fontSize: 12)),
          ],
        );
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 16,
      runSpacing: 6,
      children: [
        item(Pal.red, 'Meeting'),
        item(_gbColor, 'General body'),
        item(_taskColor, 'My task'),
      ],
    );
  }
}
