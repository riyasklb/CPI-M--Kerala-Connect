import 'package:flutter/material.dart' hide Text;

import '../../l10n/l10n.dart';
import '../../organisation/org_ui.dart';
import '../geo_repository.dart';
import '../geo_ui.dart';
import 'roll_upload_screen.dart';
import 'voter_data.dart';
import 'voter_field_map.dart' show fieldNumber;
import 'voter_list_screen.dart';
import 'voter_widgets.dart';

/// One panchayat's voters, for the person who looks after it.
///
/// One path, no side trips: the panchayat's numbers, "All voters", then
/// either its booths or its wards, then the voters. Adding voters is one
/// button at the bottom.
///
/// Booth = Election Commission polling booth (Assembly roll, where the voter
/// lists come from). Ward = panchayat ward (State Election Commission roll).
class PanchayatVotersScreen extends StatefulWidget {
  const PanchayatVotersScreen({super.key, required this.localBodyId, required this.name});

  /// Null: booths not yet placed in a panchayat.
  final String? localBodyId;
  final String name;

  @override
  State<PanchayatVotersScreen> createState() => _PanchayatVotersScreenState();
}

enum _View { booths, wards }

class _PanchayatVotersScreenState extends State<PanchayatVotersScreen> {
  List<BoothOverview>? _booths;
  List<WardOverview> _wards = const [];
  bool _failed = false;
  _View _view = _View.booths;
  String _query = '';

  /// Wards show only once a ward roll has given voters a ward. Until then
  /// the page is booths only, so there is nothing empty to tap.
  bool get _hasWardLists => _wards.any((w) => w.total > 0);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await Future.wait([VoterOverviewData.booths(), VoterOverviewData.wards()]);
      if (!mounted) return;
      setState(() {
        _booths = [
          for (final b in r[0] as List<BoothOverview>)
            if (b.localBodyId == widget.localBodyId) b,
        ]..sort((a, b) => a.partNumber.compareTo(b.partNumber));
        _wards = [
          for (final w in r[1] as List<WardOverview>)
            if (w.localBodyId == widget.localBodyId) w,
        ]..sort((a, b) => a.number.compareTo(b.number));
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

  void _openAll() {
    final id = widget.localBodyId;
    if (id == null) return;
    _push(VoterListScreen(scope: VoterScope.localBody(id), title: '${widget.name} voters'));
  }

  void _openBooth(BoothOverview b) =>
      _push(VoterListScreen(scope: VoterScope.booth(b.partId), title: 'Booth ${b.partNumber} voters'));

  void _openWard(WardOverview w) =>
      _push(VoterListScreen(scope: VoterScope.ward(w.wardId), title: 'Ward ${w.number} voters'));

  @override
  Widget build(BuildContext context) {
    final booths = _booths;
    return Scaffold(
      backgroundColor: OrgColors.background,
      appBar: AppBar(
        backgroundColor: OrgColors.background,
        surfaceTintColor: Colors.transparent,
        title: Text(widget.name, style: const TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: RefreshIndicator(
        color: OrgColors.brandRed,
        onRefresh: _load,
        child: ListView(
          padding: EdgeInsets.fromLTRB(16, 4, 16, 40 + MediaQuery.paddingOf(context).bottom),
          children: [
            if (booths == null && !_failed)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 60),
                child: Center(child: CircularProgressIndicator(color: OrgColors.brandRed)),
              )
            else if (booths == null)
              OrgCard(
                onTap: _load,
                child: const EmptyHint(icon: Icons.cloud_off_rounded, message: 'Could not load voters. Tap to try again.'),
              )
            else ...[
              _Summary(name: widget.name, localBodyId: widget.localBodyId, booths: booths),
              const SizedBox(height: 12),
              if (widget.localBodyId != null && booths.isNotEmpty)
                FilledButton.icon(
                  onPressed: _openAll,
                  style: orgFilledButton,
                  icon: const Icon(Icons.groups_rounded),
                  label: Text('All ${widget.name} voters'),
                ),
              if (widget.localBodyId != null && booths.isNotEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: GeoNote('Search, filter and families for the whole panchayat.',
                      icon: Icons.search_rounded),
                ),
              const SizedBox(height: 18),
              if (widget.localBodyId != null && _hasWardLists)
                _Switch(
                  view: _view,
                  booths: booths.length,
                  wards: _wards.length,
                  onChanged: (v) => setState(() {
                    _view = v;
                    _query = '';
                  }),
                ),
              const SizedBox(height: 10),
              if (_view == _View.booths || widget.localBodyId == null || !_hasWardLists)
                ..._boothList(booths)
              else
                ..._wardList(),
              const SizedBox(height: 22),
              _AddVotersCard(onTap: () => _push(const RollUploadScreen())),
            ],
          ],
        ),
      ),
    );
  }

  Widget _search(String hint) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
          onChanged: (v) => setState(() => _query = v),
          decoration: orgInput(hint, icon: Icons.search_rounded),
        ),
      );

