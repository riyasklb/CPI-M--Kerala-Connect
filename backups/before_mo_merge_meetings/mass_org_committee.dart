import 'package:flutter/material.dart' hide Text;
import 'package:url_launcher/url_launcher.dart';

import '../home/page_bar.dart';
import '../home/party_style.dart';
import '../l10n/l10n.dart';
import '../organisation/org_ui.dart';
import '../organisation/utils/org_format.dart';
import 'mass_org_party.dart' show orgColor;
import 'mass_org_programmes.dart';
import 'mass_org_screens.dart' show openMassOrgUnit;
import 'mass_org_store.dart';

// The pages behind the Committee tab, as in the party's Party tab:
// meetings, the people (office-bearers and members), the committee tree and
// the lists of every committee at a level.

Future<void> _call(String tenDigits) async {
  if (tenDigits.isEmpty) return;
  await launchUrl(Uri(scheme: 'tel', path: '+91$tenDigits'));
}

IconData levelIcon(String levelKey) => switch (levelKey) {
      'state' => Icons.account_balance_rounded,
      'district' => Icons.location_city_rounded,
      'block' || 'area' => Icons.hub_rounded,
      'mekhala' || 'local' => Icons.account_tree_rounded,
      _ => Icons.groups_rounded,
    };

// --------------------------------------------------------------- Meetings

void openMoMeetings(BuildContext context, String unitId) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => MoMeetingsScreen(unitId: unitId)));

/// The committee's meetings and general bodies: coming, then held.
class MoMeetingsScreen extends StatelessWidget {
  const MoMeetingsScreen({super.key, required this.unitId});

  final String unitId;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([MassOrgStore.instance, AppLanguage.instance]),
        builder: (context, _) {
          final store = MassOrgStore.instance;
          final unit = store.unit(unitId);
          final accent = orgColor(unit.orgId);
          bool mine(MoProgramme p) => p.unitId == unitId && p.kind == 'meeting';
          final coming = [for (final p in store.upcomingFor(unitId)) if (mine(p)) p];
          final held = [for (final p in store.pastFor(unitId)) if (mine(p)) p];
          final waiting = [for (final p in store.needingOutcome(unitId)) if (mine(p)) p];
          final canLog = store.canLog(unitId);
          return Scaffold(
            backgroundColor: Pal.page,
            appBar: palAppBar(tr('Meetings'), subtitle: unit.label),
            floatingActionButton: canLog
                ? FloatingActionButton.extended(
                    heroTag: 'mo-meeting',
                    backgroundColor: accent,
                    foregroundColor: Colors.white,
                    icon: const Icon(Icons.add_rounded),
                    label: Text(tr('New meeting'), style: const TextStyle(fontWeight: FontWeight.w600)),
                    onPressed: () => showPlanProgramme(context, unitId, kind: 'meeting'),
                  )
                : null,
            body: RefreshIndicator(
              color: accent,
              onRefresh: store.load,
              child: ListView(
                padding: EdgeInsets.fromLTRB(18, 8, 18, 110 + MediaQuery.paddingOf(context).bottom),
                children: [
                  if (waiting.isNotEmpty) ...[
                    StarTitle('${tr('Add what happened')} (${waiting.length})'),
                    const SizedBox(height: 10),
                    for (final p in waiting)
                      Padding(padding: const EdgeInsets.only(bottom: 10), child: ProgrammeRow(programme: p, unitId: unitId)),
                    const SizedBox(height: 14),
                  ],
                  StarTitle('${tr('Coming up')} (${coming.length})'),
                  const SizedBox(height: 10),
                  if (coming.isEmpty)
                    PaperCard(
                      radius: 18,
                      onTap: canLog ? () => showPlanProgramme(context, unitId, kind: 'meeting') : null,
                      child: Text(
                        tr(canLog
                            ? 'No meeting called. Call the next one: everyone gets a notice and a reminder.'
                            : 'No meeting called yet.'),
                        style: const TextStyle(color: Pal.muted, height: 1.4),
                      ),
                    ),
                  for (final p in coming)
                    Padding(padding: const EdgeInsets.only(bottom: 10), child: ProgrammeRow(programme: p, unitId: unitId)),
                  const SizedBox(height: 14),
                  StarTitle('${tr('Held')} (${held.length})'),
                  const SizedBox(height: 10),
                  if (held.isEmpty)
                    const PaperCard(radius: 18, child: Text('No meeting held in the last 60 days.', style: TextStyle(color: Pal.muted))),
                  for (final p in held)
                    Padding(padding: const EdgeInsets.only(bottom: 10), child: ProgrammeRow(programme: p, unitId: unitId)),
                ],
              ),
            ),
          );
        },
      );
}

