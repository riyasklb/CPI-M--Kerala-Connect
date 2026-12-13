import 'package:flutter/material.dart' hide Text;

import '../backend/backend.dart';
import 'data/org_models.dart';
import 'data/org_repository.dart';
import 'org_ui.dart';
import 'utils/org_format.dart';
import '../l10n/l10n.dart';

Future<Meeting?> showScheduleMeetingSheet(BuildContext context, OrgUnit unit, {DateTime? date}) =>
    showOrgSheet<Meeting>(context, _ScheduleMeetingForm(unit: unit, date: date));

Future<ActionItem?> showAddActionSheet(
  BuildContext context,
  OrgUnit unit, {
  String? meetingId,
}) =>
    showOrgSheet<ActionItem>(context, _AddActionForm(unit: unit, meetingId: meetingId));

class _ScheduleMeetingForm extends StatefulWidget {
  const _ScheduleMeetingForm({required this.unit, this.date});

  final OrgUnit unit;

  /// The day to start on (from the calendar); a week from today otherwise.
  final DateTime? date;

  @override
  State<_ScheduleMeetingForm> createState() => _ScheduleMeetingFormState();
}

class _ScheduleMeetingFormState extends State<_ScheduleMeetingForm> {
  MeetingKind _kind = MeetingKind.committee;
  late final TextEditingController _title =
      TextEditingController(text: tr('${widget.unit.level.title} meeting'));
  late final TextEditingController _venue =
      TextEditingController(text: defaultVenueFor(widget.unit));
  final List<TextEditingController> _agenda = [TextEditingController()];
  late DateTime _date = widget.date ?? dateOnly(DateTime.now()).add(const Duration(days: 7));
  TimeOfDay _time = const TimeOfDay(hour: 17, minute: 0);
  String? _error;

  /// Only a local committee calls a general body.
  bool get _canCallGeneralBody => widget.unit.level == OrgLevel.local;

  @override
  void dispose() {
    _title.dispose();
    _venue.dispose();
    for (final c in _agenda) {
      c.dispose();
    }
    super.dispose();
  }

  void _setKind(MeetingKind k) {
    setState(() {
      _kind = k;
      _title.text = k == MeetingKind.generalBody
          ? tr('General body')
          : tr('${widget.unit.level.title} meeting');
    });
  }

  int get _invited {
    final repo = OrgRepository.instance;
    if (_kind == MeetingKind.generalBody) {
      return repo.membersHomedWithin(widget.unit.id, activeOnly: true).length;
    }
    return widget.unit.seats.where((s) => repo.member(s.memberId).isActive).length;
  }

