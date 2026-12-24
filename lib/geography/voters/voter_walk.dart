import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart' show Color, IconData, Icons, debugPrint;
import 'package:shared_preferences/shared_preferences.dart';

import '../../organisation/data/org_session.dart';
import 'voter_data.dart';
import 'voter_demo.dart' show voterRpc;

// What a branch or booth has to do, worked out from the taps already made.
//
// Every voter is in exactly one group, so the groups always add up to all
// voters: meet, talk again, keep close, no visit needed, correct the list.
// Houses are shared out among the people who may update them, and "this
// evening's walk" picks some of a person's houses that are close together.

enum VoterGroup {
  meet('Meet', 'Not visited yet', Color(0xFF6F625B), Icons.door_front_door_outlined),
  talk('Talk again', 'Can win, neutral or side not known', Color(0xFFD9822B), Icons.forum_outlined),
  keep('Keep close', 'Ours', Color(0xFFB3121B), Icons.favorite_border_rounded),
  rest('No visit needed now', 'UDF, BJP and other', Color(0xFFB9ADA6), Icons.do_not_disturb_on_outlined),
  fix('Correct the list', 'Died, moved or listed twice', Color(0xFF2F5F7E), Icons.edit_note_rounded);

  const VoterGroup(this.label, this.line, this.color, this.icon);

  final String label;
  final String line;
  final Color color;
  final IconData icon;
}

/// What is holding back someone we can win.
enum VoterHold {
  local('local', 'Local problem'),
  upset('upset', 'Upset with us'),
  family('family', 'Family divided'),
  thinking('thinking', 'Still thinking'),
  silent('silent', 'Won\'t say');

  const VoterHold(this.db, this.label);

  final String db;
  final String label;

  static VoterHold? parse(Object? v) => values.where((x) => x.db == v).firstOrNull;
}

int _int(Object? v) => (v as num?)?.toInt() ?? 0;
DateTime? _date(Object? v) => DateTime.tryParse(v as String? ?? '')?.toLocal();

/// One spelling for the many ways a Malayalam name is written in English:
/// Shaji and Saji, Jessy and Jesi. The same steps as private.lat_key in the
/// database, which makes the keys that come with the walk.
String latKey(String t) {
  var s = t.toLowerCase().replaceAll(RegExp('[^a-z]+'), ' ');
  for (final (a, b) in const [
    ('zh', 'l'), ('sh', 's'), ('ch', 'c'), ('th', 't'), ('dh', 'd'), ('ph', 'f'), ('kh', 'k'), ('gh', 'g'), ('bh', 'b'),
    ('jh', 'j'), ('ck', 'k'), ('x', 'ks'), ('q', 'k'), ('w', 'v'), ('z', 's'), ('ee', 'i'), ('oo', 'u'), ('ou', 'u'), ('y', 'i'),
  ]) {
    s = s.replaceAll(a, b);
  }
  s = s
      .replaceAllMapped(RegExp(r'([a-z])\1+'), (m) => m[1]!)
      .replaceAllMapped(RegExp(r'h([^aeiou ]|$)'), (m) => m[1]!)
      .replaceAll(RegExp(' +'), ' ')
      .trim();
  return s.replaceAllMapped(RegExp(r'\b([a-z])\b (?=[a-z]\b)'), (m) => m[1]!);
}

/// What was typed, against names and houses: every word has to be found in the
/// person or in the house. English or Malayalam, house or serial number.
class WalkSearch {
  WalkSearch(String text) : _words = [for (final w in text.trim().toLowerCase().split(RegExp(r'\s+'))) if (w.isNotEmpty) _Word(w)];

  final List<_Word> _words;

  bool get isEmpty => _words.isEmpty;

  bool finds(WalkHouse h, WalkPerson p) => _words.every((w) => w.inHouse(h) || w.inPerson(p));
}

class _Word {
  _Word(this.text)
      : key = latKey(text),
        number = int.tryParse(text),
        latin = RegExp('[a-z]').hasMatch(text);

