import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../../home/party_style.dart' show Pal;
import '../../l10n/l10n.dart';
import '../data/org_api.dart';
import '../data/org_models.dart';
import '../data/org_repository.dart';
import '../org_routes.dart';
import '../org_ui.dart';
import '../utils/org_format.dart';
import '../widgets/community_totals.dart';
import '../widgets/report_overview.dart';

// Reports: how the committees are doing, on one page. One committee and the
// ones directly below it, level by level down to the branch. Four tabs:
//  - Reports: what the secretaries wrote, who needs help, who has not
//    reported (rpc report_tree), and what was found by itself;
//  - Attendance, Work, Members: figures (rpc org_insights). Tapping one
//    compares the committees below by it.
// The committee, the period and the tab stay while moving around. (Before
// 17 Dec 2026 these were two pages, Reports and Analysis.)

void openReports(BuildContext context, String unitId) => Navigator.of(context)
    .push(MaterialPageRoute<void>(builder: (_) => ReportsScreen(unitId: unitId)));

enum ReportPeriod {
  days30('Last 30 days'),
  months3('Last 3 months');

  const ReportPeriod(this.label);

  final String label;

  (DateTime, DateTime) get range {
    final today = dateOnly(DateTime.now());
    return switch (this) {
      ReportPeriod.days30 => (today.subtract(const Duration(days: 29)), today),
      ReportPeriod.months3 => (DateTime(today.year, today.month - 2, 1), today),
    };
  }
}

const Color _tint = Color(0xFFFDF1EF);

enum _Page {
  reports('Reports'),
  attendance('Attendance'),
  work('Work'),
  members('Members');

  const _Page(this.label);

  final String label;
}

/// How a figure reads: a number, a share of the members, a part of those
/// called, or an average.
enum _Kind { count, share, rate, average }

/// A figure the committees can be compared by.
enum _Measure {
  members(_Page.members, 'Members', 'members'),
  men(_Page.members, 'Men', 'men', 'members', _Kind.share),
  women(_Page.members, 'Women', 'women', 'members', _Kind.share),
  otherGender(_Page.members, 'Others', 'other_gender', 'members', _Kind.share),
  noGender(_Page.members, 'Gender not recorded', 'no_gender', 'members', _Kind.share),
  under30(_Page.members, 'Under 30', 'u30', 'members', _Kind.share),
  from30(_Page.members, '30 to 44', 'a30', 'members', _Kind.share),
  from45(_Page.members, '45 to 59', 'a45', 'members', _Kind.share),
  over60(_Page.members, '60 and above', 'a60', 'members', _Kind.share),
  noAge(_Page.members, 'Age not recorded', 'no_age', 'members', _Kind.share),
  averageAge(_Page.members, 'Average age', 'age_sum', 'age_n', _Kind.average),
  recent(_Page.members, 'Joined in the last 5 years', 'recent', 'members', _Kind.share),

  attendance(_Page.attendance, 'Attendance', 'present', 'called', _Kind.rate),
  menCame(_Page.attendance, 'Men', 'men_present', 'men_called', _Kind.rate),
  womenCame(_Page.attendance, 'Women', 'women_present', 'women_called', _Kind.rate),
  under30Came(_Page.attendance, 'Under 30', 'u30_present', 'u30_called', _Kind.rate),
  from30Came(_Page.attendance, '30 to 44', 'a30_present', 'a30_called', _Kind.rate),
  from45Came(_Page.attendance, '45 to 59', 'a45_present', 'a45_called', _Kind.rate),
  over60Came(_Page.attendance, '60 and above', 'a60_present', 'a60_called', _Kind.rate),
  meetings(_Page.attendance, 'Meetings held', 'meetings'),
  unmarked(_Page.attendance, 'Attendance not marked', 'unmarked'),

  late(_Page.work, 'Late tasks', 'late_tasks'),
  open(_Page.work, 'Open tasks', 'open_tasks'),
  done(_Page.work, 'Tasks done', 'done_tasks', 'all_tasks', _Kind.rate),
  complaints(_Page.work, 'Complaints', 'complaints');

  const _Measure(this.page, this.label, this.part, [this.whole, this.kind = _Kind.count]);

  final _Page page;
  final String label;
  final String part;
  final String? whole;
  final _Kind kind;

  static _Measure firstOf(_Page p) => switch (p) {
        _Page.reports || _Page.members => members,
        _Page.attendance => attendance,
        _Page.work => late,
      };

  /// Null when there is nothing to measure (nobody called, no ages).
  double? value(InsightRow r) {
    if (whole == null) return r[part].toDouble();
    final of = r[whole!];
    return of == 0 ? null : r[part] / of * (kind == _Kind.average ? 1 : 100);
  }

