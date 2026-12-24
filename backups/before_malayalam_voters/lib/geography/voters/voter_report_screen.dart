import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;

import '../../home/page_bar.dart';
import '../../home/party_style.dart';
import '../../l10n/l10n.dart';
import '../../organisation/org_ui.dart';
import '../../organisation/utils/org_format.dart' show formatDate;
import '../geo_repository.dart';
import 'voter_atlas.dart';
import 'voter_dashboard_screen.dart' show VoterDashboard;
import 'voter_data.dart';
import 'voter_demo.dart' show voterRpc;
import 'voter_list_screen.dart';
import 'voter_walk.dart';
import 'voter_who.dart';
import 'voter_widgets.dart' show voterNum;
import 'voter_work_cards.dart';
import 'voters_ui.dart' show WordTabs;

// The report of a branch or a booth, in graphs, on three pages:
//   Where we stand  who is ahead, what next, how many more we need
//   The work        when we finish, which street
//   The people      who is with us, what holds others back, whole houses
// Each part answers one question in one sentence with its picture.
// Numbers only, all from `voter_report`. Shares are given from 50 noted
// voters (20 for a group), so a few visits don't mislead. Side is never
// crossed with community.

int _n(Object? v) => v == null ? 0 : (v as num).toInt();

/// A group of voters and which side they are on.
class ReportCut {
  ReportCut(Map<String, dynamic> r)
      : key = '${r['key'] ?? ''}',
        nameEn = r['name_en'] as String?,
        nameMl = r['name_ml'] as String?,
        booth = _n(r['part_number']),
        houses = _n(r['houses']),
        housesLeft = _n(r['houses_left']),
        voters = _n(r['voters']),
        visited = _n(r['visited']),
        side = {for (final s in VoterSide.values) s: _n(r[s.db])};

  final String key;
  final String? nameEn;
  final String? nameMl;
  final int booth;
  final int houses;
  final int housesLeft;
  final int voters;
  final int visited;
  final Map<VoterSide, int> side;

  int get noted => side.values.fold(0, (a, b) => a + b);
  int get ours => side[VoterSide.ours]!;
  double get share => noted == 0 ? 0 : ours / noted;
}

class VoterReport {
  VoterReport(Map<String, dynamic> j)
      : all = ReportCut((j['all'] as Map).cast<String, dynamic>()),
        age = _cuts(j['age']),
        gender = _cuts(j['gender']),
        job = _cuts(j['job']),
        streets = _cuts(j['streets']),
        homes = {for (final e in ((j['homes'] as Map?) ?? const {}).entries) '${e.key}': _n(e.value)},
        groups = {for (final e in ((j['groups'] as Map?) ?? const {}).entries) '${e.key}': _n(e.value)},
        weeks = [
          for (final w in j['weeks'] as List? ?? const [])
            (start: DateTime.parse('${(w as Map)['start']}'), visits: _n(w['visits'])),
        ];

  static List<ReportCut> _cuts(Object? v) =>
      [for (final r in v as List? ?? const []) ReportCut((r as Map).cast<String, dynamic>())];

  final ReportCut all;
  final List<ReportCut> age;
  final List<ReportCut> gender;
  final List<ReportCut> job;
  final List<ReportCut> streets;

  /// Houses by what the people in them said: ours, mixed, neutral, against, none.
  final Map<String, int> homes;
  final Map<String, int> groups;
  final List<({DateTime start, int visits})> weeks;

  static Future<VoterReport> load(VoterScope scope) async {
    final r = await voterRpc('voter_report', params: {'p_branch_id': scope.branchId, 'p_part_id': scope.partId});
    return VoterReport((r as Map).cast<String, dynamic>());
  }
}

/// The way in, on the page of a branch or booth.
class VoterReportCard extends StatelessWidget {
  const VoterReportCard({
    super.key,
    this.title = 'Full report',
    this.line = 'Who is ahead, what to do next, when we finish',
    required this.onTap,
  });

  final String title;
  final String line;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: _Cover.dark,
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 14, 16),
            child: Row(children: [
              const SizedBox(width: 46, height: 40, child: CustomPaint(painter: _MiniBars())),
              const SizedBox(width: 16),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: Pal.serif(size: 19, color: Colors.white)),
                  const SizedBox(height: 2),
                  Text(line,
                      style: const TextStyle(color: _Cover.pale, fontSize: 12.5, height: 1.3)),
                ]),
              ),
              const SizedBox(width: 8),
              const Icon(Icons.arrow_forward_rounded, color: Pal.goldLight, size: 22),
            ]),
          ),
        ),
      );
}

class _MiniBars extends CustomPainter {
  const _MiniBars();

  @override
  void paint(Canvas canvas, Size size) {
    const h = [0.42, 0.62, 0.5, 0.78, 1.0];
    final w = size.width / (h.length * 1.55);
    for (final (i, v) in h.indexed) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTWH(i * w * 1.6, size.height * (1 - v), w, size.height * v), Radius.circular(w * 0.35)),
        Paint()..color = i == h.length - 1 ? Pal.goldLight : _Cover.onDark[VoterSide.ours]!,
      );
    }
  }

  @override
  bool shouldRepaint(_MiniBars old) => false;
}

