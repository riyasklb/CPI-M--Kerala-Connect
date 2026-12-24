import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../../home/party_style.dart' show Pal;
import '../../l10n/l10n.dart';
import '../data/org_models.dart';
import '../data/org_repository.dart';
import '../org_ui.dart';
import '../utils/org_format.dart';
import 'record_minutes_screen.dart' show AgendaNumber;

/// Calls a meeting on one page, top to bottom: what kind, when, where, what
/// to discuss. Dates, times and common agenda points are a tap each, and a
/// card at the end says who will be told. Saving shows "Meeting called";
/// pops with the meeting when the secretary chooses to open it.
class NewMeetingScreen extends StatefulWidget {
  const NewMeetingScreen({super.key, required this.unit, this.date});

  final OrgUnit unit;

  /// The day to start on (from the calendar); a week from today otherwise.
  final DateTime? date;

  @override
  State<NewMeetingScreen> createState() => _NewMeetingScreenState();
}

class _NewMeetingScreenState extends State<NewMeetingScreen> {
  MeetingKind _kind = MeetingKind.committee;
  late final _title = TextEditingController(text: tr('${widget.unit.level.title} meeting'));
  late final _venue = TextEditingController(text: defaultVenueFor(widget.unit));
  final List<TextEditingController> _agenda = [TextEditingController()];
  late DateTime _date = widget.date ?? dateOnly(DateTime.now()).add(const Duration(days: 7));
  TimeOfDay _time = const TimeOfDay(hour: 17, minute: 0);
  final _days = ScrollController();
  bool _saving = false;

  static const _times = [
    TimeOfDay(hour: 10, minute: 0),
    TimeOfDay(hour: 15, minute: 0),
    TimeOfDay(hour: 17, minute: 0),
    TimeOfDay(hour: 19, minute: 0),
  ];

  bool get _canCallGeneralBody => widget.unit.level == OrgLevel.local;

