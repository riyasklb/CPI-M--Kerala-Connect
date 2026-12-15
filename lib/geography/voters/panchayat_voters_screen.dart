import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../../access/place_access_screen.dart';
import '../../l10n/l10n.dart';
import '../../organisation/org_ui.dart';
import '../../organisation/widgets/org_visuals.dart' show FadeSlideIn;
import '../geo_repository.dart';
import '../geo_ui.dart';
import 'branch_data.dart';
import 'branch_links_screen.dart';
import 'crowded_houses_screen.dart';
import 'duplicate_voters_screen.dart';
import 'roll_upload_screen.dart';
import 'voter_data.dart';
import 'voter_list_screen.dart';
import 'voter_widgets.dart';

/// One panchayat's voters, for the person who looks after it.
///
/// Red header with the panchayat's numbers and a search bar; then how far
/// house visits have got, where people stand, one-tap work lists, the
/// booths, and one "Add voters" button.
///
/// Booth = Election Commission polling booth (Assembly roll, where the voter
/// lists come from). The same voters can be seen by party branch, once their
/// houses are linked to branches.
class PanchayatVotersScreen extends StatefulWidget {
  const PanchayatVotersScreen({super.key, required this.localBodyId, required this.name});

  /// Null: booths not yet placed in a panchayat.
  final String? localBodyId;
  final String name;

  @override
  State<PanchayatVotersScreen> createState() => _PanchayatVotersScreenState();
}

enum _View { booths, branches }

class _PanchayatVotersScreenState extends State<PanchayatVotersScreen> {
  List<BoothOverview>? _booths;
  List<BranchSlice> _slices = const [];
  bool _failed = false;
  _View _view = _View.booths;
  String _query = '';

