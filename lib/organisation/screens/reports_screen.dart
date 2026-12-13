import 'package:flutter/material.dart' hide Text;

import '../../l10n/l10n.dart';
import '../data/org_api.dart';
import '../data/org_models.dart';
import '../data/org_repository.dart';
import '../org_routes.dart';
import 'report_tree_screen.dart';
import '../widgets/community_totals.dart';
import '../org_ui.dart';
import '../utils/org_format.dart';

/// Secretaries' reports from everything below, as a tree.
void openReports(BuildContext context, String unitId) => Navigator.of(context)
    .push(MaterialPageRoute<void>(builder: (_) => ReportTreeScreen(unitId: unitId)));

/// Every meeting in the tree by date, with attendance and decisions.
void openMeetingReports(BuildContext context, String unitId) => Navigator.of(context)
    .push(MaterialPageRoute<void>(builder: (_) => MeetingReportsScreen(unitId: unitId)));

void openAnalysis(BuildContext context, String unitId) => Navigator.of(context)
    .push(MaterialPageRoute<void>(builder: (_) => AnalysisScreen(unitId: unitId)));

// ------------------------------------------------------------ periods

enum _Period {
  month('This month'),
  days30('Last 30 days'),
  months3('Last 3 months');

  const _Period(this.label);

  final String label;

  (DateTime, DateTime) get range {
    final today = dateOnly(DateTime.now());
    return switch (this) {
      _Period.month => (DateTime(today.year, today.month, 1), today),
      _Period.days30 => (today.subtract(const Duration(days: 29)), today),
      _Period.months3 => (DateTime(today.year, today.month - 2, 1), today),
    };
  }
}

class _PeriodChips extends StatelessWidget {
  const _PeriodChips({required this.value, required this.onChanged});

  final _Period value;
  final ValueChanged<_Period> onChanged;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      children: [
        for (final p in _Period.values)
          ChoiceChip(
            label: Text(p.label),
            selected: value == p,
            onSelected: (_) => onChanged(p),
            selectedColor: OrgColors.deepRed,
            labelStyle: TextStyle(
              color: value == p ? Colors.white : OrgColors.text,
              fontWeight: FontWeight.w600,
              fontSize: 12.5,
            ),
            backgroundColor: Colors.white,
            side: const BorderSide(color: OrgColors.line),
            showCheckmark: false,
            visualDensity: VisualDensity.compact,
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

class _PctBadge extends StatelessWidget {
  const _PctBadge(this.pct);

  final int? pct;

  @override
  Widget build(BuildContext context) {
    final c = pctColor(pct);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(20)),
      child: Text(pct == null ? '–' : '$pct%', style: TextStyle(color: c, fontWeight: FontWeight.w800)),
    );
  }
}

Widget _failed(String message, VoidCallback retry) => Padding(
      padding: const EdgeInsets.only(top: 40),
      child: Column(
        children: [
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          FilledButton(onPressed: retry, style: orgFilledButton, child: const Text('Try again')),
        ],
      ),
    );

const Widget _spinner = Padding(
  padding: EdgeInsets.only(top: 60),
  child: SkeletonList(),
);

// ============================================================ reports

/// Every meeting report in the secretary's tree, by date: attendance,
/// decisions, and the committees below that gave no report.
class MeetingReportsScreen extends StatefulWidget {
  const MeetingReportsScreen({super.key, required this.unitId});

  final String unitId;

