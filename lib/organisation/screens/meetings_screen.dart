import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../data/org_models.dart';
import '../data/org_repository.dart';
import '../data/org_session.dart';
import '../org_forms.dart';
import '../org_routes.dart';
import '../org_tiles.dart';
import '../org_ui.dart';
import '../widgets/meeting_attendance.dart' show isCalledTo;
import '../utils/org_format.dart';
import '../widgets/org_visuals.dart';
import '../widgets/page_header.dart';
import '../../l10n/l10n.dart';

/// Meetings tab: every meeting in the signed-in committee and below it.
class OrgMeetingsScreen extends StatefulWidget {
  const OrgMeetingsScreen({super.key});

  @override
  State<OrgMeetingsScreen> createState() => _OrgMeetingsScreenState();
}

class _OrgMeetingsScreenState extends State<OrgMeetingsScreen> {
  DateTime? _day;
  bool _held = false;

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  static String _upcomingGroup(DateTime d) {
    final n = daysFromToday(d);
    if (n <= 0) return 'Today';
    if (n == 1) return 'Tomorrow';
    if (n <= 7) return 'This week';
    return 'Later';
  }

  Future<void> _schedule() async {
    final meeting = await showScheduleMeetingSheet(context, OrgSession.instance.unit);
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
          final upcoming = repo
              .upcomingMeetings()
              .where((m) => (session.canSee(m.unitId) || isCalledTo(m)) && daysFromToday(m.startsAt) >= 0)
              .toList();
          // My task deadlines in the next two weeks sit in the same calendar.
          final myTasks = session.memberId == null
              ? <ActionItem>[]
              : (repo
                  .actionsAssignedTo(session.memberId!)
                  .where((a) => !a.isDone && daysFromToday(a.due) >= 0 && daysFromToday(a.due) < 14)
                  .toList()
                ..sort((a, b) => a.due.compareTo(b.due)));
          final held = repo.heldMeetingsWithin(unit.id);
          // Meetings that have taken place but have no minutes yet come first.
          final awaiting = repo.awaitingMinutesWithin(unit.id);
          final today = dateOnly(DateTime.now());
          final days = [
            for (var i = 0; i < 14; i++) DateTime(today.year, today.month, today.day + i),
          ];
          final selected = _day;
          final shown = _held
              ? held
              : selected == null
                  ? [...awaiting, ...upcoming]
                  : upcoming.where((m) => _sameDay(m.startsAt, selected)).toList();

          final list = <Widget>[];
          String? lastGroup;
          var step = 0;
          for (final m in shown) {
            final group = _held
                ? '${monthShort(m.startsAt)} ${m.startsAt.year}'
                : daysFromToday(m.startsAt) < 0
                    ? 'Awaiting minutes'
                    : _upcomingGroup(m.startsAt);
            if (group != lastGroup) {
              list.add(Padding(
                padding: const EdgeInsets.only(top: 10, bottom: 8),
                child: Text(
                  tr(group).toUpperCase(),
                  style: const TextStyle(
                    color: OrgColors.muted,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                  ),
                ),
              ));
              lastGroup = group;
            }
            list.add(FadeSlideIn(
              index: step++,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: MeetingTile(meeting: m, showCommittee: true),
              ),
            ));
          }

          return ListView(
            key: ValueKey('${unit.id}-$_held-$selected'),
            padding: const EdgeInsets.only(bottom: 130),
            children: [
              OrgPageHeader(
                title: 'Meetings',
                subtitle: '${upcoming.length} coming up · ${scopeName(unit)}',
                icon: Icons.event_note_rounded,
                bottom: _DayStrip(
                  days: days,
                  selected: selected,
                  countOn: (d) =>
                      upcoming.where((m) => _sameDay(m.startsAt, d)).length +
                      myTasks.where((a) => _sameDay(a.due, d)).length,
                  onSelect: (d) => setState(() {
                    _held = false;
                    _day = selected != null && _sameDay(selected, d) ? null : d;
                  }),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    PillToggle(
                      labels: [
                        'Upcoming ${upcoming.length + awaiting.length}',
                        'Held ${held.length}',
                      ],
                      index: _held ? 1 : 0,
                      onChanged: (i) => setState(() {
                        _held = i == 1;
                        _day = null;
                      }),
                    ),
                    if (session.isSecretary) ...[
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: _schedule,
                      style: orgFilledButton,
                      icon: const Icon(Icons.add_rounded),
                      label: Text(
                        unit.level == OrgLevel.branch
                            ? 'Schedule a branch meeting'
                            : unit.level == OrgLevel.local
                                ? 'Schedule a meeting or general body'
                                : 'Schedule a committee meeting',
                      ),
                    ),
                    ],
                    if (selected != null && !_held)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Showing ${formatDate(selected)}',
                                style: const TextStyle(
                                  color: OrgColors.text,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: () => setState(() => _day = null),
                              style: TextButton.styleFrom(foregroundColor: OrgColors.brandRed),
                              child: const Text('Show all'),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 4),
                    if (!_held)
                      for (final (i, a) in myTasks
                          .where((a) => selected == null || _sameDay(a.due, selected))
                          .indexed) ...[
                        if (i == 0)
                          Padding(
                            padding: const EdgeInsets.only(top: 10, bottom: 8),
                            child: Text(
                              tr('My task deadlines').toUpperCase(),
                              style: const TextStyle(
                                color: OrgColors.warning,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.8,
                              ),
                            ),
                          ),
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: ActionTile(action: a, showCommittee: true),
                        ),
                      ],
                    if (shown.isEmpty)
                      EmptyHint(
                        icon: Icons.event_busy_rounded,
                        message: _held
                            ? 'No meetings held yet.'
                            : selected == null
                                ? 'No meetings coming up.'
                                : 'No meetings on this day.',
                      )
                    else
                      ...list,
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

/// Two weeks of days; a dot under each meeting. Tap a day to filter.
class _DayStrip extends StatelessWidget {
  const _DayStrip({
    required this.days,
    required this.selected,
    required this.countOn,
    required this.onSelect,
  });

  final List<DateTime> days;
  final DateTime? selected;
  final int Function(DateTime) countOn;
  final ValueChanged<DateTime> onSelect;

  @override
  Widget build(BuildContext context) {
    final current = selected;
    return SizedBox(
      height: 78,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: days.length,
        separatorBuilder: (context, index) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final d = days[i];
          final isSelected = current != null &&
              current.year == d.year &&
              current.month == d.month &&
              current.day == d.day;
          final count = countOn(d);
          final fg = isSelected ? OrgColors.brandRed : Colors.white;
          return GestureDetector(
            onTap: () => onSelect(d),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 52,
              decoration: BoxDecoration(
                color: isSelected ? Colors.white : Colors.white.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: i == 0
                      ? Colors.white.withValues(alpha: 0.8)
                      : Colors.white.withValues(alpha: 0.2),
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    i == 0 ? 'Today' : weekdayShort(d),
                    style: TextStyle(
                      color: fg.withValues(alpha: 0.8),
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${d.day}',
                    style: TextStyle(color: fg, fontSize: 19, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var k = 0; k < count.clamp(0, 3); k++)
                        Container(
                          width: 5,
                          height: 5,
                          margin: const EdgeInsets.symmetric(horizontal: 1.5),
                          decoration: BoxDecoration(shape: BoxShape.circle, color: fg),
                        ),
                      if (count == 0) const SizedBox(height: 5),
                    ],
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