  Future<void> _pickDate() async {
    final today = dateOnly(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(context: context, initialTime: _time);
    if (picked != null) setState(() => _time = picked);
  }

  void _save() {
    final title = _title.text.trim();
    if (title.isEmpty) {
      setState(() => _error = 'Give the meeting a title.');
      return;
    }
    final agenda = _agenda.map((c) => c.text.trim()).where((t) => t.isNotEmpty).toList();
    final venue = _venue.text.trim();
    final meeting = OrgRepository.instance.scheduleMeeting(
      unitId: widget.unit.id,
      title: title,
      startsAt: DateTime(_date.year, _date.month, _date.day, _time.hour, _time.minute),
      venue: venue.isEmpty ? 'To be announced' : venue,
      agenda: agenda.isEmpty ? ['Agenda to be circulated'] : agenda,
      kind: _kind,
    );
    Navigator.of(context).pop(meeting);
  }

  @override
  Widget build(BuildContext context) {
    final general = _kind == MeetingKind.generalBody;
    return OrgSheet(
      title: 'New meeting',
      subtitle: widget.unit.name,
      children: [
        if (_canCallGeneralBody) ...[
          const Text('Type of meeting',
              style: TextStyle(fontWeight: FontWeight.w700, color: OrgColors.text, fontSize: 13.5)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final k in MeetingKind.values)
                ChoiceChip(
                  label: Text(k.label),
                  selected: _kind == k,
                  onSelected: (_) => _setKind(k),
                  selectedColor: const Color(0xFF8E2157),
                  labelStyle: TextStyle(
                    color: _kind == k ? Colors.white : OrgColors.text,
                    fontWeight: FontWeight.w700,
                  ),
                  backgroundColor: Colors.white,
                  side: const BorderSide(color: OrgColors.line),
                  showCheckmark: false,
                ),
            ],
          ),
          const SizedBox(height: 14),
        ],
        TextField(
          controller: _title,
          textCapitalization: TextCapitalization.sentences,
          decoration: orgInput('Title', icon: Icons.title_rounded).copyWith(errorText: trn(_error)),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: PickerField(
                icon: Icons.calendar_today_rounded,
                label: 'Date',
                value: formatDate(_date),
                onTap: _pickDate,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: PickerField(
                icon: Icons.schedule_rounded,
                label: 'Time',
                value: _time.format(context),
                onTap: _pickTime,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _venue,
          decoration: orgInput('Venue', icon: Icons.place_outlined),
        ),
        const SizedBox(height: 16),
        const Text('Agenda', style: TextStyle(fontWeight: FontWeight.w700, color: OrgColors.text, fontSize: 13.5)),
        const SizedBox(height: 8),
        for (final (i, c) in _agenda.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 13,
                  backgroundColor: OrgColors.deepRed,
                  child: Text('${i + 1}',
                      style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: c,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: orgInput(i == 0 ? 'First point' : 'Point ${i + 1}'),
                  ),
                ),
                if (_agenda.length > 1)
                  IconButton(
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
            label: const Text('Add a point'),
          ),
        ),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFFDF2F6),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFF2D3DF)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.groups_rounded, color: Color(0xFF8E2157), size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Invitations (automatic)',
                        style: TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF8E2157), fontSize: 13)),
                    const SizedBox(height: 2),
                    Text(
                      '${general ? '$_invited ${tr('members of every branch below')}' : '$_invited ${tr('committee members')}'}'
                      ' · ${tr('reminders the evening before (6 pm) and that morning (7 am)')}',
                      style: const TextStyle(color: Color(0xFF7A2148), fontSize: 12.5, height: 1.35),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        FilledButton.icon(
          onPressed: _save,
          style: orgFilledButton,
          icon: const Icon(Icons.event_rounded),
          label: const Text('Schedule meeting'),
        ),
      ],
    );
  }
}

class _AddActionForm extends StatefulWidget {
  const _AddActionForm({required this.unit, this.meetingId});

  final OrgUnit unit;
  final String? meetingId;

  @override
  State<_AddActionForm> createState() => _AddActionFormState();
}

class _AddActionFormState extends State<_AddActionForm> {
  final TextEditingController _title = TextEditingController();
  final TextEditingController _details = TextEditingController();
  late final Set<String> _assignees = {};
  TaskKind? _kind;
  DateTime _due = dateOnly(DateTime.now()).add(const Duration(days: 7));
  String? _error;
  String? _assigneeError;

  /// Who can be given the task: everyone on this committee (for a branch,
  /// its members), active ones only.
  List<Seat> get _people => [
        for (final s in widget.unit.seats)
          if (OrgRepository.instance.member(s.memberId).isActive) s,
      ];

  @override
  void dispose() {
    _title.dispose();
    _details.dispose();
    super.dispose();
  }

