import 'dart:async';

import 'package:flutter/material.dart' hide Text;

import '../../app_features.dart';
import '../../home/party_style.dart';
import '../../l10n/l10n.dart';
import '../../organisation/org_ui.dart';
import '../geo_repository.dart';
import '../geo_ui.dart';
import 'family_screens.dart';
import 'voter_data.dart';
import 'voter_update_screen.dart';
import 'voter_widgets.dart';

export 'voter_widgets.dart' show VoterTile;

/// Voter list for a booth, a whole panchayat or a ward, with a Families tab.
/// Only people with a booths & wards role for this area (and the State
/// office) get here; the database checks again and logs every list.
class VoterListScreen extends StatefulWidget {
  const VoterListScreen({
    super.key,
    required this.scope,
    required this.title,
    this.filter = const VoterFilter(),
    this.offRollFamilies = false,
  });

  final VoterScope scope;
  final String title;

  /// Filters already on when the list opens (e.g. "Needs transport").
  final VoterFilter filter;

  /// Opens on the families with someone who is not on the roll.
  final bool offRollFamilies;

  @override
  State<VoterListScreen> createState() => _VoterListScreenState();
}

class _VoterListScreenState extends State<VoterListScreen> {
  VoterSummary? _summary;
  bool _summaryFailed = false;

  /// Bumped when the other tab saved something, so each tab reloads.
  final _votersRevision = ValueNotifier(0);
  final _familiesRevision = ValueNotifier(0);

  @override
  void initState() {
    super.initState();
    _loadSummary();
  }

  @override
  void dispose() {
    _votersRevision.dispose();
    _familiesRevision.dispose();
    super.dispose();
  }

  Future<void> _loadSummary() async {
    try {
      final s = await VoterData.summary(widget.scope);
      if (mounted) setState(() => _summary = s);
    } catch (_) {
      if (mounted) setState(() => _summaryFailed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _summary;
    final isWard = widget.scope.wardId != null;
    return DefaultTabController(
      length: 2,
      initialIndex: widget.offRollFamilies ? 1 : 0,
      child: Scaffold(
        backgroundColor: OrgColors.background,
        appBar: AppBar(
          backgroundColor: OrgColors.background,
          surfaceTintColor: Colors.transparent,
          title: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: Pal.serif(size: 21)),
          bottom: isWard && s != null && s.total == 0
              ? null
              : TabBar(
                  labelColor: OrgColors.brandRed,
                  indicatorColor: OrgColors.brandRed,
                  unselectedLabelColor: OrgColors.muted,
                  labelStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                  tabs: [
                    Tab(text: tr(s == null ? 'Voters' : 'Voters (${s.total})')),
                    Tab(text: tr(s == null ? 'Families' : 'Families (${s.households})')),
                  ],
                ),
        ),
        body: s == null
            ? Center(
                child: _summaryFailed
                    ? const EmptyHint(icon: Icons.cloud_off_rounded, message: 'Could not load voters. Go back and try again.')
                    : const CircularProgressIndicator(color: OrgColors.brandRed),
              )
            : isWard && s.total == 0
                ? _WardNotLoaded(wardId: widget.scope.wardId!)
                : TabBarView(
                    children: [
                      _VotersTab(
                        scope: widget.scope,
                        filter: widget.filter,
                        summary: s,
                        revision: _votersRevision,
                        onChanged: () {
                          _loadSummary();
                          _familiesRevision.value++;
                        },
                      ),
                      _FamiliesTab(
                        scope: widget.scope,
                        offRoll: widget.offRollFamilies,
                        revision: _familiesRevision,
                        onChanged: () {
                          _loadSummary();
                          _votersRevision.value++;
                        },
                      ),
                    ],
                  ),
      ),
    );
  }
}

// ------------------------------------------------------------------ voters

class _VotersTab extends StatefulWidget {
  const _VotersTab({
    required this.scope,
    required this.filter,
    required this.summary,
    required this.revision,
    required this.onChanged,
  });

  final VoterScope scope;
  final VoterFilter filter;
  final VoterSummary summary;
  final ValueNotifier<int> revision;
  final VoidCallback onChanged;

