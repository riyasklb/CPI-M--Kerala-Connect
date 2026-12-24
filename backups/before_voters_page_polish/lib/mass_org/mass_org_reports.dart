import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../home/page_bar.dart';
import '../home/party_style.dart';
import '../l10n/l10n.dart';
import '../organisation/org_ui.dart';
import '../organisation/utils/org_format.dart';
import '../organisation/widgets/form_widgets.dart';
import '../organisation/data/org_api.dart' show HealthCounts;
import '../organisation/screens/reports_screen.dart' show pctColor;
import '../organisation/widgets/member_manage.dart' show runMemberAction;
import '../organisation/widgets/report_overview.dart' show AlertCount, HealthBar, NobodyAsking, ReportedCard;
import 'mass_org_committee.dart' show MoUnitCard;
import 'mass_org_media.dart' show MoMediaReport;
import 'mass_org_programmes.dart' show openProgramme;
import 'mass_org_store.dart';

// DYFI / SFI reports, the party way: nobody sends a report.
// - Meetings: everyone starts present; an office-bearer taps the absentees.
// - After a meeting the committee's secretary (or president) writes a short
//   note: how things are going, work done, issues, help needed.
// - Everything else is worked out from what was logged, and committees
//   above (and the party Area Committee) read it down the tree.
// - Alerts only for Serious (every committee above) and help needed (the
//   committee directly above; for a block / area, also the party area).

const Color _amber = Color(0xFFB7791F);

(String, Color, IconData) moodLook(String? mood) => switch (mood) {
      'good' => ('Going well', OrgColors.success, Icons.trending_up_rounded),
      'attention' => ('Needs attention', _amber, Icons.error_outline_rounded),
      'serious' => ('Serious', Pal.red, Icons.warning_amber_rounded),
      _ => ('No note yet', Pal.muted, Icons.remove_rounded),
    };

/// One line for a committee on lists: "Met 8 Dec · Needs attention",
/// "No meeting in 2 months".
(String, Color) noteLine(String unitId) {
  final store = MassOrgStore.instance;
  final last = store.lastMeeting(unitId);
  final note = store.latestNote(unitId);
  if (last == null && note == null) {
    if (store.officeAt(unitId).isEmpty) return (tr('No secretary yet'), Pal.muted);
    return (tr('The committee has not met in 2 months'), Pal.red);
  }
  final when = last?.startsAt ?? note!.createdAt;
  final stale = when.isBefore(DateTime.now().subtract(const Duration(days: 60)));
  if (note == null) {
    return ('${tr('Met')} ${formatDayMonth(when)} · ${tr('No note yet')}', stale ? Pal.red : Pal.muted);
  }
  final (label, color, _) = moodLook(note.mood);
  return ('${tr('Met')} ${formatDayMonth(when)} · ${tr(label)}${note.asksHelp ? ' · ${tr('Help needed')}' : ''}',
      stale ? Pal.red : color);
}

String _ago(DateTime d) {
  final days = DateTime.now().difference(d).inDays;
  if (days <= 0) return tr('today');
  if (days == 1) return tr('yesterday');
  return '$days ${tr('days ago')}';
}

// ------------------------------------------------------- the meeting page

/// On a meeting's page: attendance and the note after the meeting.
class MeetingWork extends StatelessWidget {
  const MeetingWork({super.key, required this.programme});

  final MoProgramme programme;

