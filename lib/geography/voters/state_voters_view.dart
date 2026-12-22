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
import 'voter_atlas.dart';
import 'voter_data.dart';
import 'voter_demo.dart';
import 'voter_field_map.dart';
import 'voter_groups.dart';
import 'voter_overview_screen.dart';
import 'voter_state_overview.dart';
import 'voter_widgets.dart';
import 'voters_ui.dart';

/// The Voters tab for the State Committee, in the same order as everyone's:
/// search, then one of four: the overview (Kerala's map and what to do next),
/// the people (not on the list, died, new voters…), the districts, or the
/// committees (the tree). Every line opens one level down, to a booth.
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

  double get updatedRate => t.total == 0 ? 0 : t.updated / t.total;
  /// A share only where enough voters are marked for it to mean something.
  double? get withUsRate => t.assessed < 50 ? null : t.withUs / t.assessed;

  BoothOverview get first => booths.first;
}

/// One at a time, never one list under another.
enum _View {
  overview('Overview'),
  people('People'),
  places('Districts'),
  committees('Committees');

  const _View(this.label);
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
  List<AcStat> _stats = const [];

  /// Districts by how many are with us, rather than by visits.
  bool _byWithUs = false;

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
        _stats = AcStat.from(booths);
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
              if (booths != null)
                _content(t, reveal)
              else
                Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                child: _failed
                        ? PaperCard(
                            onTap: _load,
                            child: const EmptyHint(
                              icon: Icons.cloud_off_rounded,
                              message: 'Could not load voters. Tap to try again.',
                            ),
                          )
                        : const SkeletonList(),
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
          _Tabs(selected: _view, onChanged: (v) => setState(() => _view = v)),
          const SizedBox(height: 16),
          if (_view == _View.overview)
            StateOverview(
              key: ValueKey('overview-${VoterDemo.instance.active}-$_loads'),
              stats: _stats,
              onOpenAc: (a) => _push(VoterOverviewScreen(startAc: a.id)),
              onOpenDistrict: (key) => _push(VoterOverviewScreen(startDistrict: key)),
              onTree: () => setState(() => _view = _View.committees),
            )
          else
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: switch (_view) {
                  _View.overview => const [],
                  _View.people => [VoterGroupCards(booths: _booths ?? const [], name: 'Kerala', wholeArea: true)],
                  _View.places => [
                      reveal(AtlasSwitch<bool>(
                        values: const [(false, 'Visited'), (true, 'With us')],
                        selected: _byWithUs,
                        onChanged: (v) => setState(() => _byWithUs = v),
                      )),
                      const SizedBox(height: 14),
                      reveal(_DistrictList(
                        districts: _sortedDistricts(),
                        stats: _stats,
                        byWithUs: _byWithUs,
                        onTap: _openDistrict,
                      )),
                    ],
                  _View.committees => [CommitteeTree(key: ValueKey(VoterDemo.instance.active), reload: _loads)],
                },
              ),
            ),
          if (!VoterDemo.instance.active)
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 32, 16, 0),
              child: GeoNote(
                'Numbers come only from house visits and the voter roll. "With us" is what workers saw or heard '
                'in person, never guessed from a name or community.',
                icon: Icons.lock_outline_rounded,
              ),
            ),
        ],
      );

  List<_Agg> _sortedDistricts() => [..._districts]..sort((a, b) => _byWithUs
      ? (a.withUsRate ?? 2).compareTo(b.withUsRate ?? 2)
      : a.updatedRate.compareTo(b.updatedRate));
}

/// Every district with its own outline, its constituencies coloured inside:
/// the lowest first.
class _DistrictList extends StatelessWidget {
  const _DistrictList({required this.districts, required this.stats, required this.byWithUs, required this.onTap});

  final List<_Agg> districts;
  final List<AcStat> stats;
  final bool byWithUs;
  final ValueChanged<_Agg> onTap;

  @override
  Widget build(BuildContext context) {
    final colours = {for (final a in stats) a.number: byWithUs ? withUsColour(a.withUs) : visitColour(a.visited)};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          byWithUs ? 'Weakest first, among voters noted' : 'Least visited first',
          style: const TextStyle(color: Pal.muted, fontSize: 13.5),
        ),
        const SizedBox(height: 4),
        for (final (i, d) in districts.indexed) ...[
          if (i > 0) const Divider(height: 1, color: Pal.edge, indent: 68),
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => onTap(d),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                children: [
                  DistrictShape(district: fieldMapKey(d.first.districtName), colours: colours, size: 52),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(d.name,
                            style: const TextStyle(color: Pal.ink, fontSize: 16, fontWeight: FontWeight.w600, height: 1.2)),
                        const SizedBox(height: 2),
                        Text(
                          byWithUs
                              ? '${voterCompact(d.t.assessed)} ${tr('voters noted')}'
                              : '${voterCompact(d.t.total - d.t.updated)} ${tr('not visited yet')}',
                          style: const TextStyle(color: Pal.muted, fontSize: 13),
                        ),
                        CheckPills(parts: {for (final b in d.booths) b.partId}),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    !byWithUs
                        ? '${(d.updatedRate * 100).round()}%'
                        : d.withUsRate == null
                            ? '–'
                            : '${(d.withUsRate! * 100).round()}%',
                    style: TextStyle(
                        color: byWithUs ? Pal.red : atlasGreen,
                        fontSize: 21,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.5),
                  ),
                  const Icon(Icons.chevron_right_rounded, color: Pal.muted, size: 22),
                ],
              ),
            ),
          ),
        ],
      ],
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

/// The top: the page's name, the demo or real switch and search. No banner.
class _Header extends StatelessWidget {
  const _Header({required this.acs, required this.onSearch});

  final int acs;
  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context) {
    final demo = VoterDemo.instance;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 16, 8),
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
                Text('Voters', style: Pal.serif(size: 32, height: 1.1)),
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

/// Four words in a row, the chosen one underlined.
class _Tabs extends StatelessWidget {
  const _Tabs({required this.selected, required this.onChanged});

  final _View selected;
  final ValueChanged<_View> onChanged;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Pal.edge))),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              for (final v in _View.values)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: v == selected,
                    child: InkWell(
                      onTap: () => onChanged(v),
                      child: Container(
                        height: 46,
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          border: Border(
                            bottom: BorderSide(color: v == selected ? Pal.red : const Color(0x00FFFFFF), width: 2.5),
                          ),
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(v.label,
                              style: TextStyle(
                                color: v == selected ? Pal.ink : Pal.muted,
                                fontSize: 14.5,
                                fontWeight: v == selected ? FontWeight.w600 : FontWeight.w500,
                              )),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
}
