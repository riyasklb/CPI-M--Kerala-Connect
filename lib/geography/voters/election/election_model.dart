import 'dart:math' as math;

import '../../../l10n/l10n.dart' show AppLanguage;
import '../../../backend/backend.dart';
import 'election_data.dart';
import 'election_forecast.dart';

// The election picture: what the past results say about the next Assembly
// election, and where work would change the result. Seen by the State office
// and district secretaries only. A chance, never a certainty; nothing here
// is about one person's vote, and community is not used.

/// LDF, UDF, NDA: the order of every vote list.
const int ldf = 0, udf = 1, nda = 2;

/// Lost by less than 5% (reach), won by less than 5% (risk), won by 5% or
/// more (safe), lost by 5 to 15% (hard), lost by more than 15% (far).
enum SeatGroup { reach, risk, safe, hard, far }

class Seat {
  const Seat(this.number, this.en, this.ml, this.districtEn, this.districtMl, this.winner, this.votes, this.total,
      this.votes21, this.total21, this.share16, this.share19, this.share24);

  final int number;
  final String en, ml, districtEn, districtMl;

  /// 'L', 'U' or 'N'.
  final String winner;
  final List<int> votes, votes21;
  final int total, total21;

  /// Our share in 2016, and in the Lok Sabha elections of 2019 and 2024.
  final double share16, share19, share24;

  String get name => AppLanguage.instance.isMalayalam ? ml : en;
  String get district => AppLanguage.instance.isMalayalam ? districtMl : districtEn;

  /// Shares in 2026 and 2021, in 100.
  List<double> get shares => [for (final v in votes) v * 100 / total];
  List<double> get shares21 => [for (final v in votes21) v * 100 / total21];

  /// Our votes less the strongest rival's: negative when we lost.
  int get gap => votes[ldf] - math.max(votes[udf], votes[nda]);

  /// We came third.
  bool get third => winner != 'L' && votes[ldf] < math.min(votes[udf], votes[nda]);

  /// People who would have to switch from the rival to us (or from us to
  /// them) for the result to turn.
  int get switchers => gap.abs() ~/ 2 + 1;

  /// The rival that matters here.
  int get rival => votes[udf] >= votes[nda] ? udf : nda;

  SeatGroup get group {
    final s = shares;
    final m = s[ldf] - math.max(s[udf], s[nda]);
    if (winner == 'L') return m >= 5 ? SeatGroup.safe : SeatGroup.risk;
    if (m > -5) return SeatGroup.reach;
    return m >= -15 ? SeatGroup.hard : SeatGroup.far;
  }

  /// About one booth for every 900 votes cast.
  int get booths => math.max(1, (total / 900).round());

  /// Our shares if [x] more in every 100 vote for us; the others lose in
  /// proportion to their size.
  List<double> moved(double x) {
    final s = shares;
    final rest = 100 - s[ldf];
    return [s[ldf] + x, s[udf] - x * s[udf] / rest, s[nda] - x * s[nda] / rest];
  }

  int winnerAt(double x) {
    final q = moved(x);
    var best = 0;
    for (var i = 1; i < 3; i++) {
      if (q[i] > q[best]) best = i;
    }
    return best;
  }
}

class Forecast {
  const Forecast(this.middle, this.low, this.high, this.majority, this.chances);

  /// Middle seats [LDF, UDF, NDA].
  final List<int> middle;

  /// LDF seats, the 10th and 90th percentile.
  final int low, high;

  /// Chance of an LDF majority, in 100.
  final int majority;

  /// For each seat, in constituency order, [LDF, UDF, NDA] in 100.
  final List<List<int>> chances;

  List<int> of(Seat s) => chances[s.number - 1];
}

/// One district's seats in the groups.
class DistrictRow {
  DistrictRow(this.name);

  final String name;
  int now = 0, reach = 0, risk = 0, l = 0, u = 0, n = 0;
  int get all => l + u + n;

  /// LDF seats the chosen forecast expects here (sum of the chances).
  double expected = 0;
  int get next => expected.round();
}

class ElectionPicture {
  ElectionPicture._();

  static final ElectionPicture instance = ElectionPicture._();

  /// The 140 constituencies: the generated file until the database answers.
  List<Seat> seats = electionSeats;
  bool resultsLoaded = false;

