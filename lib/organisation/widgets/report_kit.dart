import 'package:flutter/material.dart' hide Text;

import '../../l10n/l10n.dart';
import '../data/org_api.dart';
import '../data/org_repository.dart';
import '../org_routes.dart';
import '../org_ui.dart';
import '../utils/org_format.dart';
import 'luxe.dart';

// Shared pieces for secretaries' reports: health colours, the health bar,
// area chips, and the sheet that shows one report.

extension ReportHealthLook on ReportHealth {
  Color get color => switch (this) {
        ReportHealth.good => OrgColors.success,
        ReportHealth.watch => OrgColors.warning,
        ReportHealth.serious => OrgColors.brandRed,
      };

  Color get soft => switch (this) {
        ReportHealth.good => const Color(0xFFE4F3EA),
        ReportHealth.watch => const Color(0xFFFBEFD9),
        ReportHealth.serious => const Color(0xFFF9E0DE),
      };

  IconData get icon => switch (this) {
        ReportHealth.good => Icons.check_circle_rounded,
        ReportHealth.watch => Icons.error_rounded,
        ReportHealth.serious => Icons.warning_rounded,
      };
}

extension ReportAreaLook on ReportArea {
  IconData get icon => switch (this) {
        ReportArea.organisation => Icons.account_tree_rounded,
        ReportArea.members => Icons.groups_rounded,
        ReportArea.public => Icons.campaign_rounded,
        ReportArea.elections => Icons.how_to_vote_rounded,
        ReportArea.massOrgs => Icons.diversity_3_rounded,
        ReportArea.funds => Icons.savings_rounded,
        ReportArea.discipline => Icons.gavel_rounded,
        ReportArea.other => Icons.more_horiz_rounded,
      };
}

const Color _silentColor = Color(0xFFD9CCC2);

/// "Going well" with a coloured dot, as a small pill.
class HealthPill extends StatelessWidget {
  const HealthPill(this.health, {super.key, this.dense = false});

  final ReportHealth health;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: dense ? 8 : 10, vertical: dense ? 3 : 5),
      decoration: BoxDecoration(color: health.soft, borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(health.icon, size: dense ? 13 : 15, color: health.color),
          const SizedBox(width: 5),
          Text(health.label,
              style: TextStyle(color: health.color, fontSize: dense ? 11 : 12, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

class HealthDot extends StatelessWidget {
  const HealthDot(this.health, {super.key, this.size = 12});

  final ReportHealth? health;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: health?.color ?? Colors.transparent,
        shape: BoxShape.circle,
        border: health == null ? Border.all(color: _silentColor, width: 2) : null,
      ),
    );
  }
}

/// One bar split into going well / needs attention / serious / no report.
class HealthBar extends StatelessWidget {
  const HealthBar(this.counts, {super.key, this.height = 10});

  final HealthCounts counts;
  final double height;

  @override
  Widget build(BuildContext context) {
    final parts = [
      (counts.good, OrgColors.success),
      (counts.watch, OrgColors.warning),
      (counts.serious, OrgColors.brandRed),
      (counts.silent, _silentColor),
    ].where((p) => p.$1 > 0).toList();
    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: parts.isEmpty
            ? const ColoredBox(color: _silentColor)
            : Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < parts.length; i++) ...[
                    if (i > 0) const SizedBox(width: 2),
                    Expanded(flex: parts[i].$1, child: ColoredBox(color: parts[i].$2)),
                  ],
                ],
              ),
      ),
    );
  }
}

/// The legend under a [HealthBar], with counts.
class HealthLegend extends StatelessWidget {
  const HealthLegend(this.counts, {super.key});

  final HealthCounts counts;

  @override
  Widget build(BuildContext context) {
    Widget item(Color c, int n, String label, {bool hollow = false}) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: hollow ? Colors.transparent : c,
                shape: BoxShape.circle,
                border: hollow ? Border.all(color: c, width: 2) : null,
              ),
            ),
            const SizedBox(width: 5),
            Text('$n ', style: const TextStyle(color: OrgColors.text, fontWeight: FontWeight.w600, fontSize: 12.5)),
            Text(label, style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
          ],
        );
    return Wrap(
      spacing: 14,
      runSpacing: 6,
      children: [
        item(OrgColors.success, counts.good, tr('Going well')),
        item(OrgColors.warning, counts.watch, tr('Needs attention')),
        item(OrgColors.brandRed, counts.serious, tr('Serious')),
        item(_silentColor, counts.silent, tr('No report'), hollow: true),
      ],
    );
  }
}

class AreaChip extends StatelessWidget {
  const AreaChip(this.area, {super.key, this.count});

  final ReportArea area;
  final int? count;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: OrgColors.line),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(area.icon, size: 14, color: OrgColors.muted),
          const SizedBox(width: 6),
          Text(area.label, style: const TextStyle(color: OrgColors.text, fontSize: 12.5, fontWeight: FontWeight.w600)),
          if (count != null) ...[
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(color: OrgColors.brandRed, borderRadius: BorderRadius.circular(10)),
              child: Text('$count',
                  style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
            ),
          ],
        ],
      ),
    );
  }
}

/// A labelled block of report text; help needed is highlighted.
class ReportSection extends StatelessWidget {
  const ReportSection({super.key, required this.icon, required this.title, required this.text, this.highlight = false});

