import 'dart:async';

import 'package:flutter/material.dart' hide Text;

import '../../app_features.dart';
import '../../access/access_hub_screen.dart' show AccessPlace;
import '../geo_repository.dart';

import '../../home/party_style.dart';
import '../../l10n/l10n.dart';
import '../../organisation/data/org_repository.dart';
import '../../organisation/data/org_session.dart';
import '../../organisation/org_ui.dart';
import '../geo_ui.dart';
import '../screens/wards_screen.dart';
import 'panchayat_voters_screen.dart' show PanchayatVotersScreen;
import 'roll_checks.dart';
import 'voter_atlas.dart';
import 'voter_dashboard_screen.dart' show VoterDashboardScreen;
import 'voter_data.dart';
import 'voter_field_map.dart';
import 'voter_groups.dart';
import 'voter_list_screen.dart';
import 'voter_widgets.dart';
import 'voters_ui.dart';

/// Field work from the whole state down to one booth.
///
/// Start: everything the person can see (the State office sees Kerala).
/// "Show" picks the level of the rows (districts, constituencies, local
/// bodies, wards, booths; in a city, places); tapping a row narrows to it, the trail at the top
/// widens again. Every booth opens its voter list.
class VoterOverviewScreen extends StatefulWidget {
  const VoterOverviewScreen({super.key, this.startDistrict, this.startAc});

  /// Open straight at this constituency (its id).
  final String? startAc;

  /// Open straight at this district (map key, e.g. 'd-malappuram').
  final String? startDistrict;

  @override
  State<VoterOverviewScreen> createState() => _VoterOverviewScreenState();
}

enum _Level {
  state('Kerala'),
  district('Districts'),
  taluk('Taluks'),
  ac('Constituencies'),
  localBody('Local bodies'),
  place('Places'),
  ward('Wards'),
  booth('Booths');

  const _Level(this.label);

  final String label;
}

/// One step of the trail: Kerala › Malappuram › 47 Thavanur › Edappal.
class _Scope {
  const _Scope(this.level, this.id, this.name);

  final _Level level;
  final String? id;
  final String name;
}

enum _Sort { name, leastUpdated, mostUpdated, mostVoters }

/// A row at district / constituency / local body level.
class _Area {
  _Area(this.level, this.id, this.name, this.subtitle, this.booths) : t = OverviewTotals(booths);

  final _Level level;
  final String? id;
  final String name;
  final String subtitle;
  final List<BoothOverview> booths;
  final OverviewTotals t;

  double get progress => t.total == 0 ? 0 : t.updated / t.total;
}

class _VoterOverviewScreenState extends State<VoterOverviewScreen> {
  List<BoothOverview>? _all;
  List<AcStat> _stats = const [];
  List<WorkerBooth> _workers = const [];
  List<WardOverview> _wards = const [];
  bool _failed = false;
  final List<_Scope> _trail = [];
  _Level? _show;

  /// The places under this one instead of the groups of people.
  bool _places = false;
  _Sort _sort = _Sort.name;

  bool _started = false;

  bool get _isOffice => OrgRepository.instance.isStateOffice(OrgSession.instance.memberId);
  _Scope get _scope => _trail.last;

  _Scope get _top => _Scope(_Level.state, null, _isOffice ? 'Kerala' : 'Your areas');

  List<BoothOverview> get _source => _all ?? const [];

  /// Once, after the first load: narrow to the district the map was opened at.
  void _startAtDistrict() {
    final key = widget.startDistrict;
    final ac = widget.startAc;
    if (_started || (key == null && ac == null)) return;
    _started = true;
    final b = ac != null
        ? _source.where((b) => b.acId == ac).firstOrNull
        : _source.where((b) => fieldMapKey(b.districtName) == key).firstOrNull;
    if (b == null) return;
    _trail
      ..clear()
      ..addAll([
        _top,
        if (b.districtId != null) _Scope(_Level.district, b.districtId, b.districtName ?? ''),
        if (ac != null) _Scope(_Level.ac, b.acId, '${b.acNumber} ${b.acName}'),
      ]);
    _show = null;
    _showPlaces();
  }


  /// Inside a constituency, what is under it comes first: its panchayats and
  /// city, then places, then booths.
  void _showPlaces() {
    if (const {_Level.ac, _Level.localBody, _Level.place}.contains(_scope.level)) _places = true;
  }

  @override
  void initState() {
    super.initState();
    _trail.add(_top);
    _load();
  }

