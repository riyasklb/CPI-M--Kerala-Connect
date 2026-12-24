import 'package:flutter/material.dart' hide Text;

import '../../home/party_style.dart' show Pal;
import '../../l10n/l10n.dart';
import '../data/org_api.dart';
import '../data/org_models.dart';
import '../data/org_repository.dart';
import '../org_routes.dart';
import '../org_ui.dart';
import '../utils/org_format.dart';
import 'member_sheet.dart' show ContactMethod, contactMember, showMemberSheet;
import 'report_kit.dart';

// The pieces of the Reports tab: how many committees reported and how it is
// going with them, the ones asking for help, and one committee's own report
// with its secretary a tap away.

const Color _silent = Color(0xFFD9CCC2);

/// Green, amber, red and grey, by the number of committees. Opens from the
/// left when it first shows.
class HealthBar extends StatelessWidget {
  const HealthBar({super.key, required this.counts, this.height = 12});

  final HealthCounts counts;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = counts;
    final parts = [
      (c.serious, OrgColors.brandRed),
      (c.watch, OrgColors.warning),
      (c.good, OrgColors.success),
      (c.units - c.reported, _silent),
    ].where((p) => p.$1 > 0).toList();
    final bar = SizedBox(
      height: height,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, (n, color)) in parts.indexed) ...[
            if (i > 0) const SizedBox(width: 2),
            Expanded(flex: n, child: ColoredBox(color: color)),
          ],
        ],
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(height / 2),
      child: MediaQuery.disableAnimationsOf(context)
          ? bar
          : TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(milliseconds: 650),
              curve: Curves.easeOutCubic,
              builder: (_, t, child) => ClipRect(clipper: _Reveal(t), child: child),
              child: bar,
            ),
    );
  }
}

class _Reveal extends CustomClipper<Rect> {
  const _Reveal(this.t);

  final double t;

  @override
  Rect getClip(Size size) => Rect.fromLTWH(0, 0, size.width * t, size.height);

  @override
  bool shouldReclip(_Reveal old) => old.t != t;
}

/// "45 of 79 committees reported", and how it is going with them.
class ReportedCard extends StatelessWidget {
  const ReportedCard({super.key, required this.counts});

  final HealthCounts counts;

  @override
  Widget build(BuildContext context) {
    final c = counts;
    Widget part(int n, String label, Color color, {Color? number}) => Expanded(
          child: Column(
            children: [
              Text('$n', style: Pal.number(size: 20).copyWith(color: number ?? color)),
              const SizedBox(height: 3),
              Container(width: 18, height: 3.5, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2))),
              const SizedBox(height: 5),
              Text(label,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  style: const TextStyle(color: OrgColors.muted, fontSize: 11.5, height: 1.2)),
            ],
          ),
        );
    return OrgCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text('${c.reported}', style: Pal.number(size: 32)),
              const SizedBox(width: 8),
              Expanded(
                child: Text('of ${c.units} committees reported',
                    style: const TextStyle(color: OrgColors.text, fontSize: 14)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          HealthBar(counts: c, height: 14),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              part(c.serious, 'Serious', OrgColors.brandRed),
              part(c.watch, 'Needs attention', OrgColors.warning),
              part(c.good, 'Going well', OrgColors.success),
              part(c.units - c.reported, 'No report', _silent, number: OrgColors.muted),
            ],
          ),
        ],
      ),
    );
  }
}

class AlertCount extends StatelessWidget {
  const AlertCount(this.n, {super.key});

  final int n;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: BoxDecoration(color: OrgColors.brandRed, borderRadius: BorderRadius.circular(12)),
        child: Text('$n', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 12.5)),
      );
}

class NobodyAsking extends StatelessWidget {
  const NobodyAsking({super.key});

  @override
  Widget build(BuildContext context) => const OrgCard(
        child: Row(
          children: [
            Icon(Icons.check_circle_rounded, color: OrgColors.success, size: 22),
            SizedBox(width: 12),
            Expanded(
              child: Text('Nobody is asking you for help.', style: TextStyle(color: OrgColors.text, fontSize: 14)),
            ),
          ],
        ),
      );
}

/// A committee directly below: how many under it reported, the worst thing
/// there, and the same colours as the card on top. Tap to go into it.
class ReportedRow extends StatelessWidget {
  const ReportedRow({super.key, required this.child, required this.name, required this.onTap});