enum _By {
  age('Age'),
  gender('Men, women'),
  job('Job');

  const _By(this.label);
  final String label;
}

enum _Page {
  stand('Where we stand'),
  work('The work'),
  people('The people');

  const _Page(this.label);
  final String label;
}

class VoterReportScreen extends StatefulWidget {
  const VoterReportScreen({super.key, required this.scope, required this.title});

  final VoterScope scope;
  final String title;

  @override
  State<VoterReportScreen> createState() => _VoterReportScreenState();
}

class _VoterReportScreenState extends State<VoterReportScreen> {
  VoterReport? _r;
  bool _failed = false;
  _By _by = _By.age;
  _Page _page = _Page.stand;

  /// For "The people"; the report works without them.
  VoterDashboard? _d;
  VoterWalk? _w;
  final _scroll = ScrollController();
  int? _won;
  int? _finish;
  bool _allStreets = false;

  static const _enough = 50;
  static const _few = 20;

  bool get _names => GeoRepository.instance.seesVoterNames;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _extras() async {
    try {
      final d = await VoterDashboard.load(widget.scope);
      if (mounted) setState(() => _d = d);
      // What holds people back is with their names: only for those who see them.
      if (!_names) return;
      final w = await VoterWalk.load(widget.scope);
      if (mounted) setState(() => _w = w);
    } catch (e) {
      debugPrint('voter report, people: $e');
    }
  }

  Future<void> _load() async {
    if (_failed) setState(() => _failed = false);
    unawaited(_extras());
    try {
      final r = await VoterReport.load(widget.scope);
      if (mounted) setState(() => _r = r);
    } catch (e) {
      debugPrint('voter report: $e');
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _list(String label, VoterFilter f) async {
    if (!_names) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => VoterListScreen(scope: widget.scope, title: '${tr(label)} · ${widget.title}', filter: f),
    ));
    if (mounted) _load();
  }

  static String _pct(num share) => '${(share * 100).round()}%';

  String _street(ReportCut s) {
    final ml = AppLanguage.instance.isMalayalam;
    final name = (ml ? s.nameMl ?? s.nameEn : s.nameEn ?? s.nameMl)?.trim() ?? '';
    return name.isEmpty ? '${tr('Street')} ${s.key}' : name;
  }

  @override
  Widget build(BuildContext context) {
    final r = _r;
    return Scaffold(
      backgroundColor: Pal.page,
      appBar: palAppBar('Report', subtitle: widget.title),
      body: Column(children: [
        if (r != null && r.all.voters > 0)
          WordTabs<_Page>(
            values: [for (final x in _Page.values) (x, x.label)],
            selected: _page,
            onChanged: (x) {
              setState(() => _page = x);
              if (_scroll.hasClients) _scroll.jumpTo(0);
            },
          ),
        Expanded(child: RefreshIndicator(
        color: Pal.red,
        onRefresh: _load,
        child: ListView(
          controller: _scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(16, 18, 16, 40 + MediaQuery.paddingOf(context).bottom),
          children: r == null
              ? [
                  if (_failed)
                    PaperCard(
                      onTap: _load,
                      child: const EmptyHint(
                          icon: Icons.cloud_off_rounded, message: 'Could not load the report. Tap to try again.'),
                    )
                  else
                    const Padding(
                      padding: EdgeInsets.only(top: 120),
                      child: Center(child: CircularProgressIndicator(color: Pal.red)),
                    ),
                ]
              : r.all.voters == 0
                  ? const [
                      PaperCard(
                        child: EmptyHint(icon: Icons.insert_chart_outlined_rounded, message: 'No voters here yet.'),
                      ),
                    ]
                  : _content(r),
        ),
      )),
      ]),
    );
  }

