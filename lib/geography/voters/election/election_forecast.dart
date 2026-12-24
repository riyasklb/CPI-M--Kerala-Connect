import 'dart:math' as math;

import '../voter_atlas.dart' show AcStat;
import '../voter_data.dart' show VoterLeaning, VoterOverviewData;
import 'election_model.dart';

// How the chances are worked out. Two steps:
//
//   1. Past results only. Each constituency starts from its 2026 shares. The
//      state as a whole may move, and each constituency may move on top of
//      that; how far is learnt from the changes 2016 -> 2021 -> 2026. Many
//      possible elections are drawn at random and counted.
//
//   2. Past results and our house visits. Where our workers have noted the
//      side of enough voters, the share who say they are with us (less a
//      little, because people are polite to a party worker at the door) is
//      compared with our 2026 share there, and the constituency is moved by
//      the difference. The more voters noted, the more it counts and the less
//      room is left for chance. Constituencies with few notes follow the
//      average movement of the ones with many.
//
// The same numbers whether the voters are the demo or the real list: the
// visits come from the Voters pages' own data.

/// What our workers noted in one constituency.
class AcNotes {
  const AcNotes({required this.noted, required this.ours, required this.canWin, required this.udf, required this.bjp});

  final int noted, ours, canWin, udf, bjp;

  /// With us, in 100 of those noted: supporters and half of "can win".
  double get share => noted == 0 ? 0 : (ours + canWin / 2) * 100 / noted;

  /// After taking off what politeness adds.
  double get corrected => math.max(0, share - ElectionForecaster.politeness);

  /// How much the notes count, 0 to 1: full at [ElectionForecaster.enough].
  double get weight => math.min(1, noted / ElectionForecaster.enough);

  bool get usable => noted >= ElectionForecaster.few;
}

/// The notes of every constituency that has any.
class VisitNotes {
  VisitNotes(this.byNumber);

  final Map<int, AcNotes> byNumber;

  int get noted => byNumber.values.fold(0, (a, n) => a + n.noted);
  int get usable => byNumber.values.where((n) => n.usable).length;

  AcNotes? of(Seat s) => byNumber[s.number];

  /// From the Voters pages' booth data (demo or real, whichever is on).
  static Future<VisitNotes> load() async {
    final booths = await VoterOverviewData.booths();
    final m = <int, AcNotes>{};
    for (final a in AcStat.from(booths)) {
      final t = a.t;
      m[a.number] = AcNotes(
        noted: t.assessed,
        ours: t.leanings[VoterLeaning.supporter] ?? 0,
        canWin: t.leanings[VoterLeaning.leaningUs] ?? 0,
        udf: t.udf,
        bjp: t.bjp,
      );
    }
    return VisitNotes(m);
  }
}

class ElectionForecaster {
  ElectionForecaster(this.seats);

  final List<Seat> seats;

  /// Points taken off the share noted at the door: people say "with you" to
  /// be polite. A guess until a fair survey measures it.
  static const double politeness = 8;

  /// Notes below this are ignored; at this many they count in full.
  static const int few = 100, enough = 1000;

  /// Learnt from 2016 -> 2021 -> 2026: how far the state's LDF-UDF margin
  /// moves, how far each constituency moves on top, and the same for NDA.
  static const double stateSd = 10.6, seatSd = 9.6, ndaStateSd = 2.5, ndaSeatSd = 3.6;

  static const int draws = 3000;

  Forecast pastOnly() => _run(null);

  Forecast withVisits(VisitNotes notes) => _run(notes);

  Forecast _run(VisitNotes? notes) {
    final n = seats.length;
    // Per constituency: expected move (x more in 100 for us), and how much
    // room is left for chance.
    final mean = List.filled(n, 0.0), seatSds = List.filled(n, seatSd);
    var stateSdNow = stateSd;
    if (notes != null) {
      var sumX = 0.0, sumW = 0.0;
      for (final s in seats) {
        final a = notes.of(s);
        if (a == null || !a.usable) continue;
        final x = a.corrected - s.shares[ldf];
        sumX += x * a.weight;
        sumW += a.weight;
      }
      final mood = sumW == 0 ? 0.0 : sumX / sumW;
      final cover = sumW / n;
      stateSdNow = stateSd * (1 - 0.7 * cover);
      for (final (i, s) in seats.indexed) {
        final a = notes.of(s);
        if (a != null && a.usable) {
          final x = a.corrected - s.shares[ldf];
          mean[i] = x * a.weight + mood * (1 - a.weight);
          seatSds[i] = seatSd * (1 - 0.7 * a.weight) + 2;
        } else {
          mean[i] = mood * 0.5;
        }
      }
    }
    final rng = _Normal(math.Random(7));
    final wins = List.generate(n, (_) => [0, 0, 0]);
    final ldfSeats = List.filled(draws, 0);
    for (var d = 0; d < draws; d++) {
      final state = rng.next() * stateSdNow, ndaState = rng.next() * ndaStateSd;
      var count = 0;
      for (var i = 0; i < n; i++) {
        final x = mean[i] + (state + rng.next() * seatSds[i]) / 2;
        final q = seats[i].moved(x);
        final dn = ndaState + rng.next() * ndaSeatSd;
        q[nda] += dn;
        q[ldf] -= dn / 2;
        q[udf] -= dn / 2;
        var best = 0;
        for (var f = 1; f < 3; f++) {
          if (q[f] > q[best]) best = f;
        }
        wins[i][best]++;
        if (best == ldf) count++;
      }
      ldfSeats[d] = count;
    }
    final sorted = [...ldfSeats]..sort();
    final mid = sorted[draws ~/ 2];
    // Middle seats of the other fronts: the typical draw.
    var u = 0, nd = 0;
    for (var i = 0; i < n; i++) {
      final w = wins[i];
      final best = w.indexOf(w.reduce(math.max));
      if (best == udf) u++;
      if (best == nda) nd++;
    }
    return Forecast(
      [mid, u, nd],
      sorted[(draws * 0.1).round()],
      sorted[(draws * 0.9).round()],
      (ldfSeats.where((c) => c >= ElectionPicture.majority).length * 100 / draws).round(),
      [for (final w in wins) [for (final c in w) (c * 100 / draws).round()]],
    );
  }
}

/// Normal draws from a uniform generator (Box–Muller).
class _Normal {
  _Normal(this.r);

  final math.Random r;
  double? _spare;

  double next() {
    final s = _spare;
    if (s != null) {
      _spare = null;
      return s;
    }
    double u, v, q;
    do {
      u = r.nextDouble() * 2 - 1;
      v = r.nextDouble() * 2 - 1;
      q = u * u + v * v;
    } while (q == 0 || q >= 1);
    final f = math.sqrt(-2 * math.log(q) / q);
    _spare = v * f;
    return u * f;
  }
}
