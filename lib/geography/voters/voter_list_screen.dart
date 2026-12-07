import 'dart:async';

import 'package:flutter/material.dart' hide Text;

import '../../l10n/l10n.dart';
import '../../organisation/org_ui.dart';
import '../../organisation/widgets/form_widgets.dart';
import '../geo_repository.dart';
import '../geo_ui.dart';
import 'voter_data.dart';

/// Voter list for a booth, a whole panchayat or a ward, with a Families tab.
/// Only people with a booths & wards role for this area (and the State
/// office) get here; the database checks again and logs every list.
class VoterListScreen extends StatefulWidget {
  const VoterListScreen({super.key, required this.scope, required this.title});

  final VoterScope scope;
  final String title;

  @override
  State<VoterListScreen> createState() => _VoterListScreenState();
}

class _VoterListScreenState extends State<VoterListScreen> {
  VoterSummary? _summary;
  bool _summaryFailed = false;

  @override
  void initState() {
    super.initState();
    _loadSummary();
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
      child: Scaffold(
        backgroundColor: OrgColors.background,
        appBar: AppBar(
          backgroundColor: OrgColors.background,
          surfaceTintColor: Colors.transparent,
          title: Text(widget.title, style: const TextStyle(fontWeight: FontWeight.w800)),
          bottom: isWard && s != null && s.total == 0
              ? null
              : const TabBar(
                  labelColor: OrgColors.brandRed,
                  indicatorColor: OrgColors.brandRed,
                  unselectedLabelColor: OrgColors.muted,
                  tabs: [Tab(text: 'Voters'), Tab(text: 'Families')],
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
                      _VotersTab(scope: widget.scope, summary: s, onChanged: _loadSummary),
                      _FamiliesTab(scope: widget.scope),
                    ],
                  ),
      ),
    );
  }
}

class _SummaryStrip extends StatelessWidget {
  const _SummaryStrip({required this.summary});

  final VoterSummary summary;

