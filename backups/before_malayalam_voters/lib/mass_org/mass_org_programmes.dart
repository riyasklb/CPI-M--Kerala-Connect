import 'dart:typed_data';

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';

import '../home/page_bar.dart';
import '../home/party_style.dart';
import '../l10n/l10n.dart';
import '../organisation/org_ui.dart';
import '../organisation/utils/org_format.dart';
import '../organisation/widgets/form_widgets.dart';
import '../organisation/widgets/member_manage.dart' show runMemberAction;
import '../organisation/widgets/top_toast.dart';
import 'mass_org_campaigns.dart' show openCampaign;
import 'mass_org_party.dart' show orgColor;
import 'mass_org_reports.dart' show MeetingWork, moodLook;
import 'mass_org_store.dart';

// DYFI / SFI programmes: plan, answer ("I'll come" / "Can't come"), add what
// happened with photos. Reminders go from the server at 6 pm the day before
// and 7 am on the day.

void openProgramme(BuildContext context, String id) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ProgrammeScreen(id: id)));

Future<void> showPlanProgramme(BuildContext context, String unitId, {MoProgramme? editing, String? kind}) =>
    showOrgSheet<void>(context, _PlanSheet(unitId: unitId, editing: editing, initialKind: kind));

String _when(DateTime d) => '${weekdayShort(d)}, ${formatDayMonth(d)} · ${formatTime(d)}';

/// Programmes on a committee's page: what is coming, what waits for its
/// report, and what was done lately.
class ProgrammesSection extends StatelessWidget {
  const ProgrammesSection({super.key, required this.unitId});

  final String unitId;

  @override
  Widget build(BuildContext context) {
    final store = MassOrgStore.instance;
    final canPlan = store.canLog(unitId);
    final upcoming = store.upcomingFor(unitId);
    final waiting = store.needingOutcome(unitId);
    final past = [for (final p in store.pastFor(unitId)) if (!waiting.contains(p)) p];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StarTitle(
          'Programmes',
          action: canPlan ? tr('+ Plan') : null,
          onAction: () => showPlanProgramme(context, unitId),
        ),
        const SizedBox(height: 12),
        if (waiting.isNotEmpty) ...[
          for (final p in waiting.take(3))
            Padding(padding: const EdgeInsets.only(bottom: 10), child: ProgrammeRow(programme: p, unitId: unitId)),
        ],
        if (upcoming.isEmpty && waiting.isEmpty)
          PaperCard(
            onTap: canPlan ? () => showPlanProgramme(context, unitId) : null,
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: const BoxDecoration(color: Pal.redSoft, shape: BoxShape.circle),
                  child: const Icon(Icons.event_available_rounded, size: 19, color: Pal.red),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    canPlan
                        ? 'Nothing planned. Plan the next programme; members get a notice and a reminder.'
                        : 'When your unit plans a programme, it shows here with a reminder the day before.',
                    style: const TextStyle(color: Pal.muted, height: 1.4),
                  ),
                ),
              ],
            ),
          ),
        for (final p in upcoming.take(4))
          Padding(padding: const EdgeInsets.only(bottom: 10), child: ProgrammeRow(programme: p, unitId: unitId)),
        if (past.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(tr('Done lately'), style: const TextStyle(color: Pal.muted, fontWeight: FontWeight.w600, fontSize: 13)),
          const SizedBox(height: 8),
          for (final p in past.take(3))
            Padding(padding: const EdgeInsets.only(bottom: 10), child: ProgrammeRow(programme: p, unitId: unitId)),
        ],
        if (upcoming.length > 4 || past.length > 3)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => _AllProgrammesScreen(unitId: unitId),
              )),
              child: Text(tr('See all'), style: const TextStyle(color: Pal.red)),
            ),
          ),
      ],
    );
  }
}

class _AllProgrammesScreen extends StatelessWidget {
  const _AllProgrammesScreen({required this.unitId});

  final String unitId;

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Pal.page,
        appBar: palAppBar(tr('Programmes'), subtitle: MassOrgStore.instance.unit(unitId).label),
        body: ListenableBuilder(
          listenable: MassOrgStore.instance,
          builder: (context, _) {
            final store = MassOrgStore.instance;
            final upcoming = store.upcomingFor(unitId);
            final past = store.pastFor(unitId);
            return ListView(
              padding: EdgeInsets.fromLTRB(18, 12, 18, 30 + MediaQuery.paddingOf(context).bottom),
              children: [
                if (upcoming.isNotEmpty) ...[
                  Text(tr('Coming up'), style: Pal.serif(size: 18)),
                  const SizedBox(height: 10),
                  for (final p in upcoming)
                    Padding(padding: const EdgeInsets.only(bottom: 10), child: ProgrammeRow(programme: p, unitId: unitId)),
                  const SizedBox(height: 12),
                ],
                if (past.isNotEmpty) ...[
                  Text(tr('Last 60 days'), style: Pal.serif(size: 18)),
                  const SizedBox(height: 10),
                  for (final p in past)
                    Padding(padding: const EdgeInsets.only(bottom: 10), child: ProgrammeRow(programme: p, unitId: unitId)),
                ],
              ],
            );
          },
        ),
      );
}

