import 'dart:async';

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;
import 'package:flutter/services.dart';

import '../../home/party_style.dart';
import '../../l10n/l10n.dart';
import '../../organisation/org_ui.dart';
import '../../organisation/widgets/skeleton.dart';
import '../geo_ui.dart';
import 'branch_data.dart';
import 'voter_widgets.dart';

// Houses to branches: pick each booth's main branch with one tap, then only
// where a booth is shared, send some house numbers (or single houses) to
// another branch.

const Color branchBlue = OrgColors.info;

String _errorText(Object e) {
  final t = e.toString();
  if (t.contains('cannot link houses')) return 'You cannot link houses to branches in this booth.';
  if (t.contains('Check the house numbers')) return 'Check the house numbers.';
  return geoErrorText(e);
}

/// All booths of one panchayat (or, with none given, of the secretary's
/// committee) and the branch each one is in.
class BranchLinksScreen extends StatefulWidget {
  const BranchLinksScreen({super.key, required this.localBodyId, required this.name});

  final String? localBodyId;
  final String name;

  @override
  State<BranchLinksScreen> createState() => _BranchLinksScreenState();
}

class _BranchLinksScreenState extends State<BranchLinksScreen> {
  List<BranchSlice>? _slices;
  List<BranchOption> _options = const [];
  bool _failed = false;
  String? _saving;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_failed) setState(() => _failed = false);
    try {
      final slices = BranchLinks.overview(widget.localBodyId);
      final options = BranchLinks.options(widget.localBodyId);
      final s = await slices;
      final o = await options;
      if (!mounted) return;
      setState(() {
        _slices = s;
        _options = o;
      });
    } catch (e) {
      debugPrint('branch links: $e');
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _pickMain(String partId) async {
    final pick = await pickBranch(context, _options, title: 'Main branch of this booth');
    final branch = pick?.branch;
    if (branch == null || !mounted) return;
    setState(() => _saving = partId);
    try {
      await BranchLinks.setRule(partId, branch.id);
      if (mounted) showOrgSnack(context, 'Saved.');
    } catch (e) {
      if (mounted) showOrgSnack(context, _errorText(e));
    }
    if (!mounted) return;
    await _load();
    if (mounted) setState(() => _saving = null);
  }

  Future<void> _open(BranchSlice booth) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => BoothBranchesScreen(
        partId: booth.partId,
        partNumber: booth.partNumber,
        stationName: booth.stationName,
        options: _options,
      ),
    ));
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final slices = _slices;
    final byBooth = <String, List<BranchSlice>>{};
    for (final s in slices ?? const <BranchSlice>[]) {
      byBooth.putIfAbsent(s.partId, () => []).add(s);
    }
    final left = byBooth.values.where((b) => b.any((s) => s.branchId == null)).length;
    return GeoPage(
      title: 'Houses to branches',
      children: [
        Text(widget.name, style: const TextStyle(color: OrgColors.muted, fontSize: 13)),
        const SizedBox(height: 4),
        const GeoNote('Choose the main branch of each booth. If a booth is shared between branches, '
            'open it and send some house numbers to the other branch.'),
        const SizedBox(height: 8),
        if (_failed)
          OrgCard(
            onTap: _load,
            child: const EmptyHint(icon: Icons.cloud_off_rounded, message: 'Could not load. Tap to try again.'),
          )
        else if (slices == null)
          const SkeletonList()
        else if (byBooth.isEmpty)
          const EmptyHint(icon: Icons.how_to_vote_outlined, message: 'No voter lists here yet')
        else if (_options.isEmpty)
          const OrgCard(
            child: EmptyHint(
              icon: Icons.account_tree_outlined,
              message: 'No party branches are set up in this district yet. Add them on the Party tab first.',
            ),
          )
        else ...[
          if (left > 0)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Align(
                alignment: Alignment.centerLeft,
                child: TextPill(
                    text: left == 1 ? '1 booth still to link' : '$left booths still to link',
                    color: OrgColors.brandRed),
              ),
            ),
          for (final b in byBooth.values)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _BoothLinkCard(
                slices: b,
                saving: _saving == b.first.partId,
                onOpen: () => _open(b.first),
                onPickMain: () => _pickMain(b.first.partId),
              ),
            ),
        ],
      ],
    );
  }
}

