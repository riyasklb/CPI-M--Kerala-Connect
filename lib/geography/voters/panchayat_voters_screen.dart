import 'dart:async';

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../../app_features.dart';
import '../../access/access_hub_screen.dart' show AccessPlace;
import '../../home/party_style.dart';
import '../../l10n/l10n.dart';
import '../../organisation/org_ui.dart';
import '../../organisation/widgets/org_visuals.dart' show FadeSlideIn;
import '../geo_repository.dart';
import 'branch_data.dart';
import 'branch_links_screen.dart';
import 'roll_upload_screen.dart';
import 'roll_checks.dart' show CheckPills, VoterChecks;
import 'voter_dashboard_screen.dart';
import 'voter_data.dart';
import 'voter_list_screen.dart';
import 'voter_tools.dart';
import 'voter_widgets.dart';
import 'voters_ui.dart';

/// One panchayat's voters, for the person who looks after it.
///
/// Find a voter; the red card with the numbers and "Start visiting"; where
/// people stand; the booths (or the branches); ready-made lists; and a tile
/// for each other job.
///
/// Booth = Election Commission polling booth (Assembly roll, where the voter
/// lists come from). The same voters can be seen by party branch, once their
/// houses are linked to branches.
class PanchayatVotersScreen extends StatefulWidget {
  const PanchayatVotersScreen({super.key, required this.localBodyId, required this.name});

  /// Null: booths not yet placed in a panchayat.
  final String? localBodyId;
  final String name;

  @override
  State<PanchayatVotersScreen> createState() => _PanchayatVotersScreenState();
}

enum _View { booths, branches }

class _PanchayatVotersScreenState extends State<PanchayatVotersScreen> {
  List<BoothOverview>? _booths;
  List<BranchSlice> _slices = const [];
  bool _failed = false;
  _View _view = _View.booths;
  String _query = '';

  /// A long list starts with the first few booths.
  bool _allBooths = false;

  /// The place whose booths are open, in a city.
  String? _openPlace;
  static const _firstBooths = 6;