  @override
  State<MeetingReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<MeetingReportsScreen> {
  _Period _period = _Period.month;
  ReportSummary? _data;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _data = null;
      _error = null;
    });
    final (from, to) = _period.range;
    try {
      final d = await OrgApi.reports(widget.unitId, from, to);
      if (mounted) setState(() => _data = d);
    } on OrgApiError catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final unit = repo.unit(widget.unitId);
    final d = _data;
    final (from, to) = _period.range;
    return Scaffold(
      backgroundColor: OrgColors.background,
      appBar: AppBar(
        backgroundColor: OrgColors.background,
        surfaceTintColor: Colors.transparent,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Meetings', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
            Text('${unit.name} ${tr('and below')}', style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
          ],
        ),
      ),
      body: RefreshIndicator(
        color: OrgColors.brandRed,
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(16, 4, 16, 32 + MediaQuery.paddingOf(context).bottom),
          children: [
            _PeriodChips(value: _period, onChanged: (p) {
              setState(() => _period = p);
              _load();
            }),
            const SizedBox(height: 4),
            Text('${formatDate(from)} – ${formatDate(to)}', style: const TextStyle(color: OrgColors.muted, fontSize: 12)),
            const SizedBox(height: 12),
            if (_error != null)
              _failed(_error!, _load)
            else if (d == null)
              _spinner
            else ...[
              Row(
                children: [
                  Expanded(child: _Tile(value: '${d.held}', label: 'Meetings')),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _Tile(
                      value: d.attendancePct == null ? '–' : '${d.attendancePct}%',
                      label: 'Average attendance',
                      color: pctColor(d.attendancePct),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _Tile(
                      value: '${d.noReport}',
                      label: 'No report',
                      color: d.noReport > 0 ? OrgColors.brandRed : OrgColors.success,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (d.meetings.isEmpty)
                const EmptyHint(icon: Icons.event_busy_rounded, message: 'No meetings in this period.')
              else
                for (final m in d.meetings)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: OrgCard(
                      borderColor: m.held ? null : OrgColors.brandRed.withValues(alpha: 0.5),
                      onTap: repo.hasMeeting(m.id) ? () => openMeeting(context, m.id) : null,
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(m.unitName,
                                    style: const TextStyle(fontWeight: FontWeight.w800, color: OrgColors.text)),
                                const SizedBox(height: 2),
                                Text(
                                  [
                                    formatDayMonth(m.startsAt),
                                    tr(m.kind == MeetingKind.generalBody ? 'General body' : 'Committee'),
                                    if (m.held) '${m.decisions} ${tr(m.decisions == 1 ? 'decision' : 'decisions')}' else tr('No report yet'),
                                  ].join(' · '),
                                  style: TextStyle(
                                    color: m.held ? OrgColors.muted : OrgColors.brandRed,
                                    fontSize: 12.5,
                                    fontWeight: m.held ? FontWeight.w400 : FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          _PctBadge(m.pct),
                        ],
                      ),
                    ),
                  ),
              if (d.silent.isNotEmpty) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFDECEC),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFF5C6C6)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.report_gmailerrorred_rounded, color: OrgColors.brandRed, size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${d.silent.length} ${tr('committees below gave no report in this period')}',
                              style: const TextStyle(color: OrgColors.brandRed, fontWeight: FontWeight.w800, fontSize: 13),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final s in d.silent)
                            ActionChip(
                              label: Text(s.name),
                              onPressed: repo.hasUnit(s.unitId) ? () => openCommittee(context, s.unitId) : null,
                              backgroundColor: Colors.white,
                              side: const BorderSide(color: Color(0xFFF5C6C6)),
                              visualDensity: VisualDensity.compact,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.value, required this.label, this.color = OrgColors.text});

  final String value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return OrgCard(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
      child: Column(
        children: [
          FittedBox(
            child: Text(value, style: TextStyle(color: color, fontSize: 22, fontWeight: FontWeight.w800)),
          ),
          const SizedBox(height: 2),
          Text(label,
              textAlign: TextAlign.center,
              maxLines: 2,
              style: const TextStyle(color: OrgColors.muted, fontSize: 11.5, height: 1.2)),
        ],
      ),
    );
  }
}

// =========================================================== analysis

enum _Sort {
  attendance('Low attendance'),
  noReport('No report'),
  late('Late tasks'),
  complaints('Complaints');

  const _Sort(this.label);

  final String label;
}

/// State or district at a glance: every committee directly below, with
/// meetings, attendance, missing reports, late tasks and complaints; what
/// needs attention comes first. Tap a row to go a level down.
class AnalysisScreen extends StatefulWidget {
  const AnalysisScreen({super.key, required this.unitId});

  final String unitId;

