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
import 'branch_data.dart';
import 'branch_links_screen.dart' show BoothBranchesScreen, BranchHousesScreen;
import 'voter_dashboard_screen.dart' show VoterDashboardScreen;
import 'voter_data.dart' show VoterScope;
import 'voter_demo.dart' show voterRpc;

// Booths for branches (voters plan, step 4).
// * The branch secretary picks the booths the branch works in: the whole
//   booth, or only some of its streets (the roll's sections).
// * A booth picked by two branches is shared. A street both asked for is
//   "to settle": it stays with the branch that picked the booth first until
//   the booth secretary gives it to one of them.
// * The booth secretary can also send house numbers, or single houses, to
//   another branch. Houses nobody took are listed as "No branch yet".
// The database checks the same rules.

const Color _green = Color(0xFF1E6B3E);
const Color _greenSoft = Color(0xFFE6F4EC);
const Color _amber = Color(0xFF8A5A00);
const Color _amberSoft = Color(0xFFFFF1DA);

int _n(Object? v) => v == null ? 0 : (v as num).toInt();
List<int>? _ints(Object? v) => v == null ? null : [for (final x in v as List) (x as num).toInt()];

String _streets(List<int>? s) => s == null
    ? tr('All streets')
    : s.length == 1
        ? '${tr('Street')} ${s.first}'
        : '${tr('Streets')} ${s.join(', ')}';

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

class BoothStreet {
  BoothStreet(Map<String, dynamic> r)
      : number = _n(r['number']),
        name = r['name'] as String? ?? '',
        voters = _n(r['voters']),
        houses = _n(r['houses']),
        claims = [
          for (final c in (r['claims'] as List? ?? const []))
            (id: (c as Map)['id'] as String, name: c['name'] as String? ?? ''),
        ],
        ownerId = r['owner_id'] as String?,
        ownerName = r['owner_name'] as String?,
        decided = r['decided'] as bool? ?? false,
        settle = r['settle'] as bool? ?? false;

  final int number;
  final String name;
  final int voters;
  final int houses;
  final List<({String id, String name})> claims;
  final String? ownerId;
  final String? ownerName;
  final bool decided;
  final bool settle;
}

/// A booth a branch could pick, from `branch_booth_choices`.
class BoothChoice {
  BoothChoice(Map<String, dynamic> r)
      : partId = r['part_id'] as String,
        partNumber = _n(r['part_number']),
        station = r['station'] as String? ?? '',
        localBody = r['local_body'] as String?,
        mine = r['mine'] as bool? ?? false,
        mySections = _ints(r['my_sections']),
        voters = _n(r['voters']),
        houses = _n(r['houses']),
        myVoters = (r['my_voters'] as num?)?.toInt(),
        streets = [for (final s in (r['sections'] as List? ?? const [])) BoothStreet((s as Map).cast<String, dynamic>())],
        others = [
          for (final o in (r['others'] as List? ?? const []))
            (id: (o as Map)['id'] as String, name: o['name'] as String? ?? '', sections: _ints(o['sections'])),
        ],
        toSettle = _n(r['to_settle']),
        hasSecretary = r['has_secretary'] as bool? ?? false;

  final String partId;
  final int partNumber;
  final String station;
  final String? localBody;
  final bool mine;
  final List<int>? mySections;
  final int voters;
  final int houses;

  /// Voters the branch has here now: a street another branch asked for first
  /// is not among them until the booth secretary gives it. Null: an older
  /// database that does not say.
  final int? myVoters;
  final List<BoothStreet> streets;
  final List<({String id, String name, List<int>? sections})> others;

  int get oursNow =>
      myVoters ??
      (mySections == null
          ? voters
          : streets.where((s) => mySections!.contains(s.number)).fold(0, (a, s) => a + s.voters));

  /// The branches that already asked for this street.
  List<String> takenBy(int street) => [
        for (final o in others)
          if (o.sections == null || o.sections!.contains(street)) o.name,
      ];
  final int toSettle;
  final bool hasSecretary;
}