  /// The signed-in person can give access here (State office, or a
  /// coordinator whose area contains this panchayat).

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    unawaited(VoterChecks.instance.load());
    try {
      final id = widget.localBodyId;
      final r = await Future.wait([
        VoterOverviewData.booths(),
        if (id != null && AccessPlace.isReal(id)) BranchLinks.overview(id) else Future.value(const <BranchSlice>[]),
      ]);
      if (!mounted) return;
      setState(() {
        _booths = [
          for (final b in r[0] as List<BoothOverview>)
            if (b.localBodyId == widget.localBodyId) b,
        ]..sort((a, b) {
            // The booth that needs help first: lowest share visited.
            final ra = a.total == 0 ? 2.0 : a.updated / a.total;
            final rb = b.total == 0 ? 2.0 : b.updated / b.total;
            final c = ra.compareTo(rb);
            return c != 0 ? c : a.partNumber.compareTo(b.partNumber);
          });
        _slices = r[1] as List<BranchSlice>;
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

  /// The whole panchayat's list (one booth when not in a panchayat).
  VoterScope? get _allScope {
    final id = widget.localBodyId;
    if (id != null) return VoterScope.localBody(id);
    final b = _booths;
    return b != null && b.length == 1 ? VoterScope.booth(b.first.partId) : null;
  }

  void _openAll({VoterFilter filter = const VoterFilter(), String? title}) {
    final scope = _allScope;
    if (scope == null) return;
    _push(VoterListScreen(scope: scope, filter: filter, title: title ?? '${widget.name} voters'));
  }

  /// A booth opens its booth page; a branch its dashboard. The lists are
  /// behind them, for those who see names.
  void _openBooth(BoothOverview b) =>
      _push(VoterDashboardScreen(scope: VoterScope.booth(b.partId), title: '${tr('Booth')} ${b.partNumber}'));

  void _openBranch(BranchTotals b) {
    if (b.branchId != null) {
      _push(VoterDashboardScreen(scope: VoterScope.branch(null, b.branchId!), title: b.branchName ?? tr('Branch')));
    } else if (GeoRepository.instance.seesVoterNames) {
      _push(VoterListScreen(
        scope: VoterScope.branch(widget.localBodyId!, VoterScope.noBranch),
        title: 'No branch yet',
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final booths = _booths;
    final t = OverviewTotals(booths ?? const []);
    var step = 0;
    Widget reveal(Widget child) => FadeSlideIn(index: step++, child: child);
    final id = widget.localBodyId;
    final repo = GeoRepository.instance;
    final names = repo.seesVoterNames;
    final lb = repo.localBody(id);
    final electoral = repo.isElectoralAdmin && _slices.isNotEmpty;
    final canLink = id != null && _slices.any((s) => s.canLink);
    final linked = _slices.fold(0, (a, s) => s.branchId == null ? a : a + s.voters);
    final acs = id == null
        ? (booths ?? const <BoothOverview>[]).map((b) => '${b.acNumber} ${b.acName}').toSet().join(', ')
        : repo.constituenciesOf(id).map((a) => '${a.number} ${a.name}').join(', ');
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: Pal.page,
        appBar: AppBar(
          backgroundColor: Pal.page,
          surfaceTintColor: Colors.transparent,
          title: Text(widget.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: Pal.serif(size: 21)),
        ),
        body: RefreshIndicator(
          color: Pal.red,
          onRefresh: _load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(16, 4, 16, 40 + MediaQuery.paddingOf(context).bottom),
            children: booths == null
                ? [
                    if (_failed)
                      PaperCard(
                        onTap: _load,
                        child: const EmptyHint(
                            icon: Icons.cloud_off_rounded, message: 'Could not load voters. Tap to try again.'),
                      )
                    else
                      const SkeletonList(),
                  ]
                : booths.isEmpty
                    ? [reveal(_NoListsYet(onAdd: AppFeatures.rollUpload ? () => _push(const RollUploadScreen()) : null))]
                    : [
                        if (_allScope != null && names) ...[
                          reveal(VotersSearch(hint: 'Name, house, voter ID or phone', onTap: _openAll)),
                          const SizedBox(height: 14),
                        ],
                        reveal(VotersHero(
                          eyebrow: lb?.bodyType ?? 'Booths not yet in a panchayat',
                          name: acs.isEmpty
                              ? widget.name
                              : acs.contains(', ')
                                  ? '${acs.split(', ').length} constituencies'
                                  : '$acs constituency',
                          stats: [
                            (voterNum(t.total), 'Voters'),
                            (voterNum(t.households), 'Families'),
                            ('${t.booths}', t.booths == 1 ? 'Booth' : 'Booths'),
                          ],
                          // An electoral admin's work is linking houses, not visits.
                          visited: electoral ? linked : t.updated,
                          total: t.total,
                          progress: electoral ? '${voterNum(linked)} of ${voterNum(t.total)} voters have a branch' : null,
                          button: electoral && canLink
                              ? 'Link houses to branches'
                              : _allScope == null || t.updated >= t.total || !repo.canUpdateVoters || !names
                                  ? null
                                  : 'Start visiting',
                          onButton: electoral && canLink
                              ? () => _push(BranchLinksScreen(localBodyId: id, name: widget.name))
                              : () => _openAll(
                                    filter: const VoterFilter(updated: false),
                                    title: 'Not visited · ${widget.name}',
                                  ),
                        )),
                        const SizedBox(height: 14),
                        reveal(StandCard(t: t)),
                        const SizedBox(height: 24),
                        if (_slices.isEmpty) ...[
                          reveal(const StarTitle('Booths')),
                          const SizedBox(height: 12),
                        ] else ...[
                          VotersSwitch(
                            labels: const [
                              (Icons.how_to_vote_rounded, 'By booth'),
                              (Icons.account_tree_rounded, 'By branch'),
                            ],
                            selected: _view.index,
                            onChanged: (i) => setState(() {
                              _view = _View.values[i];
                              _query = '';
                            }),
                          ),
                          const SizedBox(height: 12),
                        ],
                        if (_view == _View.branches && _slices.isNotEmpty)
                          ..._branchList(reveal)
                        else
                          ..._boothList(booths, reveal),
                        if (_allScope != null && names && _WorkList.all.any((w) => w.count(t) > 0)) ...[
                          const SizedBox(height: 14),
                          reveal(const StarTitle('Lists')),
                          const SizedBox(height: 12),
                          reveal(_WorkLists(
                            t: t,
                            onOpen: (w) => _openAll(filter: w.filter, title: '${tr(w.title)} · ${widget.name}'),
                          )),
                        ],
                        const SizedBox(height: 24),
                        if ((id != null && names) || (canLink && !electoral) || AppFeatures.rollUpload) ...[
                        reveal(const StarTitle('More')),
                        const SizedBox(height: 12),
                        reveal(TileGrid(children: [
                          if (id != null && names)
                            CheckRollTile(
                              parts: {for (final b in booths) b.partId},
                              onTap: () => _push(CheckRollScreen(
                                localBodyId: id,
                                parts: {for (final b in booths) b.partId},
                                name: widget.name,
                              )),
                            ),
                          if (canLink && !electoral)
                            ModuleTile(
                              icon: Icons.link_rounded,
                              title: 'Link houses',
                              subtitle: 'Which house is in which branch',
                              onTap: () => _push(BranchLinksScreen(localBodyId: id, name: widget.name)),
                            ),
                          if (AppFeatures.rollUpload)
                            ModuleTile(
                              icon: Icons.upload_file_rounded,
                              title: 'Add voters',
                              subtitle: 'Upload roll PDFs',
                              onTap: () => _push(const RollUploadScreen()),
                            ),
                        ])),
                        ],
                      ],
          ),
        ),
      ),
    );
  }

  Widget _search(String hint) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
          onChanged: (v) => setState(() => _query = v),
          autocorrect: false,
          enableSuggestions: false,
          decoration: orgInput(hint, icon: Icons.search_rounded),
        ),
      );

  List<Widget> _boothList(List<BoothOverview> booths, Widget Function(Widget) reveal) {
    final q = _query.trim().toLowerCase();
    final shown = booths
        .where((b) => q.isEmpty || '${b.partNumber}' == q || (b.stationName ?? '').toLowerCase().contains(q))
        .toList();
    if (q.isEmpty && groupByPlace(booths)) return _placeList(booths, reveal);
    final long = booths.length > 8;
    final cut = long && q.isEmpty && !_allBooths;
    return [
      if (long) _search('Find a booth by number or school'),
      if (booths.length > 1 && q.isEmpty)
        const Padding(
          padding: EdgeInsets.only(left: 4, bottom: 8),
          child: Text('Lowest visited first', style: TextStyle(color: Pal.muted, fontSize: 12.5)),
        ),
      if (shown.isEmpty)
        const EmptyHint(icon: Icons.search_off_rounded, message: 'No booths match.')
      else
        for (final b in cut ? shown.take(_firstBooths) : shown)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: reveal(_BoothCard(booth: b, onTap: () => _openBooth(b))),
          ),
      if (cut)
        OutlinedButton(
          onPressed: () => setState(() => _allBooths = true),
          style: orgOutlinedButton,
          child: Text('Show all ${booths.length} booths'),
        ),
    ];
  }

