import 'package:flutter/material.dart' hide Text;

import '../../l10n/l10n.dart';
import '../data/org_api.dart';
import '../data/org_repository.dart';
import '../org_ui.dart';
import '../utils/org_format.dart';
import '../widgets/luxe.dart';
import '../widgets/report_kit.dart';
import '../../home/party_style.dart' show Pal;

enum _Span {
  days30('Last 30 days'),
  months3('Last 3 months');

  const _Span(this.label);

  final String label;

  (DateTime, DateTime) get range {
    final today = dateOnly(DateTime.now());
    return switch (this) {
      _Span.days30 => (today.subtract(const Duration(days: 29)), today),
      _Span.months3 => (DateTime(today.year, today.month - 2, 1), today),
    };
  }
}

/// What the secretaries below wrote after their meetings. Two questions
/// only: who needs me, and who has not reported. A request for help is shown
/// to the committee directly above; a serious report to every committee
/// above (rpc report_tree). Meeting numbers are in Analysis.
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
  bool _allAttention = false;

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
            Text('${tr(unit.name)} ${tr('and below')}', style: const TextStyle(fontFamily: Pal.sansFont, fontFamilyFallback: Pal.sansFallback, color: OrgColors.muted, fontSize: 12.5, fontWeight: FontWeight.w400)),
          ],
        ),
      ),
      body: RefreshIndicator(
        color: OrgColors.brandRed,
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(16, 4, 16, 32 + bottom),
          children: [
            const Text('What secretaries write after their meetings.',
                style: TextStyle(color: OrgColors.muted, fontSize: 13)),
            const SizedBox(height: 12),
            _SpanChips(
              value: _span,
              onChanged: (s) {
                setState(() => _span = s);
                _load();
              },
            ),
            const SizedBox(height: 14),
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
              _Overall(counts: d.counts),
              const SizedBox(height: 28),
              OrgSectionTitle(
                'Needs your attention',
                trailing: d.attention.isEmpty ? null : _CountBadge(d.attention.length, color: OrgColors.brandRed),
              ),
              const SizedBox(height: 12),
              if (d.attention.isEmpty)
                const OrgCard(
                  child: Row(
                    children: [
                      Icon(Icons.check_circle_rounded, color: OrgColors.success, size: 22),
                      SizedBox(width: 12),
                      Expanded(
                        child: Text('Nobody is asking you for help.',
                            style: TextStyle(color: OrgColors.text, fontSize: 14)),
                      ),
                    ],
                  ),
                )
              else ...[
                for (final r in (_allAttention ? d.attention : d.attention.take(3)))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _ReportTile(report: r),
                  ),
                if (!_allAttention && d.attention.length > 3)
                  Center(
                    child: TextButton(
                      onPressed: () => setState(() => _allAttention = true),
                      style: TextButton.styleFrom(foregroundColor: OrgColors.brandRed),
                      child: Text('${tr('Show all')} (${d.attention.length})'),
                    ),
                  ),
              ],
              const SizedBox(height: 18),
              OrgSectionTitle(d.children.isEmpty ? 'Committees below' : d.children.first.level.plural),
              const SizedBox(height: 12),
              OrgCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (final (i, c) in d.children.indexed) ...[
                      if (i > 0) const Divider(height: 1, thickness: 0.6, indent: 16, color: OrgColors.line),
                      _ChildRow(child: c, onTap: () => _openChild(c)),
                    ],
                  ],
                ),
              ),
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
            if (s != _Span.values.first) const SizedBox(width: 8),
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

/// How many reported, and how it is going with them.
class _Overall extends StatelessWidget {
  const _Overall({required this.counts});

  final HealthCounts counts;

  @override
  Widget build(BuildContext context) {
    final c = counts;
    return OrgCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text('${c.reported}', style: Pal.number(size: 30)),
              const SizedBox(width: 8),
              Expanded(
                child: Text('of ${c.units} committees reported',
                    style: const TextStyle(color: OrgColors.muted, fontSize: 13.5)),
              ),
            ],
          ),
          if (c.reported > 0) ...[
            const SizedBox(height: 12),
            const Divider(height: 1, thickness: 0.6, color: OrgColors.line),
            const SizedBox(height: 14),
            Row(
              children: [
                _Stat(value: '${c.serious}', label: 'Serious', color: OrgColors.brandRed),
                _Stat(value: '${c.watch}', label: 'Needs attention', color: OrgColors.warning),
                _Stat(value: '${c.good}', label: 'Going well', color: OrgColors.success),
              ],
            ),
          ],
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

/// A committee directly below, on one line: how many under it reported and
/// whether anything is wrong there. A branch shows its own report.
class _ChildRow extends StatelessWidget {
  const _ChildRow({required this.child, required this.onTap});

  final TreeChild child;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = child.counts;
    final own = child.own;
    const quiet = TextStyle(color: OrgColors.muted, fontSize: 12.5);
    TextStyle loud(Color color) => TextStyle(color: color, fontSize: 12.5, fontWeight: FontWeight.w600);
    final (String alert, Color color) = !child.hasBelow
        ? ('', OrgColors.muted)
        : c.serious > 0
            ? (tr('${c.serious} serious'), OrgColors.brandRed)
            : c.help > 0
                ? (tr('${c.help} asking for help'), OrgColors.brandRed)
                : c.watch > 0
                    ? (tr('${c.watch} need attention'), OrgColors.warning)
                    : ('', OrgColors.muted);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 13, 12, 13),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(child.name,
                      style: const TextStyle(color: OrgColors.text, fontWeight: FontWeight.w600, fontSize: 14.5)),
                  const SizedBox(height: 2),
                  if (child.hasBelow)
                    Text.rich(TextSpan(children: [
                      TextSpan(text: tr('${c.reported} of ${c.units} reported'), style: quiet),
                      if (alert.isNotEmpty) ...[
                        const TextSpan(text: ' · ', style: quiet),
                        TextSpan(text: alert, style: loud(color)),
                      ],
                    ]))
                  else
                    Text(
                      own == null ? tr('No report') : '${tr(own.health.label)} · ${formatDayMonth(own.startsAt)}',
                      style: own == null ? quiet : loud(own.health.color),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (child.hasBelow || own != null)
              const Icon(Icons.chevron_right_rounded, color: OrgColors.brandRed, size: 22),
          ],
        ),
      ),
    );
  }
}

/// One report in a list: which committee, how it is going, and the gist.
class _ReportTile extends StatelessWidget {
  const _ReportTile({required this.report});

  final TreeReport report;

  @override
  Widget build(BuildContext context) {
    final r = report;
    final gist = r.helpNeeded.isNotEmpty ? r.helpNeeded : (r.issues.isNotEmpty ? r.issues : r.workDone);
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
                      if (r.helpNeeded.isNotEmpty)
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
