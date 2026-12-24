import 'package:flutter/material.dart' hide Text;

import '../../backend/backend.dart';
import '../../l10n/l10n.dart';
import '../data/org_models.dart';
import '../data/org_repository.dart';
import '../org_ui.dart';
import '../utils/org_format.dart';

/// Moves a meeting to a new time or place. Those called are told by the
/// server ("Meeting changed").
Future<void> showMoveMeetingSheet(BuildContext context, Meeting meeting) {
  return showOrgSheet<void>(context, _MoveMeetingSheet(meeting: meeting));
}

/// Asks, then cancels a meeting that has not happened yet. Those called are
/// told by the server ("Meeting cancelled"). Closes the meeting page.
Future<void> confirmCancelMeeting(BuildContext context, Meeting meeting) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Cancel this meeting?'),
      content: Text('${meeting.title}\n${formatDate(meeting.startsAt)}, ${formatTime(meeting.startsAt)}\n\n'
          '${tr('Everyone called will get a notice that it is cancelled.')}'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep it')),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          style: FilledButton.styleFrom(backgroundColor: OrgColors.brandRed),
          child: const Text('Cancel meeting'),
        ),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  try {
    await Backend.cancelMeeting(meeting.id);
  } on MemberActionError catch (e) {
    if (context.mounted) showOrgSnack(context, e.message);
    return;
  }
  if (!context.mounted) return;
  Navigator.of(context).pop();
  OrgRepository.instance.forgetMeeting(meeting.id);
  showOrgSnack(context, tr('Meeting cancelled. Everyone called has been told.'));
}

class _MoveMeetingSheet extends StatefulWidget {
  const _MoveMeetingSheet({required this.meeting});

  final Meeting meeting;

  @override
  State<_MoveMeetingSheet> createState() => _MoveMeetingSheetState();
}

class _MoveMeetingSheetState extends State<_MoveMeetingSheet> {
  late DateTime _day = widget.meeting.startsAt;
  late TimeOfDay _time = TimeOfDay.fromDateTime(widget.meeting.startsAt);
  late final _venue = TextEditingController(text: widget.meeting.venue);
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _venue.dispose();
    super.dispose();
  }

  DateTime get _when => DateTime(_day.year, _day.month, _day.day, _time.hour, _time.minute);

  Future<void> _pickDay() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _day.isBefore(now) ? now : _day,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (d != null) setState(() => _day = d);
  }

  Future<void> _pickTime() async {
    final t = await showTimePicker(context: context, initialTime: _time);
    if (t != null) setState(() => _time = t);
  }

  Future<void> _save() async {
    if (!_when.isAfter(DateTime.now())) {
      setState(() => _error = tr('Choose a time that has not passed.'));
      return;
    }
    if (_venue.text.trim().isEmpty) {
      setState(() => _error = tr('Write where it will be held.'));
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await OrgRepository.instance.moveMeeting(widget.meeting.id, _when, _venue.text.trim());
      if (!mounted) return;
      Navigator.pop(context);
      showOrgSnack(context, tr('Meeting changed. Everyone called has been told.'));
    } on MemberActionError catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return OrgSheet(
      title: 'Change time or place',
      subtitle: widget.meeting.title,
      children: [
        PickerField(icon: Icons.event_rounded, label: 'Date', value: formatDate(_day), onTap: _pickDay),
        const SizedBox(height: 12),
        PickerField(
          icon: Icons.schedule_rounded,
          label: 'Time',
          value: formatTime(_when),
          onTap: _pickTime,
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _venue,
          textCapitalization: TextCapitalization.sentences,
          decoration: orgInput('Venue', icon: Icons.place_outlined),
        ),
        const SizedBox(height: 10),
        const Text('Everyone called will get a notice with the new time and place.',
            style: TextStyle(color: OrgColors.muted, fontSize: 12.5)),
        if (_error != null) ...[
          const SizedBox(height: 10),
          Text(_error!, style: const TextStyle(color: OrgColors.brandRed, fontSize: 13)),
        ],
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _saving ? null : _save,
          style: orgFilledButton,
          child: Text(_saving ? 'Saving…' : 'Save and tell everyone'),
        ),
      ],
    );
  }
}
