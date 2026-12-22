import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;

import '../../home/party_style.dart';
import '../../l10n/l10n.dart';
import '../../organisation/org_ui.dart';
import 'voter_data.dart';
import 'voter_widgets.dart';

// The Voters pages in the app's own look (party_style.dart): the same white
// page, light header, search pill, one strong red card and tiles as Party,
// Study and Media.

/// The white search pill, as on Study.
class VotersSearch extends StatelessWidget {
  const VotersSearch({super.key, required this.hint, required this.onTap});

  final String hint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(26), boxShadow: Pal.soft),
        child: Material(
          color: Pal.paper,
          shape: const StadiumBorder(side: BorderSide(color: Pal.edge)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              child: Row(
                children: [
                  const Icon(Icons.search_rounded, color: Pal.inkSoft, size: 21),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(hint,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Pal.muted, fontSize: 14)),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}

/// The one strong card: whose voters these are, three numbers, how many are
/// visited, and at most one button.
class VotersHero extends StatelessWidget {
  const VotersHero({
    super.key,
    required this.eyebrow,
    required this.name,
    required this.stats,
    required this.visited,
    required this.total,
    this.compact = false,
    this.progress,
    this.button,
    this.onButton,
  });

  final String eyebrow;
  final String name;

  /// Value and label, at most three.
  final List<(String, String)> stats;
  final int visited;
  final int total;

  /// What the bar counts, when it is not house visits ("… have a branch").
  final String? progress;

  /// 2.7 Cr instead of 2,70,00,000, for the State.
  final bool compact;
  final String? button;
  final VoidCallback? onButton;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(24);
    String n(int v) => compact ? voterCompact(v) : voterNum(v);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [BoxShadow(color: Pal.redDeep.withValues(alpha: 0.32), blurRadius: 28, offset: const Offset(0, 12))],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: DecoratedBox(
          decoration: const BoxDecoration(gradient: Pal.hero),
          child: Stack(
            children: [
              // The rally with flags, in dark red, as on the Party card.
              Positioned(
                right: -8,
                top: 6,
                width: 170,
                child: IgnorePointer(
                  child: ShaderMask(
                    blendMode: BlendMode.dstIn,
                    shaderCallback: (b) => const LinearGradient(
                      colors: [Color(0x00000000), Color(0xBB000000)],
                      stops: [0.0, 0.5],
                    ).createShader(b),
                    child: Image.asset(
                      'assets/images/home/rally_sketch.webp',
                      color: const Color(0xFF7E0A10),
                      colorBlendMode: BlendMode.multiply,
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    m.Text(tr(eyebrow).toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Pal.eyebrow(color: Pal.goldLight, size: 11)),
                    const SizedBox(height: 6),
                    Text(name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Pal.serif(size: 24, color: Colors.white, weight: FontWeight.w600, height: 1.15)),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        for (final (value, label) in stats)
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: m.Text(value,
                                      style: const TextStyle(
                                          color: Colors.white, fontSize: 22, fontWeight: FontWeight.w700, height: 1.15)),
                                ),
                                Text(label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 12)),
                              ],
                            ),
                          ),
                      ],
                    ),
                    if (total > 0) ...[
                      const SizedBox(height: 16),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: visited / total,
                          minHeight: 6,
                          backgroundColor: Colors.white.withValues(alpha: 0.2),
                          color: Pal.goldLight,
                        ),
                      ),
                      const SizedBox(height: 7),
                      Row(
                        children: [
                          Expanded(
                            child: Text(progress ?? '${n(visited)} of ${n(total)} visited',
                                style: TextStyle(color: Colors.white.withValues(alpha: 0.9), fontSize: 12.5)),
                          ),
                          m.Text('${voterPct(visited, total)}%',
                              style: const TextStyle(color: Pal.goldLight, fontSize: 14, fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ],
                    if (button != null) ...[
                      const SizedBox(height: 14),
                      FilledButton(
                        onPressed: onButton,
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: Pal.red,
                          minimumSize: const Size.fromHeight(46),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                        ),
                        child: Text(button!),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Two ways to see the same voters: one at a time, never both lists.
class VotersSwitch extends StatelessWidget {
  const VotersSwitch({super.key, required this.labels, required this.selected, required this.onChanged});

  final List<(IconData, String)> labels;
  final int selected;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: Pal.cream, borderRadius: BorderRadius.circular(16)),
        child: Row(
          children: [
            for (final (i, (icon, label)) in labels.indexed)
              Expanded(
                child: Semantics(
                  button: true,
                  selected: i == selected,
                  child: Material(
                    color: i == selected ? Pal.red : Colors.transparent,
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => onChanged(i),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 11),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            // Three need the room for the words.
                            if (labels.length < 3) ...[
                              Icon(icon, size: 18, color: i == selected ? Colors.white : Pal.muted),
                              const SizedBox(width: 6),
                            ],
                            Flexible(
                              // Four tabs: the word shrinks rather than being cut.
                              child: labels.length > 3
                                  ? FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(label,
                                          maxLines: 1,
                                          style: TextStyle(
                                              color: i == selected ? Colors.white : Pal.ink,
                                              fontSize: 14,
                                              fontWeight: FontWeight.w600)),
                                    )
                                  : Text(label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                          color: i == selected ? Colors.white : Pal.ink,
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600)),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
}

/// With us / undecided / against, among the voters marked so far.
class StandCard extends StatelessWidget {
  const StandCard({super.key, required this.t});

  final OverviewTotals t;

  @override
  Widget build(BuildContext context) {
    final marked = t.assessed;
    final undecided = t.leanings[VoterLeaning.undecided] ?? 0;
    final against = (t.leanings[VoterLeaning.leaningAway] ?? 0) + (t.leanings[VoterLeaning.opposed] ?? 0);
    Widget big(int n, String label, Color color) => Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // A long number gets smaller instead of breaking in two.
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: m.Text(voterNum(n),
                      style: TextStyle(color: color, fontSize: 22, fontWeight: FontWeight.w700, height: 1.1)),
                ),
              ),
              Text(label, style: const TextStyle(color: OrgColors.muted, fontSize: 12)),
            ],
          ),
        );
    return OrgCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text('Where people stand', style: Pal.serif(size: 18))),
              Text('${voterNum(marked)} marked',
                  style: const TextStyle(color: OrgColors.muted, fontSize: 12, fontWeight: FontWeight.w600)),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              big(t.withUs, 'With us', VoterLeaning.supporter.color),
              big(undecided, 'Undecided', VoterLeaning.undecided.color),
              big(against, 'Against', VoterLeaning.opposed.color),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: SizedBox(
              height: 10,
              child: marked == 0
                  ? Container(color: OrgColors.line)
                  : Row(
                      children: [
                        for (final l in VoterLeaning.values)
                          if ((t.leanings[l] ?? 0) > 0)
                            Expanded(flex: t.leanings[l]!, child: Container(color: l.color)),
                      ],
                    ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            marked == 0
                ? 'No one marked yet. Workers mark this during house visits.'
                : 'Only what workers saw or heard in person. ${voterNum(t.total - marked)} not marked yet.',
            style: const TextStyle(color: OrgColors.muted, fontSize: 11.5, height: 1.35),
          ),
        ],
      ),
    );
  }
}