// ----------------------------------------------------------------- People

void openMoPeople(BuildContext context, String unitId) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => MoPeopleScreen(unitId: unitId)));

/// Everyone this person may see in and below the committee: office-bearers
/// of every committee, and members where they are allowed. Search by name,
/// committee or number; call from the list.
class MoPeopleScreen extends StatefulWidget {
  const MoPeopleScreen({super.key, required this.unitId});

  final String unitId;

  @override
  State<MoPeopleScreen> createState() => _MoPeopleScreenState();
}

class _MoPeopleScreenState extends State<MoPeopleScreen> {
  final _q = TextEditingController();

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([MassOrgStore.instance, AppLanguage.instance, _q]),
        builder: (context, _) {
          final store = MassOrgStore.instance;
          final unit = store.unit(widget.unitId);
          final accent = orgColor(unit.orgId);
          final q = _q.text.trim().toLowerCase();
          bool match(MoRole r) {
            if (q.isEmpty) return true;
            final committee = store.hasUnit(r.unitId) ? store.unit(r.unitId).label.toLowerCase() : '';
            return r.person.name.toLowerCase().contains(q) || committee.contains(q) || r.person.tenDigits.contains(q);
          }

          // Office-bearers, the nearest committees first.
          final office = [for (final r in store.officeUnder(widget.unitId)) if (match(r)) r]
            ..sort((a, b) {
              final da = store.hasUnit(a.unitId) ? store.unit(a.unitId).ancestors.length : 99;
              final db = store.hasUnit(b.unitId) ? store.unit(b.unitId).ancestors.length : 99;
              if (da != db) return da.compareTo(db);
              final n = a.unitId.compareTo(b.unitId);
              return n != 0 ? n : a.kind.index.compareTo(b.kind.index);
            });
          final members = [
            for (final r in store.memberRolesUnder(widget.unitId))
              if (match(r)) r,
          ]..sort((a, b) => a.person.name.compareTo(b.person.name));
          final total = store.memberCount(widget.unitId);
          final hidden = total != null && total > 0 && members.isEmpty && q.isEmpty;
          return Scaffold(
            backgroundColor: Pal.page,
            appBar: palAppBar(tr('People'), subtitle: unit.label),
            body: ListView(
              padding: EdgeInsets.fromLTRB(18, 8, 18, 40 + MediaQuery.paddingOf(context).bottom),
              children: [
                TextField(
                  controller: _q,
                  decoration: orgInput('Search name, committee or number', icon: Icons.search_rounded),
                ),
                const SizedBox(height: 18),
                StarTitle('${tr('Office-bearers')} (${office.length})'),
                const SizedBox(height: 10),
                _PeopleCard(roles: office, accent: accent, showCommittee: true),
                const SizedBox(height: 22),
                StarTitle('${tr('Members')} (${total ?? members.length})'),
                const SizedBox(height: 10),
                if (hidden)
                  const PaperCard(
                    radius: 18,
                    child: Row(
                      children: [
                        Icon(Icons.lock_outline_rounded, color: Pal.muted),
                        SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Members\' names and phones are kept with the unit and the committee just above it. Open a unit to see who leads it.',
                            style: TextStyle(color: Pal.muted, height: 1.4),
                          ),
                        ),
                      ],
                    ),
                  )
                else if (members.isEmpty)
                  PaperCard(
                    radius: 18,
                    child: Text(tr(q.isEmpty ? 'No members yet.' : 'No one matches.'), style: const TextStyle(color: Pal.muted)),
                  )
                else
                  _PeopleCard(roles: members, accent: accent, showCommittee: true),
              ],
            ),
          );
        },
      );
}

class _PeopleCard extends StatelessWidget {
  const _PeopleCard({required this.roles, required this.accent, this.showCommittee = false});

  final List<MoRole> roles;
  final Color accent;
  final bool showCommittee;