  Future<void> _load() async {
    unawaited(VoterChecks.instance.load());
    try {
      final r = await Future.wait([
        VoterOverviewData.booths(people: true),
        VoterOverviewData.workers(),
        VoterOverviewData.wards(),
      ]);
      if (!mounted) return;
      final all = r[0] as List<BoothOverview>;
      final wards = r[2] as List<WardOverview>;
      setState(() {
        _all = all;
        _stats = AcStat.from(all);
        _workers = r[1] as List<WorkerBooth>;
        _wards = wards;
        _failed = false;
        _startAtDistrict();
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _push(Widget page) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
    if (mounted) _load();
  }

  // ------------------------------------------------------------ scope

  /// The id of the row for booths with no local body, or no place, yet.
  static const _notSet = '-';

  /// Every step of the trail counts: Kochi Corporation inside 80 Kochi leaves
  /// out its booths in 82 Ernakulam.
  List<BoothOverview> _inScope(List<BoothOverview> all) => [
        for (final b in all)
          if (_trail.every((s) => switch (s.level) {
                _Level.district => b.districtId == s.id,
                _Level.taluk => b.taluk == s.id,
                _Level.ac => b.acId == s.id,
                _Level.localBody => (b.localBodyId ?? _notSet) == s.id,
                _Level.place => (b.place?.id ?? _notSet) == s.id,
                _ => true,
              }))
            b,
      ];

  /// The booths on screen are all of this local body's, not one
  /// constituency's share of a city.
  bool _wholeBody(List<BoothOverview> booths) =>
      _source.where((b) => b.localBodyId == _scope.id).length == booths.length;

  static bool _isCity(BoothOverview b) {
    final type = GeoRepository.instance.localBody(b.localBodyId)?.bodyType;
    return type == null ? (b.localBodyName ?? '').contains('Corporation') : type != 'Grama Panchayat';
  }

  /// Levels that can be listed under the current scope (only those with
  /// something in them).
  List<_Level> get _levels {
    final booths = _inScope(_source);
    final city = (_scope.level == _Level.ac || _scope.level == _Level.localBody) && groupByPlace(booths);
    final under = switch (_scope.level) {
      _Level.state => const [_Level.district, _Level.taluk, _Level.ac, _Level.localBody, _Level.booth],
      _Level.district => const [_Level.taluk, _Level.ac, _Level.localBody, _Level.booth],
      _Level.taluk => const [_Level.ac, _Level.localBody, _Level.booth],
      // One corporation above every booth says nothing: places first.
      _Level.ac when city => const [_Level.place, _Level.booth, _Level.localBody],
      _Level.ac => const [_Level.localBody, _Level.booth],
      _Level.localBody when city => const [_Level.place, _Level.booth],
      _ => const [_Level.booth],
    };
    return [
      for (final l in under)
        if (switch (l) {
          _Level.taluk => booths.any((b) => b.taluk != null),
          _Level.localBody => booths.any((b) => b.localBodyId != null),
          _Level.ward => _wardsInScope(booths).isNotEmpty,
          _ => true,
        })
          l,
    ];
  }

  _Level get _shown {
    final s = _show;
    final levels = _levels;
    return s != null && levels.contains(s) ? s : (levels.isEmpty ? _Level.booth : levels.first);
  }

  void _narrow(_Scope s) => setState(() {
        _trail.add(s);
        _show = null;
        _showPlaces();
      });

  void _widen(int index) => setState(() {
        _trail.removeRange(index + 1, _trail.length);
        _show = null;
      });

  List<_Area> _areas(List<BoothOverview> booths, _Level level) {
    final groups = <String, List<BoothOverview>>{};
    String key(BoothOverview b) => switch (level) {
          _Level.district => b.districtId ?? '-',
          _Level.taluk => b.taluk ?? '-',
          _Level.ac => b.acId,
          _Level.place => b.place?.id ?? '-',
          _ => b.localBodyId ?? '-',
        };
    for (final b in booths) {
      groups.putIfAbsent(key(b), () => []).add(b);
    }
    final list = [
      for (final g in groups.values)
        switch (level) {
          _Level.district => _Area(level, g.first.districtId, g.first.districtName ?? tr('District not set'),
              _countText(g, constituencies: true), g),
          _Level.taluk => _Area(level, g.first.taluk, '${g.first.taluk ?? tr('Taluk not set')} ${tr('taluk')}',
              [if (g.first.districtName != null) g.first.districtName!, _countText(g, constituencies: true)]
                  .join(' · '),
              g),
          _Level.ac => _Area(level, g.first.acId, '${g.first.acNumber} · ${g.first.acName}',
              [if (g.first.districtName != null) g.first.districtName!, _countText(g)].join(' · '), g),
          _Level.place => _Area(level, g.first.place?.id ?? _notSet, g.first.place?.name ?? tr('Other booths'),
              '${_countText(g)} · ${boothNumbers(g)}', g),
          _ => _Area(level, g.first.localBodyId ?? _notSet, g.first.localBodyName ?? tr('Local body not set'),
              _bodyText(g), g),
        },
    ];
    switch (_sort) {
      case _Sort.name:
        // The city first, then the panchayats; booths not placed yet last.
        int rank(_Area a) => a.id == _notSet ? 2 : level == _Level.localBody && _isCity(a.booths.first) ? 0 : 1;
        list.sort((a, b) => rank(a) != rank(b) ? rank(a) - rank(b) : a.name.compareTo(b.name));
      case _Sort.leastUpdated:
        list.sort((a, b) => a.progress.compareTo(b.progress));
      case _Sort.mostUpdated:
        list.sort((a, b) => b.progress.compareTo(a.progress));
      case _Sort.mostVoters:
        list.sort((a, b) => b.t.total.compareTo(a.t.total));
    }
    return list;
  }

  /// "20 places · 133 booths" for a city inside its constituency.
  String _bodyText(List<BoothOverview> g) {
    final acs = g.map((b) => b.acId).toSet().length;
    final inAc = _trail.any((s) => s.level == _Level.ac);
    return [
      if (!inAc) acs == 1 ? '${g.first.acNumber} ${g.first.acName}' : '$acs constituencies',
      if (groupByPlace(g)) '${g.map((b) => b.place?.id).toSet().length} places',
      _countText(g),
    ].join(' · ');
  }

  String _countText(List<BoothOverview> g, {bool constituencies = false}) {
    final booths = g.length == 1 ? '1 booth' : '${g.length} booths';
    if (!constituencies) return booths;
    final acs = g.map((b) => b.acId).toSet().length;
    return '${acs == 1 ? '1 constituency' : '$acs constituencies'} · $booths';
  }

  List<BoothOverview> _sortedBooths(List<BoothOverview> list) {
    final l = [...list];
    switch (_sort) {
      case _Sort.name:
        l.sort((a, b) => a.acNumber != b.acNumber ? a.acNumber.compareTo(b.acNumber) : a.partNumber.compareTo(b.partNumber));
      case _Sort.leastUpdated:
        l.sort((a, b) => a.progress.compareTo(b.progress));
      case _Sort.mostUpdated:
        l.sort((a, b) => b.progress.compareTo(a.progress));
      case _Sort.mostVoters:
        l.sort((a, b) => b.total.compareTo(a.total));
    }
    return l;
  }

  List<WardOverview> _wardsInScope(List<BoothOverview> booths) {
    final lbs = _scope.level == _Level.localBody
        ? {_scope.id}
        : {for (final b in booths) b.localBodyId};
    return _wards.where((w) => lbs.contains(w.localBodyId)).toList()
      ..sort((a, b) => a.number.compareTo(b.number));
  }

  /// The real place behind the current constituency or local body, to open
  /// its voters by party branch. Sample figures use ids like
  /// "ac-47" or "lb-edappal": those are matched to the real place by
  /// constituency number or local body name.
  AccessPlace? get _accessPlace {
    final id = _scope.id;
    final geo = GeoRepository.instance;
    if (_scope.level == _Level.ac) {
      if (AccessPlace.isReal(id)) return AccessPlace.constituency(id!, _scope.name);
      final n = int.tryParse((id ?? '').replaceFirst('ac-', ''));
      final ac = geo.allConstituencies.where((a) => a.number == n).firstOrNull;
      return ac == null ? null : AccessPlace.constituency(ac.id, '${ac.number} ${ac.name}');
    }
    if (_scope.level == _Level.localBody) {
      if (AccessPlace.isReal(id)) return AccessPlace.localBody(id!, _scope.name);
      final name = _scope.name.toLowerCase();
      final lb = geo.allLocalBodies.where((l) => l.name.toLowerCase() == name).firstOrNull;
      return lb == null ? null : AccessPlace.localBody(lb.id, lb.name);
    }
    return null;
  }

  // ------------------------------------------------------------ build

  @override
  Widget build(BuildContext context) {
    final all = _all;
    return Scaffold(
      backgroundColor: OrgColors.background,
      appBar: AppBar(
        backgroundColor: OrgColors.background,
        surfaceTintColor: Colors.transparent,
        title: Text('Voters by place', style: Pal.serif(size: 21)),
        actions: [
          IconButton(
            tooltip: tr('Refresh'),
            onPressed: _load,
            icon: const Icon(Icons.refresh_rounded, color: OrgColors.muted),
          ),
        ],
      ),
      body: RefreshIndicator(
        color: OrgColors.brandRed,
        onRefresh: _load,
        child: all == null
            ? ListView(children: [
                Padding(
                  padding: const EdgeInsets.all(40),
                  child: Center(
                    child: _failed
                        ? OrgCard(
                            onTap: _load,
                            child: const EmptyHint(
                              icon: Icons.cloud_off_rounded,
                              message: 'Could not load the overview. Tap to try again.',
                            ),
                          )
                        : const CircularProgressIndicator(color: OrgColors.brandRed),
                  ),
                ),
              ])
            : all.isEmpty
                ? ListView(padding: const EdgeInsets.all(16), children: const [
                    EmptyHint(
                      icon: Icons.how_to_vote_outlined,
                      message: AppFeatures.rollUpload
                          ? 'No voter lists are loaded yet. Upload roll PDFs from Booths & wards.'
                          : 'No voter lists are loaded yet.',
                    ),
                  ])
                : _content(_source),
      ),
    );
  }

  Widget _content(List<BoothOverview> all) {
    final booths = _inScope(all);
    final t = OverviewTotals(booths);
    final level = _shown;
    final partIds = {for (final b in booths) b.partId};
    final workers = VoterWorker.forBooths(_workers, partIds);
    final scope = _scope.level;
    // The list of what is inside comes before the wall of booths.
    final walled = scope == _Level.ac || scope == _Level.localBody;
    final wall = [
      const SizedBox(height: 34),
      BoothWall(
        key: ValueKey('wall-${_scope.id}'),
        booths: booths,
        onOpen: (b) => _openBooth(b.partId, b.partNumber, sample: b.isSample),
      ),
      const SizedBox(height: 22),
    ];
    final onMap = scope == _Level.state || scope == _Level.district || scope == _Level.ac;
    final below = [
        if (!onMap) ...[PlaceSummary(name: '', line: '', t: t), const SizedBox(height: 22)],
        PlaceFacts(t: t),
        if (_scope.level == _Level.localBody &&
            _scope.id != _notSet &&
            !(_scope.id ?? '').startsWith('lb-') &&
            _wholeBody(booths)) ...[
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => _push(VoterListScreen(
              scope: VoterScope.localBody(_scope.id!),
              title: '${_scope.name} voters',
            )),
            icon: const Icon(Icons.groups_rounded),
            label: Text('All ${_scope.name} voters'),
            style: orgOutlinedButton,
          ),
        ],
        if (_isOffice && _accessPlace?.type == 'local_body' && _wholeBody(booths)) ...[
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => _push(PanchayatVotersScreen(localBodyId: _accessPlace!.id, name: _accessPlace!.name)),
            icon: const Icon(Icons.account_tree_outlined),
            label: const Text('Voters by party branch'),
            style: orgOutlinedButton,
          ),
        ],
        const SizedBox(height: 12),
        if (t.assessed > 0) ...[StandCard(t: t), const SizedBox(height: 18)] else const SizedBox(height: 6),
        VotersSwitch(
          labels: const [(Icons.groups_rounded, 'People'), (Icons.place_rounded, 'Places')],
          selected: _places ? 1 : 0,
          onChanged: (i) => setState(() => _places = i == 1),
        ),
        const SizedBox(height: 18),
        if (!_places)
          VoterGroupCards(
            booths: booths,
            name: _scope.name,
            localBodyId:
                _scope.level == _Level.localBody && AccessPlace.isReal(_scope.id) && _wholeBody(booths) ? _scope.id : null,
            wholeArea: _scope.level == _Level.state,
          )
        else ...[
        Row(
          children: [
            const Expanded(
              child: Text('Break down by',
                  style: TextStyle(fontFamily: Pal.serifFont, fontFamilyFallback: Pal.serifFallback, letterSpacing: -0.3, color: OrgColors.text, fontSize: 18, fontWeight: FontWeight.w600)),
            ),
            if (level != _Level.ward)
              PopupMenuButton<_Sort>(
                initialValue: _sort,
                tooltip: tr('Sort'),
                onSelected: (s) => setState(() => _sort = s),
                itemBuilder: (_) => [
                  PopupMenuItem(
                      value: _Sort.name, child: Text(level == _Level.booth ? 'By booth number' : 'By name')),
                  const PopupMenuItem(value: _Sort.leastUpdated, child: Text('Least visited first')),
                  const PopupMenuItem(value: _Sort.mostUpdated, child: Text('Most visited first')),
                  const PopupMenuItem(value: _Sort.mostVoters, child: Text('Most voters first')),
                ],
                child: const Padding(
                  padding: EdgeInsets.all(8),
                  child: Icon(Icons.sort_rounded, color: OrgColors.muted),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: 40,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              for (final l in _levels)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: SoftChip(
                    label: l.label,
                    selected: l == level,
                    onTap: () => setState(() => _show = l),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        ..._rows(level, booths),
        if (workers.isNotEmpty) ...[
          const SizedBox(height: 14),
          const OrgSectionTitle('Field workers'),
          const SizedBox(height: 8),
          OrgCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: [
                for (var i = 0; i < workers.length; i++) ...[
                  if (i > 0) const Divider(height: 1, color: OrgColors.line, indent: 60),
                  _WorkerRow(worker: workers[i], rank: i + 1),
                ],
              ],
            ),
          ),
        ],
        ],
        if (walled) ...wall,
        const SizedBox(height: 8),
        const GeoNote('Counts cover every booth whose roll is loaded in your area.', icon: Icons.lock_outline_rounded),
    ];
    return ListView(
      padding: EdgeInsets.only(bottom: 40 + MediaQuery.paddingOf(context).bottom),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: _Trail(trail: _trail, onTap: _widen, onPick: () => _pickArea(all)),
        ),
        const SizedBox(height: 14),
        // The same map all the way down: it moves in with each step.
        if (onMap) ...[
          KeralaAtlas(
            key: const ValueKey('atlas'),
            stats: _stats,
            district: scope == _Level.district ? fieldMapKey(_scope.name) : null,
            ac: scope == _Level.ac ? booths.firstOrNull?.acNumber : null,
            height: scope == _Level.state ? 446 : scope == _Level.district ? 340 : 280,
            onOpenAc: (a) => _narrow(_Scope(_Level.ac, a.id, '${a.number} ${a.name}')),
            onOpenDistrict: _openDistrictKey,
          ),
          const SizedBox(height: 24),
        ],
        for (final w in below) Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: w),
      ],
    );
  }

  void _openDistrictKey(String key) {
    final b = _source.where((b) => fieldMapKey(b.districtName) == key).firstOrNull;
    if (b?.districtId != null) _narrow(_Scope(_Level.district, b!.districtId, b.districtName ?? ''));
  }

  List<Widget> _rows(_Level level, List<BoothOverview> booths) {
    if (level == _Level.booth) {
      final sorted = _sortedBooths(booths);
      final shown = sorted.take(_boothCap).toList();
      return [
        for (final b in shown)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _BoothRow(
              booth: b,
              showArea: _scope.level != _Level.localBody && _scope.level != _Level.place,
              onTap: () => _openBooth(b.partId, b.partNumber, sample: b.isSample),
            ),
          ),
        if (sorted.length > shown.length)
          GeoNote('Showing ${shown.length} of ${_n(sorted.length)} booths. '
              'Change the sort, or open a smaller area to see the rest.'),
      ];
    }
    if (level == _Level.ward) {
      final wards = _wardsInScope(booths);
      final loaded = wards.any((w) => w.total > 0);
      return [
        if (!loaded)
          const Padding(
            padding: EdgeInsets.only(bottom: 10),
            child: GeoNote('Ward-wise counts come from the State Election Commission ward rolls, '
                'which are not loaded yet. Each ward shows the booths linked to it.'),
          ),
        if (wards.isEmpty)
          const EmptyHint(icon: Icons.map_outlined, message: 'No wards are set up for this area yet.')
        else
          for (final w in wards)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _WardRow(
                ward: w,
                onTap: () => w.wardId.startsWith('sample-')
                    ? showOrgSnack(context, 'This ward is not set up yet.')
                    : _push(WardDetailScreen(wardId: w.wardId)),
                onBooth: (partId, number) =>
                    _openBooth(partId, number, sample: partId.startsWith('sample-')),
              ),
            ),
      ];
    }
    return [
      for (final a in _areas(booths, level))
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: _AreaRow(
            area: a,
            onTap: a.id == null
                ? null
                : () => _narrow(_Scope(
                      level,
                      a.id,
                      level == _Level.ac ? '${a.booths.first.acNumber} ${a.booths.first.acName}' : a.name,
                    )),
          ),
        ),
    ];
  }

  /// Booth rows listed at once; past this the person narrows the area.
  static const _boothCap = 100;

  void _openBooth(String partId, int number, {required bool sample}) {
    if (sample) {
      showOrgSnack(context, 'Booth $number: voter list not loaded yet.');
      return;
    }
    _push(VoterDashboardScreen(scope: VoterScope.booth(partId), title: '${tr('Booth')} $number'));
  }

  Future<void> _pickArea(List<BoothOverview> all) async {
    final picked = await showOrgSheet<List<_Scope>>(context, _AreaPicker(booths: all, top: _top));
    if (picked != null && mounted) {
      setState(() {
        _trail
          ..clear()
          ..addAll(picked);
        _show = null;
        _showPlaces();
      });
    }
  }
}

