import 'package:flutter/material.dart' hide Text;

import '../data/org_models.dart';
import '../data/org_repository.dart';
import '../data/org_session.dart';
import '../org_tiles.dart';
import '../org_ui.dart';
import '../../l10n/l10n.dart';

enum _CircularFilter { all, fromState, urgent, awaiting }

/// Every circular in the organisation, newest first.
class CircularsScreen extends StatefulWidget {
  const CircularsScreen({super.key});

  @override
  State<CircularsScreen> createState() => _CircularsScreenState();
}

class _CircularsScreenState extends State<CircularsScreen> {
  _CircularFilter _filter = _CircularFilter.all;

  static String _label(_CircularFilter f) => switch (f) {
        _CircularFilter.all => 'All',
        _CircularFilter.fromState => 'From State',
        _CircularFilter.urgent => 'Urgent',
        _CircularFilter.awaiting => 'Awaiting replies',
      };

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    return ListenableBuilder(
      listenable: repo,
      builder: (context, _) {
        final session = OrgSession.instance;
        final all = repo
            .allCirculars()
            .where((c) =>
                session.canSee(c.fromUnitId) || c.targetIds.contains(session.unitId))
            .toList();
        List<Circular> apply(_CircularFilter f) => switch (f) {
              _CircularFilter.all => all,
              _CircularFilter.fromState =>
                all.where((c) => c.fromUnitId == repo.root.id).toList(),
              _CircularFilter.urgent => all.where((c) => c.isUrgent).toList(),
              _CircularFilter.awaiting =>
                all.where((c) => c.respondedCount < c.targetIds.length).toList(),
            };
        final shown = apply(_filter);
        return Scaffold(
          backgroundColor: OrgColors.background,
          appBar: AppBar(
            backgroundColor: OrgColors.background,
            surfaceTintColor: Colors.transparent,
            title: const Text('Circulars', style: TextStyle(fontWeight: FontWeight.w800)),
          ),
          body: ListView(
            padding: EdgeInsets.fromLTRB(16, 4, 16, 32 + MediaQuery.paddingOf(context).bottom),
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final f in _CircularFilter.values)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text('${_label(f)} ${apply(f).length}'),
                          selected: _filter == f,
                          showCheckmark: false,
                          onSelected: (_) => setState(() => _filter = f),
                          backgroundColor: Colors.white,
                          selectedColor: OrgColors.brandRed.withValues(alpha: 0.12),
                          side: BorderSide(
                            color: _filter == f ? OrgColors.brandRed : OrgColors.line,
                          ),
                          labelStyle: TextStyle(
                            color: _filter == f ? OrgColors.brandRed : OrgColors.text,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              if (shown.isEmpty)
                const EmptyHint(icon: Icons.inbox_rounded, message: 'Nothing in this list.')
              else
                for (final c in shown)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: CircularTile(circular: c, viewingUnitId: session.unitId),
                  ),
            ],
          ),
        );
      },
    );
  }
}
