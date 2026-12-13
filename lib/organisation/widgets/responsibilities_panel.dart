import 'package:flutter/material.dart' hide Text;

import '../../l10n/l10n.dart';
import '../data/org_api.dart';
import '../data/org_models.dart';
import '../data/org_repository.dart';
import '../data/org_session.dart';
import '../org_ui.dart';
import 'party_record.dart';
import 'top_toast.dart';

String _sinceText(DateTime d) => 'Since ${monthYear(d)}';

String monthYear(DateTime d) {
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${tr(months[d.month - 1])} ${d.year}';
}

/// The signed-in member's standing responsibilities (branch media, say):
/// the jobs they hold until someone ends them, unlike tasks with a date.
class MyResponsibilities extends StatefulWidget {
  const MyResponsibilities({super.key, required this.memberId});

  final String memberId;

  @override
  State<MyResponsibilities> createState() => _MyResponsibilitiesState();
}

class _MyResponsibilitiesState extends State<MyResponsibilities> {
  late Future<List<Responsibility>> _load = OrgApi.responsibilities(widget.memberId);

  @override
  void didUpdateWidget(MyResponsibilities old) {
    super.didUpdateWidget(old);
    if (old.memberId != widget.memberId) _load = OrgApi.responsibilities(widget.memberId);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Responsibility>>(
      future: _load,
      builder: (context, snap) {
        final current = (snap.data ?? const <Responsibility>[]).where((r) => r.current).toList();
        if (snap.connectionState != ConnectionState.done) {
          return const SkeletonBlock(height: 64);
        }
        if (current.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const OrgSectionTitle('Standing responsibilities'),
            const SizedBox(height: 8),
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [OrgColors.deepRed.withValues(alpha: 0.06), OrgColors.card],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: OrgColors.line),
              ),
              child: Column(
                children: [
                  for (var i = 0; i < current.length; i++) ...[
                    if (i > 0) const Divider(height: 1, indent: 62, color: OrgColors.line),
                    _ResponsibilityRow(r: current[i], showUnit: true),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 18),
          ],
        );
      },
    );
  }
}

/// Who holds which standing responsibility in one committee or branch;
/// its secretaries can give a new one or end one.
class CommitteeResponsibilities extends StatefulWidget {
  const CommitteeResponsibilities({super.key, required this.unitId});

  final String unitId;

  @override
  State<CommitteeResponsibilities> createState() => _CommitteeResponsibilitiesState();
}

class _CommitteeResponsibilitiesState extends State<CommitteeResponsibilities> {
  late Future<List<Responsibility>> _load = OrgApi.unitResponsibilities(widget.unitId);

  void _reload() => setState(() => _load = OrgApi.unitResponsibilities(widget.unitId));

  @override
  void didUpdateWidget(CommitteeResponsibilities old) {
    super.didUpdateWidget(old);
    if (old.unitId != widget.unitId) _load = OrgApi.unitResponsibilities(widget.unitId);
  }

  Future<void> _give() async {
    final memberId = await showOrgSheet<String>(context, _PickMemberSheet(unitId: widget.unitId));
    if (memberId == null || !mounted) return;
    final given = await showGiveResponsibility(context, memberId, unitId: widget.unitId);
    if (given == true && mounted) _reload();
  }

