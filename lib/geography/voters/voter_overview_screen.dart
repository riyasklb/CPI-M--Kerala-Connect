import 'package:flutter/material.dart' hide Text;

import '../../app_features.dart';
import '../../l10n/l10n.dart';
import '../../organisation/data/org_repository.dart';
import '../../organisation/data/org_session.dart';
import '../../organisation/org_ui.dart';
import '../geo_ui.dart';
import '../screens/wards_screen.dart';
import 'sample_overview.dart';
import 'voter_data.dart';
import 'voter_field_map.dart';
import 'voter_list_screen.dart';
import 'voter_update_screen.dart';
import 'voter_widgets.dart';

/// Field work from the whole state down to one booth.
///
/// Start: everything the person can see (the State office sees Kerala).
/// "Show" picks the level of the rows (districts, constituencies, local
/// bodies, wards, booths); tapping a row narrows to it, the trail at the top
/// widens again. Every booth opens its voter list.
class VoterOverviewScreen extends StatefulWidget {
  const VoterOverviewScreen({super.key, this.startDistrict, this.sample});

  /// Open straight at this district (map key, e.g. 'd-malappuram').
  final String? startDistrict;

  /// Live or sample figures; null follows the app setting.
  final bool? sample;

  @override
  State<VoterOverviewScreen> createState() => _VoterOverviewScreenState();
}

enum _Level {
  state('Kerala'),
  district('Districts'),
  taluk('Taluks'),
  ac('Constituencies'),
  localBody('Local bodies'),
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
  List<WorkerBooth> _workers = const [];
  List<WardOverview> _wards = const [];
  List<RecentUpdate> _recent = const [];
  bool _failed = false;
  final List<_Scope> _trail = [];
  _Level? _show;
  _Sort _sort = _Sort.name;

  /// Showing the made-up demo figures instead of the loaded rolls.
  late bool _sample = AppFeatures.voterOverviewSample && (widget.sample ?? true);
  bool _started = false;
  SampleOverview? _demo;

  bool get _isOffice => OrgRepository.instance.isStateOffice(OrgSession.instance.memberId);
  _Scope get _scope => _trail.last;

  _Scope get _top => _Scope(_Level.state, null, _isOffice || _sample ? 'Kerala' : 'Your areas');

  /// The booths, wards and workers being shown: real, or the sample state
  /// with the real booths placed inside it.
  List<BoothOverview> get _source => _sample ? (_demo?.booths ?? const []) : (_all ?? const []);
  List<WardOverview> get _wardSource => _sample ? (_demo?.wards ?? const []) : _wards;
  List<WorkerBooth> get _workerSource => _sample ? [...?_demo?.workers, ..._workers] : _workers;

  /// Once, after the first load: narrow to the district the map was opened at.
  void _startAtDistrict() {
    final key = widget.startDistrict;
    if (_started || key == null) return;
    _started = true;
    final b = _source.where((b) => fieldMapKey(b.districtName) == key).firstOrNull;
    if (b?.districtId == null) return;
    _trail
      ..clear()
      ..addAll([_top, _Scope(_Level.district, b!.districtId, b.districtName ?? '')]);
    _show = null;
  }

  void _setSample(bool on) {
    if (on == _sample) return;
    setState(() {
      _sample = on;
      _trail
        ..clear()
        ..add(_top);
      _show = null;
    });
  }

