import 'package:flutter/material.dart' hide Text;

import '../data/org_repository.dart';
import '../data/org_session.dart';
import '../org_tiles.dart';
import '../../geography/geo_repository.dart';
import '../org_ui.dart';
import '../widgets/member_sheet.dart';
import '../../l10n/l10n.dart';

/// Find any committee (by name or place) or any member (by name).
class OrgSearchScreen extends StatefulWidget {
  const OrgSearchScreen({super.key});

  @override
  State<OrgSearchScreen> createState() => _OrgSearchScreenState();
}

class _OrgSearchScreenState extends State<OrgSearchScreen> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final query = _controller.text.trim();
    final results = query.length < 2
        ? null
        : repo.search(query, withinUnitId: OrgSession.instance.unitId);
    return Scaffold(
      backgroundColor: OrgColors.background,
      appBar: AppBar(
        backgroundColor: OrgColors.background,
        surfaceTintColor: Colors.transparent,
        titleSpacing: 0,
        title: TextField(
          controller: _controller,
          autofocus: true,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            hintText: tr('Search committees or members'),
            border: InputBorder.none,
          ),
        ),
        actions: [
          if (_controller.text.isNotEmpty)
            IconButton(
              tooltip: tr('Clear'),
              onPressed: () => setState(_controller.clear),
              icon: const Icon(Icons.close_rounded),
            ),
        ],
      ),
      body: results == null
          ? const EmptyHint(
              icon: Icons.search_rounded,
              message: 'Type at least 2 letters, for example "Kochi" or "Anil".',
            )
          : ListView(
              padding:
                  EdgeInsets.fromLTRB(16, 8, 16, 32 + MediaQuery.paddingOf(context).bottom),
              children: [
                if (results.units.isEmpty && results.members.isEmpty)
                  const EmptyHint(icon: Icons.search_off_rounded, message: 'No matches.'),
                if (results.units.isNotEmpty) ...[
                  const OrgSectionTitle('Committees'),
                  const SizedBox(height: 10),
                  for (final u in results.units)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: ChildUnitCard(unit: u, subtitle: unitPathLabel(u)),
                    ),
                  const SizedBox(height: 8),
                ],
                if (results.members.isNotEmpty) ...[
                  const OrgSectionTitle('Members'),
                  const SizedBox(height: 10),
                  for (final m in results.members)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Builder(builder: (context) {
                        final top = repo.seatsOf(m.id).firstOrNull;
                        return OrgCard(
                          onTap: () => showMemberSheet(context, m.id),
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            children: [
                              InitialsAvatar(member: m, size: 40),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      m.name,
                                      style: const TextStyle(
                                        color: OrgColors.text,
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    Text(
                                      top != null
                                          ? '${top.role.labelAt(top.unit.level)}, ${top.unit.name}'
                                          : m.homeBranchId != null && repo.hasUnit(m.homeBranchId!)
                                              ? '${tr('Member')}, ${repo.unit(m.homeBranchId!).name}'
                                              : tr('Not in a branch or committee'),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: OrgColors.muted,
                                        fontSize: 12,
                                      ),
                                    ),
                                    if (GeoRepository.instance.rolesOf(m.id).isNotEmpty)
                                      Text(
                                        '${tr('Electoral admin')} · ${GeoRepository.instance.rolesOf(m.id).map(GeoRepository.instance.roleAreaName).join(', ')}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: OrgColors.info,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              const Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
                            ],
                          ),
                        );
                      }),
                    ),
                ],
              ],
            ),
    );
  }
}