  List<Widget> _boothList(List<BoothOverview> booths) {
    final q = _query.trim().toLowerCase();
    final shown = booths
        .where((b) => q.isEmpty || '${b.partNumber}' == q || (b.stationName ?? '').toLowerCase().contains(q))
        .toList();
    return [
      const GeoNote('Booth: Election Commission polling booth. Voter lists are added booth by booth.'),
      const SizedBox(height: 6),
      if (booths.length > 8) _search('Find a booth by number or school'),
      if (booths.isEmpty)
        const EmptyHint(
          icon: Icons.how_to_vote_outlined,
          message: 'No voter lists here yet. Use "Add voters" below.',
        )
      else if (shown.isEmpty)
        const EmptyHint(icon: Icons.search_off_rounded, message: 'No booths match.')
      else
        for (final b in shown)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _BoothRow(booth: b, onTap: () => _openBooth(b)),
          ),
    ];
  }

  List<Widget> _wardList() {
    final loaded = _wards.where((w) => w.total > 0).toList();
    final q = _query.trim().toLowerCase();
    final shown = loaded
        .where((w) => q.isEmpty || '${w.number}' == q || (w.name ?? '').toLowerCase().contains(q))
        .toList();
    return [
      const GeoNote('Ward: panchayat ward, from the State Election Commission ward roll.'),
      const SizedBox(height: 6),
      if (loaded.isEmpty)
        OrgCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Row(
                children: [
                  Icon(Icons.holiday_village_outlined, color: OrgColors.brandRed),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text('Ward lists are not added yet',
                        style: TextStyle(color: OrgColors.text, fontSize: 15, fontWeight: FontWeight.w800)),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                _wards.isEmpty
                    ? 'Ward-wise voters appear here once the ward roll is added. Until then, work booth by booth.'
                    : '${widget.name} has ${_wards.length} wards. Ward-wise voters appear here once the '
                        'ward roll is added. Until then, work booth by booth.',
                style: const TextStyle(color: OrgColors.muted, fontSize: 13, height: 1.45),
              ),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => setState(() => _view = _View.booths),
                  icon: const Icon(Icons.how_to_vote_rounded, size: 18),
                  label: const Text('Go to booths'),
                  style: TextButton.styleFrom(foregroundColor: OrgColors.brandRed),
                ),
              ),
            ],
          ),
        )
      else ...[
        if (loaded.length > 8) _search('Find a ward by name or number'),
        if (shown.isEmpty)
          const EmptyHint(icon: Icons.search_off_rounded, message: 'No wards match.')
        else
          for (final w in shown)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _WardRow(ward: w, onTap: () => _openWard(w)),
            ),
        if (loaded.length < _wards.length)
          GeoNote('${_wards.length - loaded.length} more wards appear once their ward roll is added.'),
      ],
    ];
  }
}

/// Name, constituency and the numbers that matter.
class _Summary extends StatelessWidget {
  const _Summary({required this.name, required this.localBodyId, required this.booths});

  final String name;
  final String? localBodyId;
  final List<BoothOverview> booths;

