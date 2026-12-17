import 'package:flutter/material.dart' hide Text;

import '../data/org_models.dart';
import '../data/org_repository.dart';
import '../org_ui.dart';
import '../utils/org_format.dart';
import '../../l10n/l10n.dart';
import '../../home/party_style.dart' show Pal;

/// Minutes for one meeting: what was discussed under each agenda item and
/// the decisions taken. Saving turns every decision into a task for the
/// person responsible. Pops with the number of decisions saved.
class RecordMinutesScreen extends StatefulWidget {
  const RecordMinutesScreen({super.key, required this.meetingId});

  final String meetingId;

  @override
  State<RecordMinutesScreen> createState() => _RecordMinutesScreenState();
}

/// A decision being written, before it is saved.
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

  void _addDecision(int? agendaIndex) {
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

  void _removeDecision(_Draft d) {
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
      showOrgSnack(context, 'Describe each decision, or remove the empty ones.');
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
                'Record minutes',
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
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: OrgColors.info.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: OrgColors.info.withValues(alpha: 0.2)),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline_rounded, color: OrgColors.info, size: 20),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Note what was discussed under each agenda item and the '
                      'decisions taken. Each decision goes to the person '
                      'responsible as a task.',
                      style: TextStyle(color: OrgColors.text, fontSize: 13, height: 1.35),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            for (var i = 0; i < _meeting.agenda.length; i++) ...[
              _AgendaCard(
                number: i + 1,
                title: _meeting.agenda[i],
                notes: _notes[i],
                decision: _decisionTexts[i],
                decisions: [
                  for (final d in _drafts.where((d) => d.agendaIndex == i))
                    _decisionEditor(d),
                ],
                onAddDecision: () => _addDecision(i),
              ),
              const SizedBox(height: 12),
            ],
            OrgCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Other decisions',
                    style: TextStyle(
                      color: OrgColors.text,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  const Text(
                    'Anything decided outside the agenda.',
                    style: TextStyle(color: OrgColors.muted, fontSize: 12.5),
                  ),
                  for (final d in general) ...[
                    const SizedBox(height: 10),
                    _decisionEditor(d),
                  ],
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => _addDecision(null),
                      style: TextButton.styleFrom(foregroundColor: OrgColors.brandRed),
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('Add decision'),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _summary,
              minLines: 2,
              maxLines: 5,
              textCapitalization: TextCapitalization.sentences,
              decoration: orgInput(
                'Summary (optional)',
                hint: 'Anything else to record about the meeting',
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
              if (_unit.parentId != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.call_split_rounded, size: 15, color: OrgColors.muted),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          'The report and attendance reach every committee above, up to the State.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: OrgColors.muted, fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ),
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

  Widget _decisionEditor(_Draft d) {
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
              const Icon(Icons.gavel_rounded, size: 16, color: OrgColors.deepRed),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'Decision',
                  style: TextStyle(
                    color: OrgColors.deepRed,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              IconButton(
                tooltip: tr('Remove decision'),
                visualDensity: VisualDensity.compact,
                onPressed: () => _removeDecision(d),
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
                  decoration: orgInput('What was decided?').copyWith(
                    errorText: trn(d.missingTitle ? 'Describe the decision' : null),
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: d.assigneeId,
                  isExpanded: true,
                  decoration: orgInput('Responsible', icon: Icons.person_outline_rounded),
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
    required this.decisions,
    required this.onAddDecision,
  });

  final int number;
  final String title;
  final TextEditingController notes;
  final TextEditingController decision;
  final List<Widget> decisions;
  final VoidCallback onAddDecision;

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
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      height: 1.3,
                    ),
                  ),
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
            decoration: orgInput('Summary of discussion', hint: 'What was discussed?'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: decision,
            minLines: 1,
            maxLines: 4,
            textCapitalization: TextCapitalization.sentences,
            decoration: orgInput('Decision', hint: 'What was decided?', icon: Icons.gavel_rounded),
          ),
          for (final d in decisions) ...[const SizedBox(height: 10), d],
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: onAddDecision,
              style: TextButton.styleFrom(foregroundColor: OrgColors.brandRed),
              icon: const Icon(Icons.assignment_ind_outlined, size: 18),
              label: const Text('Make it a task'),
            ),
          ),
        ],
      ),
    );
  }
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
