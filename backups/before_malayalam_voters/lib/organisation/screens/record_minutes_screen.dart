import 'package:flutter/material.dart' hide Text;

import '../data/org_models.dart';
import '../data/org_repository.dart';
import '../org_ui.dart';
import '../utils/org_format.dart';
import '../../l10n/l10n.dart';
import '../../home/party_style.dart' show Pal;

/// Minutes for one meeting: one box for each agenda point. A decision or a
/// task is added only where there was one. Pops with the number of tasks
/// given.
class RecordMinutesScreen extends StatefulWidget {
  const RecordMinutesScreen({super.key, required this.meetingId});

  final String meetingId;

  @override
  State<RecordMinutesScreen> createState() => _RecordMinutesScreenState();
}

/// A task being written, before it is saved.
class _Draft {
  _Draft({required this.agendaIndex, required this.assigneeId, String title = ''})
      : title = TextEditingController(text: title);

  final int? agendaIndex;
  final TextEditingController title;
  String assigneeId;
  DateTime due = dateOnly(DateTime.now()).add(const Duration(days: 7));
  bool missingTitle = false;
}

class _RecordMinutesScreenState extends State<RecordMinutesScreen> {
  final OrgRepository _repo = OrgRepository.instance;
  late final Meeting _meeting = _repo.meeting(widget.meetingId);
  late final OrgUnit _unit = _repo.unit(_meeting.unitId);
  late final List<TextEditingController> _notes = [
    for (var i = 0; i < _meeting.agenda.length; i++)
      TextEditingController(text: _meeting.noteFor(i)),
  ];
  late final List<TextEditingController> _decisionTexts = [
    for (var i = 0; i < _meeting.agenda.length; i++)
      TextEditingController(text: _meeting.decisionFor(i)),
  ];
  final TextEditingController _summary = TextEditingController();

  /// Agenda points with the decision box open.
  late final Set<int> _withDecision = {
    for (var i = 0; i < _meeting.agenda.length; i++)
      if (_meeting.decisionFor(i).isNotEmpty) i,
  };
  final List<_Draft> _drafts = [];

  String get _defaultAssignee =>
      _repo.secretaryOf(_unit.id)?.id ?? _unit.seats.first.memberId;

  bool get _hasInput =>
      _drafts.isNotEmpty ||
      _summary.text.trim().isNotEmpty ||
      _notes.any((c) => c.text.trim().isNotEmpty) ||
      _decisionTexts.any((c) => c.text.trim().isNotEmpty);

  @override
  void dispose() {
    for (final c in [..._notes, ..._decisionTexts]) {
      c.dispose();
    }
    for (final d in _drafts) {
      d.title.dispose();
    }
    _summary.dispose();
    super.dispose();
  }

  void _addTask(int? agendaIndex) {
    setState(() {
      _drafts.add(_Draft(
        agendaIndex: agendaIndex,
        assigneeId: _defaultAssignee,
        // Start from the decision written (or the agenda item); the
        // secretary edits it into the task.
        title: agendaIndex == null
            ? ''
            : _decisionTexts[agendaIndex].text.trim().isNotEmpty
                ? _decisionTexts[agendaIndex].text.trim()
                : '${tr('Follow up')}: ${_meeting.agenda[agendaIndex]}',
      ));
    });
  }

  void _removeTask(_Draft d) {
    setState(() => _drafts.remove(d));
    d.title.dispose();
  }