  final String text;
  final String key;
  final int? number;
  final bool latin;

  /// 104 finds 7/104, not 7/1104.
  late final RegExp _houseNumber = RegExp('(^|[^0-9])$text');

  bool inHouse(WalkHouse h) => number != null
      ? _houseNumber.hasMatch(h.label)
      : h.label.toLowerCase().contains(text) || (latin && h.key.contains(key));

  bool inPerson(WalkPerson p) => number != null
      ? p.serial == number
      : p.name.toLowerCase().contains(text) || (latin && p.key.contains(key));
}

class WalkPerson {
  WalkPerson.fromJson(Map<String, dynamic> r)
      : id = r['id'] as String,
        name = r['name'] as String? ?? '',
        key = r['key'] as String? ?? '',
        serial = _int(r['sn']),
        side = VoterSide.parse(r['side']),
        status = VoterStatus.parse(r['status']),
        visited = r['visited'] as bool? ?? false,
        needs = (r['needs'] as List? ?? const []).map(VoterNeed.parse).whereType<VoterNeed>().toSet(),
        hold = VoterHold.parse(r['hold']);

  WalkPerson.of(Voter v)
      : id = v.id,
        name = v.name,
        key = '',
        serial = v.serial,
        side = v.side,
        status = v.status,
        visited = v.isUpdated,
        needs = v.needs,
        hold = null;

  final String id;
  final String name;

  /// The name in English letters, as [latKey] writes it; for searching.
  final String key;
  final int serial;
  final VoterSide? side;
  final VoterStatus? status;
  final bool visited;
  final Set<VoterNeed> needs;
  final VoterHold? hold;

  bool get again => needs.contains(VoterNeed.followUp);

  /// Abroad or elsewhere: a call, not a visit.
  bool get away => status?.mayCome ?? false;

  VoterGroup get group {
    if (status?.gone ?? false) return VoterGroup.fix;
    if (!visited) return VoterGroup.meet;
    if (again) return VoterGroup.talk;
    return switch (side) {
      VoterSide.ours => VoterGroup.keep,
      VoterSide.udf || VoterSide.bjp || VoterSide.other => VoterGroup.rest,
      _ => VoterGroup.talk,
    };
  }
}

class WalkHouse {
  WalkHouse.fromJson(Map<String, dynamic> r)
      : id = r['id'] as String,
        label = r['label'] as String? ?? '–',
        key = r['key'] as String? ?? '',
        partId = r['part_id'] as String,
        partNumber = _int(r['part_number']),
        branchId = r['branch_id'] as String?,
        tries = _int(r['tries']),
        lastTry = _date(r['last_try']),
        lastAt = _date(r['last_at']),
        lastBy = r['last_by'] as String?,
        people = [for (final p in r['people'] as List? ?? const []) WalkPerson.fromJson((p as Map).cast<String, dynamic>())];

  WalkHouse.of(this.id, List<Voter> voters)
      : label = voters.first.householdLabel ?? voters.first.house ?? '–',
        key = '',
        partId = voters.first.partId,
        partNumber = voters.first.partNumber,
        branchId = null,
        tries = 0,
        lastTry = null,
        lastAt = voters.map((v) => v.updatedAt).whereType<DateTime>().fold<DateTime?>(
            null, (a, b) => a == null || b.isAfter(a) ? b : a),
        lastBy = voters.where((v) => v.updatedBy != null).firstOrNull?.updatedBy,
        people = [for (final v in voters) WalkPerson.of(v)];

  final String id;
  final String label;

  /// The house name in English letters.
  final String key;
  final String partId;
  final int partNumber;
  final String? branchId;
  final List<WalkPerson> people;

  /// Times nobody was home since somebody last was.
  final int tries;
  final DateTime? lastTry;

  /// The last time somebody was met here, and who went.
  final DateTime? lastAt;
  final String? lastBy;