class _BoothLinkCard extends StatelessWidget {
  const _BoothLinkCard({
    required this.slices,
    required this.saving,
    required this.onOpen,
    required this.onPickMain,
  });

  final List<BranchSlice> slices;
  final bool saving;
  final VoidCallback onOpen;
  final VoidCallback onPickMain;

  @override
  Widget build(BuildContext context) {
    final b = slices.first;
    final linked = slices.where((s) => s.branchId != null).toList();
    final none = slices.where((s) => s.branchId == null).fold(0, (a, s) => a + s.voters);
    final voters = slices.fold(0, (a, s) => a + s.voters);
    final untouched = linked.isEmpty;
    return OrgCard(
      onTap: untouched ? (b.canLink && !saving ? onPickMain : null) : onOpen,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 46,
            height: 46,
            alignment: Alignment.center,
            decoration: BoxDecoration(gradient: OrgColors.header, borderRadius: BorderRadius.circular(13)),
            child: m.Text('${b.partNumber}',
                style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(b.stationName ?? 'Booth ${b.partNumber}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w600, height: 1.3)),
                const SizedBox(height: 2),
                Text('${voterNum(voters)} voters', style: const TextStyle(color: OrgColors.muted, fontSize: 12)),
                const SizedBox(height: 8),
                if (untouched)
                  Row(
                    children: [
                      Icon(Icons.add_link_rounded, size: 18, color: b.canLink ? OrgColors.brandRed : OrgColors.muted),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(b.canLink ? 'Choose main branch' : 'Not linked yet',
                            style: TextStyle(
                                color: b.canLink ? OrgColors.brandRed : OrgColors.muted,
                                fontSize: 13,
                                fontWeight: FontWeight.w600)),
                      ),
                    ],
                  )
                else
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final s in linked)
                        TextPill(text: '${s.branchName} · ${voterNum(s.voters)}', color: branchBlue),
                      if (none > 0) TextPill(text: 'No branch · ${voterNum(none)}', color: OrgColors.brandRed),
                    ],
                  ),
              ],
            ),
          ),
          if (saving)
            const Padding(
              padding: EdgeInsets.all(8),
              child: SizedBox(
                  width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: OrgColors.brandRed)),
            )
          else if (!untouched || b.canLink)
            const Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
        ],
      ),
    );
  }
}

// -------------------------------------------------------------- one booth

class BoothBranchesScreen extends StatefulWidget {
  const BoothBranchesScreen({
    super.key,
    required this.partId,
    required this.partNumber,
    required this.stationName,
    required this.options,
    this.showMain = true,
  });

  final String partId;
  final int partNumber;
  final String? stationName;
  final List<BranchOption> options;

  /// False from the booth page: branches pick the booth themselves there, so
  /// only house numbers are shown here.
  final bool showMain;

  @override
  State<BoothBranchesScreen> createState() => _BoothBranchesScreenState();
}