/// Kerala › Malappuram › 47 Thavanur › Edappal, each step tappable.
class _Trail extends StatelessWidget {
  const _Trail({required this.trail, required this.onTap, required this.onPick});

  final List<_Scope> trail;
  final ValueChanged<int> onTap;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (var i = 0; i < trail.length; i++) ...[
                  if (i > 0) const Icon(Icons.chevron_right_rounded, size: 18, color: OrgColors.muted),
                  InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: i == trail.length - 1 ? null : () => onTap(i),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                      child: Text(
                        trail[i].name,
                        style: TextStyle(
                          color: i == trail.length - 1 ? OrgColors.text : OrgColors.brandRed,
                          fontSize: i == trail.length - 1 ? 17 : 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
        ),
        const SizedBox(height: 2),
        ActionChip(
          onPressed: onPick,
          avatar: const Icon(Icons.place_outlined, size: 16, color: OrgColors.brandRed),
          label: const Text('Change area',
              style: TextStyle(color: OrgColors.brandRed, fontWeight: FontWeight.w600, fontSize: 12.5)),
          side: BorderSide(color: OrgColors.brandRed.withValues(alpha: 0.3)),
          backgroundColor: Colors.white,
          shape: const StadiumBorder(),
        ),
      ],
    );
  }
}

