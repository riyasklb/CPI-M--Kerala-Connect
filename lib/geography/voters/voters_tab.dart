import 'dart:async';

import 'package:cpim_digital_connect/geography/geo_ui.dart';
import 'package:flutter/material.dart' hide Text;

import '../../access/access_hub_screen.dart' show AccessJob, AccessService;
import '../../l10n/l10n.dart';
import '../../organisation/data/org_repository.dart';
import '../../organisation/data/org_session.dart';
import '../../organisation/org_ui.dart';
import '../../organisation/widgets/org_visuals.dart' show FadeSlideIn;
import '../../organisation/widgets/page_header.dart';
import '../geo_repository.dart';
import 'branch_data.dart';
import 'branch_links_screen.dart';
import 'life_events_screen.dart';
import 'panchayat_voters_screen.dart' show BranchVotersCard, LinkHousesCard, PanchayatVotersScreen, VoterRing;
import 'roll_checks.dart';
import 'roll_upload_screen.dart';
import 'state_voters_view.dart';
import 'todays_work.dart';
import 'voter_admins_screen.dart';
import 'voter_data.dart';
import 'voter_field_map.dart';
import 'voter_list_screen.dart';
import 'voter_overview_screen.dart' show VoterRecentTile;
import 'voter_update_screen.dart';
import 'voter_widgets.dart';

/// The Voters tab: everything about voters in one place, apart from the
/// committee work on the Party tab.
///
/// For a committee secretary: their branches first, with how far each has
/// got, (local secretaries and above) linking houses to branches, and
/// choosing voter admins. A voter admin sees the branches chosen for them.
/// For an area admin, one simple path: numbers and "Find a voter", then
/// their panchayats (tap one for its booths or wards, then the voters),
/// one "Add voters" button, and the latest house-visit updates.
/// The State office gets the Kerala view instead.
class VotersTab extends StatefulWidget {
  const VotersTab({super.key});

  @override
  State<VotersTab> createState() => _VotersTabState();
}

class _VotersTabState extends State<VotersTab> {
  List<BoothOverview>? _booths;
  List<RecentUpdate> _recent = const [];
  List<BranchSlice> _slices = const [];
  List<LifeEvent> _events = const [];

  /// Null for those who only look on (area and district secretaries).
  TodaysWork? _today;
  bool _failed = false;

  VoterAccess get _access => GeoRepository.instance.voterAccess;

  /// A branch secretary, or a voter admin chosen for some branches, with no
  /// wider voter role: those branches are all there is.
  bool get _branchOnly =>
      _access.byBranch && (_access.level ?? 'branch') == 'branch' && GeoRepository.instance.roles.isEmpty;