/// One booth: its branches and who has each street, from `booth_split`.
class BoothSplit {
  BoothSplit(Map<String, dynamic> r)
      : partId = r['part_id'] as String,
        partNumber = _n(r['part_number']),
        station = r['station'] as String? ?? '',
        localBody = r['local_body'] as String?,
        canSettle = r['can_settle'] as bool? ?? false,
        canLink = r['can_link'] as bool? ?? false,
        secretary = r['secretary'] as String?,
        voters = _n(r['voters']),
        houses = _n(r['houses']),
        noBranch = _n(r['no_branch']),
        noBranchVoters = _n(r['no_branch_voters']),
        byHand = _n(r['by_hand']),
        noStreet = _n(r['no_street']),
        branches = [
          for (final b in (r['branches'] as List? ?? const []))
            (
              id: (b as Map)['id'] as String,
              name: b['name'] as String? ?? '',
              sections: _ints(b['sections']),
              canPick: b['can_pick'] as bool? ?? false,
              voters: _n(b['voters']),
              houses: _n(b['houses']),
            ),
        ],
        streets = [for (final s in (r['sections'] as List? ?? const [])) BoothStreet((s as Map).cast<String, dynamic>())];

  final String partId;
  final int partNumber;
  final String station;
  final String? localBody;
  final bool canSettle;
  final bool canLink;
  final String? secretary;
  final int voters;
  final int houses;
  final int noBranch;
  final int noBranchVoters;
  final int byHand;
  final int noStreet;
  final List<({String id, String name, List<int>? sections, bool canPick, int voters, int houses})> branches;
  final List<BoothStreet> streets;

  int get toSettle => streets.where((s) => s.settle).length;

  /// The branches of this booth, for the house-number and single-house pages.
  List<BranchOption> get options => [
        for (final b in branches) BranchOption.fromRow({'id': b.id, 'name': b.name, 'voters': b.voters}),
      ];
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

  static Future<Map<String, dynamic>> pick(String branchId, String partId, List<int>? sections) async =>
      ((await voterRpc('branch_booth_pick', params: {
        'p_branch': branchId,
        'p_part': partId,
        'p_sections': sections,
      })) as Map)
          .cast<String, dynamic>();

  static Future<void> drop(String branchId, String partId) =>
      voterRpc('branch_booth_drop', params: {'p_branch': branchId, 'p_part': partId});

  static Future<BoothSplit> split(String partId) async =>
      BoothSplit(((await voterRpc('booth_split', params: {'p_part': partId})) as Map).cast<String, dynamic>());