  Future<void> _pickDue() async {
    final today = dateOnly(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: _due,
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)),
    );
    if (picked != null) setState(() => _due = picked);
  }

  void _setKind(TaskKind k) {
    setState(() {
      final old = _kind;
      _kind = k;
      // Fill the title from the type, unless the secretary wrote their own.
      if (_title.text.trim().isEmpty || (old != null && _title.text.trim() == tr(old.label))) {
        _title.text = k == TaskKind.other ? '' : tr(k.label);
      }
    });
  }

  void _save() {
    final title = _title.text.trim();
    setState(() {
      _error = title.isEmpty ? 'Describe the task.' : null;
      _assigneeError = _assignees.isEmpty ? 'Choose who will do it.' : null;
    });
    if (_error != null || _assigneeError != null) return;
    final repo = OrgRepository.instance;
    final group = _assignees.length > 1 ? Backend.newId() : null;
    ActionItem? first;
    for (final id in _assignees) {
      final a = repo.addAction(
        unitId: widget.unit.id,
        title: title,
        assigneeId: id,
        due: _due,
        meetingId: widget.meetingId,
        kind: _kind ?? TaskKind.other,
        details: _details.text.trim(),
        groupId: group,
      );
      first ??= a;
    }
    Navigator.of(context).pop(first);
  }

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final isDecision = widget.meetingId != null;
    return OrgSheet(
      title: isDecision ? 'Record a decision' : 'Give party work',
      subtitle: widget.unit.name,
      children: [
        const Text('Type of work', style: TextStyle(fontWeight: FontWeight.w700, color: OrgColors.text, fontSize: 13.5)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final k in TaskKind.values)
              ChoiceChip(
                label: Text(k.label),
                selected: _kind == k,
                onSelected: (_) => _setKind(k),
                selectedColor: const Color(0xFF8E2157),
                labelStyle: TextStyle(
                  color: _kind == k ? Colors.white : OrgColors.text,
                  fontWeight: FontWeight.w600,
                ),
                backgroundColor: Colors.white,
                side: const BorderSide(color: OrgColors.line),
                showCheckmark: false,
              ),
          ],
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _title,
          textCapitalization: TextCapitalization.sentences,
          decoration: orgInput('What needs to be done?', icon: Icons.task_alt_rounded)
              .copyWith(errorText: trn(_error)),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _details,
          minLines: 2,
          maxLines: 5,
          textCapitalization: TextCapitalization.sentences,
          decoration: orgInput('Details', hint: 'e.g. Booth 185: add new voters, mark those who died',
              icon: Icons.notes_rounded),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            const Expanded(
              child: Text('Who will do it', style: TextStyle(fontWeight: FontWeight.w700, color: OrgColors.text, fontSize: 13.5)),
            ),
            if (_assignees.isNotEmpty)
              Text('${_assignees.length} ${tr('chosen')}',
                  style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final seat in _people)
              FilterChip(
                avatar: CircleAvatar(
                  backgroundColor: _assignees.contains(seat.memberId) ? Colors.white : OrgColors.line,
                  child: Text(repo.member(seat.memberId).initials,
                      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: OrgColors.deepRed)),
                ),
                label: Text(repo.member(seat.memberId).name),
                selected: _assignees.contains(seat.memberId),
                onSelected: (on) => setState(() {
                  on ? _assignees.add(seat.memberId) : _assignees.remove(seat.memberId);
                  _assigneeError = null;
                }),
                selectedColor: OrgColors.brandRed,
                labelStyle: TextStyle(
                  color: _assignees.contains(seat.memberId) ? Colors.white : OrgColors.text,
                  fontWeight: FontWeight.w600,
                ),
                backgroundColor: Colors.white,
                side: const BorderSide(color: OrgColors.line),
                showCheckmark: false,
              ),
          ],
        ),
        if (_assigneeError != null) ...[
          const SizedBox(height: 6),
          Text(tr(_assigneeError!), style: const TextStyle(color: OrgColors.brandRed, fontSize: 12.5)),
        ],
        const SizedBox(height: 14),
        PickerField(
          icon: Icons.event_outlined,
          label: 'Due date',
          value: formatDate(_due),
          onTap: _pickDue,
        ),
        const SizedBox(height: 6),
        const Text('A reminder goes out the evening before the due date.',
            style: TextStyle(color: OrgColors.muted, fontSize: 12)),
        const SizedBox(height: 18),
        FilledButton(
          onPressed: _save,
          style: orgFilledButton,
          child: Text(isDecision
              ? 'Save decision'
              : _assignees.length > 1
                  ? '${tr('Give to')} ${_assignees.length} ${tr('people')}'
                  : 'Give task'),
        ),
      ],
    );
  }
}

Future<Circular?> showIssueCircularSheet(BuildContext context, OrgUnit unit) =>
    showOrgSheet<Circular>(context, _IssueCircularForm(unit: unit));

