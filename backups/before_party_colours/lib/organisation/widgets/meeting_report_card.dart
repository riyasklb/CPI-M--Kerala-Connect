import 'package:flutter/material.dart' hide Text;

import '../../l10n/l10n.dart';
import '../data/org_models.dart';
import '../data/org_repository.dart';
import '../org_ui.dart';
import '../screens/write_report_screen.dart';
import 'report_kit.dart';

Future<void> writeMeetingReport(BuildContext context, String meetingId) async {
  final saved = await Navigator.of(context).push<bool>(MaterialPageRoute(
    builder: (_) => WriteReportScreen(meetingId: meetingId, existing: OverviewStore.instance.of(meetingId)),
  ));
  if (saved == true && context.mounted) showOrgSnack(context, 'Report saved. The committees above can see it.');
}

/// On a meeting page: the report the secretary wrote for the committees
/// above. Nothing until there is one; "After the meeting" says what to do.
class MeetingReportCard extends StatelessWidget {
  const MeetingReportCard({super.key, required this.meeting});

  final Meeting meeting;

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final unit = repo.unit(meeting.unitId);
    final parentName = unit.parentId == null ? null : repo.unit(unit.parentId!).name;
    return ListenableBuilder(
      listenable: OverviewStore.instance,
      builder: (context, _) {
        final o = OverviewStore.instance.of(meeting.id);
        if (o == null) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(bottom: 26),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const OrgSectionTitle("Secretary's report"),
              const SizedBox(height: 12),
              OrgCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    OverviewBody(o),
                    if (parentName != null) ...[
                      const SizedBox(height: 4),
                      Text('Read by $parentName and the committees above',
                          style: const TextStyle(color: OrgColors.muted, fontSize: 12)),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