  @override
  State<_VotersTab> createState() => _VotersTabState();
}

class _VotersTabState extends State<_VotersTab> with AutomaticKeepAliveClientMixin {
  static final _latin = RegExp('[A-Za-z]');
  late VoterFilter _filter = widget.filter;
  final _search = TextEditingController();
  final List<Voter> _voters = [];
  int _total = 0;
  bool _loading = false;
  bool _failed = false;
  Timer? _debounce;
  int _request = 0;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    widget.revision.addListener(_reload);
    _reload();
  }

  @override
  void dispose() {
    widget.revision.removeListener(_reload);
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    final req = ++_request;
    setState(() {
      _loading = true;
      _failed = false;
      _voters.clear();
      _total = 0;
    });
    try {
      final page = await VoterData.list(widget.scope, _filter);
      if (!mounted || req != _request) return;
      setState(() {
        _voters.addAll(page);
        _total = page.isEmpty ? 0 : page.first.total;
        _loading = false;
      });
    } catch (_) {
      if (mounted && req == _request) {
        setState(() {
          _failed = true;
          _loading = false;
        });
      }
    }
  }

  Future<void> _more() async {
    if (_loading) return;
    final req = _request;
    setState(() => _loading = true);
    try {
      final page = await VoterData.list(widget.scope, _filter, offset: _voters.length);
      if (!mounted || req != _request) return;
      setState(() {
        _voters.addAll(page);
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _setFilter(VoterFilter f, {bool debounce = false}) {
    _filter = f;
    _debounce?.cancel();
    if (debounce) {
      _debounce = Timer(const Duration(milliseconds: 400), _reload);
      setState(() {});
    } else {
      _reload();
    }
  }

  Future<void> _open(int i) async {
    final changed = await VoterUpdateScreen.open(context, List.of(_voters), i, onSaved: (v) {
      final at = _voters.indexWhere((x) => x.id == v.id);
      if (at >= 0 && mounted) setState(() => _voters[at] = v);
    });
    if (changed) widget.onChanged();
  }

  Future<void> _openFilters() async {
    final f = await showOrgSheet<VoterFilter>(context, _FilterSheet(filter: _filter));
    if (f != null) _setFilter(f);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return RefreshIndicator(
      color: OrgColors.brandRed,
      onRefresh: () async {
        widget.onChanged();
        await _reload();
      },
      child: ListView.builder(
        padding: EdgeInsets.fromLTRB(16, 12, 16, 32 + MediaQuery.paddingOf(context).bottom),
        itemCount: _voters.length + 2,
        itemBuilder: (context, i) {
          if (i == 0) return _header();
          if (i == _voters.length + 1) return _footer();
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: VoterTile(
              voter: _voters[i - 1],
              showBooth: widget.scope.partId == null,
              showEnglish: _latin.hasMatch(_filter.search),
              onTap: () => _open(i - 1),
            ),
          );
        },
      ),
    );
  }

  Widget _header() {
    final s = widget.summary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _search,
          onChanged: (v) => _setFilter(_filter.copyWith(search: v), debounce: true),
          decoration: orgInput('Search in English or Malayalam',
                  hint: 'Name, house, voter ID, serial or phone', icon: Icons.search_rounded)
              .copyWith(
            suffixIcon: _search.text.isEmpty
                ? null
                : IconButton(
                    tooltip: tr('Clear'),
                    icon: const Icon(Icons.close_rounded, color: OrgColors.muted),
                    onPressed: () {
                      _search.clear();
                      _setFilter(_filter.copyWith(search: ''));
                    },
                  ),
          ),
        ),
        const SizedBox(height: 10),
        _QuickFilters(summary: s, filter: _filter, onChanged: _setFilter, onMore: _openFilters),
        const SizedBox(height: 12),
        _ProgressCard(
          summary: s,
          leaning: VoterLeaning.parse(_filter.leaning),
          onLeaning: (l) => _setFilter(_filter.copyWith(leaning: _filter.leaning == l.db ? null : l.db)),
        ),
        const SizedBox(height: 10),
        if (!_failed && !(_loading && _voters.isEmpty))
          Row(
            children: [
              Expanded(
                child: Text(
                  _filter.isEmpty ? '$_total voters' : '$_total of ${s.total} voters',
                  style: const TextStyle(color: OrgColors.muted, fontSize: 13, fontWeight: FontWeight.w600),
                ),
              ),
              if (!_filter.isEmpty)
                TextButton(
                  onPressed: () {
                    _search.clear();
                    _setFilter(const VoterFilter());
                  },
                  style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                  child: const Text('Clear filters', style: TextStyle(color: OrgColors.brandRed)),
                ),
            ],
          ),
        const SizedBox(height: 6),
      ],
    );
  }