class ProgrammeRow extends StatelessWidget {
  const ProgrammeRow({super.key, required this.programme, required this.unitId});

  final MoProgramme programme;

  /// The page it is shown on: the committee is named when it is another one.
  final String unitId;

  @override
  Widget build(BuildContext context) {
    final store = MassOrgStore.instance;
    final p = programme;
    final other = p.unitId != unitId && store.hasUnit(p.unitId) ? store.unit(p.unitId).label : null;
    final answer = store.myAnswer(p);
    final note = p.isMeeting ? store.noteFor(p.id) : null;
    final (String status, Color color) = p.isMeeting && !p.isCancelled && p.startsAt.isBefore(DateTime.now())
        ? (p.hasAttendance
            ? ('${p.attended} ${tr('of')} ${p.expected} ${tr('came')}${note != null ? ' · ${tr(moodLook(note.mood).$1)}' : ''}',
                note != null ? moodLook(note.mood).$2 : OrgColors.success)
            : (store.canMark(p.unitId) ? tr('Mark attendance') : tr('Attendance not marked'), Pal.red))
        : p.needsOutcome
        ? (store.canLog(p.unitId) ? tr('Add what happened') : tr('Over'), Pal.red)
        : p.isHeld
            ? ('${p.attended ?? 0} ${tr('took part')}', OrgColors.success)
            : p.isCancelled
                ? (tr('Cancelled'), Pal.muted)
                : answer == 'yes'
                    ? ('${tr('You are coming')} · ${p.going} ${tr('coming')}', OrgColors.success)
                    : answer == 'no'
                        ? ('${tr('You can\'t come')} · ${p.going} ${tr('coming')}', Pal.muted)
                        : ('${p.going} ${tr('coming')}', Pal.muted);
    return PaperCard(
      onTap: () => openProgramme(context, p.id),
      padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
      radius: 18,
      child: Row(
        children: [
          Container(
            width: 48,
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(
              color: p.isOpen ? Pal.redSoft : Pal.cream,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                Text('${p.startsAt.day}', style: Pal.serif(size: 20, color: p.isOpen ? Pal.red : Pal.inkSoft, height: 1.1)),
                Text(monthShort(p.startsAt), style: const TextStyle(fontSize: 11, color: Pal.muted)),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(p.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(
                  [formatTime(p.startsAt), if (p.venue.isNotEmpty) p.venue, if (other != null) other].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Pal.muted, fontSize: 12.5),
                ),
                const SizedBox(height: 3),
                Text(status, style: TextStyle(color: color, fontSize: 12.5, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded, color: Pal.red),
        ],
      ),
    );
  }
}

// --------------------------------------------------------------- the page

class ProgrammeScreen extends StatelessWidget {
  const ProgrammeScreen({super.key, required this.id});

  final String id;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([MassOrgStore.instance, AppLanguage.instance]),
        builder: (context, _) {
          final store = MassOrgStore.instance;
          final p = store.programme(id);
          if (p == null) {
            return Scaffold(
              backgroundColor: Pal.page,
              appBar: palAppBar(tr('Programme')),
              body: Center(
                child: store.loading
                    ? const CircularProgressIndicator(color: Pal.red)
                    : Text(tr('This programme is no longer here.'), style: const TextStyle(color: Pal.muted)),
              ),
            );
          }
          final unit = store.hasUnit(p.unitId) ? store.unit(p.unitId) : null;
          final canLog = store.canLog(p.unitId);
          final invited = store.isInvited(p);
          final kind = store.kind(p.orgId, p.kind);
          final answers = canLog ? store.answersFor(p.id) : const <MoAnswer>[];
          return Scaffold(
            backgroundColor: Pal.page,
            appBar: palAppBar(
              store.kindLabel(p),
              subtitle: '${store.orgShort(p.orgId)} · ${unit?.label ?? ''}',
              actions: [
                IconButton(
                  tooltip: tr('Share'),
                  icon: const Icon(Icons.ios_share_rounded),
                  onPressed: () => SharePlus.instance.share(ShareParams(
                    text: '${p.title}\n${_when(p.startsAt)}${p.venue.isEmpty ? '' : '\n${p.venue}'}\n'
                        '${store.orgShort(p.orgId)} · ${unit?.label ?? ''}',
                  )),
                ),
                if (canLog && p.isPlanned)
                  PopupMenuButton<String>(
                    onSelected: (v) => v == 'edit'
                        ? showPlanProgramme(context, p.unitId, editing: p)
                        : _cancel(context, p),
                    itemBuilder: (_) => [
                      if (p.isOpen) PopupMenuItem(value: 'edit', child: Text(tr('Change date, time or place'))),
                      PopupMenuItem(value: 'cancel', child: Text(tr('Cancel the programme'))),
                    ],
                  ),
              ],
            ),
            body: ListView(
              padding: EdgeInsets.fromLTRB(18, 8, 18, 30 + MediaQuery.paddingOf(context).bottom),
              children: [
                Text(p.title, style: Pal.serif(size: 24, height: 1.2)),
                const SizedBox(height: 12),
                _Fact(icon: Icons.schedule_rounded, text: _when(p.startsAt)),
                if (p.venue.isNotEmpty) _Fact(icon: Icons.place_outlined, text: p.venue),
                if (p.campaign.isNotEmpty)
                  GestureDetector(
                    onTap: p.campaignId != null && store.campaign(p.campaignId!) != null
                        ? () => openCampaign(context, p.campaignId!)
                        : null,
                    child: _Fact(icon: Icons.campaign_rounded, text: '${tr('Campaign')}: ${p.campaign}'),
                  ),
                if (p.notes.isNotEmpty) _Fact(icon: Icons.notes_rounded, text: p.notes),
                const SizedBox(height: 16),
                if (p.isCancelled)
                  _Banner(
                    color: Pal.cream,
                    text: '${tr('Cancelled')}${p.cancelReason.isEmpty ? '' : ' · ${p.cancelReason}'}',
                  )
                else if (p.isOpen) ...[
                  if (invited) _AnswerCard(programme: p),
                  if (invited) const SizedBox(height: 12),
                  _Banner(
                    color: Pal.cream,
                    text: invited || canLog
                        ? '${p.going} ${tr('coming')} · ${p.notGoing} ${tr('can\'t come')}'
                            ' · ${tr('Reminder at 6 pm the day before and 7 am on the day')}'
                        : '${p.going} ${tr('coming')}',
                  ),
                ],
                if (p.isMeeting) ...[
                  MeetingWork(programme: p),
                  const SizedBox(height: 12),
                ] else if (p.isHeld) ...[
                  _OutcomeCard(programme: p, countLabel: kind?.countText),
                  if (!p.fullView)
                    const FormNote(
                      icon: Icons.info_outline_rounded,
                      text: 'The one-line report and photos are seen by the area secretary and the DYFI / SFI in-charge.',
                    ),
                  const SizedBox(height: 12),
                ],
                if (canLog && p.canAddOutcome && !p.isMeeting) ...[
                  const SizedBox(height: 8),
                  FilledButton.icon(
                    style: orgFilledButton,
                    icon: Icon(p.isHeld ? Icons.edit_rounded : Icons.add_a_photo_rounded),
                    label: Text(tr(p.isHeld ? 'Change what happened' : 'Add what happened')),
                    onPressed: () => showOrgSheet<void>(context, _OutcomeSheet(programme: p)),
                  ),
                ],
                if (canLog && answers.isNotEmpty) ...[
                  const SizedBox(height: 22),
                  StarTitle('${tr('Answers')} (${answers.length})'),
                  const SizedBox(height: 10),
                  PaperCard(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    radius: 18,
                    child: Column(
                      children: [
                        for (final a in answers)
                          ListTile(
                            dense: true,
                            leading: Icon(
                              a.yes ? Icons.check_circle_rounded : Icons.cancel_outlined,
                              color: a.yes ? OrgColors.success : Pal.muted,
                            ),
                            title: Text(a.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                            trailing: Text(tr(a.yes ? 'Coming' : 'Can\'t come'),
                                style: const TextStyle(color: Pal.muted, fontSize: 12.5)),
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      );

  Future<void> _cancel(BuildContext context, MoProgramme p) async {
    final reason = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(tr('Cancel the programme?')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(tr('Everyone who was told gets a notice.')),
            const SizedBox(height: 12),
            TextField(controller: reason, decoration: orgInput('Reason (optional)')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Keep it'))),
          FilledButton(style: orgFilledButton, onPressed: () => Navigator.pop(c, true), child: Text(tr('Cancel it'))),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    await runMemberAction(context, () => MassOrgStore.instance.cancelProgramme(p, reason.text.trim()),
        done: tr('Programme cancelled.'));
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 18, color: Pal.red),
            const SizedBox(width: 10),
            Expanded(child: Text(text, style: const TextStyle(fontSize: 14.5, height: 1.35))),
          ],
        ),
      );
}

class _Banner extends StatelessWidget {
  const _Banner({required this.color, required this.text});

  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(14)),
        child: Text(text, style: const TextStyle(color: Pal.inkSoft, fontSize: 13, height: 1.4)),
      );
}

class _AnswerCard extends StatelessWidget {
  const _AnswerCard({required this.programme});

  final MoProgramme programme;

  @override
  Widget build(BuildContext context) {
    final store = MassOrgStore.instance;
    final answer = store.myAnswer(programme);
    Future<void> set(String? a) async {
      HapticFeedback.selectionClick();
      try {
        await store.respond(programme, a);
      } catch (e) {
        if (context.mounted) showOrgSnack(context, e.toString(), kind: ToastKind.error);
      }
    }

    Widget choice(String value, String label, IconData icon) {
      final on = answer == value;
      return Expanded(
        child: OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
            backgroundColor: on ? (value == 'yes' ? OrgColors.success : Pal.inkSoft) : Colors.white,
            foregroundColor: on ? Colors.white : Pal.ink,
            side: BorderSide(color: on ? Colors.transparent : Pal.line),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          icon: Icon(icon, size: 18),
          label: Text(tr(label), style: const TextStyle(fontWeight: FontWeight.w600)),
          onPressed: () => set(on ? null : value),
        ),
      );
    }

    return PaperCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(tr('Will you come?'), style: Pal.serif(size: 17)),
          const SizedBox(height: 12),
          Row(
            children: [
              choice('yes', 'I\'ll come', Icons.check_rounded),
              const SizedBox(width: 10),
              choice('no', 'Can\'t come', Icons.close_rounded),
            ],
          ),
        ],
      ),
    );
  }
}

class _OutcomeCard extends StatelessWidget {
  const _OutcomeCard({required this.programme, this.countLabel});

  final MoProgramme programme;
  final String? countLabel;

  @override
  Widget build(BuildContext context) {
    final p = programme;
    Widget stat(String n, String label) => Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(n, style: Pal.number(size: 24, color: Pal.red)),
              Text(label, style: const TextStyle(color: Pal.muted, fontSize: 12.5)),
            ],
          ),
        );
    return PaperCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(tr('What happened'), style: Pal.serif(size: 17)),
          const SizedBox(height: 12),
          Row(
            children: [
              stat('${p.attended ?? 0}', tr('Took part')),
              if (countLabel != null && p.kindCount != null) stat('${p.kindCount}', countLabel!),
              if (p.going > 0) stat('${p.going}', tr('Said they would come')),
            ],
          ),
          if (p.outcome.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(p.outcome, style: const TextStyle(fontSize: 14.5, height: 1.4)),
          ],
          if (p.photos.isNotEmpty) ...[
            const SizedBox(height: 12),
            GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 6,
              crossAxisSpacing: 6,
              children: [for (final path in p.photos) _Photo(path: path, all: p.photos)],
            ),
          ],
        ],
      ),
    );
  }
}

