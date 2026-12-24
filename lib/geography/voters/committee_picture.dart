import 'dart:math' as math;

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;

import '../../home/party_style.dart';
import '../../l10n/l10n.dart';
import '../../organisation/data/org_models.dart';
import '../../organisation/org_ui.dart';
import '../geo_repository.dart';
import 'committee_tree.dart';
import 'election/election_card.dart';
import 'voter_atlas.dart';
import 'voter_big_picture.dart';
import 'voter_dashboard_screen.dart';
import 'voter_data.dart';
import 'voter_field_map.dart';
import 'voter_state_overview.dart' show PeopleChart, VisitPlanner;
import 'voter_widgets.dart';
import 'voters_ui.dart';

// The map and the graphs for every level below the State: a district, area,
// local or branch secretary on the Voters tab ([MyPicture]), and any
// committee opened from the tree ([CommitteeScreen]). The graph of the
// committees under it leads to their own pages, so one goes down the tree
// page by page. Numbers only, and only what the person may count: the
// database answers for their own committees and nothing else.

/// A branch goes to its dashboard, any other committee to its own page.
Future<void> openCommittee(BuildContext context, TreeUnit u) =>
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => u.level == OrgLevel.branch
          ? VoterDashboardScreen(scope: VoterScope.branch(null, u.id), title: u.name)
          : CommitteeScreen(unit: u),
    ));

/// The person's own area, on the Voters tab.
class MyPicture extends StatefulWidget {
  const MyPicture({super.key, required this.booths, required this.reload, required this.tree});

  final List<BoothOverview> booths;

  /// Changes when the page is refreshed.
  final int reload;

  /// Whether there are committees under them.
  final bool tree;

  @override
  State<MyPicture> createState() => _MyPictureState();
}

class _MyPictureState extends State<MyPicture> {
  BigPicture? _p;
  TreeLevel? _level;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(MyPicture old) {
    super.didUpdateWidget(old);
    if (old.reload != widget.reload) _load();
  }

  Future<void> _load() async {
    if (_failed) setState(() => _failed = false);
    try {
      final r = await Future.wait<Object?>([
        BigPicture.load(),
        if (widget.tree) TreeLevel.load(null),
      ]);
      if (!mounted) return;
      setState(() {
        _p = r[0] as BigPicture;
        _level = widget.tree ? r[1] as TreeLevel? : null;
      });
    } catch (e) {
      debugPrint('my picture: $e');
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) => PictureView(
        booths: widget.booths,
        picture: _p,
        level: _level,
        loading: _p == null && !_failed,
        onRetry: _failed && _p == null ? _load : null,
      );
}

/// House visits by week for one branch or booth, under its own dashboard.
class MyWeeks extends StatefulWidget {
  const MyWeeks({super.key, required this.reload});

  final int reload;

  @override
  State<MyWeeks> createState() => _MyWeeksState();
}

class _MyWeeksState extends State<MyWeeks> {
  BigPicture? _p;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(MyWeeks old) {
    super.didUpdateWidget(old);
    if (old.reload != widget.reload) _load();
  }

  Future<void> _load() async {
    try {
      final p = await BigPicture.load();
      if (mounted) setState(() => _p = p);
    } catch (e) {
      // The page is whole without it.
      debugPrint('my weeks: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _p;
    return p == null || p.weeks.isEmpty
        ? const SizedBox.shrink()
        : Padding(padding: const EdgeInsets.only(top: 38), child: WeekChart(p: p));
  }
}

/// One committee: its map, its graphs, and the committees under it.
class CommitteeScreen extends StatefulWidget {
  const CommitteeScreen({super.key, required this.unit});

  final TreeUnit unit;

  @override
  State<CommitteeScreen> createState() => _CommitteeScreenState();
}

class _CommitteeScreenState extends State<CommitteeScreen> {
  /// Its graphs are added up from its branches; above this many that would
  /// take too long, so the graphs start one committee lower.
  static const _most = 60;

  TreeLevel? _level;
  BigPicture? _p;
  List<BoothOverview> _booths = const [];
  bool _loading = true;
  bool _failed = false;

  /// Too many branches to add up here.
  bool get _tooBig => widget.unit.started > _most;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final places = VoterOverviewData.booths();
      final level = await TreeLevel.load(widget.unit.id);
      if (!mounted) return;
      setState(() => _level = level);
      final known = await places;
      if (_tooBig || level == null) {
        // A whole district is still known by its booths.
        if (widget.unit.level == OrgLevel.district) {
          _booths = [for (final b in known) if (fieldMapKey(b.districtName) == widget.unit.id) b];
        }
      } else {
        final all = <VoterDashboard>[];
        final branches = await _branches(level);
        for (var i = 0; i < branches.length; i += 6) {
          all.addAll(await Future.wait([
            for (final b in branches.skip(i).take(6)) VoterDashboard.load(VoterScope.branch(null, b.id)),
          ]));
        }
        _p = _sum(all);
        _booths = _boothsOf(all, known);
      }
      if (mounted) setState(() => _loading = false);
    } catch (e) {
      debugPrint('committee ${widget.unit.id}: $e');
      if (mounted) {
        setState(() {
          _loading = false;
          _failed = true;
        });
      }
    }
  }

