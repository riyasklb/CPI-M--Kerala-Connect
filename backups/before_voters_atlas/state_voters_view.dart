import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../../home/party_style.dart';
import '../../l10n/l10n.dart';
import '../../organisation/org_ui.dart';
import '../../organisation/widgets/org_visuals.dart' show FadeSlideIn;
import '../geo_ui.dart';
import 'committee_tree.dart';
import 'roll_checks.dart' show CheckPills, VoterChecks;
import 'voter_big_picture.dart';
import 'voter_data.dart';
import 'voter_demo.dart';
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
  overview(Icons.insights_rounded, 'Overview'),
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

  _View _view = _View.overview;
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
    final top = MediaQuery.paddingOf(context).top;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: ColoredBox(
        color: _pageColor,
        child: Stack(
          children: [
            RefreshIndicator(
          color: Pal.red,
          edgeOffset: top,
          onRefresh: _load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.only(top: top + 6, bottom: 130),
            children: [
              _Header(acs: _acs.length, onSearch: _goTo),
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
            // The status bar stays readable over the page.
            Positioned(left: 0, right: 0, top: 0, height: top, child: const ColoredBox(color: _pageColor)),
          ],
        ),
      ),
    );
  }

  Widget _content(OverviewTotals t, Widget Function(Widget) reveal) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          reveal(_KpiCard(t: t)),
          const SizedBox(height: 14),
          reveal(_Tabs(
            selected: _view,
            onChanged: (v) => setState(() => _view = v),
          )),
          const SizedBox(height: 16),
          ...switch (_view) {
            _View.overview => [
                BigPictureView(
                  key: ValueKey('big-${VoterDemo.instance.active}-$_loads'),
                  onDistrict: (name) => _push(VoterOverviewScreen(startDistrict: fieldMapKey(name))),
                  onTree: () => setState(() => _view = _View.committees),
                  constituencies: [
                    for (final a in _acs)
                      AcLean(id: a.key, name: a.name, district: a.sub, noted: a.t.assessed, margin: a.margin),
                  ],
                  onConstituency: (id) => _push(VoterOverviewScreen(startAc: id)),
                  map: VoterFieldMap(
                    districts: {for (final d in _districts) fieldMapKey(d.first.districtName): d.t},
                    names: {for (final d in _districts) fieldMapKey(d.first.districtName): d.name},
                    metric: _metric,
                    onMetric: (v) => setState(() => _metric = v),
                    onOpen: (key) => _push(VoterOverviewScreen(startDistrict: key)),
                  ),
                ),
              ],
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


const Color _pageColor = Colors.white;
const Color _soft = Color(0xFFF7F3F1);
const Color _line = Color(0xFFEFE7E3);

/// The top: the page's name, the demo or real switch and search. No banner.
class _Header extends StatelessWidget {
  const _Header({required this.acs, required this.onSearch});

  final int acs;
  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context) {
    final demo = VoterDemo.instance;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 16, 14),
      child: Row(
        children: [
          Expanded(
            // A long press on the title switches demo and real numbers (for
            // the State office only); nothing on screen for it.
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onLongPress: demo.offered
                  ? () {
                      demo.set(!demo.active);
                      showOrgSnack(context, demo.active ? 'Showing real numbers' : 'Showing demo numbers');
                    }
                  : null,
              child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Voters',
                    style: TextStyle(color: Pal.ink, fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: -0.6, height: 1.1)),
                const SizedBox(height: 2),
                Text(
                  !demo.offered && acs < 140
                      ? '${tr('Kerala')} · ${tr('lists loaded for')} $acs / 140'
                      : '${tr('Kerala')} · ${tr('State Committee')}',
                  style: const TextStyle(color: Pal.muted, fontSize: 13.5, fontWeight: FontWeight.w500),
                ),
              ],
            ),
            ),
          ),
          Material(
            color: _soft,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onSearch,
              child: const SizedBox(
                width: 42,
                height: 42,
                child: Icon(Icons.search_rounded, color: Pal.ink),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Kerala in one card: a big "visited" gauge and the three numbers that
/// matter.
class _KpiCard extends StatelessWidget {
  const _KpiCard({required this.t});

  final OverviewTotals t;

  @override
  Widget build(BuildContext context) {
    final visited = t.total == 0 ? 0.0 : t.updated / t.total;
    final withUs = t.assessed == 0
        ? '–'
        : t.assessed < 50
            ? voterNum(t.withUs)
            : '${voterPct(t.withUs, t.assessed)}%';
    Widget kpi(IconData icon, String value, String label, Color color) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(11)),
                child: Icon(icon, size: 18, color: color),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(value, style: const TextStyle(color: Pal.ink, fontSize: 19, fontWeight: FontWeight.w800, height: 1.1)),
                    ),
                    Text(label, style: const TextStyle(color: Pal.muted, fontSize: 12)),
                  ],
                ),
              ),
            ],
          ),
        );
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: _line),
        boxShadow: const [BoxShadow(color: Color(0x0A2A1A14), blurRadius: 14, offset: Offset(0, 4))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              SizedBox(
                width: 132,
                height: 132,
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: visited),
                  duration: const Duration(milliseconds: 1000),
                  curve: Curves.easeOutCubic,
                  builder: (context, v, _) => CustomPaint(
                    painter: _GaugePainter(v),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('${(v * 100).round()}%',
                              style: const TextStyle(color: Pal.ink, fontSize: 30, fontWeight: FontWeight.w800, height: 1)),
                          const SizedBox(height: 2),
                          const Text('visited', style: TextStyle(color: Pal.muted, fontSize: 12.5)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  children: [
                    kpi(Icons.groups_rounded, t.total >= 100000 ? voterCompact(t.total) : voterNum(t.total), tr('Voters'),
                        const Color(0xFF3D5A98)),
                    kpi(Icons.how_to_vote_rounded, voterNum(t.booths), tr('Booths'), const Color(0xFF8A5A00)),
                    kpi(Icons.favorite_rounded, withUs, tr('With us'), Pal.red),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(color: _soft, borderRadius: BorderRadius.circular(12)),
            child: Row(
              children: [
                const Icon(Icons.directions_walk_rounded, size: 16, color: Pal.red),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${t.total >= 100000 ? voterCompact(t.updated) : voterNum(t.updated)} ${tr('of')} '
                    '${t.total >= 100000 ? voterCompact(t.total) : voterNum(t.total)} ${tr('voters visited so far')}',
                    style: const TextStyle(color: Pal.ink, fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _GaugePainter extends CustomPainter {
  _GaugePainter(this.value);

  final double value;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2 - 9;
    const start = math.pi * 0.75;
    const sweep = math.pi * 1.5;
    final rect = Rect.fromCircle(center: c, radius: r);
    canvas.drawArc(rect, start, sweep, false, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 14
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFFF1ECE8));
    if (value <= 0) return;
    canvas.drawArc(rect, start, sweep * value.clamp(0, 1), false, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 14
      ..strokeCap = StrokeCap.round
      ..shader = const SweepGradient(
        startAngle: math.pi * 0.75,
        endAngle: math.pi * 2.25,
        colors: [Color(0xFFF08A78), Color(0xFFB3121B), Color(0xFF6E0A10)],
      ).createShader(rect));
  }

  @override
  bool shouldRepaint(_GaugePainter old) => old.value != value;
}

/// Four tabs, icon over word, the chosen one filled.
class _Tabs extends StatelessWidget {
  const _Tabs({required this.selected, required this.onChanged});

  final _View selected;
  final ValueChanged<_View> onChanged;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(color: _soft, borderRadius: BorderRadius.circular(20)),
        child: Row(
          children: [
            for (final v in _View.values)
              Expanded(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOut,
                  decoration: BoxDecoration(
                    color: v == selected ? Pal.red : Colors.transparent,
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(15),
                    onTap: () => onChanged(v),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(v.icon, size: 20, color: v == selected ? Colors.white : Pal.muted),
                          const SizedBox(height: 3),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(v.label,
                                maxLines: 1,
                                style: TextStyle(
                                  color: v == selected ? Colors.white : Pal.ink,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                )),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
}
