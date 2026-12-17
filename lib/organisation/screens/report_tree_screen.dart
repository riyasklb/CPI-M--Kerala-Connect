import 'package:flutter/material.dart' hide Text;

import '../../l10n/l10n.dart';
import '../data/org_api.dart';
import '../data/org_models.dart';
import '../data/org_repository.dart';
import '../org_ui.dart';
import '../utils/org_format.dart';
import '../widgets/luxe.dart';
import '../widgets/report_kit.dart';
import 'reports_screen.dart' show openMeetingReports, pctColor;
import '../../home/party_style.dart' show Pal;

enum _Span {
  month('This month'),
  days30('Last 30 days'),
  months3('Last 3 months');

  const _Span(this.label);

  final String label;

  (DateTime, DateTime) get range {
    final today = dateOnly(DateTime.now());
    return switch (this) {
      _Span.month => (DateTime(today.year, today.month, 1), today),
      _Span.days30 => (today.subtract(const Duration(days: 29)), today),
      _Span.months3 => (DateTime(today.year, today.month - 2, 1), today),
    };
  }
}

/// Reports as a tree: for one committee, how everything below it is going,
/// rolled up level by level. Tap a committee to go down a level; tap a
/// report to read it.
class ReportTreeScreen extends StatefulWidget {
  const ReportTreeScreen({super.key, required this.unitId, this.own, this.span});

  final String unitId;

  /// This committee's own latest report, when opened from the level above.
  final TreeReport? own;
  final Object? span;

  @override
  State<ReportTreeScreen> createState() => _ReportTreeScreenState();
}

class _ReportTreeScreenState extends State<ReportTreeScreen> {
  late _Span _span = widget.span is _Span ? widget.span! as _Span : _Span.days30;
  ReportTree? _data;
  String? _error;
  bool _allRecent = false;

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
    final (from, to) = _span.range;
    try {
      final d = await OrgApi.reportTree(widget.unitId, from, to);
      if (mounted) setState(() => _data = d);
    } on OrgApiError catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  void _openChild(TreeChild c) {
    if (c.hasBelow) {
      Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => ReportTreeScreen(unitId: c.unitId, own: c.own, span: _span),
      ));
    } else if (c.own != null) {
      showReportSheet(context, c.own!.meetingId);
    } else {
      showOrgSnack(context, 'No report from this committee in this period.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final unit = OrgRepository.instance.unit(widget.unitId);
    final d = _data;
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Scaffold(
      backgroundColor: OrgColors.background,
      appBar: AppBar(
        backgroundColor: OrgColors.background,
        surfaceTintColor: Colors.transparent,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Reports', style: Lux.serif(size: 19, weight: FontWeight.w600)),
            Text('${unit.name} ${tr('and below')}', style: const TextStyle(fontFamily: Pal.sansFont, fontFamilyFallback: Pal.sansFallback, color: OrgColors.muted, fontSize: 12.5, fontWeight: FontWeight.w400)),
          ],
        ),
        actions: [
          IconButton(
            tooltip: tr('All meetings'),
            onPressed: () => openMeetingReports(context, widget.unitId),
            icon: const Icon(Icons.event_note_rounded, color: OrgColors.text),
          ),
        ],
      ),
      body: RefreshIndicator(
        color: OrgColors.brandRed,
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(16, 4, 16, 32 + bottom),
          children: [
            _SpanChips(
              value: _span,
              onChanged: (s) {
                setState(() => _span = s);
                _load();
              },
            ),
            const SizedBox(height: 12),
            if (widget.own != null) ...[
              _OwnReport(report: widget.own!, unitName: unit.name),
              const SizedBox(height: 14),
            ],
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 40),
                child: Column(
                  children: [
                    Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: OrgColors.muted)),
                    const SizedBox(height: 12),
                    FilledButton(onPressed: _load, style: orgFilledButton, child: const Text('Try again')),
                  ],
                ),
              )
            else if (d == null) ...[
              const SkeletonBlock(height: 190),
              const SizedBox(height: 16),
              const SkeletonList(count: 4),
            ] else if (d.counts.units == 0)
              const EmptyHint(icon: Icons.account_tree_outlined, message: 'There are no committees below this one.')
            else ...[
              _Overall(counts: d.counts, below: d.children.isEmpty ? null : d.children.first.level),
              if (d.areas.isNotEmpty) ...[
                const SizedBox(height: 22),
                const OrgSectionTitle('What the reports are about'),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [for (final a in d.areas) AreaChip(a.area, count: a.count)],
                ),
              ],
              if (d.attention.isNotEmpty) ...[
                const SizedBox(height: 22),
                OrgSectionTitle(
                  'Needs your attention',
                  trailing: _CountBadge(d.attention.length, color: OrgColors.brandRed),
                ),
                const SizedBox(height: 10),
                for (final r in d.attention)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _ReportTile(report: r, showHelp: true),
                  ),
              ],
              const SizedBox(height: 22),
              OrgSectionTitle(d.children.isEmpty ? 'Committees below' : d.children.first.level.plural),
              const SizedBox(height: 4),
              Text(
                d.children.any((c) => c.hasBelow)
                    ? tr('Tap one to see the committees under it.')
                    : tr('Tap one to read its report.'),
                style: const TextStyle(color: OrgColors.muted, fontSize: 12.5),
              ),
              const SizedBox(height: 10),
              for (final c in d.children)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _ChildRow(child: c, onTap: () => _openChild(c)),
                ),
              if (d.recent.isNotEmpty) ...[
                const SizedBox(height: 14),
                const OrgSectionTitle('Latest reports'),
                const SizedBox(height: 10),
                for (final r in (_allRecent ? d.recent : d.recent.take(5)))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _ReportTile(report: r),
                  ),
                if (!_allRecent && d.recent.length > 5)
                  Center(
                    child: TextButton(
                      onPressed: () => setState(() => _allRecent = true),
                      style: TextButton.styleFrom(foregroundColor: OrgColors.brandRed),
                      child: Text('${tr('Show all')} (${d.recent.length})'),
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

class _SpanChips extends StatelessWidget {
  const _SpanChips({required this.value, required this.onChanged});

  final _Span value;
  final ValueChanged<_Span> onChanged;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final s in _Span.values) ...[
            if (s != _Span.month) const SizedBox(width: 8),
            ChoiceChip(
              label: Text(s.label),
              selected: s == value,
              showCheckmark: false,
              selectedColor: OrgColors.brandRed,
              backgroundColor: Colors.white,
              side: BorderSide(color: s == value ? OrgColors.brandRed : OrgColors.line),
              labelStyle: TextStyle(
                color: s == value ? Colors.white : OrgColors.text,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              onSelected: (_) => onChanged(s),
            ),
          ],
        ],
      ),
    );
  }
}