  Widget _footer() {
    if (_failed) {
      return OrgCard(
        onTap: _reload,
        child: const EmptyHint(icon: Icons.cloud_off_rounded, message: 'Could not load voters. Tap to try again.'),
      );
    }
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: SkeletonList(),
      );
    }
    if (_voters.isEmpty) {
      return EmptyHint(
        icon: Icons.person_search_rounded,
        message: _filter.updated == false && _filter.count == 1 && _filter.search.isEmpty
            ? 'Everyone here is visited. Well done!'
            : 'No voters match.',
      );
    }
    if (_voters.length < _total) {
      return OutlinedButton(
        onPressed: _more,
        style: orgOutlinedButton,
        child: Text('Show more (${_total - _voters.length} left)'),
      );
    }
    return const SizedBox.shrink();
  }
}

/// How many are visited, and how they lean once somebody is marked. Tap a
/// leaning to see only those voters.
class _ProgressCard extends StatelessWidget {
  const _ProgressCard({required this.summary, required this.leaning, required this.onLeaning});

  final VoterSummary summary;
  final VoterLeaning? leaning;
  final ValueChanged<VoterLeaning> onLeaning;

  @override
  Widget build(BuildContext context) {
    final s = summary;
    return OrgCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          UpdateProgress(done: s.updated, total: s.total, compact: true),
          if (s.assessed > 0) ...[
            const SizedBox(height: 14),
            LeaningBar(counts: s.leanings, onTap: onLeaning, selected: leaning),
          ] else if (GeoRepository.instance.canUpdateVoters) ...[
            const SizedBox(height: 8),
            const Text('Tap a voter to note what you learn on a house visit.',
                style: TextStyle(color: OrgColors.muted, fontSize: 12.5)),
          ],
        ],
      ),
    );
  }
}

/// One row: "Filters" for everything, then the lists people ask for most,
/// with how many are in each. An empty list has no chip.
class _QuickFilters extends StatelessWidget {
  const _QuickFilters({required this.summary, required this.filter, required this.onChanged, required this.onMore});

  final VoterSummary summary;
  final VoterFilter filter;
  final ValueChanged<VoterFilter> onChanged;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    final f = filter;
    final s = summary;
    final chips = <(String, IconData, int, bool, VoterFilter)>[
      (
        'Not visited',
        Icons.door_front_door_outlined,
        s.total - s.updated,
        f.updated == false,
        f.copyWith(updated: f.updated == false ? null : false),
      ),
      for (final n in [VoterNeed.followUp, VoterNeed.transport, VoterNeed.homeVote])
        (n.label, n.icon, s.needs[n] ?? 0, f.need == n.db, f.copyWith(need: f.need == n.db ? null : n.db)),
      (
        VoterStatus.abroad.label,
        VoterStatus.abroad.icon,
        s.statuses[VoterStatus.abroad] ?? 0,
        f.status == VoterStatus.abroad.db,
        f.copyWith(status: f.status == VoterStatus.abroad.db ? null : VoterStatus.abroad.db),
      ),
      (
        'Age 18–21',
        Icons.person_add_alt_rounded,
        s.firstTime,
        f.ageMin == 18 && f.ageMax == 21,
        f.ageMin == 18 && f.ageMax == 21
            ? f.copyWith(ageMin: null, ageMax: null)
            : f.copyWith(ageMin: 18, ageMax: 21),
      ),
      (
        'Age 60+',
        Icons.elderly_rounded,
        s.seniors,
        f.ageMin == 60 && f.ageMax == null,
        f.ageMin == 60 && f.ageMax == null
            ? f.copyWith(ageMin: null, ageMax: null)
            : f.copyWith(ageMin: 60, ageMax: null),
      ),
    ];
    return SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          SoftChip(
            label: f.count > 0 ? 'Filters (${f.count})' : 'Filters',
            icon: Icons.tune_rounded,
            color: OrgColors.text,
            selected: f.count > 0,
            onTap: onMore,
          ),
          for (final (label, icon, n, on, next) in chips)
            if (n > 0 || on)
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: SoftChip(
                  label: '${tr(label)} · ${voterNum(n)}',
                  icon: icon,
                  selected: on,
                  onTap: () => onChanged(next),
                ),
              ),
        ],
      ),
    );
  }
}