  static Future<void> settle(String partId, int section, String branchId) => voterRpc('booth_section_set',
      params: {'p_part': partId, 'p_section': section, 'p_branch': branchId});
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
    final streets = b.streets;
    List<int>? sections;
    if (streets.length > 1) {
      // Streets the other branches already asked for start unticked.
      final taken = <int>{
        for (final o in b.others) ...(o.sections ?? [for (final s in streets) s.number]),
      };
      final start = {
        for (final s in streets)
          if (!taken.contains(s.number)) s.number,
      };
      final picked = await showOrgSheet<Set<int>>(
        context,
        _StreetsSheet(
          booth: b,
          start: b.mine ? (b.mySections?.toSet() ?? {for (final s in streets) s.number}) : (start.isEmpty ? {for (final s in streets) s.number} : start),
        ),
      );
      if (picked == null || picked.isEmpty || !mounted) return;
      sections = picked.length == streets.length ? null : (picked.toList()..sort());
    } else {
      final ok = await showOrgSheet<bool>(context, _PickSheet(booth: b));
      if (ok != true || !mounted) return;
    }
    Map<String, dynamic>? result;
    final saved = await _save(
      context,
      () async => result = await BoothPicks.pick(widget.branchId, b.partId, sections),
      '${tr('Booth')} ${b.partNumber} ${tr('picked')}',
    );
    if (!saved || !mounted) return;
    final settle = _n(result?['to_settle']);
    if (settle > 0) {
      showOrgSnack(
        context,
        b.hasSecretary
            ? 'The booth secretary will decide who takes the shared street.'
            : 'The booth needs a booth secretary, who decides who takes the shared street. The branch that picked the booth first chooses one.',
        title: '${tr('Booth')} ${b.partNumber} ${tr('is shared')}',
      );
    }
    _load();
  }

  Future<void> _openBooth(BoothChoice b) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => BoothSplitScreen(partId: b.partId)));
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    final mine = rows?.where((r) => r.mine).toList() ?? const <BoothChoice>[];
    final rest = rows?.where((r) => !r.mine).toList() ?? const <BoothChoice>[];
    final searching = _search.text.trim().isNotEmpty;
    // Only the voters that are the branch's now, not every one of a shared booth.
    final voters = mine.fold(0, (a, b) => a + b.oursNow);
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
                    child: _ChoiceCard(booth: b, onTap: () => _pick(b), onPick: () => _pick(b)),
                  ),
              const SizedBox(height: 12),
              const _Rule(
                icon: Icons.info_outline_rounded,
                text: 'If only your branch picks a booth, the whole booth is yours.',
              ),
              const _Rule(
                icon: Icons.call_split_rounded,
                text: 'If two branches pick the same booth, it is shared. The booth secretary gives each street to one branch.',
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
    final others = b.others.map((o) => tr(o.name)).join(', ');
    final Widget pill;
    if (b.mine && b.toSettle > 0) {
      pill = _Pill(b.toSettle == 1 ? tr('1 street to settle') : '${b.toSettle} ${tr('streets to settle')}', Pal.red, Pal.redSoft);
    } else if (b.mine && b.others.isNotEmpty) {
      pill = _Pill(tr('Shared booth'), _amber, _amberSoft);
    } else if (b.mine) {
      pill = _Pill(b.mySections == null ? tr('Ours') : _streets(b.mySections), _green, _greenSoft);
    } else if (b.others.isNotEmpty) {
      pill = _Pill(tr('Picked by another branch'), _amber, _amberSoft);
    } else {
      pill = _Pill(tr('No branch yet'), Pal.muted, Pal.line);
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
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Pal.muted, fontSize: 12.5)),
                Text(
                  [
                    '${formatIndian(b.voters)} ${tr('voters')}',
                    '${formatIndian(b.houses)} ${tr('houses')}',
                    if (b.streets.length > 1) '${b.streets.length} ${tr('streets')}',
                  ].join(' · '),
                  style: const TextStyle(color: Pal.muted, fontSize: 12.5),
                ),
                if (b.mine && b.oursNow < b.voters)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(
                        b.oursNow == 0
                            ? (b.hasSecretary
                                ? 'None are yours yet. The booth secretary decides.'
                                : 'None are yours yet. This booth needs a booth secretary to decide.')
                            : '${formatIndian(b.oursNow)} of ${formatIndian(b.voters)} voters are yours now',
                        style: const TextStyle(color: Pal.ink, fontSize: 12.5, fontWeight: FontWeight.w600)),
                  ),
                if (others.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text('${tr('Also')}: $others',
                        maxLines: 1,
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

/// Confirms picking a booth with one street.
class _PickSheet extends StatelessWidget {
  const _PickSheet({required this.booth});

  final BoothChoice booth;

  @override
  Widget build(BuildContext context) {
    final b = booth;
    final others = b.others.map((o) => tr(o.name)).join(', ');
    return OrgSheet(
      title: '${tr('Booth')} ${b.partNumber}',
      subtitle: b.station.isEmpty ? null : b.station,
      children: [
        Text('${formatIndian(b.voters)} ${tr('voters')} · ${formatIndian(b.houses)} ${tr('houses')}',
            style: const TextStyle(color: Pal.ink, fontSize: 14, fontWeight: FontWeight.w600)),
        const SizedBox(height: 10),
        if (others.isNotEmpty)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: _amberSoft, borderRadius: BorderRadius.circular(12)),
            child: Text(
              '${tr('Already picked by')} $others. ${tr('The booth becomes shared. Until the booth secretary decides, it stays with the branch that picked it first. The booth secretary can also move house numbers or single houses to your branch.')}',
              style: const TextStyle(color: _amber, fontSize: 13, height: 1.4),
            ),
          )
        else
          const Text('Every house in this booth comes to your branch.',
              style: TextStyle(color: Pal.muted, fontSize: 13, height: 1.4)),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          style: FilledButton.styleFrom(backgroundColor: Pal.red, minimumSize: const Size.fromHeight(48)),
          child: const Text('Pick booth'),
        ),
      ],
    );
  }
}