  @override
  Widget build(BuildContext context) {
    final store = MassOrgStore.instance;
    if (roles.isEmpty) {
      return const PaperCard(radius: 18, child: Text('No one matches.', style: TextStyle(color: Pal.muted)));
    }
    return PaperCard(
      padding: EdgeInsets.zero,
      radius: 18,
      child: Column(
        children: [
          for (final (i, r) in roles.take(300).indexed) ...[
            if (i > 0) const Divider(height: 1, thickness: 0.6, indent: 62, color: Pal.line),
            ListTile(
              leading: CircleAvatar(
                backgroundColor: accent.withValues(alpha: 0.12),
                child: Text(
                  r.person.name.isEmpty ? '?' : r.person.name.trim().split(' ').last[0].toUpperCase(),
                  style: TextStyle(color: accent, fontWeight: FontWeight.w700),
                ),
              ),
              title: Text(r.person.name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5)),
              subtitle: Text(
                [
                  if (r.kind != MoRoleKind.member) tr(r.kind.label),
                  if (showCommittee && store.hasUnit(r.unitId)) store.unit(r.unitId).label,
                ].join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12.5),
              ),
              trailing: r.person.tenDigits.isEmpty
                  ? null
                  : IconButton(
                      tooltip: tr('Call'),
                      icon: Icon(Icons.call_rounded, color: accent, size: 20),
                      onPressed: () => _call(r.person.tenDigits),
                    ),
              onTap: store.hasUnit(r.unitId) ? () => openMassOrgUnit(context, r.unitId) : null,
            ),
          ],
        ],
      ),
    );
  }
}

// --------------------------------------------------------- Committee tree

void openMoTree(BuildContext context, String unitId) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => MoTreeScreen(unitId: unitId)));

/// Every committee below, as a tree that opens level by level.
class MoTreeScreen extends StatelessWidget {
  const MoTreeScreen({super.key, required this.unitId});

  final String unitId;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([MassOrgStore.instance, AppLanguage.instance]),
        builder: (context, _) {
          final store = MassOrgStore.instance;
          final unit = store.unit(unitId);
          final kids = store.childrenOf(unitId);
          return Scaffold(
            backgroundColor: Pal.page,
            appBar: palAppBar(tr('Committee tree'), subtitle: unit.label),
            body: ListView(
              padding: EdgeInsets.fromLTRB(14, 8, 14, 40 + MediaQuery.paddingOf(context).bottom),
              children: [
                PaperCard(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  radius: 18,
                  child: Column(children: [for (final k in kids) _TreeNode(unit: k, depth: 0)]),
                ),
              ],
            ),
          );
        },
      );
}

class _TreeNode extends StatefulWidget {
  const _TreeNode({required this.unit, required this.depth});

  final MoUnit unit;
  final int depth;

  @override
  State<_TreeNode> createState() => _TreeNodeState();
}

class _TreeNodeState extends State<_TreeNode> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final store = MassOrgStore.instance;
    final u = widget.unit;
    final kids = store.childrenOf(u.id);
    final accent = orgColor(u.orgId);
    final sec = store.holder(u.id, MoRoleKind.secretary)?.person.name;
    final members = store.memberCount(u.id);
    return Column(
      children: [
        InkWell(
          onTap: kids.isEmpty ? () => openMassOrgUnit(context, u.id) : () => setState(() => _open = !_open),
          child: Padding(
            padding: EdgeInsets.fromLTRB(12.0 + widget.depth * 18, 10, 6, 10),
            child: Row(
              children: [
                SizedBox(
                  width: 22,
                  child: Icon(
                    kids.isEmpty ? Icons.circle : (_open ? Icons.expand_more_rounded : Icons.chevron_right_rounded),
                    size: kids.isEmpty ? 8 : 22,
                    color: kids.isEmpty ? accent.withValues(alpha: 0.5) : Pal.muted,
                  ),
                ),
                const SizedBox(width: 8),
                Icon(levelIcon(u.levelKey), size: 18, color: accent),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(u.label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                      Text(
                        [
                          sec == null ? tr('No secretary yet') : '${tr('Secretary')}: $sec',
                          if (kids.isNotEmpty) '${kids.length} ${tr('below')}',
                          if (members != null && members > 0) '$members ${tr('members')}',
                        ].join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: sec == null ? Pal.red : Pal.muted, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: tr('Open committee'),
                  icon: const Icon(Icons.open_in_new_rounded, size: 18, color: Pal.muted),
                  onPressed: () => openMassOrgUnit(context, u.id),
                ),
              ],
            ),
          ),
        ),
        if (_open)
          for (final k in kids) _TreeNode(unit: k, depth: widget.depth + 1),
      ],
    );
  }
}

// ------------------------------------------------------------ level lists

