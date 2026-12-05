import 'package:flutter/material.dart' hide Text;

import '../data/org_models.dart';
import '../data/org_repository.dart';
import '../org_routes.dart';
import '../org_tiles.dart';
import '../org_ui.dart';
import 'committee_detail_screen.dart';
import '../../l10n/l10n.dart';

/// A plain list of tasks from several committees.
class TaskListScreen extends StatelessWidget {
  const TaskListScreen({
    super.key,
    required this.title,
    required this.subtitle,
    required this.load,
  });

  final String title;
  final String subtitle;
  final List<ActionItem> Function() load;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: OrgRepository.instance,
      builder: (context, _) {
        final items = load();
        return Scaffold(
          backgroundColor: OrgColors.background,
          appBar: AppBar(
            backgroundColor: OrgColors.background,
            surfaceTintColor: Colors.transparent,
            title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
          ),
          body: ListView(
            padding: EdgeInsets.fromLTRB(16, 4, 16, 32 + MediaQuery.paddingOf(context).bottom),
            children: [
              Text(subtitle, style: const TextStyle(color: OrgColors.muted, fontSize: 13)),
              const SizedBox(height: 12),
              if (items.isEmpty)
                const EmptyHint(icon: Icons.task_alt_rounded, message: 'Nothing here.')
              else
                for (final a in items)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: ActionTile(
                      action: a,
                      showCommittee: true,
                      onTap: () => openCommittee(context, a.unitId, tab: CommitteeTab.tasks),
                    ),
                  ),
            ],
          ),
        );
      },
    );
  }
}