/// Ticks the streets of a booth with more than one.
class _StreetsSheet extends StatefulWidget {
  const _StreetsSheet({required this.booth, required this.start});

  final BoothChoice booth;
  final Set<int> start;

  @override
  State<_StreetsSheet> createState() => _StreetsSheetState();
}

class _StreetsSheetState extends State<_StreetsSheet> {
  late final Set<int> _on = {...widget.start};

  @override
  Widget build(BuildContext context) {
    final b = widget.booth;
    final asked = [for (final s in b.streets) if (_on.contains(s.number) && b.takenBy(s.number).isNotEmpty) s];
    final free = _on.length - asked.length;
    final who = {for (final s in asked) ...b.takenBy(s.number)}.map(tr).join(', ');
    return OrgSheet(
      title: '${tr('Booth')} ${b.partNumber} · ${tr('which streets?')}',
      subtitle: 'These are the streets printed on the voter roll. Tick the ones your branch works in.',
      children: [
        for (final s in b.streets)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            activeColor: Pal.red,
            value: _on.contains(s.number),
            onChanged: (v) => setState(() => v == true ? _on.add(s.number) : _on.remove(s.number)),
            title: m.Text(s.name.isEmpty ? '${tr('Street')} ${s.number}' : '${s.number} · ${s.name}',
                style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text(
              [
                '${formatIndian(s.voters)} ${tr('voters')}',
                for (final o in b.others)
                  if (o.sections == null || o.sections!.contains(s.number)) '${tr('also')} ${tr(o.name)}',
              ].join(' · '),
            ),
          ),
        const SizedBox(height: 12),
        // Said before picking: these voters do not come at once.
        if (asked.isNotEmpty) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: _amberSoft, borderRadius: BorderRadius.circular(12)),
            child: Text(
              '${asked.length == 1 ? '1 street is' : '${asked.length} streets are'} already with $who. '
              '${asked.length == 1 ? 'It stays' : 'They stay'} there until the booth secretary decides.'
              '${b.hasSecretary ? '' : ' This booth has no booth secretary yet.'}',
              style: const TextStyle(color: _amber, fontSize: 13, height: 1.4),
            ),
          ),
          const SizedBox(height: 12),
        ],
        FilledButton(
          onPressed: _on.isEmpty ? null : () => Navigator.of(context).pop(_on),
          style: FilledButton.styleFrom(backgroundColor: Pal.red, minimumSize: const Size.fromHeight(48)),
          child: Text(_on.isNotEmpty && free == 0
              ? (asked.length == 1 ? 'Ask for this street' : 'Ask for these streets')
              : _on.length == b.streets.length
                  ? 'Pick the whole booth'
                  : 'Pick these streets'),
        ),
      ],
    );
  }
}

// ======================================================================
// One booth: which branch has which street. The booth secretary settles.

class BoothSplitScreen extends StatefulWidget {
  const BoothSplitScreen({super.key, required this.partId});

  final String partId;

  @override
  State<BoothSplitScreen> createState() => _BoothSplitScreenState();
}