  @override
  Widget build(BuildContext context) {
    final store = MassOrgStore.instance;
    final p = programme;
    final started = p.startsAt.isBefore(DateTime.now().add(const Duration(hours: 2)));
    if (p.isCancelled || !started) return const SizedBox.shrink();
    final canMark = store.canMark(p.unitId) && p.canMarkNow;
    final note = store.noteFor(p.id);
    final canWrite = store.canWriteNote(p.unitId) && (note == null || note.canChange);
    final pct = p.attendancePct;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const StarTitle('Attendance'),
        const SizedBox(height: 10),
        PaperCard(
          radius: 18,
          onTap: canMark ? () => showOrgSheet<void>(context, _AttendanceSheet(programme: p)) : null,
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: pct == null ? Pal.cream : _pctColor(pct).withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Text(pct == null ? '–' : '$pct%',
                    style: Pal.number(size: 14, color: pct == null ? Pal.muted : _pctColor(pct))),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      p.hasAttendance
                          ? '${p.attended ?? 0} ${tr('of')} ${p.expected} ${tr('came')}'
                          : tr('Attendance not marked'),
                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                    ),
                    Text(
                      p.hasAttendance
                          ? tr(canMark ? 'Tap to see who was away or correct it' : 'Marked by the committee')
                          : tr(canMark ? 'Everyone starts as present. Tap only those who were away.' : 'The committee marks it'),
                      style: const TextStyle(color: Pal.muted, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
              if (canMark) const Icon(Icons.chevron_right_rounded, color: Pal.red),
            ],
          ),
        ),
        const SizedBox(height: 22),
        StarTitle('How things are going', action: note != null && canWrite ? tr('Change') : null,
            onAction: () => showOrgSheet<void>(context, _NoteSheet(programme: p, note: note))),
        const SizedBox(height: 10),
        if (note != null)
          NoteCard(note: note)
        else
          PaperCard(
            radius: 18,
            onTap: canWrite ? () => showOrgSheet<void>(context, _NoteSheet(programme: p)) : null,
            child: Row(
              children: [
                const Icon(Icons.edit_note_rounded, color: Pal.red),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    tr(canWrite
                        ? 'Write a short note after the meeting: how things are going, issues, help needed. Committees above read it.'
                        : 'The secretary writes a short note after the meeting.'),
                    style: const TextStyle(color: Pal.muted, height: 1.4),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

Color _pctColor(int pct) => pct >= 75
    ? OrgColors.success
    : pct >= 50
        ? _amber
        : Pal.red;

/// A meeting note, as read by the committee and those above it.
class NoteCard extends StatelessWidget {
  const NoteCard({super.key, required this.note, this.showCommittee = false});

  final MoNote note;
  final bool showCommittee;

  @override
  Widget build(BuildContext context) {
    final store = MassOrgStore.instance;
    final n = note;
    final (label, color, icon) = moodLook(n.mood);
    final committee = store.hasUnit(n.unitId) ? store.unit(n.unitId).label : '';
    Widget part(String title, String text, {bool strong = false}) => Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tr(title),
                  style: TextStyle(color: strong ? Pal.red : Pal.muted, fontSize: 12, fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(text, style: const TextStyle(height: 1.4)),
            ],
          ),
        );
    return PaperCard(
      radius: 18,
      onTap: showCommittee ? () => openProgramme(context, n.programmeId) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // The day goes under the labels when the words are long (Malayalam).
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 15, color: color),
                    const SizedBox(width: 5),
                    Text(tr(label), style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 12.5)),
                  ],
                ),
              ),
              if (n.asksHelp)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(color: Pal.redSoft, borderRadius: BorderRadius.circular(20)),
                  child: const Text('Help needed', style: TextStyle(color: Pal.red, fontWeight: FontWeight.w700, fontSize: 12.5)),
                ),
              Text(_ago(n.createdAt), style: const TextStyle(color: Pal.muted, fontSize: 12)),
            ],
          ),
          if (showCommittee) ...[
            const SizedBox(height: 8),
            Text(committee, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5)),
          ],
          if (n.full) ...[
            if (n.helpNeeded.isNotEmpty) part('Help needed', n.helpNeeded, strong: true),
            if (n.issues.isNotEmpty) part('Issues', n.issues),
            if (n.workDone.isNotEmpty) part('Work done', n.workDone),
            if (n.writtenBy.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text('${tr('Written by')} ${n.writtenBy} · ${formatDayMonth(n.createdAt)}',
                    style: const TextStyle(color: Pal.muted, fontSize: 12)),
              ),
          ] else
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text('The words are read by the area secretary and the DYFI / SFI in-charge.',
                  style: TextStyle(color: Pal.muted, fontSize: 12.5)),
            ),
        ],
      ),
    );
  }
}

class _AttendanceSheet extends StatefulWidget {
  const _AttendanceSheet({required this.programme});

  final MoProgramme programme;

  @override
  State<_AttendanceSheet> createState() => _AttendanceSheetState();
}

class _AttendanceSheetState extends State<_AttendanceSheet> {
  List<MoAttendee>? _people;
  final Map<String, String> _status = {};
  String? _error;

  @override
  void initState() {
    super.initState();
    MassOrgStore.instance.attendance(widget.programme.id).then((list) {
      if (!mounted) return;
      setState(() {
        _people = list;
        for (final a in list) {
          _status[a.personId] = a.status;
        }
      });
    }, onError: (Object e) {
      if (mounted) setState(() => _error = e.toString());
    });
  }

  String _next(String s) => switch (s) {
        'present' => 'absent',
        'absent' => 'leave',
        _ => 'present',
      };

  Future<void> _save() async {
    final navigator = Navigator.of(context);
    final absent = [for (final e in _status.entries) if (e.value == 'absent') e.key];
    final leave = [for (final e in _status.entries) if (e.value == 'leave') e.key];
    final ok = await runMemberAction(
      context,
      () => MassOrgStore.instance.markAttendance(widget.programme.id, absent: absent, leave: leave),
      done: tr('Attendance saved.'),
    );
    if (ok && mounted) navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.programme;
    final people = _people;
    final away = _status.values.where((s) => s != 'present').length;
    return OrgSheet(
      title: 'Attendance',
      subtitle: '${p.title} · ${formatDayMonth(p.startsAt)}',
      children: [
        if (_error != null)
          Text(_error!, style: const TextStyle(color: Pal.red))
        else if (people == null)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator(color: Pal.red)),
          )
        else ...[
          Text(
            '${people.length - away} ${tr('of')} ${people.length} ${tr('present')} · ${tr('Tap a name: present → absent → on leave')}',
            style: const TextStyle(color: Pal.muted, fontSize: 13),
          ),
          const SizedBox(height: 10),
          for (final a in people)
            _AttendeeRow(
              person: a,
              status: _status[a.personId] ?? 'present',
              onTap: () => setState(() => _status[a.personId] = _next(_status[a.personId] ?? 'present')),
            ),
          const SizedBox(height: 14),
          SendButton(label: 'Save attendance', icon: Icons.check_rounded, ready: true, onPressed: _save),
        ],
      ],
    );
  }
}

class _AttendeeRow extends StatelessWidget {
  const _AttendeeRow({required this.person, required this.status, required this.onTap});

  final MoAttendee person;
  final String status;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final store = MassOrgStore.instance;
    final (label, color, icon) = switch (status) {
      'absent' => ('Absent', Pal.red, Icons.cancel_rounded),
      'leave' => ('On leave', _amber, Icons.schedule_rounded),
      _ => ('Present', OrgColors.success, Icons.check_circle_rounded),
    };
    final role = person.role == 'member' ? '' : tr(MoRoleKind.parse(person.role).label);
    final where = store.hasUnit(person.unitId) ? store.unit(person.unitId).label : '';
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: Row(
          children: [
            Icon(icon, color: color),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(person.name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5)),
                  if (role.isNotEmpty)
                    Text([role, where].where((x) => x.isNotEmpty).join(' · '),
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Pal.muted, fontSize: 12)),
                ],
              ),
            ),
            Text(tr(label), style: TextStyle(color: color, fontWeight: FontWeight.w600, fontSize: 13)),
          ],
        ),
      ),
    );
  }
}

