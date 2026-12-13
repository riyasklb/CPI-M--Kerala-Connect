import 'package:flutter/material.dart' hide Text;

import '../../l10n/l10n.dart';
import '../data/org_api.dart';
import '../data/org_repository.dart';
import '../org_ui.dart';
import '../utils/org_format.dart';

void openJourney(BuildContext context, String memberId) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => JourneyScreen(memberId: memberId)),
  );
}

/// A member's party journey: membership, positions, responsibilities,
/// finished tasks and meeting attendance, year by year. It builds itself
/// from what happens in the app.
class JourneyScreen extends StatefulWidget {
  const JourneyScreen({super.key, required this.memberId});

  final String memberId;

  @override
  State<JourneyScreen> createState() => _JourneyScreenState();
}

class _JourneyScreenState extends State<JourneyScreen> {
  late Future<Journey> _future = OrgApi.journey(widget.memberId);

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final member = repo.member(widget.memberId);
    final home = member.homeBranchId != null && repo.hasUnit(member.homeBranchId!)
        ? repo.unit(member.homeBranchId!)
        : null;
    return Scaffold(
      backgroundColor: OrgColors.background,
      appBar: AppBar(
        backgroundColor: OrgColors.background,
        surfaceTintColor: Colors.transparent,
        title: const Text('Party journey', style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: FutureBuilder<Journey>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator(color: OrgColors.brandRed));
          }
          if (snap.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('${snap.error}', textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: () => setState(() => _future = OrgApi.journey(widget.memberId)),
                      style: orgFilledButton,
                      child: const Text('Try again'),
                    ),
                  ],
                ),
              ),
            );
          }
          final j = snap.data!;
          final byYear = <int, List<JourneyEvent>>{};
          for (final e in j.events) {
            byYear.putIfAbsent(e.year, () => []).add(e);
          }
          final years = byYear.keys.toList()..sort((a, b) => b.compareTo(a));
          return ListView(
            padding: EdgeInsets.fromLTRB(16, 4, 16, 32 + MediaQuery.paddingOf(context).bottom),
            children: [
              OrgCard(
                child: Row(
                  children: [
                    InitialsAvatar(member: member, size: 54),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(member.name,
                              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: OrgColors.text)),
                          if (home != null)
                            Text(home.name, style: const TextStyle(color: OrgColors.muted, fontSize: 13)),
                          if (member.memberSince > 0)
                            Text('${tr('Member since')} ${member.memberSince}',
                                style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(child: StatBox(icon: Icons.task_alt_rounded, value: '${j.tasksDone}/${j.tasksGiven}', label: 'Tasks done')),
                  const SizedBox(width: 8),
                  Expanded(
                    child: StatBox(
                      icon: Icons.how_to_reg_rounded,
                      value: j.attendancePct == null ? '–' : '${j.attendancePct}%',
                      label: 'Attendance',
                      color: OrgColors.info,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: OrgColors.info.withValues(alpha: 0.07),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Text(
                  'Built from what happens in the app: meetings, tasks, positions and responsibilities. History from before the app can be added later by the secretary.',
                  style: TextStyle(color: OrgColors.info, fontSize: 12.5, height: 1.35),
                ),
              ),
              const SizedBox(height: 16),
              if (years.isEmpty)
                const EmptyHint(icon: Icons.timeline_rounded, message: 'Nothing recorded yet.')
              else
                for (final y in years) ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 6, bottom: 8),
                    child: Text('$y',
                        style: const TextStyle(
                            fontSize: 20, fontWeight: FontWeight.w800, color: OrgColors.brandRed)),
                  ),
                  for (final (i, e) in byYear[y]!.indexed)
                    _EventRow(event: e, last: i == byYear[y]!.length - 1),
                ],
            ],
          );
        },
      ),
    );
  }
}

class _EventRow extends StatelessWidget {
  const _EventRow({required this.event, required this.last});

  final JourneyEvent event;
  final bool last;

  (IconData, Color, String, String) _look() {
    final e = event;
    return switch (e.kind) {
      JourneyKind.membership => (Icons.flag_rounded, OrgColors.brandRed, tr('Party membership'), e.title),
      JourneyKind.position => (
          Icons.military_tech_rounded,
          OrgColors.warning,
          e.title,
          tr(switch (e.detail) {
            'secretary' => 'Secretary',
            'secretariat' => 'Secretariat member',
            _ => 'Committee member',
          }),
        ),
      JourneyKind.responsibility => (
          Icons.workspace_premium_outlined,
          OrgColors.info,
          e.title,
          e.detail.isEmpty ? tr('Responsibility given') : '${tr('Responsibility')} · ${e.detail}',
        ),
      JourneyKind.taskDone => (
          Icons.task_alt_rounded,
          OrgColors.success,
          e.title,
          '${tr('Task done')} · ${formatDate(e.date)}',
        ),
      JourneyKind.attendance => (
          Icons.how_to_reg_rounded,
          OrgColors.muted,
          tr('Meeting attendance'),
          '${tr('Present in')} ${e.detail} ${tr('meetings')}',
        ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final (icon, color, title, sub) = _look();
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 34,
            child: Column(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: color.withValues(alpha: 0.12)),
                  child: Icon(icon, size: 16, color: color),
                ),
                if (!last)
                  Expanded(child: Container(width: 2, color: OrgColors.line)),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 14, top: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontWeight: FontWeight.w700, color: OrgColors.text)),
                  if (sub.isNotEmpty)
                    Text(sub, style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
