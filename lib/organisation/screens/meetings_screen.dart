import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../../home/party_style.dart';
import '../../l10n/l10n.dart';
import '../../mass_org/mass_org_party.dart' show orgColor;
import '../../mass_org/mass_org_programmes.dart' show ProgrammeRow;
import '../../mass_org/mass_org_store.dart';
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

const _months = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December',
];

const Color _gbColor = Color(0xFFC0892F);
const Color _taskColor = Color(0xFF2F5F7E);
const Color _massOrgColor = Color(0xFF2E8B57);

/// DYFI / SFI programmes reporting to a party Area Committee this person
/// may see from the committee they are signed in as.
List<MoProgramme> _massOrgProgrammes() {
  final session = OrgSession.instance;
  return [
    for (final p in MassOrgStore.instance.partyProgrammes)
      if (!p.isCancelled && p.areaId != null && session.canSee(p.areaId!)) p,
  ];
}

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

  /// Only the signed-in committee's own meetings, without those below.
  bool _ours = false;

  /// Long lists open a part at a time.
  static const _page = 30;
  int _shown = _page;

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
    if (meeting != null && mounted) openMeeting(context, meeting.id);
  }

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final session = OrgSession.instance;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: ListenableBuilder(
        listenable: Listenable.merge([repo, session, MassOrgStore.instance]),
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
          final hasBelow = repo.childrenOf(unit.id).isNotEmpty;
          List<Meeting> mine(List<Meeting> list) =>
              hasBelow && _ours ? list.where((m) => m.unitId == unit.id).toList() : list;
          return Scaffold(
            backgroundColor: Pal.page,
            appBar: AppBar(
              backgroundColor: Pal.page,
              surfaceTintColor: Colors.transparent,
              title: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Meetings', style: Pal.serif(size: 19, weight: FontWeight.w600)),
                  Text(
                    hasBelow ? '${tr(unit.name)} ${tr('and below')}' : tr(unit.name),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontFamily: Pal.sansFont,
                        fontFamilyFallback: Pal.sansFallback,
                        color: Pal.muted,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w400),
                  ),
                ],
              ),
              actions: [
                TextButton.icon(
                  onPressed: () => setState(() => _calendar = !_calendar),
                  style: TextButton.styleFrom(foregroundColor: Pal.red),
                  icon: Icon(_calendar ? Icons.view_agenda_outlined : Icons.calendar_month_rounded, size: 20),
                  label: Text(_calendar ? 'List' : 'Calendar', style: const TextStyle(fontWeight: FontWeight.w600)),
                ),
                const SizedBox(width: 6),
              ],
            ),
            floatingActionButton: !canSchedule
                ? null
                : FloatingActionButton.extended(
                    heroTag: 'schedule-meeting',
                    onPressed: () => _schedule(on: _calendar && !_calDay.isBefore(today) ? _calDay : null),
                    backgroundColor: Pal.red,
                    foregroundColor: Colors.white,
                    elevation: 4,
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('New meeting', style: TextStyle(fontWeight: FontWeight.w600)),
                  ),
            body: PullToRefreshList(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
              children: _calendar
                  ? [_calendarView(all, myTasks, canSchedule, today)]
                  : _listView(mine(coming), mine(needMinutes), mine(held), hasBelow),
            ),
          );
        },
      ),
    );
  }

  /// One dot for each kind on a day: meeting, general body, my task.
  List<Color> _marksOn(DateTime d, List<Meeting> all, List<ActionItem> tasks, List<MoProgramme> programmes) {
    final onDay = all.where((m) => _sameDay(m.startsAt, d));
    return [
      if (onDay.any((m) => m.kind != MeetingKind.generalBody)) Pal.red,
      if (onDay.any((m) => m.kind == MeetingKind.generalBody)) _gbColor,
      if (tasks.any((a) => _sameDay(a.due, d))) _taskColor,
      if (programmes.any((p) => _sameDay(p.startsAt, d))) _massOrgColor,
    ];
  }

  // ------------------------------------------------------------- list

  List<Widget> _listView(List<Meeting> coming, List<Meeting> needMinutes, List<Meeting> held, bool hasBelow) {
    final list = switch (_tab) { _Tab.coming => coming, _Tab.minutes => needMinutes, _Tab.held => held };

    String? group(Meeting m) => switch (_tab) {
          _Tab.coming => switch (daysFromToday(m.startsAt)) {
              <= 0 => 'Today',
              1 => 'Tomorrow',
              <= 7 => 'This week',
              _ => 'Later',
            },
          _Tab.minutes => null,
          _Tab.held => '${tr(_months[m.startsAt.month - 1])} ${m.startsAt.year}',
        };

    // The next meeting gets a card of its own at the top.
    final hero = _tab == _Tab.coming && list.isNotEmpty ? list.first : null;
    final groups = <(String?, List<Meeting>)>[];
    for (final m in list.skip(hero == null ? 0 : 1).take(_shown)) {
      final g = group(m);
      if (groups.isEmpty || groups.last.$1 != g) groups.add((g, []));
      groups.last.$2.add(m);
    }

    return [
      _Tabs(
        tab: _tab,
        counts: {_Tab.coming: coming.length, _Tab.minutes: needMinutes.length, _Tab.held: held.length},
        onTab: (t) => setState(() {
          _tab = t;
          _shown = _page;
        }),
      ),
      const SizedBox(height: 14),
      Row(
        children: [
          Expanded(
            child: Text(
              tr(list.length == 1 ? '1 meeting' : '${list.length} meetings'),
              style: const TextStyle(color: Pal.muted, fontSize: 13),
            ),
          ),
          if (hasBelow)
            _OnlyOurs(
              on: _ours,
              onTap: () => setState(() {
                _ours = !_ours;
                _shown = _page;
              }),
            ),
        ],
      ),
      if (list.isEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 40),
          child: EmptyHint(
            icon: _tab == _Tab.minutes ? Icons.task_alt_rounded : Icons.event_available_rounded,
            message: switch (_tab) {
              _Tab.coming => 'No meetings coming up.',
              _Tab.minutes => 'Every meeting has its minutes.',
              _Tab.held => 'No meetings held yet.',
            },
          ),
        ),
      if (hero != null) ...[
        const SizedBox(height: 18),
        _NextHero(meeting: hero, reply: _replies[hero.id]),
      ],
      for (final (title, meetings) in groups) ...[
        const SizedBox(height: 22),
        if (title != null) ...[OrgSectionTitle(title), const SizedBox(height: 12)],
        _MeetingGroup(meetings: meetings, replies: _replies),
      ],
      if (list.length > _shown) ...[
        const SizedBox(height: 14),
        OutlinedButton(
          onPressed: () => setState(() => _shown += _page),
          style: orgOutlinedButton,
          child: const Text('Show more'),
        ),
      ],
    ];
  }

  // --------------------------------------------------------- calendar

  Widget _calendarView(List<Meeting> all, List<ActionItem> myTasks, bool canSchedule, DateTime today) {
    final day = _calDay;
    final meetings = all.where((m) => _sameDay(m.startsAt, day)).toList();
    final tasks = myTasks.where((a) => _sameDay(a.due, day)).toList();
    final allProgrammes = _massOrgProgrammes();
    final programmes = allProgrammes.where((p) => _sameDay(p.startsAt, day)).toList()
      ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _MonthCalendar(
          month: _month,
          selected: day,
          today: today,
          marks: (d) => _marksOn(d, all, myTasks, allProgrammes),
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
        _Legend(massOrgs: allProgrammes.isNotEmpty),
        const SizedBox(height: 20),
        Row(
          children: [
            Container(
              width: 3.5,
              height: 20,
              decoration: BoxDecoration(color: Pal.red, borderRadius: BorderRadius.circular(2)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_longDate(day), style: Pal.serif(size: 19)),
                  Text(
                    meetings.isEmpty && tasks.isEmpty && programmes.isEmpty
                        ? tr('Nothing on this day')
                        : [
                            if (meetings.isNotEmpty) tr(meetings.length == 1 ? '1 meeting' : '${meetings.length} meetings'),
                            if (tasks.isNotEmpty) tr(tasks.length == 1 ? '1 task due' : '${tasks.length} tasks due'),
                            if (programmes.isNotEmpty) '${programmes.length} ${tr('DYFI / SFI')}',
                          ].join(' · '),
                    style: const TextStyle(color: Pal.muted, fontSize: 12.5),
                  ),
                ],
              ),
            ),
            if (_sameDay(day, today))
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(color: Pal.redSoft, borderRadius: BorderRadius.circular(20)),
                child: const Text('Today', style: TextStyle(color: Pal.red, fontWeight: FontWeight.w600, fontSize: 12)),
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (meetings.isNotEmpty) ...[
          _MeetingGroup(meetings: meetings, replies: _replies),
          const SizedBox(height: 10),
        ],
        for (final a in tasks)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: ActionTile(action: a, showCommittee: true),
          ),
        for (final p in programmes)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              children: [
                Container(
                  width: 4,
                  height: 46,
                  decoration: BoxDecoration(color: orgColor(p.orgId), borderRadius: BorderRadius.circular(2)),
                ),
                const SizedBox(width: 8),
                Expanded(child: ProgrammeRow(programme: p, unitId: '')),
              ],
            ),
          ),
        if (meetings.isEmpty && tasks.isEmpty && programmes.isEmpty)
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
                    label: const Text('New meeting on this day'),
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