class _BoothBranchesScreenState extends State<BoothBranchesScreen> {
  BranchBooth? _booth;
  bool _failed = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_failed) setState(() => _failed = false);
    try {
      final b = await BranchLinks.booth(widget.partId);
      if (mounted) setState(() => _booth = b);
    } catch (e) {
      debugPrint('branch booth: $e');
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _run(Future<void> Function() save, String done) async {
    setState(() => _busy = true);
    try {
      await save();
      if (mounted) showOrgSnack(context, done);
    } catch (e) {
      if (mounted) showOrgSnack(context, _errorText(e));
    }
    await _load();
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _pickMain() async {
    final pick = await pickBranch(context, widget.options,
        title: 'Main branch of this booth', selected: _booth?.main?.branchId);
    final branch = pick?.branch;
    if (branch == null || !mounted) return;
    await _run(() => BranchLinks.setRule(widget.partId, branch.id), 'Saved.');
  }

  Future<void> _addNumbers() async {
    final saved = await showOrgSheet<bool>(
      context,
      _NumbersSheet(partId: widget.partId, booth: _booth!, options: widget.options),
    );
    if (saved == true && mounted) {
      showOrgSnack(context, 'Saved.');
      _load();
    }
  }

  Future<void> _remove(BranchRule r) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove these house numbers?'),
        content: const Text('These houses go back to the branch their street gives.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(backgroundColor: OrgColors.brandRed),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) await _run(() => BranchLinks.removeRule(r.id), 'Removed.');
  }

  Future<void> _houses(BranchHouseShow show) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => BranchHousesScreen(
        partId: widget.partId,
        partNumber: widget.partNumber,
        options: widget.options,
        canLink: _booth?.canLink ?? false,
        show: show,
      ),
    ));
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final b = _booth;
    return GeoPage(
      title: 'Booth ${widget.partNumber}',
      children: [
        if (widget.stationName != null)
          Text(widget.stationName!, style: const TextStyle(color: OrgColors.muted, fontSize: 13, height: 1.35)),
        const SizedBox(height: 12),
        if (_busy) const LinearProgressIndicator(minHeight: 2, color: OrgColors.brandRed),
        if (_failed)
          OrgCard(
            onTap: _load,
            child: const EmptyHint(icon: Icons.cloud_off_rounded, message: 'Could not load. Tap to try again.'),
          )
        else if (b == null)
          const SkeletonList(count: 4)
        else
          AbsorbPointer(absorbing: _busy, child: _body(b)),
      ],
    );
  }

  Widget _body(BranchBooth b) {
    final main = b.main;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.showMain) ...[
        const OrgSectionTitle('Main branch'),
        const SizedBox(height: 8),
        OrgCard(
          onTap: b.canLink ? _pickMain : null,
          borderColor: main == null ? OrgColors.brandRed.withValues(alpha: 0.35) : null,
          child: Row(
            children: [
              const Icon(Icons.account_tree_rounded, color: OrgColors.brandRed),
              const SizedBox(width: 12),
              Expanded(
                child: Text(main?.branchName ?? 'Choose main branch',
                    style: const TextStyle(color: OrgColors.text, fontSize: 15, fontWeight: FontWeight.w600)),
              ),
              if (b.canLink)
                Text(main == null ? 'Choose' : 'Change',
                    style: const TextStyle(color: OrgColors.brandRed, fontSize: 13, fontWeight: FontWeight.w600)),
            ],
          ),
        ),
        const GeoNote('Every house in this booth goes here, except the ones you send to another branch below.'),
        ],
        if (main != null || b.others.isNotEmpty) ...[
          const SizedBox(height: 14),
          const OrgSectionTitle('Houses in another branch'),
          const SizedBox(height: 8),
          for (final r in b.others)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: OrgCard(
                padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(r.label,
                              style: const TextStyle(
                                  color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w600)),
                          const SizedBox(height: 4),
                          TextPill(text: r.branchName, color: branchBlue),
                        ],
                      ),
                    ),
                    if (b.canLink)
                      IconButton(
                        tooltip: tr('Remove'),
                        onPressed: () => _remove(r),
                        icon: const Icon(Icons.close_rounded, color: OrgColors.muted),
                      ),
                  ],
                ),
              ),
            ),
          if (b.canLink)
            OutlinedButton.icon(
              onPressed: _addNumbers,
              style: orgOutlinedButton,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Send house numbers to another branch'),
            )
          else if (b.others.isEmpty)
            const Text('None. The whole booth is in one branch.',
                style: TextStyle(color: OrgColors.muted, fontSize: 13)),
        ],
        if (b.check > 0) ...[
          const SizedBox(height: 14),
          OrgCard(
            onTap: () => _houses(BranchHouseShow.check),
            borderColor: OrgColors.warning.withValues(alpha: 0.4),
            child: Row(
              children: [
                const Icon(Icons.fact_check_outlined, color: OrgColors.warning),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${voterNum(b.check)} families have no house number',
                          style: const TextStyle(color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 2),
                      const Text('They are in the main branch for now. Check them and move the ones that belong elsewhere.',
                          style: TextStyle(color: OrgColors.muted, fontSize: 12.5, height: 1.35)),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
              ],
            ),
          ),
        ],
        if (b.branches.isNotEmpty) ...[
          const SizedBox(height: 20),
          const OrgSectionTitle('Voters in each branch'),
          const SizedBox(height: 8),
          OrgCard(
            child: Column(
              children: [
                for (final x in b.branches)
                  _ShareRow(name: x.name, voters: x.voters, families: x.families, total: b.voters, color: branchBlue),
                if (b.none > 0)
                  _ShareRow(
                    name: 'No branch yet',
                    voters: b.voters - b.branches.fold(0, (a, x) => a + x.voters),
                    families: b.none,
                    total: b.voters,
                    color: OrgColors.brandRed,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => _houses(BranchHouseShow.all),
            style: orgOutlinedButton,
            icon: const Icon(Icons.home_work_outlined),
            label: Text(b.canLink ? 'See houses, move one by hand' : 'See houses'),
          ),
        ],
      ],
    );
  }
}

