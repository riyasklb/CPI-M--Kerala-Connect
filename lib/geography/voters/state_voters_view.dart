import 'dart:async';

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../../home/party_style.dart';
import '../../l10n/l10n.dart';
import '../../organisation/org_ui.dart';
import '../../organisation/widgets/org_visuals.dart' show FadeSlideIn;
import '../geo_ui.dart';
import 'committee_tree.dart';
import 'roll_checks.dart' show CheckPills, VoterChecks;
import 'voter_data.dart';
import 'voter_demo.dart';
import 'voter_demo_bar.dart';
import 'voter_field_map.dart';
import 'voter_groups.dart';
import 'voter_overview_screen.dart';
import 'voter_widgets.dart';
import 'voters_ui.dart';

/// The Voters tab for the State Committee, in the same order as everyone's:
/// go to a place, the red card with Kerala's numbers, then one of three: the
/// people (not on the list, died, new voters…), the places (map and districts)
/// or the committees (the tree). Every line opens one level down, to a booth.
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
  /// A share only where enough voters are marked for it to mean something.
  double? get withUsRate => t.assessed < 50 ? null : t.withUs / t.assessed;

  /// Points ahead (+) or behind (-) among marked voters.
  int? get margin => t.assessed < 50 ? null : ((t.withUs - against) * 100 / t.assessed).round();

  BoothOverview get first => booths.first;
}

/// One at a time, never one list under another.
enum _View {
  people(Icons.groups_rounded, 'People'),
  places(Icons.place_rounded, 'Places'),
  committees(Icons.account_tree_rounded, 'Committees');

  const _View(this.icon, this.label);
  final IconData icon;
  final String label;
}

enum _Watch {
  close('Close fights'),
  behind('Behind');

  const _Watch(this.label);
  final String label;
}

class _StateVotersViewState extends State<StateVotersView> {
  List<BoothOverview>? _booths;
  OverviewTotals _t = OverviewTotals(const []);
  bool _failed = false;

  /// Goes up with every load, so the committee tree loads again too.
  int _loads = 0;

  _View _view = _View.people;
  List<_Agg> _districts = const [];
  List<_Agg> _acs = const [];
  FieldMapMetric _metric = FieldMapMetric.updated;
  _Watch _watch = _Watch.close;

  @override
  void initState() {
    super.initState();
    VoterDemo.instance.addListener(_switched);
    _load();
  }

  @override
  void dispose() {
    VoterDemo.instance.removeListener(_switched);
    super.dispose();
  }

  /// Demo or real: nothing of the other stays on the page.
  void _switched() {
    setState(() => _booths = null);
    _load();
  }