  @override
  void initState() {
    super.initState();
    _trail.add(_top);
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await Future.wait([
        VoterOverviewData.booths(),
        VoterOverviewData.workers(),
        VoterOverviewData.wards(),
        VoterOverviewData.recent(limit: 50),
      ]);
      if (!mounted) return;
      final all = r[0] as List<BoothOverview>;
      final wards = r[2] as List<WardOverview>;
      final demo = AppFeatures.voterOverviewSample ? SampleOverview.build(real: all, realWards: wards) : null;
      setState(() {
        _all = all;
        _workers = r[1] as List<WorkerBooth>;
        _wards = wards;
        _recent = r[3] as List<RecentUpdate>;
        _demo = demo;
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

  Future<void> _openUpdate(RecentUpdate u) async {
    final v = await VoterOverviewData.voter(u);
    if (!mounted) return;
    if (v == null) {
      showOrgSnack(context, 'Could not open this voter.');
      return;
    }
    if (await VoterUpdateScreen.open(context, [v], 0)) _load();
  }

  // ------------------------------------------------------------ scope

  List<BoothOverview> _inScope(List<BoothOverview> all) {
    final s = _scope;
    return switch (s.level) {
      _Level.district => all.where((b) => b.districtId == s.id).toList(),
      _Level.taluk => all.where((b) => b.taluk == s.id).toList(),
      _Level.ac => all.where((b) => b.acId == s.id).toList(),
      _Level.localBody => all.where((b) => b.localBodyId == s.id).toList(),
      _ => all,
    };
  }

  /// Levels that can be listed under the current scope (only those with
  /// something in them).
  List<_Level> get _levels {
    final under = switch (_scope.level) {
      _Level.state => const [_Level.district, _Level.taluk, _Level.ac, _Level.localBody, _Level.ward, _Level.booth],
      _Level.district => const [_Level.taluk, _Level.ac, _Level.localBody, _Level.ward, _Level.booth],
      _Level.taluk => const [_Level.ac, _Level.localBody, _Level.ward, _Level.booth],
      _Level.ac => const [_Level.localBody, _Level.ward, _Level.booth],
      _ => const [_Level.ward, _Level.booth],
    };
    final booths = _inScope(_source);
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
          _ => _Area(level, g.first.localBodyId, g.first.localBodyName ?? tr('Local body not set'),
              ['${g.first.acNumber} ${g.first.acName}', _countText(g)].join(' · '), g),
        },
    ];
    switch (_sort) {
      case _Sort.name:
        list.sort((a, b) => a.name.compareTo(b.name));
      case _Sort.leastUpdated:
        list.sort((a, b) => a.progress.compareTo(b.progress));
      case _Sort.mostUpdated:
        list.sort((a, b) => b.progress.compareTo(a.progress));
      case _Sort.mostVoters:
        list.sort((a, b) => b.t.total.compareTo(a.t.total));
    }
    return list;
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
    return _wardSource.where((w) => lbs.contains(w.localBodyId)).toList()
      ..sort((a, b) => a.number.compareTo(b.number));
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
        title: const Text('Voter overview', style: TextStyle(fontWeight: FontWeight.w800)),
        actions: [
          if (AppFeatures.voterOverviewSample && _all != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: VoterDataSwitch(sample: _sample, onChanged: _setSample),
            ),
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
            : all.isEmpty && !_sample
                ? ListView(padding: const EdgeInsets.all(16), children: const [
                    EmptyHint(
                      icon: Icons.how_to_vote_outlined,
                      message: 'No voter lists are loaded yet. Upload roll PDFs from Booths & wards.',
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
    final workers = VoterWorker.forBooths(_workerSource, partIds);
    final recent = _recent.where((u) => partIds.contains(u.partId)).take(20).toList();
    return ListView(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 40 + MediaQuery.paddingOf(context).bottom),
      children: [
        _Trail(trail: _trail, onTap: _widen, onPick: () => _pickArea(all)),
        const SizedBox(height: 10),
        if (_sample) ...[
          const VoterSampleBanner(),
          const SizedBox(height: 12),
        ],
        if (_scope.level == _Level.state) ...[
          _mapCard(all),
          const SizedBox(height: 12),
          _StateCoverage(booths: all, isOffice: _isOffice || _sample),
          const SizedBox(height: 12),
        ],
        _Headline(t: t),
        if (_scope.level == _Level.localBody && !(_scope.id ?? '').startsWith('lb-')) ...[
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
        const SizedBox(height: 12),
        _LeaningCard(t: t),
        if (t.needs.values.any((n) => n > 0) || t.statuses.values.any((n) => n > 0)) ...[
          const SizedBox(height: 12),
          _NeedsCard(t: t),
        ],
        const SizedBox(height: 20),
        Row(
          children: [
            const Expanded(
              child: Text('Show', style: TextStyle(color: OrgColors.text, fontSize: 18, fontWeight: FontWeight.w800)),
            ),
            if (level != _Level.ward)
              PopupMenuButton<_Sort>(
                initialValue: _sort,
                tooltip: tr('Sort'),
                onSelected: (s) => setState(() => _sort = s),
                itemBuilder: (_) => [
                  PopupMenuItem(
                      value: _Sort.name, child: Text(level == _Level.booth ? 'By booth number' : 'By name')),
                  const PopupMenuItem(value: _Sort.leastUpdated, child: Text('Least updated first')),
                  const PopupMenuItem(value: _Sort.mostUpdated, child: Text('Most updated first')),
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
        const SizedBox(height: 14),
        const OrgSectionTitle('Field workers'),
        const SizedBox(height: 8),
        if (workers.isEmpty)
          const EmptyHint(icon: Icons.groups_outlined, message: 'No one has updated a voter here yet.')
        else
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
        const SizedBox(height: 22),
        const OrgSectionTitle('Latest updates'),
        const SizedBox(height: 8),
        if (recent.isEmpty)
          const EmptyHint(icon: Icons.history_rounded, message: 'Updates from house visits will show here.')
        else
          for (final u in recent)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: VoterRecentTile(update: u, onTap: () => _openUpdate(u)),
            ),
        const SizedBox(height: 8),
        if (_sample)
          const GeoNote('Sample data: place names are real, the numbers are made up to show how the '
              'overview will look. Booths 181, 185 and 186 of Edappal and the latest updates are real.',
              icon: Icons.science_outlined)
        else
          const GeoNote('Counts cover every booth whose roll is loaded in your area. '
              'Opening the latest updates is recorded.',
              icon: Icons.lock_outline_rounded),
      ],
    );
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
              showArea: _scope.level != _Level.localBody,
              onTap: () => _openBooth(b.partId, b.partNumber, sample: b.isSample),
            ),
          ),
        if (sorted.length > shown.length)
          GeoNote('Showing ${shown.length} of ${_n(sorted.length)} booths. '
              'Change the sort, or open a constituency or local body to see the rest.'),
      ];
    }
    if (level == _Level.ward) {
      final wards = _wardsInScope(booths);
      final loaded = wards.any((w) => w.total > 0);
      return [
        if (!loaded && !_sample)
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
                    ? showOrgSnack(context, 'This is a sample ward. Its details are not set up yet.')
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
      showOrgSnack(context, 'Booth $number is sample data. Its voter list is not loaded.');
      return;
    }
    _push(VoterListScreen(scope: VoterScope.booth(partId), title: 'Booth $number voters'));
  }

  Widget _mapCard(List<BoothOverview> all) {
    final groups = <String, List<BoothOverview>>{};
    final names = <String, String>{};
    final ids = <String, String?>{};
    for (final b in all) {
      final key = fieldMapKey(b.districtName);
      groups.putIfAbsent(key, () => []).add(b);
      names[key] = b.districtName ?? key;
      ids[key] = b.districtId;
    }
    return VoterFieldMap(
      sample: _sample,
      districts: {for (final e in groups.entries) e.key: OverviewTotals(e.value)},
      names: names,
      onOpen: (key) {
        final id = ids[key];
        if (id != null) _narrow(_Scope(_Level.district, id, names[key] ?? ''));
      },
    );
  }

  Future<void> _pickArea(List<BoothOverview> all) async {
    final picked = await showOrgSheet<List<_Scope>>(context, _AreaPicker(booths: all, top: _top));
    if (picked != null && mounted) {
      setState(() {
        _trail
          ..clear()
          ..addAll(picked);
        _show = null;
      });
    }
  }
}

/// Live (loaded rolls) or Sample (the demo state).
class VoterDataSwitch extends StatelessWidget {
  const VoterDataSwitch({required this.sample, required this.onChanged});

  final bool sample;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget half(String label, bool on, VoidCallback tap) => InkWell(
          onTap: tap,
          borderRadius: BorderRadius.circular(16),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: on ? OrgColors.brandRed : Colors.transparent,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Text(label,
                style: TextStyle(
                  color: on ? Colors.white : OrgColors.muted,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                )),
          ),
        );
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        border: Border.all(color: OrgColors.line),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          half('Live', !sample, () => onChanged(false)),
          half('Sample', sample, () => onChanged(true)),
        ],
      ),
    );
  }
}

