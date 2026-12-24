import 'dart:async';

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../home/page_bar.dart';
import '../../home/party_style.dart';
import '../../l10n/l10n.dart';
import '../../organisation/org_ui.dart';
import '../../organisation/utils/org_format.dart' show formatIndian;
import '../../organisation/widgets/top_toast.dart' show ToastKind;
import '../geo_repository.dart';
import 'branch_links_screen.dart' show BranchHousesScreen;
import 'voter_dashboard_screen.dart' show VoterDashboardScreen;
import 'house_visit_screen.dart' show HouseVisitScreen;
import 'voter_data.dart' show Voter, VoterData, VoterFilter, VoterScope;
import 'voter_demo.dart' show voterRpc;

// Booths for branches.
// * The branch secretary picks the booths the branch works in. A booth belongs
//   to one branch, and everyone in it comes with it.
// * A few people of a booth may belong to another branch: the branch secretary
//   or the booth secretary gives their houses to that branch, by hand.
// The database checks the same rules.

const Color _green = Color(0xFF1E6B3E);
const Color _greenSoft = Color(0xFFE6F4EC);
const Color _amber = Color(0xFF8A5A00);
const Color _amberSoft = Color(0xFFFFF1DA);

int _n(Object? v) => v == null ? 0 : (v as num).toInt();

String _people(int voters, int houses) =>
    '${formatIndian(voters)} ${tr(voters == 1 ? 'voter' : 'voters')} · ${formatIndian(houses)} ${tr(houses == 1 ? 'house' : 'houses')}';

/// Runs a change with a short wait; shows the database's own message when
/// it says no. True when saved.
Future<bool> _save(BuildContext context, Future<void> Function() action, String done) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  unawaited(showDialog<void>(
    context: context,
    barrierDismissible: false,
    useRootNavigator: true,
    builder: (_) => const PopScope(
      canPop: false,
      child: Center(
        child: Card(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Pal.red)),
                SizedBox(width: 14),
                Text('Saving…', style: TextStyle(fontWeight: FontWeight.w600)),
              ],
            ),
          ),
        ),
      ),
    ),
  ));
  try {
    await action();
    navigator.pop();
    if (context.mounted) showOrgSnack(context, done, kind: ToastKind.success);
    unawaited(GeoRepository.instance.load().catchError((Object _) {}));
    return true;
  } catch (e) {
    navigator.pop();
    final msg = e is PostgrestException && e.message.isNotEmpty ? e.message : 'Please try again.';
    if (context.mounted) showOrgSnack(context, msg, kind: ToastKind.error, title: 'Not saved');
    return false;
  }
}

// ======================================================================
// Data

/// A booth a branch has or could pick, from `branch_booth_choices`.
class BoothChoice {
  BoothChoice(Map<String, dynamic> r)
      : partId = r['part_id'] as String,
        partNumber = _n(r['part_number']),
        station = r['station'] as String? ?? '',
        mine = r['mine'] as bool? ?? false,
        voters = _n(r['voters']),
        houses = _n(r['houses']),
        ours = (r['my_voters'] as num?)?.toInt() ?? (r['mine'] == true ? _n(r['voters']) : 0),
        holder = ((r['others'] as List? ?? const []).firstOrNull as Map?)?['name'] as String?;

  final String partId;
  final int partNumber;
  final String station;
  final bool mine;
  final int voters;
  final int houses;

  /// The branch's voters here: all but those given to another branch; in
  /// another branch's booth, those given to this one.
  final int ours;

  /// The other branch that has this booth.
  final String? holder;
}

typedef BranchShare = ({String id, String name, int voters, int houses});

/// One booth: the branch that has it, and the people of other branches in it,
/// from `booth_split`.
class BoothSplit {
  BoothSplit(Map<String, dynamic> r)
      : partId = r['part_id'] as String,
        partNumber = _n(r['part_number']),
        station = r['station'] as String? ?? '',
        localBody = r['local_body'] as String?,
        canGive = r['can_give'] as bool? ?? false,
        canLeave = ((r['branches'] as List? ?? const []).firstOrNull as Map?)?['can_pick'] as bool? ?? false,
        secretary = r['secretary'] as String?,
        voters = _n(r['voters']),
        houses = _n(r['houses']),
        noBranchVoters = _n(r['no_branch_voters']),
        holder = _shares(r['branches']).firstOrNull,
        given = _shares(r['given']);