  /// The signed-in person can give access here (State office, or a
  /// coordinator whose area contains this panchayat).
  bool _canManage = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final id = widget.localBodyId;
      final r = await Future.wait([
        VoterOverviewData.booths(),
        if (id != null && AccessPlace.isReal(id)) BranchLinks.overview(id) else Future.value(const <BranchSlice>[]),
        if (id != null && AccessPlace.isReal(id)) canManageAccessAt(AccessPlace.localBody(id, widget.name)),
      ]);
      if (!mounted) return;
      setState(() {
        _canManage = r.length > 2 && r[2] == true;
        _booths = [
          for (final b in r[0] as List<BoothOverview>)
            if (b.localBodyId == widget.localBodyId) b,
        ]..sort((a, b) => a.partNumber.compareTo(b.partNumber));
        _slices = r[1] as List<BranchSlice>;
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

  /// The whole panchayat's list (one booth when not in a panchayat).
  VoterScope? get _allScope {
    final id = widget.localBodyId;
    if (id != null) return VoterScope.localBody(id);
    final b = _booths;
    return b != null && b.length == 1 ? VoterScope.booth(b.first.partId) : null;
  }

  void _openAll({VoterFilter filter = const VoterFilter(), String? title}) {
    final scope = _allScope;
    if (scope == null) return;
    _push(VoterListScreen(scope: scope, filter: filter, title: title ?? '${widget.name} voters'));
  }

  void _openBooth(BoothOverview b) =>
      _push(VoterListScreen(scope: VoterScope.booth(b.partId), title: 'Booth ${b.partNumber} voters'));

  void _openBranch(BranchTotals b) => _push(VoterListScreen(
        scope: VoterScope.branch(widget.localBodyId!, b.branchId ?? VoterScope.noBranch),
        title: b.branchName ?? 'No branch yet',
      ));

  @override
  Widget build(BuildContext context) {
    final booths = _booths;
    final t = OverviewTotals(booths ?? const []);
    var step = 0;
    Widget reveal(Widget child) => FadeSlideIn(index: step++, child: child);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: OrgColors.background,
        body: RefreshIndicator(
          color: OrgColors.brandRed,
          onRefresh: _load,
          child: ListView(
            padding: EdgeInsets.only(bottom: 40 + MediaQuery.paddingOf(context).bottom),
            children: [
              _Hero(
                name: widget.name,
                localBodyId: widget.localBodyId,
                canManage: _canManage,
                booths: booths,
                t: booths == null ? null : t,
                onSearch: booths == null || booths.isEmpty || _allScope == null ? null : () => _openAll(),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (booths == null && !_failed)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 60),
                        child: SkeletonList(),
                      )
                    else if (booths == null)
                      OrgCard(
                        onTap: _load,
                        child: const EmptyHint(
                            icon: Icons.cloud_off_rounded, message: 'Could not load voters. Tap to try again.'),
                      )
                    else if (booths.isEmpty)
                      reveal(_NoListsYet(onAdd: () => _push(const RollUploadScreen())))
                    else ...[
                      reveal(_VisitsCard(
                        t: t,
                        onStart: _allScope == null
                            ? null
                            : () => _openAll(
                                  filter: const VoterFilter(updated: false),
                                  title: 'Not visited · ${widget.name}',
                                ),
                      )),
                      const SizedBox(height: 12),
                      reveal(_StandCard(t: t)),
                      if (_allScope != null) ...[
                        const SizedBox(height: 22),
                        reveal(const OrgSectionTitle('Work lists')),
                        const SizedBox(height: 4),
                        reveal(const GeoNote('Tap one to open those voters across the whole panchayat.')),
                        const SizedBox(height: 8),
                        reveal(_WorkLists(
                          t: t,
                          onOpen: (w) => _openAll(filter: w.filter, title: '${tr(w.title)} · ${widget.name}'),
                        )),
                        if (widget.localBodyId != null) ...[
                          const SizedBox(height: 10),
                          reveal(_CheckCard(
                            icon: Icons.people_alt_outlined,
                            title: 'Possible duplicates',
                            subtitle: 'Same name, relative and age listed twice',
                            onTap: () => _push(DuplicateVotersScreen(
                              localBodyId: widget.localBodyId,
                              name: widget.name,
                            )),
                          )),
                          const SizedBox(height: 10),
                          reveal(_CheckCard(
                            icon: Icons.holiday_village_outlined,
                            title: 'Crowded houses',
                            subtitle: 'Many voters on one house number',
                            onTap: () => _push(CrowdedHousesScreen(
                              localBodyId: widget.localBodyId,
                              name: widget.name,
                            )),
                          )),
                        ],
                      ],
                      const SizedBox(height: 22),
                      reveal(OrgSectionTitle(
                        _view == _View.branches ? 'Branches' : 'Booths',
                        trailing: Text(
                          _view == _View.branches
                              ? '${BranchTotals.of(_slices).where((b) => b.branchId != null).length}'
                              : '${booths.length}',
                          style: const TextStyle(color: OrgColors.muted, fontSize: 14, fontWeight: FontWeight.w800),
                        ),
                      )),
                      const SizedBox(height: 10),
                      if (_slices.isNotEmpty) ...[
                        _Switch(
                          view: _view,
                          onChanged: (v) => setState(() {
                            _view = v;
                            _query = '';
                          }),
                        ),
                        const SizedBox(height: 10),
                      ],
                      if (_view == _View.branches && _slices.isNotEmpty) ..._branchList(reveal) else ..._boothList(booths, reveal),
                      const SizedBox(height: 18),
                      reveal(_AddVotersCard(onTap: () => _push(const RollUploadScreen()))),
                    ],
                  ],
                ),
              ),
            ],
          ),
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

  List<Widget> _boothList(List<BoothOverview> booths, Widget Function(Widget) reveal) {
    final q = _query.trim().toLowerCase();
    final shown = booths
        .where((b) => q.isEmpty || '${b.partNumber}' == q || (b.stationName ?? '').toLowerCase().contains(q))
        .toList();
    return [
      if (booths.length > 8) _search('Find a booth by number or school'),
      if (shown.isEmpty)
        const EmptyHint(icon: Icons.search_off_rounded, message: 'No booths match.')
      else
        for (final b in shown)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: reveal(_BoothCard(booth: b, onTap: () => _openBooth(b))),
          ),
    ];
  }

  List<Widget> _branchList(Widget Function(Widget) reveal) {
    final branches = BranchTotals.of(_slices);
    final linked = branches.where((b) => b.branchId != null).toList();
    final canLink = _slices.any((s) => s.canLink);
    return [
      if (canLink) ...[
        reveal(LinkHousesCard(
          started: linked.isNotEmpty,
          onTap: () => _push(BranchLinksScreen(localBodyId: widget.localBodyId!, name: widget.name)),
        )),
        const SizedBox(height: 10),
      ],
      if (linked.isEmpty && !canLink)
        const EmptyHint(icon: Icons.account_tree_outlined, message: 'Houses here are not linked to party branches yet.')
      else if (linked.isNotEmpty)
        for (final b in branches)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: reveal(BranchVotersCard(branch: b, onTap: () => _openBranch(b))),
          ),
    ];
  }
}