  String text(InsightRow r) {
    final v = value(r);
    if (v == null) return '–';
    if (kind != _Kind.share && kind != _Kind.rate) return formatIndian(v.round());
    return v > 0 && v < 0.5 ? '<1%' : '${v.round()}%';
  }

  /// "45 of 133", under a percentage.
  String? detail(InsightRow r) => kind == _Kind.share || kind == _Kind.rate
      ? (value(r) == null ? null : '${formatIndian(r[part])} / ${formatIndian(r[whole!])}')
      : null;
}

enum _Order {
  high('Highest'),
  low('Lowest'),
  name('A to Z');

  const _Order(this.label);

  final String label;
}

String _short(String name) => name.replaceAll(RegExp(r' (State|District|Area|Local) Committee$'), '');

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key, required this.unitId});

  final String unitId;

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  /// From the committee it was opened for, down to the one showing.
  late final List<String> _path = [widget.unitId];
  final _scroll = ScrollController();

  /// A branch has no committees below it that report: its secretary gets
  /// the other three tabs.
  late final List<_Page> _pages = [
    for (final p in _Page.values)
      if (p != _Page.reports || OrgRepository.instance.unit(widget.unitId).level != OrgLevel.branch) p,
  ];
  late _Page _page = _pages.first;
  ReportPeriod _period = ReportPeriod.days30;
  bool _allAttention = false;
  final Map<_Page, _Measure> _measure = {for (final p in _Page.values) p: _Measure.firstOf(p)};
  _Order _order = _Order.high;

  final Map<String, Insights> _insights = {};
  final Map<String, ReportTree> _tree = {};
  final Map<String, List<AttentionGroup>> _attention = {};
  final Map<String, List<MemberAttendance>> _people = {};
  String? _error;

  String get _at => _path.last;
  String? get _above => _path.length < 2 ? null : _path[_path.length - 2];
  String get _key => _keyOf(_at);
  String _keyOf(String unitId) => '$unitId|${_period.name}';
  _Measure get _by => _measure[_page]!;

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

  Future<void> _load() async {
    final at = _at, key = _key;
    final period = _period;
    final (from, to) = period.range;
    if (_error != null) setState(() => _error = null);
    try {
      await Future.wait<void>([
        if (!_insights.containsKey(key)) OrgApi.insights(at, from, to).then((v) => _insights[key] = v),
        // A committee's own report comes with the tree of the one above it.
        if (_pages.contains(_Page.reports))
          for (final id in [at, if (_above != null) _above!])
            if (!_tree.containsKey(_keyOf(id)) && OrgRepository.instance.unit(id).level != OrgLevel.branch)
              OrgApi.reportTree(id, from, to).then((v) => _tree['$id|${period.name}'] = v),
        if (!_attention.containsKey(at)) OrgApi.attentionGroups(at).then((v) => _attention[at] = v),
        if (!_people.containsKey(key)) OrgApi.memberAttendance(at, from, to).then((v) => _people[key] = v),
      ]);
      if (mounted) setState(() {});
    } on OrgApiError catch (e) {
      if (mounted && key == _key) setState(() => _error = e.message);
    }
  }

  Future<void> _refresh() {
    _insights.clear();
    _tree.clear();
    _attention.clear();
    _people.clear();
    return _load();
  }

  void _moved() {
    HapticFeedback.selectionClick();
    _allAttention = false;
    if (_scroll.hasClients) _scroll.jumpTo(0);
    _load();
  }

  void _goDown(String id) {
    setState(() => _path.add(id));
    _moved();
  }

  void _goUpTo(int index) {
    setState(() => _path.removeRange(index + 1, _path.length));
    _moved();
  }

  void _compare(_Measure m) {
    HapticFeedback.selectionClick();
    setState(() => _measure[_page] = m);
  }

  List<InsightRow> _sorted(List<InsightRow> rows) {
    final by = _by;
    return [...rows]..sort((a, b) {
        if (_order != _Order.name) {
          final x = by.value(a), y = by.value(b);
          // Nothing to measure goes last, whichever way it is sorted.
          if ((x == null) != (y == null)) return x == null ? 1 : -1;
          if (x != null && y != null && x != y) return _order == _Order.high ? y.compareTo(x) : x.compareTo(y);
        }
        return tr(a.name).compareTo(tr(b.name));
      });
  }

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final unit = repo.unit(_at);
    final d = _insights[_key];
    return PopScope(
      canPop: _path.length == 1,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _goUpTo(_path.length - 2);
      },
      child: Scaffold(
        backgroundColor: OrgColors.background,
        appBar: AppBar(
          backgroundColor: OrgColors.background,
          surfaceTintColor: Colors.transparent,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Reports', style: Pal.serif(size: 19, weight: FontWeight.w600)),
              Text(
                repo.childrenOf(unit.id).isEmpty ? tr(unit.name) : '${tr(unit.name)} ${tr('and below')}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontFamily: Pal.sansFont,
                    fontFamilyFallback: Pal.sansFallback,
                    color: OrgColors.muted,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w400),
              ),
            ],
          ),
        ),
        // The path and the tabs stay in place; only the page scrolls.
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 2, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_path.length > 1) ...[
                    _Crumbs(path: [for (final id in _path) repo.unit(id)], onTap: _goUpTo),
                    const SizedBox(height: 4),
                  ],
                  _PageTabs(
                    pages: _pages,
                    value: _page,
                    onChanged: (p) {
                      setState(() => _page = p);
                      if (_scroll.hasClients) _scroll.jumpTo(0);
                    },
                  ),
                ],
              ),
            ),
            Expanded(
              child: RefreshIndicator(
                color: OrgColors.brandRed,
                onRefresh: _refresh,
                child: ListView(
                  controller: _scroll,
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.fromLTRB(16, 14, 16, 32 + MediaQuery.paddingOf(context).bottom),
                  children: [
                    if (_page == _Page.reports || _page == _Page.attendance) ...[
                      _PeriodPicker(
                        value: _period,
                        onChanged: (p) {
                          setState(() => _period = p);
                          _load();
                        },
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (_error != null && d == null)
                      Padding(
                        padding: const EdgeInsets.only(top: 40),
                        child: Column(
                          children: [
                            Text(_error!, textAlign: TextAlign.center),
                            const SizedBox(height: 12),
                            FilledButton(onPressed: _load, style: orgFilledButton, child: const Text('Try again')),
                          ],
                        ),
                      )
                    else if (d == null || (_page == _Page.reports && !_reportsReady))
                      const Padding(padding: EdgeInsets.only(top: 4), child: SkeletonList())
                    else ...[
                      ...switch (_page) {
                        _Page.reports => _reportsPage(unit),
                        _Page.attendance => _attendancePage(d),
                        _Page.work => _workPage(d),
                        _Page.members => _membersPage(d),
                      },
                      if (_page != _Page.reports) ..._compareList(d),
                      if (_page == _Page.attendance) ..._peopleList(unit),
                      if (_page == _Page.members) ...[
                        const SizedBox(height: 28),
                        CommunityTotalsCard(unitId: _at),
                      ],
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // -------------------------------------------------------------- reports

  /// The tree of this committee (a branch has none) and of the one above.
  bool get _reportsReady =>
      (_tree.containsKey(_key) || OrgRepository.instance.unit(_at).level == OrgLevel.branch) &&
      (_above == null || _tree.containsKey(_keyOf(_above!)));

  List<Widget> _reportsPage(OrgUnit unit) {
    final tree = _tree[_key];
    final above = _above == null ? null : _tree[_keyOf(_above!)];
    final groups = _attention[_at] ?? const <AttentionGroup>[];
    return [
      if (above != null) ...[
        SecretaryReportCard(
          unit: unit,
          report: above.children.where((c) => c.unitId == _at).firstOrNull?.own,
        ),
        const SizedBox(height: 14),
      ],
      if (tree != null && tree.counts.units > 0) ...[
        ReportedCard(counts: tree.counts),
        const SizedBox(height: 26),
        OrgSectionTitle(
          'Needs your attention',
          trailing: tree.attention.isEmpty ? null : AlertCount(tree.attention.length),
        ),
        const SizedBox(height: 12),
        if (tree.attention.isEmpty)
          const NobodyAsking()
        else ...[
          for (final r in (_allAttention ? tree.attention : tree.attention.take(3)))
            Padding(padding: const EdgeInsets.only(bottom: 10), child: ReportTile(report: r)),
          if (!_allAttention && tree.attention.length > 3)
            Center(
              child: TextButton(
                onPressed: () => setState(() => _allAttention = true),
                style: TextButton.styleFrom(foregroundColor: OrgColors.brandRed),
                child: Text('${tr('Show all')} (${tree.attention.length})'),
              ),
            ),
        ],
        if (groups.isNotEmpty) ...[
          const SizedBox(height: 16),
          const OrgSectionTitle('To follow up'),
          const SizedBox(height: 12),
          _FollowUpCard(groups: groups),
        ],
        const SizedBox(height: 26),
        OrgSectionTitle(tree.children.isEmpty ? 'Committees below' : tree.children.first.level.plural),
        const SizedBox(height: 12),
        for (final c in tree.children) ReportedRow(child: c, name: _short(c.name), onTap: () => _goDown(c.unitId)),
      ],
    ];
  }

  // -------------------------------------------------------------- members

  List<Widget> _membersPage(Insights d) {
    final t = d.total;
    return [
      _Headline(
        value: formatIndian(t['members']),
        label: t['members'] == 1 ? 'active member' : 'active members',
        trailing: t['age_n'] == 0 ? null : (value: _Measure.averageAge.text(t), label: 'Average age'),
        selected: _by == _Measure.members,
        trailingSelected: _by == _Measure.averageAge,
        onTap: () => _compare(_Measure.members),
        onTrailingTap: () => _compare(_Measure.averageAge),
      ),
      const SizedBox(height: 12),
      _Panel(
        title: 'Gender',
        children: [
          _SplitBar(parts: [
            (t['men'], Pal.voters),
            (t['women'], Pal.red),
            (t['other_gender'], Pal.gold),
            (t['no_gender'], OrgColors.line),
          ]),
          const SizedBox(height: 8),
          _line(t, _Measure.men, dot: Pal.voters),
          _line(t, _Measure.women, dot: Pal.red),
          if (t['other_gender'] > 0) _line(t, _Measure.otherGender, dot: Pal.gold),
          if (t['no_gender'] > 0) _line(t, _Measure.noGender, name: 'Not recorded', dot: OrgColors.line),
        ],
      ),
      const SizedBox(height: 12),
      _Panel(
        title: 'Age',
        children: [
          for (final m in const [_Measure.under30, _Measure.from30, _Measure.from45, _Measure.over60])
            _line(t, m, bar: true),
          if (t['no_age'] > 0) _line(t, _Measure.noAge, name: 'Not recorded', bar: true),
        ],
      ),
    ];
  }

  // ----------------------------------------------------------- attendance

  List<Widget> _attendancePage(Insights d) {
    final t = d.total;
    final pct = _Measure.attendance.value(t);
    return [
      _Headline(
        value: pct == null ? '–' : '${pct.round()}%',
        color: pctColor(pct?.round()),
        label: 'came to the meetings they were called to',
        note: d.marked == 0
            ? tr('No attendance marked in this period.')
            : d.marked == 1
                ? tr('From the 1 meeting where attendance was marked.')
                : 'From the ${d.marked} meetings where attendance was marked.',
        selected: _by == _Measure.attendance,
        onTap: () => _compare(_Measure.attendance),
      ),
      const SizedBox(height: 12),
      _tiles(t, const [_Measure.meetings, _Measure.unmarked]),
      if (t['called'] > 0) ...[
        const SizedBox(height: 12),
        _Panel(
          title: 'Who comes',
          children: [
            for (final m in const [
              _Measure.menCame,
              _Measure.womenCame,
              _Measure.under30Came,
              _Measure.from30Came,
              _Measure.from45Came,
              _Measure.over60Came,
            ])
              if (t[m.whole!] > 0) _line(t, m, bar: true),
          ],
        ),
      ],
    ];
  }

  /// The committee's own people, those who come least first.
  List<Widget> _peopleList(OrgUnit unit) {
    final people = _people[_key] ?? const <MemberAttendance>[];
    final called = people.where((p) => p.called > 0).toList()
      ..sort((a, b) => a.pct!.compareTo(b.pct!) != 0 ? a.pct!.compareTo(b.pct!) : a.name.compareTo(b.name));
    if (called.isEmpty) return const [];
    return [
      const SizedBox(height: 24),
      OrgSectionTitle(unit.level == OrgLevel.branch ? 'Members of this branch' : 'Members of this committee'),
      const SizedBox(height: 4),
      const Text('Those who come least are shown first.', style: TextStyle(color: OrgColors.muted, fontSize: 12.5)),
      const SizedBox(height: 10),
      for (final p in called.take(5)) _PersonRow(person: p),
      if (people.length > 5 || called.length < people.length)
        OutlinedButton(
          onPressed: () => showOrgSheet<void>(context, _PeopleSheet(unit: unit, people: people)),
          style: orgOutlinedButton,
          child: Text('${tr('See all')} (${people.length})'),
        ),
    ];
  }

  // ----------------------------------------------------------------- work

  List<Widget> _workPage(Insights d) => [
        _tiles(d.total, [_Measure.late, _Measure.open, _Measure.done, if (d.complaintsShown) _Measure.complaints]),
      ];

  // --------------------------------------------------------------- shared

  Widget _line(InsightRow t, _Measure m, {String? name, Color? dot, bool bar = false}) => _MeasureLine(
        name: name ?? m.label,
        value: m.text(t),
        detail: m.detail(t),
        dot: dot,
        fraction: bar ? (m.value(t) ?? 0) / 100 : null,
        selected: _by == m,
        onTap: () => _compare(m),
      );

  Widget _tiles(InsightRow t, List<_Measure> measures) {
    // Malayalam names are long: four go in two rows.
    if (measures.length == 4 && AppLanguage.instance.isMalayalam) {
      return Column(
        children: [
          _tileRow(t, measures.sublist(0, 2)),
          const SizedBox(height: 8),
          _tileRow(t, measures.sublist(2)),
        ],
      );
    }
    return _tileRow(t, measures);
  }

  Widget _tileRow(InsightRow t, List<_Measure> measures) => IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, m) in measures.indexed) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(
                child: _Tile(value: m.text(t), label: m.label, selected: _by == m, onTap: () => _compare(m)),
              ),
            ],
          ],
        ),
      );

  List<Widget> _compareList(Insights d) {
    final below = d.rows.where((r) => !r.own).toList();
    if (below.isEmpty) return const [];
    final own = d.rows.where((r) => r.own).firstOrNull;
    final by = _by;
    final top = below.map((r) => by.value(r) ?? 0).fold<double>(0, (a, b) => a > b ? a : b);
    final percent = by.kind == _Kind.share || by.kind == _Kind.rate;
    Widget row(InsightRow r, {bool last = false}) => _CompareRow(
          name: last ? '${tr(_short(r.name))} · ${tr('this committee only')}' : _short(r.name),
          about: by.detail(r) ??
              (by == _Measure.members
                  ? (r['units'] < 2 ? null : '${formatIndian(r['units'])} ${tr('committees and branches')}')
                  : '${formatIndian(r['members'])} ${tr(r['members'] == 1 ? 'member' : 'members')}'),
          value: by.text(r),
          fraction: (by.value(r) ?? 0) / (percent ? 100 : (top == 0 ? 1 : top)),
          color: by.kind == _Kind.rate ? pctColor(by.value(r)?.round()) : OrgColors.brandRed,
          onTap: last ? null : () => _goDown(r.id),
        );
    return [
      const SizedBox(height: 24),
      OrgSectionTitle(below.first.level.plural),
      const SizedBox(height: 10),
      _ComparePicker(
        page: _page,
        value: by,
        complaints: d.complaintsShown,
        onChanged: _compare,
      ),
      const SizedBox(height: 8),
      Row(
        children: [
          for (final (i, o) in _Order.values.indexed) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: _OrderChip(
                label: o.label,
                selected: _order == o,
                onTap: () => setState(() => _order = o),
              ),
            ),
          ],
        ],
      ),
      const SizedBox(height: 12),
      for (final r in _sorted(below)) row(r),
      if (own != null && (by.value(own) ?? 0) > 0) row(own, last: true),
    ];
  }
}