  @override
  void initState() {
    super.initState();
    // Show the chosen day in the strip.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final i = _date.difference(dateOnly(DateTime.now())).inDays;
      if (_days.hasClients && i > 3) {
        _days.jumpTo(((i - 3) * 64.0).clamp(0, _days.position.maxScrollExtent));
      }
    });
  }

  @override
  void dispose() {
    _title.dispose();
    _venue.dispose();
    _days.dispose();
    for (final c in _agenda) {
      c.dispose();
    }
    super.dispose();
  }

  int _invitedFor(MeetingKind k) {
    final repo = OrgRepository.instance;
    if (k == MeetingKind.generalBody) return repo.membersHomedWithin(widget.unit.id, activeOnly: true).length;
    return widget.unit.seats.where((s) => repo.member(s.memberId).isActive).length;
  }

  void _setKind(MeetingKind k) {
    HapticFeedback.selectionClick();
    setState(() {
      _kind = k;
      _title.text = k == MeetingKind.generalBody ? tr('General body') : tr('${widget.unit.level.title} meeting');
    });
  }

  /// Days this committee already meets: a dot in the strip, to avoid a clash.
  Set<DateTime> get _busy => {
        for (final m in OrgRepository.instance.meetingsBetween(DateTime.now(), DateTime.now().add(const Duration(days: 60))))
          if (m.unitId == widget.unit.id) dateOnly(m.startsAt),
      };

  List<String> get _suggestions {
    final level = widget.unit.level;
    final all = _kind == MeetingKind.generalBody
        ? const ['Report from the Local Committee', 'Membership renewal', 'Fund collection', 'Upcoming programmes']
        : [
            if (level.below != null) 'Reports from the committees below' else 'Report from the committee above',
            'Membership renewal',
            'Fund collection',
            'House visits',
            'Local issues to take up',
            'Upcoming programmes',
          ];
    final have = {for (final c in _agenda) c.text.trim()};
    return [for (final a in all) if (!have.contains(tr(a))) a];
  }

  void _addPoint(String point) => setState(() {
        HapticFeedback.selectionClick();
        final empty = _agenda.where((c) => c.text.trim().isEmpty).firstOrNull;
        if (empty != null) {
          empty.text = tr(point);
        } else {
          _agenda.add(TextEditingController(text: tr(point)));
        }
      });

  Future<void> _otherDate() async {
    final today = dateOnly(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: _date.isBefore(today) ? today : _date,
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _otherTime() async {
    final picked = await showTimePicker(context: context, initialTime: _time);
    if (picked != null) setState(() => _time = picked);
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    final agenda = _agenda.map((c) => c.text.trim()).where((t) => t.isNotEmpty).toList();
    final venue = _venue.text.trim();
    final title = _title.text.trim();
    final meeting = OrgRepository.instance.scheduleMeeting(
      unitId: widget.unit.id,
      title: title.isEmpty
          ? (_kind == MeetingKind.generalBody ? tr('General body') : tr('${widget.unit.level.title} meeting'))
          : title,
      startsAt: DateTime(_date.year, _date.month, _date.day, _time.hour, _time.minute),
      venue: venue.isEmpty ? 'To be announced' : venue,
      agenda: agenda.isEmpty ? ['Agenda to be circulated'] : agenda,
      kind: _kind,
    );
    HapticFeedback.mediumImpact();
    final open = await showModalBottomSheet<bool>(
      context: context,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      builder: (_) => _CalledSheet(meeting: meeting, invited: _invitedFor(_kind)),
    );
    if (mounted) Navigator.of(context).pop(open == true ? meeting : null);
  }

  @override
  Widget build(BuildContext context) {
    final general = _kind == MeetingKind.generalBody;
    final invited = _invitedFor(_kind);
    final today = dateOnly(DateTime.now());
    final busy = _busy;
    final when = DateTime(_date.year, _date.month, _date.day, _time.hour, _time.minute);
    final otherTime = !_times.contains(_time);
    return Scaffold(
      backgroundColor: OrgColors.background,
      appBar: AppBar(
        backgroundColor: OrgColors.background,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          tooltip: tr('Close'),
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.close_rounded),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Call a meeting', style: Pal.serif(size: 19, weight: FontWeight.w600)),
            Text(widget.unit.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontFamily: Pal.sansFont,
                    fontFamilyFallback: Pal.sansFallback,
                    color: OrgColors.muted,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w400)),
          ],
        ),
      ),
      body: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          if (_canCallGeneralBody) ...[
            const _Heading(number: 1, title: 'What kind of meeting?'),
            Row(
              children: [
                for (final k in MeetingKind.values) ...[
                  if (k != MeetingKind.values.first) const SizedBox(width: 10),
                  Expanded(
                    child: _KindCard(
                      icon: k == MeetingKind.generalBody ? Icons.groups_rounded : Icons.account_tree_rounded,
                      title: k == MeetingKind.generalBody ? 'General body' : 'Committee meeting',
                      detail: k == MeetingKind.generalBody
                          ? tr('All ${_invitedFor(k)} members of the branches')
                          : tr('${_invitedFor(k)} committee members'),
                      selected: _kind == k,
                      onTap: () => _setKind(k),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 26),
          ],
          _Heading(number: _canCallGeneralBody ? 2 : 1, title: 'When?'),
          SizedBox(
            height: 82,
            child: ListView(
              controller: _days,
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              children: [
                for (var i = 0; i < 21; i++)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: _DayCard(
                      day: today.add(Duration(days: i)),
                      label: i == 0 ? 'Today' : (i == 1 ? 'Tomorrow' : null),
                      selected: dateOnly(_date) == today.add(Duration(days: i)),
                      busy: busy.contains(today.add(Duration(days: i))),
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _date = today.add(Duration(days: i)));
                      },
                    ),
                  ),
                _DayCard(
                  day: _date,
                  other: true,
                  selected: _date.difference(today).inDays >= 21,
                  onTap: _otherDate,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final t in _times)
                _Pill(
                  label: t.format(context),
                  selected: _time == t,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() => _time = t);
                  },
                ),
              _Pill(
                label: otherTime ? _time.format(context) : tr('Other time'),
                icon: Icons.schedule_rounded,
                selected: otherTime,
                onTap: _otherTime,
              ),
            ],
          ),
          if (busy.contains(dateOnly(_date))) ...[
            const SizedBox(height: 10),
            const Row(
              children: [
                Icon(Icons.info_outline_rounded, size: 16, color: OrgColors.warning),
                SizedBox(width: 6),
                Expanded(
                  child: Text('This committee already has a meeting on this day.',
                      style: TextStyle(color: OrgColors.warning, fontSize: 12.5, fontWeight: FontWeight.w600)),
                ),
              ],
            ),
          ],
          const SizedBox(height: 26),
          _Heading(number: _canCallGeneralBody ? 3 : 2, title: 'Where?'),
          TextField(
            controller: _venue,
            textCapitalization: TextCapitalization.sentences,
            decoration: orgInput('Venue', icon: Icons.place_outlined),
          ),
          const SizedBox(height: 26),
          _Heading(number: _canCallGeneralBody ? 4 : 3, title: 'What will you discuss?'),
          for (final (i, c) in _agenda.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  AgendaNumber(i + 1),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: c,
                      textCapitalization: TextCapitalization.sentences,
                      onChanged: (_) => setState(() {}),
                      decoration: orgInput(i == 0 ? 'First point' : 'Point ${i + 1}'),
                    ),
                  ),
                  if (_agenda.length > 1)
                    IconButton(
                      tooltip: tr('Remove'),
                      onPressed: () => setState(() => _agenda.removeAt(i).dispose()),
                      icon: const Icon(Icons.close_rounded, color: OrgColors.muted, size: 20),
                    ),
                ],
              ),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => setState(() => _agenda.add(TextEditingController())),
              style: TextButton.styleFrom(foregroundColor: OrgColors.brandRed),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Add a point', style: TextStyle(fontWeight: FontWeight.w600)),
            ),
          ),
          if (_suggestions.isNotEmpty) ...[
            const SizedBox(height: 2),
            const Text('Or tap one to add it', style: TextStyle(color: OrgColors.muted, fontSize: 12.5)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [for (final a in _suggestions) _Pill(label: a, icon: Icons.add_rounded, onTap: () => _addPoint(a))],
            ),
          ],
          const SizedBox(height: 26),
          TextField(
            controller: _title,
            textCapitalization: TextCapitalization.sentences,
            decoration: orgInput('Title', icon: Icons.title_rounded),
          ),
          const SizedBox(height: 22),
          // What will happen, in one card.
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFFFDF4F1),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0xFFF2D9D3)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('When you call it', style: Pal.serif(size: 16, weight: FontWeight.w600)),
                const SizedBox(height: 10),
                _Will(
                  icon: Icons.notifications_active_rounded,
                  text: general
                      ? tr('$invited members of every branch get a notice now')
                      : tr('$invited committee members get a notice now'),
                ),
                _Will(
                  icon: Icons.alarm_rounded,
                  text: tr('Reminders the evening before (6 pm) and that morning (7 am)'),
                ),
                _Will(
                  icon: Icons.event_available_rounded,
                  text: tr('Each person can answer "Coming" or "Can’t attend"'),
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${weekdayShort(when)}, ${formatDayMonth(when)} · ${formatTime(when)}',
              textAlign: TextAlign.center,
              style: const TextStyle(color: OrgColors.text, fontSize: 13.5, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              style: orgFilledButton,
              icon: const Icon(Icons.campaign_rounded),
              label: Text(general ? 'Call the general body' : 'Call the meeting'),
            ),
          ],
        ),
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading({required this.number, required this.title});

  final int number;
  final String title;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(
          children: [
            Container(
              width: 26,
              height: 26,
              alignment: Alignment.center,
              decoration: const BoxDecoration(color: OrgColors.brandRed, shape: BoxShape.circle),
              child: Text('$number', style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700)),
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(title, style: Pal.serif(size: 19, weight: FontWeight.w600))),
          ],
        ),
      );
}