// ------------------------------------------------------------------ header

class _Hero extends StatelessWidget {
  const _Hero({
    required this.name,
    required this.localBodyId,
    required this.canManage,
    required this.booths,
    required this.t,
    required this.onSearch,
  });

  final String name;
  final String? localBodyId;
  final bool canManage;
  final List<BoothOverview>? booths;
  final OverviewTotals? t;
  final VoidCallback? onSearch;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final repo = GeoRepository.instance;
    final lb = repo.localBody(localBodyId);
    final acs = localBodyId == null
        ? (booths ?? const []).map((b) => '${b.acNumber} ${b.acName}').toSet().join(', ')
        : repo.constituenciesOf(localBodyId!).map((a) => '${a.number} ${a.name}').join(', ');
    final t = this.t;
    Widget stat(String value, String label) => Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(value, style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900)),
              Text(label, style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 11.5)),
            ],
          ),
        );
    return Container(
      decoration: const BoxDecoration(
        gradient: OrgColors.header,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(8, top + 4, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconButton(
                tooltip: tr('Back'),
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 20),
              ),
              const Spacer(),
              if (localBodyId != null && canManage)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Material(
                    color: Colors.white.withValues(alpha: 0.14),
                    shape: StadiumBorder(side: BorderSide(color: Colors.white.withValues(alpha: 0.3))),
                    child: InkWell(
                      customBorder: const StadiumBorder(),
                      onTap: () => PlaceAccessScreen.open(context, AccessPlace.localBody(localBodyId!, name)),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.admin_panel_settings_outlined, color: Colors.white, size: 15),
                            SizedBox(width: 4),
                            Text('Access',
                                style: TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              if (lb != null || acs.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.location_on_outlined, color: Colors.white, size: 14),
                      const SizedBox(width: 4),
                      Text(
                        acs.isEmpty ? lb!.bodyType : '$acs constituency',
                        style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 0, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Flexible(
                      child: Text(name,
                          style: const TextStyle(
                              color: Colors.white, fontSize: 30, fontWeight: FontWeight.w900, height: 1.05)),
                    ),
                    if (lb?.nameMl != null) ...[
                      const SizedBox(width: 10),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 3),
                        child: Text(lb!.nameMl!,
                            style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 15)),
                      ),
                    ],
                  ],
                ),
                Text(
                  lb?.bodyType ?? 'Booths not yet in a panchayat',
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 13),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    stat(t == null ? '–' : voterNum(t.total), 'Voters'),
                    stat(t == null ? '–' : voterNum(t.households), 'Families'),
                    stat(t == null ? '–' : '${t.booths}', 'Booths'),
                  ],
                ),
                if (onSearch != null) ...[
                  const SizedBox(height: 16),
                  Material(
                    color: Colors.white,
                    shape: const StadiumBorder(),
                    child: InkWell(
                      customBorder: const StadiumBorder(),
                      onTap: onSearch,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        child: Row(
                          children: [
                            const Icon(Icons.search_rounded, color: OrgColors.brandRed),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text('Find a voter in $name',
                                  style: const TextStyle(color: OrgColors.muted, fontSize: 14)),
                            ),
                            const Icon(Icons.tune_rounded, color: OrgColors.muted, size: 20),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ cards

/// A ring that fills to [value], with a big label inside.
class VoterRing extends StatelessWidget {
  const VoterRing({super.key, required this.value, required this.label, this.caption, this.size = 84});

  final double value;
  final String label;
  final String? caption;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colour = value >= 0.5 ? OrgColors.success : value >= 0.2 ? OrgColors.warning : OrgColors.brandRed;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        fit: StackFit.expand,
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: value),
            duration: const Duration(milliseconds: 900),
            curve: Curves.easeOutCubic,
            builder: (context, v, _) => CircularProgressIndicator(
              value: v,
              strokeWidth: size / 10.5,
              strokeCap: StrokeCap.round,
              backgroundColor: OrgColors.line,
              color: colour,
            ),
          ),
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(label,
                    style: TextStyle(color: colour, fontSize: size / 4.4, fontWeight: FontWeight.w900, height: 1)),
                if (caption != null)
                  Text(caption!, style: TextStyle(color: OrgColors.muted, fontSize: size / 8)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// How far house visits have got, and the button to carry on.
class _VisitsCard extends StatelessWidget {
  const _VisitsCard({required this.t, required this.onStart});

  final OverviewTotals t;
  final VoidCallback? onStart;

  @override
  Widget build(BuildContext context) {
    final left = t.total - t.updated;
    final pct = voterPct(t.updated, t.total);
    return OrgCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              VoterRing(value: t.total == 0 ? 0 : t.updated / t.total, label: '$pct%', caption: tr('visited')),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('House visits',
                        style: TextStyle(color: OrgColors.text, fontSize: 16, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    Text('${voterNum(t.updated)} of ${voterNum(t.total)} voters updated',
                        style: const TextStyle(color: OrgColors.text, fontSize: 13)),
                    const SizedBox(height: 2),
                    Text(
                      left == 0 ? 'Every voter is updated.' : '${voterNum(left)} still to visit',
                      style: TextStyle(
                        color: left == 0 ? OrgColors.success : OrgColors.brandRed,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (t.lastUpdate != null)
                      Text('Last update ${tr(voterDay(t.lastUpdate!))}',
                          style: const TextStyle(color: OrgColors.muted, fontSize: 11.5)),
                  ],
                ),
              ),
            ],
          ),
          if (left > 0 && onStart != null) ...[
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: onStart,
              style: orgFilledButton,
              icon: const Icon(Icons.door_front_door_rounded),
              label: const Text('Start visiting'),
            ),
          ],
        ],
      ),
    );
  }
}