class _NoteSheet extends StatefulWidget {
  const _NoteSheet({required this.programme, this.note});

  final MoProgramme programme;
  final MoNote? note;

  @override
  State<_NoteSheet> createState() => _NoteSheetState();
}

class _NoteSheetState extends State<_NoteSheet> {
  late String? _mood = widget.note?.mood;
  late final _work = TextEditingController(text: widget.note?.workDone ?? '');
  late final _issues = TextEditingController(text: widget.note?.issues ?? '');
  late final _help = TextEditingController(text: widget.note?.helpNeeded ?? '');

  @override
  void dispose() {
    _work.dispose();
    _issues.dispose();
    _help.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final mood = _mood;
    if (mood == null) return;
    final navigator = Navigator.of(context);
    final ok = await runMemberAction(
      context,
      () => MassOrgStore.instance.saveNote(
        widget.programme.id,
        mood: mood,
        work: _work.text.trim(),
        issues: _issues.text.trim(),
        help: _help.text.trim(),
      ),
      done: tr(mood == 'serious' || _help.text.trim().isNotEmpty
          ? 'Saved. The committee above has been told.'
          : 'Saved. Committees above can read it.'),
    );
    if (ok && mounted) navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.programme;
    return OrgSheet(
      title: 'How things are going',
      subtitle: '${p.title} · ${formatDayMonth(p.startsAt)}',
      children: [
        Row(
          children: [
            for (final (i, m) in const ['good', 'attention', 'serious'].indexed) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(child: _MoodChoice(mood: m, selected: _mood == m, onTap: () => setState(() => _mood = m))),
            ],
          ],
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _work,
          maxLength: 500,
          maxLines: 3,
          minLines: 2,
          textCapitalization: TextCapitalization.sentences,
          decoration: orgInput('Work done', icon: Icons.task_alt_rounded),
        ),
        TextField(
          controller: _issues,
          maxLength: 500,
          maxLines: 3,
          minLines: 2,
          textCapitalization: TextCapitalization.sentences,
          decoration: orgInput('Issues in the area', icon: Icons.report_outlined),
        ),
        TextField(
          controller: _help,
          maxLength: 300,
          maxLines: 3,
          minLines: 1,
          textCapitalization: TextCapitalization.sentences,
          onChanged: (_) => setState(() {}),
          decoration: orgInput('Help needed from above (optional)', icon: Icons.support_rounded),
        ),
        const FormNote(
          icon: Icons.notifications_active_outlined,
          text: 'Committees above can read this. Only "Serious" or help needed sends them a notification.',
        ),
        const SizedBox(height: 14),
        SendButton(label: 'Save', icon: Icons.check_rounded, ready: _mood != null, onPressed: _save),
      ],
    );
  }
}

class _MoodChoice extends StatelessWidget {
  const _MoodChoice({required this.mood, required this.selected, required this.onTap});

  final String mood;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (label, color, icon) = moodLook(mood);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
        decoration: BoxDecoration(
          color: selected ? color : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: selected ? color : Pal.line),
        ),
        child: Column(
          children: [
            Icon(icon, color: selected ? Colors.white : color),
            const SizedBox(height: 4),
            Text(
              tr(label),
              textAlign: TextAlign.center,
              style: TextStyle(color: selected ? Colors.white : Pal.ink, fontWeight: FontWeight.w600, fontSize: 12.5),
            ),
          ],
        ),
      ),
    );
  }
}

// --------------------------------------------------------- the Reports page
//
// The same page as the party's Reports: one committee and the ones directly
// below it, level by level down to the unit, with the path on top (Kerala ›
// Malappuram › Edappal) and four tabs: Reports, Attendance, Programmes,
// Members. Tapping a figure compares the committees below by it.

void openMoReports(BuildContext context, String unitId) => Navigator.of(context)
    .push(MaterialPageRoute<void>(builder: (_) => MoReportsScreen(unitId: unitId)));

enum _MoPage {
  reports('Reports'),
  attendance('Attendance'),
  programmes('Programmes'),
  members('Members'),
  media('Media');

  const _MoPage(this.label);
  final String label;
}

enum _MoKind { count, rate }

/// A figure the committees can be compared by.
enum _MoMeasure {
  attendance(_MoPage.attendance, 'Attendance', _MoKind.rate),
  meetings(_MoPage.attendance, 'Meetings held'),
  unmarked(_MoPage.attendance, 'Attendance not marked'),
  programmes(_MoPage.programmes, 'Programmes held'),
  tookPart(_MoPage.programmes, 'Took part'),
  comingUp(_MoPage.programmes, 'Coming up'),
  unitsActive(_MoPage.programmes, 'Units active', _MoKind.rate),
  members(_MoPage.members, 'Members'),
  office(_MoPage.members, 'Office-bearers'),
  units(_MoPage.members, 'Units'),
  noSecretary(_MoPage.members, 'Without a secretary');

  const _MoMeasure(this.page, this.label, [this.kind = _MoKind.count]);
  final _MoPage page;
  final String label;
  final _MoKind kind;

  static _MoMeasure firstOf(_MoPage p) => switch (p) {
        _MoPage.reports || _MoPage.attendance || _MoPage.media => attendance,
        _MoPage.programmes => programmes,
        _MoPage.members => members,
      };

