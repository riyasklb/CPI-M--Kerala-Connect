import 'package:flutter/material.dart' hide Text;
import 'package:url_launcher/url_launcher.dart';

import '../home/page_bar.dart';
import '../home/party_style.dart';
import '../l10n/l10n.dart';
import '../organisation/org_ui.dart';
import '../organisation/widgets/form_widgets.dart';
import '../organisation/widgets/report_overview.dart' show AlertCount, NobodyAsking;
import 'mass_org_reports.dart';
import 'mass_org_look.dart';
import 'mass_org_store.dart';

// The party side of DYFI and SFI: one page per party Area Committee with the
// committees that report to it, their activity and what is coming up.
//
// Full view (area secretary, secretaries above, State office, the DYFI / SFI
// in-charge): office-bearers with phone numbers, one-line outcomes, photos.
// Everyone else on the Area Committee (or a committee above it): names of
// committees, programmes, dates, places and counts only.
// Ordinary DYFI / SFI members are never shown on the party side.

const Color _sfiColor = sfiRed;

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
                      '${store.orgShort(o.orgId)} · ${noteLine(top.id).$1}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: noteLine(top.id).$2, fontSize: 12),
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
            final attention = <MoNote>[
              for (final u in tops)
                for (final n in store.notesUnder(u.id, days: 30))
                  if (n.isSerious || n.asksHelp) n,
            ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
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
                        OrgSectionTitle('Needs your attention',
                            trailing: attention.isEmpty ? null : AlertCount(attention.length)),
                        const SizedBox(height: 12),
                        if (attention.isEmpty)
                          const NobodyAsking()
                        else
                          for (final n in attention.take(5))
                            Padding(padding: const EdgeInsets.only(bottom: 10), child: NoteCard(note: n, showCommittee: true)),
                        const SizedBox(height: 14),
                        FormNote(
                          icon: Icons.info_outline_rounded,
                          text: anyFull
                              ? 'You read their meeting notes and see their office-bearers. The rest of the Area Committee sees how things are going and the figures. DYFI and SFI members are not shown here. Their programmes are on your calendar.'
                              : 'You see how things are going and the figures. The words of the notes and the office-bearers are seen by the area secretary and the DYFI / SFI in-charge. Their programmes are on your calendar.',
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

class _OrgCard extends StatelessWidget {
  const _OrgCard({required this.unit, required this.areaId});

  final MoUnit unit;
  final String areaId;

  @override
  Widget build(BuildContext context) {
    final store = MassOrgStore.instance;
    final s = store.statsFor(unit.id);
    final full = store.partyFull(areaId, unit.orgId);
    final sec = full ? store.holder(unit.id, MoRoleKind.secretary) : null;
    final look = MoLook.of(unit.orgId);
    final pct = s.attendancePct;
    Widget stat(String n, String label) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            decoration: BoxDecoration(color: look.tint, borderRadius: BorderRadius.circular(12)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(n, style: Pal.number(size: 19, color: look.strong)),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(label, maxLines: 1, style: TextStyle(color: look.ink, fontSize: 11.5)),
                ),
              ],
            ),
          ),
        );
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: () => openMoReports(context, unit.id),
        child: Ink(
          padding: const EdgeInsets.fromLTRB(18, 16, 14, 16),
          decoration: look.hero(radius: 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  look.mark(),
                  Expanded(
                    child: Text(
                      '${store.orgShort(unit.orgId)} · ${tr(store.levelName(unit))}',
                      style: TextStyle(color: look.soft, fontSize: 12.5, fontWeight: FontWeight.w600),
                    ),
                  ),
                  Text(tr('Report'), style: TextStyle(color: look.ink, fontSize: 12.5, fontWeight: FontWeight.w600)),
                  Icon(Icons.chevron_right_rounded, color: look.ink),
                ],
              ),
              Text(unit.label, style: Pal.serif(size: 21, color: look.ink, height: 1.2)),
              if (sec != null)
                Row(
                  children: [
                    Expanded(
                      child: Text('${tr('Secretary')}: ${sec.person.name}',
                          style: TextStyle(color: look.soft, fontSize: 12.5)),
                    ),
                    if (sec.person.tenDigits.isNotEmpty)
                      IconButton(
                        tooltip: tr('Call'),
                        visualDensity: VisualDensity.compact,
                        icon: Icon(Icons.call_rounded, color: look.ink, size: 19),
                        onPressed: () => launchUrl(Uri(scheme: 'tel', path: '+91${sec.person.tenDigits}')),
                      ),
                  ],
                ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(color: look.tint, borderRadius: BorderRadius.circular(20)),
                child: Text(noteLine(unit.id).$1,
                    style: TextStyle(color: look.ink, fontSize: 12, fontWeight: FontWeight.w600)),
              ),
              const SizedBox(height: 12),
              Text(tr('Last 30 days'), style: TextStyle(color: look.soft, fontSize: 11.5)),
              const SizedBox(height: 6),
              Row(
                children: [
                  stat('${s.meetings}', tr('Meetings')),
                  const SizedBox(width: 8),
                  stat(pct == null ? '–' : '$pct%', tr('Attendance')),
                  const SizedBox(width: 8),
                  stat('${s.programmes}', tr('Programmes')),
                ],
              ),
              if (s.unitsTotal > 0) ...[
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: s.unitsActive / s.unitsTotal,
                    minHeight: 6,
                    backgroundColor: look.tint,
                    valueColor: AlwaysStoppedAnimation(look.strong),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '${s.unitsActive} ${tr('of')} ${s.unitsTotal} ${tr('units held something')}',
                  style: TextStyle(color: look.soft, fontSize: 12.5),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