  List<Widget> _content(VoterReport r) {
    const gap = SizedBox(height: 40);
    Widget inset(Widget child) => Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: child);
    final groups = _groups(r);
    final next = _next(r);
    final parts = switch (_page) {
      _Page.stand => [
          _Cover(all: r.all, enough: _enough),
          if (next.isNotEmpty) inset(VoterSection(title: 'Do this next', child: _Steps(steps: next))),
          if (r.all.noted >= _enough) inset(_half(r.all)),
        ],
      _Page.work => [
          inset(_visits(r)),
          if (r.streets.length > 1) inset(_streets(r.streets)),
        ],
      _Page.people => [
          if (r.all.noted >= _enough) inset(_whoIsWithUs(r)),
          if (_w case final w? when w.people.any((p) => p.hold != null)) inset(_holds(w)),
          if (r.homes.values.fold(0, (a, b) => a + b) - (r.homes['none'] ?? 0) > 0) inset(_homes(r.homes)),
          if (_d case final d?)
            inset(VoterSection(title: 'All our voters', child: VotersWho(d: d, onList: _names ? _list : null))),
          if (groups.isNotEmpty)
            inset(VoterSection(
              title: 'People to remember',
              line: _names ? tr('Tap a group for its list') : null,
              child: VoterTaskGrid(tasks: groups),
            )),
        ],
    };
    return [
      for (final (i, x) in parts.indexed) ...[if (i > 0) gap, x],
      const SizedBox(height: 30),
      const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(Icons.lock_outline_rounded, size: 15, color: Pal.muted),
        SizedBox(width: 8),
        Expanded(
          child: Text('Counted from house visits. It is not a forecast. For our own work only: please keep it private.',
              style: TextStyle(color: Pal.muted, fontSize: 12.5, height: 1.4)),
        ),
      ]),
    ];
  }

  // ------------------------------------------------------- what to do next

  List<_Step> _next(VoterReport r) {
    final a = r.all;
    final canWin = a.side[VoterSide.canWin]!;
    final again = r.groups['visit_again'] ?? 0;
    final street = r.streets.length < 2
        ? null
        : r.streets.reduce((x, y) => y.housesLeft > x.housesLeft ? y : x);
    final bands = [for (final x in r.age) if (x.noted >= _few) x]..sort((x, y) => x.share.compareTo(y.share));
    final weak = a.noted >= _enough && bands.length > 1 && bands.first.share < a.share - 0.04 ? bands.first : null;
    return [
      if (canWin > 0)
        _Step(
          '${tr('Talk to the')} ${voterNum(canWin)} ${tr('voters we can win')}',
          a.noted >= _enough
              ? '${tr('With them, ours goes from')} ${_pct(a.share)} ${tr('to')} ${_pct((a.ours + canWin) / a.noted)}'
              : tr('They lean to us and need one more talk'),
          () => _list('Can win', const VoterFilter(side: 'can_win')),
        ),
      if (again > 0)
        _Step(
          '${tr('Go back to')} ${voterNum(again)} ${tr(again == 1 ? 'voter' : 'voters')}',
          tr('Marked "Visit again" on an earlier visit'),
          () => _list('Visit again', const VoterFilter(need: 'follow_up')),
        ),
      if (street != null && street.housesLeft > 0)
        _Step(
          '${tr('Finish')} ${_street(street)}',
          '${voterNum(street.housesLeft)} ${tr('of')} ${voterNum(street.houses)} ${tr('houses left, the most of any street')}',
          null,
        ),
      if (weak != null)
        _Step(
          '${tr('Talk to voters aged')} ${weak.key}',
          '${tr('Only')} ${_pct(weak.share)} ${tr('ours, against')} ${_pct(a.share)} ${tr('for everyone')}',
          () => _list('Age ${weak.key}', _ageFilter(weak.key)),
        ),
    ];
  }

  static VoterFilter _ageFilter(String key) {
    final p = key.replaceAll('+', '-').split('-');
    return VoterFilter(ageMin: int.parse(p[0]), ageMax: int.tryParse(p[1]));
  }

  // ------------------------------------------------- how many more we need

  Widget _half(ReportCut a) {
    final target = a.noted ~/ 2 + 1;
    final need = target - a.ours;
    final pool = a.side[VoterSide.canWin]! + a.side[VoterSide.neutral]!;
    final won = (_won ?? math.min(math.max(0, need), pool)).clamp(0, pool);
    final total = a.ours + won;
    final past = total >= target;
    return VoterSection(
      title: 'How many more do we need?',
      line: need <= 0
          ? tr('Ours is already more than half of the voters noted')
          : pool < need
              ? '${voterNum(need)} ${tr('more to pass half. Can win and Neutral together are only')} ${voterNum(pool)}, ${tr('so more visits are needed')}'
              : '${voterNum(need)} ${tr('more to pass half.')} ${voterNum(pool)} ${tr('are Can win or Neutral')}',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          m.Text(_pct(total / a.noted),
              style: TextStyle(
                  color: past ? atlasGreen : Pal.red, fontSize: 44, fontWeight: FontWeight.w700, height: 1, letterSpacing: -1.6)),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: m.Text(
                '${voterNum(total)} ${tr('of')} ${voterNum(a.noted)}: ${voterNum(a.ours)} ${tr('ours')}${won > 0 ? ' + ${voterNum(won)} ${tr('won over')}' : ''}',
                style: const TextStyle(color: Pal.inkSoft, fontSize: 13.5, height: 1.35, fontWeight: FontWeight.w500),
              ),
            ),
          ),
        ]),
        const SizedBox(height: 14),
        Semantics(
          label: '${_pct(total / a.noted)} ${tr('ours')}',
          image: true,
          child: SizedBox(
            height: 54,
            child: CustomPaint(
                painter: _HalfPainter(ours: a.ours / a.noted, won: won / a.noted, past: past, half: tr('Half'))),
          ),
        ),
        if (pool > 0) ...[
          SliderTheme(
            data: SliderThemeData(
              activeTrackColor: Pal.red,
              inactiveTrackColor: Pal.redSoft,
              thumbColor: Pal.red,
              overlayColor: Pal.red.withValues(alpha: 0.12),
              trackHeight: 5,
            ),
            child: Slider(
              value: won.toDouble(),
              max: pool.toDouble(),
              divisions: pool,
              semanticFormatterCallback: (v) => '${v.round()} ${tr('won over')}',
              onChanged: (v) => setState(() => _won = v.round()),
            ),
          ),
          const Text('Slide to see what winning over more voters does.',
              textAlign: TextAlign.center, style: TextStyle(color: Pal.muted, fontSize: 12.5)),
        ],
      ]),
    );
  }

  // ------------------------------------------------------ visits and finish

  Widget _visits(VoterReport r) {
    final left = r.all.voters - r.all.visited;
    final w = r.weeks;
    // Full weeks only: the one now running would pull the pace down.
    final full = [for (final x in w.take(math.max(0, w.length - 1))) x.visits];
    final recent = full.length > 3 ? full.sublist(full.length - 3) : full;
    final pace = recent.isEmpty ? 0.0 : recent.fold(0, (a, b) => a + b) / recent.length;
    final atPace = pace == 0 ? null : (left / pace).ceil();
    final weeks = _finish ?? (atPace ?? 4).clamp(1, 12);
    DateTime after(int n) => DateTime.now().add(Duration(days: 7 * n));
    final homesLeft = r.streets.fold(0, (a, s) => a + s.housesLeft);
    final top = w.fold(1, (a, x) => math.max(a, x.visits));
    return VoterSection(
      title: 'When will we finish?',
      line: left == 0
          ? tr('Every voter is visited')
          : atPace == null
              ? '${voterNum(left)} ${tr('voters left. No full week of visits lately.')}'
              : atPace > 52
                  ? '${voterNum(left)} ${tr('voters left. At this pace it takes more than a year.')}'
                  : '${voterNum(left)} ${tr('voters left. At this pace, done by')} ${formatDate(after(atPace))}',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (w.isNotEmpty)
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (final (i, x) in w.indexed)
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(left: i == 0 ? 0 : 7),
                  child: Column(children: [
                    FittedBox(
                      child: m.Text(voterNum(x.visits),
                          style: TextStyle(
                              color: x.visits == 0 ? Pal.muted : Pal.ink, fontSize: 12.5, fontWeight: FontWeight.w600)),
                    ),
                    const SizedBox(height: 5),
                    TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: x.visits / top),
                      duration: Duration(milliseconds: 380 + i * 60),
                      curve: Curves.easeOutCubic,
                      builder: (context, v, _) => Container(
                        height: math.max(3, 116 * v),
                        decoration: BoxDecoration(
                          color: x.visits == 0
                              ? const Color(0xFFE9E3DF)
                              : i == w.length - 1
                                  ? atlasGreen
                                  : const Color(0xFF8CC7A6),
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(7)),
                        ),
                      ),
                    ),
                    const SizedBox(height: 7),
                    FittedBox(
                      child: Text(i == w.length - 1 ? 'Now' : '${x.start.day}/${x.start.month}',
                          style: const TextStyle(color: Pal.muted, fontSize: 11.5)),
                    ),
                  ]),
                ),
              ),
          ]),
        const SizedBox(height: 6),
        const Text('Voters visited each week', style: TextStyle(color: Pal.muted, fontSize: 12.5)),
        if (left > 0) ...[
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            decoration: BoxDecoration(color: const Color(0xFFF1F7F3), borderRadius: BorderRadius.circular(20)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Finish by', style: TextStyle(color: Pal.muted, fontSize: 12.5)),
                    m.Text(formatDate(after(weeks)),
                        style: const TextStyle(color: Pal.ink, fontSize: 19, fontWeight: FontWeight.w700)),
                  ]),
                ),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  m.Text('${voterNum((left / weeks).ceil())} ${tr('voters a week')}',
                      style: const TextStyle(color: atlasGreen, fontSize: 15, fontWeight: FontWeight.w700)),
                  if (homesLeft > 0)
                    m.Text('${tr('about')} ${voterNum((homesLeft / weeks).ceil())} ${tr('houses')}',
                        style: const TextStyle(color: Pal.inkSoft, fontSize: 12.5)),
                ]),
              ]),
              SliderTheme(
                data: SliderThemeData(
                  activeTrackColor: atlasGreen,
                  inactiveTrackColor: const Color(0xFFCFE5D8),
                  thumbColor: atlasGreen,
                  overlayColor: atlasGreen.withValues(alpha: 0.12),
                  trackHeight: 5,
                ),
                child: Slider(
                  value: weeks.toDouble(),
                  min: 1,
                  max: 12,
                  divisions: 11,
                  semanticFormatterCallback: (v) => '${v.round()} ${tr('weeks')}',
                  onChanged: (v) => setState(() => _finish = v.round()),
                ),
              ),
            ]),
          ),
        ],
      ]),
    );
  }

  // --------------------------------------------------------------- streets

  Widget _streets(List<ReportCut> all) {
    final list = [...all]..sort((a, b) => b.housesLeft.compareTo(a.housesLeft));
    final booths = {for (final s in all) s.booth}.length;
    final shown = _allStreets ? list : list.take(8).toList();
    final first = list.first;
    return VoterSection(
      title: 'Street by street',
      line: first.housesLeft == 0
          ? tr('Every street is finished')
          : '${_street(first)} ${tr('has the most work left:')} ${voterNum(first.housesLeft)} ${tr(first.housesLeft == 1 ? 'house' : 'houses')}',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final s in shown)
          Padding(
            padding: const EdgeInsets.only(bottom: 18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Expanded(
                  child: m.Text(booths > 1 ? '${_street(s)} · ${tr('Booth')} ${s.booth}' : _street(s),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Pal.ink, fontSize: 14.5, fontWeight: FontWeight.w600)),
                ),
                const SizedBox(width: 10),
                if (s.noted >= _few)
                  m.Text('${_pct(s.share)} ${tr('ours')}',
                      style: const TextStyle(color: Pal.red, fontSize: 13, fontWeight: FontWeight.w700)),
              ]),
              const SizedBox(height: 7),
              ClipRRect(
                borderRadius: BorderRadius.circular(5),
                child: LinearProgressIndicator(
                    value: s.voters == 0 ? 0 : s.visited / s.voters,
                    minHeight: 9,
                    color: atlasGreen,
                    backgroundColor: const Color(0xFFE4F0E9)),
              ),
              const SizedBox(height: 5),
              m.Text(
                [
                  '${_pct(s.voters == 0 ? 0 : s.visited / s.voters)} ${tr('visited')}',
                  s.housesLeft == 0
                      ? tr('all houses done')
                      : '${voterNum(s.housesLeft)} ${tr('of')} ${voterNum(s.houses)} ${tr('houses left')}',
                ].join(', '),
                style: const TextStyle(color: Pal.muted, fontSize: 12.5),
              ),
            ]),
          ),
        if (list.length > shown.length)
          TextButton(
            onPressed: () => setState(() => _allStreets = true),
            style: TextButton.styleFrom(foregroundColor: Pal.red),
            child: Text('Show all ${list.length} streets'),
          ),
      ]),
    );
  }

  // --------------------------------------------------------- who is with us

  Widget _whoIsWithUs(VoterReport r) {
    final cuts = switch (_by) {
      _By.age => r.age,
      _By.gender => r.gender,
      _By.job => [...r.job]..sort((a, b) => b.noted.compareTo(a.noted)),
    }.where((c) => c.noted > 0).toList();
    String label(ReportCut c) => switch (_by) {
          _By.age => c.key,
          _By.gender => switch (c.key) { 'female' => 'Women', 'male' => 'Men', _ => 'Third gender' },
          _By.job => VoterJob.values.where((j) => j.db == c.key).firstOrNull?.label ?? trAs('Other', 'people'),
        };
    VoterFilter filter(ReportCut c) => switch (_by) {
          _By.age => _ageFilter(c.key),
          _By.gender => VoterFilter(gender: c.key),
          _By.job => VoterFilter(job: c.key),
        };
    final known = [for (final c in cuts) if (c.noted >= _few) c]..sort((a, b) => b.share.compareTo(a.share));
    return VoterSection(
      title: 'Who is with us',
      line: known.length < 2
          ? null
          : '${tr('Strongest')}: ${tr(label(known.first))} (${_pct(known.first.share)}). ${tr('Weakest')}: ${tr(label(known.last))} (${_pct(known.last.share)})',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AtlasSwitch<_By>(
          values: [for (final b in _By.values) (b, b.label)],
          selected: _by,
          onChanged: (b) => setState(() => _by = b),
        ),
        const SizedBox(height: 18),
        if (_by == _By.job)
          for (final c in cuts)
            InkWell(
              onTap: _names ? () => _list(label(c), filter(c)) : null,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(children: [
                  SizedBox(
                    width: 104,
                    child: Text(label(c),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Pal.ink, fontSize: 13.5)),
                  ),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(7),
                      child: SizedBox(
                        height: 20,
                        child: Row(children: [
                          for (final s in VoterSide.values)
                            if (c.side[s]! > 0)
                              Expanded(
                                flex: c.side[s]!,
                                child: Container(margin: const EdgeInsets.only(right: 1.5), color: s.color),
                              ),
                        ]),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 50,
                    child: m.Text(c.noted >= _few ? _pct(c.share) : '–',
                        textAlign: TextAlign.right,
                        style: const TextStyle(color: Pal.red, fontSize: 14, fontWeight: FontWeight.w700)),
                  ),
                ]),
              ),
            )
        else
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (final (i, c) in cuts.indexed)
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(left: i == 0 ? 0 : (cuts.length > 3 ? 9 : 18)),
                  child: InkWell(
                    onTap: _names ? () => _list(_by == _By.age ? 'Age ${c.key}' : label(c), filter(c)) : null,
                    borderRadius: BorderRadius.circular(12),
                    child: Column(children: [
                      m.Text(c.noted >= _few ? _pct(c.share) : '–',
                          style: const TextStyle(color: Pal.red, fontSize: 16, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: SizedBox(
                          height: 190,
                          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            // Ours stands on the ground, the others above it.
                            for (final s in VoterSide.values.reversed)
                              if (c.side[s]! > 0)
                                Expanded(
                                  flex: c.side[s]!,
                                  child: Container(margin: const EdgeInsets.only(top: 1.5), color: s.color),
                                ),
                          ]),
                        ),
                      ),
                      const SizedBox(height: 8),
                      FittedBox(
                        child: Text(label(c),
                            style: const TextStyle(color: Pal.ink, fontSize: 13, fontWeight: FontWeight.w600)),
                      ),
                      FittedBox(
                        child: m.Text('${voterNum(c.noted)} ${tr('noted')}',
                            style: const TextStyle(color: Pal.muted, fontSize: 11.5)),
                      ),
                    ]),
                  ),
                ),
              ),
          ]),
        const SizedBox(height: 16),
        Wrap(spacing: 14, runSpacing: 6, children: [
          for (final s in VoterSide.values) _Key(colour: s.color, label: s.label),
        ]),
      ]),
    );
  }

  // ------------------------------------------------- what holds them back

  Widget _holds(VoterWalk w) {
    final n = {
      for (final h in VoterHold.values)
        h: w.people.where((p) => p.hold == h && (p.side == VoterSide.canWin || p.side == VoterSide.neutral)).length,
    };
    final rows = n.entries.where((e) => e.value > 0).toList()..sort((a, b) => b.value.compareTo(a.value));
    if (rows.isEmpty) return const SizedBox.shrink();
    return VoterSection(
      title: 'What is holding others back',
      line: '${tr(rows.first.key.label)} ${tr('is the most common reason, for')} ${voterNum(rows.first.value)} ${tr('voters we can still win')}',
      child: Column(children: [
        for (final e in rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 9),
            child: Row(children: [
              SizedBox(
                width: 116,
                child: Text(e.key.label,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Pal.ink, fontSize: 14)),
              ),
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FractionallySizedBox(
                    widthFactor: e.value / rows.first.value,
                    child: Container(
                        height: 16,
                        decoration: BoxDecoration(color: VoterGroup.talk.color, borderRadius: BorderRadius.circular(5))),
                  ),
                ),
              ),
              SizedBox(
                width: 44,
                child: m.Text(voterNum(e.value),
                    textAlign: TextAlign.right,
                    style: const TextStyle(color: Pal.ink, fontSize: 15, fontWeight: FontWeight.w700)),
              ),
            ]),
          ),
      ]),
    );
  }

  // --------------------------------------------------------- whole houses

  Widget _homes(Map<String, int> h) {
    const kinds = [
      ('ours', 'All with us', Pal.red),
      ('mixed', 'Mixed', Pal.goldLight),
      ('neutral', 'Neutral', Color(0xFF9A8F88)),
      ('against', 'Against', atlasBlue),
      ('none', 'Not noted', Color(0xFFE5DFDB)),
    ];
    final total = h.values.fold(0, (a, b) => a + b);
    final mixed = h['mixed'] ?? 0;
    return VoterSection(
      title: 'Inside the houses',
      line: mixed > 0
          ? '${voterNum(mixed)} ${tr(mixed == 1 ? 'house has' : 'houses have')} ${tr('people with us and people who are not. Start there: our own people can help.')}'
          : null,
      child: Row(children: [
        SizedBox(
          width: 148,
          height: 148,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 800),
            curve: Curves.easeOutCubic,
            builder: (context, v, child) => CustomPaint(
              painter: _DonutPainter([for (final (k, _, c) in kinds) (total == 0 ? 0 : (h[k] ?? 0) / total, c)], v),
              child: child,
            ),
            child: Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                m.Text(voterNum(total),
                    style: const TextStyle(color: Pal.ink, fontSize: 25, fontWeight: FontWeight.w700, height: 1.1)),
                const Text('houses', style: TextStyle(color: Pal.muted, fontSize: 12.5)),
              ]),
            ),
          ),
        ),
        const SizedBox(width: 22),
        Expanded(
          child: Column(children: [
            for (final (k, l, c) in kinds)
              if ((h[k] ?? 0) > 0)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(children: [
                    Container(width: 11, height: 11, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3.5))),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(l,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Pal.ink, fontSize: 13.5)),
                    ),
                    m.Text(voterNum(h[k]!),
                        style: const TextStyle(color: Pal.ink, fontSize: 14.5, fontWeight: FontWeight.w700)),
                  ]),
                ),
          ]),
        ),
      ]),
    );
  }

  List<VoterTask> _groups(VoterReport r) {
    int n(String k) => r.groups[k] ?? 0;
    return [
      VoterTask(Icons.how_to_reg_rounded, Pal.red, 'First-time voters', n('first_time'),
          () => _list('First-time, 18–21', const VoterFilter(ageMin: 18, ageMax: 21))),
      VoterTask(Icons.elderly_rounded, Pal.study, 'Aged 71+', n('seniors'),
          () => _list('Aged 71 and over', const VoterFilter(ageMin: 71))),
      VoterTask(Icons.flight_takeoff_rounded, Pal.voters, 'Away', n('away'),
          () => _list('Away from home', const VoterFilter(status: 'not_here'))),
      VoterTask(Icons.directions_car_rounded, Pal.gold, 'Need transport', n('transport'),
          () => _list('Need transport', const VoterFilter(need: 'transport'))),
      VoterTask(Icons.home_rounded, atlasGreen, 'Home voting', n('home_vote'),
          () => _list('Home voting', const VoterFilter(need: 'home_vote'))),
      VoterTask(Icons.person_off_rounded, Pal.muted, 'Died, on roll', n('died'),
          () => _list('Died, still on roll', const VoterFilter(status: 'died'))),
    ].where((t) => t.count > 0).toList();
  }
}