  /// (part, whole) for [unitId] and below. Whole is null for a count.
  (int, int?)? parts(String unitId, int days) {
    final store = MassOrgStore.instance;
    final s = store.statsFor(unitId, days: days);
    return switch (this) {
      attendance => (s.came, s.expected),
      meetings => (s.meetings, null),
      unmarked => (s.meetings - s.meetingsWithAttendance, null),
      programmes => (s.programmes, null),
      tookPart => (s.tookPart, null),
      comingUp => (s.comingUp, null),
      unitsActive => (s.unitsActive, s.unitsTotal),
      members => store.memberCount(unitId) == null ? null : (store.memberCount(unitId)!, null),
      office => (store.officeUnder(unitId).length, null),
      units => (s.unitsTotal, null),
      noSecretary => (store.noSecretaryBelow(unitId).length, null),
    };
  }

  double? value(String unitId, int days) {
    final p = parts(unitId, days);
    if (p == null) return null;
    final (part, whole) = p;
    if (whole == null) return part.toDouble();
    return whole == 0 ? null : part / whole * 100;
  }

  String text(String unitId, int days) {
    final v = value(unitId, days);
    if (v == null) return '–';
    return kind == _MoKind.rate ? '${v.round()}%' : '${v.round()}';
  }

  String? detail(String unitId, int days) {
    if (kind != _MoKind.rate) return null;
    final p = parts(unitId, days);
    if (p == null || p.$2 == null || p.$2 == 0) return null;
    return '${p.$1} / ${p.$2}';
  }
}

enum _MoOrder {
  high('Highest'),
  low('Lowest'),
  name('A to Z');

  const _MoOrder(this.label);
  final String label;
}

String _shortName(MoUnit u) => u.levelKey == 'state'
    ? 'Kerala'
    : u.name.replaceAll(RegExp(r' (State|District|Block|Mekhala|Area|Local) Committee$'), '');

/// Committees and units below [unitId] that are set up (have office-bearers):
/// these are the ones expected to meet and write notes.
List<MoUnit> _setUpBelow(String unitId) {
  final store = MassOrgStore.instance;
  return [for (final u in store.below(unitId)) if (store.officeAt(u.id).isNotEmpty) u];
}

/// How it is going below [unitId], as the party's coloured bar: each
/// committee's latest note in the period.
HealthCounts _health(String unitId, int days) {
  final store = MassOrgStore.instance;
  final list = _setUpBelow(unitId);
  var good = 0, watch = 0, serious = 0, help = 0, reported = 0;
  final from = DateTime.now().subtract(Duration(days: days));
  for (final u in list) {
    final n = store.latestNote(u.id);
    if (n == null || n.createdAt.isBefore(from)) continue;
    reported++;
    if (n.isSerious) {
      serious++;
    } else if (n.mood == 'attention') {
      watch++;
    } else {
      good++;
    }
    if (n.asksHelp) help++;
  }
  final s = store.statsFor(unitId, days: days);
  return HealthCounts(
    units: list.length,
    reported: reported,
    good: good,
    watch: watch,
    serious: serious,
    help: help,
    held: s.meetings,
    attendancePct: s.attendancePct,
  );
}

class MoReportsScreen extends StatefulWidget {
  const MoReportsScreen({super.key, required this.unitId});

  final String unitId;

  @override
  State<MoReportsScreen> createState() => _MoReportsScreenState();
}

class _MoReportsScreenState extends State<MoReportsScreen> {
  late final List<String> _path = [widget.unitId];
  final _scroll = ScrollController();
  _MoPage _page = _MoPage.reports;
  int _days = 30;
  bool _allAttention = false;
  final Map<_MoPage, _MoMeasure> _measure = {for (final p in _MoPage.values) p: _MoMeasure.firstOf(p)};
  _MoOrder _order = _MoOrder.high;

  String get _at => _path.last;
  _MoMeasure get _by => _measure[_page]!;

  /// Read from the party side (not an office-bearer of the organisation).
  bool get _party => !MassOrgStore.instance.seesBelow(widget.unitId);

