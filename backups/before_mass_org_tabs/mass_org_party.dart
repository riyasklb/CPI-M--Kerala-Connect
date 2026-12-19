import 'package:flutter/material.dart' hide Text;
import 'package:url_launcher/url_launcher.dart';

import '../home/page_bar.dart';
import '../home/party_style.dart';
import '../l10n/l10n.dart';
import '../organisation/org_ui.dart';
import '../organisation/widgets/form_widgets.dart';
import 'mass_org_programmes.dart';
import 'mass_org_reports.dart';
import 'mass_org_store.dart';

// The party side of DYFI and SFI: one page per party Area Committee with the
// committees that report to it, their activity and what is coming up.
//
// Full view (area secretary, secretaries above, State office, the DYFI / SFI
// in-charge): office-bearers with phone numbers, one-line outcomes, photos.
// Everyone else on the Area Committee (or a committee above it): names of
// committees, programmes, dates, places and counts only.
// Ordinary DYFI / SFI members are never shown on the party side.

const Color _sfiColor = Color(0xFF0F5E78);

Color orgColor(String orgId) => orgId == 'sfi' ? _sfiColor : Pal.red;

void openMassOrgsForParty(BuildContext context) {
  final areas = MassOrgStore.instance.partyAreas;
  Navigator.of(context).push(MaterialPageRoute<void>(
    builder: (_) => areas.length == 1 ? PartyAreaScreen(areaId: areas.first.areaId) : const _PartyAreasScreen(),
  ));
}

/// Counts for a committee and everything below it.
class _Stats {
  _Stats(String unitId) {
    final store = MassOrgStore.instance;
    final now = DateTime.now();
    final monthStart = DateTime(now.year, now.month);
    final from30 = now.subtract(const Duration(days: 30));
    final list = [for (final p in store.programmesUnder(unitId)) if (!p.isCancelled) p];
    for (final p in list) {
      if (p.isHeld && !p.startsAt.isBefore(monthStart)) {
        held++;
        tookPart += p.attended ?? 0;
      }
      if (p.isOpen) coming++;
    }
    final unit = store.hasUnit(unitId) ? store.unit(unitId) : null;
    final allUnits = [
      if (unit != null && unit.isUnit) unit,
      for (final u in store.below(unitId)) if (u.isUnit) u,
    ];
    units = allUnits.length;
    final activeIds = {
      for (final p in list)
        if (p.startsAt.isAfter(from30) && p.startsAt.isBefore(now)) p.unitId,
    };
    quiet = [for (final u in allUnits) if (!activeIds.contains(u.id)) u]..sort((a, b) => a.name.compareTo(b.name));
  }

  int held = 0;
  int tookPart = 0;
  int coming = 0;
  int units = 0;

  /// Units with no programme in the last 30 days.
  late final List<MoUnit> quiet;

  int get active => units - quiet.length;
}

// ------------------------------------------------------------- areas list

class _PartyAreasScreen extends StatelessWidget {
  const _PartyAreasScreen();

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Pal.page,
        appBar: palAppBar(tr('Mass organisations'), subtitle: tr('DYFI and SFI, by Area Committee')),
        body: ListenableBuilder(
          listenable: Listenable.merge([MassOrgStore.instance, AppLanguage.instance]),
          builder: (context, _) {
            final store = MassOrgStore.instance;
            final areas = store.partyAreas;
            return RefreshIndicator(
              color: Pal.red,
              onRefresh: store.load,
              child: ListView(
                padding: EdgeInsets.fromLTRB(18, 12, 18, 30 + MediaQuery.paddingOf(context).bottom),
                children: [
                  for (final a in areas)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _AreaRow(area: a),
                    ),
                ],
              ),
            );
          },
        ),
      );
}

class _AreaRow extends StatelessWidget {
  const _AreaRow({required this.area});

  final MoPartyAccess area;

  @override
  Widget build(BuildContext context) {
    final store = MassOrgStore.instance;
    final orgs = store.partyOrgsIn(area.areaId);
    var held = 0, coming = 0;
    for (final o in orgs) {
      for (final top in store.partyTopUnits(area.areaId, o.orgId)) {
        final s = _Stats(top.id);
        held += s.held;
        coming += s.coming;
      }
    }
    return PaperCard(
      radius: 18,
      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => PartyAreaScreen(areaId: area.areaId),
      )),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr(area.areaName), style: Pal.serif(size: 16.5)),
                const SizedBox(height: 3),
                Text(
                  [
                    orgs.map((o) => store.orgShort(o.orgId)).join(' · '),
                    '$held ${tr('held this month')}',
                    '$coming ${tr('coming up')}',
                  ].join(' · '),
                  style: const TextStyle(color: Pal.muted, fontSize: 12.5),
                ),
                for (final o in orgs)
                  for (final top in store.partyTopUnits(area.areaId, o.orgId))
                    Text(
                      '${store.orgShort(o.orgId)} · ${reportLine(top.id)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: store.reportFor(top.id, MassOrgStore.dueMonth)?.isSent ?? false ? Pal.inkSoft : Pal.red,
                        fontSize: 12,
                      ),
                    ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded, color: Pal.red),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------ one area