/// Asks for an optional note. Returns null if cancelled.
Future<String?> showNoteDialog(
  BuildContext context, {
  required String title,
  required String hint,
}) =>
    showDialog<String>(
      context: context,
      builder: (_) => _NoteDialog(title: title, hint: hint),
    );

class _IssueCircularForm extends StatefulWidget {
  const _IssueCircularForm({required this.unit});

  final OrgUnit unit;

  @override
  State<_IssueCircularForm> createState() => _IssueCircularFormState();
}

class _IssueCircularFormState extends State<_IssueCircularForm> {
  final TextEditingController _title = TextEditingController();
  final TextEditingController _body = TextEditingController();
  DateTime _due = dateOnly(DateTime.now()).add(const Duration(days: 7));
  CircularPriority _priority = CircularPriority.normal;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _pickDue() async {
    final today = dateOnly(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: _due,
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)),
    );
    if (picked != null) setState(() => _due = picked);
  }

  void _save() {
    final title = _title.text.trim();
    final body = _body.text.trim();
    if (title.isEmpty || body.isEmpty) {
      setState(() => _error = 'Add a subject and a message.');
      return;
    }
    final circular = OrgRepository.instance.issueCircular(
      fromUnitId: widget.unit.id,
      title: title,
      body: body,
      dueBy: _due,
      priority: _priority,
    );
    Navigator.of(context).pop(circular);
  }

  @override
  Widget build(BuildContext context) {
    final count = OrgRepository.instance.childrenOf(widget.unit.id).length;
    final below = widget.unit.level.below!;
    final noun = (count == 1 ? below.title : below.plural).toLowerCase();
    return OrgSheet(
      title: 'Issue a circular',
      subtitle: 'From ${widget.unit.name}',
      children: [
        TextField(
          controller: _title,
          textCapitalization: TextCapitalization.sentences,
          decoration: orgInput('Subject', icon: Icons.subject_rounded)
              .copyWith(errorText: trn(_error)),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _body,
          minLines: 4,
          maxLines: 8,
          textCapitalization: TextCapitalization.sentences,
          decoration: orgInput('Message', hint: 'What should the committees do?'),
        ),
        const SizedBox(height: 12),
        SegmentedButton<CircularPriority>(
          segments: const [
            ButtonSegment(
              value: CircularPriority.normal,
              label: Text('Normal'),
              icon: Icon(Icons.mail_outline_rounded),
            ),
            ButtonSegment(
              value: CircularPriority.urgent,
              label: Text('Urgent'),
              icon: Icon(Icons.priority_high_rounded),
            ),
          ],
          selected: {_priority},
          onSelectionChanged: (s) => setState(() => _priority = s.first),
          style: SegmentedButton.styleFrom(
            backgroundColor: Colors.white,
            selectedBackgroundColor: OrgColors.brandRed.withValues(alpha: 0.12),
            selectedForegroundColor: OrgColors.brandRed,
          ),
        ),
        const SizedBox(height: 12),
        PickerField(
          icon: Icons.flag_outlined,
          label: 'Reply by',
          value: formatDate(_due),
          onTap: _pickDue,
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: OrgColors.line),
          ),
          child: Row(
            children: [
              Icon(below.icon, color: below.color),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Goes to all $count $noun under this committee',
                  style: const TextStyle(color: OrgColors.text, fontSize: 13),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        FilledButton(
          onPressed: _save,
          style: orgFilledButton,
          child: const Text('Send circular'),
        ),
      ],
    );
  }
}

class _NoteDialog extends StatefulWidget {
  const _NoteDialog({required this.title, required this.hint});

  final String title;
  final String hint;

  @override
  State<_NoteDialog> createState() => _NoteDialogState();
}

class _NoteDialogState extends State<_NoteDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: OrgColors.background,
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        minLines: 3,
        maxLines: 6,
        textCapitalization: TextCapitalization.sentences,
        decoration: orgInput('Note', hint: widget.hint),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text.trim()),
          style: FilledButton.styleFrom(backgroundColor: OrgColors.brandRed),
          child: const Text('Save'),
        ),
      ],
    );
  }
}