  /// A unit has nothing below that writes notes: it gets the other tabs.
  /// The party side does not see members, so it has no Members tab.
  List<_MoPage> get _pages {
    final store = MassOrgStore.instance;
    final unit = store.hasUnit(_at) && store.unit(_at).isUnit;
    return [
      for (final p in _MoPage.values)
        if ((p != _MoPage.reports || !unit) && ((p != _MoPage.members && p != _MoPage.media) || !_party)) p,
    ];
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _moved() {
    HapticFeedback.selectionClick();
    _allAttention = false;
    if (!_pages.contains(_page)) _page = _pages.first;
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _goDown(String id) => setState(() {
        _path.add(id);
        _moved();
      });

  void _goUpTo(int index) => setState(() {
        _path.removeRange(index + 1, _path.length);
        _moved();
      });

  void _compare(_MoMeasure m) {
    HapticFeedback.selectionClick();
    setState(() => _measure[_page] = m);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([MassOrgStore.instance, AppLanguage.instance]),
        builder: (context, _) {
          final store = MassOrgStore.instance;
          if (!store.hasUnit(_at)) {
            return Scaffold(backgroundColor: Pal.page, appBar: palAppBar(tr('Reports')));
          }
          final unit = store.unit(_at);
          final pages = _pages;
          return PopScope(
            canPop: _path.length == 1,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop) _goUpTo(_path.length - 2);
            },
            child: Scaffold(
              backgroundColor: Pal.page,
              appBar: palAppBar(
                'Reports',
                subtitle: store.childrenOf(unit.id).isEmpty ? unit.label : tr('${unit.label} and below'),
              ),
              body: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_path.length > 1) ...[
                          _Crumbs(path: [for (final id in _path) store.unit(id)], onTap: _goUpTo),
                          const SizedBox(height: 4),
                        ],
                        LineTabs(
                          labels: [for (final p in pages) p.label],
                          index: pages.indexOf(_page),
                          onTap: (i) {
                            setState(() => _page = pages[i]);
                            if (_scroll.hasClients) _scroll.jumpTo(0);
                          },
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: RefreshIndicator(
                      color: OrgColors.brandRed,
                      onRefresh: store.load,
                      child: ListView(
                        controller: _scroll,
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: EdgeInsets.fromLTRB(16, 14, 16, 32 + MediaQuery.paddingOf(context).bottom),
                        children: [
                          if (_page != _MoPage.members) ...[
                            _Period(value: _days, onChanged: (d) => setState(() => _days = d)),
                            const SizedBox(height: 12),
                          ],
                          ...switch (_page) {
                            _MoPage.reports => _reportsPage(unit),
                            _MoPage.attendance => _attendancePage(unit),
                            _MoPage.programmes => _programmesPage(unit),
                            _MoPage.members => _membersPage(unit),
                            _MoPage.media => [MoMediaReport(unitId: unit.id, days: _days, onOpen: _goDown)],
                          },
                          if (_page != _MoPage.reports && _page != _MoPage.media) ..._compareList(unit),
                          if (_page == _MoPage.attendance) ..._ownMeetings(unit),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );

  // -------------------------------------------------------------- reports

  List<Widget> _reportsPage(MoUnit unit) {
    final store = MassOrgStore.instance;
    final from = DateTime.now().subtract(Duration(days: _days));
    final own = store.latestNote(unit.id);
    final help = [for (final n in store.helpFromBelow(unit.id)) if (n.createdAt.isAfter(from)) n];
    final serious = [
      for (final n in store.seriousBelow(unit.id))
        if (!help.contains(n) && n.createdAt.isAfter(from)) n,
    ];
    final attention = [...help, ...serious];
    final counts = _health(unit.id, _days);
    final kids = store.childrenOf(unit.id);
    final quietCommittees = [for (final c in store.noMeetingBelow(unit.id)) if (!c.isUnit) c];
    final notMarked = store.meetingsNotMarked(unit.id);
    final unmarked = [
      for (final p in store.programmesUnder(unit.id))
        if (p.isMeeting && p.isHeld && !p.hasAttendance && p.startsAt.isAfter(from)) p,
    ];
    final noSec = store.noSecretaryBelow(unit.id);
    final quietUnits = store.quietUnitsBelow(unit.id);
    final follow = <(IconData, String, List<MoUnit>)>[
      if (quietCommittees.isNotEmpty) (Icons.event_busy_rounded, 'No committee meeting for 2 months', quietCommittees),
      if (notMarked.isNotEmpty)
        (
          Icons.pending_actions_rounded,
          'Meetings not marked as held',
          [for (final id in {for (final p in notMarked) p.unitId}) if (store.hasUnit(id)) store.unit(id)],
        ),
      if (unmarked.isNotEmpty)
        (
          Icons.how_to_reg_rounded,
          'Attendance not marked',
          [for (final id in {for (final p in unmarked) p.unitId}) if (store.hasUnit(id)) store.unit(id)],
        ),
      if (quietUnits.isNotEmpty) (Icons.hourglass_empty_rounded, 'Units with nothing in 30 days', quietUnits),
      if (noSec.isNotEmpty) (Icons.person_off_outlined, 'Without a secretary', noSec),
    ];
    final sec = store.holder(unit.id, MoRoleKind.secretary)?.person;
    return [
      if (_path.length > 1 || _party) ...[
        if (sec != null) ...[
          OrgCard(
            padding: const EdgeInsets.fromLTRB(16, 10, 6, 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(sec.name, style: const TextStyle(color: OrgColors.text, fontSize: 15, fontWeight: FontWeight.w600)),
                      Text('${tr('Secretary')} · ${unit.label}',
                          style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
                    ],
                  ),
                ),
                if (sec.tenDigits.isNotEmpty)
                  IconButton(
                    tooltip: tr('Call'),
                    icon: const Icon(Icons.call_rounded, color: OrgColors.brandRed),
                    onPressed: () => launchUrl(Uri(scheme: 'tel', path: '+91${sec.tenDigits}')),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
        if (own != null)
          GestureDetector(onTap: () => openProgramme(context, own.programmeId), child: NoteCard(note: own))
        else
          OrgCard(
            child: Text('${unit.label}: ${noteLine(unit.id).$1}',
                style: const TextStyle(color: OrgColors.muted, fontSize: 13.5)),
          ),
        const SizedBox(height: 14),
      ],
      if (counts.units > 0) ...[
        ReportedCard(counts: counts),
        const SizedBox(height: 26),
      ],
      OrgSectionTitle('Needs your attention', trailing: attention.isEmpty ? null : AlertCount(attention.length)),
      const SizedBox(height: 12),
      if (attention.isEmpty)
        const NobodyAsking()
      else ...[
        for (final n in (_allAttention ? attention : attention.take(3)))
          Padding(padding: const EdgeInsets.only(bottom: 10), child: NoteCard(note: n, showCommittee: true)),
        if (!_allAttention && attention.length > 3)
          Center(
            child: TextButton(
              onPressed: () => setState(() => _allAttention = true),
              style: TextButton.styleFrom(foregroundColor: OrgColors.brandRed),
              child: Text('${tr('Show all')} (${attention.length})'),
            ),
          ),
      ],
      if (follow.isNotEmpty) ...[
        const SizedBox(height: 16),
        const OrgSectionTitle('To follow up'),
        const SizedBox(height: 12),
        OrgCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (final (i, (icon, title, list)) in follow.indexed) ...[
                if (i > 0) const Divider(height: 1, thickness: 0.6, indent: 16, color: OrgColors.line),
                InkWell(
                  onTap: () => showOrgSheet<void>(context, _UnitsSheet(title: title, units: list)),
                  borderRadius: BorderRadius.circular(18),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 10, 14),
                    child: Row(
                      children: [
                        Icon(icon, color: OrgColors.brandRed, size: 20),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(tr(title),
                              style: const TextStyle(
                                  color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w600, height: 1.3)),
                        ),
                        const SizedBox(width: 8),
                        Text(
                            list.every((u) => u.isUnit)
                                ? (list.length == 1 ? tr('1 unit') : '${list.length} ${tr('units')}')
                                : (list.length == 1 ? tr('1 committee') : '${list.length} ${tr('committees')}'),
                            style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
                        const Icon(Icons.chevron_right_rounded, color: OrgColors.muted, size: 22),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
      if (kids.isNotEmpty) ...[
        const SizedBox(height: 26),
        OrgSectionTitle(store.levelOf(kids.first)?.plural ?? 'Committees below'),
        const SizedBox(height: 12),
        for (final c in _ordered(kids)) _HealthRow(unit: c, days: _days, onTap: () => _goDown(c.id)),
      ],
    ];
  }

  // ----------------------------------------------------------- attendance

  List<Widget> _attendancePage(MoUnit unit) {
    final s = MassOrgStore.instance.statsFor(unit.id, days: _days);
    final pct = s.attendancePct;
    return [
      _Big(
        value: pct == null ? '–' : '$pct%',
        color: pctColor(pct),
        label: 'came to the meetings they were called to',
        note: s.meetingsWithAttendance == 0
            ? tr('No attendance marked in this period.')
            : s.meetingsWithAttendance == 1
                ? tr('From the 1 meeting where attendance was marked.')
                : '${tr('From the')} ${s.meetingsWithAttendance} ${tr('meetings where attendance was marked.')}',
        selected: _by == _MoMeasure.attendance,
        onTap: () => _compare(_MoMeasure.attendance),
      ),
      const SizedBox(height: 12),
      _tiles(unit, const [_MoMeasure.meetings, _MoMeasure.unmarked]),
    ];
  }

  /// The committee's own meetings, newest first.
  List<Widget> _ownMeetings(MoUnit unit) {
    final store = MassOrgStore.instance;
    final from = DateTime.now().subtract(Duration(days: _days));
    final list = [
      for (final p in store.programmesUnder(unit.id))
        if (p.unitId == unit.id && p.isMeeting && p.isHeld && p.startsAt.isAfter(from)) p,
    ]..sort((a, b) => b.startsAt.compareTo(a.startsAt));
    if (list.isEmpty) return const [];
    return [
      const SizedBox(height: 24),
      const OrgSectionTitle('Meetings of this committee'),
      const SizedBox(height: 10),
      for (final p in list) Padding(padding: const EdgeInsets.only(bottom: 8), child: _MeetingRow(programme: p)),
    ];
  }

  // ----------------------------------------------------------- programmes

  List<Widget> _programmesPage(MoUnit unit) =>
      [_tiles(unit, const [_MoMeasure.programmes, _MoMeasure.tookPart, _MoMeasure.comingUp, _MoMeasure.unitsActive])];

  // -------------------------------------------------------------- members

  List<Widget> _membersPage(MoUnit unit) {
    final m = _MoMeasure.members;
    return [
      _Big(
        value: m.text(unit.id, _days),
        label: 'members in the app',
        note: MassOrgStore.instance.memberCount(unit.id) == null ? tr('Shown to the committees of the organisation.') : null,
        selected: _by == m,
        onTap: () => _compare(m),
      ),
      const SizedBox(height: 12),
      _tiles(unit, const [_MoMeasure.office, _MoMeasure.units, _MoMeasure.noSecretary]),
    ];
  }

  // --------------------------------------------------------------- shared

  Widget _tiles(MoUnit unit, List<_MoMeasure> measures) {
    Widget row(List<_MoMeasure> ms) => IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, m) in ms.indexed) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: _MoTile(
                    value: m.text(unit.id, _days),
                    label: m.label,
                    selected: _by == m,
                    onTap: () => _compare(m),
                  ),
                ),
              ],
            ],
          ),
        );
    if (measures.length == 4 && AppLanguage.instance.isMalayalam) {
      return Column(children: [row(measures.sublist(0, 2)), const SizedBox(height: 8), row(measures.sublist(2))]);
    }
    return row(measures);
  }

  List<Widget> _compareList(MoUnit unit) {
    final store = MassOrgStore.instance;
    final below = store.childrenOf(unit.id);
    if (below.isEmpty) return const [];
    final by = _by;
    final rows = [...below]..sort((a, b) {
        if (_order != _MoOrder.name) {
          final x = by.value(a.id, _days), y = by.value(b.id, _days);
          if ((x == null) != (y == null)) return x == null ? 1 : -1;
          if (x != null && y != null && x != y) return _order == _MoOrder.high ? y.compareTo(x) : x.compareTo(y);
        }
        return a.name.compareTo(b.name);
      });
    final top = rows.map((r) => by.value(r.id, _days) ?? 0).fold<double>(0, (a, b) => a > b ? a : b);
    final percent = by.kind == _MoKind.rate;
    return [
      const SizedBox(height: 24),
      OrgSectionTitle(store.levelOf(below.first)?.plural ?? 'Committees below'),
      const SizedBox(height: 10),
      _ComparePicker(page: _page, value: by, onChanged: _compare),
      const SizedBox(height: 8),
      Row(
        children: [
          for (final (i, o) in _MoOrder.values.indexed) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: _OrderChip(label: o.label, selected: _order == o, onTap: () => setState(() => _order = o)),
            ),
          ],
        ],
      ),
      const SizedBox(height: 12),
      for (final r in rows)
        _CompareRow(
          name: _shortName(r),
          about: by.detail(r.id, _days) ?? store.holder(r.id, MoRoleKind.secretary)?.person.name,
          value: by.text(r.id, _days),
          fraction: (by.value(r.id, _days) ?? 0) / (percent ? 100 : (top == 0 ? 1 : top)),
          color: percent ? pctColor(by.value(r.id, _days)?.round()) : OrgColors.brandRed,
          onTap: () => _goDown(r.id),
        ),
    ];
  }
}

/// Those that need a look first, then the active ones, then the quiet
/// ones, then those not set up yet.
List<MoUnit> _ordered(List<MoUnit> list) {
  final store = MassOrgStore.instance;
  final from60 = DateTime.now().subtract(const Duration(days: 60));
  int rank(MoUnit u) {
    final n = store.latestNote(u.id);
    if (n != null && n.createdAt.isAfter(from60) && (n.isSerious || n.asksHelp || n.mood == 'attention')) return 0;
    if (store.notesUnder(u.id, days: 30).any((x) => x.isSerious || x.asksHelp)) return 0;
    if (store.officeAt(u.id).isEmpty) return 3;
    if (store.lastMeeting(u.id)?.startsAt.isAfter(from60) ?? false) return 1;
    return 2;
  }

  return [...list]..sort((a, b) {
      final r = rank(a).compareTo(rank(b));
      return r != 0 ? r : a.name.compareTo(b.name);
    });
}

// ------------------------------------------------------------------ pieces

/// Kerala › Malappuram › Edappal: tap one to go back up to it.
class _Crumbs extends StatelessWidget {
  const _Crumbs({required this.path, required this.onTap});

  final List<MoUnit> path;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerLeft,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          reverse: true,
          child: Row(
            children: [
              for (final (i, u) in path.indexed) ...[
                if (i > 0) const Icon(Icons.chevron_right_rounded, size: 18, color: OrgColors.muted),
                InkWell(
                  onTap: i == path.length - 1 ? null : () => onTap(i),
                  borderRadius: BorderRadius.circular(10),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(i == 0 ? 0 : 4, 10, 4, 10),
                    child: Text(
                      _shortName(u),
                      style: TextStyle(
                        color: i == path.length - 1 ? OrgColors.text : OrgColors.brandRed,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      );
}

/// Last 30 days or last 3 months.
class _Period extends StatelessWidget {
  const _Period({required this.value, required this.onChanged});

  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(color: const Color(0xFFF4F0EE), borderRadius: BorderRadius.circular(20)),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final (d, label) in const [(30, 'Last 30 days'), (90, 'Last 3 months')])
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    onChanged(d);
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                    decoration: BoxDecoration(
                      color: d == value ? Colors.white : Colors.transparent,
                      borderRadius: BorderRadius.circular(17),
                      boxShadow: d == value
                          ? const [BoxShadow(color: Color(0x14000000), blurRadius: 6, offset: Offset(0, 2))]
                          : null,
                    ),
                    child: Text(label,
                        style: TextStyle(
                          color: d == value ? Pal.ink : Pal.muted,
                          fontSize: 12.5,
                          fontWeight: d == value ? FontWeight.w600 : FontWeight.w500,
                        )),
                  ),
                ),
            ],
          ),
        ),
      );
}

const Color _tintSel = Color(0xFFFDF1EF);

BoxDecoration _boxSel(bool selected) => BoxDecoration(
      color: selected ? _tintSel : Colors.white,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: selected ? OrgColors.brandRed : OrgColors.cardEdge, width: 1.2),
    );