/// Always on top while sample figures are shown.
class VoterSampleBanner extends StatelessWidget {
  const VoterSampleBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: OrgColors.warning.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: OrgColors.warning.withValues(alpha: 0.5)),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.science_outlined, size: 20, color: OrgColors.warning),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'Sample data. Districts, taluks, constituencies and the Thavanur panchayats are real names; '
              'every number except Edappal booths 181, 185 and 186 is made up. Switch to Live for real figures only.',
              style: TextStyle(color: OrgColors.text, fontSize: 12.5, height: 1.35),
            ),
          ),
        ],
      ),
    );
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
    return Row(
      children: [
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            reverse: true,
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
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        TextButton.icon(
          onPressed: onPick,
          icon: const Icon(Icons.place_outlined, size: 18, color: OrgColors.brandRed),
          label: const Text('Choose area', style: TextStyle(color: OrgColors.brandRed, fontWeight: FontWeight.w700)),
        ),
      ],
    );
  }
}

/// How much of Kerala has voter lists in the app.
class _StateCoverage extends StatelessWidget {
  const _StateCoverage({required this.booths, required this.isOffice});

  final List<BoothOverview> booths;
  final bool isOffice;

  @override
  Widget build(BuildContext context) {
    final districts = booths.map((b) => b.districtId).whereType<String>().toSet().length;
    final acs = booths.map((b) => b.acId).toSet().length;
    final lbs = booths.map((b) => b.localBodyId).whereType<String>().toSet().length;
    Widget cell(String value, String label) => Expanded(
          child: Column(
            children: [
              Text(value, style: const TextStyle(color: OrgColors.text, fontSize: 17, fontWeight: FontWeight.w800)),
              const SizedBox(height: 2),
              Text(label, textAlign: TextAlign.center, style: const TextStyle(color: OrgColors.muted, fontSize: 11)),
            ],
          ),
        );
    return OrgCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(isOffice ? 'Voter lists in the app, Kerala' : 'Voter lists in your areas',
              style: const TextStyle(color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          Row(
            children: [
              cell(isOffice ? '$districts / 14' : '$districts', 'Districts'),
              cell(isOffice ? '$acs / 140' : '$acs', 'Constituencies'),
              cell('$lbs', 'Local bodies'),
              cell('${booths.length}', 'Booths'),
            ],
          ),
          if (isOffice) ...[
            const SizedBox(height: 8),
            const Text('Kerala has 14 districts and 140 assembly constituencies. '
                'Areas appear here once their roll PDFs are uploaded.',
                style: TextStyle(color: OrgColors.muted, fontSize: 11.5)),
          ],
        ],
      ),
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
                        style: const TextStyle(color: OrgColors.text, fontSize: 15, fontWeight: FontWeight.w800)),
                    Text(a.subtitle, style: const TextStyle(color: OrgColors.muted, fontSize: 12)),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(_n(t.total),
                      style: const TextStyle(color: OrgColors.brandRed, fontSize: 18, fontWeight: FontWeight.w900)),
                  const Text('voters', style: TextStyle(color: OrgColors.muted, fontSize: 10.5)),
                ],
              ),
              if (onTap != null) const Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
            ],
          ),
          const SizedBox(height: 10),
          UpdateProgress(done: t.updated, total: t.total, compact: true),
          if (t.assessed > 0) ...[
            const SizedBox(height: 8),
            _MiniLeaning(counts: t.leanings),
            const SizedBox(height: 4),
            Text('With us ${t.withUs} · Undecided ${t.leanings[VoterLeaning.undecided] ?? 0} · Against $against',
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
                    Text(title, style: const TextStyle(color: OrgColors.text, fontSize: 14.5, fontWeight: FontWeight.w800)),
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
                        style: const TextStyle(color: OrgColors.brandRed, fontSize: 17, fontWeight: FontWeight.w900)),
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
                    avatar: Icon(b.verified ? Icons.verified_rounded : Icons.help_outline_rounded,
                        size: 15, color: b.verified ? OrgColors.success : OrgColors.warning),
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
    final seenD = <String>{}, seenA = <String>{}, seenL = <String>{};
    for (final b in widget.booths) {
      final d = b.districtId == null ? null : _Scope(_Level.district, b.districtId, b.districtName ?? '');
      final a = _Scope(_Level.ac, b.acId, '${b.acNumber} ${b.acName}');
      if (d != null && seenD.add(d.id!)) items.add((d.name, 'District', [kerala, d]));
      if (seenA.add(a.id!)) items.add((a.name, 'Constituency', [kerala, if (d != null) d, a]));
      if (b.localBodyId != null && seenL.add(b.localBodyId!)) {
        final l = _Scope(_Level.localBody, b.localBodyId, b.localBodyName ?? '');
        items.add((l.name, 'Local body · ${a.name}', [kerala, if (d != null) d, a, l]));
      }
    }
    final q = _q.trim().toLowerCase();
    final shown = q.isEmpty ? items : items.where((i) => i.$1.toLowerCase().contains(q)).toList();
    return OrgSheet(
      title: 'Choose area',
      children: [
        TextField(
          onChanged: (v) => setState(() => _q = v),
          decoration: orgInput('Search district, constituency or local body', icon: Icons.search_rounded),
        ),
        const SizedBox(height: 8),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.public_rounded, color: OrgColors.brandRed),
          title: Text(kerala.name, style: const TextStyle(fontWeight: FontWeight.w800)),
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
                      : Icons.location_city_rounded,
              color: OrgColors.muted,
            ),
            title: Text(i.$1, style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text(i.$2),
            onTap: () => Navigator.of(context).pop(i.$3),
          ),
      ],
    );
  }
}

