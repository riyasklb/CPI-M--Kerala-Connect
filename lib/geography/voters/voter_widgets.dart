import 'package:flutter/material.dart' hide Text;

import '../../l10n/l10n.dart';
import '../../organisation/org_ui.dart';
import 'voter_data.dart';

// Small pieces shared by the voter list, family and update screens.

/// "Today", "Yesterday" or "7/12".
/// 1,23,456 (Indian grouping).
String voterNum(int n) {
  if (n < 0) return '-${voterNum(-n)}';
  final s = n.toString();
  if (s.length <= 3) return s;
  final last3 = s.substring(s.length - 3);
  var rest = s.substring(0, s.length - 3);
  final parts = <String>[];
  while (rest.length > 2) {
    parts.insert(0, rest.substring(rest.length - 2));
    rest = rest.substring(0, rest.length - 2);
  }
  if (rest.isNotEmpty) parts.insert(0, rest);
  return '${parts.join(',')},$last3';
}

/// Short form for tight spaces: 9,876 · 43.7K · 4.37 L · 1.2 Cr, in
/// Malayalam 43,712 · 4.37 ലക്ഷം · 1.2 കോടി.
String voterCompact(int n) {
  String trim(double v, int digits) {
    var s = v.toStringAsFixed(digits);
    if (s.contains('.')) s = s.replaceFirst(RegExp(r'\.?0+$'), '');
    return s;
  }

  if (n < 10000) return voterNum(n);
  final ml = AppLanguage.instance.isMalayalam;
  if (n < 100000) return ml ? voterNum(n) : '${trim(n / 1000, 1)}K';
  if (n < 10000000) return '${trim(n / 100000, 2)} ${ml ? 'ലക്ഷം' : 'L'}';
  return '${trim(n / 10000000, 2)} ${ml ? 'കോടി' : 'Cr'}';
}

/// Whole-number percent of [part] in [whole], or 0.
int voterPct(int part, int whole) => whole == 0 ? 0 : (part * 100 / whole).round();

String voterDay(DateTime t) {
  final now = DateTime.now();
  final d = DateTime(t.year, t.month, t.day);
  final today = DateTime(now.year, now.month, now.day);
  final days = today.difference(d).inDays;
  if (days == 0) return 'Today';
  if (days == 1) return 'Yesterday';
  return '${t.day}/${t.month}/${t.year % 100}';
}

/// "12:03 PM"
String voterClock(DateTime t) {
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  return '$h:${t.minute.toString().padLeft(2, '0')} ${t.hour < 12 ? 'AM' : 'PM'}';
}

/// Coloured dot and label for a political leaning.
class LeaningPill extends StatelessWidget {
  const LeaningPill(this.leaning, {super.key});

  final VoterLeaning leaning;