class _Big extends StatelessWidget {
  const _Big({
    required this.value,
    required this.label,
    required this.selected,
    required this.onTap,
    this.color = OrgColors.text,
    this.note,
  });

  final String value;
  final String label;
  final Color color;
  final String? note;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
          decoration: _boxSel(selected),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(value, style: Pal.number(size: 32, height: 1.1).copyWith(color: color)),
              const SizedBox(height: 2),
              Text(label, style: const TextStyle(color: OrgColors.text, fontSize: 13, height: 1.3)),
              if (note != null) ...[
                const SizedBox(height: 4),
                Text(note!, style: const TextStyle(color: OrgColors.muted, fontSize: 12.5, height: 1.3)),
              ],
            ],
          ),
        ),
      );
}

class _MoTile extends StatelessWidget {
  const _MoTile({required this.value, required this.label, required this.selected, required this.onTap});

  final String value;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.fromLTRB(6, 13, 6, 11),
          decoration: _boxSel(selected),
          child: Column(
            children: [
              FittedBox(
                child: Text(value, style: const TextStyle(color: OrgColors.text, fontSize: 21, fontWeight: FontWeight.w700)),
              ),
              const SizedBox(height: 3),
              Text(label,
                  textAlign: TextAlign.center, style: const TextStyle(color: OrgColors.muted, fontSize: 11.5, height: 1.25)),
            ],
          ),
        ),
      );
}