/// A district, constituency or local body with its totals.
class _AreaRow extends StatelessWidget {
  const _AreaRow({required this.area, this.onTap});

  final _Area area;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final a = area;
    final t = a.t;
    final against = (t.leanings[VoterLeaning.leaningAway] ?? 0) + (t.leanings[VoterLeaning.opposed] ?? 0);
    return OrgCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(a.name,
                        style: const TextStyle(color: OrgColors.text, fontSize: 15, fontWeight: FontWeight.w600)),
                    Text(a.subtitle, style: const TextStyle(color: OrgColors.muted, fontSize: 12)),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(_n(t.total),
                      style: const TextStyle(color: OrgColors.brandRed, fontSize: 18, fontWeight: FontWeight.w700)),
                  const Text('voters', style: TextStyle(color: OrgColors.muted, fontSize: 10.5)),
                ],
              ),
              if (onTap != null) const Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
            ],
          ),
          const SizedBox(height: 10),
          UpdateProgress(done: t.updated, total: t.total, compact: true),
          CheckPills(parts: {for (final b in a.booths) b.partId}),
          if (t.assessed > 0) ...[
            const SizedBox(height: 8),
            _MiniLeaning(counts: t.leanings),
            const SizedBox(height: 4),
            Text('With us ${_n(t.withUs)} · Undecided ${_n(t.leanings[VoterLeaning.undecided] ?? 0)} · Against ${_n(against)}',
                style: const TextStyle(color: OrgColors.muted, fontSize: 11.5)),
          ],
        ],
      ),
    );
  }
}