/// The big numbers.
class _Headline extends StatelessWidget {
  const _Headline({required this.t});

  final OverviewTotals t;

  @override
  Widget build(BuildContext context) {
    Widget stat(String value, String label, Color color) => Expanded(
          child: Column(
            children: [
              Text(value, style: TextStyle(color: color, fontSize: 20, fontWeight: FontWeight.w800)),
              const SizedBox(height: 2),
              Text(label,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: OrgColors.muted, fontSize: 11.5)),
            ],
          ),
        );
    return OrgCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(_n(t.total),
                  style: const TextStyle(color: OrgColors.brandRed, fontSize: 34, fontWeight: FontWeight.w900, height: 1)),
              const SizedBox(width: 8),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text(t.booths == 1 ? 'voters in 1 booth' : 'voters in ${t.booths} booths',
                      style: const TextStyle(color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w600)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          UpdateProgress(done: t.updated, total: t.total),
          if (t.lastUpdate != null) ...[
            const SizedBox(height: 6),
            Text('Last update ${tr(voterDay(t.lastUpdate!))} ${voterClock(t.lastUpdate!)}',
                style: const TextStyle(color: OrgColors.muted, fontSize: 12)),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              stat(_n(t.men), 'Men', OrgColors.info),
              stat(_n(t.women), 'Women', const Color(0xFF9C2B6B)),
              stat(_n(t.households), 'Families', OrgColors.text),
              stat(_n(t.firstTime), 'First-time', OrgColors.success),
              stat(_n(t.withPhone), 'Phones', OrgColors.text),
            ],
          ),
        ],
      ),
    );
  }
}