class _ComparePicker extends StatelessWidget {
  const _ComparePicker({required this.page, required this.value, required this.onChanged});

  final _MoPage page;
  final _MoMeasure value;
  final ValueChanged<_MoMeasure> onChanged;

  Future<void> _pick(BuildContext context) async {
    final m = await showOrgSheet<_MoMeasure>(
      context,
      Builder(
        builder: (context) => OrgSheet(
          title: 'Compare by',
          children: [
            for (final m in _MoMeasure.values)
              if (m.page == page)
                InkWell(
                  onTap: () => Navigator.of(context).pop(m),
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 4),
                    child: Row(
                      children: [
                        Icon(m == value ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                            color: m == value ? OrgColors.brandRed : OrgColors.muted, size: 21),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(m.label,
                              style: const TextStyle(color: OrgColors.text, fontSize: 15, fontWeight: FontWeight.w600)),
                        ),
                      ],
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
    if (m != null) onChanged(m);
  }

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: () => _pick(context),
        borderRadius: BorderRadius.circular(14),
        child: Container(
          height: 50,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: OrgColors.line),
          ),
          child: Row(
            children: [
              const Text('Compare by', style: TextStyle(color: OrgColors.muted, fontSize: 13)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(value.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                    style: const TextStyle(color: OrgColors.brandRed, fontSize: 14, fontWeight: FontWeight.w600)),
              ),
              const Icon(Icons.keyboard_arrow_down_rounded, color: OrgColors.brandRed),
            ],
          ),
        ),
      );
}

class _OrderChip extends StatelessWidget {
  const _OrderChip({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        borderRadius: BorderRadius.circular(12),
        child: Container(
          height: 40,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: selected ? _tintSel : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: selected ? OrgColors.brandRed : OrgColors.line),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(label,
                style: TextStyle(
                  color: selected ? OrgColors.brandRed : OrgColors.text,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                )),
          ),
        ),
      );
}