class _Photo extends StatelessWidget {
  const _Photo({required this.path, required this.all});

  final String path;
  final List<String> all;

  @override
  Widget build(BuildContext context) => FutureBuilder<String?>(
        future: MassOrgStore.instance.photoUrl(path),
        builder: (context, snap) => ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: snap.data == null
              ? Container(color: Pal.cream)
              : GestureDetector(
                  onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => _PhotoViewer(url: snap.data!),
                  )),
                  child: Image.network(snap.data!, fit: BoxFit.cover),
                ),
        ),
      );
}

class _PhotoViewer extends StatelessWidget {
  const _PhotoViewer({required this.url});

  final String url;

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white),
        body: Center(child: InteractiveViewer(child: Image.network(url))),
      );
}

// ------------------------------------------------------------------ sheets

class _PlanSheet extends StatefulWidget {
  const _PlanSheet({required this.unitId, this.editing, this.initialKind});

  final String unitId;
  final MoProgramme? editing;

  /// The type chosen already ("meeting" from the Meetings page).
  final String? initialKind;

  @override
  State<_PlanSheet> createState() => _PlanSheetState();
}

class _PlanSheetState extends State<_PlanSheet> {
  late final _title = TextEditingController(text: widget.editing?.title ?? '');
  late final _venue = TextEditingController(text: widget.editing?.venue ?? '');
  late final _campaign = TextEditingController(text: widget.editing?.campaign ?? '');
  late final _notes = TextEditingController(text: widget.editing?.notes ?? '');
  late String? _kind = widget.editing?.kind ?? widget.initialKind;
  late DateTime? _day = widget.editing?.startsAt;
  late TimeOfDay? _time = widget.editing == null ? null : TimeOfDay.fromDateTime(widget.editing!.startsAt);
  bool _notify = true;
  bool _titleTyped = false;
  late String? _campaignId = widget.editing?.campaignId;
  final Map<String, String> _errors = {};

