import 'package:flutter/material.dart' hide Text;

import '../data/org_models.dart';
import '../data/org_repository.dart';
import '../data/org_session.dart';
import '../org_routes.dart';
import '../org_ui.dart';
import '../utils/org_format.dart';
import 'luxe.dart';
import '../../l10n/l10n.dart';

// Shared pieces for State circulars: colours and icons per kind, the due
// date line and the list card. Circulars go one way: the State sends,
// secretaries read. Nothing is tracked about who has opened them.

const Color circularGold = Color(0xFFB7832F);

IconData circularCategoryIcon(CircularCategory c) => switch (c) {
      CircularCategory.directive => Icons.gavel_rounded,
      CircularCategory.campaign => Icons.campaign_rounded,
      CircularCategory.programme => Icons.event_available_rounded,
      CircularCategory.information => Icons.info_rounded,
    };

Color circularCategoryColor(CircularCategory c) => switch (c) {
      CircularCategory.directive => OrgColors.brandRed,
      CircularCategory.campaign => const Color(0xFFD35400),
      CircularCategory.programme => const Color(0xFF2563A8),
      CircularCategory.information => const Color(0xFF6A4C93),
    };

/// Its due date has not passed yet.
bool circularIsOpen(Circular c) => daysFromToday(c.dueBy) >= 0;

/// "Due in 5 days", "Due today", "Was due 3 Dec".
String circularDueText(Circular c) {
  final n = daysFromToday(c.dueBy);
  if (AppLanguage.instance.isMalayalam) {
    if (n > 1) return 'ഇനി $n ദിവസം';
    if (n == 1) return 'നാളെ അവസാന ദിവസം';
    if (n == 0) return 'ഇന്ന് അവസാന ദിവസം';
    return 'അവസാനിച്ചു · ${formatDayMonth(c.dueBy)}';
  }
  if (n > 1) return 'Due in $n days';
  if (n == 1) return 'Due tomorrow';
  if (n == 0) return 'Due today';
  return 'Was due ${formatDayMonth(c.dueBy)}';
}

/// The State office sees how many it went to; so does whoever issued it.
bool circularShowsDelivery(Circular c) {
  final s = OrgSession.instance;
  return OrgRepository.instance.isStateOffice(s.memberId) || c.fromUnitId == s.unitId;
}

class CircularCategoryChip extends StatelessWidget {
  const CircularCategoryChip({super.key, required this.category, this.onDark = false});

  final CircularCategory category;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final color = onDark ? Colors.white : circularCategoryColor(category);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: onDark ? Colors.white.withValues(alpha: 0.16) : color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(circularCategoryIcon(category), size: 13, color: color),
          const SizedBox(width: 4),
          Text(
            AppLanguage.instance.isMalayalam ? tr(category.label) : category.label.toUpperCase(),
            style: TextStyle(color: color, fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 0.6),
          ),
        ],
      ),
    );
  }
}

/// "SAMPLE": made up to show how the app works.
class SamplePill extends StatelessWidget {
  const SamplePill({super.key, this.onDark = false});

  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final color = onDark ? Colors.white : const Color(0xFF6B5E5E);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.6)),
        color: onDark ? Colors.white.withValues(alpha: 0.1) : const Color(0xFFF3EEEE),
      ),
      child: Text(
        'SAMPLE',
        style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 0.8),
      ),
    );
  }
}

class UrgentPill extends StatelessWidget {
  const UrgentPill({super.key, this.onDark = false});

  final bool onDark;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: onDark ? const Color(0xFFFFD27A) : OrgColors.brandRed,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.bolt_rounded, size: 13, color: onDark ? const Color(0xFF5A0A0A) : Colors.white),
          const SizedBox(width: 2),
          Text(
            'URGENT',
            style: TextStyle(
              color: onDark ? const Color(0xFF5A0A0A) : Colors.white,
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.6,
            ),
          ),
        ],
      ),
    );
  }
}

/// "Due in 5 days" with a clock; amber when close, grey once passed.
class DueChip extends StatelessWidget {
  const DueChip({super.key, required this.circular});

  final Circular circular;

  @override
  Widget build(BuildContext context) {
    final n = daysFromToday(circular.dueBy);
    final color = n >= 0 && n <= 2 ? OrgColors.warning : OrgColors.muted;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(n < 0 ? Icons.event_available_rounded : Icons.schedule_rounded, size: 14, color: color),
        const SizedBox(width: 4),
        Text(
          circularDueText(circular),
          style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}

/// A circular in a list: kind, number, title, a line of the text, the due
/// date, and (for the State office) how many committees it was sent to.
class CircularCard extends StatelessWidget {
  const CircularCard({super.key, required this.circular, this.viewingUnitId});

  final Circular circular;
  final String? viewingUnitId;

  @override
  Widget build(BuildContext context) {
    final c = circular;
    final delivery = circularShowsDelivery(c);
    return Material(
      color: Lux.paper,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        splashColor: Colors.transparent,
        highlightColor: OrgColors.brandRed.withValues(alpha: 0.03),
        onTap: () => openCircular(context, c.id, viewingUnitId: viewingUnitId),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Lux.hairline, width: 1.1),
            boxShadow: Lux.softShadow(),
          ),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Colour edge: red for urgent, the kind's colour otherwise.
                Container(
                  width: 5,
                  decoration: BoxDecoration(
                    color: c.isUrgent ? OrgColors.brandRed : circularCategoryColor(c.category).withValues(alpha: 0.7),
                    borderRadius: const BorderRadius.horizontal(left: Radius.circular(20)),
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(13, 13, 14, 13),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            CircularCategoryChip(category: c.category),
                            const SizedBox(width: 8),
                            if (c.refNo.isNotEmpty)
                              Flexible(
                                child: Text(
                                  c.refNo,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Lux.goldDeep,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.4,
                                  ),
                                ),
                              ),
                            const Spacer(),
                            if (c.isSample) ...[
                              const SamplePill(),
                              if (c.isUrgent) const SizedBox(width: 6),
                            ],
                            if (c.isUrgent) const UrgentPill(),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          c.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Lux.serif(size: 15.5, height: 1.4),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          c.body.replaceAll(RegExp(r'\s+'), ' ').trim(),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: OrgColors.muted, fontSize: 13, height: 1.4),
                        ),
                        if (delivery && c.targetIds.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              const Icon(Icons.send_rounded, size: 13, color: OrgColors.success),
                              const SizedBox(width: 5),
                              Text(
                                'Sent to ${formatIndian(c.targetIds.length)} committees',
                                style: const TextStyle(color: OrgColors.text, fontSize: 12, fontWeight: FontWeight.w700),
                              ),
                            ],
                          ),
                        ],
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Icon(Icons.calendar_today_rounded, size: 13, color: OrgColors.muted.withValues(alpha: 0.8)),
                            const SizedBox(width: 4),
                            Text(
                              formatDayMonth(c.issuedAt),
                              style: const TextStyle(color: OrgColors.muted, fontSize: 12),
                            ),
                            if (c.isEdited) ...[
                              const SizedBox(width: 8),
                              Text(
                                'Edited · v${c.version}',
                                style: const TextStyle(color: circularGold, fontSize: 11.5, fontWeight: FontWeight.w700),
                              ),
                            ],
                            const Spacer(),
                            DueChip(circular: c),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
