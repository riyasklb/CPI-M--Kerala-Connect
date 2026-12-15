import 'dart:async';

import 'package:cpim_digital_connect/geography/geo_ui.dart';
import 'package:flutter/material.dart' hide Text;

import '../../app_features.dart';
import '../../l10n/l10n.dart';
import '../../organisation/org_ui.dart';
import '../../organisation/widgets/org_visuals.dart' show FadeSlideIn;
import '../../organisation/widgets/page_header.dart';
import '../geo_repository.dart';
import '../screens/geography_home_screen.dart';
import 'sample_overview.dart';
import 'roll_checks.dart';
import 'voter_data.dart';
import 'voter_field_map.dart';
import 'voter_overview_screen.dart';
import 'voter_widgets.dart';

/// The Voters tab for the State Committee: Kerala first, in plain
/// sentences, then districts and the constituencies to watch. No booths or
/// single voters here; every row opens the overview one level down, where
/// the secretary can keep going to a booth if needed.
class StateVotersView extends StatefulWidget {
  const StateVotersView({super.key});

  @override
  State<StateVotersView> createState() => _StateVotersViewState();
}

/// One district or constituency with its totals.
class _Agg {
  _Agg({required this.key, required this.name, required this.sub, required this.booths})
      : t = OverviewTotals(booths);

  final String key;
  final String name;
  final String sub;
  final List<BoothOverview> booths;
  final OverviewTotals t;

  int get against => (t.leanings[VoterLeaning.leaningAway] ?? 0) + (t.leanings[VoterLeaning.opposed] ?? 0);
  int get undecided => t.leanings[VoterLeaning.undecided] ?? 0;
  double get updatedRate => t.total == 0 ? 0 : t.updated / t.total;
  double? get withUsRate => t.assessed == 0 ? null : t.withUs / t.assessed;

  /// Points ahead (+) or behind (-) among marked voters.
  int? get margin => t.assessed == 0 ? null : ((t.withUs - against) * 100 / t.assessed).round();

  BoothOverview get first => booths.first;
}

enum _DistrictSort {
  fieldWork('Field work'),
  withUs('With us'),
  voters('Voters');

  const _DistrictSort(this.label);
  final String label;
}

enum _Watch {
  close('Close fights'),
  behind('Behind'),
  slow('Slow field work');

  const _Watch(this.label);
  final String label;
}

class _StateVotersViewState extends State<StateVotersView> {
  List<BoothOverview>? _booths;
  List<WorkerBooth> _workers = const [];
  bool _failed = false;
  List<_Agg> _districts = const [];
  List<_Agg> _acs = const [];
  _DistrictSort _dSort = _DistrictSort.fieldWork;
  _Watch _watch = _Watch.close;