class _BoothSplitScreenState extends State<BoothSplitScreen> {
  BoothSplit? _b;
  bool _failedLoad = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final b = await BoothPicks.split(widget.partId);
      if (mounted) {
        setState(() {
          _b = b;
          _failedLoad = false;
        });
      }
    } catch (e) {
      debugPrint('booth_split: $e');
      if (mounted) setState(() => _failedLoad = true);
    }
  }

  Future<void> _settle(BoothStreet s) async {
    final b = _b!;
    final pick = await showOrgSheet<String>(
      context,
      OrgSheet(
        title: '${tr('Street')} ${s.number} · ${tr('give to')}',
        subtitle: s.name.isEmpty ? null : s.name,
        children: [
          Text('${formatIndian(s.voters)} ${tr('voters')} · ${formatIndian(s.houses)} ${tr('houses')}',
              style: const TextStyle(color: Pal.muted, fontSize: 13)),
          const SizedBox(height: 6),
          for (final c in s.claims)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(c.id == s.ownerId ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                  color: Pal.red),
              title: Text(c.name, style: const TextStyle(fontWeight: FontWeight.w600)),
              onTap: () => Navigator.of(context).pop(c.id),
            ),
          const SizedBox(height: 6),
          const Text('Single houses can still be moved to the other branch afterwards.',
              style: TextStyle(color: Pal.muted, fontSize: 12.5, height: 1.4)),
        ],
      ),
    );
    if (pick == null || !mounted) return;
    final name = s.claims.firstWhere((c) => c.id == pick).name;
    final ok = await _save(
      context,
      () => BoothPicks.settle(b.partId, s.number, pick),
      '${tr('Street')} ${s.number} → ${tr(name)}',
    );
    if (ok) _load();
  }

  Future<void> _branchMenu(({String id, String name, List<int>? sections, bool canPick, int voters, int houses}) x) async {
    final b = _b!;
    final choice = await showOrgSheet<String>(
      context,
      OrgSheet(
        title: x.name,
        subtitle: '${tr('Booth')} ${b.partNumber} · ${_streets(x.sections)}',
        children: [
          if (b.streets.length > 1)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.checklist_rounded, color: Pal.red),
              title: const Text('Change streets', style: TextStyle(fontWeight: FontWeight.w600)),
              onTap: () => Navigator.of(context).pop('streets'),
            ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.remove_circle_outline_rounded, color: Pal.red),
            title: const Text('Leave this booth', style: TextStyle(fontWeight: FontWeight.w600)),
            subtitle: const Text('Its houses go to the other branches, or to "No branch yet"'),
            onTap: () => Navigator.of(context).pop('drop'),
          ),
        ],
      ),
    );
    if (choice == null || !mounted) return;
    if (choice == 'drop') {
      final ok = await _save(context, () => BoothPicks.drop(x.id, b.partId), '${tr('Booth')} ${b.partNumber} · ${tr('Your branch left it')}');
      if (ok && mounted) Navigator.of(context).pop();
      return;
    }
    final choiceRow = BoothChoice({
      'part_id': b.partId,
      'part_number': b.partNumber,
      'station': b.station,
      'mine': true,
      'my_sections': x.sections,
      'voters': b.voters,
      'houses': b.houses,
      'sections': [
        for (final s in b.streets) {'number': s.number, 'name': s.name, 'voters': s.voters, 'houses': s.houses},
      ],
      'others': [
        for (final o in b.branches)
          if (o.id != x.id) {'id': o.id, 'name': o.name, 'sections': o.sections},
      ],
    });
    final picked = await showOrgSheet<Set<int>>(
      context,
      _StreetsSheet(booth: choiceRow, start: x.sections?.toSet() ?? {for (final s in b.streets) s.number}),
    );
    if (picked == null || picked.isEmpty || !mounted) return;
    final secs = picked.length == b.streets.length ? null : (picked.toList()..sort());
    final ok = await _save(context, () => BoothPicks.pick(x.id, b.partId, secs), 'Saved');
    if (ok) _load();
  }

  Future<void> _push(Widget page) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final b = _b;
    return Scaffold(
      backgroundColor: Pal.page,
      appBar: palAppBar(
        b == null ? tr('Booth') : '${tr('Booth')} ${b.partNumber}',
        subtitle: b == null ? null : tr('Branches and streets'),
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

  List<Widget> _body(BoothSplit b) {
    final shared = b.branches.length > 1;
    return [
      PaperCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (b.station.isNotEmpty)
              m.Text(b.station, style: const TextStyle(color: Pal.ink, fontSize: 14.5, fontWeight: FontWeight.w600, height: 1.35)),
            const SizedBox(height: 4),
            Text(
              [
                '${formatIndian(b.voters)} ${tr('voters')}',
                '${formatIndian(b.houses)} ${tr('houses')}',
                if (b.localBody != null) tr(b.localBody!),
              ].join(' · '),
              style: const TextStyle(color: Pal.muted, fontSize: 12.5),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(b.secretary == null ? Icons.person_outline_rounded : Icons.person_rounded,
                    size: 17, color: b.secretary == null ? Pal.red : Pal.ink),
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
      if (b.toSettle > 0)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Pal.redSoft, borderRadius: BorderRadius.circular(14)),
            child: Text(
              b.canSettle
                  ? (b.toSettle == 1
                      ? tr('One street is asked for by more than one branch. Tap it to give it to one.')
                      : '${b.toSettle} ${tr('streets are asked for by more than one branch. Tap each to give it to one.')}')
                  : tr('Some streets are asked for by more than one branch. The booth secretary decides; until then they stay with the branch that picked the booth first.'),
              style: const TextStyle(color: Pal.red, fontSize: 13, fontWeight: FontWeight.w600, height: 1.4),
            ),
          ),
        ),
      _Title(shared ? tr('Branches in this booth') : tr('Branch')),
      if (b.branches.isEmpty)
        const PaperCard(
          child: EmptyHint(icon: Icons.account_tree_outlined, message: 'No branch has picked this booth yet.'),
        )
      else
        PaperCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (var i = 0; i < b.branches.length; i++) ...[
                if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16, color: Pal.line),
                _BranchRow(
                  name: b.branches[i].name,
                  streets: _streets(b.branches[i].sections),
                  voters: b.branches[i].voters,
                  houses: b.branches[i].houses,
                  total: b.voters,
                  first: i == 0 && shared,
                  onTap: b.branches[i].canPick ? () => _branchMenu(b.branches[i]) : null,
                ),
              ],
            ],
          ),
        ),
      if (b.streets.isNotEmpty) ...[
        _Title(tr('Streets on the roll')),
        PaperCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (var i = 0; i < b.streets.length; i++) ...[
                if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16, color: Pal.line),
                _StreetRow(
                  street: b.streets[i],
                  onTap: b.canSettle && b.streets[i].claims.length > 1 ? () => _settle(b.streets[i]) : null,
                ),
              ],
            ],
          ),
        ),
      ],
      if (b.noBranch > 0)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: PaperCard(
            onTap: b.canLink
                ? () => _push(BranchHousesScreen(
                      partId: b.partId,
                      partNumber: b.partNumber,
                      options: b.options,
                      canLink: true,
                      show: BranchHouseShow.none,
                    ))
                : null,
            child: Row(
              children: [
                const Icon(Icons.report_gmailerrorred_rounded, color: Pal.red),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${formatIndian(b.noBranch)} ${tr(b.noBranch == 1 ? 'house has no branch yet' : 'houses have no branch yet')}',
                          style: const TextStyle(color: Pal.ink, fontSize: 14, fontWeight: FontWeight.w600)),
                      Text('${formatIndian(b.noBranchVoters)} ${tr('voters')} · ${tr('nobody picked their street')}',
                          style: const TextStyle(color: Pal.muted, fontSize: 12.5)),
                    ],
                  ),
                ),
                if (b.canLink) const Icon(Icons.chevron_right_rounded, color: Pal.muted),
              ],
            ),
          ),
        ),
      if (b.canLink && b.branches.isNotEmpty) ...[
        _Title(tr('Fine tuning')),
        PaperCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.pin_outlined, color: Pal.red),
                title: const Text('House numbers to another branch', style: TextStyle(fontWeight: FontWeight.w600)),
                subtitle: const Text('For example 1 to 40 go to one branch'),
                trailing: const Icon(Icons.chevron_right_rounded, color: Pal.muted),
                onTap: () => _push(BoothBranchesScreen(
                  partId: b.partId,
                  partNumber: b.partNumber,
                  stationName: b.station.isEmpty ? null : b.station,
                  options: b.options,
                  showMain: false,
                )),
              ),
              const Divider(height: 1, indent: 16, endIndent: 16, color: Pal.line),
              ListTile(
                leading: const Icon(Icons.home_work_outlined, color: Pal.red),
                title: const Text('Move single houses', style: TextStyle(fontWeight: FontWeight.w600)),
                subtitle: b.byHand > 0
                    ? Text('${formatIndian(b.byHand)} ${tr('houses moved so far')}')
                    : const Text('Tick houses and give them to a branch'),
                trailing: const Icon(Icons.chevron_right_rounded, color: Pal.muted),
                onTap: () => _push(BranchHousesScreen(
                  partId: b.partId,
                  partNumber: b.partNumber,
                  options: b.options,
                  canLink: true,
                )),
              ),
            ],
          ),
        ),
      ],
      const SizedBox(height: 14),
      if (b.noStreet > 0)
        _Rule(
          icon: Icons.info_outline_rounded,
          text: '${formatIndian(b.noStreet)} ${tr('voters have no street on the roll (added later, or living abroad). They go with the branch that picked the booth first; move single houses if needed.')}',
        ),
      const _Rule(
        icon: Icons.rule_rounded,
        text: 'What decides a house: a house moved by hand, then house numbers, then its street, then the branch that picked the booth first.',
      ),
    ];
  }
}