String _attentionTitle(AttentionReason r) => switch (r) {
      AttentionReason.noMeeting => 'No committee meeting for 2 months',
      AttentionReason.lowGeneralBody => 'Less than half came to the general body',
      AttentionReason.lateTasks => 'Late tasks',
      AttentionReason.noReport => 'Meetings without minutes',
      AttentionReason.attendanceMissing => 'General body attendance not marked',
    };

String _attentionDetail(AttentionReason r, int v) => switch (r) {
      AttentionReason.noMeeting => v < 0 ? tr('No meeting recorded yet') : '${tr('Last meeting')}: $v ${tr('days ago')}',
      AttentionReason.lowGeneralBody => '$v% ${tr('came')}',
      AttentionReason.lateTasks => '$v ${tr(v == 1 ? 'task past its date' : 'tasks past their date')}',
      AttentionReason.noReport => '$v ${tr(v == 1 ? 'meeting without minutes' : 'meetings without minutes')}',
      AttentionReason.attendanceMissing => '',
    };

// ------------------------------------------------------------------ pieces

/// Kerala › Ernakulam › Kochi: tap one to go back up to it.
class _Crumbs extends StatelessWidget {
  const _Crumbs({required this.path, required this.onTap});

  final List<OrgUnit> path;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerLeft,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          // A long path shows its end: where you are.
          reverse: true,
          child: Row(
            children: [
              for (final (i, u) in path.indexed) ...[
                if (i > 0) const Icon(Icons.chevron_right_rounded, size: 18, color: OrgColors.muted),
                InkWell(
                  onTap: i == path.length - 1 ? null : () => onTap(i),
                  borderRadius: BorderRadius.circular(10),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(i == 0 ? 0 : 4, 10, 4, 10),
                    child: Text(
                      u.level == OrgLevel.state ? 'Kerala' : _short(u.name),
                      style: TextStyle(
                        color: i == path.length - 1 ? OrgColors.text : OrgColors.brandRed,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      );
}

/// Last 30 days or last 3 months, for the Reports and Attendance tabs.
class _PeriodPicker extends StatelessWidget {
  const _PeriodPicker({required this.value, required this.onChanged});

  final ReportPeriod value;
  final ValueChanged<ReportPeriod> onChanged;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          for (final (i, p) in ReportPeriod.values.indexed) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(child: _OrderChip(label: p.label, selected: p == value, onTap: () => onChanged(p))),
          ],
        ],
      );
}

/// What the app found by itself: one line per reason, with how many
/// committees. Tap a line for the list.
class _FollowUpCard extends StatelessWidget {
  const _FollowUpCard({required this.groups});

  final List<AttentionGroup> groups;

  @override
  Widget build(BuildContext context) => OrgCard(
        padding: EdgeInsets.zero,
        child: Column(
          children: [
            for (final (i, g) in groups.indexed) ...[
              if (i > 0) const Divider(height: 1, thickness: 0.6, indent: 16, color: OrgColors.line),
              InkWell(
                onTap: () => showOrgSheet<void>(context, _AttentionSheet(group: g)),
                borderRadius: BorderRadius.circular(18),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 10, 14),
                  child: Row(
                    children: [
                      Icon(_attentionIcon(g.reason), color: OrgColors.brandRed, size: 20),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(_attentionTitle(g.reason),
                            style: const TextStyle(
                                color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w600, height: 1.3)),
                      ),
                      const SizedBox(width: 8),
                      Text(g.count == 1 ? tr('1 committee') : tr('${g.count} committees'),
                          style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
                      const Icon(Icons.chevron_right_rounded, color: OrgColors.muted, size: 22),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      );
}

IconData _attentionIcon(AttentionReason r) => switch (r) {
      AttentionReason.noMeeting => Icons.event_busy_rounded,
      AttentionReason.lowGeneralBody => Icons.groups_rounded,
      AttentionReason.lateTasks => Icons.assignment_late_rounded,
      AttentionReason.noReport => Icons.edit_note_rounded,
      AttentionReason.attendanceMissing => Icons.how_to_reg_rounded,
    };

class _PageTabs extends StatelessWidget {
  const _PageTabs({required this.pages, required this.value, required this.onChanged});

  final List<_Page> pages;
  final _Page value;
  final ValueChanged<_Page> onChanged;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: OrgColors.fill, borderRadius: BorderRadius.circular(16)),
        child: Row(
          children: [
            for (final p in pages)
              Expanded(
                // Room by the length of the word, so no tab shrinks its text.
                flex: tr(p.label).length.clamp(6, 10),
                child: Semantics(
                  selected: p == value,
                  button: true,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      onChanged(p);
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      height: 44,
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(horizontal: 5),
                      decoration: BoxDecoration(
                        color: p == value ? OrgColors.brandRed : Colors.transparent,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(p.label,
                            style: TextStyle(
                              color: p == value ? Colors.white : OrgColors.text,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            )),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
}

BoxDecoration _box(bool selected) => BoxDecoration(
      color: selected ? _tint : Colors.white,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: selected ? OrgColors.brandRed : OrgColors.cardEdge, width: 1.2),
    );

/// The main number of the page, with a second one at the right if given.
class _Headline extends StatelessWidget {
  const _Headline({
    required this.value,
    required this.label,
    required this.selected,
    required this.onTap,
    this.color = OrgColors.text,
    this.note,
    this.trailing,
    this.trailingSelected = false,
    this.onTrailingTap,
  });

  final String value;
  final String label;
  final Color color;
  final String? note;
  final bool selected;
  final VoidCallback onTap;
  final ({String value, String label})? trailing;
  final bool trailingSelected;
  final VoidCallback? onTrailingTap;

  Widget _part(String value, String label, bool selected, VoidCallback? onTap, {String? note}) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
          decoration: _box(selected),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(value, style: Pal.number(size: 32, height: 1.1).copyWith(color: color)),
              const SizedBox(height: 2),
              Text(label, style: const TextStyle(color: OrgColors.text, fontSize: 13, height: 1.3)),
              if (note != null) ...[
                const SizedBox(height: 4),
                Text(note, style: const TextStyle(color: OrgColors.muted, fontSize: 12.5, height: 1.3)),
              ],
            ],
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final main = _part(value, label, selected, onTap, note: note);
    final t = trailing;
    if (t == null) return SizedBox(width: double.infinity, child: main);
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(flex: 3, child: main),
          const SizedBox(width: 10),
          Expanded(flex: 2, child: _part(t.value, t.label, trailingSelected, onTrailingTap)),
        ],
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(8, 14, 8, 8),
        decoration: _box(false),
        // The lines draw their highlight on this.
        child: Material(
          type: MaterialType.transparency,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                child: Text(title,
                    style: const TextStyle(color: OrgColors.text, fontSize: 15, fontWeight: FontWeight.w600)),
              ),
              ...children,
            ],
          ),
        ),
      );
}

/// One bar split by the size of each part.
class _SplitBar extends StatelessWidget {
  const _SplitBar({required this.parts});

  final List<(int, Color)> parts;

  @override
  Widget build(BuildContext context) {
    final shown = parts.where((p) => p.$1 > 0).toList();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(7),
        child: SizedBox(
          height: 14,
          child: shown.isEmpty
              ? const ColoredBox(color: OrgColors.fill)
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (i, (n, c)) in shown.indexed) ...[
                      if (i > 0) const SizedBox(width: 2),
                      Expanded(flex: n, child: ColoredBox(color: c)),
                    ],
                  ],
                ),
        ),
      ),
    );
  }
}