// ------------------------------------------------------------------- cover

/// Who is ahead: a hundred seats, one for each voter in a hundred.
class _Cover extends StatelessWidget {
  const _Cover({required this.all, required this.enough});

  final ReportCut all;
  final int enough;

  static const dark = Color(0xFF1B1011);
  static const pale = Color(0xFFD9CCC7);

  /// The sides, bright enough on the dark card.
  static const onDark = {
    VoterSide.ours: Color(0xFFEF4B50),
    VoterSide.canWin: Color(0xFFF7A58A),
    VoterSide.neutral: Color(0xFFB5AAA4),
    VoterSide.udf: Color(0xFF62A9D6),
    VoterSide.bjp: Color(0xFFF2AB45),
    VoterSide.other: Color(0xFF807874),
  };

  /// A hundred shared out so that it is always a hundred.
  static Map<VoterSide, int> seats(ReportCut a) {
    final n = a.noted;
    if (n == 0) return const {};
    final out = {for (final s in VoterSide.values) s: a.side[s]! * 100 ~/ n};
    final order = [...VoterSide.values]
      ..sort((x, y) => (a.side[y]! * 100 % n).compareTo(a.side[x]! * 100 % n));
    var left = 100 - out.values.fold(0, (x, y) => x + y);
    for (final s in order) {
      if (left == 0) break;
      out[s] = out[s]! + 1;
      left--;
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final a = all;
    final sure = a.noted >= enough;
    final rivals = [VoterSide.udf, VoterSide.bjp, VoterSide.other]
      ..sort((x, y) => a.side[y]!.compareTo(a.side[x]!));
    final rival = rivals.first;
    final lead = a.ours - a.side[rival]!;
    final title = !sure
        ? tr('Too early to say')
        : lead > 0
            ? '${tr('We are ahead by')} ${voterNum(lead)}'
            : lead < 0
                ? '${tr('We are behind by')} ${voterNum(-lead)}'
                : tr('It is level');
    final line = !sure
        ? '${tr('Note the side of')} ${voterNum(enough - a.noted)} ${tr('more voters to see who is ahead')}'
        : '${tr('Ours')} ${voterNum(a.ours)}, ${tr(rival.label)} ${voterNum(a.side[rival]!)}, ${tr('of')} ${voterNum(a.noted)} ${tr('voters noted')}';
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [dark, Color(0xFF2A1214), Color(0xFF4A1216)],
        ),
        boxShadow: [BoxShadow(color: dark.withValues(alpha: 0.24), blurRadius: 30, offset: const Offset(0, 14))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        m.Text(title, style: Pal.serif(size: 29, color: Colors.white, height: 1.12)),
        const SizedBox(height: 7),
        m.Text(line, style: const TextStyle(color: pale, fontSize: 13.5, height: 1.4)),
        if (sure) ...[
          const SizedBox(height: 20),
          Semantics(
            label: [for (final e in seats(a).entries) '${tr(e.key.label)} ${e.value}%'].join(', '),
            image: true,
            child: AspectRatio(
              aspectRatio: 1.86,
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: const Duration(milliseconds: 1100),
                curve: Curves.easeOut,
                builder: (context, v, child) => CustomPaint(painter: _SeatsPainter(seats(a), v), child: child),
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    m.Text('${(a.share * 100).round()}%',
                        style: const TextStyle(
                            color: Colors.white, fontSize: 36, fontWeight: FontWeight.w700, height: 1, letterSpacing: -1.2)),
                    const SizedBox(height: 2),
                    const Text('ours', style: TextStyle(color: pale, fontSize: 13)),
                  ]),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Wrap(alignment: WrapAlignment.center, spacing: 14, runSpacing: 7, children: [
            for (final e in seats(a).entries)
              if (e.value > 0)
                _Key(colour: onDark[e.key]!, label: '${tr(e.key.label)} ${e.value}%', style: const TextStyle(color: pale, fontSize: 12.5)),
          ]),
          const SizedBox(height: 12),
          const Text('Each dot is one in every hundred voters noted',
              textAlign: TextAlign.center, style: TextStyle(color: Color(0xFFA6958F), fontSize: 12)),
        ],
        const SizedBox(height: 18),
        Container(height: 1, color: Colors.white.withValues(alpha: 0.12)),
        const SizedBox(height: 14),
        Row(children: [
          for (final (v, l) in [
            (voterNum(a.voters), 'Voters'),
            ('${a.voters == 0 ? 0 : (a.visited * 100 / a.voters).round()}%', 'Visited'),
            (voterNum(a.noted), 'Side noted'),
          ])
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                m.Text(v, style: const TextStyle(color: Pal.goldLight, fontSize: 21, fontWeight: FontWeight.w700, height: 1.15)),
                Text(l,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: pale, fontSize: 12.5)),
              ]),
            ),
        ]),
      ]),
    );
  }
}

