import 'package:flutter/material.dart' hide Text;

import '../../l10n/l10n.dart';
import '../data/org_api.dart';
import '../data/org_repository.dart';
import '../org_ui.dart';
import '../utils/org_format.dart';
import '../widgets/luxe.dart';
import '../widgets/report_kit.dart';
import '../widgets/top_toast.dart';

/// The secretary's report after a meeting: how things are going, what it
/// is about, work done, issues, help needed from above, and the political
/// situation. Every committee above reads it.
class WriteReportScreen extends StatefulWidget {
  const WriteReportScreen({super.key, required this.meetingId, this.existing});

  final String meetingId;
  final MeetingOverview? existing;

  @override
  State<WriteReportScreen> createState() => _WriteReportScreenState();
}

class _WriteReportScreenState extends State<WriteReportScreen> {
  late ReportHealth? _health = widget.existing?.health;
  late final Set<ReportArea> _areas = {...?widget.existing?.areas};
  late final _work = TextEditingController(text: widget.existing?.workDone);
  late final _issues = TextEditingController(text: widget.existing?.issues);
  late final _help = TextEditingController(text: widget.existing?.helpNeeded);
  late final _political = TextEditingController(text: widget.existing?.political);
  bool _saving = false;

  @override
  void dispose() {
    _work.dispose();
    _issues.dispose();
    _help.dispose();
    _political.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_health == null) {
      showOrgSnack(context, 'Choose how things are going.', kind: ToastKind.error);
      return;
    }
    if (_work.text.trim().isEmpty && _issues.text.trim().isEmpty && _help.text.trim().isEmpty) {
      showOrgSnack(context, 'Write at least the work done or the issues.', kind: ToastKind.error);
      return;
    }
    setState(() => _saving = true);
    try {
      await OrgApi.saveMeetingOverview(
        meetingId: widget.meetingId,
        health: _health!,
        areas: _areas,
        workDone: _work.text,
        issues: _issues.text,
        helpNeeded: _help.text,
        political: _political.text,
      );
      await OverviewStore.instance.load(widget.meetingId, force: true);
      if (mounted) Navigator.of(context).pop(true);
    } on OrgApiError catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        showOrgSnack(context, e.message, kind: ToastKind.error);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final meeting = repo.meeting(widget.meetingId);
    final unit = repo.unit(meeting.unitId);
    final parent = unit.parentId == null ? null : repo.unit(unit.parentId!);
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Scaffold(
      backgroundColor: OrgColors.background,
      appBar: AppBar(
        backgroundColor: OrgColors.background,
        surfaceTintColor: Colors.transparent,
        title: Text(widget.existing == null ? 'Write report' : 'Edit report',
            style: Lux.serif(size: 21, weight: FontWeight.w600)),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 4, 16, 120 + bottom),
        children: [
          Text('${meeting.title} · ${formatDate(meeting.startsAt)}',
              style: const TextStyle(color: OrgColors.muted, fontSize: 13)),
          if (parent != null) ...[
            const SizedBox(height: 4),
            Text('Read by ${parent.name} and the committees above',
                style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
          ],
          const SizedBox(height: 18),
          const _Label('How are things going?'),
          const SizedBox(height: 10),
          Row(
            children: [
              for (final h in ReportHealth.values) ...[
                if (h != ReportHealth.good) const SizedBox(width: 8),
                Expanded(
                  child: _HealthChoice(
                    health: h,
                    selected: _health == h,
                    onTap: () => setState(() => _health = h),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 22),
          const _Label('What is it about?'),
          const SizedBox(height: 4),
          const Text('Pick all that apply. The committees above see these added up.',
              style: TextStyle(color: OrgColors.muted, fontSize: 12.5)),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final a in ReportArea.values)
                FilterChip(
                  avatar: Icon(a.icon, size: 16, color: _areas.contains(a) ? Colors.white : OrgColors.muted),
                  label: Text(a.label),
                  selected: _areas.contains(a),
                  showCheckmark: false,
                  selectedColor: OrgColors.brandRed,
                  backgroundColor: Colors.white,
                  side: BorderSide(color: _areas.contains(a) ? OrgColors.brandRed : OrgColors.line),
                  labelStyle: TextStyle(
                    color: _areas.contains(a) ? Colors.white : OrgColors.text,
                    fontWeight: FontWeight.w600,
                  ),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                  onSelected: (on) => setState(() => on ? _areas.add(a) : _areas.remove(a)),
                ),
            ],
          ),
          const SizedBox(height: 22),
          _Field(
            controller: _work,
            icon: Icons.task_alt_rounded,
            label: 'Work done',
            hint: 'House visits, campaigns, fund collection, voter list work…',
          ),
          _Field(
            controller: _issues,
            icon: Icons.report_problem_outlined,
            label: 'Issues in the area',
            hint: 'Problems people face, or problems inside the committee',
          ),
          _Field(
            controller: _help,
            icon: Icons.priority_high_rounded,
            label: 'Help needed from above',
            hint: 'Leave empty if nothing is needed',
            accent: true,
          ),
          _Field(
            controller: _political,
            icon: Icons.public_rounded,
            label: 'Political situation (optional)',
            hint: 'How people are responding, opposition activity',
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: FilledButton.icon(
          onPressed: _saving ? null : _save,
          style: orgFilledButton,
          icon: _saving
              ? const SizedBox(
                  width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white))
              : const Icon(Icons.send_rounded),
          label: Text(widget.existing == null ? 'Save report' : 'Save changes'),
        ),
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(text, style: Lux.serif(size: 18, weight: FontWeight.w600));
}

class _HealthChoice extends StatelessWidget {
  const _HealthChoice({required this.health, required this.selected, required this.onTap});

  final ReportHealth health;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? health.soft : Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: selected ? health.color : OrgColors.line, width: selected ? 2 : 1),
          ),
          child: Column(
            children: [
              Icon(health.icon, color: health.color, size: 26),
              const SizedBox(height: 6),
              Text(
                health.label,
                textAlign: TextAlign.center,
                maxLines: 2,
                style: TextStyle(
                  color: selected ? health.color : OrgColors.text,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  height: 1.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.controller,
    required this.icon,
    required this.label,
    required this.hint,
    this.accent = false,
  });

  final TextEditingController controller;
  final IconData icon;
  final String label;
  final String hint;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextField(
        controller: controller,
        minLines: 2,
        maxLines: 6,
        maxLength: 800,
        textCapitalization: TextCapitalization.sentences,
        decoration: orgInput(tr(label), hint: tr(hint), icon: icon).copyWith(
          counterText: '',
          alignLabelWithHint: true,
          prefixIconColor: accent ? OrgColors.brandRed : null,
        ),
      ),
    );
  }
}