class PartyAreaScreen extends StatelessWidget {
  const PartyAreaScreen({super.key, required this.areaId});

  final String areaId;

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Pal.page,
        body: ListenableBuilder(
          listenable: Listenable.merge([MassOrgStore.instance, AppLanguage.instance]),
          builder: (context, _) {
            final store = MassOrgStore.instance;
            final orgs = store.partyOrgsIn(areaId);
            final areaName = orgs.firstOrNull?.areaName ?? '';
            final tops = [
              for (final o in orgs)
                for (final u in store.partyTopUnits(areaId, o.orgId)) u,
            ];
            final all = [
              for (final u in tops)
                for (final p in store.partyProgrammesUnder(u.id)) p,
            ];
            final coming = [for (final p in all) if (p.isOpen) p]..sort((a, b) => a.startsAt.compareTo(b.startsAt));
            final done = [for (final p in all) if (p.isHeld) p]..sort((a, b) => b.startsAt.compareTo(a.startsAt));
            final anyFull = orgs.any((o) => o.full);
            return RefreshIndicator(
              color: Pal.red,
              onRefresh: store.load,
              child: CustomScrollView(
                slivers: [
                  SliverAppBar(
                    pinned: true,
                    backgroundColor: Pal.page,
                    surfaceTintColor: Colors.transparent,
                    foregroundColor: Pal.ink,
                    title: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Mass organisations', style: Pal.serif(size: 19)),
                        Text(tr(areaName), style: const TextStyle(color: Pal.muted, fontSize: 12.5, fontWeight: FontWeight.w400)),
                      ],
                    ),
                  ),
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(18, 6, 18, 30 + MediaQuery.paddingOf(context).bottom),
                    sliver: SliverList.list(
                      children: [
                        if (tops.isEmpty)
                          const PaperCard(
                            child: Text('No DYFI or SFI committee is linked to this Area Committee yet.',
                                style: TextStyle(color: Pal.muted)),
                          ),
                        for (final u in tops)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: _OrgCard(unit: u, areaId: areaId),
                          ),
                        const SizedBox(height: 14),
                        StarTitle('${tr('Coming up')} (${coming.length})'),
                        const SizedBox(height: 10),
                        if (coming.isEmpty)
                          const _Empty(text: 'Nothing planned yet.')
                        else
                          for (final p in coming.take(6))
                            Padding(padding: const EdgeInsets.only(bottom: 10), child: ProgrammeRow(programme: p, unitId: '')),
                        const SizedBox(height: 16),
                        const StarTitle('Done lately'),
                        const SizedBox(height: 10),
                        if (done.isEmpty)
                          const _Empty(text: 'No programme added yet.')
                        else
                          for (final p in done.take(5))
                            Padding(padding: const EdgeInsets.only(bottom: 10), child: ProgrammeRow(programme: p, unitId: '')),
                        FormNote(
                          icon: Icons.info_outline_rounded,
                          text: anyFull
                              ? 'You see office-bearers, reports and photos. The rest of the Area Committee sees names, dates and counts. DYFI and SFI members are not shown here.'
                              : 'You see names, dates and counts. Office-bearers, reports and photos are seen by the area secretary and the DYFI / SFI in-charge.',
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      );
}

class _Empty extends StatelessWidget {
  const _Empty({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => PaperCard(
        radius: 18,
        child: Text(text, style: const TextStyle(color: Pal.muted)),
      );
}

/// The red (DYFI) or blue (SFI) card for a block / area committee.
class _OrgCard extends StatelessWidget {
  const _OrgCard({required this.unit, required this.areaId});

  final MoUnit unit;
  final String areaId;

  @override
  Widget build(BuildContext context) {
    final store = MassOrgStore.instance;
    final s = _Stats(unit.id);
    final full = store.partyFull(areaId, unit.orgId);
    final sec = full ? store.holder(unit.id, MoRoleKind.secretary) : null;
    final color = orgColor(unit.orgId);
    Widget stat(String n, String label) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(12)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(n, style: Pal.number(size: 19, color: Colors.white)),
                Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 11.5)),
              ],
            ),
          ),
        );
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => PartyCommitteeScreen(unitId: unit.id, areaId: areaId),
        )),
        child: Ink(
          padding: const EdgeInsets.fromLTRB(18, 16, 14, 16),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [color, Color.lerp(color, Colors.black, 0.28)!],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(22),
            boxShadow: Pal.soft,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${store.orgShort(unit.orgId)} · ${tr(store.levelName(unit))}',
                      style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 12.5, fontWeight: FontWeight.w600),
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded, color: Colors.white),
                ],
              ),
              Text(unit.label, style: Pal.serif(size: 21, color: Colors.white, height: 1.2)),
              if (sec != null) ...[
                const SizedBox(height: 3),
                Text('${tr('Secretary')}: ${sec.person.name}',
                    style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 12.5)),
              ],
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(20)),
                child: Text(reportLine(unit.id),
                    style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600)),
              ),
              const SizedBox(height: 12),
              Text(tr('This month'), style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 11.5)),
              const SizedBox(height: 6),
              Row(
                children: [
                  stat('${s.held}', tr('Held')),
                  const SizedBox(width: 8),
                  stat('${s.tookPart}', tr('Took part')),
                  const SizedBox(width: 8),
                  stat('${s.coming}', tr('Coming up')),
                ],
              ),
              if (s.units > 0) ...[
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: s.active / s.units,
                    minHeight: 6,
                    backgroundColor: Colors.white.withValues(alpha: 0.2),
                    valueColor: const AlwaysStoppedAnimation(Colors.white),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '${s.active} ${tr('of')} ${s.units} ${tr('units held a programme in the last 30 days')}',
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.9), fontSize: 12.5),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------- one committee