class _BranchRow extends StatelessWidget {
  const _BranchRow({
    required this.name,
    required this.streets,
    required this.voters,
    required this.houses,
    required this.total,
    required this.first,
    required this.onTap,
  });

  final String name;
  final String streets;
  final int voters;
  final int houses;
  final int total;
  final bool first;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final share = total == 0 ? 0.0 : voters / total;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Pal.ink, fontSize: 15, fontWeight: FontWeight.w700)),
                      ),
                      if (first) ...[
                        const SizedBox(width: 8),
                        _Pill(tr('Picked first'), Pal.muted, Pal.line),
                      ],
                    ],
                  ),
                  Text('$streets · ${formatIndian(voters)} ${tr('voters')} · ${formatIndian(houses)} ${tr('houses')}',
                      style: const TextStyle(color: Pal.muted, fontSize: 12.5)),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: share,
                      minHeight: 6,
                      color: Pal.red,
                      backgroundColor: Pal.line,
                    ),
                  ),
                ],
              ),
            ),
            if (onTap != null) ...[
              const SizedBox(width: 8),
              const Icon(Icons.more_horiz_rounded, color: Pal.muted),
            ],
          ],
        ),
      ),
    );
  }
}

class _StreetRow extends StatelessWidget {
  const _StreetRow({required this.street, required this.onTap});