class _MiniLeaning extends StatelessWidget {
  const _MiniLeaning({required this.counts});

  final Map<VoterLeaning, int> counts;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: SizedBox(
          height: 6,
          child: Row(
            children: [
              for (final l in VoterLeaning.values)
                if ((counts[l] ?? 0) > 0) Expanded(flex: counts[l]!, child: Container(color: l.color)),
            ],
          ),
        ),
      );
}

/// A ward: its voters once the ward roll is in, and its linked booths.
class _WardRow extends StatelessWidget {
  const _WardRow({required this.ward, required this.onTap, required this.onBooth});

  final WardOverview ward;
  final VoidCallback onTap;
  final void Function(String partId, int number) onBooth;

  @override
  Widget build(BuildContext context) {
    final w = ward;
    final title = [
      'Ward ${w.number}',
      if ((w.name ?? '').isNotEmpty) w.name!,
    ].join(' · ');
    return OrgCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w600)),
                    if ((w.nameMl ?? '').isNotEmpty)
                      Text(w.nameMl!, style: const TextStyle(color: OrgColors.muted, fontSize: 12)),
                  ],
                ),
              ),
              if (w.total > 0)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(_n(w.total),
                        style: const TextStyle(color: OrgColors.brandRed, fontSize: 17, fontWeight: FontWeight.w700)),
                    const Text('voters', style: TextStyle(color: OrgColors.muted, fontSize: 10.5)),
                  ],
                ),
              const Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
            ],
          ),
          if (w.total > 0) ...[
            const SizedBox(height: 8),
            UpdateProgress(done: w.updated, total: w.total, compact: true),
          ],
          const SizedBox(height: 8),
          if (w.linked.isEmpty)
            const Text('No booth linked yet', style: TextStyle(color: OrgColors.muted, fontSize: 12))
          else
            Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Text('Booths:', style: TextStyle(color: OrgColors.muted, fontSize: 12)),
                for (final b in w.linked)
                  ActionChip(
                    visualDensity: VisualDensity.compact,
                    label: Text('${b.number}'),
                    onPressed: () => onBooth(b.partId, b.number),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

/// Jump straight to a district, constituency or local body.
class _AreaPicker extends StatefulWidget {
  const _AreaPicker({required this.booths, required this.top});

  final List<BoothOverview> booths;
  final _Scope top;

  @override
  State<_AreaPicker> createState() => _AreaPickerState();
}

class _AreaPickerState extends State<_AreaPicker> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final kerala = widget.top;
    final items = <(String, String, List<_Scope>)>[];
    final seenD = <String>{}, seenA = <String>{}, seenL = <String>{}, seenP = <String>{};
    // A city's part of one constituency, and whether it is listed by place.
    final byBody = <(String, String?), List<BoothOverview>>{};
    final bodies = <String, Set<String?>>{};
    for (final b in widget.booths) {
      byBody.putIfAbsent((b.acId, b.localBodyId), () => []).add(b);
      bodies.putIfAbsent(b.acId, () => {}).add(b.localBodyId);
    }
    final city = {for (final e in byBody.entries) if (groupByPlace(e.value)) e.key};
    for (final b in widget.booths) {
      final d = b.districtId == null ? null : _Scope(_Level.district, b.districtId, b.districtName ?? '');
      final a = _Scope(_Level.ac, b.acId, '${b.acNumber} ${b.acName}');
      if (d != null && seenD.add(d.id!)) items.add((d.name, 'District', [kerala, d]));
      if (seenA.add(a.id!)) items.add((a.name, 'Constituency', [kerala, if (d != null) d, a]));
      final l = b.localBodyId == null ? null : _Scope(_Level.localBody, b.localBodyId, b.localBodyName ?? '');
      if (l != null && seenL.add('${b.acId}/${b.localBodyId}')) {
        items.add((l.name, 'Local body · ${a.name}', [kerala, if (d != null) d, a, l]));
      }
      if (b.place case final p? when city.contains((b.acId, b.localBodyId)) && seenP.add(p.id)) {
        items.add((p.name, 'Place · ${a.name}', [
          kerala,
          if (d != null) d,
          a,
          if (l != null && bodies[b.acId]!.length > 1) l,
          _Scope(_Level.place, p.id, p.name),
        ]));
      }
    }
    final q = _q.trim().toLowerCase();
    final shown = q.isEmpty ? items : items.where((i) => i.$1.toLowerCase().contains(q)).toList();
    return OrgSheet(
      title: 'Choose area',
      children: [
        TextField(
          onChanged: (v) => setState(() => _q = v),
          autocorrect: false,
          enableSuggestions: false,
          decoration: orgInput('Search district, constituency or place', icon: Icons.search_rounded),
        ),
        const SizedBox(height: 8),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.public_rounded, color: OrgColors.brandRed),
          title: Text(kerala.name, style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text(kerala.name == 'Kerala' ? 'The whole state' : 'Everything you can see'),
          onTap: () => Navigator.of(context).pop([kerala]),
        ),
        for (final i in shown)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              i.$2 == 'District'
                  ? Icons.map_outlined
                  : i.$2 == 'Constituency'
                      ? Icons.how_to_vote_outlined
                      : i.$2.startsWith('Place')
                          ? Icons.place_outlined
                          : Icons.location_city_rounded,
              color: OrgColors.muted,
            ),
            title: Text(i.$1, style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text(i.$2),
            onTap: () => Navigator.of(context).pop(i.$3),
          ),
      ],
    );
  }
}