  /// Whose house it is on the round, once shared out; null: anyone's.
  WalkMember? owner;

  /// Its place among the houses of its branch in the booth, from 1.
  int number = 0;

  int count(VoterGroup g) => people.where((p) => p.group == g).length;
  bool has(VoterGroup g) => people.any((p) => p.group == g);

  /// Somebody here has been met.
  bool get seen => people.any((p) => p.visited);

  static bool _today(DateTime? t, DateTime now) =>
      t != null && t.year == now.year && t.month == now.month && t.day == now.day;

  /// Somebody went there today, home or not.
  bool goneToday(DateTime now) => _today(lastAt, now) || _today(lastTry, now);

  /// Someone here is still to be met.
  bool get first => has(VoterGroup.meet);

  /// Someone here is worth another talk, and is at home for it.
  bool get second => people.any((p) => p.group == VoterGroup.talk && !p.away);

  /// The day a second talk is due: not the very next evening.
  DateTime? get dueOn => lastAt?.add(const Duration(days: VoterWalk.restDays));

  bool due(DateTime now) =>
      !goneToday(now) && (first || (second && (dueOn == null || !dueOn!.isAfter(now))));
}

/// One of those who may update these voters.
class WalkMember {
  WalkMember.fromJson(Map<String, dynamic> r)
      : id = r['id'] as String,
        name = r['name'] as String? ?? '',
        role = r['role'] as String? ?? '',
        weight = (r['weight'] as num?)?.toInt();

  final String id;
  final String name;
  final String role;

  /// Houses the secretary gave them; null: not chosen, so equal parts.
  final int? weight;

  bool get isMe => id == OrgSession.instance.memberId;
}

/// Who walks the houses of one branch in one booth.
class WalkTeam {
  WalkTeam.fromJson(Map<String, dynamic> r)
      : branchId = r['branch_id'] as String,
        branchName = r['branch_name'] as String? ?? '',
        partId = r['part_id'] as String,
        partNumber = _int(r['part_number']),
        canShare = r['can_share'] as bool? ?? false,
        members = [for (final m in r['members'] as List? ?? const []) WalkMember.fromJson((m as Map).cast<String, dynamic>())];

  final String branchId;
  final String branchName;
  final String partId;
  final int partNumber;

  /// The branch secretary changes who has how many.
  final bool canShare;
  final List<WalkMember> members;
  final List<WalkHouse> houses = [];

  /// Chosen by the secretary, and the team is still the same people.
  bool get chosen => members.isNotEmpty && members.every((m) => m.weight != null) && members.any((m) => m.weight! > 0);

  /// Houses for each member, adding up to all houses here.
  late final List<int> parts =
      shareOut(houses.length, [for (final m in members) chosen ? m.weight! : 1]);

  void _share() {
    var i = 0;
    for (final (k, n) in parts.indexed) {
      for (var j = 0; j < n; j++) {
        houses[i++].owner = members[k];
      }
    }
  }
}

/// [n] shared out in the same proportions as [weights], in whole numbers.
List<int> shareOut(int n, List<int> weights) {
  final sum = weights.fold(0, (a, b) => a + b);
  if (sum == 0) return List.filled(weights.length, 0);
  final out = [for (final w in weights) n * w ~/ sum];
  final order = [for (var i = 0; i < weights.length; i++) i]
    ..sort((a, b) {
      final c = (n * weights[b] % sum).compareTo(n * weights[a] % sum);
      return c != 0 ? c : a.compareTo(b);
    });
  final left = n - out.fold(0, (a, b) => a + b);
  for (var k = 0; k < left; k++) {
    out[order[k]]++;
  }
  return out;
}

class VoterWalk {
  VoterWalk({required this.houses, this.teams = const [], this.full = true}) {
    final by = {for (final t in teams) '${t.branchId}/${t.partId}': t};
    for (final h in houses) {
      final t = by['${h.branchId}/${h.partId}'];
      t?.houses.add(h);
      h.number = t?.houses.length ?? 0;
    }
    for (final t in teams) {
      t._share();
    }
  }