  MassOrgStore get _store => MassOrgStore.instance;
  MoUnit get _unit => _store.unit(widget.unitId);

  /// Called as a meeting ("New meeting"): no type or campaign to choose.
  /// A programme never offers Meeting as its type.
  bool get _meeting => widget.editing?.isMeeting ?? (widget.initialKind == 'meeting');

  @override
  void initState() {
    super.initState();
    _titleTyped = widget.editing != null;
    if (widget.editing == null && widget.initialKind != null) {
      final k = _store.kind(_unit.orgId, widget.initialKind!);
      if (k != null) _title.text = k.label;
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _venue.dispose();
    _campaign.dispose();
    _notes.dispose();
    super.dispose();
  }

  void _pickKind(MoKind k) {
    setState(() {
      _kind = k.key;
      _errors.remove('kind');
      if (!_titleTyped) _title.text = k.label;
    });
  }

  Future<void> _pickDay() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _day ?? now,
      firstDate: DateTime(now.year, now.month, now.day).subtract(const Duration(days: 30)),
      lastDate: now.add(const Duration(days: 365)),
      helpText: tr('Choose the date'),
    );
    if (picked != null) setState(() {
      _day = picked;
      _errors.remove('when');
    });
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _time ?? const TimeOfDay(hour: 17, minute: 0),
      helpText: tr('Choose the time'),
    );
    if (picked != null) setState(() {
      _time = picked;
      _errors.remove('when');
    });
  }

  Future<void> _save() async {
    setState(() {
      _errors.clear();
      if (_kind == null) _errors['kind'] = 'Choose the type of programme.';
      if (_title.text.trim().length < 2) _errors['title'] = 'Give it a name.';
      if (_day == null || _time == null) _errors['when'] = 'Choose the date and time.';
    });
    if (_errors.isNotEmpty) return;
    final at = DateTime(_day!.year, _day!.month, _day!.day, _time!.hour, _time!.minute);
    if (_campaignId != null && !(_store.campaign(_campaignId!)?.covers(at) ?? false)) {
      setState(() => _errors['when'] = 'The programme date is outside the campaign.');
      return;
    }
    final same = _store.sameDay(widget.unitId, _kind!, at, except: widget.editing?.id);
    if (same != null) {
      final go = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(tr('Already added?')),
          content: Text('${tr('This committee already has')} "${same.title}" ${tr('on that day.')}'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Go back'))),
            FilledButton(style: orgFilledButton, onPressed: () => Navigator.pop(c, true), child: Text(tr('It is another one'))),
          ],
        ),
      );
      if (go != true || !mounted) return;
    }
    final navigator = Navigator.of(context);
    final ok = await runMemberAction(
      context,
      () => _store.planProgramme(
        unitId: widget.unitId,
        kind: _kind!,
        title: _title.text.trim(),
        startsAt: at,
        venue: _venue.text.trim(),
        campaign: _campaign.text.trim(),
        notes: _notes.text.trim(),
        notify: _notify,
        id: widget.editing?.id,
        campaignId: _campaignId,
      ),
      done: widget.editing != null
          ? tr('Programme changed.')
          : _notify
              ? tr('Programme planned. Members have been told.')
              : tr('Programme planned.'),
    );
    if (ok && mounted) navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final kinds = [for (final k in _store.kindsFor(_unit.orgId)) if (k.key != 'meeting') k];
    final camps = _store.campaignsForPlanning(widget.unitId, _day ?? DateTime.now());
    final chosen = _campaignId == null ? null : _store.campaign(_campaignId!);
    final when = _day == null || _time == null
        ? null
        : _when(DateTime(_day!.year, _day!.month, _day!.day, _time!.hour, _time!.minute));
    return OrgSheet(
      title: _meeting
          ? (widget.editing == null ? 'Call a meeting' : 'Change the meeting')
          : (widget.editing == null ? 'Plan a programme' : 'Change the programme'),
      subtitle: '${_store.orgShort(_unit.orgId)} · ${_unit.label}',
      children: [
        if (!_meeting) ...[
        Text(tr('Type'), style: const TextStyle(color: Pal.muted, fontWeight: FontWeight.w600, fontSize: 13)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final k in kinds)
              ChoiceChip(
                label: Text(k.label),
                selected: _kind == k.key,
                showCheckmark: false,
                selectedColor: Pal.red,
                backgroundColor: Colors.white,
                side: BorderSide(color: _kind == k.key ? Pal.red : Pal.line),
                labelStyle: TextStyle(color: _kind == k.key ? Colors.white : Pal.ink, fontWeight: FontWeight.w600),
                onSelected: (_) => _pickKind(k),
              ),
          ],
        ),
        if (_errors['kind'] != null) ...[
          const SizedBox(height: 6),
          Text(tr(_errors['kind']!), style: const TextStyle(color: Pal.red, fontSize: 12.5)),
        ],
        ],
        if (!_meeting && (camps.isNotEmpty || chosen != null)) ...[
          const SizedBox(height: 14),
          Text(tr('Part of a campaign?'), style: const TextStyle(color: Pal.muted, fontWeight: FontWeight.w600, fontSize: 13)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final c in [...camps, if (chosen != null && !camps.contains(chosen)) chosen])
                ChoiceChip(
                  avatar: Icon(Icons.campaign_rounded, size: 16, color: _campaignId == c.id ? Colors.white : Pal.red),
                  label: Text(c.title),
                  selected: _campaignId == c.id,
                  showCheckmark: false,
                  selectedColor: Pal.red,
                  backgroundColor: Colors.white,
                  side: BorderSide(color: _campaignId == c.id ? Pal.red : Pal.line),
                  labelStyle: TextStyle(color: _campaignId == c.id ? Colors.white : Pal.ink, fontWeight: FontWeight.w600),
                  onSelected: (_) => setState(() {
                    if (_campaignId == c.id) {
                      _campaignId = null;
                      return;
                    }
                    _campaignId = c.id;
                    // The campaign's programme type, if none is chosen yet.
                    final k = c.kind == null ? null : _store.kind(c.orgId, c.kind!);
                    if (_kind == null && k != null) _pickKind(k);
                  }),
                ),
            ],
          ),
        ],
        const SizedBox(height: 14),
        TextField(
          controller: _title,
          textCapitalization: TextCapitalization.sentences,
          onChanged: (_) => _titleTyped = true,
          decoration: orgInput(_meeting ? 'Name of the meeting' : 'Name of the programme', icon: Icons.event_note_rounded)
              .copyWith(errorText: trn(_errors['title'])),
        ),
        const SizedBox(height: 12),
        _WhenPicker(
          day: _day,
          time: _time,
          accent: orgColor(_unit.orgId),
          onDay: (d) => setState(() {
            _day = d;
            _errors.remove('when');
          }),
          onTime: (t) => setState(() {
            _time = t;
            _errors.remove('when');
          }),
          onOtherDay: _pickDay,
          onOtherTime: _pickTime,
        ),
        if (_errors['when'] != null) ...[
          const SizedBox(height: 6),
          Text(tr(_errors['when']!), style: const TextStyle(color: Pal.red, fontSize: 12.5)),
        ],
        const SizedBox(height: 12),
        TextField(
          controller: _venue,
          textCapitalization: TextCapitalization.words,
          decoration: orgInput('Place', icon: Icons.place_outlined),
        ),
        const SizedBox(height: 12),
        if (_campaignId == null && !_meeting) ...[
          TextField(
            controller: _campaign,
            textCapitalization: TextCapitalization.sentences,
            decoration: orgInput(camps.isEmpty ? 'Campaign (optional)' : 'Other campaign (optional)', icon: Icons.flag_outlined),
          ),
          const SizedBox(height: 12),
        ],
        TextField(
          controller: _notes,
          maxLines: 3,
          minLines: 1,
          textCapitalization: TextCapitalization.sentences,
          decoration: orgInput('Notes for members (optional)', icon: Icons.notes_rounded),
        ),
        const SizedBox(height: 8),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          activeThumbColor: Pal.red,
          value: _notify,
          onChanged: (v) => setState(() => _notify = v),
          title: Text(tr(widget.editing == null ? 'Tell the members now' : 'Tell the members about the change'),
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5)),
          subtitle: Text(tr('Everyone in this committee and below. Reminders go anyway.'),
              style: const TextStyle(fontSize: 12.5)),
        ),
        if (when != null)
          FormNote(
            icon: Icons.event_available_rounded,
            text: DateTime(_day!.year, _day!.month, _day!.day, _time!.hour, _time!.minute).isBefore(DateTime.now())
                ? '${tr('On')} $when · ${tr('Already over: it is saved to record what happened. Members are not told.')}'
                : '${tr('On')} $when',
          ),
        const SizedBox(height: 14),
        SendButton(
          label: widget.editing == null ? (_meeting ? 'Call the meeting' : 'Plan programme') : 'Save',
          icon: Icons.check_rounded,
          ready: _kind != null && _day != null && _time != null && _title.text.trim().length > 1,
          onPressed: _save,
        ),
      ],
    );
  }
}