const _tint = Color(0xFFFDF1EF);

class _KindCard extends StatelessWidget {
  const _KindCard({
    required this.icon,
    required this.title,
    required this.detail,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String detail;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: selected,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
            decoration: BoxDecoration(
              color: selected ? _tint : Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: selected ? OrgColors.brandRed : OrgColors.line, width: selected ? 1.6 : 1.2),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: selected ? OrgColors.brandRed : const Color(0xFFF7E3DF),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(icon, size: 19, color: selected ? Colors.white : OrgColors.brandRed),
                    ),
                    const Spacer(),
                    Icon(selected ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                        size: 21, color: selected ? OrgColors.brandRed : OrgColors.line),
                  ],
                ),
                const SizedBox(height: 10),
                Text(title, style: const TextStyle(color: OrgColors.text, fontSize: 14.5, fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(detail, style: const TextStyle(color: OrgColors.muted, fontSize: 12, height: 1.35)),
              ],
            ),
          ),
        ),
      );
}

class _DayCard extends StatelessWidget {
  const _DayCard({
    required this.day,
    required this.selected,
    required this.onTap,
    this.label,
    this.busy = false,
    this.other = false,
  });

  final DateTime day;
  final String? label;
  final bool selected;
  final bool busy;

  /// "Other date": opens the calendar; shows the date once one is picked.
  final bool other;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? Colors.white : OrgColors.text;
    final sub = selected ? Colors.white.withValues(alpha: 0.85) : OrgColors.muted;
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          width: other && !selected ? 80 : 56,
          decoration: BoxDecoration(
            color: selected ? OrgColors.brandRed : Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: selected ? OrgColors.brandRed : OrgColors.line, width: 1.2),
            boxShadow: selected
                ? [BoxShadow(color: OrgColors.brandRed.withValues(alpha: 0.25), blurRadius: 12, offset: const Offset(0, 5))]
                : null,
          ),
          child: other && !selected
              ? Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.calendar_month_rounded, color: OrgColors.brandRed, size: 22),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Other date',
                          style: const TextStyle(color: OrgColors.brandRed, fontSize: 11.5, fontWeight: FontWeight.w600)),
                    ),
                  ],
                )
              : Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(label == null ? weekdayShort(day) : tr(label!),
                            style: TextStyle(color: sub, fontSize: 11, fontWeight: FontWeight.w600)),
                      ),
                    ),
                    Text('${day.day}', style: Pal.serif(size: 22, weight: FontWeight.w600, color: fg, height: 1.15)),
                    Text(monthShort(day), style: TextStyle(color: sub, fontSize: 10.5)),
                    const SizedBox(height: 3),
                    Container(
                      width: 5,
                      height: 5,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: busy ? (selected ? Colors.white : OrgColors.warning) : Colors.transparent,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.label, required this.onTap, this.selected = false, this.icon});

  final String label;
  final VoidCallback onTap;
  final bool selected;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
          decoration: BoxDecoration(
            color: selected ? _tint : Colors.white,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: selected ? OrgColors.brandRed : OrgColors.line, width: selected ? 1.4 : 1.1),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 16, color: OrgColors.brandRed),
                const SizedBox(width: 5),
              ],
              Flexible(
                child: Text(label,
                    style: TextStyle(
                      color: selected ? OrgColors.brandRed : OrgColors.text,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    )),
              ),
            ],
          ),
        ),
      );
}