  /// Days before going back to a house for a second talk.
  static const restDays = 5;

  /// In the order of the roll, booth after booth.
  final List<WalkHouse> houses;
  final List<WalkTeam> teams;

  /// False when the database does not have this yet: groups only, without
  /// "nobody home", what holds people back, and shared houses.
  final bool full;

  late final int voters = houses.fold(0, (a, h) => a + h.people.length);
  late final Map<VoterGroup, int> groups = {
    for (final g in VoterGroup.values) g: houses.fold(0, (a, h) => a + h.count(g)),
  };
  late final List<WalkPerson> people = [for (final h in houses) ...h.people];

  int get visited => people.where((p) => p.visited).length;
  int get housesSeen => houses.where((h) => h.seen).length;
  int ofSide(VoterSide s) => people.where((p) => p.side == s).length;
  int get sideNoted => people.where((p) => p.side != null).length;

  /// More than one person walks here.
  bool get shared => teams.any((t) => t.parts.where((n) => n > 0).length > 1);
  bool mine(WalkHouse h) => h.owner == null || h.owner!.isMe;

  static Future<VoterWalk> load(VoterScope scope) async {
    try {
      final r = await voterRpc('voter_walk', params: {'p_branch_id': scope.branchId, 'p_part_id': scope.partId});
      final j = (r as Map).cast<String, dynamic>();
      return VoterWalk(
        houses: [for (final h in j['houses'] as List? ?? const []) WalkHouse.fromJson((h as Map).cast<String, dynamic>())],
        teams: [for (final t in j['teams'] as List? ?? const []) WalkTeam.fromJson((t as Map).cast<String, dynamic>())],
      );
    } catch (e) {
      debugPrint('voter_walk: $e');
      // Not in this database yet: the same groups from the voter list.
      if (!'$e'.contains('PGRST202')) rethrow;
      final by = <String, List<Voter>>{};
      for (var at = 0;; at += VoterData.pageSize) {
        final page = await VoterData.list(scope, const VoterFilter(), offset: at);
        for (final v in page) {
          by.putIfAbsent(v.householdId ?? v.id, () => []).add(v);
        }
        if (page.length < VoterData.pageSize) break;
      }
      return VoterWalk(houses: [for (final e in by.entries) WalkHouse.of(e.key, e.value)], full: false);
    }
  }

  /// Somebody went to this house: met them, or nobody was home.
  static Future<void> went(String houseId, {required bool home}) =>
      voterRpc('voter_house_went', params: {'p_household_id': houseId, 'p_home': home});

  static Future<void> setHold(String voterId, VoterHold? hold) =>
      voterRpc('voter_set_hold', params: {'p_voter_id': voterId, 'p_hold': hold?.db});

  /// Houses for each member; null goes back to equal parts.
  static Future<void> share(WalkTeam t, Map<String, int>? houses) =>
      voterRpc('voter_walk_share', params: {'p_branch_id': t.branchId, 'p_part_id': t.partId, 'p_shares': houses});

  /// Up to [size] houses to go to, as close together as they come: my own
  /// first, then anyone's once mine are done.
  ({List<WalkHouse> stops, bool helping}) pick(int size, {DateTime? at}) {
    final now = at ?? DateTime.now();
    final own = _near([for (final h in houses) if (mine(h) && h.due(now)) h], size);
    if (own.isNotEmpty) return (stops: own, helping: false);
    return (stops: _near([for (final h in houses) if (h.due(now)) h], size), helping: true);
  }

