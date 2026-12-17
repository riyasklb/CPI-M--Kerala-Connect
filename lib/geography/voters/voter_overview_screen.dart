import 'dart:async';

import 'package:flutter/material.dart' hide Text;

import '../../access/access_hub_screen.dart';
import '../geo_repository.dart';

import '../../home/party_style.dart';
import '../../l10n/l10n.dart';
import '../../organisation/data/org_repository.dart';
import '../../organisation/data/org_session.dart';
import '../../organisation/org_ui.dart';
import '../geo_ui.dart';
import '../screens/wards_screen.dart';
import 'panchayat_voters_screen.dart' show PanchayatVotersScreen;
import 'voter_demo_bar.dart';
import 'roll_checks.dart';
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
/// bodies, wards, booths); tapping a row narrows to it, the trail at the top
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
      _Level.state => const [_Level.district, _Level.taluk, _Level.ac, _Level.localBody, _Level.booth],
      _Level.district => const [_Level.taluk, _Level.ac, _Level.localBody, _Level.booth],
      _Level.taluk => const [_Level.ac, _Level.localBody, _Level.booth],
      _Level.ac => const [_Level.localBody, _Level.booth],
      _ => const [_Level.booth],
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
    return _wards.where((w) => lbs.contains(w.localBodyId)).toList()
      ..sort((a, b) => a.number.compareTo(b.number));
  }

  /// The real place behind the current constituency or local body, so the
  /// State office can manage access there. Sample figures use ids like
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
          const DemoTag(),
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
    final workers = VoterWorker.forBooths(_workers, partIds);
    return ListView(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 40 + MediaQuery.paddingOf(context).bottom),
      children: [
        _Trail(trail: _trail, onTap: _widen, onPick: () => _pickArea(all)),
        const SizedBox(height: 12),
        _Headline(t: t),
        if (_scope.level == _Level.state) ...[
          const SizedBox(height: 12),
          _mapCard(all),
        ],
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
        if (_isOffice && _accessPlace?.type == 'local_body') ...[
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => _push(PanchayatVotersScreen(localBodyId: _accessPlace!.id, name: _accessPlace!.name)),
            icon: const Icon(Icons.account_tree_outlined),
            label: const Text('Voters by party branch'),
            style: orgOutlinedButton,
          ),
        ],
        if (_isOffice && _accessPlace != null) ...[
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => AccessService.open(context, place: _accessPlace!),
            icon: const Icon(Icons.admin_panel_settings_outlined),
            label: Text('Who has access to ${_scope.name}'),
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
            localBodyId: _scope.level == _Level.localBody && AccessPlace.isReal(_scope.id) ? _scope.id : null,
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
        const SizedBox(height: 8),
        const GeoNote('Counts cover every booth whose roll is loaded in your area.', icon: Icons.lock_outline_rounded),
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
          autocorrect: false,
          enableSuggestions: false,
          decoration: orgInput('Search district, constituency or local body', icon: Icons.search_rounded),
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

/// The big numbers: voters, how much is done, who they are.
class _Headline extends StatelessWidget {
  const _Headline({required this.t});

  final OverviewTotals t;

  @override
  Widget build(BuildContext context) {
    final pct = voterPct(t.updated, t.total);
    final left = t.total - t.updated;
    final big = t.total >= 100000;
    Widget pill(String text) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
          decoration: BoxDecoration(
            color: OrgColors.fill,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: OrgColors.line),
          ),
          child: Text(text,
              style: const TextStyle(color: OrgColors.text, fontSize: 11.5, fontWeight: FontWeight.w600)),
        );
    Widget tile(IconData icon, int value, String label, Color color) => Expanded(
          child: Container(
            padding: const EdgeInsets.fromLTRB(10, 10, 8, 10),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.07),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, size: 18, color: color),
                const SizedBox(height: 6),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(voterCompact(value),
                      style: TextStyle(color: color, fontSize: 17, fontWeight: FontWeight.w700, height: 1.1)),
                ),
                Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: OrgColors.muted, fontSize: 11)),
              ],
            ),
          ),
        );
    return OrgCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _Ring(value: t.total == 0 ? 0 : t.updated / t.total, label: '$pct%', caption: 'visited'),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('VOTERS',
                        style: TextStyle(
                            color: OrgColors.muted, fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 1.2)),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(voterCompact(t.total),
                          style: const TextStyle(
                              color: OrgColors.brandRed, fontSize: 32, fontWeight: FontWeight.w700, height: 1.1)),
                    ),
                    if (big)
                      Text(_n(t.total), style: const TextStyle(color: OrgColors.muted, fontSize: 12)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        pill(t.booths == 1 ? tr('1 booth') : '${_n(t.booths)} ${tr('booths')}'),
                        if (t.constituencies > 1) pill('${t.constituencies} ${tr('constituencies')}'),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: (left == 0 ? OrgColors.success : OrgColors.warning).withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Icon(left == 0 ? Icons.check_circle_rounded : Icons.door_front_door_outlined,
                    size: 18, color: left == 0 ? OrgColors.success : OrgColors.warning),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    left == 0 ? 'Everyone is visited' : '${voterCompact(left)} not visited yet',
                    style: TextStyle(
                      color: left == 0 ? OrgColors.success : OrgColors.warning,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (t.lastUpdate != null)
                  Text('${tr(voterDay(t.lastUpdate!))} ${voterClock(t.lastUpdate!)}',
                      style: const TextStyle(color: OrgColors.muted, fontSize: 11.5)),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              tile(Icons.man_rounded, t.men, 'Men', OrgColors.info),
              const SizedBox(width: 8),
              tile(Icons.woman_rounded, t.women, 'Women', const Color(0xFF9C2B6B)),
              const SizedBox(width: 8),
              tile(Icons.family_restroom_rounded, t.households, 'Families', OrgColors.deepRed),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              tile(Icons.how_to_vote_rounded, t.firstTime, 'First-time', OrgColors.success),
              const SizedBox(width: 8),
              tile(Icons.elderly_rounded, t.seniors, 'Aged 60+', OrgColors.warning),
              const SizedBox(width: 8),
              tile(Icons.phone_rounded, t.withPhone, 'Phones', OrgColors.text),
            ],
          ),
        ],
      ),
    );
  }
}

/// A progress ring with the percentage inside.
class _Ring extends StatelessWidget {
  const _Ring({required this.value, required this.label, required this.caption});

  final double value;
  final String label;
  final String caption;

  @override
  Widget build(BuildContext context) {
    final colour = value >= 0.5 ? OrgColors.success : value >= 0.2 ? OrgColors.warning : OrgColors.brandRed;
    return SizedBox(
      width: 84,
      height: 84,
      child: Stack(
        fit: StackFit.expand,
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: value),
            duration: const Duration(milliseconds: 900),
            curve: Curves.easeOutCubic,
            builder: (context, v, _) => CircularProgressIndicator(
              value: v,
              strokeWidth: 8,
              strokeCap: StrokeCap.round,
              backgroundColor: OrgColors.line,
              color: colour,
            ),
          ),
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(label, style: TextStyle(color: colour, fontSize: 19, fontWeight: FontWeight.w700, height: 1)),
                Text(caption, style: const TextStyle(color: OrgColors.muted, fontSize: 10.5)),
              ],
            ),
          ),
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
                      Text('${b.localBodyName ?? ''} · ${b.acNumber} ${b.acName}',
                          style: const TextStyle(color: OrgColors.muted, fontSize: 11.5)),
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