  static List<BranchShare> _shares(Object? l) => [
        for (final b in (l as List? ?? const []))
          (
            id: (b as Map)['id'] as String,
            name: b['name'] as String? ?? '',
            voters: _n(b['voters']),
            houses: _n(b['houses']),
          ),
      ];

  final String partId;
  final int partNumber;
  final String station;
  final String? localBody;

  /// May give houses to another branch, and take them back.
  final bool canGive;
  final bool canLeave;
  final String? secretary;
  final int voters;
  final int houses;
  final int noBranchVoters;

  /// The branch that has the booth.
  final BranchShare? holder;

  /// Other branches with a few people here.
  final List<BranchShare> given;
}

class BoothPicks {
  BoothPicks._();

  static Future<List<BoothChoice>> choices(String branchId, String? search) async => [
        for (final r in await voterRpc('branch_booth_choices', params: {
          'p_branch': branchId,
          'p_search': (search ?? '').trim().isEmpty ? null : search!.trim(),
        }) as List)
          BoothChoice((r as Map).cast<String, dynamic>()),
      ];

  static Future<void> pick(String branchId, String partId) =>
      voterRpc('branch_booth_pick', params: {'p_branch': branchId, 'p_part': partId});

  static Future<void> drop(String branchId, String partId) =>
      voterRpc('branch_booth_drop', params: {'p_branch': branchId, 'p_part': partId});

  static Future<BoothSplit> split(String partId) async =>
      BoothSplit(((await voterRpc('booth_split', params: {'p_part': partId})) as Map).cast<String, dynamic>());
}

// ======================================================================
// Small parts

class _Pill extends StatelessWidget {
  const _Pill(this.text, this.fg, this.bg);

  final String text;
  final Color fg;
  final Color bg;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
        child: Text(text, style: TextStyle(color: fg, fontSize: 11.5, fontWeight: FontWeight.w700)),
      );
}

class _Rule extends StatelessWidget {
  const _Rule({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10, left: 4, right: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 16, color: Pal.muted),
            const SizedBox(width: 8),
            Expanded(child: Text(text, style: const TextStyle(color: Pal.muted, fontSize: 12.5, height: 1.4))),
          ],
        ),
      );
}

class _Title extends StatelessWidget {
  const _Title(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 18, 4, 10),
        child: Text(text, style: Pal.serif(size: 17, weight: FontWeight.w600)),
      );
}

Widget _loading() => const Padding(
      padding: EdgeInsets.symmetric(vertical: 40),
      child: Center(child: CircularProgressIndicator(color: Pal.red, strokeWidth: 2.5)),
    );

Widget _failed(VoidCallback retry) => PaperCard(
      onTap: retry,
      child: const EmptyHint(icon: Icons.cloud_off_rounded, message: 'Could not load. Tap to try again.'),
    );

// ======================================================================
// Our booths: the branch secretary picks the branch's booths.

/// Opens "Our booths" for the branch; asks which branch first when this
/// person picks for more than one (a local secretary for branches with no
/// secretary).
Future<void> openOurBooths(BuildContext context) async {
  final branches = GeoRepository.instance.voterAccess.pickBranches;
  if (branches.isEmpty) return;
  var b = branches.first;
  if (branches.length > 1) {
    final pick = await showOrgSheet<AdminBranch>(
      context,
      OrgSheet(
        title: 'Which branch?',
        subtitle: 'Pick booths for',
        children: [
          for (final x in branches)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.account_tree_rounded, color: Pal.red),
              title: Text(x.name, style: const TextStyle(fontWeight: FontWeight.w600)),
              onTap: () => Navigator.of(context).pop(x),
            ),
        ],
      ),
    );
    if (pick == null) return;
    b = pick;
  }
  if (!context.mounted) return;
  await Navigator.of(context).push(MaterialPageRoute<void>(
    builder: (_) => OurBoothsScreen(branchId: b.id, branchName: b.name),
  ));
}