/// When: a row of days (today, tomorrow and the next two weeks, or any other
/// date) and the usual times (or any other time), each one tap.
class _WhenPicker extends StatelessWidget {
  const _WhenPicker({
    required this.day,
    required this.time,
    required this.accent,
    required this.onDay,
    required this.onTime,
    required this.onOtherDay,
    required this.onOtherTime,
  });

  final DateTime? day;
  final TimeOfDay? time;
  final Color accent;
  final ValueChanged<DateTime> onDay;
  final ValueChanged<TimeOfDay> onTime;
  final VoidCallback onOtherDay;
  final VoidCallback onOtherTime;

  static const _times = [
    TimeOfDay(hour: 7, minute: 0),
    TimeOfDay(hour: 9, minute: 0),
    TimeOfDay(hour: 10, minute: 0),
    TimeOfDay(hour: 11, minute: 0),
    TimeOfDay(hour: 14, minute: 0),
    TimeOfDay(hour: 16, minute: 0),
    TimeOfDay(hour: 17, minute: 0),
    TimeOfDay(hour: 18, minute: 0),
    TimeOfDay(hour: 19, minute: 0),
  ];

  static bool _same(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final days = [for (var i = 0; i < 14; i++) today.add(Duration(days: i))];
    final chosen = day;
    final outside = chosen != null && !days.any((d) => _same(d, chosen));
    final t = time;
    final otherTime = t != null && !_times.contains(t);

    Widget dayCard(DateTime d, {String? top}) {
      final on = chosen != null && _same(d, chosen);
      final label = top ?? (_same(d, today) ? tr('Today') : _same(d, today.add(const Duration(days: 1))) ? tr('Tomorrow') : weekdayShort(d));
      return Padding(
        padding: const EdgeInsets.only(right: 8),
        child: InkWell(
          onTap: () => onDay(d),
          borderRadius: BorderRadius.circular(14),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            width: 64,
            padding: const EdgeInsets.symmetric(vertical: 7),
            decoration: BoxDecoration(
              color: on ? accent : Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: on ? accent : Pal.line),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: on ? Colors.white : Pal.muted, fontSize: 11, fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text('${d.day}', style: Pal.number(size: 20, color: on ? Colors.white : Pal.ink)),
                Text(monthShort(d), style: TextStyle(color: on ? Colors.white : Pal.muted, fontSize: 11)),
              ],
            ),
          ),
        ),
      );
    }

    Widget timeChip(String label, bool on, VoidCallback onTap, {IconData? icon}) => InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: on ? accent : Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: on ? accent : Pal.line),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[Icon(icon, size: 15, color: on ? Colors.white : accent), const SizedBox(width: 4)],
                Text(label, style: TextStyle(color: on ? Colors.white : Pal.ink, fontWeight: FontWeight.w600, fontSize: 13)),
              ],
            ),
          ),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(tr('Date'), style: const TextStyle(color: Pal.muted, fontWeight: FontWeight.w600, fontSize: 13)),
        const SizedBox(height: 8),
        SizedBox(
          height: 82,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              if (outside) dayCard(chosen, top: weekdayShort(chosen)),
              for (final d in days) dayCard(d),
              InkWell(
                onTap: onOtherDay,
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  width: 72,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Pal.line),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.calendar_month_rounded, color: accent, size: 22),
                      const SizedBox(height: 4),
                      Text(tr('Other date'),
                          textAlign: TextAlign.center,
                          style: TextStyle(color: accent, fontSize: 11, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Text(tr('Time'), style: const TextStyle(color: Pal.muted, fontWeight: FontWeight.w600, fontSize: 13)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final x in _times) timeChip(x.format(context), t == x, () => onTime(x)),
            timeChip(otherTime ? t.format(context) : tr('Other time'), otherTime, onOtherTime, icon: Icons.schedule_rounded),
          ],
        ),
      ],
    );
  }
}