void openMoLevel(BuildContext context, String unitId, MoLevel level) => Navigator.of(context)
    .push(MaterialPageRoute<void>(builder: (_) => MoLevelListScreen(unitId: unitId, level: level)));

/// Every committee or unit at one level below, with search.
class MoLevelListScreen extends StatefulWidget {
  const MoLevelListScreen({super.key, required this.unitId, required this.level});

  final String unitId;
  final MoLevel level;

  @override
  State<MoLevelListScreen> createState() => _MoLevelListScreenState();
}

class _MoLevelListScreenState extends State<MoLevelListScreen> {
  final _q = TextEditingController();

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([MassOrgStore.instance, AppLanguage.instance, _q]),
        builder: (context, _) {
          final store = MassOrgStore.instance;
          final q = _q.text.trim().toLowerCase();
          final all = store.unitsAtLevel(widget.unitId, widget.level.key);
          final list = [
            for (final u in all)
              if (q.isEmpty || u.label.toLowerCase().contains(q) || store.pathOf(u).toLowerCase().contains(q)) u,
          ];
          final noSecretary = all.where((u) => store.holder(u.id, MoRoleKind.secretary) == null).length;
          return Scaffold(
            backgroundColor: Pal.page,
            appBar: palAppBar('${tr(widget.level.plural)} (${all.length})', subtitle: store.unit(widget.unitId).label),
            body: ListView(
              padding: EdgeInsets.fromLTRB(18, 8, 18, 40 + MediaQuery.paddingOf(context).bottom),
              children: [
                TextField(controller: _q, decoration: orgInput('Search by name or place', icon: Icons.search_rounded)),
                if (noSecretary > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text('$noSecretary ${tr('without a secretary')}',
                        style: const TextStyle(color: Pal.red, fontWeight: FontWeight.w600, fontSize: 12.5)),
                  ),
                const SizedBox(height: 12),
                for (final u in list.take(400))
                  Padding(padding: const EdgeInsets.only(bottom: 10), child: MoUnitCard(unit: u)),
              ],
            ),
          );
        },
      );
}

/// A committee or unit in a list, as the party's committee cards: name, the
/// place above it, secretary, what is below, the next programme.
class MoUnitCard extends StatelessWidget {
  const MoUnitCard({super.key, required this.unit});

  final MoUnit unit;

  @override
  Widget build(BuildContext context) {
    final store = MassOrgStore.instance;
    final accent = orgColor(unit.orgId);
    final sec = store.holder(unit.id, MoRoleKind.secretary)?.person;
    final kids = store.childrenOf(unit.id).length;
    final members = store.memberCount(unit.id);
    final next = store.upcomingFor(unit.id).where((p) => p.unitId == unit.id).firstOrNull;
    final from30 = DateTime.now().subtract(const Duration(days: 30));
    final active = store.programmesUnder(unit.id).any((p) => !p.isCancelled && p.startsAt.isAfter(from30));
    final path = store.pathOf(unit);
    return PaperCard(
      radius: 18,
      padding: const EdgeInsets.all(12),
      onTap: () => openMassOrgUnit(context, unit.id),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: accent.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(12)),
            child: Icon(levelIcon(unit.levelKey), color: accent, size: 21),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(unit.label, maxLines: 2, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                    ),
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: active ? OrgColors.success : Pal.line),
                    ),
                  ],
                ),
                if (path.isNotEmpty)
                  Text(path, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Pal.muted, fontSize: 11.5)),
                const SizedBox(height: 4),
                Text(
                  sec == null ? tr('No secretary yet') : '${tr('Secretary')}: ${sec.name}',
                  style: TextStyle(color: sec == null ? Pal.red : Pal.inkSoft, fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 2),
                Text(
                  [
                    if (kids > 0) '$kids ${tr(store.levelOf(store.childrenOf(unit.id).first)?.plural ?? 'below')}',
                    if (members != null && members > 0) '$members ${tr('members')}',
                    if (next != null) '${tr('Next')}: ${formatDayMonth(next.startsAt)}',
                  ].join(' · '),
                  style: const TextStyle(color: Pal.muted, fontSize: 12),
                ),
              ],
            ),
          ),
          if (sec != null && sec.tenDigits.isNotEmpty)
            IconButton(
              tooltip: tr('Call'),
              icon: Icon(Icons.call_rounded, color: accent, size: 20),
              onPressed: () => _call(sec.tenDigits),
            ),
        ],
      ),
    );
  }
}