  /// Every branch with voters under it.
  static Future<List<TreeUnit>> _branches(TreeLevel level) async {
    final busy = [for (final u in level.children) if (u.voters > 0) u];
    final out = [for (final u in busy) if (u.level == OrgLevel.branch) u];
    for (final u in busy.where((u) => u.level != OrgLevel.branch)) {
      final under = await TreeLevel.load(u.id);
      if (under != null) out.addAll(await _branches(under));
    }
    return out;
  }

  static BigPicture _sum(List<VoterDashboard> all) {
    Map<String, int> add(Map<String, int> Function(VoterDashboard) of) {
      final out = <String, int>{};
      for (final d in all) {
        for (final e in of(d).entries) {
          out[e.key] = (out[e.key] ?? 0) + e.value;
        }
      }
      return out;
    }

    return BigPicture({
      'voters': all.fold(0, (a, d) => a + d.voters),
      'houses': all.fold(0, (a, d) => a + d.houses),
      'visited': all.fold(0, (a, d) => a + d.visited),
      'side': add((d) => d.side),
      'gender': add((d) => d.gender),
      'age': add((d) => d.age),
      'community': add((d) => d.community),
      'job': add((d) => d.job),
      'polling': add((d) => d.polling),
    });
  }

  /// Its part of each booth, placed where the booth is.
  static List<BoothOverview> _boothsOf(List<VoterDashboard> all, List<BoothOverview> known) {
    final place = {for (final b in known) b.partId: b};
    final total = <String, int>{}, visited = <String, int>{};
    for (final b in all.expand((d) => d.booths)) {
      total[b.partId] = (total[b.partId] ?? 0) + b.voters;
      visited[b.partId] = (visited[b.partId] ?? 0) + b.visited;
    }
    return [
      for (final id in total.keys)
        if (place[id] case final b?)
          BoothOverview.fromRow({
            'part_id': id, 'district_id': b.districtId, 'district_name': b.districtName, 'ac_id': b.acId,
            'ac_number': b.acNumber, 'ac_name': b.acName, 'local_body_id': b.localBodyId,
            'local_body_name': b.localBodyName, 'part_number': b.partNumber, 'station_name': b.stationName,
            'total': total[id], 'updated': visited[id],
          }),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final u = _level?.unit ?? widget.unit;
    return Scaffold(
      backgroundColor: Pal.page,
      appBar: AppBar(
        backgroundColor: Pal.page,
        surfaceTintColor: Colors.transparent,
        title: Text(u.level.title, style: Pal.serif(size: 19)),
      ),
      body: RefreshIndicator(
        color: Pal.red,
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(20, 6, 20, 32 + MediaQuery.paddingOf(context).bottom),
          children: [
            VotersHero(
              eyebrow: '',
              name: u.name,
              stats: [
                (voterNum(u.voters), 'Voters'),
                ('${u.branches}', u.branches == 1 ? 'Branch' : 'Branches'),
                (u.marked == 0 ? '–' : voterNum(u.withUs), 'With us'),
              ],
              visited: u.updated,
              total: u.voters,
            ),
            const SizedBox(height: 30),
            if (u.voters == 0) ...[
              const Text('No houses are linked to its branches yet. The map and graphs show once they are.',
                  style: TextStyle(color: Pal.muted, fontSize: 14, height: 1.4)),
              const SizedBox(height: 30),
            ],
            PictureView(
              booths: _booths,
              picture: _p,
              level: _level,
              loading: _loading,
              onRetry: _failed ? _load : null,
              part: true,
              note: _tooBig ? tr('Age, job and community show on the pages of the committees under it.') : null,
            ),
          ],
        ),
      ),
    );
  }
}

/// The map and the graphs, one under the other.
class PictureView extends StatefulWidget {
  const PictureView({
    super.key,
    required this.booths,
    required this.picture,
    required this.level,
    this.loading = false,
    this.onRetry,
    this.part = false,
    this.note,
  });

