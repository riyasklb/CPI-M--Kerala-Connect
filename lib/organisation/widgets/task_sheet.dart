import 'package:flutter/material.dart' hide Text;

import '../../l10n/l10n.dart';
import '../data/org_models.dart';
import '../data/org_repository.dart';
import '../data/org_session.dart';
import '../org_ui.dart';
import '../utils/org_format.dart';
import 'top_toast.dart';

/// One task: what, who, by when, and how it is going. The person it is
/// given to (or the committee's secretary) moves it along and writes a
/// progress note.
Future<void> showTaskSheet(BuildContext context, String actionId) =>
    showOrgSheet<void>(context, _TaskSheet(actionId: actionId));

class _TaskSheet extends StatefulWidget {
  const _TaskSheet({required this.actionId});

  final String actionId;

  @override
  State<_TaskSheet> createState() => _TaskSheetState();
}

class _TaskSheetState extends State<_TaskSheet> {
  final OrgRepository _repo = OrgRepository.instance;
  late final ActionItem _a = _repo.actionsAll.firstWhere((a) => a.id == widget.actionId);
  late ActionStatus _status = _a.status;
  late final TextEditingController _note = TextEditingController(text: _a.progressNote);

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  void _save() {
    _repo.setActionStatus(_a.id, _status, note: _note.text.trim());
    Navigator.of(context).pop();
    showOrgSnack(context, 'Task updated.', kind: ToastKind.success);
  }

  @override
  Widget build(BuildContext context) {
    final session = OrgSession.instance;
    final unit = _repo.unit(_a.unitId);
    final canUpdate = session.manages(_a.unitId) || _a.assigneeId == session.memberId;
    final together = _a.groupId == null
        ? const <ActionItem>[]
        : _repo.actionsAll.where((x) => x.groupId == _a.groupId && x.id != _a.id).toList();
    final origin = _a.meetingId == null || !_repo.hasMeeting(_a.meetingId!) ? null : _repo.meeting(_a.meetingId!);
    return OrgSheet(
      title: _a.title,
      subtitle: [tr(_a.kind.label), unit.name].join(' · '),
      children: [
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: OrgColors.line),
          ),
          child: Column(
            children: [
              _Line(icon: Icons.person_outline_rounded, label: 'Given to', value: _repo.member(_a.assigneeId).name),
              if (together.isNotEmpty)
                _Line(
                  icon: Icons.group_outlined,
                  label: 'Together with',
                  value: together.map((x) => _repo.member(x.assigneeId).name).join(', '),
                ),
              _Line(
                icon: Icons.event_outlined,
                label: 'Due',
                value: formatDate(_a.due),
                color: _a.isOverdue ? OrgColors.brandRed : null,
              ),
              if (origin != null)
                _Line(icon: Icons.gavel_rounded, label: 'Decided at', value: '${origin.title} · ${formatDayMonth(origin.startsAt)}'),
            ],
          ),
        ),
        if (_a.details.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(_a.details, style: const TextStyle(color: OrgColors.text, fontSize: 14, height: 1.45)),
        ],
        const SizedBox(height: 16),
        if (canUpdate) ...[
          SegmentedButton<ActionStatus>(
            showSelectedIcon: false,
            style: SegmentedButton.styleFrom(
              selectedBackgroundColor: _status.color,
              selectedForegroundColor: Colors.white,
            ),
            segments: [
              for (final st in ActionStatus.values) ButtonSegment(value: st, label: Text(st.label)),
            ],
            selected: {_status},
            onSelectionChanged: (v) => setState(() => _status = v.first),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _note,
            minLines: 2,
            maxLines: 5,
            textCapitalization: TextCapitalization.sentences,
            decoration: orgInput('Progress', hint: 'e.g. 42 houses done; 6 new voters', icon: Icons.trending_up_rounded),
          ),
          const SizedBox(height: 16),
          FilledButton(onPressed: _save, style: orgFilledButton, child: const Text('Save')),
        ] else ...[
          Row(
            children: [
              TextPill(text: _a.status.label, color: _a.status.color),
            ],
          ),
          if (_a.progressNote.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(_a.progressNote, style: const TextStyle(color: OrgColors.muted, fontSize: 13.5, height: 1.4)),
          ],
        ],
      ],
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.icon, required this.label, required this.value, this.color});

  final IconData icon;
  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      child: Row(
        children: [
          Icon(icon, size: 18, color: OrgColors.muted),
          const SizedBox(width: 10),
          Text(label, style: const TextStyle(color: OrgColors.muted, fontSize: 13)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(color: color ?? OrgColors.text, fontWeight: FontWeight.w700, fontSize: 13.5),
            ),
          ),
        ],
      ),
    );
  }
}