  final BoothStreet street;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final s = street;
    final Widget pill;
    if (s.settle) {
      pill = _Pill(tr('To settle'), Pal.red, Pal.redSoft);
    } else if (s.ownerName == null) {
      pill = _Pill(tr('No branch yet'), Pal.muted, Pal.line);
    } else {
      pill = _Pill(tr(s.ownerName!), _green, _greenSoft);
    }
    final asked = s.claims.length > 1 ? s.claims.map((c) => tr(c.name)).join(' · ') : null;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text('${tr('Street')} ${s.number}',
                          style: const TextStyle(color: Pal.ink, fontSize: 15, fontWeight: FontWeight.w700)),
                      const SizedBox(width: 8),
                      Flexible(child: pill),
                    ],
                  ),
                  if (s.name.isNotEmpty)
                    m.Text(s.name,
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Pal.muted, fontSize: 12.5)),
                  Text('${formatIndian(s.voters)} ${tr('voters')} · ${formatIndian(s.houses)} ${tr('houses')}',
                      style: const TextStyle(color: Pal.muted, fontSize: 12.5)),
                  if (asked != null)
                    Text(
                      s.settle
                          ? '${tr('Asked for by')} $asked · ${tr('Now with')} ${tr(s.ownerName ?? '')}'
                          : s.decided
                              ? '${tr('Asked for by')} $asked · ${tr('settled')}'
                              : '${tr('Asked for by')} $asked',
                      style: TextStyle(
                          color: s.settle ? Pal.red : Pal.muted, fontSize: 12.5, fontWeight: s.settle ? FontWeight.w600 : null),
                    ),
                ],
              ),
            ),
            if (onTap != null) const Icon(Icons.chevron_right_rounded, color: Pal.muted),
          ],
        ),
      ),
    );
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
              subtitle: x.toSettle > 0
                  ? Text('${x.toSettle} ${tr('to settle')}', style: const TextStyle(color: Pal.red))
                  : x.station.isEmpty
                      ? null
                      : m.Text(x.station, maxLines: 1, overflow: TextOverflow.ellipsis),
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