class PartyCommitteeScreen extends StatelessWidget {
  const PartyCommitteeScreen({super.key, required this.unitId, required this.areaId});

  final String unitId;
  final String areaId;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([MassOrgStore.instance, AppLanguage.instance]),
        builder: (context, _) {
          final store = MassOrgStore.instance;
          if (!store.hasUnit(unitId)) {
            return Scaffold(backgroundColor: Pal.page, appBar: palAppBar(tr('Mass organisations')));
          }
          final u = store.unit(unitId);
          final full = store.partyFull(areaId, u.orgId);
          final s = _Stats(unitId);
          final children = store.childrenOf(unitId);
          final list = store.partyProgrammesUnder(unitId);
          final coming = [for (final p in list) if (p.isOpen) p]..sort((a, b) => a.startsAt.compareTo(b.startsAt));
          final done = [for (final p in list) if (p.isHeld) p]..sort((a, b) => b.startsAt.compareTo(a.startsAt));
          final office = full ? store.officeAt(unitId) : const <MoRole>[];
          final path = store.pathOf(u);
          return Scaffold(
            backgroundColor: Pal.page,
            appBar: palAppBar(u.label, subtitle: '${store.orgShort(u.orgId)} · ${tr(store.levelName(u))}'),
            body: RefreshIndicator(
              color: Pal.red,
              onRefresh: store.load,
              child: ListView(
                padding: EdgeInsets.fromLTRB(18, 8, 18, 30 + MediaQuery.paddingOf(context).bottom),
                children: [
                  if (path.isNotEmpty) ...[
                    Text(path, style: const TextStyle(color: Pal.muted, fontSize: 12.5)),
                    const SizedBox(height: 12),
                  ],
                  _StatStrip(stats: s, color: orgColor(u.orgId)),
                  if (store.isReportingUnit(unitId)) ...[
                    const SizedBox(height: 22),
                    const StarTitle('Monthly reports'),
                    const SizedBox(height: 10),
                    PartyReportList(unitId: unitId),
                  ],
                  if (full) ...[
                    const SizedBox(height: 22),
                    const StarTitle('Office-bearers'),
                    const SizedBox(height: 10),
                    PaperCard(
                      padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
                      radius: 18,
                      child: office.isEmpty
                          ? const Padding(
                              padding: EdgeInsets.symmetric(vertical: 10),
                              child: Text('No office-bearers named yet.', style: TextStyle(color: Pal.muted)),
                            )
                          : Column(
                              children: [
                                for (final r in office)
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(r.kind.label, style: const TextStyle(color: Pal.muted, fontSize: 12)),
                                            Text(r.person.name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5)),
                                          ],
                                        ),
                                      ),
                                      if (r.person.tenDigits.isNotEmpty)
                                        IconButton(
                                          tooltip: tr('Call'),
                                          icon: const Icon(Icons.call_rounded, color: Pal.red, size: 20),
                                          onPressed: () => launchUrl(Uri(scheme: 'tel', path: '+91${r.person.tenDigits}')),
                                        ),
                                    ],
                                  ),
                              ],
                            ),
                    ),
                  ],
                  const SizedBox(height: 22),
                  StarTitle('${tr('Coming up')} (${coming.length})'),
                  const SizedBox(height: 10),
                  if (coming.isEmpty)
                    const _Empty(text: 'Nothing planned yet.')
                  else
                    for (final p in coming.take(8))
                      Padding(padding: const EdgeInsets.only(bottom: 10), child: ProgrammeRow(programme: p, unitId: unitId)),
                  const SizedBox(height: 16),
                  const StarTitle('Done lately'),
                  const SizedBox(height: 10),
                  if (done.isEmpty)
                    const _Empty(text: 'No programme added yet.')
                  else
                    for (final p in done.take(8))
                      Padding(padding: const EdgeInsets.only(bottom: 10), child: ProgrammeRow(programme: p, unitId: unitId)),
                  if (children.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    StarTitle(tr(store.levelOf(children.first)?.plural ?? 'Below')),
                    const SizedBox(height: 10),
                    PaperCard(
                      padding: EdgeInsets.zero,
                      radius: 18,
                      child: Column(
                        children: [
                          for (final (i, c) in children.indexed) ...[
                            if (i > 0) const Divider(height: 1, thickness: 0.6, indent: 16, color: Pal.line),
                            _ChildRow(unit: c, areaId: areaId, full: full),
                          ],
                        ],
                      ),
                    ),
                  ],
                  if (s.quiet.isNotEmpty && s.units > 1) ...[
                    const SizedBox(height: 16),
                    StarTitle('${tr('No programme in 30 days')} (${s.quiet.length})'),
                    const SizedBox(height: 10),
                    PaperCard(
                      radius: 18,
                      child: Text(
                        s.quiet.map((q) => q.label).join(', '),
                        style: const TextStyle(color: Pal.inkSoft, height: 1.5),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      );
}

class _StatStrip extends StatelessWidget {
  const _StatStrip({required this.stats, required this.color});

  final _Stats stats;
  final Color color;

  @override
  Widget build(BuildContext context) {
    Widget stat(String n, String label) => Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(n, style: Pal.number(size: 22, color: color)),
              Text(label, style: const TextStyle(color: Pal.muted, fontSize: 12)),
            ],
          ),
        );
    return PaperCard(
      radius: 18,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tr('This month'), style: const TextStyle(color: Pal.muted, fontSize: 12, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          Row(
            children: [
              stat('${stats.held}', tr('Programmes held')),
              stat('${stats.tookPart}', tr('Took part')),
              stat('${stats.coming}', tr('Coming up')),
              if (stats.units > 1) stat('${stats.active}/${stats.units}', tr('Units active')),
            ],
          ),
        ],
      ),
    );
  }
}