/// All filters in one sheet. Returns the new filter, or null if closed.
class _FilterSheet extends StatefulWidget {
  const _FilterSheet({required this.filter});

  final VoterFilter filter;

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late VoterFilter _f = widget.filter;

  static const _ages = <String, (int?, int?)>{
    'Any age': (null, null),
    '18–21': (18, 21),
    '22–35': (22, 35),
    '36–59': (36, 59),
    '60+': (60, null),
    '85+': (85, null),
  };

  void _set(VoterFilter f) => setState(() => _f = f);

  Widget _row(List<Widget> chips) => Wrap(spacing: 8, runSpacing: 8, children: chips);

  @override
  Widget build(BuildContext context) {
    final f = _f;
    return OrgSheet(
      title: 'Filter voters',
      subtitle: 'Combine as many as you need.',
      children: [
        const SmallHeading('House visit'),
        _row([
          SoftChip(label: 'Any', selected: f.updated == null, onTap: () => _set(f.copyWith(updated: null))),
          SoftChip(label: 'Visited', icon: Icons.check_circle_outline_rounded, selected: f.updated == true,
              onTap: () => _set(f.copyWith(updated: true))),
          SoftChip(label: 'Not visited', icon: Icons.pending_actions_rounded, selected: f.updated == false,
              onTap: () => _set(f.copyWith(updated: false))),
        ]),
        const SmallHeading('Political leaning'),
        _row([
          SoftChip(label: 'Any', selected: f.leaning == null, onTap: () => _set(f.copyWith(leaning: null))),
          SoftChip(label: 'Not marked', selected: f.leaning == 'none', onTap: () => _set(f.copyWith(leaning: 'none'))),
          for (final l in VoterLeaning.values)
            SoftChip(label: l.label, dot: l.color, color: l.color, selected: f.leaning == l.db,
                onTap: () => _set(f.copyWith(leaning: l.db))),
        ]),
        const SmallHeading('Where they are now'),
        _row([
          SoftChip(label: 'Any', selected: f.status == null, onTap: () => _set(f.copyWith(status: null))),
          SoftChip(label: 'Living here', icon: Icons.home_outlined, selected: f.status == 'none',
              onTap: () => _set(f.copyWith(status: 'none'))),
          // Two groups in one, as opened from the State and district pages.
          if (f.status == 'moved') SoftChip(label: 'Moved away', selected: true, onTap: () => _set(f.copyWith(status: null))),
          if (f.status == 'not_here')
            SoftChip(label: 'Abroad or away', selected: true, onTap: () => _set(f.copyWith(status: null))),
          for (final s in VoterStatus.values)
            SoftChip(label: s.label, icon: s.icon, color: OrgColors.warning, selected: f.status == s.db,
                onTap: () => _set(f.copyWith(status: s.db))),
        ]),
        const SmallHeading('Needs'),
        _row([
          SoftChip(label: 'Any', selected: f.need == null, onTap: () => _set(f.copyWith(need: null))),
          for (final n in VoterNeed.values)
            SoftChip(label: n.label, icon: n.icon, color: OrgColors.info, selected: f.need == n.db,
                onTap: () => _set(f.copyWith(need: n.db))),
        ]),
        const SmallHeading('Gender'),
        _row([
          SoftChip(label: 'Everyone', selected: f.gender == null, onTap: () => _set(f.copyWith(gender: null))),
          SoftChip(label: 'Men', selected: f.gender == 'male', onTap: () => _set(f.copyWith(gender: 'male'))),
          SoftChip(label: 'Women', selected: f.gender == 'female', onTap: () => _set(f.copyWith(gender: 'female'))),
        ]),
        const SmallHeading('Age'),
        _row([
          for (final e in _ages.entries)
            SoftChip(
              label: e.key,
              selected: (f.ageMin, f.ageMax) == e.value,
              onTap: () => _set(f.copyWith(ageMin: e.value.$1, ageMax: e.value.$2)),
            ),
        ]),
        const SmallHeading('More'),
        _row([
          SoftChip(
            label: 'Overseas section of the roll',
            icon: Icons.public_rounded,
            selected: f.overseasOnly,
            onTap: () => _set(f.copyWith(overseasOnly: !f.overseasOnly)),
          ),
          SoftChip(
            label: 'Has a phone number',
            icon: Icons.call_outlined,
            selected: f.hasPhone == true,
            onTap: () => _set(f.copyWith(hasPhone: f.hasPhone == true ? null : true)),
          ),
        ]),
        const SizedBox(height: 22),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => _set(f.cleared()),
                style: orgOutlinedButton,
                child: const Text('Clear all'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: FilledButton(
                onPressed: () => Navigator.of(context).pop(_f),
                style: orgFilledButton,
                child: const Text('Show voters'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- families

enum _FamilyView { all, toCheck, notStarted, partly, done, visitAgain, offRoll, maybeOnRoll }

class _FamiliesTab extends StatefulWidget {
  const _FamiliesTab({required this.scope, required this.offRoll, required this.revision, required this.onChanged});

  final bool offRoll;

  final VoterScope scope;
  final ValueNotifier<int> revision;
  final VoidCallback onChanged;

  @override
  State<_FamiliesTab> createState() => _FamiliesTabState();
}

class _FamiliesTabState extends State<_FamiliesTab> with AutomaticKeepAliveClientMixin {
  List<VoterHousehold>? _houses;
  bool _failed = false;
  String _search = '';
  late _FamilyView _view = widget.offRoll ? _FamilyView.offRoll : _FamilyView.all;
  Timer? _debounce;
  int _request = 0;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    widget.revision.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    widget.revision.removeListener(_load);
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final req = ++_request;
    setState(() => _failed = false);
    try {
      final h = await VoterData.households(widget.scope, search: _search);
      if (mounted && req == _request) setState(() => _houses = h);
    } catch (_) {
      if (mounted && req == _request) setState(() => _failed = true);
    }
  }

  int _countOf(_FamilyView v) => _houses?.where((h) => _in(v, h)).length ?? 0;

  bool _in(_FamilyView view, VoterHousehold h) => switch (view) {
        _FamilyView.all => true,
        _FamilyView.toCheck => !h.isChecked,
        _FamilyView.notStarted => h.members > 0 && h.updated == 0,
        _FamilyView.partly => h.updated > 0 && !h.allUpdated,
        _FamilyView.done => h.allUpdated,
        _FamilyView.visitAgain => h.followUp > 0,
        _FamilyView.offRoll => h.others > 0,
        _FamilyView.maybeOnRoll => h.maybeOnRoll > 0,
      };

  Future<void> _open(VoterHousehold h) async {
    final changed = await FamilyScreen.open(context, widget.scope, h);
    if (changed) {
      _load();
      widget.onChanged();
    }
  }

  bool get _canChange => GeoRepository.instance.canUpdateVoters;

  Future<void> _addFamily() async {
    if (await addFamilyByHand(context, widget.scope) && mounted) {
      _load();
      widget.onChanged();
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final houses = _houses;
    final maybe = houses?.where((h) => h.maybeOnRoll > 0).length ?? 0;
    final shown = houses?.where((h) => _in(_view, h)).toList();
    return RefreshIndicator(
      color: OrgColors.brandRed,
      onRefresh: _load,
      child: ListView(
        padding: EdgeInsets.fromLTRB(16, 12, 16, 32 + MediaQuery.paddingOf(context).bottom),
        children: [
          if (maybe > 0 && _view != _FamilyView.maybeOnRoll) ...[
            OrgCard(
              onTap: () => setState(() => _view = _FamilyView.maybeOnRoll),
              borderColor: OrgColors.success.withValues(alpha: 0.5),
              child: Row(
                children: [
                  const Icon(Icons.how_to_reg_rounded, color: OrgColors.success),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                        maybe == 1
                            ? 'Someone you added may now be on the roll. Check the family.'
                            : 'People you added may now be on the roll. Check $maybe families.',
                        style: const TextStyle(color: OrgColors.text, fontSize: 13, fontWeight: FontWeight.w600)),
                  ),
                  const Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          TextField(
            onChanged: (v) {
              _search = v;
              _debounce?.cancel();
              _debounce = Timer(const Duration(milliseconds: 400), _load);
            },
            autocorrect: false,
            enableSuggestions: false,
            decoration: orgInput('Search in English or Malayalam', hint: 'House name or a member\'s name', icon: Icons.search_rounded),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final (view, label) in const [
                  (_FamilyView.all, 'All'),
                  (_FamilyView.notStarted, 'Not visited'),
                  (_FamilyView.partly, 'Partly done'),
                  (_FamilyView.done, 'Done'),
                  (_FamilyView.visitAgain, 'Visit again'),
                  (_FamilyView.toCheck, 'Family to check'),
                  (_FamilyView.offRoll, 'Not on the roll'),
                  (_FamilyView.maybeOnRoll, 'Now on the roll?'),
                ])
                  if (_countOf(view) case final n when n > 0 || view == _view)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: SoftChip(
                        label: '${view == _FamilyView.done ? trAs(label, 'list') : tr(label)} · ${voterNum(n)}',
                        selected: _view == view,
                        onTap: () => setState(() => _view = view),
                      ),
                    ),
              ],
            ),
          ),
          if (_view == _FamilyView.toCheck)
            const GeoNote('Families start as a guess from the house number and name on the roll. '
                'Open a family to add people, move someone to another family, or mark it as correct. '
                'Families checked by us stay as they are when a newer roll is loaded.'),
          const SizedBox(height: 8),
          if (_failed)
            OrgCard(onTap: _load, child: const EmptyHint(icon: Icons.cloud_off_rounded, message: 'Could not load. Tap to try again.'))
          else if (shown == null)
            const Padding(
              padding: EdgeInsets.all(24),
              child: SkeletonList(),
            )
          else if (shown.isEmpty)
            OrgCard(
              onTap: _canChange ? _addFamily : null,
              child: EmptyHint(
                icon: _canChange ? Icons.add_home_outlined : Icons.search_off_rounded,
                message: _canChange ? 'No families match. Tap to add a family.' : 'No families match.',
              ),
            )
          else ...[
            Row(
              children: [
                Expanded(
                  child: Text('${shown.length} families', style: const TextStyle(color: OrgColors.muted, fontSize: 13)),
                ),
                if (_canChange)
                  TextButton.icon(
                    onPressed: _addFamily,
                    icon: const Icon(Icons.add_home_outlined, size: 19),
                    label: const Text('Add a family'),
                    style: TextButton.styleFrom(foregroundColor: OrgColors.brandRed),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            for (final h in shown)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _FamilyTile(house: h, showBooth: widget.scope.partId == null, onTap: () => _open(h)),
              ),
          ],
        ],
      ),
    );
  }
}

class _FamilyTile extends StatelessWidget {
  const _FamilyTile({required this.house, required this.showBooth, required this.onTap});

  final VoterHousehold house;
  final bool showBooth;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final h = house;
    final color = h.allUpdated
        ? OrgColors.success
        : h.updated > 0
            ? OrgColors.warning
            : OrgColors.brandRed;
    return OrgCard(
      onTap: onTap,
      child: Row(
        children: [
          SizedBox(
            width: 44,
            height: 44,
            child: Stack(
              alignment: Alignment.center,
              children: [
                CircularProgressIndicator(
                  value: h.members == 0 ? 0 : h.updated / h.members,
                  strokeWidth: 3.5,
                  backgroundColor: OrgColors.line,
                  color: color,
                ),
                h.allUpdated
                    ? const Icon(Icons.check_rounded, color: OrgColors.success, size: 22)
                    : h.members == 0
                        ? const Icon(Icons.home_outlined, color: OrgColors.info, size: 22)
                        : Text('${h.members}', style: TextStyle(color: color, fontSize: 15, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(h.label,
                          style: const TextStyle(color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w600)),
                    ),
                    if (h.isChecked) ...[
                      const SizedBox(width: 6),
                      const FamilyCheckPill(checked: true, compact: true),
                    ],
                  ],
                ),
                if (h.memberNames.isNotEmpty)
                  Text(h.memberNames,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: OrgColors.text, fontSize: 12.5)),
                if (h.keyName != null || h.influencerCount > 0) ...[
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 5,
                    runSpacing: 4,
                    children: [
                      if (h.keyName != null) _Mini(color: const Color(0xFFB7832F), text: '★ ${h.keyName}'),
                      if (h.influencerCount > 0)
                        _Mini(color: OrgColors.brandRed, text: 'Can influence', count: h.influencerCount),
                    ],
                  ),
                ],
                const SizedBox(height: 2),
                Text(
                  [
                    if (showBooth) 'Booth ${h.partNumber}',
                    if (h.members == 0) 'Nobody on the roll' else ...[
                      '${h.members} voters',
                      '${h.updated} of ${h.members} visited',
                    ],
                  ].join(' · '),
                  style: const TextStyle(color: OrgColors.muted, fontSize: 12),
                ),
                if (h.withUs + h.undecided + h.against + h.followUp + h.firstTime + h.others > 0) ...[
                  const SizedBox(height: 5),
                  Wrap(
                    spacing: 5,
                    runSpacing: 4,
                    children: [
                      if (h.withUs > 0) _Mini(color: VoterLeaning.supporter.color, text: 'With us', count: h.withUs),
                      if (h.undecided > 0) _Mini(color: VoterLeaning.undecided.color, text: 'Undecided', count: h.undecided),
                      if (h.against > 0) _Mini(color: VoterLeaning.opposed.color, text: 'Against', count: h.against),
                      if (h.followUp > 0) const _Mini(color: OrgColors.brandRed, text: 'Visit again'),
                      if (h.firstTime > 0) _Mini(color: OrgColors.success, text: 'First-time', count: h.firstTime),
                      if (h.others > 0) _Mini(color: OrgColors.info, text: 'Not on the roll', count: h.others),
                      if (h.maybeOnRoll > 0) const _Mini(color: OrgColors.success, text: 'Now on the roll?'),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
        ],
      ),
    );
  }
}

class _Mini extends StatelessWidget {
  const _Mini({required this.color, required this.text, this.count});

  final Color color;
  final String text;
  final int? count;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(20)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(text, style: TextStyle(color: color, fontSize: 10.5, fontWeight: FontWeight.w600)),
            if (count != null) Text(' $count', style: TextStyle(color: color, fontSize: 10.5, fontWeight: FontWeight.w600)),
          ],
        ),
      );
}

/// Ward chosen, but no voter has a ward yet: explain and offer the booths.
class _WardNotLoaded extends StatelessWidget {
  const _WardNotLoaded({required this.wardId});

  final String wardId;

  @override
  Widget build(BuildContext context) {
    final repo = GeoRepository.instance;
    final links = repo.linksOfWard(wardId);
    return ListView(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.paddingOf(context).bottom),
      children: [
        const EmptyHint(
          icon: Icons.how_to_vote_outlined,
          message: AppFeatures.rollUpload
              ? 'The exact ward-wise list comes from the State Election Commission ward roll. '
                  'Upload that roll to see this ward\'s voters.'
              : 'The exact ward-wise list comes from the State Election Commission ward roll. It is not added yet.',
        ),
        if (links.isNotEmpty) ...[
          const OrgSectionTitle('Booths linked to this ward'),
          const GeoNote('Until then, open the whole booth. A booth can include voters of other wards.'),
          const SizedBox(height: 6),
          for (final m in links)
            if (repo.part(m.partId) case final p?)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: OrgCard(
                  onTap: () => Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
                    builder: (_) => VoterListScreen(scope: VoterScope.booth(p.id), title: 'Booth ${p.partNumber} voters'),
                  )),
                  child: Row(
                    children: [
                      TextPill(text: 'Booth ${p.partNumber}', color: OrgColors.info),
                      const SizedBox(width: 8),
                      Expanded(child: Text(p.title, style: const TextStyle(fontWeight: FontWeight.w600))),
                      GeoStatusPill(m.status),
                    ],
                  ),
                ),
              ),
        ],
      ],
    );
  }
}