  /// A corporation or town: its places, each opening to its booths.
  List<Widget> _placeList(List<BoothOverview> booths, Widget Function(Widget) reveal) {
    final by = <String, List<BoothOverview>>{};
    for (final b in booths) {
      by.putIfAbsent(b.place?.id ?? '-', () => []).add(b);
    }
    final places = by.entries.toList()
      ..sort((a, b) => a.key == '-'
          ? 1
          : b.key == '-'
              ? -1
              : a.value.first.place!.name.compareTo(b.value.first.place!.name));
    return [
      _search('Find a booth by number or school'),
      Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 8),
        child: Text('${places.length} places. Tap one to see its booths.',
            style: const TextStyle(color: Pal.muted, fontSize: 12.5)),
      ),
      for (final p in places) ...[
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: reveal(_PlaceCard(
            name: p.value.first.place?.name ?? tr('Other booths'),
            booths: p.value,
            open: _openPlace == p.key,
            onTap: () => setState(() => _openPlace = _openPlace == p.key ? null : p.key),
          )),
        ),
        if (_openPlace == p.key)
          for (final b in [...p.value]..sort((a, b) => a.partNumber.compareTo(b.partNumber)))
            Padding(
              padding: const EdgeInsets.only(left: 14, bottom: 10),
              child: _BoothCard(booth: b, onTap: () => _openBooth(b)),
            ),
      ],
    ];
  }

  List<Widget> _branchList(Widget Function(Widget) reveal) {
    final branches = BranchTotals.of(_slices);
    final linked = branches.where((b) => b.branchId != null).toList();
    final canLink = _slices.any((s) => s.canLink);
    return [
      if (canLink && linked.isEmpty) ...[
        reveal(LinkHousesCard(
          started: false,
          onTap: () => _push(BranchLinksScreen(localBodyId: widget.localBodyId!, name: widget.name)),
        )),
        const SizedBox(height: 10),
      ],
      if (linked.isEmpty && !canLink)
        const EmptyHint(icon: Icons.account_tree_outlined, message: 'Houses here are not linked to party branches yet.')
      else if (linked.isNotEmpty)
        for (final b in branches)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: reveal(BranchVotersCard(branch: b, onTap: () => _openBranch(b))),
          ),
    ];
  }
}

