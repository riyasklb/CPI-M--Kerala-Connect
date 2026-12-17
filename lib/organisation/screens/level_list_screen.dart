import 'package:flutter/material.dart' hide Text;

import '../data/org_models.dart';
import '../data/org_repository.dart';
import '../data/org_session.dart';
import '../org_tiles.dart';
import '../org_ui.dart';
import '../../l10n/l10n.dart';

/// Every committee at one level, with a filter box.
class LevelListScreen extends StatefulWidget {
  const LevelListScreen({super.key, required this.level});

  final OrgLevel level;

  @override
  State<LevelListScreen> createState() => _LevelListScreenState();
}

class _LevelListScreenState extends State<LevelListScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final units = OrgRepository.instance
        .unitsAt(widget.level)
        .where((u) => OrgSession.instance.canSee(u.id))
        .where((u) => q.isEmpty || u.name.toLowerCase().contains(q))
        .toList();
    // All under one committee (a local committee's branches): say so once.
    final parents = {for (final u in units) u.parentId};
    final repo = OrgRepository.instance;
    final shared = parents.length == 1 && parents.first != null ? repo.unit(parents.first!) : null;
    return Scaffold(
      backgroundColor: OrgColors.background,
      appBar: AppBar(
        backgroundColor: OrgColors.background,
        surfaceTintColor: Colors.transparent,
        title: Text(
          widget.level.plural,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 4, 16, 32 + MediaQuery.paddingOf(context).bottom),
        children: [
          TextField(
            onChanged: (value) => setState(() => _query = value),
            autocorrect: false,
            enableSuggestions: false,
            decoration: orgInput('Filter by name', icon: Icons.search_rounded),
          ),
          const SizedBox(height: 12),
          Text(
            shared == null ? '${units.length} shown' : '${units.length} under ${shared.name}',
            style: const TextStyle(color: OrgColors.muted, fontSize: 13),
          ),
          const SizedBox(height: 10),
          if (units.isEmpty)
            const EmptyHint(icon: Icons.search_off_rounded, message: 'No committees match.')
          else
            for (final u in units)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: ChildUnitCard(unit: u, subtitle: shared == null ? unitPathLabel(u) : null),
              ),
        ],
      ),
    );
  }
}