class _CompareRow extends StatelessWidget {
  const _CompareRow({
    required this.name,
    required this.about,
    required this.value,
    required this.fraction,
    required this.color,
    required this.onTap,
  });

  final String name;
  final String? about;
  final String value;
  final double fraction;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(16),
            child: Container(
              padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: OrgColors.cardEdge, width: 1.2),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(name,
                                      style: const TextStyle(color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w600)),
                                  if (about != null)
                                    Text(about!, style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            Text(value,
                                style: TextStyle(
                                  color: value == '–' ? OrgColors.muted : OrgColors.text,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                )),
                          ],
                        ),
                        const SizedBox(height: 8),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: fraction.clamp(0, 1).toDouble(),
                            minHeight: 6,
                            color: color,
                            backgroundColor: OrgColors.fill,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 30, child: Icon(Icons.chevron_right_rounded, color: OrgColors.muted, size: 24)),
                ],
              ),
            ),
          ),
        ),
      );
}

/// A committee directly below on the Reports tab: how many under it wrote a
/// note and how it is going, with the party's coloured bar. Tap to go in.
class _HealthRow extends StatelessWidget {
  const _HealthRow({required this.unit, required this.days, required this.onTap});

  final MoUnit unit;
  final int days;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final store = MassOrgStore.instance;
    final c = _health(unit.id, days);
    const quiet = TextStyle(color: OrgColors.muted, fontSize: 12.5);
    TextStyle loud(Color color) => TextStyle(color: color, fontSize: 12.5, fontWeight: FontWeight.w600);
    final (String alert, Color color) = c.serious > 0
        ? ('${c.serious} ${tr('serious')}', OrgColors.brandRed)
        : c.help > 0
            ? ('${c.help} ${tr('asking for help')}', OrgColors.brandRed)
            : c.watch > 0
                ? ('${c.watch} ${tr('need attention')}', OrgColors.warning)
                : ('', OrgColors.muted);
    final (line, lineColor) = noteLine(unit.id);
    final hasBelow = c.units > 0;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: OrgColors.cardEdge, width: 1.2),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(_shortName(unit),
                          style: const TextStyle(color: OrgColors.text, fontSize: 14.5, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 2),
                      Text(line, style: store.officeAt(unit.id).isEmpty ? quiet : loud(lineColor)),
                      if (hasBelow) ...[
                        Text.rich(TextSpan(children: [
                          TextSpan(text: '${c.reported} ${tr('of')} ${c.units} ${tr('wrote a note')}', style: quiet),
                          if (alert.isNotEmpty) ...[
                            const TextSpan(text: ' · ', style: quiet),
                            TextSpan(text: alert, style: loud(color)),
                          ],
                        ])),
                        const SizedBox(height: 8),
                        HealthBar(counts: c, height: 6),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                const Icon(Icons.chevron_right_rounded, color: OrgColors.muted, size: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The committees behind a "To follow up" line, with call buttons.
class _UnitsSheet extends StatelessWidget {
  const _UnitsSheet({required this.title, required this.units});

  final String title;
  final List<MoUnit> units;

  @override
  Widget build(BuildContext context) => OrgSheet(
        title: title,
        children: [
          for (final u in units.take(200)) Padding(padding: const EdgeInsets.only(bottom: 10), child: MoUnitCard(unit: u)),
        ],
      );
}

class _MeetingRow extends StatelessWidget {
  const _MeetingRow({required this.programme});

  final MoProgramme programme;

  @override
  Widget build(BuildContext context) {
    final p = programme;
    final note = MassOrgStore.instance.noteFor(p.id);
    final (label, color, _) = moodLook(note?.mood);
    final pct = p.attendancePct;
    return PaperCard(
      radius: 16,
      padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
      onTap: () => openProgramme(context, p.id),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${formatDayMonth(p.startsAt)} · ${p.title}', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                Text(
                  [
                    p.hasAttendance ? '${p.attended} ${tr('of')} ${p.expected} ${tr('came')}' : tr('Attendance not marked'),
                    tr(label),
                  ].join(' · '),
                  style: TextStyle(color: note == null ? Pal.muted : color, fontSize: 12.5),
                ),
              ],
            ),
          ),
          if (pct != null) Text('$pct%', style: Pal.number(size: 15, color: pctColor(pct))),
          const Icon(Icons.chevron_right_rounded, color: Pal.muted),
        ],
      ),
    );
  }
}