/// After the programme: how many came, the type's count, one line, photos.
class _OutcomeSheet extends StatefulWidget {
  const _OutcomeSheet({required this.programme});

  final MoProgramme programme;

  @override
  State<_OutcomeSheet> createState() => _OutcomeSheetState();
}

class _OutcomeSheetState extends State<_OutcomeSheet> {
  late final _attended = TextEditingController(text: widget.programme.attended?.toString() ?? '');
  late final _count = TextEditingController(text: widget.programme.kindCount?.toString() ?? '');
  late final _outcome = TextEditingController(text: widget.programme.outcome);
  late final List<String> _kept = [...widget.programme.photos];
  final List<Uint8List> _new = [];
  String? _error;

  static const _max = 6;

  @override
  void dispose() {
    _attended.dispose();
    _count.dispose();
    _outcome.dispose();
    super.dispose();
  }

  Future<void> _addPhoto(ImageSource source) async {
    try {
      final shot = source == ImageSource.camera
          ? await ImagePicker().pickImage(source: source, maxWidth: 1600, imageQuality: 75)
          : null;
      final files = source == ImageSource.camera
          ? [if (shot != null) shot]
          : await ImagePicker().pickMultiImage(maxWidth: 1600, imageQuality: 75, limit: _max - _kept.length - _new.length);
      for (final f in files) {
        if (_kept.length + _new.length >= _max) break;
        _new.add(await f.readAsBytes());
      }
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) showOrgSnack(context, tr('Could not open the photos.'), kind: ToastKind.error);
    }
  }

  Future<void> _save() async {
    final n = int.tryParse(_attended.text.trim());
    if (n == null) {
      setState(() => _error = 'Enter how many took part.');
      return;
    }
    final store = MassOrgStore.instance;
    final navigator = Navigator.of(context);
    final ok = await runMemberAction(
      context,
      () async {
        final paths = [..._kept];
        for (final bytes in _new) {
          paths.add(await store.uploadPhoto(widget.programme.id, bytes));
        }
        await store.logProgramme(
          widget.programme,
          attended: n,
          kindCount: int.tryParse(_count.text.trim()),
          outcome: _outcome.text.trim(),
          photos: paths,
        );
      },
      done: tr('Saved.'),
    );
    if (ok && mounted) navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final store = MassOrgStore.instance;
    final p = widget.programme;
    final countLabel = store.kind(p.orgId, p.kind)?.countText;
    final room = _max - _kept.length - _new.length;
    return OrgSheet(
      title: 'What happened',
      subtitle: '${p.title} · ${formatDayMonth(p.startsAt)}',
      children: [
        if (p.going > 0)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text('${p.going} ${tr('said they would come.')}', style: const TextStyle(color: Pal.muted)),
          ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextField(
                controller: _attended,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(5)],
                decoration: orgInput('Took part', icon: Icons.groups_rounded).copyWith(errorText: trn(_error)),
              ),
            ),
            if (countLabel != null) ...[
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _count,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(5)],
                  decoration: orgInput(countLabel, icon: Icons.favorite_border_rounded),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _outcome,
          maxLength: 300,
          maxLines: 3,
          minLines: 2,
          textCapitalization: TextCapitalization.sentences,
          decoration: orgInput('One line on how it went', icon: Icons.short_text_rounded),
        ),
        const SizedBox(height: 4),
        Text('${tr('Photos')} (${_kept.length + _new.length}/$_max)',
            style: const TextStyle(color: Pal.muted, fontWeight: FontWeight.w600, fontSize: 13)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final path in _kept)
              _Thumb(
                child: _Photo(path: path, all: _kept),
                onRemove: () => setState(() => _kept.remove(path)),
              ),
            for (final bytes in _new)
              _Thumb(
                child: Image.memory(bytes, fit: BoxFit.cover),
                onRemove: () => setState(() => _new.remove(bytes)),
              ),
            if (room > 0) ...[
              _AddTile(icon: Icons.photo_camera_rounded, label: 'Camera', onTap: () => _addPhoto(ImageSource.camera)),
              _AddTile(icon: Icons.photo_library_rounded, label: 'Gallery', onTap: () => _addPhoto(ImageSource.gallery)),
            ],
          ],
        ),
        const FormNote(
          icon: Icons.child_care_rounded,
          text: 'At school programmes, keep children\'s faces out of the photos.',
        ),
        const SizedBox(height: 14),
        SendButton(label: 'Save', icon: Icons.check_rounded, ready: _attended.text.isNotEmpty, onPressed: _save),
      ],
    );
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({required this.child, required this.onRemove});

  final Widget child;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 78,
        height: 78,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ClipRRect(borderRadius: BorderRadius.circular(10), child: child),
            Positioned(
              right: 2,
              top: 2,
              child: GestureDetector(
                onTap: onRemove,
                child: const CircleAvatar(
                  radius: 11,
                  backgroundColor: Colors.black54,
                  child: Icon(Icons.close_rounded, size: 14, color: Colors.white),
                ),
              ),
            ),
          ],
        ),
      );
}

class _AddTile extends StatelessWidget {
  const _AddTile({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          width: 78,
          height: 78,
          decoration: BoxDecoration(
            color: Pal.cream,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Pal.line),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: Pal.red),
              const SizedBox(height: 4),
              Text(tr(label), style: const TextStyle(fontSize: 11.5, color: Pal.inkSoft)),
            ],
          ),
        ),
      );
}
