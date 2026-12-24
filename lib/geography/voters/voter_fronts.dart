import 'package:flutter/material.dart';

import 'voter_data.dart';

// Who is ahead in a place, each front in its own colour: LDF red, UDF blue,
// BJP saffron. Worked out like the branch report: ours and "can win" against
// the strongest single rival, among voters noted on house visits.

enum Front {
  ldf('LDF', Color(0xFFB3121B), Color(0xFFE88C82)),
  udf('UDF', Color(0xFF1F5FAE), Color(0xFF92B7E0)),
  bjp('BJP', Color(0xFFE8780C), Color(0xFFF8C388)),
  other('Other', Color(0xFF5E5E5E), Color(0xFFAFAAA7)),

  /// Against us, where the count does not say which front.
  against('UDF / BJP', Color(0xFF4F6475), Color(0xFFA5B2BD));

  const Front(this.label, this.color, this.pale);

  final String label;

  /// Ahead by [Standing.clear] points or more.
  final Color color;

  /// Ahead by less.
  final Color pale;
}

/// Too close to call.
const Color frontsClose = Color(0xFFCFC8C3);

/// How a place stands. Null before 50 voters are noted: a share of fewer
/// misleads.
class Standing {
  Standing._(this.votes, this.noted) {
    final order = [...votes.entries]..sort((a, b) => b.value.compareTo(a.value));
    first = order.first.key;
    lead = ((order.first.value - order[1].value) * 100 / noted).round();
    final rival = order.firstWhere((e) => e.key != Front.ldf).value;
    margin = ((votes[Front.ldf]! - rival) * 100 / noted).round();
  }

  static const int enough = 50, near = 3, clear = 10;

  static Standing? of(OverviewTotals t) {
    if (t.assessed < enough) return null;
    final against = t.leanings[VoterLeaning.opposed] ?? 0;
    final unsaid = against - t.udf - t.bjp;
    return Standing._({
      Front.ldf: t.withUs,
      Front.udf: t.udf,
      Front.bjp: t.bjp,
      Front.other: t.leanings[VoterLeaning.leaningAway] ?? 0,
      if (unsaid > 0) Front.against: unsaid,
    }, t.assessed);
  }

  /// Voters noted for each front; the rest of [noted] are neutral.
  final Map<Front, int> votes;
  final int noted;

  late final Front first;

  /// Points between the first and the second.
  late final int lead;

  /// Ours less the strongest rival, in points.
  late final int margin;

  bool get close => lead < near;

  /// The front ahead, or null when it is too close.
  Front? get ahead => close ? null : first;

  int share(Front f) => ((votes[f] ?? 0) * 100 / noted).round();

  Color get color => close ? frontsClose : lead >= clear ? first.color : first.pale;
}

/// The fronts side by side in one bar, as wide as their share; neutral is the
/// pale rest.
class FrontsBar extends StatelessWidget {
  const FrontsBar({super.key, required this.parts, this.rest = 0, this.height = 9});

  final List<(Color, int)> parts;
  final int rest;
  final double height;

  @override
  Widget build(BuildContext context) {
    final shown = [for (final p in parts) if (p.$2 > 0) p, if (rest > 0) (const Color(0xFFE9E3DF), rest)];
    return ClipRRect(
      borderRadius: BorderRadius.circular(height / 2),
      child: SizedBox(
        height: height,
        child: Row(children: [
          for (final (i, (c, n)) in shown.indexed) ...[
            if (i > 0) const SizedBox(width: 1.5),
            Expanded(flex: n, child: ColoredBox(color: c, child: const SizedBox.expand())),
          ],
        ]),
      ),
    );
  }
}
