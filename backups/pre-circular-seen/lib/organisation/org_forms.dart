import 'package:flutter/material.dart' hide Text;

import 'data/org_models.dart';
import 'data/org_repository.dart';
import 'org_ui.dart';
import 'utils/org_format.dart';
import '../l10n/l10n.dart';

Future<Meeting?> showScheduleMeetingSheet(BuildContext context, OrgUnit unit) =>
    showOrgSheet<Meeting>(context, _ScheduleMeetingForm(unit: unit));

Future<ActionItem?> showAddActionSheet(
  BuildContext context,
  OrgUnit unit, {
  String? meetingId,
}) =>
    showOrgSheet<ActionItem>(context, _AddActionForm(unit: unit, meetingId: meetingId));

class _ScheduleMeetingForm extends StatefulWidget {
  const _ScheduleMeetingForm({required this.unit});

  final OrgUnit unit;

  @override
  State<_ScheduleMeetingForm> createState() => _ScheduleMeetingFormState();
}

class _ScheduleMeetingFormState extends State<_ScheduleMeetingForm> {
  late final TextEditingController _title =
      TextEditingController(text: '${widget.unit.level.title} meeting');
  late final TextEditingController _venue =
      TextEditingController(text: defaultVenueFor(widget.unit));
  final TextEditingController _agenda = TextEditingController();
  DateTime _date = dateOnly(DateTime.now()).add(const Duration(days: 7));
  TimeOfDay _time = const TimeOfDay(hour: 10, minute: 0);
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _venue.dispose();
    _agenda.dispose();
    super.dispose();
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
    final agenda = _agenda.text
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();
    final venue = _venue.text.trim();
    final meeting = OrgRepository.instance.scheduleMeeting(
      unitId: widget.unit.id,
      title: title,
      startsAt: DateTime(_date.year, _date.month, _date.day, _time.hour, _time.minute),
      venue: venue.isEmpty ? 'To be announced' : venue,
      agenda: agenda.isEmpty ? ['Agenda to be circulated'] : agenda,
    );
    Navigator.of(context).pop(meeting);
  }

  @override
  Widget build(BuildContext context) {
    return OrgSheet(
      title: 'Schedule a meeting',
      subtitle: widget.unit.name,
      children: [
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
        const SizedBox(height: 12),
        TextField(
          controller: _agenda,
          minLines: 3,
          maxLines: 6,
          textCapitalization: TextCapitalization.sentences,
          decoration: orgInput(
            'Agenda',
            hint: 'One item per line',
            icon: Icons.format_list_numbered_rounded,
          ),
        ),
        const SizedBox(height: 18),
        FilledButton(
          onPressed: _save,
          style: orgFilledButton,
          child: const Text('Schedule meeting'),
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
  late String _assigneeId = widget.unit.seats.first.memberId;
  DateTime _due = dateOnly(DateTime.now()).add(const Duration(days: 7));
  String? _error;

  @override
  void dispose() {
    _title.dispose();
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
    if (title.isEmpty) {
      setState(() => _error = 'Describe the task.');
      return;
    }
    final action = OrgRepository.instance.addAction(
      unitId: widget.unit.id,
      title: title,
      assigneeId: _assigneeId,
      due: _due,
      meetingId: widget.meetingId,
    );
    Navigator.of(context).pop(action);
  }

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final isDecision = widget.meetingId != null;
    return OrgSheet(
      title: isDecision ? 'Record a decision' : 'Add a task',
      subtitle: widget.unit.name,
      children: [
        TextField(
          controller: _title,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: orgInput('What needs to be done?', icon: Icons.task_alt_rounded)
              .copyWith(errorText: trn(_error)),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: _assigneeId,
          isExpanded: true,
          decoration: orgInput('Responsible', icon: Icons.person_outline_rounded),
          items: [
            for (final seat in widget.unit.seats)
              DropdownMenuItem(
                value: seat.memberId,
                child: Text(
                  '${repo.member(seat.memberId).name} · ${seat.role.labelAt(widget.unit.level)}',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: (value) {
            if (value != null) setState(() => _assigneeId = value);
          },
        ),
        const SizedBox(height: 12),
        PickerField(
          icon: Icons.event_outlined,
          label: 'Due date',
          value: formatDate(_due),
          onTap: _pickDue,
        ),
        const SizedBox(height: 18),
        FilledButton(
          onPressed: _save,
          style: orgFilledButton,
          child: Text(isDecision ? 'Save decision' : 'Add task'),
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
