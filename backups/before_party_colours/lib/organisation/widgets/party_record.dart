import 'package:flutter/material.dart' hide Text;

import '../../l10n/l10n.dart';
import '../data/org_api.dart';
import '../data/org_models.dart';
import '../data/org_repository.dart';
import '../data/org_session.dart';
import '../org_ui.dart';
import '../screens/journey_screen.dart';
import '../utils/org_format.dart';
import 'top_toast.dart';

/// A member's party record on their profile: birth date, the restricted
/// details (secretaries above only), tasks and attendance, standing
/// responsibilities, and the way into their party journey.
///
/// [canSee]: the member themself or a secretary above them. Others see
/// nothing here. [canManage]: a secretary above, who may give or end
/// responsibilities.
class PartyRecord extends StatefulWidget {
  const PartyRecord({
    super.key,
    required this.memberId,
    required this.canSee,
    required this.canManage,
    this.onOpenJourney,
  });

  final String memberId;
  final bool canSee;
  final bool canManage;

  /// Opens the journey (lets a sheet close itself first).
  final void Function(String memberId)? onOpenJourney;

  @override
  State<PartyRecord> createState() => _PartyRecordState();
}

class _PartyRecordState extends State<PartyRecord> {
  MemberPrivate? _private;
  Journey? _journey;
  List<Responsibility> _jobs = const [];
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    if (widget.canSee) _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final results = await Future.wait<Object>([
        OrgApi.memberPrivate(widget.memberId),
        OrgApi.journey(widget.memberId),
        OrgApi.responsibilities(widget.memberId),
      ]);
      if (!mounted) return;
      setState(() {
        _private = results[0] as MemberPrivate;
        _journey = results[1] as Journey;
        _jobs = results[2] as List<Responsibility>;
      });
    } on OrgApiError {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _addResponsibility() async {
    final added = await showOrgSheet<bool>(context, _ResponsibilitySheet(memberId: widget.memberId));
    if (added == true) _load();
  }

  Future<void> _end(Responsibility r) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('End this responsibility?'),
        content: Text(r.title),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            style: FilledButton.styleFrom(backgroundColor: OrgColors.brandRed),
            child: const Text('End'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await OrgApi.endResponsibility(r.id);
      if (mounted) showOrgSnack(context, 'Responsibility ended.', kind: ToastKind.success);
      _load();
    } on OrgApiError catch (e) {
      if (mounted) showOrgSnack(context, e.message, kind: ToastKind.error, title: 'Not saved');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.canSee) return const SizedBox.shrink();
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 20),
        child: Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2.4, color: OrgColors.brandRed),
          ),
        ),
      );
    }
    if (_failed) {
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: OutlinedButton.icon(
          onPressed: _load,
          style: orgOutlinedButton,
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('Could not load the party record. Try again'),
        ),
      );
    }
    final p = _private ?? const MemberPrivate();
    final j = _journey;
    final current = _jobs.where((r) => r.current).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (p.birthDate != null || p.hasRestricted) ...[
          const SizedBox(height: 12),
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: OrgColors.line),
            ),
            child: Column(
              children: [
                if (p.birthDate != null)
                  _Row(
                    icon: Icons.cake_outlined,
                    label: 'Date of birth',
                    value: formatDate(p.birthDate!),
                  ),
                if (p.hasRestricted && p.caste.isNotEmpty)
                  _Row(icon: Icons.lock_outline_rounded, label: 'Caste / community', value: p.caste, locked: true),
                if (p.hasRestricted && p.partyJob != null)
                  _Row(
                    icon: Icons.lock_outline_rounded,
                    label: 'Job through the party',
                    value: p.partyJob!
                        ? [tr('Yes'), if (p.partyJobPlace.isNotEmpty) p.partyJobPlace].join(' · ')
                        : tr('No'),
                    locked: true,
                    highlight: p.partyJob!,
                  ),
              ],
            ),
          ),
          if (p.hasRestricted)
            const Padding(
              padding: EdgeInsets.only(top: 6, left: 4),
              child: Text(
                'Recorded with the member’s consent. Only secretaries above see it.',
                style: TextStyle(color: OrgColors.muted, fontSize: 11.5),
              ),
            ),
        ],
        if (j != null) ...[
          const SizedBox(height: 20),
          const OrgSectionTitle('Party work'),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: _Stat(value: '${j.tasksGiven}', label: 'Tasks given')),
              const SizedBox(width: 8),
              Expanded(child: _Stat(value: '${j.tasksDone}', label: trAs('Done', 'list'), color: OrgColors.success)),
              const SizedBox(width: 8),
              Expanded(
                child: _Stat(
                  value: j.attendancePct == null ? '–' : '${j.attendancePct}%',
                  label: 'Meeting attendance',
                  color: OrgColors.info,
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 20),
        Row(
          children: [
            const Expanded(child: OrgSectionTitle('Responsibilities')),
            if (widget.canManage)
              TextButton.icon(
                onPressed: _addResponsibility,
                style: TextButton.styleFrom(foregroundColor: OrgColors.brandRed),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Give'),
              ),
          ],
        ),
        const SizedBox(height: 6),
        if (current.isEmpty)
          const Text('No standing responsibility.', style: TextStyle(color: OrgColors.muted, fontSize: 13))
        else
          for (final r in current)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: OrgCard(
                padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
                child: Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: OrgColors.warning.withValues(alpha: 0.12),
                      ),
                      child: const Icon(Icons.workspace_premium_outlined, size: 18, color: OrgColors.warning),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(r.title,
                              style: const TextStyle(fontWeight: FontWeight.w600, color: OrgColors.text)),
                          Text(
                            [
                              if (OrgRepository.instance.hasUnit(r.unitId)) OrgRepository.instance.unit(r.unitId).name,
                              '${tr('since')} ${formatDate(r.since)}',
                            ].join(' · '),
                            style: const TextStyle(color: OrgColors.muted, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    if (widget.canManage)
                      IconButton(
                        tooltip: tr('End'),
                        onPressed: () => _end(r),
                        icon: const Icon(Icons.close_rounded, size: 18, color: OrgColors.muted),
                      ),
                  ],
                ),
              ),
            ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: () {
            final open = widget.onOpenJourney;
            if (open != null) {
              open(widget.memberId);
            } else {
              openJourney(context, widget.memberId);
            }
          },
          style: orgFilledButton,
          icon: const Icon(Icons.timeline_rounded),
          label: const Text('Party journey'),
        ),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.label,
    required this.value,
    this.locked = false,
    this.highlight = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final bool locked;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
      child: Row(
        children: [
          Icon(icon, size: 19, color: locked ? OrgColors.warning : OrgColors.muted),
          const SizedBox(width: 12),
          Expanded(
            child: Text(label, style: const TextStyle(color: OrgColors.muted, fontSize: 13)),
          ),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(
                color: highlight ? OrgColors.brandRed : OrgColors.text,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label, this.color = OrgColors.brandRed});

  final String value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return OrgCard(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
      child: Column(
        children: [
          Text(value, style: TextStyle(color: color, fontSize: 21, fontWeight: FontWeight.w700)),
          const SizedBox(height: 2),
          Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 2,
            style: TextStyle(
                color: OrgColors.muted, fontSize: AppLanguage.instance.isMalayalam ? 10.8 : 11.5, height: 1.2),
          ),
        ],
      ),
    );
  }
}