class _Will extends StatelessWidget {
  const _Will({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 18, color: OrgColors.brandRed),
            const SizedBox(width: 10),
            Expanded(child: Text(text, style: const TextStyle(color: OrgColors.text, fontSize: 13.5, height: 1.4))),
          ],
        ),
      );
}

/// "Meeting called", with a tick that pops in.
class _CalledSheet extends StatelessWidget {
  const _CalledSheet({required this.meeting, required this.invited});

  final Meeting meeting;
  final int invited;

  @override
  Widget build(BuildContext context) {
    final m = meeting;
    final calm = MediaQuery.disableAnimationsOf(context);
    return Container(
      margin: const EdgeInsets.all(12),
      padding: EdgeInsets.fromLTRB(22, 26, 22, 18 + MediaQuery.paddingOf(context).bottom * 0.5),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(28)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: calm ? 1 : 0, end: 1),
              duration: const Duration(milliseconds: 650),
              curve: Curves.elasticOut,
              builder: (_, v, child) => Transform.scale(scale: v, child: child),
              child: Container(
                width: 76,
                height: 76,
                decoration: BoxDecoration(
                  color: OrgColors.success,
                  shape: BoxShape.circle,
                  boxShadow: [BoxShadow(color: OrgColors.success.withValues(alpha: 0.3), blurRadius: 20, offset: const Offset(0, 8))],
                ),
                child: const Icon(Icons.check_rounded, color: Colors.white, size: 44),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(m.isGeneralBody ? 'General body called' : 'Meeting called',
              textAlign: TextAlign.center, style: Pal.serif(size: 24, weight: FontWeight.w600)),
          const SizedBox(height: 6),
          Text(
            tr('$invited people have been told. Reminders go out the evening before and that morning.'),
            textAlign: TextAlign.center,
            style: const TextStyle(color: OrgColors.muted, fontSize: 13.5, height: 1.4),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(color: OrgColors.fill, borderRadius: BorderRadius.circular(16)),
            child: Row(
              children: [
                SizedBox(
                  width: 44,
                  child: Column(
                    children: [
                      Text(monthShort(m.startsAt).toUpperCase(), style: Pal.eyebrow(color: Pal.red, size: 10.5)),
                      Text('${m.startsAt.day}', style: Pal.serif(size: 24, weight: FontWeight.w600, height: 1.1)),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${weekdayShort(m.startsAt)} · ${formatTime(m.startsAt)}',
                          style: const TextStyle(color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w600)),
                      Text(m.venue, style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: orgFilledButton,
            child: const Text('Open the meeting'),
          ),
          const SizedBox(height: 6),
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            style: TextButton.styleFrom(foregroundColor: OrgColors.muted),
            child: Text(trAs('Done', 'button'), style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }
}