  List<WalkHouse> _near(List<WalkHouse> todo, int size) {
    if (todo.isEmpty) return const [];
    final place = {for (final (i, h) in houses.indexed) h.id: i};
    // Never across two booths: they are not next to each other.
    final parts = <String, List<WalkHouse>>{};
    for (final h in todo) {
      parts.putIfAbsent(h.partId, () => []).add(h);
    }
    var best = const <WalkHouse>[];
    var span = 0;
    for (final l in parts.values) {
      final n = math.min(size, l.length);
      for (var i = 0; i + n <= l.length; i++) {
        final s = place[l[i + n - 1].id]! - place[l[i].id]!;
        if (n > best.length || (n == best.length && s < span)) {
          best = l.sublist(i, i + n);
          span = s;
        }
      }
    }
    return best;
  }

  /// The first day a second talk is due, when there is nothing for today.
  DateTime? get nextDue {
    final days = [for (final h in houses) if (h.second && h.dueOn != null) h.dueOn!]..sort();
    return days.firstOrNull;
  }
}

/// The walk begun today, kept on this phone, so that opening the app again
/// goes on with the same houses.
class EveningWalk {
  const EveningWalk(this.ids);

  final List<String> ids;

  static String _key(VoterScope s) =>
      'voter_walk/${OrgSession.instance.memberId}/${s.branchId ?? ''}/${s.partId ?? ''}';
  static String _day() => dbDate(DateTime.now())!;

  static Future<EveningWalk?> read(VoterScope scope) async {
    try {
      final raw = (await SharedPreferences.getInstance()).getString(_key(scope));
      if (raw == null) return null;
      final j = jsonDecode(raw) as Map;
      return j['day'] == _day() ? EveningWalk((j['ids'] as List).cast<String>()) : null;
    } catch (_) {
      return null;
    }
  }

  static Future<void> begin(VoterScope scope, List<WalkHouse> stops) async {
    try {
      await (await SharedPreferences.getInstance())
          .setString(_key(scope), jsonEncode({'day': _day(), 'ids': [for (final h in stops) h.id]}));
    } catch (_) {
      // Only means that the walk is picked again next time.
    }
  }

  static Future<void> clear(VoterScope scope) async {
    try {
      await (await SharedPreferences.getInstance()).remove(_key(scope));
    } catch (_) {}
  }

  static Future<int> size() async {
    try {
      return (await SharedPreferences.getInstance()).getInt('voter_walk_size') ?? 15;
    } catch (_) {
      return 15;
    }
  }

  static Future<void> setSize(int n) async {
    try {
      await (await SharedPreferences.getInstance()).setInt('voter_walk_size', n);
    } catch (_) {}
  }
}

/// How this evening's walk stands.
enum WalkState {
  /// Houses are picked, not begun.
  fresh,

  /// Begun today, some houses left.
  going,

  /// Begun today, every house gone to.
  done,

  /// Nothing is due today.
  none,
}

/// This evening's walk, for the red block on Home and on the Voters page:
/// the houses, how many are done, and what to offer next.
class WalkToday {
  WalkToday(VoterWalk w, EveningWalk? begun, int size, {DateTime? at}) : now = at ?? DateTime.now() {
    final by = {for (final h in w.houses) h.id: h};
    final kept = [for (final id in begun?.ids ?? const <String>[]) if (by[id] case final h?) h];
    if (kept.isNotEmpty) {
      stops = kept;
      helping = false;
      done = kept.where((h) => h.goneToday(now)).length;
      state = done >= kept.length ? WalkState.done : WalkState.going;
    } else {
      final p = w.pick(size, at: now);
      stops = p.stops;
      helping = p.helping && w.shared;
      done = 0;
      state = stops.isEmpty ? WalkState.none : WalkState.fresh;
    }
    nextDue = w.nextDue;
  }

  final DateTime now;

  /// The houses of this evening, in walking order.
  late final List<WalkHouse> stops;

  /// My own houses are done: these are the team's.
  late final bool helping;
  late final int done;
  late final WalkState state;
  late final DateTime? nextDue;

  /// First visits among the houses.
  int get first => stops.where((h) => h.first).length;

  /// The next house to go to.
  WalkHouse? get next => stops.where((h) => !h.goneToday(now)).firstOrNull;
}