  final TreeChild child;
  final String name;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = child.counts;
    final own = child.own;
    const quiet = TextStyle(color: OrgColors.muted, fontSize: 12.5);
    TextStyle loud(Color color) => TextStyle(color: color, fontSize: 12.5, fontWeight: FontWeight.w600);
    final (String alert, Color color) = c.serious > 0
        ? (tr('${c.serious} serious'), OrgColors.brandRed)
        : c.help > 0
            ? (tr('${c.help} asking for help'), OrgColors.brandRed)
            : c.watch > 0
                ? (tr('${c.watch} need attention'), OrgColors.warning)
                : ('', OrgColors.muted);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Colors.white,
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
                      Text(name,
                          style: const TextStyle(color: OrgColors.text, fontSize: 14.5, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 2),
                      if (child.hasBelow) ...[
                        Text.rich(TextSpan(children: [
                          TextSpan(text: tr('${c.reported} of ${c.units} reported'), style: quiet),
                          if (alert.isNotEmpty) ...[
                            const TextSpan(text: ' · ', style: quiet),
                            TextSpan(text: alert, style: loud(color)),
                          ],
                        ])),
                        const SizedBox(height: 8),
                        HealthBar(counts: c, height: 6),
                      ] else
                        Text(
                          own == null ? tr('No report') : '${tr(own.health.label)} · ${formatDayMonth(own.startsAt)}',
                          style: own == null ? quiet : loud(own.health.color),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                const Icon(Icons.chevron_right_rounded, color: OrgColors.muted, size: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One report in a list: which committee, how it is going, and the gist.
class ReportTile extends StatelessWidget {
  const ReportTile({super.key, required this.report});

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

/// On top of a committee's page: its secretary, a tap from a call, and what
/// they last wrote.
class SecretaryReportCard extends StatelessWidget {
  const SecretaryReportCard({super.key, required this.unit, required this.report});

  final OrgUnit unit;
  final TreeReport? report;

  @override
  Widget build(BuildContext context) {
    final r = report;
    final secretary = OrgRepository.instance.secretaryOf(unit.id);
    Widget link(String label, VoidCallback onTap) => TextButton(
          onPressed: onTap,
          style: TextButton.styleFrom(
            foregroundColor: OrgColors.brandRed,
            padding: const EdgeInsets.symmetric(horizontal: 4),
          ),
          child: Text(label, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
        );
    return OrgCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (secretary != null) ...[
            InkWell(
              onTap: () => showMemberSheet(context, secretary.id),
              child: Row(
                children: [
                  InitialsAvatar(member: secretary, size: 42),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(secretary.name,
                            style: const TextStyle(color: OrgColors.text, fontSize: 14.5, fontWeight: FontWeight.w600)),
                        Text(CommitteeRole.secretary.labelAt(unit.level),
                            style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: tr('Call ${secretary.name}'),
                    onPressed: () => contactMember(context, secretary, ContactMethod.call),
                    icon: const Icon(Icons.call_rounded, color: OrgColors.success, size: 22),
                  ),
                  IconButton(
                    tooltip: tr('WhatsApp ${secretary.name}'),
                    onPressed: () => contactMember(context, secretary, ContactMethod.whatsapp),
                    icon: const Icon(Icons.chat_rounded, color: Color(0xFF1FA855), size: 21),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            const Divider(height: 1, thickness: 0.6, color: OrgColors.line),
            const SizedBox(height: 12),
          ],
          if (r == null)
            const Padding(
              padding: EdgeInsets.only(bottom: 4),
              child: Text('No report from this committee in this period.',
                  style: TextStyle(color: OrgColors.muted, fontSize: 13.5)),
            )
          else ...[
            Row(
              children: [
                HealthPill(r.health),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(formatDayMonth(r.startsAt), style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
                ),
              ],
            ),
            ReportSection(icon: Icons.priority_high_rounded, title: tr('Help needed'), text: r.helpNeeded, highlight: true),
            ReportSection(icon: Icons.report_problem_outlined, title: tr('Issues in the area'), text: r.issues),
            ReportSection(icon: Icons.task_alt_rounded, title: tr('Work done'), text: r.workDone),
          ],
          const SizedBox(height: 6),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            children: [
              if (r != null) link('Read the full report', () => showReportSheet(context, r.meetingId)),
              link('Open committee page', () => openCommittee(context, unit.id)),
            ],
          ),
        ],
      ),
    );
  }
}