  final List<BoothOverview> booths;
  final BigPicture? picture;

  /// The committee and those under it; null when there are none.
  final TreeLevel? level;
  final bool loading;
  final VoidCallback? onRetry;

  /// Only a part of the voters of each booth: its visits are known booth by
  /// booth, not who is with us.
  final bool part;
  final String? note;

  @override
  State<PictureView> createState() => _PictureViewState();
}

class _PictureViewState extends State<PictureView> {
  final _wall = GlobalKey();

  /// 'd-kannur' -> 'Kannur', as the election data names districts.
  static String _districtName(String key) {
    final k = key.startsWith('d-') ? key.substring(2) : key;
    return k[0].toUpperCase() + k.substring(1);
  }

  /// The constituency whose booths are shown, where there are several.
  String? _ac;

  late List<AcStat> _stats = AcStat.from(widget.booths);

  @override
  void didUpdateWidget(PictureView old) {
    super.didUpdateWidget(old);
    if (old.booths != widget.booths) _stats = AcStat.from(widget.booths);
  }

  void _toBooths(AcStat a) {
    setState(() => _ac = a.id);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = _wall.currentContext;
      if (c != null) {
        Scrollable.ensureVisible(c, duration: const Duration(milliseconds: 420), curve: Curves.easeInOutCubic, alignment: 0.08);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.picture;
    final level = widget.level;
    final stats = _stats;
    final districts = {for (final a in stats) AcShapes.districtOf(a.number)};
    final shownAc = stats.where((a) => a.id == _ac).firstOrNull ?? stats.firstOrNull;
    final parts = <Widget>[
      if (stats.isNotEmpty && !districts.contains(null))
        KeralaAtlas(
          key: ValueKey('map-${widget.part}-${stats.length}'),
          stats: stats,
          district: districts.length == 1 ? districts.first : null,
          chosen: stats.length == 1 ? stats.first.number : null,
          compare: false,
          inset: 0,
          height: districts.length == 1 ? 340 : 446,
          layers: widget.part
              ? const [AtlasLayer.visits]
              : [AtlasLayer.visits, AtlasLayer.withUs, AtlasLayer.lead, if (stats.length > 3) AtlasLayer.goFirst],
          onOpenAc: stats.length > 1 ? _toBooths : null,
        ),
      // A district secretary gets the election picture of their district.
      if (!widget.part && districts.length == 1 && districts.first != null && GeoRepository.instance.voterAccess.level == 'district')
        ElectionPictureCard(district: _districtName(districts.first!)),
      if (level != null && level.children.isNotEmpty) UnderChart(level: level),
      if (widget.onRetry != null)
        PaperCard(
          onTap: widget.onRetry,
          child: const EmptyHint(icon: Icons.cloud_off_rounded, message: 'Could not load. Tap to try again.'),
        )
      else if (widget.loading)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 24),
          child: Center(child: CircularProgressIndicator(color: Pal.red, strokeWidth: 2.5)),
        ),
      if (p != null && p.voters > 0) ...[
        if (p.weeks.isNotEmpty) WeekChart(p: p),
        _Sides(p: p),
        PeopleChart(p: p),
      ],
      if (widget.note != null)
        m.Text(widget.note!, style: const TextStyle(color: Pal.muted, fontSize: 13.5, height: 1.4)),
      if (shownAc != null)
        Column(key: _wall, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (stats.length > 1) ...[
            SizedBox(
              height: 40,
              child: ListView(scrollDirection: Axis.horizontal, clipBehavior: Clip.none, children: [
                for (final a in stats)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: SoftChip(
                        label: '${a.number} ${tr(a.name)}', selected: a == shownAc, onTap: () => setState(() => _ac = a.id)),
                  ),
              ]),
            ),
            const SizedBox(height: 18),
          ],
          BoothWall(
            key: ValueKey('wall-${shownAc.id}'),
            booths: shownAc.booths,
            visitsOnly: widget.part,
            onOpen: (b) => openVoterDashboard(context, VoterScope.booth(b.partId), '${tr('Booth')} ${b.partNumber}'),
          ),
        ]),
      // A pace needs a full week of visits behind it.
      if (p != null && p.voters > p.visited && p.weeks.take(math.max(0, p.weeks.length - 1)).any((w) => w.visits > 0))
        VisitPlanner(p: p, where: 'visits a week in all'),
      if (level != null)
        VoterSection(
          title: 'All figures',
          line: '${level.unit.branches} ${tr(level.unit.branches == 1 ? 'branch' : 'branches')}',
          child: CommitteeFigures(unit: level.unit, onVoters: () => openCommittee(context, level.unit)),
        ),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final (i, w) in parts.indexed) ...[if (i > 0) const SizedBox(height: 38), w],
    ]);
  }
}