  @override
  Widget build(BuildContext context) {
    Widget cell(String v, String label, Color c) => Expanded(
          child: Column(
            children: [
              Text(v, style: TextStyle(color: c, fontSize: 18, fontWeight: FontWeight.w800)),
              Text(label, textAlign: TextAlign.center, style: const TextStyle(color: OrgColors.muted, fontSize: 10.5)),
            ],
          ),
        );
    return OrgCard(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
      child: Row(
        children: [
          cell('${summary.total}', 'Voters', OrgColors.brandRed),
          cell('${summary.men}', 'Men', OrgColors.info),
          cell('${summary.women}', 'Women', const Color(0xFF9E2F6E)),
          cell('${summary.firstTime}', 'Age 18–21', OrgColors.success),
          cell('${summary.overseas}', 'Overseas', OrgColors.warning),
          cell('${summary.households}', 'Families', OrgColors.text),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ voters

class _VotersTab extends StatefulWidget {
  const _VotersTab({required this.scope, required this.summary, required this.onChanged});

  final VoterScope scope;
  final VoterSummary summary;
  final VoidCallback onChanged;

  @override
  State<_VotersTab> createState() => _VotersTabState();
}

class _VotersTabState extends State<_VotersTab> with AutomaticKeepAliveClientMixin {
  VoterFilter _filter = const VoterFilter();
  final List<Voter> _voters = [];
  int _total = 0;
  bool _loading = false;
  bool _failed = false;
  Timer? _debounce;
  int _request = 0;

  static const _ages = <String, (int?, int?)>{
    'Any age': (null, null),
    '18–21': (18, 21),
    '22–35': (22, 35),
    '36–59': (36, 59),
    '60+': (60, null),
  };

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _debounce?.cancel();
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
      if (mounted && req == _request) setState(() => _failed = true);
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

  String get _ageKey =>
      _ages.entries.firstWhere((e) => e.value == (_filter.ageMin, _filter.ageMax), orElse: () => _ages.entries.first).key;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return RefreshIndicator(
      color: OrgColors.brandRed,
      onRefresh: _reload,
      child: ListView.builder(
        padding: EdgeInsets.fromLTRB(16, 12, 16, 32 + MediaQuery.paddingOf(context).bottom),
        itemCount: _voters.length + 2,
        itemBuilder: (context, i) {
          if (i == 0) return _filters();
          if (i == _voters.length + 1) return _footer();
          final v = _voters[i - 1];
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: VoterTile(
              voter: v,
              showBooth: widget.scope.partId == null,
              onSaved: () {
                _reload();
                widget.onChanged();
              },
            ),
          );
        },
      ),
    );
  }

  Widget _filters() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SummaryStrip(summary: widget.summary),
        const SizedBox(height: 12),
        TextField(
          onChanged: (v) => _setFilter(_filter.copyWith(search: v), debounce: true),
          decoration: orgInput('Name, house, voter ID or serial number', icon: Icons.search_rounded),
        ),
        const SizedBox(height: 10),
        PillChoice(
          options: const ['Everyone', 'Men', 'Women'],
          value: switch (_filter.gender) { 'male' => 'Men', 'female' => 'Women', _ => 'Everyone' },
          onChanged: (v) => _setFilter(_filter.copyWith(gender: switch (v) { 'Men' => 'male', 'Women' => 'female', _ => null })),
        ),
        const SizedBox(height: 8),
        PillChoice(
          options: _ages.keys.toList(),
          value: _ageKey,
          onChanged: (v) => _setFilter(_filter.copyWith(ageMin: _ages[v]!.$1, ageMax: _ages[v]!.$2)),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilterChip(
              label: const Text('Overseas voters'),
              selected: _filter.overseasOnly,
              onSelected: (on) => _setFilter(_filter.copyWith(overseasOnly: on)),
            ),
            _StatusFilter(
              value: _filter.status,
              onChanged: (v) => _setFilter(_filter.copyWith(status: v)),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (!_failed && !(_loading && _voters.isEmpty))
          Text(
            _filter.isEmpty ? '$_total voters' : '$_total match',
            style: const TextStyle(color: OrgColors.muted, fontSize: 13),
          ),
        const SizedBox(height: 8),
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
        child: Center(child: CircularProgressIndicator(color: OrgColors.brandRed)),
      );
    }
    if (_voters.isEmpty) return const EmptyHint(icon: Icons.person_search_rounded, message: 'No voters match.');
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

class _StatusFilter extends StatelessWidget {
  const _StatusFilter({required this.value, required this.onChanged});

  final String? value;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final label = value == null
        ? 'Any status'
        : value == 'none'
            ? 'Not marked'
            : VoterStatus.parse(value)?.label ?? 'Status';
    return PopupMenuButton<String>(
      onSelected: (v) => onChanged(v == 'any' ? null : v),
      itemBuilder: (_) => [
        PopupMenuItem(value: 'any', child: Text(tr('Any status'))),
        PopupMenuItem(value: 'none', child: Text(tr('Not marked'))),
        for (final s in VoterStatus.values) PopupMenuItem(value: s.db, child: Text(tr(s.label))),
      ],
      child: Chip(
        avatar: const Icon(Icons.flag_outlined, size: 18),
        label: Text(label),
        backgroundColor: value == null ? null : OrgColors.brandRed.withValues(alpha: 0.1),
      ),
    );
  }
}

/// One voter row; tap for details and field notes.
class VoterTile extends StatelessWidget {
  const VoterTile({super.key, required this.voter, required this.onSaved, this.showBooth = false});

  final Voter voter;
  final VoidCallback onSaved;
  final bool showBooth;

  @override
  Widget build(BuildContext context) {
    final v = voter;
    return OrgCard(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      onTap: () => showOrgSheet<bool>(context, _VoterSheet(voter: v)).then((saved) {
        if (saved == true) onSaved();
      }),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 44,
            child: Column(
              children: [
                Text('${v.serial}', style: const TextStyle(color: OrgColors.brandRed, fontSize: 15, fontWeight: FontWeight.w800)),
                if (showBooth) Text('B ${v.partNumber}', style: const TextStyle(color: OrgColors.muted, fontSize: 10.5)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(v.name, style: const TextStyle(color: OrgColors.text, fontSize: 15, fontWeight: FontWeight.w700)),
                if (v.relationName != null)
                  Text('${tr(v.relationLabel)}: ${v.relationName}',
                      style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
                if (v.house != null)
                  Text(v.house!, style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('${v.age ?? '–'} ${v.genderShort}',
                  style: const TextStyle(color: OrgColors.text, fontSize: 13, fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              if (v.status != null) TextPill(text: v.status!.label, color: OrgColors.warning),
              if (v.isOverseas && v.status == null) const TextPill(text: 'Overseas', color: OrgColors.info),
            ],
          ),
        ],
      ),
    );
  }
}

class _VoterSheet extends StatefulWidget {
  const _VoterSheet({required this.voter});

  final Voter voter;

  @override
  State<_VoterSheet> createState() => _VoterSheetState();
}

class _VoterSheetState extends State<_VoterSheet> {
  late VoterStatus? _status = widget.voter.status;
  late final _employment = TextEditingController(text: widget.voter.employment ?? '');
  late final _remark = TextEditingController(text: widget.voter.remark);
  bool _saving = false;

  @override
  void dispose() {
    _employment.dispose();
    _remark.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await VoterData.setNote(widget.voter.id, status: _status, employment: _employment.text, remark: _remark.text);
      if (!mounted) return;
      Navigator.of(context).pop(true);
      showOrgSnack(context, 'Saved.');
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showOrgSnack(context, geoErrorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.voter;
    return OrgSheet(
      title: v.name,
      subtitle: 'Booth ${v.partNumber} · Serial ${v.serial}',
      children: [
        OrgCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              GeoFact(v.relationLabel, v.relationName),
              GeoFact('House', v.house),
              GeoFact('Age / gender', '${v.age ?? '–'} · ${switch (v.gender) { 'male' => tr('Man'), 'female' => tr('Woman'), 'third_gender' => tr('Third gender'), _ => '' }}'),
              GeoFact('Voter ID', v.epic),
              GeoFact('Section', v.section == 999 ? 'Overseas electors' : '${v.section}'),
              GeoFact('Family', v.householdLabel),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const Text('Field notes', style: TextStyle(color: OrgColors.text, fontSize: 15, fontWeight: FontWeight.w800)),
        const GeoNote('Seen only by booths & wards admins for this area. Every change is recorded.',
            icon: Icons.lock_outline_rounded),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ChoiceChip(
              label: const Text('No status'),
              selected: _status == null,
              onSelected: (_) => setState(() => _status = null),
            ),
            for (final s in VoterStatus.values)
              ChoiceChip(
                label: Text(s.label),
                selected: _status == s,
                onSelected: (_) => setState(() => _status = s),
              ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(controller: _employment, decoration: orgInput('Employment (optional)', icon: Icons.work_outline_rounded)),
        const SizedBox(height: 12),
        TextField(
          controller: _remark,
          minLines: 2,
          maxLines: 4,
          decoration: orgInput('Remark', icon: Icons.notes_rounded),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _saving ? null : _save,
          style: orgFilledButton,
          child: Text(_saving ? 'Saving…' : 'Save'),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- families

class _FamiliesTab extends StatefulWidget {
  const _FamiliesTab({required this.scope});

  final VoterScope scope;

  @override
  State<_FamiliesTab> createState() => _FamiliesTabState();
}

class _FamiliesTabState extends State<_FamiliesTab> with AutomaticKeepAliveClientMixin {
  List<VoterHousehold>? _houses;
  bool _failed = false;
  String _search = '';
  Timer? _debounce;
  int _request = 0;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final req = ++_request;
    setState(() {
      _houses = null;
      _failed = false;
    });
    try {
      final h = await VoterData.households(widget.scope, search: _search);
      if (mounted && req == _request) setState(() => _houses = h);
    } catch (_) {
      if (mounted && req == _request) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final houses = _houses;
    return ListView(
      padding: EdgeInsets.fromLTRB(16, 12, 16, 32 + MediaQuery.paddingOf(context).bottom),
      children: [
        TextField(
          onChanged: (v) {
            _search = v;
            _debounce?.cancel();
            _debounce = Timer(const Duration(milliseconds: 400), _load);
          },
          decoration: orgInput('House name or a member\'s name', icon: Icons.search_rounded),
        ),
        const GeoNote('Families are grouped from the house number and name on the roll. '
            'It is a close guess, not an official household list.'),
        const SizedBox(height: 8),
        if (_failed)
          OrgCard(onTap: _load, child: const EmptyHint(icon: Icons.cloud_off_rounded, message: 'Could not load. Tap to try again.'))
        else if (houses == null)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator(color: OrgColors.brandRed)),
          )
        else if (houses.isEmpty)
          const EmptyHint(icon: Icons.home_outlined, message: 'No families match.')
        else ...[
          Text('${houses.length} families', style: const TextStyle(color: OrgColors.muted, fontSize: 13)),
          const SizedBox(height: 8),
          for (final h in houses)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: OrgCard(
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => _FamilyScreen(scope: widget.scope, house: h),
                )),
                child: Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: OrgColors.brandRed.withValues(alpha: 0.09)),
                      child: Text('${h.members}',
                          style: const TextStyle(color: OrgColors.brandRed, fontSize: 16, fontWeight: FontWeight.w800)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(h.label, style: const TextStyle(color: OrgColors.text, fontSize: 14.5, fontWeight: FontWeight.w700)),
                          const SizedBox(height: 2),
                          Text(
                            [
                              if (widget.scope.partId == null) 'Booth ${h.partNumber}',
                              '${h.men} men · ${h.women} women',
                              if (h.firstTime > 0) '${h.firstTime} aged 18–21',
                            ].join(' · '),
                            style: const TextStyle(color: OrgColors.muted, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
                  ],
                ),
              ),
            ),
        ],
      ],
    );
  }
}

class _FamilyScreen extends StatefulWidget {
  const _FamilyScreen({required this.scope, required this.house});

  final VoterScope scope;
  final VoterHousehold house;

  @override
  State<_FamilyScreen> createState() => _FamilyScreenState();
}

class _FamilyScreenState extends State<_FamilyScreen> {
  List<Voter>? _members;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list = await VoterData.list(widget.scope, VoterFilter(householdId: widget.house.id));
      if (mounted) setState(() => _members = list);
    } catch (_) {
      if (mounted) setState(() => _members = const []);
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = _members;
    return GeoPage(
      title: widget.house.label,
      children: [
        GeoNote('Booth ${widget.house.partNumber} · ${widget.house.members} voters at this house (grouped from the roll).'),
        const SizedBox(height: 6),
        if (m == null)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator(color: OrgColors.brandRed)),
          )
        else
          for (final v in m)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: VoterTile(voter: v, onSaved: _load),
            ),
      ],
    );
  }
}

/// Ward chosen, but no voter has a ward yet: explain and offer the booths.
class _WardNotLoaded extends StatelessWidget {
  const _WardNotLoaded({required this.wardId});

  final String wardId;

  @override
  Widget build(BuildContext context) {
    final repo = GeoRepository.instance;
    final ward = repo.ward(wardId);
    final links = repo.linksOfWard(wardId);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const EmptyHint(
          icon: Icons.how_to_vote_outlined,
          message: 'The exact ward-wise list comes from the State Election Commission ward roll. '
              'Upload that roll to see this ward\'s voters.',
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
                      Expanded(child: Text(p.title, style: const TextStyle(fontWeight: FontWeight.w700))),
                      GeoStatusPill(m.status),
                    ],
                  ),
                ),
              ),
        ],
        if (ward != null) const SizedBox(height: 8),
      ],
    );
  }
}
