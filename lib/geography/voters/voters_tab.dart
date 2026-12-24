import 'dart:async';

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../../app_features.dart';
import '../../home/look.dart';
import '../../home/party_style.dart';
import '../../l10n/l10n.dart';
import '../../organisation/data/org_repository.dart';
import '../../organisation/data/org_session.dart';
import '../../organisation/org_ui.dart';
import '../../organisation/widgets/org_visuals.dart' show FadeSlideIn;
import '../geo_repository.dart';
import '../geo_ui.dart';
import 'branch_data.dart';
import 'booth_pick_screens.dart';
import 'branch_links_screen.dart';
import 'committee_picture.dart' show MyPicture;
import 'committee_tree.dart';
import 'life_events_screen.dart';
import 'panchayat_voters_screen.dart' show BranchVotersCard, LinkHousesCard, PanchayatVotersScreen, VoterRing;
import 'roll_checks.dart';
import 'roll_upload_screen.dart';
import 'state_voters_view.dart';
import 'todays_work.dart';
import 'voter_dashboard_screen.dart';
import 'voter_data.dart';
import 'voter_demo.dart';
import 'voter_home.dart';
import 'voter_list_screen.dart';
import 'voter_people_screens.dart';
import 'voter_tools.dart';
import 'voter_widgets.dart';
import 'voters_ui.dart';

/// The Voters tab, the same order for everyone (as Party, Study and Media):
/// 1. Search, beside the title.
/// 2. Whose voters, three numbers, how many are visited.
/// 3. Today's work, for those who visit houses (one branch or booth: the next
///    house is on the top card).
/// 4. Committees with others under them: Overview (map and graphs) ·
///    Committees (the tree) · Places. A single branch or booth: its own
///    dashboard, house by house. Others: by branch or by place. One list at a time.
/// 5. Your team, then checks and dates: one tile for each other job.
/// The State office gets the Kerala view instead.
class VotersTab extends StatefulWidget {
  const VotersTab({super.key});

  @override
  State<VotersTab> createState() => _VotersTabState();
}

class _VotersTabState extends State<VotersTab> {
  List<BoothOverview>? _booths;
  List<BranchSlice> _slices = const [];

  /// Null for those who only look on (area and district secretaries).
  TodaysWork? _today;
  bool _failed = false;

  /// Goes up with every load, so the committee tree loads again too.
  int _loads = 0;

  /// Where: by place instead of by branch or committee.
  bool _place = false;
  _View _view = _View.overview;

  VoterAccess get _access => GeoRepository.instance.voterAccess;

  /// One branch or one booth is the whole of this person's voters: its page
  /// is the tab, with nothing to open first. Null for everyone else.
  VoterScope? get _alone {
    final branches = BranchTotals.of(_slices);
    final single = _branchOnly && branches.length == 1 ? branches.first : null;
    return single?.branchId != null
        ? VoterScope.branch(null, single!.branchId!)
        : _boothOnly && _access.booths.length == 1
            ? VoterScope.booth(_access.booths.first.id)
            : null;
  }

  /// The booth and polling station under the name, for [_alone].
  String _aloneLine(List<BoothOverview> booths, VoterScope alone) => alone.partId != null
      ? _access.booths.first.station
      : booths.length == 1
          ? [
              '${tr('Booth')} ${booths.first.partNumber}',
              if ((booths.first.stationName ?? '').isNotEmpty) booths.first.stationName!,
            ].join(' · ')
          : '${booths.length} ${tr('booths')}';

  /// A branch secretary, or a voter admin chosen for some branches, with no
  /// wider voter role: those branches are all there is.
  bool get _branchOnly =>
      _access.byBranch && (_access.level ?? 'branch') == 'branch' && GeoRepository.instance.roles.isEmpty;