// ----------------------------------------------------- the committees under it

enum _Compare {
  visited('Visited'),
  withUs('With us'),
  voters('Voters');

  const _Compare(this.label);
  final String label;
}

/// The committees right under this one as bars; tap one for its own page.
class UnderChart extends StatefulWidget {
  const UnderChart({super.key, required this.level});

  final TreeLevel level;

  @override
  State<UnderChart> createState() => _UnderChartState();
}

class _UnderChartState extends State<UnderChart> {
  _Compare _by = _Compare.visited;
  bool _all = false;

  static const _first = 8;

  @override
  Widget build(BuildContext context) {
    final units = widget.level.children;
    final most = units.fold(1, (a, u) => math.max(a, u.voters));
    // Null: nothing to compare yet.
    double? size(TreeUnit u) => u.voters == 0
        ? null
        : switch (_by) {
            _Compare.visited => u.updatedRate,
            _Compare.withUs => u.fairWithUs,
            _Compare.voters => u.voters / most,
          };
    String value(TreeUnit u) => u.voters == 0
        ? '–'
        : switch (_by) {
            _Compare.visited => '${voterPct(u.updated, u.voters)}%',
            _Compare.withUs => u.fairWithUs == null ? '${voterNum(u.withUs)}/${voterNum(u.marked)}' : '${voterPct(u.withUs, u.marked)}%',
            _Compare.voters => voterNum(u.voters),
          };
    final colour = switch (_by) {
      _Compare.visited => atlasGreen,
      _Compare.withUs => Pal.red,
      _Compare.voters => const Color(0xFF3F6B8C),
    };
    final list = [...units]..sort((a, b) {
        final c = (size(b) ?? -1).compareTo(size(a) ?? -1);
        return c != 0 ? c : b.voters.compareTo(a.voters);
      });
    final shown = _all ? list : list.take(_first).toList();
    final below = units.first.level;
    return VoterSection(
      title: below.plural,
      line: tr(below == OrgLevel.branch ? 'Tap a branch for its dashboard' : 'Tap one for its own map and graphs'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AtlasSwitch<_Compare>(
          values: [for (final c in _Compare.values) (c, c.label)],
          selected: _by,
          onChanged: (c) => setState(() => _by = c),
        ),
        const SizedBox(height: 10),
        for (final u in shown)
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => openCommittee(context, u),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Row(children: [
                      Expanded(
                        child: Text(u.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                color: u.voters == 0 ? Pal.muted : Pal.ink, fontSize: 14.5, fontWeight: FontWeight.w600)),
                      ),
                      const SizedBox(width: 10),
                      if (u.voters == 0)
                        const Text('No voters yet', style: TextStyle(color: Pal.muted, fontSize: 12.5))
                      else
                        m.Text(value(u), style: TextStyle(color: colour, fontSize: 15, fontWeight: FontWeight.w700)),
                    ]),
                    const SizedBox(height: 7),
                    TweenAnimationBuilder<double>(
                      tween: Tween(end: size(u) ?? 0),
                      duration: const Duration(milliseconds: 380),
                      curve: Curves.easeOutCubic,
                      builder: (context, f, _) => ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                            value: f, minHeight: 9, color: colour, backgroundColor: const Color(0xFFF1EDEA)),
                      ),
                    ),
                  ]),
                ),
                const SizedBox(width: 6),
                const Icon(Icons.chevron_right_rounded, color: Pal.muted, size: 21),
              ]),
            ),
          ),
        if (_by == _Compare.withUs && units.any((u) => u.voters > 0 && u.fairWithUs == null))
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text('With fewer than 50 voters noted, the count is shown and there is no bar.',
                style: TextStyle(color: Pal.muted, fontSize: 12.5, height: 1.4)),
          ),
        if (list.length > _first)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => setState(() => _all = !_all),
              style: TextButton.styleFrom(foregroundColor: Pal.red, padding: EdgeInsets.zero),
              child: m.Text(_all ? tr('Show less') : '${tr('Show all')} ${list.length}',
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            ),
          ),
      ]),
    );
  }
}