  /// The results kept in the database (`election_results`), so the office
  /// can correct them or load Form 20 without a new app. The file stays
  /// when the database cannot be reached or has fewer than 140 rows.
  Future<void> loadResults() async {
    if (resultsLoaded) return;
    final rows = await Backend.db.from('election_results').select().order('ac_number') as List;
    if (rows.length != 140) return;
    double d(Object? v) => (v as num?)?.toDouble() ?? 0;
    int i(Object? v) => (v as num?)?.toInt() ?? 0;
    seats = [
      for (final r in rows.cast<Map<String, dynamic>>())
        Seat(i(r['ac_number']), r['name_en'] as String, r['name_ml'] as String, r['district_en'] as String, r['district_ml'] as String,
            r['winner'] as String, [i(r['ldf_2026']), i(r['udf_2026']), i(r['nda_2026'])], i(r['total_2026']),
            [i(r['ldf_2021']), i(r['udf_2021']), i(r['nda_2021'])], i(r['total_2021']), d(r['share_2016']), d(r['share_ls_2019']), d(r['share_ls_2024'])),
    ];
    resultsLoaded = true;
    _past = null;
    _visits = null;
  }

  /// Our workers' notes, once loaded; null until then.
  VisitNotes? notes;
  Forecast? _past, _visits;

  /// Loads the notes from the Voters pages' data and clears the old answer.
  Future<void> loadNotes() async {
    notes = await VisitNotes.load();
    _visits = null;
  }

  /// Enough notes somewhere for the visits to say anything.
  bool get hasVisits => (notes?.usable ?? 0) > 0;

  /// 0: past results only. 1: with the house visits (past only until the
  /// notes are loaded or while there are too few).
  Forecast forecast(int step) {
    if (step == 1 && hasVisits) return _visits ??= ElectionForecaster(seats).withVisits(notes!);
    return _past ??= ElectionForecaster(seats).pastOnly();
  }

  static const int majority = 71;

  /// Seats of each front if [x] more in every 100 vote for us.
  List<int> count(double x) {
    final c = [0, 0, 0];
    for (final s in seats) {
      c[s.winnerAt(x)]++;
    }
    return c;
  }

  /// The smallest step of 0.5 that gives a majority.
  double get needForMajority {
    for (var v = 0.0; v <= 10; v += 0.5) {
      if (count(v)[ldf] >= majority) return v;
    }
    return 10;
  }

  /// Our share of the three fronts' votes in 2026 and 2021.
  double get share => _share((s) => s.votes[ldf], (s) => s.total);
  double get share21 => _share((s) => s.votes21[ldf], (s) => s.total21);

  double _share(int Function(Seat) a, int Function(Seat) b) {
    var x = 0, y = 0;
    for (final s in seats) {
      x += a(s);
      y += b(s);
    }
    return x * 100 / y;
  }

  /// Seats we lost, closest first.
  List<Seat> get lost => [for (final s in seats) if (s.winner != 'L') s]..sort((a, b) => a.gap.abs().compareTo(b.gap.abs()));

  /// People who would have to switch to win the [n] closest lost seats.
  int switchersFor(int n) => lost.take(n).fold(0, (a, s) => a + s.switchers);

  /// How many seats short of a majority we are.
  int get shortBy => majority - count(0)[ldf];

  List<Seat> inGroup(SeatGroup g, {String? district}) => [
        for (final s in seats)
          if (s.group == g && (district == null || s.districtEn == district)) s
      ]..sort((a, b) => a.gap.abs().compareTo(b.gap.abs()));

  /// Districts by seats within reach, then by seats held.
  List<DistrictRow> districts([Forecast? f]) {
    final m = <String, DistrictRow>{};
    for (final s in seats) {
      final d = m.putIfAbsent(s.districtEn, () => DistrictRow(s.districtEn));
      if (f != null) d.expected += f.chances[s.number - 1][0] / 100;
      if (s.winner == 'L') d.now++;
      if (s.group == SeatGroup.reach) d.reach++;
      if (s.group == SeatGroup.risk) d.risk++;
      d.l += s.votes[ldf];
      d.u += s.votes[udf];
      d.n += s.votes[nda];
    }
    return m.values.toList()..sort((a, b) => b.reach != a.reach ? b.reach.compareTo(a.reach) : b.now.compareTo(a.now));
  }

  /// Where our share fell most since 2021.
  List<Seat> falls({String? district, int n = 6}) {
    final l = [for (final s in seats) if (district == null || s.districtEn == district) s]
      ..sort((a, b) => (a.shares[ldf] - a.shares21[ldf]).compareTo(b.shares[ldf] - b.shares21[ldf]));
    return l.take(n).toList();
  }

  Seat byNumber(int n) => seats[n - 1];
}