  @override
  Widget build(BuildContext context) {
    final c = leaning.color;
    return Container(
      padding: const EdgeInsets.fromLTRB(6, 3, 8, 3),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 8, height: 8, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
          const SizedBox(width: 5),
          Text(leaning.label, style: TextStyle(color: c, fontSize: 11, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

/// Small pill with an icon, for status and needs.
class IconPill extends StatelessWidget {
  const IconPill({super.key, required this.icon, required this.text, required this.color});

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(6, 3, 8, 3),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Text(text, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

/// Whether our side has updated this voter: the first thing a worker checks.
class UpdateMark extends StatelessWidget {
  const UpdateMark({super.key, required this.voter});

  final Voter voter;

  @override
  Widget build(BuildContext context) {
    final at = voter.updatedAt;
    if (at == null) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: OrgColors.line, width: 1.2),
        ),
        child: const Text('Not visited', style: TextStyle(color: OrgColors.muted, fontSize: 10.5, fontWeight: FontWeight.w600)),
      );
    }
    return Container(
      padding: const EdgeInsets.fromLTRB(5, 3, 8, 3),
      decoration: BoxDecoration(
        color: OrgColors.success.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.check_circle_rounded, size: 13, color: OrgColors.success),
          const SizedBox(width: 4),
          Text(voterDay(at), style: const TextStyle(color: OrgColors.success, fontSize: 10.5, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

/// One voter in a list. The left edge shows the leaning colour.
class VoterTile extends StatelessWidget {
  const VoterTile({
    super.key,
    required this.voter,
    required this.onTap,
    this.showBooth = false,
    this.showEnglish = false,
  });

  final Voter voter;
  final VoidCallback onTap;
  final bool showBooth;

  /// Show the name in English letters too (when searching in English).
  final bool showEnglish;

  @override
  Widget build(BuildContext context) {
    final v = voter;
    final gone = v.status?.gone ?? false;
    final nameStyle = TextStyle(
      color: gone ? OrgColors.muted : OrgColors.text,
      fontSize: 15,
      fontWeight: FontWeight.w600,
      decoration: gone ? TextDecoration.lineThrough : null,
    );
    final badges = <Widget>[
      if (v.leaning != null) LeaningPill(v.leaning!),
      if (v.status != null)
        IconPill(
          icon: v.status!.icon,
          text: [
            v.status!.label,
            if (v.life.statusPlace.isNotEmpty) v.life.statusPlace,
            if (v.life.votePlan != null) v.life.votePlan!.label,
          ].join(' · '),
          color: OrgColors.warning,
        ),
      if (v.isOverseas && v.status == null)
        const IconPill(icon: Icons.public_rounded, text: 'Overseas list', color: OrgColors.info),
      for (final n in v.needs) _NeedIcon(n),
      if (v.phone != null) const _NeedIconRaw(icon: Icons.call_rounded, color: OrgColors.success),
    ];
    return OrgCard(
      padding: EdgeInsets.zero,
      onTap: onTap,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 4, color: v.leaning?.color ?? Colors.transparent),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 10, 12, 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 40,
                      child: Column(
                        children: [
                          Text('${v.serial}',
                              style: TextStyle(
                                  color: gone ? OrgColors.muted : OrgColors.brandRed,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600)),
                          if (showBooth)
                            Text('B ${v.partNumber}', style: const TextStyle(color: OrgColors.muted, fontSize: 10.5)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(v.name, style: nameStyle),
                          if (showEnglish && v.nameEn != null)
                            Text(v.nameEn!,
                                style: const TextStyle(
                                    color: OrgColors.info, fontSize: 12.5, fontWeight: FontWeight.w600)),
                          if (v.relationName != null)
                            Text('${tr(v.relationLabel)}: ${v.relationName}',
                                style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
                          if (v.house != null)
                            Text(v.house!,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
                          if (badges.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Wrap(spacing: 5, runSpacing: 5, crossAxisAlignment: WrapCrossAlignment.center, children: badges),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text('${v.age ?? '–'} ${v.genderShort}',
                            style: const TextStyle(color: OrgColors.text, fontSize: 13, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 6),
                        UpdateMark(voter: v),
                      ],
                    ),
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

class _NeedIcon extends StatelessWidget {
  const _NeedIcon(this.need);

  final VoterNeed need;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tr(need.label),
        child: _NeedIconRaw(icon: need.icon, color: need == VoterNeed.followUp ? OrgColors.brandRed : OrgColors.info),
      );
}

class _NeedIconRaw extends StatelessWidget {
  const _NeedIconRaw({required this.icon, required this.color});

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        width: 22,
        height: 22,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: color.withValues(alpha: 0.10), shape: BoxShape.circle),
        child: Icon(icon, size: 13, color: color),
      );
}

/// Stacked bar of leanings with a tappable legend.
class LeaningBar extends StatelessWidget {
  const LeaningBar({super.key, required this.counts, this.onTap, this.selected});

  final Map<VoterLeaning, int> counts;
  final ValueChanged<VoterLeaning>? onTap;
  final VoterLeaning? selected;

  @override
  Widget build(BuildContext context) {
    final total = counts.values.fold(0, (a, b) => a + b);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (total > 0)
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: SizedBox(
              height: 10,
              child: Row(
                children: [
                  for (final l in VoterLeaning.values)
                    if ((counts[l] ?? 0) > 0) Expanded(flex: counts[l]!, child: Container(color: l.color)),
                ],
              ),
            ),
          ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final l in VoterLeaning.values)
              InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: onTap == null ? null : () => onTap!(l),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(6, 4, 9, 4),
                  decoration: BoxDecoration(
                    color: selected == l ? l.color.withValues(alpha: 0.14) : null,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: selected == l ? l.color : OrgColors.line),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(width: 8, height: 8, decoration: BoxDecoration(color: l.color, shape: BoxShape.circle)),
                      const SizedBox(width: 5),
                      Text(l.label, style: const TextStyle(color: OrgColors.text, fontSize: 11.5)),
                      const SizedBox(width: 5),
                      Text(voterNum(counts[l] ?? 0),
                          style: TextStyle(color: l.color, fontSize: 12, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// Rounded progress line with "x of y" text.
class UpdateProgress extends StatelessWidget {
  const UpdateProgress({super.key, required this.done, required this.total, this.compact = false});

  final int done;
  final int total;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final value = total == 0 ? 0.0 : done / total;
    final pct = (value * 100).round();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text('${voterNum(done)} of ${voterNum(total)} visited',
                  style: TextStyle(
                      color: OrgColors.text, fontSize: compact ? 12.5 : 14, fontWeight: FontWeight.w700)),
            ),
            Text('$pct%',
                style: TextStyle(
                    color: value >= 1 ? OrgColors.success : OrgColors.muted,
                    fontSize: compact ? 12 : 13,
                    fontWeight: FontWeight.w700)),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: value,
            minHeight: compact ? 6 : 8,
            backgroundColor: OrgColors.line,
            color: OrgColors.success,
          ),
        ),
      ],
    );
  }
}

/// A tappable chip used for quick filters and choices.
class SoftChip extends StatelessWidget {
  const SoftChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.color = OrgColors.brandRed,
    this.dot,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;
  final Color color;

  /// Coloured dot before the label (leanings).
  final Color? dot;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? color : OrgColors.cardTop,
      shape: StadiumBorder(side: BorderSide(color: selected ? color : OrgColors.line, width: 1.2)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (selected) ...[
                const Icon(Icons.check_rounded, size: 15, color: Colors.white),
                const SizedBox(width: 4),
              ] else if (dot != null) ...[
                Container(width: 9, height: 9, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
                const SizedBox(width: 6),
              ] else if (icon != null) ...[
                Icon(icon, size: 15, color: OrgColors.muted),
                const SizedBox(width: 5),
              ],
              Text(label,
                  style: TextStyle(
                    color: selected ? Colors.white : OrgColors.text,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  )),
            ],
          ),
        ),
      ),
    );
  }
}

/// Section heading inside a card or sheet.
class SmallHeading extends StatelessWidget {
  const SmallHeading(this.text, {super.key, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(text, style: const TextStyle(color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w600)),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}