/// The whole tree in one card: how many reported, how it is going, the
/// meetings and attendance, and how many are asking for help.
class _Overall extends StatelessWidget {
  const _Overall({required this.counts, required this.below});

  final HealthCounts counts;
  final OrgLevel? below;

  @override
  Widget build(BuildContext context) {
    final c = counts;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: OrgColors.cardEdge),
        boxShadow: [
          BoxShadow(color: const Color(0xFF7A3A2A).withValues(alpha: 0.07), blurRadius: 22, offset: const Offset(0, 10)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('OVERALL',
              style: TextStyle(color: Color(0xFFB07A2A), fontSize: 11.5, fontWeight: FontWeight.w600, letterSpacing: 1.4)),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('${c.reported}', style: Pal.number(size: 34)),
              Padding(
                padding: const EdgeInsets.only(bottom: 6, left: 6),
                child: Text('of ${c.units} committees reported',
                    style: const TextStyle(color: OrgColors.muted, fontSize: 13)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          HealthBar(c, height: 12),
          const SizedBox(height: 10),
          HealthLegend(c),
          const SizedBox(height: 14),
          const Divider(height: 1),
          const SizedBox(height: 12),
          Row(
            children: [
              _Stat(value: '${c.held}', label: 'Meetings held'),
              _Stat(
                value: c.attendancePct == null ? '–' : '${c.attendancePct}%',
                label: 'Attendance',
                color: pctColor(c.attendancePct),
              ),
              _Stat(
                value: '${c.help}',
                label: 'Asking for help',
                color: c.help > 0 ? OrgColors.brandRed : OrgColors.text,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label, this.color = OrgColors.text});

  final String value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(value, style: TextStyle(color: color, fontSize: 20, fontWeight: FontWeight.w700)),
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

class _CountBadge extends StatelessWidget {
  const _CountBadge(this.n, {required this.color});

  final int n;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(12)),
        child: Text('$n', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 12.5)),
      );
}

/// A committee directly below: its own latest report, and everything
/// under it rolled up.
class _ChildRow extends StatelessWidget {
  const _ChildRow({required this.child, required this.onTap});

  final TreeChild child;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = child.counts;
    final own = child.own;
    final flags = <Widget>[
      if (c.serious > 0) _Flag(tr('${c.serious} serious'), OrgColors.brandRed),
      if (c.help > 0) _Flag(tr('${c.help} asking for help'), OrgColors.brandRed),
      if (c.watch > 0) _Flag(tr('${c.watch} need attention'), OrgColors.warning),
    ];
    return OrgCard(
      onTap: onTap,
      borderColor: own?.health == ReportHealth.serious ? OrgColors.brandRed.withValues(alpha: 0.4) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              HealthDot(own?.health, size: 14),
              const SizedBox(width: 10),
              Expanded(
                child: Text(child.name,
                    style: const TextStyle(color: OrgColors.text, fontWeight: FontWeight.w600, fontSize: 15)),
              ),
              if (c.attendancePct != null)
                Text('${c.attendancePct}%',
                    style: TextStyle(color: pctColor(c.attendancePct), fontWeight: FontWeight.w600, fontSize: 13)),
              const SizedBox(width: 6),
              Icon(child.hasBelow ? Icons.chevron_right_rounded : Icons.description_outlined,
                  color: OrgColors.muted, size: child.hasBelow ? 22 : 18),
            ],
          ),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.only(left: 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  own == null
                      ? tr('No report from the committee itself')
                      : '${tr(own.health.label)} · ${formatDayMonth(own.startsAt)}'
                          '${own.helpNeeded.isNotEmpty ? ' · ${tr('needs help')}' : ''}',
                  style: TextStyle(
                    color: own == null ? OrgColors.muted : own.health.color,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (own != null && (own.helpNeeded.isNotEmpty || own.issues.isNotEmpty)) ...[
                  const SizedBox(height: 4),
                  Text(
                    own.helpNeeded.isNotEmpty ? own.helpNeeded : own.issues,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: OrgColors.text, fontSize: 13, height: 1.35),
                  ),
                ],
                if (child.hasBelow) ...[
                  const SizedBox(height: 10),
                  HealthBar(c, height: 7),
                  const SizedBox(height: 6),
                  Text(
                    tr('${c.reported} of ${c.units} reported · ${c.held} meetings held'),
                    style: const TextStyle(color: OrgColors.muted, fontSize: 12),
                  ),
                ],
                if (child.hasBelow && flags.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(spacing: 6, runSpacing: 6, children: flags),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Flag extends StatelessWidget {
  const _Flag(this.text, this.color);

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10)),
        child: Text(text, style: TextStyle(color: color, fontSize: 11.5, fontWeight: FontWeight.w600)),
      );
}

/// One report in a list: which committee, how it is going, and the gist.
class _ReportTile extends StatelessWidget {
  const _ReportTile({required this.report, this.showHelp = false});

  final TreeReport report;
  final bool showHelp;

  @override
  Widget build(BuildContext context) {
    final r = report;
    final gist = showHelp && r.helpNeeded.isNotEmpty
        ? r.helpNeeded
        : (r.issues.isNotEmpty ? r.issues : (r.helpNeeded.isNotEmpty ? r.helpNeeded : r.workDone));
    return OrgCard(
      onTap: () => showReportSheet(context, r.meetingId),
      padding: EdgeInsets.zero,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: 5,
              decoration: BoxDecoration(
                color: r.health.color,
                borderRadius: const BorderRadius.horizontal(left: Radius.circular(18)),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(r.unitName,
                              style: const TextStyle(color: OrgColors.text, fontWeight: FontWeight.w600, fontSize: 14)),
                        ),
                        HealthPill(r.health, dense: true),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [if (r.parentName != null) r.parentName!, formatDayMonth(r.startsAt)].join(' · '),
                      style: const TextStyle(color: OrgColors.muted, fontSize: 12),
                    ),
                    if (gist.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      if (showHelp && r.helpNeeded.isNotEmpty)
                        Text(tr('Help needed'),
                            style: const TextStyle(
                                color: OrgColors.brandRed, fontSize: 11.5, fontWeight: FontWeight.w600)),
                      Text(gist,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: OrgColors.text, fontSize: 13, height: 1.4)),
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
}

/// On a drilled-down page: the committee's own latest report, on top.
class _OwnReport extends StatelessWidget {
  const _OwnReport({required this.report, required this.unitName});

  final TreeReport report;
  final String unitName;

  @override
  Widget build(BuildContext context) {
    return OrgCard(
      onTap: () => showReportSheet(context, report.meetingId),
      child: Row(
        children: [
          HealthDot(report.health, size: 14),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text("Secretary's report", style: Lux.serif(size: 16, weight: FontWeight.w600)),
                Text('${tr(report.health.label)} · ${formatDayMonth(report.startsAt)}',
                    style: TextStyle(color: report.health.color, fontSize: 12.5, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
          const Text('Read', style: TextStyle(color: OrgColors.brandRed, fontWeight: FontWeight.w600)),
          const Icon(Icons.chevron_right_rounded, color: OrgColors.brandRed),
        ],
      ),
    );
  }
}
