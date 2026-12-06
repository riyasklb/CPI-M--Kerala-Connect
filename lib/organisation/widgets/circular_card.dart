import 'package:flutter/material.dart' hide Text;

import '../data/org_models.dart';
import '../data/org_repository.dart';
import '../data/org_session.dart';
import '../org_routes.dart';
import '../org_ui.dart';
import '../utils/org_format.dart';
import '../../l10n/l10n.dart';

// Shared pieces for State circulars: colours and icons per kind, the due
// date line, the seen pill, the delivery bar and the list card. Circulars
// go one way: the State sends, secretaries read. Opening one marks it seen.

const Color circularGold = Color(0xFFB7832F);
const Color _seenColor = Color(0xFF1E8E4E);
const Color _unseenColor = Color(0xFFE7C9C9);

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
  if (n > 1) return 'Due in $n days';
  if (n == 1) return 'Due tomorrow';
  if (n == 0) return 'Due today';
  return 'Was due ${formatDayMonth(c.dueBy)}';
}

/// Which of the viewer's committees this circular is for, when they are its
/// secretary (opening it marks it seen for that committee).
String? circularMyUnit(Circular c) {
  final s = OrgSession.instance;
  return s.isSecretary && c.targetIds.contains(s.unitId) ? s.unitId : null;
}

/// The State office looks at delivery; so does whoever issued it.
bool circularShowsDelivery(Circular c) {
  final s = OrgSession.instance;
  return OrgRepository.instance.isStateOffice(s.memberId) || c.fromUnitId == s.unitId;
}

/// Whether the secretary of [unitId] has opened it.
bool circularSeenBy(Circular c, String unitId) {
  final r = c.responseOf(unitId);
  return r.isRead || r.status != ResponseStatus.pending;
}

/// Counts for the delivery bar.
({int seen, int unseen, int total}) circularTally(Circular c, {Iterable<String>? units}) {
  var seen = 0, unseen = 0;
  for (final u in units ?? c.targetIds) {
    circularSeenBy(c, u) ? seen++ : unseen++;
  }
  return (seen: seen, unseen: unseen, total: seen + unseen);
}

/// Green for committees whose secretary has opened it, pale for the rest.
class DeliveryBar extends StatelessWidget {
  const DeliveryBar({super.key, required this.circular, this.units, this.height = 8});

  final Circular circular;
  final Iterable<String>? units;
  final double height;

  @override
  Widget build(BuildContext context) {
    final t = circularTally(circular, units: units);
    if (t.total == 0) return SizedBox(height: height);
    Widget part(int n, Color color) =>
        n == 0 ? const SizedBox.shrink() : Expanded(flex: n, child: Container(color: color));
    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: SizedBox(
        height: height,
        child: Row(
          children: [
            part(t.seen, _seenColor),
            part(t.unseen, _unseenColor),
          ],
        ),
      ),
    );
  }
}

/// Colour key for the delivery bar.
const List<(String, Color)> deliveryLegend = [
  ('Seen', _seenColor),
  ('Not seen yet', _unseenColor),
];

/// Whether a committee's secretary has opened it: Seen or Not seen yet.
class SeenPill extends StatelessWidget {
  const SeenPill({super.key, required this.seen});

  final bool seen;

  @override
  Widget build(BuildContext context) {
    final (label, color, icon) = seen
        ? ('Seen', _seenColor, Icons.done_all_rounded)
        : ('Not seen yet', OrgColors.muted, Icons.mark_email_unread_outlined);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 4),
          Text(label, style: TextStyle(color: color, fontSize: 11.5, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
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
            category.label.toUpperCase(),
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
/// date, and (for the State office) how many secretaries have seen it.
class CircularCard extends StatelessWidget {
  const CircularCard({super.key, required this.circular, this.viewingUnitId});

  final Circular circular;
  final String? viewingUnitId;

  @override
  Widget build(BuildContext context) {
    final c = circular;
    final mine = circularMyUnit(c) ?? (c.targetIds.contains(viewingUnitId) ? viewingUnitId : null);
    final unread = mine != null && circularMyUnit(c) != null && !circularSeenBy(c, mine);
    final delivery = circularShowsDelivery(c);
    final t = circularTally(c);
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        splashColor: Colors.transparent,
        highlightColor: OrgColors.brandRed.withValues(alpha: 0.03),
        onTap: () => openCircular(context, c.id, viewingUnitId: viewingUnitId),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: unread ? OrgColors.brandRed.withValues(alpha: 0.45) : OrgColors.line.withValues(alpha: 0.8),
              width: unread ? 1.4 : 1,
            ),
            boxShadow: [
              BoxShadow(color: OrgColors.deepRed.withValues(alpha: 0.05), blurRadius: 14, offset: const Offset(0, 6)),
            ],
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
                                    color: OrgColors.muted,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.3,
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
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (unread)
                              Container(
                                width: 8,
                                height: 8,
                                margin: const EdgeInsets.only(top: 7, right: 7),
                                decoration: const BoxDecoration(shape: BoxShape.circle, color: OrgColors.brandRed),
                              ),
                            Expanded(
                              child: Text(
                                c.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: OrgColors.text,
                                  fontSize: 15.5,
                                  fontWeight: unread ? FontWeight.w800 : FontWeight.w700,
                                  height: 1.3,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          c.body.replaceAll('\n', ' '),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: OrgColors.muted, fontSize: 13, height: 1.4),
                        ),
                        if (delivery && c.targetIds.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          DeliveryBar(circular: c),
                          const SizedBox(height: 6),
                          Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: tr('${formatIndian(t.seen)} seen'),
                                  style: const TextStyle(color: OrgColors.text, fontWeight: FontWeight.w800),
                                ),
                                TextSpan(text: ' · ${tr('delivered to ${formatIndian(t.total)}')}'),
                              ],
                            ),
                            style: const TextStyle(color: OrgColors.muted, fontSize: 12),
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