class _BoothRow extends StatelessWidget {
  const _BoothRow({required this.booth, required this.onTap, this.showArea = false});

  final BoothOverview booth;
  final VoidCallback onTap;

  /// Show the local body and constituency (when listing many areas).
  final bool showArea;

  @override
  Widget build(BuildContext context) {
    final b = booth;
    return OrgCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: OrgColors.brandRed.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text('${b.partNumber}',
                    style: const TextStyle(color: OrgColors.brandRed, fontSize: 15, fontWeight: FontWeight.w600)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(b.stationName ?? 'Booth ${b.partNumber}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: OrgColors.text, fontSize: 13, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 2),
                    if (showArea)
                      Text('${b.place?.name ?? b.localBodyName ?? ''} · ${b.acNumber} ${b.acName}',
                          style: const TextStyle(color: OrgColors.muted, fontSize: 11.5)),
                    if (b.place?.also case final also? when also.isNotEmpty)
                      Text('Also ${also.join(', ')}', style: const TextStyle(color: OrgColors.muted, fontSize: 11.5)),
                    Text(
                      '${_n(b.total)} voters · ${_n(b.households)} families'
                      '${b.lastUpdate == null ? '' : ' · ${tr(voterDay(b.lastUpdate!))}'}',
                      style: const TextStyle(color: OrgColors.muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
            ],
          ),
          const SizedBox(height: 10),
          UpdateProgress(done: b.updated, total: b.total, compact: true),
          CheckPills(parts: {b.partId}),
          if (b.assessed > 0) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: SizedBox(
                height: 6,
                child: Row(
                  children: [
                    for (final l in VoterLeaning.values)
                      if ((b.leanings[l] ?? 0) > 0) Expanded(flex: b.leanings[l]!, child: Container(color: l.color)),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text('With us ${_n(b.withUs)} · Undecided ${_n(b.leanings[VoterLeaning.undecided] ?? 0)} · '
                'Against ${_n((b.leanings[VoterLeaning.leaningAway] ?? 0) + (b.leanings[VoterLeaning.opposed] ?? 0))}',
                style: const TextStyle(color: OrgColors.muted, fontSize: 11.5)),
          ],
        ],
      ),
    );
  }
}

class _WorkerRow extends StatelessWidget {
  const _WorkerRow({required this.worker, required this.rank});