/// With us / undecided / against, among the voters marked so far.
class _StandCard extends StatelessWidget {
  const _StandCard({required this.t});

  final OverviewTotals t;

  @override
  Widget build(BuildContext context) {
    final marked = t.assessed;
    final undecided = t.leanings[VoterLeaning.undecided] ?? 0;
    final against = (t.leanings[VoterLeaning.leaningAway] ?? 0) + (t.leanings[VoterLeaning.opposed] ?? 0);
    Widget big(int n, String label, Color color) => Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(voterNum(n), style: TextStyle(color: color, fontSize: 22, fontWeight: FontWeight.w900, height: 1.1)),
              Text(label, style: const TextStyle(color: OrgColors.muted, fontSize: 11.5)),
            ],
          ),
        );
    return OrgCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text('Where people stand',
                    style: TextStyle(color: OrgColors.text, fontSize: 16, fontWeight: FontWeight.w800)),
              ),
              Text('${voterNum(marked)} marked',
                  style: const TextStyle(color: OrgColors.muted, fontSize: 12, fontWeight: FontWeight.w600)),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              big(t.withUs, 'With us', VoterLeaning.supporter.color),
              big(undecided, 'Undecided', VoterLeaning.undecided.color),
              big(against, 'Against', VoterLeaning.opposed.color),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: SizedBox(
              height: 10,
              child: marked == 0
                  ? Container(color: OrgColors.line)
                  : Row(
                      children: [
                        for (final l in VoterLeaning.values)
                          if ((t.leanings[l] ?? 0) > 0)
                            Expanded(flex: t.leanings[l]!, child: Container(color: l.color)),
                      ],
                    ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            marked == 0
                ? 'No one marked yet. Workers mark this during house visits.'
                : 'Only what workers saw or heard in person. ${voterNum(t.total - marked)} not marked yet.',
            style: const TextStyle(color: OrgColors.muted, fontSize: 11.5, height: 1.35),
          ),
        ],
      ),
    );
  }
}

/// A list of voters to work on, with its count.
class _WorkList {
  const _WorkList(this.icon, this.title, this.color, this.filter, this.count, {this.always = false});

  final IconData icon;
  final String title;
  final Color color;
  final VoterFilter filter;
  final int Function(OverviewTotals) count;

  /// Shown even at zero.
  final bool always;