class OurBoothsScreen extends StatefulWidget {
  const OurBoothsScreen({super.key, required this.branchId, required this.branchName});

  final String branchId;
  final String branchName;

  @override
  State<OurBoothsScreen> createState() => _OurBoothsScreenState();
}

class _OurBoothsScreenState extends State<OurBoothsScreen> {
  final _search = TextEditingController();
  Timer? _debounce;
  List<BoothChoice>? _rows;
  bool _failedLoad = false;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final req = ++_request;
    try {
      final rows = await BoothPicks.choices(widget.branchId, _search.text);
      if (mounted && req == _request) {
        setState(() {
          _rows = rows;
          _failedLoad = false;
        });
      }
    } catch (e) {
      debugPrint('branch_booth_choices: $e');
      if (mounted && req == _request) setState(() => _failedLoad = true);
    }
  }

  void _searchChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), _load);
  }

  Future<void> _pick(BoothChoice b) async {
    final ok = await showOrgSheet<bool>(context, _PickSheet(booth: b));
    if (ok != true || !mounted) return;
    final saved = await _save(
      context,
      () => BoothPicks.pick(widget.branchId, b.partId),
      tr('Booth ${b.partNumber} is yours'),
    );
    if (saved && mounted) _load();
  }

  Future<void> _openBooth(BoothChoice b) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => BoothSplitScreen(partId: b.partId)));
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    final mine = rows?.where((r) => r.mine).toList() ?? const <BoothChoice>[];
    final given = rows?.where((r) => !r.mine && r.ours > 0).toList() ?? const <BoothChoice>[];
    final rest = rows?.where((r) => !r.mine && r.ours == 0).toList() ?? const <BoothChoice>[];
    final searching = _search.text.trim().isNotEmpty;
    final voters = mine.fold(0, (a, b) => a + b.ours);
    return Scaffold(
      backgroundColor: Pal.page,
      appBar: palAppBar('Our booths', subtitle: tr(widget.branchName)),
      body: RefreshIndicator(
        color: Pal.red,
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(18, 8, 18, 40 + MediaQuery.paddingOf(context).bottom),
          children: [
            TextField(
              controller: _search,
              onChanged: _searchChanged,
              autocorrect: false,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: tr('Booth number or school name'),
                prefixIcon: const Icon(Icons.search_rounded, color: Pal.muted),
                filled: true,
                fillColor: Colors.white,
                isDense: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Pal.line)),
                enabledBorder:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Pal.line)),
              ),
            ),
            if (rows == null)
              _failedLoad ? Padding(padding: const EdgeInsets.only(top: 16), child: _failed(_load)) : _loading()
            else ...[
              _Title(mine.isEmpty
                  ? tr('Booths we picked')
                  : '${tr('Booths we picked')} · ${mine.length} · ${formatIndian(voters)} ${tr('voters')}'),
              if (mine.isEmpty)
                const PaperCard(
                  child: EmptyHint(
                    icon: Icons.how_to_vote_outlined,
                    message: 'No booths yet. Pick the booths your branch\'s houses are in.',
                  ),
                )
              else
                for (final b in mine)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _ChoiceCard(booth: b, onTap: () => _openBooth(b), onPick: null),
                  ),
              if (given.isNotEmpty) ...[
                _Title(tr('Given to us from other booths')),
                for (final b in given)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _ChoiceCard(booth: b, onTap: () => _openBooth(b), onPick: null),
                  ),
              ],
              _Title(searching ? tr('Search results') : tr('Booths near you')),
              if (rest.isEmpty)
                PaperCard(
                  child: EmptyHint(
                    icon: Icons.search_rounded,
                    message: searching
                        ? 'No booth found. Try the booth number.'
                        : 'Search for a booth by its number or school name.',
                  ),
                )
              else
                for (final b in rest)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _ChoiceCard(
                        booth: b, onTap: () => _pick(b), onPick: b.holder == null ? () => _pick(b) : null),
                  ),
              const SizedBox(height: 12),
              const _Rule(
                icon: Icons.how_to_vote_rounded,
                text: 'Pick a booth and everyone in it is with your branch.',
              ),
              const _Rule(
                icon: Icons.swap_horiz_rounded,
                text: 'A few people there belong to another branch? Open the booth and give their houses to that branch.',
              ),
              const _Rule(
                icon: Icons.groups_rounded,
                text: 'Voter lists are loaded by our team. You only pick where your branch works.',
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ChoiceCard extends StatelessWidget {
  const _ChoiceCard({required this.booth, required this.onTap, required this.onPick});

  final BoothChoice booth;
  final VoidCallback onTap;
  final VoidCallback? onPick;

  @override
  Widget build(BuildContext context) {
    final b = booth;
    final away = b.mine ? b.voters - b.ours : 0;
    final Widget pill;
    if (b.mine) {
      pill = _Pill(tr('Ours'), _green, _greenSoft);
    } else if (b.ours > 0) {
      pill = _Pill('${formatIndian(b.ours)} ${tr(b.ours == 1 ? 'voter is ours' : 'voters are ours')}', _green, _greenSoft);
    } else if (b.holder != null) {
      pill = _Pill(tr('Taken'), _amber, _amberSoft);
    } else {
      pill = _Pill(tr('Free'), Pal.muted, Pal.line);
    }
    return PaperCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text('${tr('Booth')} ${b.partNumber}',
                        style: const TextStyle(color: Pal.ink, fontSize: 15, fontWeight: FontWeight.w700)),
                    const SizedBox(width: 8),
                    Flexible(child: pill),
                  ],
                ),
                if (b.station.isNotEmpty)
                  m.Text(b.station,
                      maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Pal.muted, fontSize: 12.5)),
                Text(_people(b.voters, b.houses), style: const TextStyle(color: Pal.muted, fontSize: 12.5)),
                if (away > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text('${formatIndian(away)} ${tr(away == 1 ? 'voter is with another branch' : 'voters are with another branch')}',
                        style: const TextStyle(color: _amber, fontSize: 12.5, fontWeight: FontWeight.w600)),
                  ),
                if (b.holder != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(AppLanguage.instance.isMalayalam ? 'എടുത്തത്: ${tr(b.holder!)}' : 'With ${b.holder}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: _amber, fontSize: 12.5, fontWeight: FontWeight.w600)),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (onPick != null)
            FilledButton(
              onPressed: onPick,
              style: FilledButton.styleFrom(
                backgroundColor: Pal.red,
                visualDensity: VisualDensity.compact,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(99)),
              ),
              child: const Text('Pick'),
            )
          else
            const Icon(Icons.chevron_right_rounded, color: Pal.muted),
        ],
      ),
    );
  }
}