  final VoterWorker worker;
  final int rank;

  @override
  Widget build(BuildContext context) {
    final w = worker;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          CircleAvatar(
            radius: 17,
            backgroundColor: rank == 1 ? OrgColors.brandRed : OrgColors.line,
            child: Text(w.name.isEmpty ? '?' : w.name.characters.first.toUpperCase(),
                style: TextStyle(
                    color: rank == 1 ? Colors.white : OrgColors.text, fontSize: 14, fontWeight: FontWeight.w600)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(w.name, style: const TextStyle(color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w600)),
                Text(
                  [
                    'Today ${w.today}',
                    'This week ${w.thisWeek}',
                    w.booths == 1 ? '1 booth' : '${w.booths} booths',
                    if (w.lastAt != null) '${tr(voterDay(w.lastAt!))} ${voterClock(w.lastAt!)}',
                  ].join(' · '),
                  style: const TextStyle(color: OrgColors.muted, fontSize: 11.5),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('${w.updated}',
                  style: const TextStyle(color: OrgColors.success, fontSize: 17, fontWeight: FontWeight.w700)),
              const Text('visited', style: TextStyle(color: OrgColors.muted, fontSize: 10.5)),
            ],
          ),
        ],
      ),
    );
  }
}

class VoterRecentTile extends StatelessWidget {
  const VoterRecentTile({required this.update, required this.onTap});