  Future<void> _pickDue(_Draft d) async {
    final today = dateOnly(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: d.due,
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)),
    );
    if (picked != null) setState(() => d.due = picked);
  }

  void _save() {
    var missing = false;
    for (final d in _drafts) {
      d.missingTitle = d.title.text.trim().isEmpty;
      missing |= d.missingTitle;
    }
    if (missing) {
      setState(() {});
      showOrgSnack(context, 'Write what each task is, or remove the empty ones.');
      return;
    }
    final notes = [for (final c in _notes) c.text.trim()];
    final decided = [for (final c in _decisionTexts) c.text.trim()];
    final summary = _summary.text.trim();
    final saved = _repo.recordMinutes(
      _meeting.id,
      summary: summary.isNotEmpty || notes.any((n) => n.isNotEmpty) || decided.any((d) => d.isNotEmpty) || _drafts.isNotEmpty
          ? summary
          : 'Meeting held. Minutes to be added.',
      agendaNotes: notes,
      agendaDecisions: decided,
      decisions: [
        for (final d in _drafts)
          (
            agendaIndex: d.agendaIndex,
            title: d.title.text.trim(),
            assigneeId: d.assigneeId,
            due: d.due,
          ),
      ],
    );
    Navigator.of(context).pop(saved.length);
  }

  Future<bool> _confirmDiscard() async {
    if (!_hasInput) return true;
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: OrgColors.background,
        title: const Text('Discard these minutes?'),
        content: const Text('What you have written will not be saved.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep writing'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: FilledButton.styleFrom(backgroundColor: OrgColors.brandRed),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    return discard ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final general = _drafts.where((d) => d.agendaIndex == null).toList();
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final navigator = Navigator.of(context);
        if (await _confirmDiscard()) navigator.pop();
      },
      child: Scaffold(
        backgroundColor: OrgColors.background,
        appBar: AppBar(
          backgroundColor: OrgColors.background,
          surfaceTintColor: Colors.transparent,
          titleSpacing: 0,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Write minutes',
                style: TextStyle(fontFamily: Pal.serifFont, fontFamilyFallback: Pal.serifFallback, letterSpacing: -0.3, fontWeight: FontWeight.w600, fontSize: 19),
              ),
              Text(
                '${_unit.name} · ${formatDate(_meeting.startsAt)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontFamily: Pal.sansFont, fontFamilyFallback: Pal.sansFallback, color: OrgColors.muted, fontSize: 12.5, fontWeight: FontWeight.w400),
              ),
            ],
          ),
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            const Text('Write what was discussed. Decisions and tasks are optional.',
                style: TextStyle(color: OrgColors.muted, fontSize: 13.5, height: 1.4)),
            const SizedBox(height: 14),
            for (var i = 0; i < _meeting.agenda.length; i++) ...[
              _AgendaCard(
                number: i + 1,
                title: _meeting.agenda[i],
                notes: _notes[i],
                decision: _withDecision.contains(i) ? _decisionTexts[i] : null,
                tasks: [for (final d in _drafts.where((d) => d.agendaIndex == i)) _taskEditor(d)],
                onAddDecision: () => setState(() => _withDecision.add(i)),
                onRemoveDecision: () => setState(() {
                  _decisionTexts[i].clear();
                  _withDecision.remove(i);
                }),
                onAddTask: () => _addTask(i),
              ),
              const SizedBox(height: 12),
            ],
            for (final d in general) ...[_taskEditor(d), const SizedBox(height: 12)],
            TextField(
              controller: _summary,
              minLines: 2,
              maxLines: 5,
              textCapitalization: TextCapitalization.sentences,
              decoration: orgInput(
                'Anything else? (optional)',
                hint: 'Anything else to record about the meeting',
              ),
            ),
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerLeft,
              child: _AddButton(label: 'Task not on the agenda', onTap: () => _addTask(null)),
            ),
          ],
        ),
        bottomNavigationBar: SafeArea(
          minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FilledButton.icon(
                onPressed: _save,
                style: orgFilledButton,
                icon: const Icon(Icons.check_rounded),
                label: Text(
                  _drafts.isEmpty
                      ? 'Save minutes'
                      : 'Save minutes · ${_drafts.length} '
                          '${_drafts.length == 1 ? 'task' : 'tasks'}',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _taskEditor(_Draft d) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: d.missingTitle ? OrgColors.brandRed : OrgColors.line,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.assignment_turned_in_rounded, size: 17, color: OrgColors.brandRed),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'Task',
                  style: TextStyle(
                    color: OrgColors.brandRed,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              IconButton(
                tooltip: tr('Remove task'),
                visualDensity: VisualDensity.compact,
                onPressed: () => _removeTask(d),
                icon: const Icon(Icons.close_rounded, size: 18, color: OrgColors.muted),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: d.title,
                  minLines: 1,
                  maxLines: 3,
                  textCapitalization: TextCapitalization.sentences,
                  onChanged: (_) {
                    if (d.missingTitle) setState(() => d.missingTitle = false);
                  },
                  decoration: orgInput('What has to be done?').copyWith(
                    errorText: trn(d.missingTitle ? 'Write what has to be done' : null),
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: d.assigneeId,
                  isExpanded: true,
                  decoration: orgInput('Who will do it', icon: Icons.person_outline_rounded),
                  items: [
                    for (final seat in _unit.seats)
                      DropdownMenuItem(
                        value: seat.memberId,
                        child: Text(
                          '${_repo.member(seat.memberId).name} · '
                          '${seat.role.labelAt(_unit.level)}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (value) {
                    if (value != null) setState(() => d.assigneeId = value);
                  },
                ),
                const SizedBox(height: 10),
                PickerField(
                  icon: Icons.event_outlined,
                  label: 'Due date',
                  value: formatDate(d.due),
                  onTap: () => _pickDue(d),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AgendaCard extends StatelessWidget {
  const _AgendaCard({
    required this.number,
    required this.title,
    required this.notes,
    required this.decision,
    required this.tasks,
    required this.onAddDecision,
    required this.onRemoveDecision,
    required this.onAddTask,
  });

  final int number;
  final String title;
  final TextEditingController notes;

  /// Null until the secretary adds a decision.
  final TextEditingController? decision;
  final List<Widget> tasks;
  final VoidCallback onAddDecision;
  final VoidCallback onRemoveDecision;
  final VoidCallback onAddTask;

  @override
  Widget build(BuildContext context) {
    return OrgCard(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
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
                  child: Text(title,
                      style: const TextStyle(
                          color: OrgColors.text, fontSize: 15, fontWeight: FontWeight.w600, height: 1.3)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: notes,
            minLines: 2,
            maxLines: 6,
            textCapitalization: TextCapitalization.sentences,
            decoration: orgInput('What was discussed?'),
          ),
          if (decision != null) ...[
            const SizedBox(height: 10),
            TextField(
              controller: decision,
              minLines: 1,
              maxLines: 4,
              autofocus: decision!.text.isEmpty,
              textCapitalization: TextCapitalization.sentences,
              decoration: orgInput('What was decided?').copyWith(
                suffixIcon: IconButton(
                  tooltip: tr('Remove decision'),
                  onPressed: onRemoveDecision,
                  icon: const Icon(Icons.close_rounded, size: 18, color: OrgColors.muted),
                ),
              ),
            ),
          ],
          for (final t in tasks) ...[const SizedBox(height: 10), t],
          const SizedBox(height: 2),
          Wrap(
            spacing: 4,
            children: [
              if (decision == null) _AddButton(label: 'Decision', onTap: onAddDecision),
              _AddButton(label: 'Task', onTap: onAddTask),
            ],
          ),
        ],
      ),
    );
  }
}

class _AddButton extends StatelessWidget {
  const _AddButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => TextButton.icon(
        onPressed: onTap,
        style: TextButton.styleFrom(
          foregroundColor: OrgColors.brandRed,
          padding: const EdgeInsets.symmetric(horizontal: 8),
        ),
        icon: const Icon(Icons.add_rounded, size: 18),
        label: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
      );
}

/// Numbered red circle used for agenda items.
class AgendaNumber extends StatelessWidget {
  const AgendaNumber(this.number, {super.key});

  final int number;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 24,
      height: 24,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: OrgColors.brandRed.withValues(alpha: 0.10),
      ),
      child: Text(
        '$number',
        style: const TextStyle(
          color: OrgColors.brandRed,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