/// Give [memberId] a standing responsibility; [unitId] fixes the committee
/// it is in (otherwise their branch, if the secretary runs it).
Future<bool?> showGiveResponsibility(BuildContext context, String memberId, {String? unitId}) =>
    showOrgSheet<bool>(context, _ResponsibilitySheet(memberId: memberId, unitId: unitId));

/// Give a standing responsibility (branch media, say) in one of the
/// committees the secretary runs.
class _ResponsibilitySheet extends StatefulWidget {
  const _ResponsibilitySheet({required this.memberId, this.unitId});

  final String memberId;
  final String? unitId;

  @override
  State<_ResponsibilitySheet> createState() => _ResponsibilitySheetState();
}

class _ResponsibilitySheetState extends State<_ResponsibilitySheet> {
  static const _suggestions = [
    'Branch media',
    'Membership drive',
    'Voter list',
    'Youth and students',
    'Women',
    'Fund',
    'Study classes',
  ];

  final _title = TextEditingController();
  DateTime _since = dateOnly(DateTime.now());
  String? _unitId;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final repo = OrgRepository.instance;
    final m = repo.member(widget.memberId);
    // The member's own branch, if the secretary runs it; otherwise the
    // committee the secretary acts for.
    final session = OrgSession.instance;
    _unitId = widget.unitId ??
        (m.homeBranchId != null && session.manages(m.homeBranchId!) ? m.homeBranchId : session.unitId);
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_title.text.trim().isEmpty) {
      setState(() => _error = 'Write the responsibility');
      return;
    }
    setState(() => _saving = true);
    try {
      await OrgApi.addResponsibility(widget.memberId, _unitId!, _title.text, _since);
      if (mounted) {
        showOrgSnack(context, 'Responsibility given.', kind: ToastKind.success);
        Navigator.of(context).pop(true);
      }
    } on OrgApiError catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        showOrgSnack(context, e.message, kind: ToastKind.error, title: 'Not saved');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    return OrgSheet(
      title: 'Give a responsibility',
      subtitle: repo.member(widget.memberId).name,
      children: [
        TextField(
          controller: _title,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: orgInput('Responsibility', hint: 'e.g. Branch media', icon: Icons.workspace_premium_outlined)
              .copyWith(errorText: trn(_error)),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final s in _suggestions)
              ActionChip(
                label: Text(s),
                onPressed: () => setState(() {
                  _title.text = tr(s);
                  _error = null;
                }),
                backgroundColor: Colors.white,
                side: const BorderSide(color: OrgColors.line),
              ),
          ],
        ),
        const SizedBox(height: 12),
        PickerField(
          icon: Icons.event_outlined,
          label: 'Since',
          value: formatDate(_since),
          onTap: () async {
            final picked = await showDatePicker(
              context: context,
              initialDate: _since,
              firstDate: DateTime(1980),
              lastDate: DateTime.now(),
            );
            if (picked != null) setState(() => _since = picked);
          },
        ),
        if (_unitId != null && repo.hasUnit(_unitId!)) ...[
          const SizedBox(height: 8),
          Text('In ${repo.unit(_unitId!).name}',
              style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
        ],
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _saving ? null : _save,
          style: orgFilledButton,
          child: Text(_saving ? 'Saving…' : 'Give responsibility'),
        ),
      ],
    );
  }
}