// ------------------------------------------------------------------ cards

/// A ring that fills to [value], with a big label inside.
class VoterRing extends StatelessWidget {
  const VoterRing({super.key, required this.value, required this.label, this.caption, this.size = 84});

  final double value;
  final String label;
  final String? caption;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colour = value >= 0.5 ? OrgColors.success : value >= 0.2 ? OrgColors.warning : OrgColors.brandRed;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        fit: StackFit.expand,
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: value),
            duration: const Duration(milliseconds: 900),
            curve: Curves.easeOutCubic,
            builder: (context, v, _) => CircularProgressIndicator(
              value: v,
              strokeWidth: size / 10.5,
              strokeCap: StrokeCap.round,
              backgroundColor: OrgColors.line,
              color: colour,
            ),
          ),
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(label,
                    style: TextStyle(color: colour, fontSize: size / 4.4, fontWeight: FontWeight.w700, height: 1)),
                if (caption != null)
                  Text(caption!, style: TextStyle(color: OrgColors.muted, fontSize: size / 8)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A list of voters to work on, with its count.
class _WorkList {
  const _WorkList(this.icon, this.title, this.color, this.filter, this.count);

  final IconData icon;
  final String title;
  final Color color;
  final VoterFilter filter;
  final int Function(OverviewTotals) count;

  static final all = <_WorkList>[
    _WorkList(Icons.help_outline_rounded, 'Undecided', VoterLeaning.undecided.color,
        const VoterFilter(leaning: 'undecided'), (t) => t.leanings[VoterLeaning.undecided] ?? 0),
    _WorkList(VoterNeed.followUp.icon, 'Visit again', OrgColors.brandRed, const VoterFilter(need: 'follow_up'),
        (t) => t.needs[VoterNeed.followUp] ?? 0),
    _WorkList(VoterNeed.transport.icon, 'Transport', OrgColors.info, const VoterFilter(need: 'transport'),
        (t) => t.needs[VoterNeed.transport] ?? 0),
    _WorkList(VoterNeed.homeVote.icon, 'Home voting', OrgColors.info, const VoterFilter(need: 'home_vote'),
        (t) => t.needs[VoterNeed.homeVote] ?? 0),
    _WorkList(Icons.flight_takeoff_rounded, 'Abroad', OrgColors.warning, const VoterFilter(status: 'abroad'),
        (t) => t.statuses[VoterStatus.abroad] ?? 0),
    _WorkList(Icons.person_add_alt_rounded, 'Age 18–21', const Color(0xFF6A4BB5),
        const VoterFilter(ageMax: 21), (t) => t.firstTime),
  ];
}

class _WorkLists extends StatelessWidget {
  const _WorkLists({required this.t, required this.onOpen});

  final OverviewTotals t;
  final ValueChanged<_WorkList> onOpen;

  @override
  Widget build(BuildContext context) {
    final lists = [
      for (final w in _WorkList.all)
        if (w.count(t) > 0) w,
    ];
    return LayoutBuilder(
      builder: (context, c) {
        final width = (c.maxWidth - 10) / 2;
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final w in lists)
              SizedBox(
                width: width,
                child: Material(
                  color: OrgColors.cardTop,
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => onOpen(w),
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: OrgColors.line),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: w.color.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(11),
                            ),
                            child: Icon(w.icon, color: w.color, size: 19),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(voterNum(w.count(t)),
                                    style: TextStyle(
                                        color: w.color, fontSize: 17, fontWeight: FontWeight.w700, height: 1.1)),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(w.title,
                                      maxLines: 1,
                                      style: const TextStyle(
                                          color: OrgColors.text, fontSize: 12, fontWeight: FontWeight.w600)),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// One place of a city, with the numbers of all its booths.
class _PlaceCard extends StatelessWidget {
  const _PlaceCard({required this.name, required this.booths, required this.open, required this.onTap});

  final String name;
  final List<BoothOverview> booths;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = OverviewTotals(booths);
    return OrgCard(
      onTap: onTap,
      borderColor: open ? OrgColors.brandRed.withValues(alpha: 0.35) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.place_rounded, color: OrgColors.brandRed, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name,
                        style: const TextStyle(color: OrgColors.text, fontSize: 15, fontWeight: FontWeight.w600)),
                    Text('${t.booths == 1 ? '1 booth' : '${t.booths} booths'} · ${boothNumbers(booths)}',
                        style: const TextStyle(color: OrgColors.muted, fontSize: 12)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text('${voterNum(t.total)} voters',
                  style: const TextStyle(color: OrgColors.brandRed, fontSize: 13, fontWeight: FontWeight.w700)),
              Icon(open ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: OrgColors.muted),
            ],
          ),
          const SizedBox(height: 10),
          UpdateProgress(done: t.updated, total: t.total, compact: true),
        ],
      ),
    );
  }
}