class _SeatsPainter extends CustomPainter {
  const _SeatsPainter(this.seats, this.t);

  final Map<VoterSide, int> seats;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    const rows = 5;
    final outer = math.min(size.width / 2, size.height) - 6;
    final inner = outer * 0.5;
    final radii = [for (var i = 0; i < rows; i++) inner + (outer - inner) * i / (rows - 1)];
    final sum = radii.fold(0.0, (a, b) => a + b);
    final counts = [for (final r in radii) (100 * r / sum).round()];
    counts[rows - 1] += 100 - counts.fold(0, (a, b) => a + b);
    final dots = <(double, Offset)>[];
    final centre = Offset(size.width / 2, size.height - 4);
    for (final (i, r) in radii.indexed) {
      for (var k = 0; k < counts[i]; k++) {
        final at = math.pi * (1 - k / (counts[i] - 1));
        dots.add((at, centre + Offset(math.cos(at), -math.sin(at)) * r));
      }
    }
    // Left to right, so each side is one wedge.
    dots.sort((a, b) => b.$1.compareTo(a.$1));
    final colours = [for (final e in seats.entries) ...List.filled(e.value, _Cover.onDark[e.key]!)];
    final size0 = (outer - inner) / (rows - 1) * 0.36;
    for (final (i, d) in dots.indexed) {
      final v = ((t * 1.5 - i / 200) * 2).clamp(0.0, 1.0);
      if (v > 0) canvas.drawCircle(d.$2, size0 * v, Paint()..color = colours[i]);
    }
  }

  @override
  bool shouldRepaint(_SeatsPainter old) => old.t != t || old.seats != seats;
}