/// Confirms picking a booth, or says who has it.
class _PickSheet extends StatelessWidget {
  const _PickSheet({required this.booth});

  final BoothChoice booth;

  @override
  Widget build(BuildContext context) {
    final b = booth;
    return OrgSheet(
      title: '${tr('Booth')} ${b.partNumber}',
      subtitle: b.station.isEmpty ? null : b.station,
      children: [
        Text(_people(b.voters, b.houses), style: const TextStyle(color: Pal.ink, fontSize: 14, fontWeight: FontWeight.w600)),
        const SizedBox(height: 10),
        if (b.holder != null) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: _amberSoft, borderRadius: BorderRadius.circular(12)),
            child: Text(
              'This booth is with ${b.holder}. If a few people there belong to your branch, ask its secretary or the booth secretary to give you their houses.',
              style: const TextStyle(color: _amber, fontSize: 13.5, height: 1.4),
            ),
          ),
          const SizedBox(height: 16),
          OutlinedButton(
            onPressed: () => Navigator.of(context).pop(),
            style: OutlinedButton.styleFrom(foregroundColor: Pal.red, minimumSize: const Size.fromHeight(48)),
            child: const Text('Close'),
          ),
        ] else ...[
          const Text('Everyone in this booth comes to your branch.',
              style: TextStyle(color: Pal.muted, fontSize: 13.5, height: 1.4)),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: FilledButton.styleFrom(backgroundColor: Pal.red, minimumSize: const Size.fromHeight(48)),
            child: const Text('Pick this booth'),
          ),
        ],
      ],
    );
  }
}

// ======================================================================
// One booth: whose it is, and the few people of another branch.