  /// Has committees under it: they show as a tree. A local committee's tree is
  /// its branches; with no voters at all yet it gets the first step instead.
  bool get _seesTree =>
      _access.secretary &&
      (_access.level == 'area' || _access.level == 'district' || (_access.level == 'local' && _slices.isNotEmpty));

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
        // Also for electoral admins: they link the houses.
        BranchLinks.overview(null).catchError((Object _) => const <BranchSlice>[]),
        TodaysWork.load().then<Object>((w) => w ?? false).catchError((Object _) => false),
      ]);
      if (!mounted) return;
      final booths = r[0] as List<BoothOverview>;
      setState(() {
        _booths = booths;
        _loads++;
        _slices = r[1] as List<BranchSlice>;
        final today = r[2];
        _today = today is TodaysWork && today.families > 0 && GeoRepository.instance.canUpdateVoters ? today : null;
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

  Future<void> _pushAsync(Future<void> Function(BuildContext) open) async {
    await open(context);
    if (mounted) _load();
  }

  bool get _demo => VoterDemo.instance.active;

  /// Area and district secretaries: numbers and charts, no voter names.
  bool get _names => GeoRepository.instance.seesVoterNames;

  String get _areaName =>
      _access.unitName ??
      [
        for (final b in _access.adminBranches) tr(b.name),
        for (final b in _access.booths) '${tr('Booth')} ${b.partNumber}',
      ].join(' · ');

  /// Booth secretary and nothing else: the booths are the whole of it.
  bool get _boothOnly =>
      _access.booths.isNotEmpty && !_access.byBranch && GeoRepository.instance.roles.isEmpty;

  void _openBooth(BoothJob b) => _push(VoterDashboardScreen(
        scope: VoterScope.booth(b.id),
        title: '${tr('Booth')} ${b.partNumber}',
      ));

  /// The booths of a booth secretary: every voter in them.
  List<Widget> _boothCards(Widget Function(Widget) reveal) => [
        for (final b in _access.booths)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: reveal(PaperCard(
              onTap: () => _openBooth(b),
              padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(color: Pal.redSoft, borderRadius: BorderRadius.circular(13)),
                    child: const Icon(Icons.how_to_vote_rounded, color: Pal.red, size: 21),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${tr('Booth')} ${b.partNumber}',
                            style: const TextStyle(color: Pal.ink, fontSize: 15, fontWeight: FontWeight.w700)),
                        if (b.station.isNotEmpty)
                          Text(b.station,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Pal.muted, fontSize: 12.5)),
                        Text('${tr('Booth secretary')} · ${tr('every voter of the booth')}',
                            style: const TextStyle(color: Pal.muted, fontSize: 12.5)),
                        if (b.shared)
                          const Text('Some people are with another branch',
                              style: TextStyle(color: Pal.muted, fontSize: 12.5, fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded, color: Pal.muted),
                ],
              ),
            )),
          ),
      ];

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
                    title: Text(a.$2, style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text(a.$3),
                    onTap: () => Navigator.of(context).pop(a),
                  ),
              ],
            ),
          );
    if (pick != null && mounted) _push(VoterListScreen(scope: pick.$1, title: pick.$2));
  }

  /// The branches of a branch or local secretary, or of a voter admin.
  List<Widget> _branchCards(Widget Function(Widget) reveal) {
    if (_slices.isEmpty) {
      return [
        reveal(PaperCard(
          child: EmptyHint(
            icon: Icons.how_to_vote_outlined,
            message: _access.canLink
                ? AppFeatures.rollUpload
                    ? 'No voter list for your area yet. Tap "Add voters" below to upload the roll PDFs of your booths.'
                    : 'No voter list for your area yet.'
                : _access.pickBranches.isNotEmpty
                    ? 'Pick your branch\'s booths in "Our booths" below. Their voters will show here.'
                    : 'Your branch secretary picks the booths your branch works in. Their voters will show here.',
          ),
        )),
      ];
    }
    final branches = BranchTotals.of(_slices);
    return [
      // The first step, until some houses are linked; then a tile below.
      if (_canLink && GeoRepository.instance.isElectoralAdmin && branches.every((b) => b.branchId == null)) ...[
        reveal(LinkHousesCard(started: false, onTap: _link)),
        const SizedBox(height: 10),
      ],
      for (final b in branches)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: reveal(BranchVotersCard(branch: b, onTap: () => _openBranch(b))),
        ),
    ];
  }

  /// A branch opens its dashboard; houses with no branch yet open as a list.
  /// Area and district secretaries (numbers only) open no names list.
  void _openBranch(BranchTotals b) {
    if (b.branchId == null && !_names) return;
    _push(b.branchId == null
        ? const VoterListScreen(scope: VoterScope.branch(null, VoterScope.noBranch), title: 'No branch yet')
        : VoterDashboardScreen(scope: VoterScope.branch(null, b.branchId!), title: b.branchName ?? tr('Branch')));
  }

  void _openNoBranch() =>
      _push(const VoterListScreen(scope: VoterScope.branch(null, VoterScope.noBranch), title: 'No branch yet'));

  bool get _canLink => _slices.any((s) => s.canLink);

  void _link() => _push(BranchLinksScreen(localBodyId: null, name: _heroName));

  /// The committee or branches, or the panchayats an electoral admin looks after.
  String get _heroName =>
      _areaName.isNotEmpty ? _areaName : [for (final a in _areas(_booths ?? const []).take(2)) a.name].join(' · ');

  List<Widget> _placeCards(List<_Area> areas, Widget Function(Widget) reveal) => [
        if (areas.isEmpty)
          reveal(const EmptyHint(
            icon: Icons.how_to_vote_outlined,
            message: 'No areas are assigned to you yet. The State office assigns them.',
          ))
        else
          for (final a in areas)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: reveal(_AreaCard(area: a, onTap: () => _openArea(a))),
            ),
      ];

  /// Who works with these voters, and which booths are theirs.
  List<Widget> _team() => [
        if (_access.pickBranches.isNotEmpty)
          ModuleTile(
            icon: Icons.how_to_vote_rounded,
            title: 'Our booths',
            subtitle: 'Pick the booths your branch works in',
            onTap: () => _pushAsync(openOurBooths),
          ),
        if (_access.secretary && _access.level == 'branch')
          ModuleTile(
            icon: Icons.manage_accounts_rounded,
            title: 'Voter admin',
            subtitle: 'One member works with you',
            onTap: () => openVoterAdmin(context),
          ),
        if (_access.boothLead)
          ModuleTile(
            icon: Icons.how_to_vote_rounded,
            title: 'Booth secretaries',
            subtitle: 'Choose one for each booth',
            onTap: () => _push(const BoothSecretariesScreen()),
          ),
        // A branch secretary opens the booth from "Our booths" for this.
        if (_access.booths.isNotEmpty && _access.pickBranches.isEmpty)
          ModuleTile(
            icon: Icons.swap_horiz_rounded,
            title: 'People of another branch',
            subtitle: 'Give their houses to that branch',
            onTap: () => _pushAsync(openBoothBranches),
          ),
      ];

  /// What to look at now and then. [alone]: the page is one branch or booth,
  /// without the "Today's work" card.
  List<Widget> _checks(List<BoothOverview> booths, {bool alone = false}) => [
        if (alone && (_today?.counts[WorkList.match] ?? 0) > 0)
          ModuleTile(
            icon: Icons.how_to_reg_rounded,
            title: 'Now on the roll?',
            subtitle: 'People you added may now be voters',
            count: _today!.counts[WorkList.match]!,
            onTap: () => _push(const WorkHousesScreen(list: WorkList.match)),
          ),
        if (booths.isNotEmpty && _names)
          CheckRollTile(onTap: () => _push(CheckRollScreen(name: _areaName))),
        if (booths.isNotEmpty && _names)
          ModuleTile(
            icon: Icons.history_rounded,
            title: 'Latest visits',
            subtitle: 'Who noted what, and when',
            onTap: () => _push(const LatestVisitsScreen()),
          ),
        if (booths.isNotEmpty && (_today == null || alone) && _names && GeoRepository.instance.seesFamilyEvents)
          ModuleTile(
            icon: Icons.cake_rounded,
            title: 'Family events',
            subtitle: 'Birthdays, weddings and deaths',
            count: alone ? _today?.eventsToday ?? 0 : 0,
            onTap: () => _push(const LifeEventsScreen()),
          ),
        // Branches pick their booths and the booth secretary splits a shared
        // one ("Our booths", "Booth branches"); the electoral admin links
        // from the red card.
        // Uploading a real roll waits for the live version.
        if (AppFeatures.rollUpload && !_branchOnly && !_demo)
          ModuleTile(
            icon: Icons.upload_file_rounded,
            title: 'Add voters',
            subtitle: 'Upload roll PDFs',
            onTap: () => _push(const RollUploadScreen()),
          ),
      ];

  @override
  Widget build(BuildContext context) {
    // The State Committee sees Kerala, districts and constituencies first.
    if (_isOffice) return const StateVotersView();
    final booths = _booths;
    final t = OverviewTotals(booths ?? const []);
    var step = 0;
    Widget reveal(Widget child) => FadeSlideIn(index: step++, child: child);
    final alone = booths == null || booths.isEmpty ? null : _alone;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Material(
        color: Pal.page,
        child: Stack(children: [
          RefreshIndicator(
          color: Pal.red,
          edgeOffset: MediaQuery.paddingOf(context).top,
          onRefresh: _load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top + 6, bottom: 130),
            children: [
              if (alone != null)
                // One branch or one booth: the new look, with whose voters
                // these are under the title.
                LxPageTitle(
                  title: 'Voters',
                  subtitle: [_heroName, _aloneLine(booths!, alone)].where((x) => x.trim().isNotEmpty).join(' · '),
                  trailing: _names
                      ? IconButton(
                          tooltip: tr('Find a voter'),
                          onPressed: _findVoter,
                          icon: const Icon(Icons.search_rounded, color: Lx.ink),
                        )
                      : null,
                )
              else
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 16, 14),
                child: Row(children: [
                  Expanded(child: Text('Voters', style: Pal.serif(size: 32, height: 1.1))),
                  if (_names && (booths?.isNotEmpty ?? false))
                    Material(
                      color: const Color(0xFFF7F3F1),
                      shape: const CircleBorder(),
                      child: IconButton(
                        tooltip: tr('Find a voter'),
                        onPressed: _findVoter,
                        icon: const Icon(Icons.search_rounded, color: Pal.ink),
                      ),
                    ),
                ]),
              ),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: alone != null ? 0 : 20),
                child: booths == null
                    ? (_failed
                        ? PaperCard(
                            onTap: _load,
                            child: const EmptyHint(
                              icon: Icons.cloud_off_rounded,
                              message: 'Could not load voters. Tap to try again.',
                            ),
                          )
                        : const SkeletonList())
                    : _content(booths, t, reveal),
              ),
            ],
          ),
        ),
          // The clock stays readable over the page.
          Positioned(
              left: 0, right: 0, top: 0, height: MediaQuery.paddingOf(context).top, child: const ColoredBox(color: Pal.page)),
        ]),
      ),
    );
  }

  Widget _content(List<BoothOverview> booths, OverviewTotals t, Widget Function(Widget) reveal) {
    final areas = _areas(booths);
    final byPlace = !_branchOnly && areas.isNotEmpty;
    final both = _access.byBranch && byPlace;
    final showPlace = !_access.byBranch || (both && _place);
    final givers = {
      for (final b in _access.adminBranches) if (b.givenBy != null) b.givenBy!,
    }.join(', ');
    final electoral = GeoRepository.instance.isElectoralAdmin && _slices.isNotEmpty;
    final linked = _slices.fold(0, (a, s) => s.branchId == null ? a : a + s.voters);
    // One branch or one booth: its dashboard is the page, nothing to open.
    final alone = _alone;
    // Their page keeps its own margins; what follows it lines up with it.
    final inset = booths.isNotEmpty && alone != null ? 24.0 : 0.0;
    final team = _team();
    final checks = _checks(booths, alone: alone != null);
    final eyebrow = _access.secretary
        ? switch (_access.level) {
            'branch' => alone != null ? 'Branch secretary' : 'Branch',
            'local' => 'Local Committee',
            'area' => 'Area Committee',
            _ => 'District Committee',
          }
        : _access.adminBranches.isNotEmpty
            ? 'Voter admin'
            : _access.booths.isNotEmpty
                ? 'Booth secretary'
                : 'Voter admin';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (booths.isNotEmpty && alone != null) ...[
          // Their whole page: the walk, the groups, and the doors to the rest.
          reveal(VoterHome(
            key: ValueKey('home-${alone.branchId}-${alone.partId}'),
            scope: alone,
            eyebrow: eyebrow,
            name: _heroName,
            line: alone.partId != null
                ? _access.booths.first.station
                : booths.length == 1
                    ? '${tr('Booth')} ${booths.first.partNumber} · ${booths.first.stationName ?? ''}'
                    : '${booths.length} ${tr('booths')}',
            reload: _loads,
            team: team,
            checks: checks,
            checkCount: (_today?.duplicates ?? 0) + (_today?.suspicious ?? 0) + (_today?.counts[WorkList.match] ?? 0),
            onChanged: _load,
            page: true,
          )),
          const SizedBox(height: 28),
        ] else if (booths.isNotEmpty) ...[
          reveal(VotersHero(
            eyebrow: eyebrow,
            name: _heroName,
            stats: [
              (voterNum(t.total), 'Voters'),
              ('${t.booths}', t.booths == 1 ? 'Booth' : 'Booths'),
              (t.assessed == 0 ? '–' : voterNum(t.withUs), 'With us'),
            ],
            // An electoral admin's work is linking houses, not visits.
            visited: electoral ? linked : t.updated,
            total: t.total,
            progress: electoral ? '${voterNum(linked)} of ${voterNum(t.total)} voters have a branch' : null,
            button: electoral && _canLink ? 'Link houses to branches' : null,
            onButton: _link,
          )),
          const SizedBox(height: 22),
        ],
        Padding(
          padding: EdgeInsets.symmetric(horizontal: inset),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (booths.isEmpty && _access.pickBranches.isNotEmpty) ...[
          reveal(PaperCard(
            onTap: () => _pushAsync(openOurBooths),
            padding: const EdgeInsets.fromLTRB(16, 16, 12, 16),
            child: const Row(
              children: [
                Icon(Icons.how_to_vote_rounded, color: Pal.red, size: 28),
                SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Pick your branch\'s booths',
                          style: TextStyle(color: Pal.ink, fontSize: 16, fontWeight: FontWeight.w700)),
                      SizedBox(height: 2),
                      Text('Your voters show here once you pick the booths your branch works in.',
                          style: TextStyle(color: Pal.muted, fontSize: 13, height: 1.35)),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: Pal.muted),
              ],
            ),
          )),
          const SizedBox(height: 22),
        ],
        if (booths.isNotEmpty && alone == null && _today != null) ...[
          reveal(TodaysWorkCard(work: _today!, name: _areaName, onOpen: _push)),
          const SizedBox(height: 24),
        ],
        // A branch secretary who is also a booth secretary: the booth shows only
        // when some of its people are with another branch.
        if (_access.booths.isNotEmpty && (alone == null || (!_boothOnly && _access.booths.any((b) => b.shared)))) ...[
          reveal(StarTitle(_access.booths.length == 1 ? 'Your booth' : 'Your booths')),
          const SizedBox(height: 12),
          ..._boothCards(reveal),
          const SizedBox(height: 14),
        ],
        if (_seesTree && booths.isNotEmpty) ...[
          WordTabs<_View>(
            values: [for (final v in _View.values) if (v != _View.places || areas.isNotEmpty) (v, v.label)],
            selected: _view,
            inset: 0,
            onChanged: (v) => setState(() => _view = v),
          ),
          const SizedBox(height: 20),
          switch (_view) {
            _View.overview => MyPicture(key: const ValueKey('picture'), booths: booths, reload: _loads, tree: true),
            _View.committees =>
              CommitteeTree(
                key: const ValueKey('tree'),
                reload: _loads,
                onLink: _canLink ? _link : _names ? _openNoBranch : null),
            _View.places => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: _placeCards(areas, (w) => w),
              ),
          },
          const SizedBox(height: 32),
        ] else if (booths.isNotEmpty && _boothOnly && alone == null) ...[
          MyPicture(booths: booths, reload: _loads, tree: false),
          const SizedBox(height: 32),
        ] else if (alone == null && !_boothOnly) ...[
          // The switch says it all; a single list gets its own title.
          if (!both) reveal(StarTitle(showPlace ? 'Your panchayats' : _seesTree ? 'Your committees' : 'Your branches')),
          if (both)
            reveal(VotersSwitch(
              labels: [
                (Icons.account_tree_rounded, _seesTree ? 'By committee' : 'By branch'),
                (Icons.place_rounded, 'By place'),
              ],
              selected: showPlace ? 1 : 0,
              onChanged: (i) => setState(() => _place = i == 1),
            )),
          const SizedBox(height: 12),
          if (showPlace)
            ..._placeCards(areas, reveal)
          else if (_seesTree)
            reveal(CommitteeTree(reload: _loads, onLink: _canLink ? _link : _names ? _openNoBranch : null))
          else
            ..._branchCards(reveal),
          const SizedBox(height: 24),
        ],
        // One branch or booth has these behind its doors.
        if (alone == null || booths.isEmpty)
        for (final (title, tiles) in [('Your team', team), ('Checks and dates', checks)])
          if (tiles.isNotEmpty) ...[
            reveal(StarTitle(title)),
            const SizedBox(height: 12),
            reveal(TileGrid(children: tiles)),
            const SizedBox(height: 28),
          ],
        if (givers.isNotEmpty) GeoNote('Given by $givers', icon: Icons.verified_user_outlined),
        if (!_names)
          const GeoNote('Numbers and charts only. Voter names are seen by the branch and local committees.',
              icon: Icons.bar_chart_rounded)
        else if (_access.secretary && !GeoRepository.instance.canUpdateVoters)
          const GeoNote(
              'You can see the voters. Only the branch secretary, the branch\'s voter admin and the booth secretary update them.',
              icon: Icons.visibility_outlined),
        const GeoNote('Keep what you see private. Every voter list opened is recorded.',
            icon: Icons.lock_outline_rounded),
          ]),
        ),
      ],
    );
  }
}