  bool get _isOffice => OrgRepository.instance.isStateOffice(OrgSession.instance.memberId);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_isOffice) return; // StateVotersView loads its own.
    unawaited(VoterChecks.instance.load());
    try {
      final r = await Future.wait([
        VoterOverviewData.booths(),
        VoterOverviewData.recent(limit: 8),
        if (_access.byBranch) BranchLinks.overview(null) else Future.value(const <BranchSlice>[]),
        LifeEvent.load().catchError((Object _) => const <LifeEvent>[]),
        TodaysWork.load().then<Object>((w) => w ?? false).catchError((Object _) => false),
      ]);
      if (!mounted) return;
      final booths = r[0] as List<BoothOverview>;
      setState(() {
        _booths = booths;
        _recent = r[1] as List<RecentUpdate>;
        _slices = r[2] as List<BranchSlice>;
        _events = r[3] as List<LifeEvent>;
        final today = r[4];
        _today = today is TodaysWork && today.families > 0 ? today : null;
        _failed = false;
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _push(Widget page) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
    if (mounted) _load();
  }

  String get _areaName => _access.unitName ?? [for (final b in _access.adminBranches) tr(b.name)].join(' · ');

  void _openArea(_Area a) => _push(PanchayatVotersScreen(localBodyId: a.localBodyId, name: a.name));

  /// The person's booths grouped by panchayat; booths not yet placed in a
  /// panchayat come last. Panchayats in their area with no list yet show too.
  List<_Area> _areas(List<BoothOverview> booths) {
    final byLb = <String?, List<BoothOverview>>{};
    for (final b in booths) {
      byLb.putIfAbsent(b.localBodyId, () => []).add(b);
    }
    final geo = GeoRepository.instance;
    final names = {for (final lb in geo.localBodiesInScope) lb.id: lb.name};
    for (final id in names.keys) {
      byLb.putIfAbsent(id, () => []);
    }
    final out = [
      for (final e in byLb.entries)
        if (e.key != null)
          _Area(e.key, names[e.key] ?? e.value.firstOrNull?.localBodyName ?? tr('Local body'), e.value),
    ]..sort((a, b) => a.name.compareTo(b.name));
    final loose = byLb[null];
    if (loose != null && loose.isNotEmpty) out.add(_Area(null, tr('Other booths'), loose));
    return out;
  }

  Future<void> _openUpdate(RecentUpdate u) async {
    final v = await VoterOverviewData.voter(u);
    if (!mounted) return;
    if (v == null) {
      showOrgSnack(context, 'Could not open this voter.');
      return;
    }
    if (await VoterUpdateScreen.open(context, [v], 0)) _load();
  }

  /// Search the voters of one local body (or booth). With one area, straight
  /// in; with several, pick first.
  Future<void> _findVoter() async {
    final booths = _booths ?? const <BoothOverview>[];
    final areas = <String, (VoterScope, String, String)>{};
    for (final b in booths) {
      if (b.localBodyId != null) {
        final name = b.localBodyName ?? tr('Local body');
        areas.putIfAbsent('lb:${b.localBodyId}',
            () => (VoterScope.localBody(b.localBodyId!), '$name voters', '${b.acNumber} ${b.acName}'));
      } else {
        areas.putIfAbsent('b:${b.partId}',
            () => (VoterScope.booth(b.partId), 'Booth ${b.partNumber} voters', '${b.acNumber} ${b.acName}'));
      }
    }
    if (areas.isEmpty) {
      showOrgSnack(context, 'No voter lists are loaded in your areas yet.');
      return;
    }
    final pick = areas.length == 1
        ? areas.values.first
        : await showOrgSheet<(VoterScope, String, String)>(
            context,
            OrgSheet(
              title: 'Search in',
              children: [
                for (final a in areas.values)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.location_city_rounded, color: OrgColors.brandRed),
                    title: Text(a.$2, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(a.$3),
                    onTap: () => Navigator.of(context).pop(a),
                  ),
              ],
            ),
          );
    if (pick != null && mounted) _push(VoterListScreen(scope: pick.$1, title: pick.$2));
  }

  List<Widget> _branchCards(Widget Function(Widget) reveal) {
    if (_slices.isEmpty) {
      return [
        reveal(OrgCard(
          child: EmptyHint(
            icon: Icons.how_to_vote_outlined,
            message: _access.canLink
                ? 'No voter list for your area yet. Upload the Election Commission roll PDFs of your booths below. '
                    'Then choose the branch for each booth.'
                : 'Your local secretary links houses to your branch. Its voters will show here.',
          ),
        )),
        const SizedBox(height: 10),
      ];
    }
    final branches = BranchTotals.of(_slices);
    return [
      if (_slices.any((s) => s.canLink)) ...[
        reveal(LinkHousesCard(
          started: branches.any((b) => b.branchId != null),
          onTap: () => _push(BranchLinksScreen(localBodyId: null, name: _access.unitName ?? '')),
        )),
        const SizedBox(height: 10),
      ],
      for (final b in branches)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: reveal(BranchVotersCard(
            branch: b,
            onTap: () => _push(VoterListScreen(
              scope: VoterScope.branch(null, b.branchId ?? VoterScope.noBranch),
              title: b.branchName ?? 'No branch yet',
            )),
          )),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    // The State Committee sees Kerala, districts and constituencies first.
    if (_isOffice) return const StateVotersView();
    final booths = _booths;
    final t = OverviewTotals(booths ?? const []);
    var step = 0;
    Widget reveal(Widget child) => FadeSlideIn(index: step++, child: child);
    return RefreshIndicator(
      color: OrgColors.brandRed,
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 130),
        children: [
          OrgPageHeader(
            title: 'Voters',
            subtitle: _access.unitName ??
                (_access.adminBranches.isEmpty
                    ? 'Your panchayats and house visits'
                    : [for (final b in _access.adminBranches) tr(b.name)].join(' · ')),
            icon: Icons.how_to_vote_rounded,
            bottom: _HeaderBottom(t: booths == null ? null : t, onFind: _findVoter),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (booths == null && !_failed)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 40),
                    child: SkeletonList(),
                  )
                else if (booths == null)
                  OrgCard(
                    onTap: _load,
                    child: const EmptyHint(
                      icon: Icons.cloud_off_rounded,
                      message: 'Could not load voters. Tap to try again.',
                    ),
                  )
                else ...[
                  if (booths.isNotEmpty) ...[
                    if (_today != null)
                      reveal(TodaysWorkCard(work: _today!, name: _areaName, onOpen: _push))
                    else
                      reveal(LifeEventsCard(events: _events, onTap: () => _push(const LifeEventsScreen()))),
                    const SizedBox(height: 18),
                  ],
                  if (_access.byBranch) ...[
                    if (_access.adminBranches.isNotEmpty) ...[
                      reveal(MyVoterAdminNote(branches: _access.adminBranches)),
                      const SizedBox(height: 18),
                    ],
                    reveal(OrgSectionTitle(
                        _branchOnly && BranchTotals.of(_slices).length < 2 ? 'Your branch' : 'Your branches')),
                    const SizedBox(height: 10),
                    ..._branchCards(reveal),
                    if (_access.secretary) reveal(VoterAdminsCard(onTap: () => AccessService.open(context, job: AccessJob.voter))),
                    const SizedBox(height: 22),
                  ],
                  if (!_branchOnly && (!_access.byBranch || _areas(booths).isNotEmpty)) ...[
                    reveal(OrgSectionTitle(_access.byBranch ? 'By panchayat and booth' : 'Your panchayats')),
                    const SizedBox(height: 10),
                  ],
                  if (!_branchOnly) for (final a in _areas(booths))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: reveal(_AreaCard(area: a, onTap: () => _openArea(a))),
                    ),
                  if (_areas(booths).isEmpty && !_access.byBranch)
                    reveal(const EmptyHint(
                      icon: Icons.how_to_vote_outlined,
                      message: 'No areas are assigned to you yet. The State office assigns them.',
                    )),
                  if (!_branchOnly) ...[
                    const SizedBox(height: 8),
                    reveal(_AddVotersTile(onTap: () => _push(const RollUploadScreen()))),
                  ],
                  if (booths.isNotEmpty && (_access.byBranch || GeoRepository.instance.roles.isNotEmpty)) ...[
                    const SizedBox(height: 22),
                    reveal(const OrgSectionTitle('Check the roll')),
                    const SizedBox(height: 10),
                    reveal(RollChecks(
                      localBodyId: null,
                      name: _areaName,
                      onOpen: _push,
                    )),
                  ],
                  const SizedBox(height: 22),
                  reveal(const OrgSectionTitle('Latest updates')),
                  const SizedBox(height: 10),
                  if (_recent.isEmpty)
                    reveal(const EmptyHint(
                      icon: Icons.history_rounded,
                      message: 'Updates from house visits will show here.',
                    ))
                  else
                    for (final u in _recent)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: reveal(VoterRecentTile(update: u, onTap: () => _openUpdate(u))),
                      ),
                  const SizedBox(height: 8),
                  const GeoNote(
                    'Leaning is only what a worker saw or heard in person, never guessed from a name or '
                    'community. Every voter list opened is recorded.',
                    icon: Icons.lock_outline_rounded,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Numbers in the red header, and the search pill.
class _HeaderBottom extends StatelessWidget {
  const _HeaderBottom({required this.t, required this.onFind});

  final OverviewTotals? t;
  final VoidCallback onFind;

  @override
  Widget build(BuildContext context) {
    final t = this.t;
    Widget stat(String value, String label) => Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(value, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
              Text(label, style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 11.5)),
            ],
          ),
        );
    final pct = t == null || t.total == 0 ? 0 : (t.updated * 100 / t.total).round();
    final withUs = t == null || t.assessed == 0 ? null : (t.withUs * 100 / t.assessed).round();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            stat(t == null ? '–' : fieldNumber(t.total), 'Voters'),
            stat(t == null ? '–' : '${t.booths}', 'Booths'),
            stat(t == null ? '–' : '$pct%', 'Updated'),
            // A percentage of a handful of marked voters misleads: show the count until 50 are marked.
            stat(
              withUs == null ? '–' : (t!.assessed < 50 ? voterNum(t.withUs) : '$withUs%'),
              'With us',
            ),
          ],
        ),
        if (t != null && t.total > 0) ...[
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: t.updated / t.total,
              minHeight: 5,
              backgroundColor: Colors.white.withValues(alpha: 0.18),
              color: const Color(0xFFFFD27A),
            ),
          ),
        ],
        const SizedBox(height: 14),
        Material(
          color: Colors.white,
          shape: const StadiumBorder(),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: onFind,
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  Icon(Icons.search_rounded, color: OrgColors.brandRed),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text('Find a voter: name, house, ID or phone',
                        style: TextStyle(color: OrgColors.muted, fontSize: 14)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// One panchayat (or the booths not yet in one) and its booths.
class _Area {
  _Area(this.localBodyId, this.name, this.booths) : t = OverviewTotals(booths);

  final String? localBodyId;
  final String name;
  final List<BoothOverview> booths;
  final OverviewTotals t;
}

class _AreaCard extends StatelessWidget {
  const _AreaCard({required this.area, required this.onTap});

  final _Area area;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = area.t;
    final lb = GeoRepository.instance.localBody(area.localBodyId);
    final ac = area.booths.map((b) => '${b.acNumber} ${b.acName}').toSet().join(', ');
    final left = t.total - t.updated;
    Widget stat(String value, String label) => Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(value, style: const TextStyle(color: OrgColors.text, fontSize: 17, fontWeight: FontWeight.w900)),
              Text(label, style: const TextStyle(color: OrgColors.muted, fontSize: 11)),
            ],
          ),
        );
    return OrgCard(
      onTap: onTap,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (t.total > 0)
                VoterRing(
                  value: t.updated / t.total,
                  label: '${voterPct(t.updated, t.total)}%',
                  caption: tr('visited'),
                  size: 64,
                )
              else
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: OrgColors.brandRed.withValues(alpha: 0.08)),
                  child: const Icon(Icons.holiday_village_rounded, color: OrgColors.brandRed, size: 28),
                ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(area.name,
                        style: const TextStyle(color: OrgColors.text, fontSize: 19, fontWeight: FontWeight.w900)),
                    Text(
                      [
                        if (lb?.nameMl != null) lb!.nameMl!,
                        if (ac.isNotEmpty) ac else if (lb != null) lb.bodyType,
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: OrgColors.muted, fontSize: 12.5),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      t.total == 0
                          ? tr('No voter list added yet')
                          : left == 0
                              ? tr('Every voter is updated.')
                              : '${voterNum(left)} still to visit',
                      style: TextStyle(
                        color: t.total > 0 && left == 0 ? OrgColors.success : OrgColors.brandRed,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                width: 34,
                height: 34,
                decoration: const BoxDecoration(shape: BoxShape.circle, gradient: OrgColors.header),
                child: const Icon(Icons.arrow_forward_rounded, color: Colors.white, size: 18),
              ),
            ],
          ),
          if (t.total > 0) ...[
            const SizedBox(height: 14),
            const Divider(height: 1, color: OrgColors.line),
            const SizedBox(height: 12),
            Row(
              children: [
                stat(voterNum(t.total), 'Voters'),
                stat(voterNum(t.households), 'Families'),
                stat('${t.booths}', 'Booths'),
                stat(voterNum(t.withUs), 'With us'),
              ],
            ),
            CheckPills(parts: {for (final b in area.booths) b.partId}),
          ],
        ],
      ),
    );
  }
}

/// The one way to add or refresh voter lists.
class _AddVotersTile extends StatelessWidget {
  const _AddVotersTile({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => OrgCard(
        onTap: onTap,
        borderColor: OrgColors.brandRed.withValues(alpha: 0.35),
        child: const Row(
          children: [
            Icon(Icons.upload_file_rounded, color: OrgColors.brandRed),
            SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Add voters',
                      style: TextStyle(color: OrgColors.text, fontSize: 15.5, fontWeight: FontWeight.w800)),
                  Text('Upload roll PDFs, many at once',
                      style: TextStyle(color: OrgColors.muted, fontSize: 12.5)),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
          ],
        ),
      );
}