  static final all = <_WorkList>[
    _WorkList(Icons.door_front_door_outlined, 'Not visited', OrgColors.brandRed,
        const VoterFilter(updated: false), (t) => t.total - t.updated,
        always: true),
    _WorkList(Icons.help_outline_rounded, 'Undecided', VoterLeaning.undecided.color,
        const VoterFilter(leaning: 'undecided'), (t) => t.leanings[VoterLeaning.undecided] ?? 0,
        always: true),
    _WorkList(Icons.favorite_rounded, 'Supporters', VoterLeaning.supporter.color,
        const VoterFilter(leaning: 'supporter'), (t) => t.leanings[VoterLeaning.supporter] ?? 0,
        always: true),
    _WorkList(VoterNeed.followUp.icon, 'Visit again', OrgColors.brandRed, const VoterFilter(need: 'follow_up'),
        (t) => t.needs[VoterNeed.followUp] ?? 0),
    _WorkList(VoterNeed.transport.icon, 'Transport', OrgColors.info, const VoterFilter(need: 'transport'),
        (t) => t.needs[VoterNeed.transport] ?? 0),
    _WorkList(VoterNeed.homeVote.icon, 'Home voting', OrgColors.info, const VoterFilter(need: 'home_vote'),
        (t) => t.needs[VoterNeed.homeVote] ?? 0),
    _WorkList(Icons.flight_takeoff_rounded, 'Abroad', OrgColors.warning, const VoterFilter(status: 'abroad'),
        (t) => t.statuses[VoterStatus.abroad] ?? 0),
    _WorkList(Icons.person_add_alt_rounded, 'Age 18–21', const Color(0xFF6A4BB5),
        const VoterFilter(ageMax: 21), (t) => t.firstTime,
        always: true),
  ];
}

class _WorkLists extends StatelessWidget {
  const _WorkLists({required this.t, required this.onOpen});

  final OverviewTotals t;
  final ValueChanged<_WorkList> onOpen;

  @override
  Widget build(BuildContext context) {
    final lists = [
      for (final w in _WorkList.all)
        if (w.always || w.count(t) > 0) w,
    ];
    return LayoutBuilder(
      builder: (context, c) {
        final width = (c.maxWidth - 10) / 2;
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final w in lists)
              SizedBox(
                width: width,
                child: Material(
                  color: OrgColors.cardTop,
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => onOpen(w),
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: OrgColors.line),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: w.color.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(11),
                            ),
                            child: Icon(w.icon, color: w.color, size: 19),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(voterNum(w.count(t)),
                                    style: TextStyle(
                                        color: w.color, fontSize: 17, fontWeight: FontWeight.w900, height: 1.1)),
                                Text(w.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        color: OrgColors.text, fontSize: 12, fontWeight: FontWeight.w600)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _BoothCard extends StatelessWidget {
  const _BoothCard({required this.booth, required this.onTap});

  final BoothOverview booth;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final b = booth;
    final value = b.total == 0 ? 0.0 : b.updated / b.total;
    final against = (b.leanings[VoterLeaning.leaningAway] ?? 0) + (b.leanings[VoterLeaning.opposed] ?? 0);
    return OrgCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(14, 14, 10, 14),
      child: Row(
        children: [
          Column(
            children: [
              Container(
                width: 50,
                height: 50,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  gradient: OrgColors.header,
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: [
                    BoxShadow(
                      color: OrgColors.brandRed.withValues(alpha: 0.25),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Text('${b.partNumber}',
                    style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w900)),
              ),
              const SizedBox(height: 4),
              const Text('BOOTH',
                  style: TextStyle(
                      color: OrgColors.muted, fontSize: 9.5, fontWeight: FontWeight.w800, letterSpacing: 1)),
            ],
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(b.stationName ?? 'Booth ${b.partNumber}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: OrgColors.text, fontSize: 14.5, fontWeight: FontWeight.w800, height: 1.3)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  children: [
                    MetaText(icon: Icons.groups_outlined, text: '${voterNum(b.total)} voters'),
                    MetaText(icon: Icons.home_outlined, text: '${voterNum(b.households)} families'),
                    if (b.withUs > 0 || against > 0)
                      MetaText(
                        icon: Icons.favorite_rounded,
                        text: '${voterNum(b.withUs)} with us',
                        color: VoterLeaning.supporter.color,
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: value,
                          minHeight: 6,
                          backgroundColor: OrgColors.line,
                          color: OrgColors.success,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text('${voterPct(b.updated, b.total)}% visited',
                        style: const TextStyle(color: OrgColors.muted, fontSize: 11.5, fontWeight: FontWeight.w700)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 4),
          const Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
        ],
      ),
    );
  }
}

/// Opens the page that links houses to branches.
class LinkHousesCard extends StatelessWidget {
  const LinkHousesCard({super.key, required this.started, required this.onTap});

  /// Some houses are linked already.
  final bool started;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => OrgCard(
        onTap: onTap,
        borderColor: OrgColors.brandRed.withValues(alpha: 0.35),
        child: Row(
          children: [
            const Icon(Icons.add_link_rounded, color: OrgColors.brandRed),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Houses to branches',
                      style: TextStyle(color: OrgColors.text, fontSize: 15.5, fontWeight: FontWeight.w800)),
                  Text(
                      started
                          ? 'See or change which houses each branch looks after'
                          : 'Choose which branch looks after each booth\'s houses',
                      style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
          ],
        ),
      );
}

/// One branch's voters in this panchayat (or the ones with no branch yet).
class BranchVotersCard extends StatelessWidget {
  const BranchVotersCard({super.key, required this.branch, required this.onTap});

  final BranchTotals branch;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final b = branch;
    final none = b.branchId == null;
    final color = none ? OrgColors.warning : OrgColors.brandRed;
    return OrgCard(
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(shape: BoxShape.circle, color: color.withValues(alpha: 0.08)),
            child: Icon(none ? Icons.link_off_rounded : Icons.account_tree_rounded, color: color, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(b.branchName ?? 'No branch yet',
                    style: const TextStyle(color: OrgColors.text, fontSize: 14.5, fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  children: [
                    MetaText(icon: Icons.groups_outlined, text: '${voterNum(b.voters)} voters'),
                    MetaText(icon: Icons.home_outlined, text: '${voterNum(b.families)} families'),
                    if (b.withUs > 0)
                      MetaText(
                        icon: Icons.favorite_rounded,
                        text: '${voterNum(b.withUs)} with us',
                        color: VoterLeaning.supporter.color,
                      ),
                    MetaText(icon: Icons.how_to_vote_outlined, text: 'Booth ${b.booths.join(', ')}'),
                  ],
                ),
                const SizedBox(height: 8),
                UpdateProgress(done: b.updated, total: b.voters, compact: true),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
        ],
      ),
    );
  }
}

/// By booth | By branch: the same voters, two ways.
class _Switch extends StatelessWidget {
  const _Switch({required this.view, required this.onChanged});

  final _View view;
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
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 18, color: on ? Colors.white : OrgColors.muted),
                  const SizedBox(width: 6),
                  Text(label,
                      style: TextStyle(
                          color: on ? Colors.white : OrgColors.text, fontSize: 14, fontWeight: FontWeight.w800)),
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
          tab(_View.booths, Icons.how_to_vote_rounded, 'By booth'),
          const SizedBox(width: 4),
          tab(_View.branches, Icons.account_tree_rounded, 'By branch'),
        ],
      ),
    );
  }
}