class _HalfPainter extends CustomPainter {
  const _HalfPainter({required this.ours, required this.won, required this.past, required this.half});

  final double ours;
  final double won;
  final bool past;
  final String half;

  @override
  void paint(Canvas canvas, Size size) {
    const top = 22.0;
    final bar = RRect.fromLTRBR(0, top, size.width, size.height - 2, const Radius.circular(12));
    canvas.save();
    canvas.clipRRect(bar);
    canvas.drawRect(bar.outerRect, Paint()..color = const Color(0xFFF0EAE6));
    canvas.drawRect(Rect.fromLTRB(0, top, size.width * ours, size.height), Paint()..color = Pal.red);
    canvas.drawRect(Rect.fromLTRB(size.width * ours, top, size.width * (ours + won), size.height),
        Paint()..color = VoterSide.canWin.color);
    canvas.restore();
    final x = size.width / 2;
    canvas.drawLine(Offset(x, 17), Offset(x, size.height), Paint()
      ..color = Pal.ink
      ..strokeWidth = 2);
    final t = TextPainter(
      text: TextSpan(
          text: half,
          style: TextStyle(
              fontFamily: Pal.sansFont,
              fontFamilyFallback: Pal.sansFallback,
              color: past ? atlasGreen : Pal.ink,
              fontSize: 12.5,
              fontWeight: FontWeight.w600)),
      textDirection: TextDirection.ltr,
    )..layout();
    t.paint(canvas, Offset(x - t.width / 2, 0));
  }