  int get _waiting {
    final geo = GeoRepository.instance;
    return 0; // Verification is switched off for now.
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    unawaited(VoterChecks.instance.load());
    try {
      final r = await Future.wait([
        VoterOverviewData.booths(),
        VoterOverviewData.wards(),
        VoterOverviewData.workers(),
      ]);
      if (!mounted) return;
      final real = r[0] as List<BoothOverview>;
      final wards = r[1] as List<WardOverview>;
      final realWorkers = r[2] as List<WorkerBooth>;
      final demo = AppFeatures.voterOverviewSample ? SampleOverview.build(real: real, realWards: wards) : null;
      final booths = demo?.booths ?? real;
      setState(() {
        _booths = booths;
        _workers = [...?demo?.workers, ...realWorkers];
        _districts = _group(booths, district: true);
        _acs = _group(booths, district: false);
        _failed = false;
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  List<_Agg> _group(List<BoothOverview> booths, {required bool district}) {
    final g = <String, List<BoothOverview>>{};
    for (final b in booths) {
      g.putIfAbsent(district ? (b.districtId ?? '-') : b.acId, () => []).add(b);
    }
    return [
      for (final e in g.entries)
        _Agg(
          key: e.key,
          name: district ? (e.value.first.districtName ?? tr('District not set')) : '${e.value.first.acNumber} ${e.value.first.acName}',
          sub: district
              ? '${e.value.map((b) => b.acId).toSet().length} ${tr('constituencies')}'
              : (e.value.first.districtName ?? ''),
          booths: e.value,
        ),
    ];
  }

  Future<void> _push(Widget page) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
  }

  void _openDistrict(_Agg d) => _push(VoterOverviewScreen(startDistrict: fieldMapKey(d.first.districtName)));

  void _openAc(_Agg a) => _push(VoterOverviewScreen(startAc: a.key));

  Future<void> _goTo() async {
    final picked = await showOrgSheet<_Agg>(context, _GoToSheet(districts: _districts, acs: _acs));
    if (picked == null || !mounted) return;
    if (_districts.contains(picked)) {
      _openDistrict(picked);
    } else {
      _openAc(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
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
            subtitle: 'Kerala · State overview',
            icon: Icons.how_to_vote_rounded,
            bottom: _StateHeader(t: booths == null ? null : t, constituencies: _acs.length, onGo: _goTo),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
            child: booths == null
                ? (_failed
                    ? OrgCard(
                        onTap: _load,
                        child: const EmptyHint(
                          icon: Icons.cloud_off_rounded,
                          message: 'Could not load voters. Tap to try again.',
                        ),
                      )
                    : const Padding(
                        padding: EdgeInsets.symmetric(vertical: 40),
                        child: SkeletonList(),
                      ))
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      reveal(const OrgSectionTitle('At a glance')),
                      const SizedBox(height: 10),
                      reveal(_Insights(t: t, districts: _districts, acs: _acs, onDistrict: _openDistrict)),
                      const SizedBox(height: 22),
                      reveal(const OrgSectionTitle('Check the roll')),
                      const SizedBox(height: 10),
                      reveal(RollChecks(localBodyId: null, name: tr('Kerala'), onOpen: _push)),
                      const SizedBox(height: 22),
                      reveal(VoterFieldMap(
                        districts: {for (final d in _districts) fieldMapKey(d.first.districtName): d.t},
                        names: {for (final d in _districts) fieldMapKey(d.first.districtName): d.name},
                        onOpen: (key) => _push(VoterOverviewScreen(startDistrict: key)),
                      )),
                      const SizedBox(height: 24),
                      reveal(const OrgSectionTitle('Districts')),
                      const SizedBox(height: 8),
                      reveal(_Chips<_DistrictSort>(
                        values: _DistrictSort.values,
                        selected: _dSort,
                        label: (s) => s.label,
                        onSelect: (s) => setState(() => _dSort = s),
                      )),
                      const SizedBox(height: 10),
                      reveal(_DistrictList(
                        districts: _sortedDistricts(),
                        sort: _dSort,
                        onTap: _openDistrict,
                      )),
                      const SizedBox(height: 24),
                      reveal(const OrgSectionTitle('Constituencies to watch')),
                      const SizedBox(height: 8),
                      reveal(_Chips<_Watch>(
                        values: _Watch.values,
                        selected: _watch,
                        label: (s) => s.label,
                        onSelect: (s) => setState(() => _watch = s),
                      )),
                      const SizedBox(height: 10),
                      reveal(_WatchList(acs: _watched(), watch: _watch, onTap: _openAc)),
                      const SizedBox(height: 24),
                      reveal(const OrgSectionTitle('Polling-day needs')),
                      const SizedBox(height: 10),
                      reveal(_Needs(t: t, onTap: () => _push(const VoterOverviewScreen()))),
                      const SizedBox(height: 24),
                      reveal(const OrgSectionTitle('Field teams this week')),
                      const SizedBox(height: 10),
                      reveal(_Teams(districts: _districts, workers: _workers, onTap: _openDistrict)),
                      const SizedBox(height: 22),
                      reveal(FilledButton.icon(
                        onPressed: () => _push(const VoterOverviewScreen()),
                        icon: const Icon(Icons.travel_explore_rounded),
                        label: const Text('Explore: district › constituency › booth'),
                        style: orgFilledButton,
                      )),
                      if (_waiting > 0) ...[
                        const SizedBox(height: 10),
                        OrgCard(
                          onTap: () => _push(const GeographyHomeScreen(asPage: true)),
                          child: Row(
                            children: [
                              const Icon(Icons.map_rounded, color: OrgColors.warning),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text('Booths & wards: $_waiting waiting for your check',
                                    style: const TextStyle(
                                        color: OrgColors.text, fontSize: 13.5, fontWeight: FontWeight.w700)),
                              ),
                              const Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      const GeoNote(
                        'Leaning is only what workers saw or heard in person, never guessed from a name or '
                        'community. Percentages of "with us" are of the voters marked so far.',
                        icon: Icons.lock_outline_rounded,
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  List<_Agg> _sortedDistricts() {
    final l = [..._districts];
    switch (_dSort) {
      case _DistrictSort.fieldWork:
        l.sort((a, b) => a.updatedRate.compareTo(b.updatedRate));
      case _DistrictSort.withUs:
        l.sort((a, b) => (a.withUsRate ?? 0).compareTo(b.withUsRate ?? 0));
      case _DistrictSort.voters:
        l.sort((a, b) => b.t.total.compareTo(a.t.total));
    }
    return l;
  }

  List<_Agg> _watched() {
    final marked = _acs.where((a) => a.margin != null).toList();
    switch (_watch) {
      case _Watch.close:
        marked.sort((a, b) => a.margin!.abs().compareTo(b.margin!.abs()));
        return marked.take(6).toList();
      case _Watch.behind:
        final l = marked.where((a) => a.margin! < 0).toList()..sort((a, b) => a.margin!.compareTo(b.margin!));
        return l.take(6).toList();
      case _Watch.slow:
        final l = [..._acs]..sort((a, b) => a.updatedRate.compareTo(b.updatedRate));
        return l.take(6).toList();
    }
  }
}

/// Header numbers and "Go to".
class _StateHeader extends StatelessWidget {
  const _StateHeader({required this.t, required this.constituencies, required this.onGo});

  final OverviewTotals? t;
  final int constituencies;
  final VoidCallback onGo;

  @override
  Widget build(BuildContext context) {
    final t = this.t;
    Widget stat(String value, String label) => Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(value,
                    style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
              ),
              Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 11.5)),
            ],
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            stat(t == null ? '–' : voterCompact(t.total), 'Voters'),
            stat(t == null ? '–' : '$constituencies', 'Constituencies'),
            stat(t == null ? '–' : '${voterPct(t.updated, t.total)}%', 'Updated'),
            stat(t == null ? '–' : '${voterPct(t.withUs, t.assessed)}%', 'With us'),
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
            onTap: onGo,
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  Icon(Icons.place_rounded, color: OrgColors.brandRed),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text('Go to a district or constituency',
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

/// Plain sentences: what the State secretary should know today.
class _Insights extends StatelessWidget {
  const _Insights({required this.t, required this.districts, required this.acs, required this.onDistrict});

  final OverviewTotals t;
  final List<_Agg> districts;
  final List<_Agg> acs;
  final ValueChanged<_Agg> onDistrict;

  @override
  Widget build(BuildContext context) {
    final against = (t.leanings[VoterLeaning.leaningAway] ?? 0) + (t.leanings[VoterLeaning.opposed] ?? 0);
    final lead = t.withUs - against;
    final undecided = t.leanings[VoterLeaning.undecided] ?? 0;
    final marked = districts.where((d) => d.withUsRate != null).toList();
    final strongest = marked.isEmpty ? null : (marked..sort((a, b) => b.withUsRate!.compareTo(a.withUsRate!))).first;
    final weakest = marked.isEmpty ? null : marked.last;
    final slowest = districts.isEmpty
        ? null
        : ([...districts]..sort((a, b) => a.updatedRate.compareTo(b.updatedRate))).first;
    final close = acs.where((a) => a.margin != null && a.margin!.abs() <= 5).length;
    final behind = acs.where((a) => a.margin != null && a.margin! < 0).length;

    final rows = <(IconData, Color, String, String, _Agg?)>[
      (
        Icons.directions_walk_rounded,
        t.updated * 2 >= t.total ? OrgColors.success : OrgColors.warning,
        '${voterPct(t.updated, t.total)}% of voters reached',
        '${voterCompact(t.total - t.updated)} not visited yet',
        null,
      ),
      if (t.assessed > 0)
        (
          lead >= 0 ? Icons.trending_up_rounded : Icons.trending_down_rounded,
          lead >= 0 ? OrgColors.success : OrgColors.brandRed,
          lead >= 0
              ? 'Ahead by ${voterCompact(lead)} among marked voters'
              : 'Behind by ${voterCompact(-lead)} among marked voters',
          '${voterPct(t.withUs, t.assessed)}% with us · ${voterPct(undecided, t.assessed)}% undecided · '
              '${voterPct(against, t.assessed)}% against',
          null,
        ),
      if (undecided > 0)
        (
          Icons.help_outline_rounded,
          VoterLeaning.undecided.color,
          '${voterCompact(undecided)} undecided voters',
          'The biggest group still to win over',
          null,
        ),
      if (strongest != null && weakest != null && strongest != weakest) ...[
        (
          Icons.emoji_events_outlined,
          OrgColors.success,
          'Strongest: ${strongest.name}',
          '${(strongest.withUsRate! * 100).round()}% with us',
          strongest,
        ),
        (
          Icons.warning_amber_rounded,
          OrgColors.brandRed,
          'Weakest: ${weakest.name}',
          '${(weakest.withUsRate! * 100).round()}% with us',
          weakest,
        ),
      ],
      if (slowest != null)
        (
          Icons.hourglass_bottom_rounded,
          OrgColors.warning,
          'Slowest field work: ${slowest.name}',
          '${(slowest.updatedRate * 100).round()}% updated',
          slowest,
        ),
      if (acs.isNotEmpty)
        (
          Icons.balance_rounded,
          OrgColors.info,
          '$close close fights, $behind behind',
          'Constituencies within 5 points · see "Constituencies to watch"',
          null,
        ),
    ];
    return OrgCard(
      padding: const EdgeInsets.fromLTRB(14, 6, 8, 6),
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: OrgColors.line, indent: 50),
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: rows[i].$5 == null ? null : () => onDistrict(rows[i].$5!),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: rows[i].$2.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(rows[i].$1, size: 19, color: rows[i].$2),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(rows[i].$3,
                              style:
                                  const TextStyle(color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w700)),
                          Text(rows[i].$4, style: const TextStyle(color: OrgColors.muted, fontSize: 12)),
                        ],
                      ),
                    ),
                    if (rows[i].$5 != null) const Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Chips<T> extends StatelessWidget {
  const _Chips({required this.values, required this.selected, required this.label, required this.onSelect});

  final List<T> values;
  final T selected;
  final String Function(T) label;
  final ValueChanged<T> onSelect;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 38,
        child: ListView(
          scrollDirection: Axis.horizontal,
          children: [
            for (final v in values)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: SoftChip(label: label(v), selected: v == selected, onTap: () => onSelect(v)),
              ),
          ],
        ),
      );
}

/// Every district on one card: field work bar and "with us".
class _DistrictList extends StatelessWidget {
  const _DistrictList({required this.districts, required this.sort, required this.onTap});

  final List<_Agg> districts;
  final _DistrictSort sort;
  final ValueChanged<_Agg> onTap;

  @override
  Widget build(BuildContext context) {
    return OrgCard(
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            switch (sort) {
              _DistrictSort.fieldWork => 'Least field work first',
              _DistrictSort.withUs => 'Weakest first',
              _DistrictSort.voters => 'Most voters first',
            },
            style: const TextStyle(color: OrgColors.muted, fontSize: 12),
          ),
          for (final d in districts)
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => onTap(d),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 9),
                child: Row(
                  children: [
                    Expanded(
                      flex: 5,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(d.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style:
                                  const TextStyle(color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w700)),
                          Text('${voterCompact(d.t.total)} ${tr('voters')}',
                              style: const TextStyle(color: OrgColors.muted, fontSize: 11.5)),
                          CheckPills(parts: {for (final b in d.booths) b.partId}),
                        ],
                      ),
                    ),
                    Expanded(
                      flex: 5,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${(d.updatedRate * 100).round()}% updated',
                              style: const TextStyle(color: OrgColors.text, fontSize: 12, fontWeight: FontWeight.w600)),
                          const SizedBox(height: 4),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: d.updatedRate,
                              minHeight: 6,
                              backgroundColor: OrgColors.line,
                              color: d.updatedRate >= 0.5
                                  ? OrgColors.success
                                  : d.updatedRate >= 0.2
                                      ? OrgColors.warning
                                      : OrgColors.brandRed,
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(
                      width: 62,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(d.withUsRate == null ? '–' : '${(d.withUsRate! * 100).round()}%',
                              style: TextStyle(
                                  color: VoterLeaning.supporter.color, fontSize: 15, fontWeight: FontWeight.w900)),
                          const Text('with us', style: TextStyle(color: OrgColors.muted, fontSize: 10.5)),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right_rounded, color: OrgColors.muted, size: 20),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Close fights, where we are behind, or where field work is slowest.
class _WatchList extends StatelessWidget {
  const _WatchList({required this.acs, required this.watch, required this.onTap});

  final List<_Agg> acs;
  final _Watch watch;
  final ValueChanged<_Agg> onTap;

  @override
  Widget build(BuildContext context) {
    return OrgCard(
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            switch (watch) {
              _Watch.close => 'Smallest gap between with us and against, among marked voters',
              _Watch.behind => 'Where more marked voters are against than with us',
              _Watch.slow => 'Lowest share of voters updated',
            },
            style: const TextStyle(color: OrgColors.muted, fontSize: 12),
          ),
          if (acs.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text('None right now.', style: TextStyle(color: OrgColors.muted, fontSize: 13)),
            ),
          for (final a in acs)
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => onTap(a),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 9),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(a.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style:
                                  const TextStyle(color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w700)),
                          Text(
                            '${a.sub} · ${voterCompact(a.undecided)} ${tr('undecided')} · '
                            '${(a.updatedRate * 100).round()}% ${tr('updated')}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: OrgColors.muted, fontSize: 11.5),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    _MarginBadge(watch == _Watch.slow ? null : a.margin, slowRate: watch == _Watch.slow ? a.updatedRate : null),
                    const Icon(Icons.chevron_right_rounded, color: OrgColors.muted, size: 20),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _MarginBadge extends StatelessWidget {
  const _MarginBadge(this.margin, {this.slowRate});

  final int? margin;
  final double? slowRate;

  @override
  Widget build(BuildContext context) {
    final m = margin;
    final (text, color) = slowRate != null
        ? ('${(slowRate! * 100).round()}%', OrgColors.warning)
        : m == null
            ? ('–', OrgColors.muted)
            : m.abs() <= 5
                ? (m >= 0 ? '+$m' : '$m', OrgColors.warning)
                : m > 0
                    ? ('+$m', OrgColors.success)
                    : ('$m', OrgColors.brandRed);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
      child: Text(text, style: TextStyle(color: color, fontSize: 13, fontWeight: FontWeight.w900)),
    );
  }
}

/// Polling-day numbers for the whole state.
class _Needs extends StatelessWidget {
  const _Needs({required this.t, required this.onTap});

  final OverviewTotals t;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tiles = [
      (VoterNeed.transport.icon, voterCompact(t.needs[VoterNeed.transport] ?? 0), 'Need transport', OrgColors.info),
      (VoterNeed.homeVote.icon, voterCompact(t.needs[VoterNeed.homeVote] ?? 0), 'Home voting', OrgColors.info),
      (Icons.flight_takeoff_rounded, voterCompact(t.statuses[VoterStatus.abroad] ?? 0), 'Abroad', OrgColors.warning),
      (VoterNeed.followUp.icon, voterCompact(t.needs[VoterNeed.followUp] ?? 0), 'Visit again', OrgColors.brandRed),
    ];
    Widget tile((IconData, String, String, Color) x) => Expanded(
          child: OrgCard(
            onTap: onTap,
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
            child: Row(
              children: [
                Icon(x.$1, color: x.$4),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(x.$2, style: TextStyle(color: x.$4, fontSize: 18, fontWeight: FontWeight.w900)),
                      ),
                      Text(x.$3,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: OrgColors.muted, fontSize: 11.5)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
    return Column(
      children: [
        Row(children: [tile(tiles[0]), const SizedBox(width: 10), tile(tiles[1])]),
        const SizedBox(height: 10),
        Row(children: [tile(tiles[2]), const SizedBox(width: 10), tile(tiles[3])]),
      ],
    );
  }
}

/// House-visit updates this week, by district: who is working, who is quiet.
class _Teams extends StatelessWidget {
  const _Teams({required this.districts, required this.workers, required this.onTap});

  final List<_Agg> districts;
  final List<WorkerBooth> workers;
  final ValueChanged<_Agg> onTap;

  @override
  Widget build(BuildContext context) {
    final rows = [
      for (final d in districts)
        () {
          final ids = {for (final b in d.booths) b.partId};
          final w = VoterWorker.forBooths(workers, ids);
          return (d, w.fold(0, (a, x) => a + x.thisWeek), w.where((x) => x.thisWeek > 0).length);
        }(),
    ]..sort((a, b) => b.$2.compareTo(a.$2));
    if (rows.isEmpty || rows.every((r) => r.$2 == 0)) {
      return const EmptyHint(icon: Icons.groups_outlined, message: 'No house-visit updates this week yet.');
    }
    final top = rows.first.$2;
    return OrgCard(
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Updates this week · most active first',
              style: TextStyle(color: OrgColors.muted, fontSize: 12)),
          for (final (d, week, people) in rows)
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => onTap(d),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Row(
                  children: [
                    SizedBox(
                      width: 120,
                      child: Text(d.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: OrgColors.text, fontSize: 13.5, fontWeight: FontWeight.w700)),
                    ),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: top == 0 ? 0 : week / top,
                          minHeight: 8,
                          backgroundColor: OrgColors.line,
                          color: week == 0 ? OrgColors.line : OrgColors.brandRed,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 92,
                      child: Text(
                        week == 0 ? 'Quiet' : '${voterNum(week)} · $people ${tr(people == 1 ? 'worker' : 'workers')}',
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          color: week == 0 ? OrgColors.brandRed : OrgColors.muted,
                          fontSize: 11.5,
                          fontWeight: week == 0 ? FontWeight.w700 : FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Jump to a district or constituency by name.
class _GoToSheet extends StatefulWidget {
  const _GoToSheet({required this.districts, required this.acs});

  final List<_Agg> districts;
  final List<_Agg> acs;

  @override
  State<_GoToSheet> createState() => _GoToSheetState();
}

class _GoToSheetState extends State<_GoToSheet> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final q = _q.trim().toLowerCase();
    bool hit(_Agg a) => q.isEmpty || a.name.toLowerCase().contains(q) || a.sub.toLowerCase().contains(q);
    final ds = (widget.districts.where(hit).toList()..sort((a, b) => a.name.compareTo(b.name)));
    final acs = q.isEmpty
        ? const <_Agg>[]
        : (widget.acs.where(hit).toList()..sort((a, b) => a.first.acNumber.compareTo(b.first.acNumber)));
    Widget row(_Agg a, IconData icon) => ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(icon, color: OrgColors.brandRed),
          title: Text(a.name, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text('${a.sub} · ${voterCompact(a.t.total)} ${tr('voters')}'),
          onTap: () => Navigator.of(context).pop(a),
        );
    return OrgSheet(
      title: 'Go to',
      children: [
        TextField(
          autofocus: false,
          onChanged: (v) => setState(() => _q = v),
          decoration: orgInput('District or constituency name or number', icon: Icons.search_rounded),
        ),
        const SizedBox(height: 8),
        if (q.isEmpty)
          const Padding(
            padding: EdgeInsets.only(bottom: 4),
            child: Text('Districts · type to find a constituency',
                style: TextStyle(color: OrgColors.muted, fontSize: 12)),
          ),
        for (final d in ds) row(d, Icons.map_outlined),
        for (final a in acs) row(a, Icons.how_to_vote_outlined),
      ],
    );
  }
}
