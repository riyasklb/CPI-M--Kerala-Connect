import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../data/org_models.dart';
import '../data/org_repository.dart';
import '../data/org_session.dart';
import '../org_tiles.dart';
import '../org_ui.dart';
import '../widgets/member_manage.dart';
import '../widgets/form_widgets.dart';
import '../utils/org_format.dart';
import '../widgets/org_visuals.dart';
import '../../backend/backend.dart';
import '../../home/visitor/visitor_widgets.dart';
import '../../l10n/l10n.dart';

/// Issues people reported from "Report an issue", for the branches under
/// the signed-in secretary.
class PublicIssuesScreen extends StatelessWidget {
  const PublicIssuesScreen({super.key});

  static Color _colour(IssueStatus s) => switch (s) {
        IssueStatus.received => OrgColors.brandRed,
        IssueStatus.inProgress => OrgColors.warning,
        IssueStatus.resolved => OrgColors.success,
      };

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final session = OrgSession.instance;
    return Scaffold(
      backgroundColor: OrgColors.background,
      appBar: AppBar(
        backgroundColor: OrgColors.background,
        surfaceTintColor: Colors.transparent,
        title: const Text('Issues from the public', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: ListenableBuilder(
        listenable: repo,
        builder: (context, _) {
          final issues = repo.issuesWithin(session.unitId);
          if (issues.isEmpty) {
            return const EmptyHint(
              icon: Icons.report_problem_outlined,
              message: 'No issues reported yet. They appear here when someone '
                  'uses "Report an issue" in the app.',
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            itemCount: issues.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (context, i) {
              final issue = issues[i];
              return OrgCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(issue.name,
                                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                              Text(
                                '${repo.unit(issue.branchId).name} · ${relativeDay(issue.submittedAt)}',
                                style: const TextStyle(color: OrgColors.muted, fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                        TextPill(text: issue.status.label, color: _colour(issue.status)),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(issue.description, style: const TextStyle(fontSize: 13.5, height: 1.4)),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => openLink(context, 'tel:${issue.phone}'),
                            style: orgOutlinedButton,
                            icon: const Icon(Icons.call_rounded, size: 18),
                            label: Text(issue.phone),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: FilledButton(
                            onPressed: () => repo.advanceIssue(issue.id),
                            style: orgFilledButton,
                            child: Text(switch (issue.status) {
                              IssueStatus.received => 'Start work',
                              IssueStatus.inProgress => 'Mark resolved',
                              IssueStatus.resolved => 'Reopen',
                            }),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}