class _BoothCard extends StatelessWidget {
  const _BoothCard({required this.booth, required this.onTap});

  final BoothOverview booth;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final b = booth;
    final value = b.total == 0 ? 0.0 : b.updated / b.total;
    final against = (b.leanings[VoterLeaning.leaningAway] ?? 0) + (b.leanings[VoterLeaning.opposed] ?? 0);
    return OrgCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(14, 14, 10, 14),
      child: Row(
        children: [
          Column(
            children: [
              Container(
                width: 50,
                height: 50,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  gradient: OrgColors.header,
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: [
                    BoxShadow(
                      color: OrgColors.brandRed.withValues(alpha: 0.25),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Text('${b.partNumber}',
                    style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w700)),
              ),
              const SizedBox(height: 4),
              const Text('BOOTH',
                  style: TextStyle(
                      color: OrgColors.muted, fontSize: 9.5, fontWeight: FontWeight.w600, letterSpacing: 1)),
            ],
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(b.stationName ?? 'Booth ${b.partNumber}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w600, height: 1.3)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  children: [
                    MetaText(icon: Icons.groups_outlined, text: '${voterNum(b.total)} voters'),
                    MetaText(icon: Icons.home_outlined, text: '${voterNum(b.households)} families'),
                    if (b.withUs > 0 || against > 0)
                      MetaText(
                        icon: Icons.favorite_rounded,
                        text: '${voterNum(b.withUs)} with us',
                        color: VoterLeaning.supporter.color,
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: value,
                          minHeight: 6,
                          backgroundColor: OrgColors.line,
                          color: OrgColors.success,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text('${voterPct(b.updated, b.total)}% visited',
                        style: const TextStyle(color: OrgColors.muted, fontSize: 11.5, fontWeight: FontWeight.w600)),
                  ],
                ),
                CheckPills(parts: {b.partId}),
              ],
            ),
          ),
          const SizedBox(width: 4),
          const Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
        ],
      ),
    );
  }
}