// --------------------------------------------------------------- list

/// Coming up | Needs minutes | Held: words with a small count, and a red
/// line under the one chosen.
class _Tabs extends StatelessWidget {
  const _Tabs({required this.tab, required this.counts, required this.onTab});

  final _Tab tab;
  final Map<_Tab, int> counts;
  final ValueChanged<_Tab> onTab;

  @override
  Widget build(BuildContext context) {
    Widget seg(_Tab t, String label) {
      final on = tab == t;
      final n = counts[t] ?? 0;
      final alert = t == _Tab.minutes && n > 0;
      return Expanded(
        flex: tr(label).length.clamp(8, 14),
        child: Semantics(
          button: true,
          selected: on,
          child: InkWell(
            onTap: () {
              HapticFeedback.selectionClick();
              onTab(t);
            },
            child: SizedBox(
              height: 46,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(label,
                            style: TextStyle(
                              color: on ? Pal.ink : Pal.muted,
                              fontSize: 14,
                              fontWeight: on ? FontWeight.w600 : FontWeight.w500,
                            )),
                        const SizedBox(width: 6),
                        Container(
                          constraints: const BoxConstraints(minWidth: 22),
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                          decoration: BoxDecoration(
                            color: alert ? Pal.red : (on ? Pal.redSoft : OrgColors.fill),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text('$n',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: alert ? Colors.white : (on ? Pal.red : Pal.muted),
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              )),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    height: 2.5,
                    margin: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: on ? Pal.red : Colors.transparent,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return DecoratedBox(
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Pal.line, width: 1))),
      child: Row(
        children: [
          seg(_Tab.coming, 'Coming up'),
          seg(_Tab.minutes, 'Needs minutes'),
          seg(_Tab.held, 'Held'),
        ],
      ),
    );
  }
}

/// A small switch: only the signed-in committee's own meetings.
class _OnlyOurs extends StatelessWidget {
  const _OnlyOurs({required this.on, required this.onTap});

  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: on,
        child: InkWell(
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          borderRadius: BorderRadius.circular(20),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: const EdgeInsets.fromLTRB(10, 6, 12, 6),
            decoration: BoxDecoration(
              color: on ? Pal.red : Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: on ? Pal.red : Pal.line),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(on ? Icons.check_rounded : Icons.filter_list_rounded, size: 16, color: on ? Colors.white : Pal.inkSoft),
                const SizedBox(width: 5),
                Text('Our committee only',
                    style: TextStyle(color: on ? Colors.white : Pal.inkSoft, fontSize: 12.5, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
        ),
      );
}

/// The next meeting, like the card on Home: white, a faint drawing and a
/// red sweep in the corner, with how long until it starts.
class _NextHero extends StatelessWidget {
  const _NextHero({required this.meeting, this.reply});

  final Meeting meeting;
  final MeetingReply? reply;

  String _until(DateTime d) {
    final days = daysFromToday(d);
    if (days > 0) return relativeDay(d);
    final left = d.difference(DateTime.now());
    if (left.isNegative) return tr('Now');
    if (left.inHours >= 1) return tr('In ${left.inHours} h');
    return tr('In ${left.inMinutes} min');
  }

  @override
  Widget build(BuildContext context) {
    final m = meeting;
    final unit = OrgRepository.instance.unit(m.unitId);
    final d = m.startsAt;
    final usual = {'${unit.level.title} meeting', tr('${unit.level.title} meeting')};
    final ml = AppLanguage.instance.isMalayalam;
    Widget line(IconData icon, String text) => Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(padding: const EdgeInsets.only(top: 1), child: Icon(icon, size: 15, color: Pal.inkSoft)),
              const SizedBox(width: 8),
              Expanded(child: Text(text, style: const TextStyle(color: Pal.inkSoft, fontSize: 13, height: 1.35))),
            ],
          ),
        );
    return PaperCard(
      onTap: () => openMeeting(context, m.id),
      padding: EdgeInsets.zero,
      child: Stack(
        children: [
          Positioned(
            right: 6,
            bottom: 0,
            width: 104,
            child: Opacity(opacity: 0.30, child: Image.asset('assets/images/home/study_sketch.webp')),
          ),
          const Positioned(right: 0, bottom: 0, width: 90, height: 16, child: CustomPaint(painter: _CornerSweep())),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 14, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(ml ? tr('Next meeting') : 'NEXT MEETING',
                          maxLines: 1,
                          style: ml
                              ? const TextStyle(color: Pal.inkSoft, fontSize: 12.5, fontWeight: FontWeight.w600)
                              : Pal.eyebrow(color: Pal.inkSoft, size: 10.5)),
                    const SizedBox(width: 8),
                    Container(width: 4, height: 4, decoration: const BoxDecoration(shape: BoxShape.circle, color: Pal.red)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(_until(d),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Pal.red, fontSize: 14, fontWeight: FontWeight.w600)),
                    ),
                    Container(
                      width: 32,
                      height: 32,
                      decoration: const BoxDecoration(shape: BoxShape.circle, color: Pal.redSoft),
                      child: const Icon(Icons.arrow_forward_rounded, size: 18, color: Pal.red),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                IntrinsicHeight(
                  child: Row(
                    children: [
                      SizedBox(
                        width: 52,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(monthShort(d).toUpperCase(), style: Pal.eyebrow(color: Pal.red, size: 11)),
                            Text('${d.day}', style: Pal.serif(size: 30, weight: FontWeight.w600, height: 1.1)),
                            Text(weekdayShort(d), style: const TextStyle(color: Pal.inkSoft, fontSize: 12)),
                          ],
                        ),
                      ),
                      Container(width: 0.8, margin: const EdgeInsets.symmetric(horizontal: 16), color: Pal.line),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(tr(unit.name), style: Pal.serif(size: 18, weight: FontWeight.w600, height: 1.25)),
                            if (m.isGeneralBody)
                              const Text('General body',
                                  style: TextStyle(color: _gbColor, fontSize: 12.5, fontWeight: FontWeight.w600))
                            else if (!usual.contains(m.title))
                              Text(m.title, style: const TextStyle(color: Pal.muted, fontSize: 12.5)),
                            line(Icons.schedule_rounded, formatTime(d)),
                            if (m.venue.isNotEmpty) line(Icons.location_on_outlined, tr(m.venue)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Icon(
                      reply == null
                          ? Icons.list_alt_rounded
                          : reply!.coming
                              ? Icons.check_circle_rounded
                              : Icons.event_busy_rounded,
                      size: 16,
                      color: reply == null ? Pal.muted : (reply!.coming ? OrgColors.success : OrgColors.warning),
                    ),
                    const SizedBox(width: 7),
                    Flexible(
                      child: Text(
                        reply == null
                            ? tr('${m.agenda.length} points on the agenda')
                            : reply!.coming
                                ? tr('You are coming')
                                : tr('You can’t attend'),
                        style: TextStyle(
                          color: reply == null ? Pal.muted : (reply!.coming ? OrgColors.success : OrgColors.warning),
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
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

/// A short red sweep along the bottom-right corner of a card.
class _CornerSweep extends CustomPainter {
  const _CornerSweep();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final path = Path()
      ..moveTo(0, h)
      ..cubicTo(w * 0.45, h * 0.9, w * 0.75, h * 0.55, w, 0)
      ..lineTo(w, h)
      ..close();
    canvas.drawPath(
      path,
      Paint()..shader = const LinearGradient(colors: [Color(0x00B3121B), Pal.red]).createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(_CornerSweep oldDelegate) => false;
}

/// Meetings in one white card, a thin line between them.
class _MeetingGroup extends StatelessWidget {
  const _MeetingGroup({required this.meetings, required this.replies});

  final List<Meeting> meetings;
  final Map<String, MeetingReply> replies;

  @override
  Widget build(BuildContext context) => OrgCard(
        padding: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, m) in meetings.indexed) ...[
              if (i > 0) const Divider(height: 1, thickness: 0.6, indent: 16, endIndent: 16, color: OrgColors.line),
              _MeetingRow(meeting: m, reply: replies[m.id]),
            ],
          ],
        ),
      );
}

/// Date, whose meeting, when and where, and one line on how it stands.
class _MeetingRow extends StatelessWidget {
  const _MeetingRow({required this.meeting, this.reply});

  final Meeting meeting;
  final MeetingReply? reply;

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final m = meeting;
    final unit = repo.unit(m.unitId);
    final d = m.startsAt;
    // "Area Committee meeting" says nothing the name does not say.
    final usual = {'${unit.level.title} meeting', tr('${unit.level.title} meeting')};
    final venue = m.venue == '${unit.name} office' ? 'Committee office' : m.venue;
    final tasks = repo.decisionProgress(m.id);
    final (String status, Color color) = m.isHeld
        ? ([
            if (m.attendanceMarked && m.invitedCount > 0)
              '${m.presentCount} ${tr('of')} ${m.invitedCount} ${tr('present')}'
            else
              tr('Attendance is not marked'),
            if (tasks.total > 0) tr('${tasks.done} of ${tasks.total} tasks done'),
          ].join(' · '), Pal.muted)
        : daysFromToday(d) < 0
            ? (tr('Minutes not written yet'), Pal.red)
            : reply == null
                ? ('', Pal.muted)
                : reply!.coming
                    ? (tr('You are coming'), OrgColors.success)
                    : (tr('You can’t attend'), OrgColors.warning);
    return InkWell(
      onTap: () => openMeeting(context, m.id),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 14, 10, 14),
        child: IntrinsicHeight(
          child: Row(
            children: [
              SizedBox(
                width: 46,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(monthShort(d).toUpperCase(), style: Pal.eyebrow(color: Pal.red, size: 10.5)),
                    Text('${d.day}', style: Pal.serif(size: 25, weight: FontWeight.w600, height: 1.1)),
                    Text(weekdayShort(d), style: const TextStyle(color: Pal.muted, fontSize: 11.5)),
                  ],
                ),
              ),
              Container(width: 0.8, margin: const EdgeInsets.symmetric(horizontal: 13), color: Pal.line),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(unit.name,
                        style: const TextStyle(color: Pal.ink, fontSize: 15, fontWeight: FontWeight.w600, height: 1.3)),
                    if (m.isGeneralBody)
                      const Text('General body',
                          style: TextStyle(color: _gbColor, fontSize: 12.5, fontWeight: FontWeight.w600, height: 1.4))
                    else if (!usual.contains(m.title))
                      Text(m.title, style: const TextStyle(color: Pal.inkSoft, fontSize: 12.5, height: 1.4)),
                    const SizedBox(height: 2),
                    Text([formatTime(d), if (venue.isNotEmpty) tr(venue)].join(' · '),
                        style: const TextStyle(color: Pal.muted, fontSize: 12.5, height: 1.4)),
                    if (status.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(status,
                          style: TextStyle(
                              color: color,
                              fontSize: 12.5,
                              height: 1.4,
                              fontWeight: color == Pal.muted ? FontWeight.w400 : FontWeight.w600)),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 4),
              const Icon(Icons.chevron_right_rounded, color: Pal.muted),
            ],
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------ calendar

/// The month calendar of the Meetings screen, for other screens (the DYFI /
/// SFI programmes).
class MonthCalendarView extends StatelessWidget {
  const MonthCalendarView({
    super.key,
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

  @override
  Widget build(BuildContext context) => _MonthCalendar(
        month: month,
        selected: selected,
        today: today,
        marks: marks,
        onMonth: onMonth,
        onSelect: onSelect,
        onToday: onToday,
      );
}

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
                      style: Pal.serif(size: 20, weight: FontWeight.w600),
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
                            fontWeight: FontWeight.w600,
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
                  fontWeight: isToday || isSelected ? FontWeight.w700 : FontWeight.w500,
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
  const _Legend({this.massOrgs = false});

  /// DYFI / SFI programmes appear in this calendar.
  final bool massOrgs;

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
        if (massOrgs) item(_massOrgColor, 'DYFI / SFI'),
      ],
    );
  }
}