class _ShareRow extends StatelessWidget {
  const _ShareRow({
    required this.name,
    required this.voters,
    required this.families,
    required this.total,
    required this.color,
  });

  final String name;
  final int voters;
  final int families;
  final int total;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(name,
                      style: const TextStyle(color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w600)),
                ),
                Text('${voterNum(voters)} voters · ${voterNum(families)} families',
                    style: const TextStyle(color: OrgColors.muted, fontSize: 12)),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: total == 0 ? 0 : voters / total,
                minHeight: 6,
                backgroundColor: OrgColors.line,
                color: color,
              ),
            ),
          ],
        ),
      );
}

// ------------------------------------------------------- house numbers sheet

/// House numbers from–to (or every house with one first part) → a branch.
class _NumbersSheet extends StatefulWidget {
  const _NumbersSheet({required this.partId, required this.booth, required this.options});

  final String partId;
  final BranchBooth booth;
  final List<BranchOption> options;

  @override
  State<_NumbersSheet> createState() => _NumbersSheetState();
}

class _NumbersSheetState extends State<_NumbersSheet> {
  final _from = TextEditingController();
  final _to = TextEditingController();
  int? _prefix;
  BranchOption? _branch;
  ({int families, int voters})? _preview;
  Timer? _debounce;
  int _request = 0;
  bool _saving = false;

  @override
  void dispose() {
    _debounce?.cancel();
    _from.dispose();
    _to.dispose();
    super.dispose();
  }

  int? get _f => int.tryParse(_from.text);
  int? get _t => int.tryParse(_to.text) ?? _f;

  /// Numbers make sense, or a first part alone was chosen.
  bool get _valid => _from.text.isEmpty && _to.text.isEmpty
      ? _prefix != null
      : _f != null && _f! > 0 && _t! >= _f!;

  void _changed() {
    _debounce?.cancel();
    final req = ++_request;
    setState(() => _preview = null);
    if (!_valid) return;
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      try {
        final p = await BranchLinks.preview(widget.partId, prefix: _prefix, from: _f, to: _f == null ? null : _t);
        if (mounted && req == _request) setState(() => _preview = p);
      } catch (_) {
        // The count is a help only; saving checks again.
      }
    });
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await BranchLinks.setRule(widget.partId, _branch!.id, prefix: _prefix, from: _f, to: _f == null ? null : _t);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showOrgSnack(context, _errorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final seen = widget.booth.prefixes.where((p) => p.prefix == _prefix).firstOrNull;
    Widget number(TextEditingController c, String label) => Expanded(
          child: TextField(
            controller: c,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(5)],
            onChanged: (_) => _changed(),
            decoration: orgInput(label),
          ),
        );
    return OrgSheet(
      title: 'House numbers',
      subtitle: 'These houses go to another branch',
      children: [
        if (widget.booth.prefixes.isNotEmpty) ...[
          const Text('First part of the number',
              style: TextStyle(color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w600)),
          const SizedBox(height: 2),
          const Text('In 12/400, the first part is 12. It is usually the ward.',
              style: TextStyle(color: OrgColors.muted, fontSize: 12.5)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              SoftChip(
                label: 'Any',
                selected: _prefix == null,
                onTap: () {
                  _prefix = null;
                  _changed();
                },
              ),
              for (final p in widget.booth.prefixes)
                SoftChip(
                  label: '${p.prefix}/',
                  selected: _prefix == p.prefix,
                  onTap: () {
                    _prefix = p.prefix;
                    _changed();
                  },
                ),
            ],
          ),
          const SizedBox(height: 16),
        ],
        Row(children: [number(_from, 'From number'), const SizedBox(width: 10), number(_to, 'To number')]),
        if (seen != null)
          GeoNote(seen.min == null
              ? 'Leave the numbers empty to send all houses starting ${seen.prefix}/.'
              : 'Numbers on the roll: ${seen.prefix}/${seen.min} to ${seen.prefix}/${seen.max}. '
                  'Leave empty to send all of them.'),
        const SizedBox(height: 12),
        PickerField(
          icon: Icons.account_tree_outlined,
          label: 'Branch',
          value: tr(_branch?.name ?? 'Choose a branch'),
          onTap: () async {
            final pick = await pickBranch(context, [
              for (final o in widget.options)
                if (o.id != widget.booth.main?.branchId) o,
            ], title: 'Choose a branch', selected: _branch?.id);
            if (pick?.branch != null && mounted) setState(() => _branch = pick!.branch);
          },
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 22,
          child: _preview == null
              ? null
              : Text(
                  _preview!.voters == 0
                      ? 'No houses on the roll match these numbers.'
                      : '${voterNum(_preview!.families)} families, ${voterNum(_preview!.voters)} voters',
                  style: TextStyle(
                    color: _preview!.voters == 0 ? OrgColors.brandRed : OrgColors.success,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
        ),
        const SizedBox(height: 8),
        FilledButton(
          onPressed: _valid && _branch != null && !_saving && _preview?.voters != 0 ? _save : null,
          style: orgFilledButton,
          child: Text(_saving ? 'Saving…' : 'Save'),
        ),
      ],
    );
  }
}