/// What a committee with others under it looks at.
enum _View {
  overview('Overview'),
  committees('Committees'),
  places('Places');

  const _View(this.label);
  final String label;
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
    final left = t.total - t.updated;
    return PaperCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
      child: Row(
        children: [
          if (t.total > 0)
            VoterRing(
              value: t.updated / t.total,
              label: '${voterPct(t.updated, t.total)}%',
              caption: tr('visited'),
              size: 60,
            )
          else
            const ModuleBadge(icon: Icons.holiday_village_rounded, color: Pal.voters, size: 60),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(area.name,
                    maxLines: 2, overflow: TextOverflow.ellipsis, style: Pal.serif(size: 18, height: 1.2)),
                const SizedBox(height: 3),
                Text(
                  t.total == 0
                      ? 'No voter list added yet'
                      : '${voterNum(t.total)} voters · ${t.booths == 1 ? '1 booth' : '${t.booths} booths'}',
                  style: const TextStyle(color: Pal.muted, fontSize: 12.5),
                ),
                if (t.total > 0)
                  Text(
                    left == 0 ? 'Everyone is visited' : '${voterNum(left)} still to visit',
                    style: TextStyle(
                      color: left == 0 ? OrgColors.success : Pal.red,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                CheckPills(parts: {for (final b in area.booths) b.partId}),
              ],
            ),
          ),
          const SizedBox(width: 8),
          const ChevronDot(),
        ],
      ),
    );
  }
}