  @override
  Widget build(BuildContext context) {
    final t = OverviewTotals(booths);
    final repo = GeoRepository.instance;
    final lb = repo.localBody(localBodyId);
    final acs = localBodyId == null
        ? booths.map((b) => '${b.acNumber} ${b.acName}').toSet().join(', ')
        : repo.constituenciesOf(localBodyId!).map((a) => a.label).join(', ');
    Widget stat(String value, String label) => Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(value, style: const TextStyle(color: OrgColors.text, fontSize: 20, fontWeight: FontWeight.w800)),
              Text(label, style: const TextStyle(color: OrgColors.muted, fontSize: 11.5)),
            ],
          ),
        );
    return OrgCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            [
              if (lb != null) lb.bodyType,
              if (acs.isNotEmpty) '$acs constituency',
            ].join(' · '),
            style: const TextStyle(color: OrgColors.muted, fontSize: 12.5),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              stat(fieldNumber(t.total), 'Voters'),
              stat('${t.booths}', 'Booths'),
              stat(fieldNumber(t.households), 'Families'),
            ],
          ),
          if (t.total > 0) ...[
            const SizedBox(height: 12),
            UpdateProgress(done: t.updated, total: t.total),
          ],
        ],
      ),
    );
  }
}

/// Booths | Wards.
class _Switch extends StatelessWidget {
  const _Switch({required this.view, required this.booths, required this.wards, required this.onChanged});

  final _View view;
  final int booths;
  final int wards;
  final ValueChanged<_View> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget tab(_View v, IconData icon, String label) {
      final on = v == view;
      return Expanded(
        child: Material(
          color: on ? OrgColors.brandRed : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => onChanged(v),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 11),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 18, color: on ? Colors.white : OrgColors.muted),
                  const SizedBox(width: 6),
                  Text(label,
                      style: TextStyle(
                        color: on ? Colors.white : OrgColors.text,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      )),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: OrgColors.cardTop,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: OrgColors.line),
      ),
      child: Row(
        children: [
          tab(_View.booths, Icons.how_to_vote_rounded, 'By booth ($booths)'),
          const SizedBox(width: 4),
          tab(_View.wards, Icons.holiday_village_rounded, 'By ward ($wards)'),
        ],
      ),
    );
  }
}

class _BoothRow extends StatelessWidget {
  const _BoothRow({required this.booth, required this.onTap});

  final BoothOverview booth;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final b = booth;
    return OrgCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: OrgColors.brandRed.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text('${b.partNumber}',
                    style: const TextStyle(color: OrgColors.brandRed, fontSize: 16, fontWeight: FontWeight.w900)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(b.stationName ?? 'Booth ${b.partNumber}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w700)),
                    Text(
                      [
                        'Booth ${b.partNumber}',
                        '${fieldNumber(b.total)} voters',
                        if (b.lastUpdate != null) tr(voterDay(b.lastUpdate!)),
                      ].join(' · '),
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
        ],
      ),
    );
  }
}

class _WardRow extends StatelessWidget {
  const _WardRow({required this.ward, required this.onTap});

  final WardOverview ward;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final w = ward;
    return OrgCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: OrgColors.brandRed.withValues(alpha: 0.08),
                ),
                child: Text('${w.number}',
                    style: const TextStyle(color: OrgColors.brandRed, fontSize: 16, fontWeight: FontWeight.w900)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(w.name ?? 'Ward ${w.number}',
                        style: const TextStyle(color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w700)),
                    Text('Ward ${w.number} · ${fieldNumber(w.total)} voters',
                        style: const TextStyle(color: OrgColors.muted, fontSize: 12)),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
            ],
          ),
          const SizedBox(height: 10),
          UpdateProgress(done: w.updated, total: w.total, compact: true),
        ],
      ),
    );
  }
}

/// The one way to add or refresh voter lists.
class _AddVotersCard extends StatelessWidget {
  const _AddVotersCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return OrgCard(
      onTap: onTap,
      borderColor: OrgColors.brandRed.withValues(alpha: 0.35),
      child: const Row(
        children: [
          Icon(Icons.upload_file_rounded, color: OrgColors.brandRed),
          SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Add voters',
                    style: TextStyle(color: OrgColors.text, fontSize: 15.5, fontWeight: FontWeight.w800)),
                Text('Upload roll PDFs. New booths appear here once loaded.',
                    style: TextStyle(color: OrgColors.muted, fontSize: 12.5)),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
        ],
      ),
    );
  }
}