// ------------------------------------------------------------ houses by hand

/// Families of a booth with their branch; pick some and move them.
class BranchHousesScreen extends StatefulWidget {
  const BranchHousesScreen({
    super.key,
    required this.partId,
    required this.partNumber,
    this.options,
    required this.canLink,
    this.show = BranchHouseShow.all,
    this.holder,
    this.given = false,
  });

  final String partId;
  final int partNumber;

  /// Null: the branches of the district, read when a house is given.
  final List<BranchOption>? options;
  final bool canLink;
  final BranchHouseShow show;

  /// The branch that has the booth: the page then only gives houses to another
  /// branch and takes them back. [given]: starts with those given already.
  final ({String id, String name, int voters, int houses})? holder;
  final bool given;

  @override
  State<BranchHousesScreen> createState() => _BranchHousesScreenState();
}

class _BranchHousesScreenState extends State<BranchHousesScreen> {
  late BranchHouseShow _show = widget.given ? BranchHouseShow.given : widget.show;
  late List<BranchOption>? _options = widget.options;
  final _search = TextEditingController();
  final List<BranchHouse> _houses = [];
  final Set<String> _picked = {};
  Timer? _debounce;
  int _request = 0;
  int _total = 0;
  bool _loading = true;
  bool _failed = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    _debounce?.cancel();
    setState(() {
      _houses.clear();
      _picked.clear();
      _total = 0;
    });
    await _page();
  }

  Future<void> _page() async {
    final req = ++_request;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final page = await BranchLinks.houses(widget.partId, _show, search: _search.text, offset: _houses.length);
      if (!mounted || req != _request) return;
      setState(() {
        _houses.addAll(page);
        if (page.isNotEmpty) _total = page.first.total;
        _loading = false;
      });
    } catch (e) {
      debugPrint('branch houses: $e');
      if (mounted && req == _request) {
        setState(() {
          _loading = false;
          _failed = true;
        });
      }
    }
  }

  Future<void> _move() async {
    final ids = _picked.toList();
    final holder = widget.holder;
    if (_options == null) {
      setState(() => _saving = true);
      try {
        final all = await BranchLinks.options(null);
        _options = [for (final o in all) if (o.id != holder?.id) o];
      } catch (e) {
        if (mounted) showOrgSnack(context, _errorText(e));
      }
      if (!mounted) return;
      setState(() => _saving = false);
      if (_options == null) return;
    }
    final pick = await pickBranch(
      context,
      _options!,
      title: holder == null ? 'Move to which branch?' : 'Which branch are they in?',
      undo: _houses.any((h) => h.byHand && _picked.contains(h.familyId)),
      undoTo: holder?.name,
    );
    if (pick == null || !mounted) return;
    setState(() => _saving = true);
    try {
      await BranchLinks.setHouses(ids, pick.branch?.id);
      if (!mounted) return;
      final to = pick.branch?.name ?? holder?.name;
      showOrgSnack(
          context, holder == null ? 'Saved.' : '${ids.length} ${tr(ids.length == 1 ? 'house is now with' : 'houses are now with')} ${tr(to!)}');
      setState(() => _saving = false);
      await _reload();
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showOrgSnack(context, _errorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final all = _houses.isNotEmpty && _picked.length == _houses.length;
    final giving = widget.holder != null;
    final people = _houses.where((h) => _picked.contains(h.familyId)).fold(0, (a, h) => a + h.members);
    return Scaffold(
      backgroundColor: OrgColors.background,
      appBar: AppBar(
        backgroundColor: OrgColors.background,
        surfaceTintColor: Colors.transparent,
        title: Text(giving ? 'Houses of another branch' : 'Booth ${widget.partNumber} houses', style: Pal.serif(size: 21)),
        actions: [
          // The whole booth is never given house by house.
          if (widget.canLink && _houses.isNotEmpty && !giving)
            TextButton(
              onPressed: () => setState(() {
                if (all) {
                  _picked.clear();
                } else {
                  _picked.addAll(_houses.map((h) => h.familyId));
                }
              }),
              child: Text(all ? 'Clear' : 'Select all',
                  style: const TextStyle(color: OrgColors.brandRed, fontWeight: FontWeight.w600)),
            ),
        ],
      ),
      bottomNavigationBar: _picked.isEmpty
          ? null
          : SafeArea(
              minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: FilledButton.icon(
                onPressed: _saving ? null : _move,
                style: orgFilledButton,
                icon: const Icon(Icons.account_tree_rounded),
                label: Text(_saving
                    ? 'Please wait…'
                    : giving
                        ? '${_picked.length} ${tr(_picked.length == 1 ? 'house' : 'houses')}, $people ${tr(people == 1 ? 'voter' : 'voters')}: ${tr('choose branch')}'
                        : _picked.length == 1
                            ? 'Move 1 house to…'
                            : 'Move ${_picked.length} houses to…'),
              ),
            ),
      body: ListView.builder(
        padding: EdgeInsets.fromLTRB(16, 4, 16, 32 + MediaQuery.paddingOf(context).bottom),
        itemCount: _houses.length + 2,
        itemBuilder: (context, i) {
          if (i == 0) return _header();
          if (i == _houses.length + 1) return _footer();
          final h = _houses[i - 1];
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _HouseRow(
              house: h,
              picked: widget.canLink ? _picked.contains(h.familyId) : null,
              holder: widget.holder?.id,
              onTap: !widget.canLink || _saving
                  ? null
                  : () => setState(() {
                        if (!_picked.remove(h.familyId)) _picked.add(h.familyId);
                      }),
            ),
          );
        },
      ),
    );
  }

  Widget _header() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.holder != null)
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: Text('Find the people who belong to another branch, tick their houses, then choose that branch.',
                  style: TextStyle(color: OrgColors.muted, fontSize: 13.5, height: 1.4)),
            ),
          TextField(
            controller: _search,
            onChanged: (_) {
              _debounce?.cancel();
              _debounce = Timer(const Duration(milliseconds: 400), _reload);
            },
            autocorrect: false,
            enableSuggestions: false,
            decoration: orgInput('Name, house or serial number', icon: Icons.search_rounded),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final s in widget.holder != null
                  ? const [BranchHouseShow.all, BranchHouseShow.given]
                  : const [BranchHouseShow.all, BranchHouseShow.check, BranchHouseShow.none])
                SoftChip(
                  label: s.label,
                  selected: _show == s,
                  onTap: () {
                    if (_show == s) return;
                    _show = s;
                    _reload();
                  },
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (_total > 0)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text('${voterNum(_total)} ${tr(_total == 1 ? 'house' : 'houses')}',
                  style: const TextStyle(color: OrgColors.muted, fontSize: 13, fontWeight: FontWeight.w600)),
            ),
        ],
      );

  Widget _footer() {
    if (_failed) {
      return OrgCard(
        onTap: _page,
        child: const EmptyHint(icon: Icons.cloud_off_rounded, message: 'Could not load. Tap to try again.'),
      );
    }
    if (_loading) return const SkeletonList(count: 4);
    if (_houses.isEmpty) {
      return EmptyHint(
        icon: Icons.task_alt_rounded,
        message: _search.text.trim().isNotEmpty
            ? 'No houses match.'
            : _show == BranchHouseShow.given
                ? 'Every house is with the branch that has the booth.'
                : 'Nothing left to check here.',
      );
    }
    if (_houses.length >= _total) return const SizedBox.shrink();
    return TextButton(
      onPressed: _page,
      child: const Text('Show more', style: TextStyle(color: OrgColors.brandRed, fontWeight: FontWeight.w600)),
    );
  }
}