  Future<void> _end(Responsibility r) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('End this responsibility?'),
        content: Text('${r.title} · ${OrgRepository.instance.member(r.memberId).name}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            style: TextButton.styleFrom(foregroundColor: OrgColors.brandRed),
            child: const Text('End'),
          ),
        ],
      ),
    );
    if (yes != true) return;
    try {
      await OrgApi.endResponsibility(r.id);
      if (mounted) {
        showOrgSnack(context, 'Responsibility ended.', kind: ToastKind.success);
        _reload();
      }
    } on OrgApiError catch (e) {
      if (mounted) showOrgSnack(context, e.message, kind: ToastKind.error, title: 'Not saved');
    }
  }

  @override
  Widget build(BuildContext context) {
    final canManage = OrgSession.instance.manages(widget.unitId);
    return FutureBuilder<List<Responsibility>>(
      future: _load,
      builder: (context, snap) {
        final list = snap.data ?? const <Responsibility>[];
        final loading = snap.connectionState != ConnectionState.done;
        if (!loading && list.isEmpty && !canManage) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            OrgSectionTitle(
              'Who holds what',
              trailing: canManage
                  ? TextButton.icon(
                      onPressed: _give,
                      style: TextButton.styleFrom(foregroundColor: OrgColors.brandRed),
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('Give'),
                    )
                  : null,
            ),
            const SizedBox(height: 8),
            if (loading)
              const SkeletonBlock(height: 64)
            else if (list.isEmpty)
              OrgCard(
                onTap: _give,
                child: Row(
                  children: [
                    const Icon(Icons.workspace_premium_outlined, color: OrgColors.muted),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Text(
                        'No standing responsibilities yet. Give someone the branch media, voter list or fund work.',
                        style: TextStyle(color: OrgColors.muted, fontSize: 13, height: 1.35),
                      ),
                    ),
                  ],
                ),
              )
            else
              Container(
                decoration: BoxDecoration(
                  color: OrgColors.card,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: OrgColors.line),
                ),
                child: Column(
                  children: [
                    for (var i = 0; i < list.length; i++) ...[
                      if (i > 0) const Divider(height: 1, indent: 62, color: OrgColors.line),
                      _ResponsibilityRow(
                        r: list[i],
                        showMember: true,
                        onEnd: canManage ? () => _end(list[i]) : null,
                      ),
                    ],
                  ],
                ),
              ),
            const SizedBox(height: 18),
          ],
        );
      },
    );
  }
}

class _ResponsibilityRow extends StatelessWidget {
  const _ResponsibilityRow({required this.r, this.showUnit = false, this.showMember = false, this.onEnd});

  final Responsibility r;
  final bool showUnit;
  final bool showMember;
  final VoidCallback? onEnd;

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final sub = [
      if (showMember && repo.hasMember(r.memberId)) repo.member(r.memberId).name,
      if (showUnit && repo.hasUnit(r.unitId)) repo.unit(r.unitId).name,
      tr(_sinceText(r.since)),
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: OrgColors.deepRed.withValues(alpha: 0.09),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.workspace_premium_rounded, color: OrgColors.deepRed, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(r.title, style: const TextStyle(color: OrgColors.text, fontSize: 14.5, fontWeight: FontWeight.w800)),
                const SizedBox(height: 2),
                Text(sub, style: const TextStyle(color: OrgColors.muted, fontSize: 12)),
              ],
            ),
          ),
          if (onEnd != null)
            IconButton(
              tooltip: tr('End'),
              onPressed: onEnd,
              icon: const Icon(Icons.more_horiz_rounded, color: OrgColors.muted),
            )
          else
            const SizedBox(width: 10),
        ],
      ),
    );
  }
}

/// Pick a member of the committee (or of the branch) to give a
/// responsibility to.
class _PickMemberSheet extends StatelessWidget {
  const _PickMemberSheet({required this.unitId});

  final String unitId;

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final unit = repo.unit(unitId);
    final ids = <String>{
      for (final s in unit.seats) s.memberId,
      if (unit.level == OrgLevel.branch)
        for (final m in repo.membersHomedWithin(unitId, activeOnly: true)) m.id,
    }.where(repo.hasMember).toList()
      ..sort((a, b) => repo.member(a).name.compareTo(repo.member(b).name));
    return OrgSheet(
      title: 'Who takes it on?',
      subtitle: unit.name,
      children: [
        for (final id in ids)
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            leading: CircleAvatar(
              backgroundColor: OrgColors.deepRed.withValues(alpha: 0.1),
              foregroundColor: OrgColors.deepRed,
              child: Text(
                repo.member(id).name.replaceAll(RegExp(r'^([A-Z]\.\s*)+'), '').characters.first,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
            title: Text(repo.member(id).name, style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: () {
              final seat = unit.seats.where((s) => s.memberId == id).firstOrNull;
              return seat == null ? null : Text(seat.role.labelAt(unit.level));
            }(),
            trailing: const Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
            onTap: () => Navigator.of(context).pop(id),
          ),
      ],
    );
  }
}
