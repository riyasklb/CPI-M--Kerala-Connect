import '../../l10n/l10n.dart' show AppLanguage;
import '../../organisation/utils/org_format.dart' show formatIndian;
import 'voter_data.dart';
import 'voter_demo.dart' show voterRpc;

// Kerala at a glance, for the State Committee (voters plan, after step 6):
// everything the branches and booths now note, added up, the numbers behind the charts. Numbers
// only: no names. Every share of "which side" is among voters noted so far,
// and compared only from 50 noted, so a place that has just started is not
// shown as weak.

int _n(Object? v) => v == null ? 0 : (v as num).toInt();
Map<String, int> _map(Object? v) => {for (final e in ((v as Map?) ?? const {}).entries) '${e.key}': _n(e.value)};

/// 2.49 Cr, 1.92 L, or the number itself.
String bigNum(int n) {
  String one(double v) => v >= 100 ? v.round().toString() : v.toStringAsFixed(v >= 10 ? 1 : 2);
  final ml = AppLanguage.instance.isMalayalam;
  if (n >= 10000000) return '${one(n / 10000000)} ${ml ? 'കോടി' : 'Cr'}';
  if (n >= 100000) return '${one(n / 100000)} ${ml ? 'ലക്ഷം' : 'L'}';
  return formatIndian(n);
}

class BigPicture {
  BigPicture(Map<String, dynamic> j)
      : voters = _n(j['voters']),
        houses = _n(j['houses']),
        visited = _n(j['visited']),
        side = _map(j['side']),
        gender = _map(j['gender']),
        age = _map(j['age']),
        community = _map(j['community']),
        job = _map(j['job']),
        polling = _map(j['polling']),
        booths = _map(j['booths']),
        branches = _map(j['branches']),
        weeks = [
          for (final w in (j['weeks'] as List? ?? const []))
            (start: DateTime.tryParse('${(w as Map)['start']}') ?? DateTime.now(), visits: _n(w['visits'])),
        ],
        districts = [
          for (final d in (j['districts'] as List? ?? const []))
            BigDistrict((d as Map).cast<String, dynamic>()),
        ];

  final int voters;
  final int houses;
  final int visited;
  final Map<String, int> side;
  final Map<String, int> gender;
  final Map<String, int> age;
  final Map<String, int> community;
  final Map<String, int> job;
  final Map<String, int> polling;
  final Map<String, int> booths;
  final Map<String, int> branches;
  final List<({DateTime start, int visits})> weeks;
  final List<BigDistrict> districts;

  int get noted => VoterSide.values.fold(0, (a, s) => a + (side[s.db] ?? 0));

  static Future<BigPicture> load() async =>
      BigPicture(((await voterRpc('voter_big_picture')) as Map).cast<String, dynamic>());
}

class BigDistrict {
  BigDistrict(Map<String, dynamic> r)
      : id = r['id'] as String?,
        name = r['name'] as String? ?? '',
        voters = _n(r['voters']),
        visited = _n(r['visited']),
        ours = _n(r['ours']),
        canWin = _n(r['can_win']),
        noted = _n(r['noted']),
        booths = _n(r['booths']);

  final String? id;
  final String name;
  final int voters;
  final int visited;
  final int ours;
  final int canWin;
  final int noted;
  final int booths;

  double get visitedRate => voters == 0 ? 0 : visited / voters;

  /// Only from 50 noted.
  double? get oursRate => noted < 50 ? null : ours / noted;
}