/// A figure in a panel. Tap it to compare the committees by it.
class _MeasureLine extends StatelessWidget {
  const _MeasureLine({
    required this.name,
    required this.value,
    required this.selected,
    required this.onTap,
    this.detail,
    this.dot,
    this.fraction,
  });

  final String name;
  final String value;
  final String? detail;
  final Color? dot;

  /// 0 to 1: draws a bar under the name.
  final double? fraction;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: selected,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Ink(
            decoration: BoxDecoration(color: selected ? _tint : null, borderRadius: BorderRadius.circular(12)),
            padding: const EdgeInsets.fromLTRB(8, 10, 8, 10),
            child: Column(
              children: [
                Row(
                  children: [
                    if (dot != null) ...[
                      Container(width: 11, height: 11, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
                      const SizedBox(width: 9),
                    ],
                    Expanded(
                      child: Text(name,
                          style: TextStyle(
                            color: selected ? OrgColors.brandRed : OrgColors.text,
                            fontSize: 14,
                            fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                          )),
                    ),
                    if (detail != null) ...[
                      Text(detail!, style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
                      const SizedBox(width: 10),
                    ],
                    ConstrainedBox(
                      constraints: const BoxConstraints(minWidth: 42),
                      child: Text(value,
                          textAlign: TextAlign.right,
                          style: const TextStyle(color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w600)),
                    ),
                  ],
                ),
                if (fraction != null) ...[
                  const SizedBox(height: 6),
                  _Bar(fraction: fraction!),
                ],
              ],
            ),
          ),
        ),
      );
}