  @override
  bool shouldRepaint(_HalfPainter old) => old.ours != ours || old.won != won || old.past != past || old.half != half;
}

class _DonutPainter extends CustomPainter {
  const _DonutPainter(this.parts, this.t);

  final List<(double, Color)> parts;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    const w = 21.0;
    final box = (Offset.zero & size).deflate(w / 2);
    var from = -math.pi / 2;
    for (final (share, colour) in parts) {
      final sweep = math.pi * 2 * share * t;
      if (sweep > 0) {
        canvas.drawArc(box, from + 0.012, math.max(0.01, sweep - 0.024), false, Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = w
          ..color = colour);
      }
      from += sweep;
    }
  }

  @override
  bool shouldRepaint(_DonutPainter old) => old.t != t || old.parts != parts;
}

class _Key extends StatelessWidget {
  const _Key({required this.colour, required this.label, this.style = const TextStyle(color: Pal.inkSoft, fontSize: 12.5)});

  final Color colour;
  final String label;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 9, height: 9, decoration: BoxDecoration(color: colour, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(label, style: style),
      ]);
}

/// Title, reason and where it leads (null: nothing to open).
class _Step {
  const _Step(this.title, this.why, this.onTap);

  final String title;
  final String why;
  final VoidCallback? onTap;
}

class _Steps extends StatelessWidget {
  const _Steps({required this.steps});

  final List<_Step> steps;

  @override
  Widget build(BuildContext context) => PaperCard(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(children: [
          for (final (i, s) in steps.indexed) ...[
            if (i > 0) const Divider(height: 1, color: Pal.edge, indent: 62),
            InkWell(
              onTap: GeoRepository.instance.seesVoterNames ? s.onTap : null,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 13, 12, 13),
                child: Row(children: [
                  Container(
                    width: 32,
                    height: 32,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(color: Pal.redSoft, shape: BoxShape.circle),
                    child: m.Text('${i + 1}',
                        style: const TextStyle(color: Pal.red, fontSize: 14.5, fontWeight: FontWeight.w700)),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      m.Text(s.title, style: const TextStyle(color: Pal.ink, fontSize: 15, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 2),
                      m.Text(s.why, style: const TextStyle(color: Pal.muted, fontSize: 12.5, height: 1.35)),
                    ]),
                  ),
                  if (s.onTap != null && GeoRepository.instance.seesVoterNames)
                    const Icon(Icons.chevron_right_rounded, color: Pal.muted, size: 22),
                ]),
              ),
            ),
          ],
        ]),
      );
}
