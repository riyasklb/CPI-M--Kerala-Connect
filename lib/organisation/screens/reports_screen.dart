import 'package:flutter/material.dart' hide Text;

import '../../l10n/l10n.dart';
import '../data/org_api.dart';
import '../data/org_models.dart';
import '../data/org_repository.dart';
import '../org_routes.dart';
import 'report_tree_screen.dart';
import '../org_ui.dart';
import '../utils/org_format.dart';
import '../../home/party_style.dart' show Pal;

export 'analysis_screen.dart' show openAnalysis;

/// Secretaries' reports from everything below, as a tree.
void openReports(BuildContext context, String unitId) => Navigator.of(context)
    .push(MaterialPageRoute<void>(builder: (_) => ReportTreeScreen(unitId: unitId)));

/// Every meeting in the tree by date, with attendance and decisions.
void openMeetingReports(BuildContext context, String unitId) => Navigator.of(context)
    .push(MaterialPageRoute<void>(builder: (_) => MeetingReportsScreen(unitId: unitId)));

// ------------------------------------------------------------ periods

enum ReportPeriod {
  month('This month'),
  days30('Last 30 days'),
  months3('Last 3 months');

  const ReportPeriod(this.label);

  final String label;

  (DateTime, DateTime) get range {
    final today = dateOnly(DateTime.now());
    return switch (this) {
      ReportPeriod.month => (DateTime(today.year, today.month, 1), today),
      ReportPeriod.days30 => (today.subtract(const Duration(days: 29)), today),
      ReportPeriod.months3 => (DateTime(today.year, today.month - 2, 1), today),
    };
  }
}

class PeriodChips extends StatelessWidget {
  const PeriodChips({super.key, required this.value, required this.onChanged});

  final ReportPeriod value;
  final ValueChanged<ReportPeriod> onChanged;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      children: [
        for (final p in ReportPeriod.values)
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
      child: Text(pct == null ? '–' : '$pct%', style: TextStyle(color: c, fontWeight: FontWeight.w600)),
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
  ReportPeriod _period = ReportPeriod.month;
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
            const Text('Meetings', style: TextStyle(fontFamily: Pal.serifFont, fontFamilyFallback: Pal.serifFallback, letterSpacing: -0.3, fontWeight: FontWeight.w600, fontSize: 19)),
            Text('${unit.name} ${tr('and below')}', style: const TextStyle(fontFamily: Pal.sansFont, fontFamilyFallback: Pal.sansFallback, color: OrgColors.muted, fontSize: 12.5, fontWeight: FontWeight.w400)),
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
            PeriodChips(value: _period, onChanged: (p) {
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
                                    style: const TextStyle(fontWeight: FontWeight.w600, color: OrgColors.text)),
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
                              style: const TextStyle(color: OrgColors.brandRed, fontWeight: FontWeight.w600, fontSize: 13),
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
            child: Text(value, style: TextStyle(color: color, fontSize: 22, fontWeight: FontWeight.w700)),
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