class _HouseRow extends StatelessWidget {
  const _HouseRow({required this.house, required this.picked, required this.onTap, this.holder});

  final BranchHouse house;

  /// With this branch nothing is said: it is what one expects.
  final String? holder;

  /// Null: the person can look but not move houses.
  final bool? picked;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final h = house;
    return OrgCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      borderColor: picked == true ? OrgColors.brandRed : null,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (picked != null) ...[
            Icon(picked! ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded,
                color: picked! ? OrgColors.brandRed : OrgColors.muted, size: 22),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                m.Text(h.label, style: const TextStyle(color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                m.Text('${h.names}${h.members > 3 ? ' +${h.members - 3}' : ''}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: OrgColors.muted, fontSize: 12.5, height: 1.35)),
                if (holder == null || h.branchId != holder) const SizedBox(height: 8),
                if (holder == null || h.branchId != holder) Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    TextPill(
                        text: h.branchName ?? 'No branch yet',
                        color: h.branchName == null ? OrgColors.brandRed : branchBlue),
                    if (h.byHand && holder == null) const TextPill(text: 'Chosen by hand', color: OrgColors.success),
                    if (!h.numbered && holder == null) const TextPill(text: 'No house number', color: OrgColors.warning),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------- branch picker

/// What was picked: a branch, or (with [pickBranch]'s undo) none.
typedef BranchPick = ({BranchOption? branch});

/// Sheet with the district's branches under their local committees.
Future<BranchPick?> pickBranch(
  BuildContext context,
  List<BranchOption> options, {
  required String title,
  String? selected,
  bool undo = false,
  String? undoTo,
}) =>
    showOrgSheet<BranchPick>(
        context, _BranchPicker(options: options, title: title, selected: selected, undo: undo, undoTo: undoTo));

class _BranchPicker extends StatefulWidget {
  const _BranchPicker({required this.options, required this.title, required this.selected, required this.undo, this.undoTo});

  final List<BranchOption> options;
  final String title;
  final String? selected;
  final bool undo;

  /// The branch an undo goes back to.
  final String? undoTo;

  @override
  State<_BranchPicker> createState() => _BranchPickerState();
}

class _BranchPickerState extends State<_BranchPicker> {
  static const _most = 40;
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final found = widget.options
        .where((o) =>
            q.isEmpty ||
            o.name.toLowerCase().contains(q) ||
            tr(o.name).contains(q) ||
            o.localName.toLowerCase().contains(q))
        .toList();
    final shown = found.take(_most).toList();
    return OrgSheet(
      title: widget.title,
      children: [
        if (widget.options.length > 8) ...[
          TextField(
            onChanged: (v) => setState(() => _query = v),
            autocorrect: false,
            enableSuggestions: false,
            decoration: orgInput('Find a branch', icon: Icons.search_rounded),
          ),
          const SizedBox(height: 8),
        ],
        if (widget.undo)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.undo_rounded, color: OrgColors.muted),
            title: Text(widget.undoTo == null ? 'Undo the hand choice' : 'Bring back to ${widget.undoTo}',
                style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: widget.undoTo == null ? const Text('Back to the branch its house number gives') : null,
            onTap: () => Navigator.of(context).pop((branch: null)),
          ),
        for (final (i, o) in shown.indexed) ...[
          if (o.localName.isNotEmpty && (i == 0 || shown[i - 1].localName != o.localName))
            Padding(
              padding: const EdgeInsets.only(top: 10, bottom: 2),
              child: Text(o.localName,
                  style: const TextStyle(color: OrgColors.muted, fontSize: 12.5, fontWeight: FontWeight.w600)),
            ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.account_tree_outlined, color: o.id == widget.selected ? OrgColors.brandRed : branchBlue),
            title: Text(o.name, style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: o.voters == 0 ? null : Text('${voterNum(o.voters)} voters here'),
            trailing: o.id == widget.selected ? const Icon(Icons.check_rounded, color: OrgColors.brandRed) : null,
            onTap: () => Navigator.of(context).pop((branch: o)),
          ),
        ],
        if (shown.isEmpty) const EmptyHint(icon: Icons.search_off_rounded, message: 'No branches match.'),
        if (found.length > shown.length) const GeoNote('Type a name to see more branches.'),
      ],
    );
  }
}