/// Opens the page that links houses to branches.
class LinkHousesCard extends StatelessWidget {
  const LinkHousesCard({super.key, required this.started, required this.onTap});

  /// Some houses are linked already.
  final bool started;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => OrgCard(
        onTap: onTap,
        borderColor: OrgColors.brandRed.withValues(alpha: 0.35),
        child: Row(
          children: [
            const Icon(Icons.add_link_rounded, color: OrgColors.brandRed),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Houses to branches',
                      style: TextStyle(color: OrgColors.text, fontSize: 15, fontWeight: FontWeight.w600)),
                  Text(
                      started
                          ? 'See or change which houses each branch looks after'
                          : 'Choose which branch looks after each booth\'s houses',
                      style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
          ],
        ),
      );
}

/// One branch's voters in this panchayat (or the ones with no branch yet).
class BranchVotersCard extends StatelessWidget {
  const BranchVotersCard({super.key, required this.branch, required this.onTap});

  final BranchTotals branch;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final b = branch;
    final none = b.branchId == null;
    final color = none ? OrgColors.warning : OrgColors.brandRed;
    return OrgCard(
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(shape: BoxShape.circle, color: color.withValues(alpha: 0.08)),
            child: Icon(none ? Icons.link_off_rounded : Icons.account_tree_rounded, color: color, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(b.branchName ?? 'No branch yet',
                    style: const TextStyle(color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  children: [
                    MetaText(icon: Icons.groups_outlined, text: '${voterNum(b.voters)} voters'),
                    MetaText(icon: Icons.home_outlined, text: '${voterNum(b.families)} families'),
                    if (b.withUs > 0)
                      MetaText(
                        icon: Icons.favorite_rounded,
                        text: '${voterNum(b.withUs)} with us',
                        color: VoterLeaning.supporter.color,
                      ),
                    MetaText(icon: Icons.how_to_vote_outlined, text: 'Booth ${b.booths.join(', ')}'),
                  ],
                ),
                const SizedBox(height: 8),
                UpdateProgress(done: b.updated, total: b.voters, compact: true),
                if (b.branchId != null)
                  CheckPills(parts: {for (final s in b.slices) s.partId}, branchId: b.branchId),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
        ],
      ),
    );
  }
}

/// Nothing loaded here yet: one clear next step.
class _NoListsYet extends StatelessWidget {
  const _NoListsYet({required this.onAdd});

  /// Null while lists are not loaded from the app.
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) {
    return OrgCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(shape: BoxShape.circle, color: OrgColors.brandRed.withValues(alpha: 0.08)),
            child: Icon(onAdd == null ? Icons.how_to_vote_outlined : Icons.upload_file_rounded,
                color: OrgColors.brandRed, size: 30),
          ),
          const SizedBox(height: 12),
          const Text('No voter lists here yet',
              style: TextStyle(fontFamily: Pal.serifFont, fontFamilyFallback: Pal.serifFallback, letterSpacing: -0.3, color: OrgColors.text, fontSize: 17, fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text(
            onAdd == null
                ? 'They will show here once the lists are added.'
                : 'Upload the roll PDFs for this panchayat\'s booths. Voters load automatically.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: OrgColors.muted, fontSize: 13, height: 1.4),
          ),
          if (onAdd != null) ...[
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: onAdd,
              style: orgFilledButton,
              icon: const Icon(Icons.upload_file_rounded),
              label: const Text('Add voters'),
            ),
          ],
        ],
      ),
    );
  }
}