// --------------------------------------------------------------------- graphs

/// House visits, week by week.
class WeekChart extends StatelessWidget {
  const WeekChart({super.key, required this.p});

  final BigPicture p;

  @override
  Widget build(BuildContext context) {
    final w = p.weeks;
    final top = w.fold(1, (a, x) => math.max(a, x.visits));
    final now = w.last.visits;
    return VoterSection(
      title: 'House visits by week',
      line: now == 0 ? tr('No visits yet this week') : '${voterNum(now)} ${tr('visited this week')}',
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        for (final (i, x) in w.indexed)
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(left: i == 0 ? 0 : 6),
              child: Column(children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: m.Text(x.visits == 0 ? '0' : voterCompact(x.visits),
                      style: TextStyle(
                          color: x.visits == 0 ? Pal.muted : Pal.ink, fontSize: 12.5, fontWeight: FontWeight.w600)),
                ),
                const SizedBox(height: 4),
                Container(
                  height: math.max(3, 110 * x.visits / top),
                  decoration: BoxDecoration(
                    color: x.visits == 0
                        ? const Color(0xFFE9E3DF)
                        : i == w.length - 1
                            ? atlasGreen
                            : const Color(0xFF8CC7A6),
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(5)),
                  ),
                ),
                const SizedBox(height: 6),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: m.Text('${x.start.day}/${x.start.month}', style: const TextStyle(color: Pal.muted, fontSize: 11.5)),
                ),
              ]),
            ),
          ),
      ]),
    );
  }
}

/// Which side, among the voters noted.
class _Sides extends StatelessWidget {
  const _Sides({required this.p});

  final BigPicture p;

  @override
  Widget build(BuildContext context) {
    final noted = p.noted;
    int n(VoterSide s) => p.side[s.db] ?? 0;
    return VoterSection(
      title: 'Which side',
      line: noted == 0
          ? tr('Shows after the first house visits')
          : '${voterNum(noted)} ${tr('voters noted so far')}',
      child: noted == 0
          ? Container(height: 26, color: const Color(0xFFF1EDEA))
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              // Two voters noted, both ours, must not look like a red district.
              if (noted >= TreeUnit.fair)
                SizedBox(
                  height: 26,
                  child: Row(children: [
                    for (final s in VoterSide.values)
                      if (n(s) > 0)
                        Expanded(
                          flex: math.max(1, n(s) * 1000 ~/ noted),
                          child: Container(margin: const EdgeInsets.only(right: 2), color: s.color),
                        ),
                  ]),
                )
              else
                const Text('The bar shows once 50 voters are noted.',
                    style: TextStyle(color: Pal.muted, fontSize: 13)),
              const SizedBox(height: 12),
              Wrap(spacing: 18, runSpacing: 8, children: [
                for (final s in VoterSide.values)
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    Container(width: 10, height: 10, color: s.color),
                    const SizedBox(width: 6),
                    m.Text('${tr(s.label)} ${noted < 50 ? voterNum(n(s)) : '${voterPct(n(s), noted)}%'}',
                        style: const TextStyle(color: Pal.inkSoft, fontSize: 13.5)),
                  ]),
              ]),
            ]),
    );
  }
}