class _ChildRow extends StatelessWidget {
  const _ChildRow({required this.unit, required this.areaId, required this.full});

  final MoUnit unit;
  final String areaId;
  final bool full;

  @override
  Widget build(BuildContext context) {
    final store = MassOrgStore.instance;
    final s = _Stats(unit.id);
    final sec = full ? store.holder(unit.id, MoRoleKind.secretary)?.person.name : null;
    final quiet = unit.isUnit ? s.quiet.isNotEmpty : s.active == 0 && s.units > 0;
    final last = [for (final p in store.partyProgrammesUnder(unit.id)) if (p.isHeld) p]
      ..sort((a, b) => b.startsAt.compareTo(a.startsAt));
    final line = [
      if (full) sec == null ? tr('No secretary yet') : '${tr('Secretary')}: $sec',
      if (!unit.isUnit && s.units > 0) '${s.active}/${s.units} ${tr('units active')}',
      if (unit.isUnit)
        last.isEmpty ? tr('No programme added yet') : '${tr('Last')}: ${last.first.title}',
    ].join(' · ');
    return InkWell(
      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => PartyCommitteeScreen(unitId: unit.id, areaId: areaId),
      )),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        child: Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: quiet ? Pal.line : OrgColors.success,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(unit.label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5)),
                  if (line.isNotEmpty)
                    Text(line, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: full && sec == null ? Pal.red : Pal.muted, fontSize: 12.5)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: Pal.muted),
          ],
        ),
      ),
    );
  }
}