  @override
  State<AnalysisScreen> createState() => _AnalysisScreenState();
}

class _AnalysisScreenState extends State<AnalysisScreen> {
  _Period _period = _Period.month;
  _Sort _sort = _Sort.attendance;
  AnalysisSummary? _data;
  List<AttentionItem>? _attention;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _data = null;
      _error = null;
    });
    final (from, to) = _period.range;
    try {
      final results = await Future.wait<Object>([
        OrgApi.analysis(widget.unitId, from, to),
        if (_attention == null) OrgApi.attention(widget.unitId),
      ]);
      if (!mounted) return;
      setState(() {
        _data = results[0] as AnalysisSummary;
        if (results.length > 1) _attention = results[1] as List<AttentionItem>;
      });
    } on OrgApiError catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  List<AnalysisRow> _sorted(List<AnalysisRow> rows) {
    final list = [...rows];
    int cmp(AnalysisRow a, AnalysisRow b) => switch (_sort) {
          _Sort.attendance => (a.attendancePct ?? 101).compareTo(b.attendancePct ?? 101),
          _Sort.noReport => b.noReport.compareTo(a.noReport),
          _Sort.late => b.lateTasks.compareTo(a.lateTasks),
          _Sort.complaints => b.complaints.compareTo(a.complaints),
        };
    list.sort((a, b) {
      final c = cmp(a, b);
      return c != 0 ? c : a.name.compareTo(b.name);
    });
    return list;
  }

  String _why(AttentionItem a) => switch (a.reason) {
        AttentionReason.noMeeting => a.value < 0
            ? tr('No committee meeting recorded yet')
            : '${tr('No committee meeting for')} ${a.value} ${tr('days')}',
        AttentionReason.lowGeneralBody => '${tr('General body attendance')} ${a.value}%',
        AttentionReason.lateTasks => '${a.value} ${tr('tasks past their date')}',
        AttentionReason.noReport =>
          '${a.value} ${tr(a.value == 1 ? 'meeting without a report' : 'meetings without a report')}',
        AttentionReason.attendanceMissing => tr('General body attendance not marked'),
      };

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final unit = repo.unit(widget.unitId);
    final d = _data;
    final attention = _attention;
    return Scaffold(
      backgroundColor: OrgColors.background,
      appBar: AppBar(
        backgroundColor: OrgColors.background,
        surfaceTintColor: Colors.transparent,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${tr('Analysis')} · ${unit.level == OrgLevel.state ? tr('Kerala') : unit.place}',
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
            Text(unit.name, style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
          ],
        ),
      ),
      body: RefreshIndicator(
        color: OrgColors.brandRed,
        onRefresh: () {
          _attention = null;
          return _load();
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(16, 4, 16, 32 + MediaQuery.paddingOf(context).bottom),
          children: [
            _PeriodChips(value: _period, onChanged: (p) {
              setState(() => _period = p);
              _load();
            }),
            const SizedBox(height: 12),
            if (_error != null)
              _failed(_error!, _load)
            else if (d == null)
              _spinner
            else ...[
              Row(
                children: [
                  Expanded(child: _Tile(value: formatIndian(d.meetings), label: 'Meetings')),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _Tile(
                      value: d.attendancePct == null ? '–' : '${d.attendancePct}%',
                      label: 'Attendance',
                      color: pctColor(d.attendancePct),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _Tile(
                      value: '${d.noReport}',
                      label: 'No report',
                      color: d.noReport > 0 ? OrgColors.brandRed : OrgColors.success,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _Tile(
                      value: '${d.complaints}',
                      label: 'Complaints',
                      color: d.complaints > 0 ? OrgColors.warning : OrgColors.text,
                    ),
                  ),
                ],
              ),
              if (attention != null && attention.isNotEmpty) ...[
                const SizedBox(height: 18),
                const OrgSectionTitle('Needs attention'),
                const SizedBox(height: 4),
                const Text('Found by the app from meetings, reports and tasks.',
                    style: TextStyle(color: OrgColors.muted, fontSize: 12)),
                const SizedBox(height: 8),
                for (final a in attention.take(8))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: OrgCard(
                      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
                      child: Row(
                        children: [
                          Container(
                            width: 8,
                            height: 36,
                            decoration: BoxDecoration(
                              color: a.reason == AttentionReason.noMeeting ? OrgColors.brandRed : OrgColors.warning,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(a.name, style: const TextStyle(fontWeight: FontWeight.w800, color: OrgColors.text)),
                                Text(_why(a), style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
                              ],
                            ),
                          ),
                          if (repo.hasUnit(a.unitId))
                            TextButton(
                              onPressed: () => openCommittee(context, a.unitId),
                              style: TextButton.styleFrom(foregroundColor: OrgColors.brandRed),
                              child: const Text('Open'),
                            ),
                        ],
                      ),
                    ),
                  ),
                if (attention.length > 8)
                  Text('${attention.length - 8} ${tr('more')}',
                      style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
              ],
              if (d.rows.isNotEmpty) ...[
                const SizedBox(height: 18),
                OrgSectionTitle(d.rows.first.level.plural),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final s in _Sort.values)
                      ChoiceChip(
                        label: Text(s.label),
                        selected: _sort == s,
                        onSelected: (_) => setState(() => _sort = s),
                        selectedColor: OrgColors.brandRed,
                        labelStyle: TextStyle(
                          color: _sort == s ? Colors.white : OrgColors.text,
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                        ),
                        backgroundColor: Colors.white,
                        side: const BorderSide(color: OrgColors.line),
                        showCheckmark: false,
                        visualDensity: VisualDensity.compact,
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: OrgColors.line),
                  ),
                  child: Column(
                    children: [
                      const Padding(
                        padding: EdgeInsets.fromLTRB(14, 10, 14, 8),
                        child: Row(
                          children: [
                            Expanded(flex: 5, child: Text('Committee', style: _head)),
                            Expanded(flex: 3, child: Text('Attendance', style: _head, textAlign: TextAlign.center)),
                            Expanded(flex: 2, child: Text('No report', style: _head, textAlign: TextAlign.center)),
                            Expanded(flex: 2, child: Text('Late', style: _head, textAlign: TextAlign.center)),
                          ],
                        ),
                      ),
                      for (final r in _sorted(d.rows)) ...[
                        const Divider(height: 1, color: OrgColors.line),
                        InkWell(
                          onTap: r.level == OrgLevel.branch ? () => openCommittee(context, r.unitId) : () => openAnalysis(context, r.unitId),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                            child: Row(
                              children: [
                                Expanded(
                                  flex: 5,
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        r.name.replaceAll(RegExp(r' (District|Area|Local) Committee$'), ''),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontWeight: FontWeight.w700, color: OrgColors.text),
                                      ),
                                      Text('${r.meetings} ${tr('meetings')} · ${formatIndian(r.members)} ${tr('members')}',
                                          style: const TextStyle(color: OrgColors.muted, fontSize: 11.5)),
                                    ],
                                  ),
                                ),
                                Expanded(
                                  flex: 3,
                                  child: Center(child: _PctBadge(r.attendancePct)),
                                ),
                                Expanded(
                                  flex: 2,
                                  child: Text('${r.noReport}',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        color: r.noReport > 0 ? OrgColors.brandRed : OrgColors.muted,
                                      )),
                                ),
                                Expanded(
                                  flex: 2,
                                  child: Text('${r.lateTasks}',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        color: r.lateTasks > 0 ? OrgColors.warning : OrgColors.muted,
                                      )),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  d.rows.first.level == OrgLevel.branch
                      ? tr('Tap a branch to open it.')
                      : tr('Tap a row to see the committees under it.'),
                  style: const TextStyle(color: OrgColors.muted, fontSize: 12),
                ),
              ],
              const SizedBox(height: 26),
              CommunityTotalsCard(unitId: widget.unitId),
            ],
          ],
        ),
      ),
    );
  }
}

const TextStyle _head = TextStyle(color: OrgColors.muted, fontSize: 11.5, fontWeight: FontWeight.w700);