  Future<void> _load() async {
    unawaited(VoterChecks.instance.load());
    try {
      final booths = await VoterOverviewData.booths(people: true);
      if (!mounted) return;
      setState(() {
        _booths = booths;
        _t = OverviewTotals(booths);
        _loads++;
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

  /// A page for one tile, made of the parts below.
  void _page(String title, List<Widget> Function(StateSetter set) children) =>
      _push(StatefulBuilder(builder: (context, set) => GeoPage(title: title, children: children(set))));

  @override
  Widget build(BuildContext context) {
    final booths = _booths;
    final t = _t;
    var step = 0;
    Widget reveal(Widget child) => FadeSlideIn(index: step++, child: child);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: RedWavePage(
        child: RefreshIndicator(
          color: Pal.red,
          edgeOffset: MediaQuery.paddingOf(context).top,
          onRefresh: _load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(bottom: 130),
            children: [
              const LightHeader(title: 'Voters', subtitle: 'House visits and the voter roll', color: Pal.voters),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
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
                    : _content(t, reveal),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _content(OverviewTotals t, Widget Function(Widget) reveal) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          reveal(VotersSearch(hint: 'Go to a district or constituency', onTap: _goTo)),
          const SizedBox(height: 14),
          reveal(VotersHero(
            eyebrow: 'State Committee',
            name: 'Kerala',
            compact: t.total >= 100000,
            stats: [
              (t.total >= 100000 ? voterCompact(t.total) : voterNum(t.total), 'Voters'),
              (voterNum(t.booths), t.booths == 1 ? 'Booth' : 'Booths'),
              (
                t.assessed == 0
                    ? '–'
                    : t.assessed < 50
                        ? voterNum(t.withUs)
                        : '${voterPct(t.withUs, t.assessed)}%',
                'With us'
              ),
            ],
            visited: t.updated,
            total: t.total,
          )),
          if (VoterDemo.instance.offered || _acs.length < 140) ...[
            const SizedBox(height: 12),
            reveal(VoterDemoBar(loaded: _acs.length)),
          ],
          const SizedBox(height: 16),
          reveal(VotersSwitch(
            labels: [for (final v in _View.values) (v.icon, v.label)],
            selected: _view.index,
            onChanged: (i) => setState(() => _view = _View.values[i]),
          )),
          const SizedBox(height: 18),
          ...switch (_view) {
            _View.people => [
                VoterGroupCards(booths: _booths ?? const [], name: 'Kerala', wholeArea: true),
              ],
            _View.places => [
                if (t.assessed > 0) ...[StandCard(t: t), const SizedBox(height: 14)],
                VoterFieldMap(
                  districts: {for (final d in _districts) fieldMapKey(d.first.districtName): d.t},
                  names: {for (final d in _districts) fieldMapKey(d.first.districtName): d.name},
                  metric: _metric,
                  onMetric: (v) => setState(() => _metric = v),
                  onOpen: (key) => _push(VoterOverviewScreen(startDistrict: key)),
                ),
                const SizedBox(height: 14),
                _DistrictList(districts: _sortedDistricts(), metric: _metric, onTap: _openDistrict),
                if (_acs.any((a) => a.margin != null)) ...[
                  const SizedBox(height: 14),
                  _closeFights(),
                ],
              ],
            _View.committees => [CommitteeTree(key: ValueKey(VoterDemo.instance.active), reload: _loads)],
          },
          if (!VoterDemo.instance.active) ...[
          const SizedBox(height: 16),
          const GeoNote(
            'Numbers come only from house visits and the voter roll. "With us" is what workers saw or heard '
            'in person, never guessed from a name or community.',
            icon: Icons.lock_outline_rounded,
          ),
          ],
        ],
      );

  Widget _closeFights() => ModuleTile(
        icon: Icons.balance_rounded,
        title: 'Close fights',
        subtitle: 'Constituencies to watch',
        onTap: () => _page(
          'Constituencies to watch',
          (set) => [
            _Chips<_Watch>(
              values: _Watch.values,
              selected: _watch,
              label: (s) => s.label,
              onSelect: (s) => set(() => _watch = s),
            ),
            const SizedBox(height: 10),
            _WatchList(acs: _watched(), watch: _watch, onTap: _openAc),
          ],
        ),
      );

  List<_Agg> _sortedDistricts() {
    final l = [..._districts];
    switch (_metric) {
      case FieldMapMetric.updated:
        l.sort((a, b) => a.updatedRate.compareTo(b.updatedRate));
      case FieldMapMetric.withUs:
        l.sort((a, b) => (a.withUsRate ?? 2).compareTo(b.withUsRate ?? 2));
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
    }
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
  const _DistrictList({required this.districts, required this.metric, required this.onTap});

  final List<_Agg> districts;
  final FieldMapMetric metric;
  final ValueChanged<_Agg> onTap;

  @override
  Widget build(BuildContext context) {
    return OrgCard(
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            metric == FieldMapMetric.updated ? 'Least visited first' : 'Weakest first, among marked voters',
            style: const TextStyle(color: OrgColors.muted, fontSize: 12),
          ),
          for (final d in districts)
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => onTap(d),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 9),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(
                  children: [
                    Expanded(
                      flex: 5,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(d.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style:
                                  const TextStyle(color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w600)),
                          Text('${voterCompact(d.t.total)} ${tr('voters')}',
                              style: const TextStyle(color: OrgColors.muted, fontSize: 11.5)),
                        ],
                      ),
                    ),
                    Expanded(
                      flex: 5,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${(d.updatedRate * 100).round()}% visited',
                              style: const TextStyle(color: OrgColors.text, fontSize: 12, fontWeight: FontWeight.w600)),
                          const SizedBox(height: 4),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: d.updatedRate,
                              minHeight: 6,
                              backgroundColor: OrgColors.line,
                              // Greens as on the map: red is kept for "with us".
                              color: d.updatedRate >= 0.5
                                  ? const Color(0xFF1F8A55)
                                  : d.updatedRate >= 0.2
                                      ? const Color(0xFF79C497)
                                      : const Color(0xFFA9D8BA),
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
                          Text(
                              d.withUsRate != null
                                  ? '${(d.withUsRate! * 100).round()}%'
                                  : d.t.assessed == 0
                                      ? '–'
                                      : voterNum(d.t.withUs),
                              style: TextStyle(
                                  color: VoterLeaning.supporter.color, fontSize: 15, fontWeight: FontWeight.w600)),
                          const Text('with us', style: TextStyle(color: OrgColors.muted, fontSize: 10.5)),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right_rounded, color: OrgColors.muted, size: 20),
                  ],
                ),
                  // Its own line: too wide beside the numbers in Malayalam.
                  CheckPills(parts: {for (final b in d.booths) b.partId}),
                ]),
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
                                  const TextStyle(color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w600)),
                          Text(
                            '${a.sub} · ${voterCompact(a.undecided)} ${tr('undecided')} · '
                            '${(a.updatedRate * 100).round()}% ${tr('visited')}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: OrgColors.muted, fontSize: 11.5),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    _MarginBadge(a.margin),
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
  const _MarginBadge(this.margin);

  final int? margin;

  @override
  Widget build(BuildContext context) {
    final m = margin;
    final (text, color) = m == null
            ? ('–', OrgColors.muted)
            : m.abs() <= 5
                ? (m >= 0 ? '+$m' : '$m', OrgColors.warning)
                : m > 0
                    ? ('+$m', OrgColors.success)
                    : ('$m', OrgColors.brandRed);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
      child: Text(text, style: TextStyle(color: color, fontSize: 13, fontWeight: FontWeight.w600)),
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
          title: Text(a.name, style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text('${a.sub} · ${voterCompact(a.t.total)} ${tr('voters')}'),
          onTap: () => Navigator.of(context).pop(a),
        );
    return OrgSheet(
      title: 'Go to',
      children: [
        TextField(
          autofocus: false,
          onChanged: (v) => setState(() => _q = v),
          autocorrect: false,
          enableSuggestions: false,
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