class _LeaningCard extends StatelessWidget {
  const _LeaningCard({required this.t});

  final OverviewTotals t;

  @override
  Widget build(BuildContext context) {
    final share = t.assessed == 0 ? 0 : (t.withUs * 100 / t.assessed).round();
    return OrgCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text('Political leaning',
                    style: TextStyle(color: OrgColors.text, fontSize: 14.5, fontWeight: FontWeight.w800)),
              ),
              Text('${t.assessed} marked', style: const TextStyle(color: OrgColors.muted, fontSize: 12)),
            ],
          ),
          if (t.assessed > 0) ...[
            const SizedBox(height: 4),
            Text('$share% of those marked are with us',
                style: TextStyle(color: VoterLeaning.supporter.color, fontSize: 13, fontWeight: FontWeight.w700)),
          ],
          const SizedBox(height: 10),
          LeaningBar(counts: t.leanings),
          if (t.assessed == 0) ...[
            const SizedBox(height: 8),
            const Text('No leaning marked yet. Workers mark it on house visits.',
                style: TextStyle(color: OrgColors.muted, fontSize: 12)),
          ],
        ],
      ),
    );
  }
}

class _NeedsCard extends StatelessWidget {
  const _NeedsCard({required this.t});

  final OverviewTotals t;

  @override
  Widget build(BuildContext context) {
    Widget row(IconData icon, String label, int n, Color color) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(
            children: [
              Icon(icon, size: 18, color: color),
              const SizedBox(width: 10),
              Expanded(child: Text(label, style: const TextStyle(color: OrgColors.text, fontSize: 13.5))),
              Text('$n', style: TextStyle(color: color, fontSize: 14, fontWeight: FontWeight.w800)),
            ],
          ),
        );
    return OrgCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Needs and whereabouts',
              style: TextStyle(color: OrgColors.text, fontSize: 14.5, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          for (final e in t.needs.entries)
            if (e.value > 0)
              row(e.key.icon, e.key.label, e.value, e.key == VoterNeed.followUp ? OrgColors.brandRed : OrgColors.info),
          for (final e in t.statuses.entries)
            if (e.value > 0) row(e.key.icon, e.key.label, e.value, OrgColors.warning),
        ],
      ),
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
                    style: const TextStyle(color: OrgColors.brandRed, fontSize: 15, fontWeight: FontWeight.w900)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(b.stationName ?? 'Booth ${b.partNumber}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: OrgColors.text, fontSize: 13.5, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    if (showArea)
                      Text('${b.localBodyName ?? ''} · ${b.acNumber} ${b.acName}',
                          style: const TextStyle(color: OrgColors.muted, fontSize: 11.5)),
                    Text(
                      '${b.total} voters · ${b.households} families'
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
            Text('With us ${b.withUs} · Undecided ${b.leanings[VoterLeaning.undecided] ?? 0} · '
                'Against ${(b.leanings[VoterLeaning.leaningAway] ?? 0) + (b.leanings[VoterLeaning.opposed] ?? 0)}',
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
                    color: rank == 1 ? Colors.white : OrgColors.text, fontSize: 14, fontWeight: FontWeight.w800)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(w.name, style: const TextStyle(color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w700)),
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
                  style: const TextStyle(color: OrgColors.success, fontSize: 17, fontWeight: FontWeight.w900)),
              const Text('updated', style: TextStyle(color: OrgColors.muted, fontSize: 10.5)),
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
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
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
                        style: TextStyle(color: OrgColors.text, fontSize: 15.5, fontWeight: FontWeight.w800)),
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