class _Bar extends StatelessWidget {
  const _Bar({required this.fraction, this.color = OrgColors.brandRed});

  final double fraction;
  final Color color;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: LinearProgressIndicator(
          value: fraction.clamp(0, 1).toDouble(),
          minHeight: 6,
          color: color,
          backgroundColor: OrgColors.fill,
        ),
      );
}

class _Tile extends StatelessWidget {
  const _Tile({required this.value, required this.label, required this.selected, required this.onTap});

  final String value;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.fromLTRB(6, 13, 6, 11),
          decoration: _box(selected),
          child: Column(
            children: [
              FittedBox(
                child: Text(value,
                    style: const TextStyle(color: OrgColors.text, fontSize: 21, fontWeight: FontWeight.w700)),
              ),
              const SizedBox(height: 3),
              Text(label,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: OrgColors.muted, fontSize: 11.5, height: 1.25)),
            ],
          ),
        ),
      );
}

/// "Compare by: Women", opens the list of figures.
class _ComparePicker extends StatelessWidget {
  const _ComparePicker({
    required this.page,
    required this.value,
    required this.complaints,
    required this.onChanged,
  });

  final _Page page;
  final _Measure value;
  final bool complaints;
  final ValueChanged<_Measure> onChanged;

  Future<void> _pick(BuildContext context) async {
    final m = await showOrgSheet<_Measure>(
      context,
      Builder(
        builder: (context) => OrgSheet(
          title: 'Compare by',
          children: [
            for (final m in _Measure.values)
              if (m.page == page && (m != _Measure.complaints || complaints))
                InkWell(
                  onTap: () => Navigator.of(context).pop(m),
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 4),
                    child: Row(
                      children: [
                        Icon(m == value ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                            color: m == value ? OrgColors.brandRed : OrgColors.muted, size: 21),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(m.label,
                              style: const TextStyle(
                                  color: OrgColors.text, fontSize: 15, fontWeight: FontWeight.w600)),
                        ),
                      ],
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
    if (m != null) onChanged(m);
  }

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: () => _pick(context),
        borderRadius: BorderRadius.circular(14),
        child: Container(
          height: 50,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: OrgColors.line),
          ),
          child: Row(
            children: [
              const Text('Compare by', style: TextStyle(color: OrgColors.muted, fontSize: 13)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(value.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                    style: const TextStyle(color: OrgColors.brandRed, fontSize: 14, fontWeight: FontWeight.w600)),
              ),
              const Icon(Icons.keyboard_arrow_down_rounded, color: OrgColors.brandRed),
            ],
          ),
        ),
      );
}

/// A small choice. Only the tabs are solid red.
class _OrderChip extends StatelessWidget {
  const _OrderChip({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: selected,
        child: InkWell(
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          borderRadius: BorderRadius.circular(12),
          child: Container(
            height: 40,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            decoration: BoxDecoration(
              color: selected ? _tint : Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: selected ? OrgColors.brandRed : OrgColors.line),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(label,
                  style: TextStyle(
                    color: selected ? OrgColors.brandRed : OrgColors.text,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  )),
            ),
          ),
        ),
      );
}

/// A committee below: its figure and a bar. Tap to go into it.
class _CompareRow extends StatelessWidget {
  const _CompareRow({
    required this.name,
    required this.about,
    required this.value,
    required this.fraction,
    required this.color,
    required this.onTap,
  });

