import 'package:flutter/material.dart' hide Text;

import '../../l10n/l10n.dart';
import '../data/org_models.dart';
import '../data/org_repository.dart';
import '../data/org_session.dart';
import '../org_ui.dart';
import '../screens/write_report_screen.dart';
import 'luxe.dart';
import 'report_kit.dart';

/// On a meeting page: the secretary's report for the committees above, or
/// a prompt to write it.
class MeetingReportCard extends StatefulWidget {
  const MeetingReportCard({super.key, required this.meeting});

  final Meeting meeting;

  @override
  State<MeetingReportCard> createState() => _MeetingReportCardState();
}

class _MeetingReportCardState extends State<MeetingReportCard> {
  final _store = OverviewStore.instance;

  @override
  void initState() {
    super.initState();
    _store.load(widget.meeting.id);
  }

  Future<void> _write() async {
    final saved = await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => WriteReportScreen(meetingId: widget.meeting.id, existing: _store.of(widget.meeting.id)),
    ));
    if (saved == true && mounted) showOrgSnack(context, 'Report saved. The committees above can see it.');
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.meeting;
    final repo = OrgRepository.instance;
    final session = OrgSession.instance;
    final unit = repo.unit(m.unitId);
    final parentName = unit.parentId == null ? null : repo.unit(unit.parentId!).name;
    final isSecretary = session.runs(m.unitId);
    final started = !m.startsAt.isAfter(DateTime.now().add(const Duration(hours: 2)));
    if (!started) return const SizedBox.shrink();

    return ListenableBuilder(
      listenable: _store,
      builder: (context, _) {
        if (!_store.has(m.id)) {
          return const Padding(padding: EdgeInsets.only(bottom: 16), child: SkeletonBlock(height: 120));
        }
        final o = _store.of(m.id);
        if (o == null) {
          if (!isSecretary) {
            if (!session.manages(m.unitId) || !m.isHeld) return const SizedBox.shrink();
            return const Padding(
              padding: EdgeInsets.only(bottom: 16),
              child: OrgCard(
                child: Row(
                  children: [
                    Icon(Icons.hourglass_empty_rounded, color: OrgColors.muted),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text("The secretary hasn't written the report for this meeting yet.",
                          style: TextStyle(color: OrgColors.muted, fontSize: 13.5, height: 1.35)),
                    ),
                  ],
                ),
              ),
            );
          }
          return Padding(padding: const EdgeInsets.only(bottom: 16), child: _Prompt(parentName: parentName, onWrite: _write));
        }
        return Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: OrgCard(
            borderColor: o.health.color.withValues(alpha: 0.35),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.summarize_rounded, color: o.health.color, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text("Secretary's report", style: Lux.serif(size: 18, weight: FontWeight.w700)),
                    ),
                    if (isSecretary)
                      TextButton.icon(
                        onPressed: _write,
                        style: TextButton.styleFrom(foregroundColor: OrgColors.brandRed),
                        icon: const Icon(Icons.edit_rounded, size: 16),
                        label: const Text('Edit'),
                      ),
                  ],
                ),
                if (parentName != null)
                  Text('Read by $parentName and the committees above',
                      style: const TextStyle(color: OrgColors.muted, fontSize: 12)),
                const SizedBox(height: 12),
                OverviewBody(o),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Prompt extends StatelessWidget {
  const _Prompt({required this.parentName, required this.onWrite});

  final String? parentName;
  final VoidCallback onWrite;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF8E0B12), Color(0xFFB3121B)],
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(color: const Color(0xFF7E0A0F).withValues(alpha: 0.25), blurRadius: 18, offset: const Offset(0, 8)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), shape: BoxShape.circle),
                child: const Icon(Icons.summarize_rounded, color: Color(0xFFE9BE72), size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text('Write your report',
                    style: Lux.serif(size: 19, weight: FontWeight.w700, color: Colors.white)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            parentName == null
                ? tr('A short overview of how things are going, the work done and the issues.')
                : tr('Tell $parentName how things are going here: the work done, issues in the area, and any help you need.'),
            style: TextStyle(color: Colors.white.withValues(alpha: 0.9), fontSize: 13.5, height: 1.4),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: onWrite,
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: OrgColors.brandRed,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
              ),
              icon: const Icon(Icons.edit_note_rounded),
              label: const Text('Write report'),
            ),
          ),
        ],
      ),
    );
  }
}