  final IconData icon;
  final String title;
  final String text;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    if (text.trim().isEmpty) return const SizedBox.shrink();
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 16, color: highlight ? OrgColors.brandRed : OrgColors.muted),
            const SizedBox(width: 6),
            Text(title,
                style: TextStyle(
                  color: highlight ? OrgColors.brandRed : OrgColors.muted,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.2,
                )),
          ],
        ),
        const SizedBox(height: 5),
        Text(text, style: const TextStyle(color: OrgColors.text, fontSize: 14, height: 1.45)),
      ],
    );
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: highlight
          ? Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFDF1EF),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFF3CFCB)),
              ),
              child: body,
            )
          : body,
    );
  }
}

/// The body of a report: health, areas and the four sections.
class OverviewBody extends StatelessWidget {
  const OverviewBody(this.o, {super.key});

  final MeetingOverview o;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            HealthPill(o.health),
            for (final a in o.areas) AreaChip(a),
          ],
        ),
        ReportSection(icon: Icons.priority_high_rounded, title: tr('Help needed from above'), text: o.helpNeeded, highlight: true),
        ReportSection(icon: Icons.task_alt_rounded, title: tr('Work done'), text: o.workDone),
        ReportSection(icon: Icons.report_problem_outlined, title: tr('Issues in the area'), text: o.issues),
        ReportSection(icon: Icons.public_rounded, title: tr('Political situation'), text: o.political),
        const SizedBox(height: 12),
        Text(
          [
            if (o.writtenBy != null) tr('Written by ${o.writtenBy}'),
            formatDayMonth(o.updatedAt),
          ].join(' · '),
          style: const TextStyle(color: OrgColors.muted, fontSize: 12),
        ),
      ],
    );
  }
}

/// Opens one report in a sheet, with the meeting's numbers and a way to
/// the full meeting.
Future<void> showReportSheet(BuildContext context, String meetingId) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: OrgColors.background,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
    builder: (_) => _ReportSheet(meetingId: meetingId),
  );
}

class _ReportSheet extends StatefulWidget {
  const _ReportSheet({required this.meetingId});

  final String meetingId;

  @override
  State<_ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends State<_ReportSheet> {
  late Future<MeetingOverview?> _future = OrgApi.meetingOverview(widget.meetingId);

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.78,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      builder: (context, scroll) => FutureBuilder<MeetingOverview?>(
        future: _future,
        builder: (context, snap) {
          final o = snap.data;
          return ListView(
            controller: scroll,
            padding: EdgeInsets.fromLTRB(20, 10, 20, 24 + MediaQuery.paddingOf(context).bottom),
            children: [
              const SheetHandle(),
              const SizedBox(height: 8),
              if (snap.connectionState != ConnectionState.done)
                const SkeletonList(count: 2)
              else if (snap.hasError)
                Column(
                  children: [
                    const SizedBox(height: 20),
                    Text('${snap.error}', textAlign: TextAlign.center, style: const TextStyle(color: OrgColors.muted)),
                    TextButton(
                      onPressed: () => setState(() => _future = OrgApi.meetingOverview(widget.meetingId)),
                      child: const Text('Try again'),
                    ),
                  ],
                )
              else if (o == null)
                const EmptyHint(icon: Icons.description_outlined, message: 'No report for this meeting.')
              else ...[
                Text(o.unitName.toUpperCase(),
                    style: const TextStyle(
                        color: Color(0xFFB07A2A), fontSize: 11.5, fontWeight: FontWeight.w600, letterSpacing: 1.2)),
                const SizedBox(height: 4),
                Text(o.title, style: Lux.serif(size: 24, weight: FontWeight.w600)),
                const SizedBox(height: 6),
                Text(
                  [
                    formatDate(o.startsAt),
                    if (o.attendancePct != null) '${o.present}/${o.invited} ${tr('present')} (${o.attendancePct}%)',
                    '${o.decisions} ${tr(o.decisions == 1 ? 'decision' : 'decisions')}',
                  ].join(' · '),
                  style: const TextStyle(color: OrgColors.muted, fontSize: 13),
                ),
                const SizedBox(height: 16),
                OrgCard(child: OverviewBody(o)),
                if (OrgRepository.instance.hasMeeting(o.meetingId)) ...[
                  const SizedBox(height: 14),
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.of(context).pop();
                      openMeeting(context, o.meetingId);
                    },
                    style: orgOutlinedButton,
                    icon: const Icon(Icons.event_note_rounded),
                    label: const Text('Open the meeting'),
                  ),
                ],
              ],
            ],
          );
        },
      ),
    );
  }
}

/// Keeps each meeting's report once loaded, so the meeting page and its
/// steps can show it without asking again.
class OverviewStore extends ChangeNotifier {
  OverviewStore._();

  static final OverviewStore instance = OverviewStore._();

  final Map<String, MeetingOverview?> _byMeeting = {};
  final Set<String> _loading = {};

  bool has(String meetingId) => _byMeeting.containsKey(meetingId);
  MeetingOverview? of(String meetingId) => _byMeeting[meetingId];

  Future<void> load(String meetingId, {bool force = false}) async {
    if ((!force && has(meetingId)) || _loading.contains(meetingId)) return;
    _loading.add(meetingId);
    try {
      _byMeeting[meetingId] = await OrgApi.meetingOverview(meetingId);
    } on OrgApiError {
      // Leave it unloaded; the page offers to try again.
    } finally {
      _loading.remove(meetingId);
      notifyListeners();
    }
  }
}