  final RecentUpdate update;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final u = update;
    final gone = u.status?.gone ?? false;
    return OrgCard(
      padding: EdgeInsets.zero,
      onTap: onTap,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 4, color: u.leaning?.color ?? Colors.transparent),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(u.name,
                              style: TextStyle(
                                color: gone ? OrgColors.muted : OrgColors.text,
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                decoration: gone ? TextDecoration.lineThrough : null,
                              )),
                        ),
                        Text('Booth ${u.partNumber} · ${u.serial}',
                            style: const TextStyle(color: OrgColors.muted, fontSize: 11.5)),
                      ],
                    ),
                    if (u.nameEn != null)
                      Text(u.nameEn!, style: const TextStyle(color: OrgColors.info, fontSize: 12)),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 5,
                      runSpacing: 5,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (u.leaning != null) LeaningPill(u.leaning!),
                        if (u.status != null) IconPill(icon: u.status!.icon, text: u.status!.label, color: OrgColors.warning),
                        for (final n in u.needs) IconPill(icon: n.icon, text: n.label, color: OrgColors.info),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      u.by == null
                          ? '${tr(voterDay(u.at))} ${voterClock(u.at)}'
                          : 'By ${u.by} · ${tr(voterDay(u.at))} ${voterClock(u.at)}',
                      style: const TextStyle(color: OrgColors.muted, fontSize: 11.5),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A short way in, for the Booths & wards home and the Party tab.
class VoterOverviewCard extends StatefulWidget {
  const VoterOverviewCard({super.key});

  @override
  State<VoterOverviewCard> createState() => _VoterOverviewCardState();
}

class _VoterOverviewCardState extends State<VoterOverviewCard> {
  OverviewTotals? _t;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final b = await VoterOverviewData.booths();
      if (mounted) setState(() => _t = OverviewTotals(b));
    } catch (_) {
      // The card still opens the overview.
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = _t;
    return OrgCard(
      onTap: () async {
        await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const VoterOverviewScreen()));
        if (mounted) _load();
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.insights_rounded, color: OrgColors.brandRed),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Voter overview',
                        style: TextStyle(color: OrgColors.text, fontSize: 15, fontWeight: FontWeight.w600)),
                    Text(
                      t == null
                          ? 'Field work, leaning and needs by booth'
                          : t.booths == 1
                              ? '${_n(t.total)} voters in 1 booth'
                              : '${_n(t.total)} voters in ${t.booths} booths',
                      style: const TextStyle(color: OrgColors.muted, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
            ],
          ),
          if (t != null && t.total > 0) ...[
            const SizedBox(height: 12),
            UpdateProgress(done: t.updated, total: t.total, compact: true),
          ],
        ],
      ),
    );
  }
}

String _n(int n) => fieldNumber(n);