class BoothSplitScreen extends StatefulWidget {
  const BoothSplitScreen({super.key, required this.partId});

  final String partId;

  @override
  State<BoothSplitScreen> createState() => _BoothSplitScreenState();
}

class _BoothSplitScreenState extends State<BoothSplitScreen> {
  BoothSplit? _b;

  /// In another branch's booth: the people it gave to this person's branch.
  List<Voter>? _ours;
  bool _failedLoad = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final b = await BoothPicks.split(widget.partId);
      final mine = {for (final x in GeoRepository.instance.voterAccess.pickBranches) x.id};
      final guest = !b.canGive && b.given.any((g) => mine.contains(g.id));
      final ours = guest ? await VoterData.list(VoterScope.booth(b.partId), const VoterFilter()) : null;
      if (mounted) {
        setState(() {
          _b = b;
          _ours = ours;
          _failedLoad = false;
        });
      }
    } catch (e) {
      debugPrint('booth_split: $e');
      if (mounted) setState(() => _failedLoad = true);
    }
  }

  Future<void> _push(Widget page) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
    if (!mounted) return;
    _load();
    unawaited(GeoRepository.instance.load().catchError((Object _) {}));
  }

  Future<void> _houses({bool given = false}) => _push(BranchHousesScreen(
        partId: widget.partId,
        partNumber: _b!.partNumber,
        canLink: _b!.canGive,
        holder: _b!.holder,
        given: given,
      ));

  Future<void> _leave() async {
    final b = _b!;
    final ok = await showOrgSheet<bool>(
      context,
      OrgSheet(
        title: tr('Leave booth ${b.partNumber}?'),
        children: [
          const Text('Its voters leave your pages, and another branch can pick the booth. What was noted about them stays.',
              style: TextStyle(color: Pal.muted, fontSize: 13.5, height: 1.4)),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: FilledButton.styleFrom(backgroundColor: Pal.red, minimumSize: const Size.fromHeight(48)),
            child: const Text('Leave this booth'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final saved = await _save(context, () => BoothPicks.drop(b.holder!.id, b.partId), tr('Your branch left booth ${b.partNumber}'));
    if (saved && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final b = _b;
    return Scaffold(
      backgroundColor: Pal.page,
      appBar: palAppBar(
        b == null ? tr('Booth') : '${tr('Booth')} ${b.partNumber}',
        subtitle: b == null || b.station.isEmpty ? null : b.station,
        actions: [
          if (b != null && b.voters > 0)
            TextButton.icon(
              onPressed: () => _push(VoterDashboardScreen(
                scope: VoterScope.booth(b.partId),
                title: '${tr('Booth')} ${b.partNumber}',
              )),
              style: TextButton.styleFrom(foregroundColor: Pal.red),
              icon: const Icon(Icons.space_dashboard_outlined, size: 18),
              label: const Text('Booth page'),
            ),
        ],
      ),
      body: RefreshIndicator(
        color: Pal.red,
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(18, 8, 18, 40 + MediaQuery.paddingOf(context).bottom),
          children: b == null ? [_failedLoad ? _failed(_load) : _loading()] : _body(b),
        ),
      ),
    );
  }

  Future<void> _visit(Voter v) async {
    if (await HouseVisitScreen.open(context, VoterScope.booth(widget.partId), houseId: v.householdId) && mounted) _load();
  }

  /// The people another branch gave to this one, by name.
  List<Widget> _given(BoothSplit b, List<Voter> ours) => [
        _Title('${formatIndian(ours.length)} ${tr(ours.length == 1 ? 'voter given to your branch' : 'voters given to your branch')}'),
        PaperCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            children: [
              for (final (i, v) in ours.indexed) ...[
                if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16, color: Pal.line),
                ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: _greenSoft,
                    child: Icon(Icons.person_rounded, color: _green, size: 21),
                  ),
                  title: m.Text(v.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: m.Text(['${v.age ?? '–'} ${v.genderShort}', if (v.householdLabel != null) v.householdLabel!].join(' · ')),
                  trailing: const Icon(Icons.chevron_right_rounded, color: Pal.muted),
                  onTap: () => _visit(v),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        _Rule(
          icon: Icons.info_outline_rounded,
          text: 'The rest of this booth is with ${b.holder?.name ?? tr('No branch yet')}. You see and visit only these people.',
        ),
      ];

  List<Widget> _body(BoothSplit b) {
    final h = b.holder;
    final ours = _ours;
    return [
      PaperCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              h == null
                  ? 'No branch has picked this booth yet'
                  : b.given.isEmpty
                      ? 'All ${formatIndian(b.voters)} voters are with ${h.name}'
                      : '${formatIndian(h.voters)} of ${formatIndian(b.voters)} voters are with ${h.name}',
              style: Pal.serif(size: 19, weight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            Text(
              ['${formatIndian(b.houses)} ${tr('houses')}', if (b.localBody != null) tr(b.localBody!)].join(' · '),
              style: const TextStyle(color: Pal.muted, fontSize: 13),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(b.secretary == null ? Icons.person_outline_rounded : Icons.person_rounded,
                    size: 18, color: b.secretary == null ? Pal.red : Pal.ink),
                const SizedBox(width: 6),
                Expanded(
                  child: b.secretary == null
                      ? const Text('No booth secretary yet. The branch secretary chooses one.',
                          style: TextStyle(color: Pal.red, fontSize: 13, fontWeight: FontWeight.w600))
                      : m.Text('${tr('Booth secretary')}: ${b.secretary}',
                          style: const TextStyle(color: Pal.ink, fontSize: 13, fontWeight: FontWeight.w600)),
                ),
              ],
            ),
          ],
        ),
      ),
      if (ours != null) ..._given(b, ours),
      if (h != null && ours == null && (b.canGive || b.given.isNotEmpty)) ...[
        _Title(tr('People of another branch')),
        PaperCard(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (b.given.isEmpty)
                const Text('Nobody now. If a few people in this booth belong to another branch, give their houses to it.',
                    style: TextStyle(color: Pal.muted, fontSize: 13.5, height: 1.4))
              else
                for (final g in b.given)
                  InkWell(
                    onTap: b.canGive ? () => _houses(given: true) : null,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(
                        children: [
                          const Icon(Icons.account_tree_outlined, color: _amber, size: 20),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(g.name, style: const TextStyle(color: Pal.ink, fontSize: 15, fontWeight: FontWeight.w700)),
                                Text(_people(g.voters, g.houses), style: const TextStyle(color: Pal.muted, fontSize: 12.5)),
                              ],
                            ),
                          ),
                          if (b.canGive) const Text('Edit', style: TextStyle(color: Pal.red, fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ),
                  ),
              if (b.canGive) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _houses,
                  style: OutlinedButton.styleFrom(
                      foregroundColor: Pal.red, side: const BorderSide(color: Pal.red), minimumSize: const Size.fromHeight(48)),
                  icon: const Icon(Icons.swap_horiz_rounded, size: 20),
                  label: const Text('Give houses to another branch'),
                ),
              ],
            ],
          ),
        ),
      ],
      if (b.canLeave) ...[
        const SizedBox(height: 18),
        Center(
          child: TextButton.icon(
            onPressed: _leave,
            style: TextButton.styleFrom(foregroundColor: Pal.muted),
            icon: const Icon(Icons.logout_rounded, size: 18),
            label: const Text('Leave this booth'),
          ),
        ),
      ],
    ];
  }
}

/// Booths of a booth secretary: one opens directly, more ask which.
Future<void> openBoothBranches(BuildContext context) async {
  final booths = GeoRepository.instance.voterAccess.booths;
  if (booths.isEmpty) return;
  var b = booths.first;
  if (booths.length > 1) {
    final pick = await showOrgSheet<BoothJob>(
      context,
      OrgSheet(
        title: 'Which booth?',
        children: [
          for (final x in booths)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.how_to_vote_rounded, color: Pal.red),
              title: Text('${tr('Booth')} ${x.partNumber}', style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: x.station.isEmpty ? null : m.Text(x.station, maxLines: 1, overflow: TextOverflow.ellipsis),
              onTap: () => Navigator.of(context).pop(x),
            ),
        ],
      ),
    );
    if (pick == null) return;
    b = pick;
  }
  if (!context.mounted) return;
  await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => BoothSplitScreen(partId: b.id)));
}