/// Nothing loaded here yet: one clear next step.
class _NoListsYet extends StatelessWidget {
  const _NoListsYet({required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return OrgCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(shape: BoxShape.circle, color: OrgColors.brandRed.withValues(alpha: 0.08)),
            child: const Icon(Icons.upload_file_rounded, color: OrgColors.brandRed, size: 30),
          ),
          const SizedBox(height: 12),
          const Text('No voter lists here yet',
              style: TextStyle(color: OrgColors.text, fontSize: 17, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          const Text(
            'Upload the roll PDFs for this panchayat\'s booths. Voters load automatically.',
            textAlign: TextAlign.center,
            style: TextStyle(color: OrgColors.muted, fontSize: 13, height: 1.4),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: onAdd,
            style: orgFilledButton,
            icon: const Icon(Icons.upload_file_rounded),
            label: const Text('Add voters'),
          ),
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
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: OrgColors.brandRed.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.upload_file_rounded, color: OrgColors.brandRed),
          ),
          const SizedBox(width: 12),
          const Expanded(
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
          const Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
        ],
      ),
    );
  }
}


/// A roll check to open: possible duplicates, crowded houses.
class _CheckCard extends StatelessWidget {
  const _CheckCard({required this.icon, required this.title, required this.subtitle, required this.onTap});

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: OrgColors.cardTop,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: OrgColors.line),
          ),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: OrgColors.warning.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(icon, color: OrgColors.warning, size: 19),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: const TextStyle(color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w700)),
                    Text(subtitle, style: const TextStyle(color: OrgColors.muted, fontSize: 12)),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
            ],
          ),
        ),
      ),
    );
  }
}