  final String name;
  final String? about;
  final String value;
  final double fraction;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Material(
          color: onTap == null ? OrgColors.fill : Colors.white,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(16),
            child: Container(
              padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: OrgColors.cardEdge, width: 1.2),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(name,
                                      style: const TextStyle(
                                          color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w600)),
                                  if (about != null)
                                    Text(about!, style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            Text(value,
                                style: TextStyle(
                                  color: value == '–' ? OrgColors.muted : OrgColors.text,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                )),
                          ],
                        ),
                        const SizedBox(height: 8),
                        _Bar(fraction: fraction, color: color),
                      ],
                    ),
                  ),
                  SizedBox(
                    width: 30,
                    child: onTap == null
                        ? null
                        : const Icon(Icons.chevron_right_rounded, color: OrgColors.muted, size: 24),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}

class _PersonRow extends StatelessWidget {
  const _PersonRow({required this.person});

  final MemberAttendance person;

  @override
  Widget build(BuildContext context) {
    final p = person;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          InitialsAvatar(member: OrgRepository.instance.member(p.id), size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(p.name,
                    style: const TextStyle(color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w600)),
                Text(
                  p.called == 0
                      ? tr('Not called to a meeting yet')
                      : [
                          '${tr('Came to')} ${p.present} / ${p.called}',
                          if (p.leave > 0) '${p.leave} ${tr('on leave')}',
                        ].join(' · '),
                  style: const TextStyle(color: OrgColors.muted, fontSize: 12.5),
                ),
              ],
            ),
          ),
          Text(p.pct == null ? '–' : '${p.pct}%',
              style: TextStyle(color: pctColor(p.pct), fontSize: 16, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

/// Everyone on the committee with how often they came, sortable.
class _PeopleSheet extends StatefulWidget {
  const _PeopleSheet({required this.unit, required this.people});

  final OrgUnit unit;
  final List<MemberAttendance> people;

  @override
  State<_PeopleSheet> createState() => _PeopleSheetState();
}

class _PeopleSheetState extends State<_PeopleSheet> {
  _Order _order = _Order.low;

  @override
  Widget build(BuildContext context) {
    final list = [...widget.people]..sort((a, b) {
        if (_order != _Order.name) {
          final x = a.pct, y = b.pct;
          if ((x == null) != (y == null)) return x == null ? 1 : -1;
          if (x != null && y != null && x != y) return _order == _Order.high ? y - x : x - y;
        }
        return a.name.compareTo(b.name);
      });
    return OrgSheet(
      title: 'Attendance',
      subtitle: widget.unit.name,
      children: [
        Row(
          children: [
            for (final (i, o) in const [_Order.low, _Order.high, _Order.name].indexed) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(
                child: _OrderChip(label: o.label, selected: _order == o, onTap: () => setState(() => _order = o)),
              ),
            ],
          ],
        ),
        const SizedBox(height: 16),
        for (final p in list) _PersonRow(person: p),
      ],
    );
  }
}

/// The committees behind one "needs attention" entry.
class _AttentionSheet extends StatelessWidget {
  const _AttentionSheet({required this.group});

  final AttentionGroup group;

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    return OrgSheet(
      title: _attentionTitle(group.reason),
      children: [
        for (final a in group.items)
          InkWell(
            onTap: repo.hasUnit(a.unitId) ? () => openCommittee(context, a.unitId) : null,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(a.name,
                            style: const TextStyle(
                                color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w600)),
                        Text(
                          [
                            if (a.parentName.isNotEmpty) tr(_short(a.parentName)),
                            _attentionDetail(group.reason, a.value),
                          ].where((s) => s.isNotEmpty).join(' · '),
                          style: const TextStyle(color: OrgColors.muted, fontSize: 12.5),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
                ],
              ),
            ),
          ),
        if (group.count > group.items.length)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('${formatIndian(group.count - group.items.length)} ${tr('more')}',
                style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
          ),
      ],
    );
  }
}

Color pctColor(int? pct) => pct == null
    ? OrgColors.muted
    : pct >= 75
        ? OrgColors.success
        : pct >= 55
            ? OrgColors.warning
            : OrgColors.brandRed;
