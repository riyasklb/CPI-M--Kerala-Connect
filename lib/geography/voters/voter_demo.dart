import 'dart:collection';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../app_features.dart';
import '../../backend/backend.dart';
import '../../organisation/data/org_models.dart';
import '../../organisation/data/org_repository.dart';
import '../../organisation/data/org_session.dart';
import '../geo_models.dart';
import '../geo_repository.dart';
import 'election/election_data.dart' show electionSeats;
import 'voter_data.dart' show VoterJob;
import 'voter_field_map.dart' show fieldMapKey;
import 'voter_walk.dart' show latKey;

// Demo data for showing the Voters pages to others.
//
// Places and committees are the real ones; every voter, family and number is
// made up on the phone, the same way each time. While the demo is on, every
// voter page asks [voterRpc], which answers from here: the real voter
// database is neither read nor written. Everyone who works with voters has it,
// cut to their own committee, branch or booth: they see as much as they would
// see of the real voters, never more.

/// The one way the voter pages reach the database.
Future<dynamic> voterRpc(String name, {Map<String, dynamic>? params}) async {
  final demo = VoterDemo.instance;
  if (demo.active) return demo._answer(name, params ?? const {});
  return Backend.db.rpc(name, params: params);
}

class VoterDemo {
  VoterDemo._();

  static final VoterDemo instance = VoterDemo._();

  /// Everything is demo until the live version: [AppFeatures.voterDemo] is the
  /// one place that decides, for everyone alike.
  bool get active => AppFeatures.voterDemo && OrgSession.instance.memberId != null;

  /// For changes that do not go through [voterRpc] (a photo).
  Future<void> refuseChange() async {
    if (active) throw _noChange;
  }

  static const _noChange =
      PostgrestException(message: 'This will work with the real voters list.', code: 'P0001');

  // --------------------------------------------------------------- answers

  Future<dynamic> _answer(String name, Map<String, dynamic> p) async {
    // A moment, as from the database, so the page can draw first.
    await Future<void>.delayed(const Duration(milliseconds: 60));
    await _ensureBooths();
    _findMine();
    await _readPicks();
    switch (name) {
      case 'voter_overview':
        return _Rows(_mine.length, (i) => _overviewOf(_mine[i]));
      case 'voter_side_counts':
        // Already in the overview.
        return const <Map<String, dynamic>>[];
      case 'voter_places':
        return _cityPlaces();
      case 'voter_off_roll_counts':
        return _Rows(
            _mine.length,
            (i) => _held(_mine[i])
                ? _mine[i].offRoll
                : {'part_id': _mine[i].id, 'adults': 0, 'turning18': 0, 'children': 0});
      case 'voter_workers':
        return _workers();
      case 'voter_check_counts':
        return {
          'dups': [for (final b in _checked) {'p': [b.id], 'b': const <String>[], 'n': b.dups}],
          'flags': [for (final b in _checked) {'p': [b.id], 'b': const <String>[], 'n': b.flags}],
        };
      case 'voter_tree':
        return _tree(p['p_unit_id'] as String?);
      case 'voter_big_picture':
        return _bigPicture();
      case 'voter_dashboard':
        return _dashboard(p);
      case 'voter_report':
        return _report(p);
      case 'voter_summary':
        return [_summary(_scope(p))];
      case 'voter_list':
        return _list(p);
      case 'voter_households':
        return _households(p);
      case 'voter_family_people':
        final id = p['p_household_id'] as String;
        return _peopleOf(id)?.others[id] ?? const <Map<String, dynamic>>[];
      case 'voter_family_circle':
        return {'family': _brief(p['p_household_id'] as String)};
      case 'voter_duplicate_list':
        return _duplicates(p);
      case 'voter_flag_list':
        return _flagList(p);
      case 'voter_set_note':
        _notes[p['p_voter_id'] as String] = p;
        return null;
      case 'voter_walk':
        return _walk(p);
      case 'voter_house_went':
        final id = p['p_household_id'] as String;
        final (tries, _, met) = _went[id] ?? (_firstTries(id), null, null);
        final now = DateTime.now();
        _went[id] = p['p_home'] == true ? (0, null, now) : (tries + 1, now, met);
        return null;
      case 'voter_set_hold':
        _holds[p['p_voter_id'] as String] = p['p_hold'] as String?;
        return null;
      case 'voter_walk_share':
        _shares['${p['p_branch_id']}/${p['p_part_id']}'] = (p['p_shares'] as Map?)?.cast<String, int>();
        return null;
      case 'voter_family_apply':
        final id = p['p_voter_id'] as String;
        final people = _peopleOf(id);
        final house = people?.houses.values.where((l) => l.any((v) => v['id'] == id)).firstOrNull;
        const lean = {
          'ours': 'supporter', 'can_win': 'leaning_us', 'neutral': 'undecided',
          'other': 'leaning_away', 'udf': 'opposed', 'bjp': 'opposed',
        };
        for (final raw in house ?? const <Map<String, dynamic>>[]) {
          final v = _noted(raw);
          final side = p['p_side'] ?? v['side'];
          _notes[v['id'] as String] = {
            'p_side': side, 'p_leaning': lean[side], 'p_community': p['p_community'] ?? v['community'],
            'p_status': v['status'], 'p_needs': v['needs'], 'p_phone': v['phone'], 'p_employment': v['employment'],
            'p_remark': v['remark'],
            'p_life': {for (final k in const ['status_on', 'status_place', 'vote_plan', 'born_on', 'wedding_on']) k: v[k]},
          };
        }
        return null;
      case 'voter_today':
        return _today();
      case 'voter_recent_updates':
        return _recent(p['p_limit'] as int? ?? 30);
      case 'voter_life_events':
        return _events();
      case 'voter_branch_overview':
        return _slices(p['p_local_body_id'] as String?);
      case 'branch_booth_choices':
        return _choices(p['p_branch'] as String, p['p_search'] as String?);
      case 'branch_booth_pick':
        return _pick(p['p_branch'] as String, p['p_part'] as String);
      case 'branch_booth_drop':
        return _drop(p['p_branch'] as String, p['p_part'] as String);
      case 'booth_split':
        return _split(p['p_part'] as String);
      case 'voter_branch_options':
        return _branchOptions();
      case 'voter_branch_houses':
        return _branchHouses(p);
      case 'voter_branch_set_houses':
        return _giveHouses((p['p_family_ids'] as List).cast<String>(), p['p_branch_id'] as String?);
      case 'voter_family_move':
        return _familyMove((p['p_voter_ids'] as List).cast<String>(), p['p_household_id'] as String);
      case 'voter_family_new':
        return _familyNew((p['p_voter_ids'] as List).cast<String>(), p['p_label'] as String?);
      case 'voter_family_update':
        final id = p['p_household_id'] as String;
        final label = (p['p_label'] as String? ?? '').trim();
        if (label.isNotEmpty) _houseNames[id] = label;
        _houseChecked.add(id);
        _rearrange(id);
        return null;
      case 'voter_family_suggestions':
        return _familySuggestions(p['p_household_id'] as String);
      case 'voter_tharavad_link':
        return _linkHouses((p['p_household_ids'] as List).cast<String>());
      case 'voter_tharavad_unlink':
        _kin.remove(p['p_household_id']);
        _keepPicks();
        return null;
      case 'voter_tharavad':
        return _tharavad(p['p_tharavad_id'] as String);
      case 'branch_voter_admin_list':
        return _adminList();
      case 'access_give':
        for (final id in p['p_places'] as List? ?? const []) {
          _admins['$id'] = (p['p_member'] as String?, DateTime.now());
        }
        return null;
      case 'access_remove':
        _admins['${p['p_id']}'.replaceFirst('demo-grant:', '')] = (null, DateTime.now());
        return null;
      case 'booth_secretary_list':
        return _secretaryList();
      case 'booth_secretary_set':
        _secretaries[p['p_part'] as String] = p['p_member'] as String?;
        return null;
      case 'booth_secretary_remove':
        _secretaries[p['p_part'] as String] = null;
        return null;
      case 'booth_poll':
        return _poll(p);
      case 'voter_mark_voted':
        final id = p['p_voter_id'] as String;
        p['p_voted'] == true ? _voted[id] = DateTime.now() : _voted.remove(id);
        return null;
      case 'voter_overview_wards' || 'voter_crowded_houses':
        return const <Map<String, dynamic>>[];
    }
    // Everything else would change something.
    throw _noChange;
  }

  // ----------------------------------------------------------- big picture

  /// Kerala's picture for the State Committee, made from the demo booths.
  /// What the booths do not carry (community, job, age groups, booth work)
  /// is spread from fixed shares, the same each time.
  Map<String, dynamic> _bigPicture() {
    int sum(int Function(_Booth) f) => _mine.fold(0, (a, b) => a + f(b));
    final total = sum((b) => b.total);
    final women = sum((b) => b.women);
    final updated = sum((b) => b.updated);
    final ours = sum((b) => b.supporter);
    final canWin = sum((b) => b.leaningUs);
    final neutral = sum((b) => b.undecided);
    final other = sum((b) => b.leaningAway);
    final opposed = sum((b) => b.opposed);
    final udf = sum((b) => b.udf);
    final bjp = opposed - udf;
    final noted = ours + canWin + neutral + other + opposed;
    int of(int n, double share) => (n * share).round();

    final told = of(updated, 0.82);
    final community = {
      'hindu': of(told, 0.52), 'muslim': of(told, 0.27), 'christian': of(told, 0.17),
      'other': of(told, 0.01), 'not_told': of(told, 0.03),
    };
    final jobsNoted = of(updated, 0.74);
    const jobShares = {
      'govt': 0.07, 'private': 0.16, 'daily_wage': 0.21, 'gulf': 0.09, 'farmer': 0.08, 'fishing': 0.03,
      'business': 0.06, 'homemaker': 0.15, 'student': 0.07, 'retired': 0.05, 'no_job': 0.03,
    };
    final job = {for (final e in jobShares.entries) e.key: of(jobsNoted, e.value)};
    final week = sum((b) => b.week);
    final now = DateTime.now();
    final monday = DateTime(now.year, now.month, now.day - (now.weekday - 1));
    const ramp = [0.34, 0.41, 0.47, 0.58, 0.66, 0.74, 0.88, 1.0];
    final booths = _mine.length;
    final picked = of(booths, 0.83);

    final byDistrict = <String, List<_Booth>>{};
    for (final b in _mine) {
      byDistrict.putIfAbsent(b.districtName, () => []).add(b);
    }
    return {
      'voters': total,
      'houses': sum((b) => b.households),
      'visited': updated,
      'side': {
        'ours': ours, 'can_win': canWin, 'neutral': neutral, 'udf': udf, 'bjp': bjp, 'other': other,
        'none': total - noted,
      },
      'gender': {'male': total - women, 'female': women, 'third_gender': of(total, 0.0001)},
      'age': {
        '18-25': of(total, 0.13), '26-40': of(total, 0.30), '41-55': of(total, 0.27),
        '56-70': of(total, 0.20), '71+': of(total, 0.10),
      },
      'community': {...community, 'none': total - community.values.fold(0, (a, b) => a + b)},
      'job': {...job, 'other': of(jobsNoted, 0.02), 'none': total - jobsNoted},
      'polling': {
        'will_vote': of(ours + canWin, 0.81),
        'transport': sum((b) => b.transport),
        'home_vote': sum((b) => b.homeVote),
        'abroad_coming': of(sum((b) => b.abroad), 0.34),
        'died': sum((b) => b.died),
        'visit_again': sum((b) => b.followUp),
      },
      'weeks': [
        for (final (i, k) in ramp.indexed)
          {
            'start': monday.subtract(Duration(days: 7 * (ramp.length - 1 - i))).toIso8601String().substring(0, 10),
            'visits': (week * k).round() + (i == ramp.length - 1 ? _fresh : 0),
          },
      ],
      'booths': {
        'total': booths, 'picked': picked, 'shared': 0, 'to_settle': 0,
        'with_secretary': of(booths, 0.58), 'no_branch_voters': of(total, 0.12),
      },
      'branches': {
        'started': of(booths, 0.9), 'active_week': _mine.where((b) => b.week > 0).length,
        'voter_admins': of(booths, 0.41),
      },
      'districts': [
        for (final e in byDistrict.entries)
          {
            'id': e.value.first.ac.districtId, 'name': e.key,
            'voters': e.value.fold(0, (a, b) => a + b.total),
            'visited': e.value.fold(0, (a, b) => a + b.updated),
            'ours': e.value.fold(0, (a, b) => a + b.supporter),
            'can_win': e.value.fold(0, (a, b) => a + b.leaningUs),
            'noted': e.value.fold(0, (a, b) => a + b.supporter + b.leaningUs + b.undecided + b.leaningAway + b.opposed),
            'booths': e.value.length,
          },
      ],
    };
  }

  // ---------------------------------------------------------------- booths

  // Made once Kerala's places are loaded: made earlier (a page opened right
  // after the app starts) they would stay empty.
  List<_Booth> _all = const [];
  Map<String, _Booth> _byId = const {};
  List<_Booth> _checked = const [];

  /// The booths of the person signed in, and their committee (null for the
  /// State, and for those who have places and not a committee).
  List<_Booth> _mine = const [];
  _Node? _home;
  String? _mineFor;

  void _findMine() {
    final me = OrgSession.instance.memberId;
    final geo = GeoRepository.instance;
    final access = geo.voterAccess;
    final key = '$me|${access.level}|${access.adminBranches.length}|${access.booths.length}|${geo.roles.length}';
    if (_mineFor == key || _all.isEmpty) return;
    _mineFor = key;
    for (final m in [
      _notes, _nodes, _cache, _picks, _given, _movedTo, _houseNames, _kin, _admins, _secretaries, _voted, _went, _holds, _shares,
    ]) {
      m.clear();
    }
    _houseChecked.clear();
    _home = null;
    final repo = OrgRepository.instance;
    if (repo.isStateOffice(me)) {
      _mine = _all;
    } else {
      final seat = me == null
          ? null
          : repo.seatsOf(me).where((s) => s.role == CommitteeRole.secretary && s.unit.level.name == access.level).firstOrNull;
      if (access.secretary && seat != null) {
        final home = _nodeOf(seat.unit.id);
        _home = home;
        _mine = home?.booths ?? const [];
      } else {
        // A real booth stands for the demo booth with its number.
        for (final b in access.booths) {
          final d = _byId['demo-${b.acNumber}-${b.partNumber}'] ??
              _all.where((x) => x.ac.number == b.acNumber).firstOrNull;
          if (d != null) _byId[b.id] = d;
        }
        final acs = {for (final x in geo.roles) if (x.acId != null) x.acId!};
        final bodies = {for (final x in geo.roles) if (x.localBodyId != null) x.localBodyId!};
        _mine = {
          for (final a in access.adminBranches) ...?_nodeOf(a.id)?.booths,
          for (final b in access.booths) if (_byId[b.id] case final d?) d,
          if (acs.isNotEmpty || bodies.isNotEmpty)
            for (final b in _all) if (acs.contains(b.ac.id) || bodies.contains(b.body?.id)) b,
        }.toList();
      }
    }
    // A small area may have none of its own to check: there it gets a few.
    if (_mine.isNotEmpty && _mine.length <= 24 && !_mine.any((b) => b.dups > 0)) {
      _mine.first
        ..dups = 2
        ..flags = 1;
      _cache.remove(_mine.first.id);
    }
    _checked = [for (final b in _mine) if (b.dups > 0 && _held(b)) b];
  }

  /// A committee in the demo tree, by going down to it from the State. One the
  /// tree has no room for takes a share of the booths of the one above it.
  _Node? _nodeOf(String unitId) {
    final repo = OrgRepository.instance;
    final path = <OrgUnit>[];
    for (String? id = unitId; id != null && repo.hasUnit(id); id = path.last.parentId) {
      path.add(repo.unit(id));
    }
    var node = _rootNode();
    for (final u in path.reversed) {
      if (u.id == node.id) continue;
      final under = _open(node);
      var next = under.where((n) => n.id == u.id).firstOrNull;
      if (next == null || next.booths.isEmpty) {
        final above = node.booths.isEmpty ? _all : node.booths;
        final at = u.id.codeUnits.fold<int>(0, (a, c) => (a * 31 + c) & 0xffff) % above.length;
        final many = switch (u.level) {
          OrgLevel.branch => 1,
          OrgLevel.local => 16,
          _ => 160,
        };
        next = _Node(u.id, u.name, u.level, above.skip(math.min(at, math.max(0, above.length - many))).take(many).toList());
        node.under = [for (final n in under) if (n.id != u.id) n, next];
        _nodes[u.id] = next;
      }
      node = next;
    }
    return node.id == unitId ? node : null;
  }

  // ------------------------------------------------------- one's own work

  bool _touched(_Booth b) => _notes.keys.any((k) => k.startsWith('dv:${b.ac.number}-${b.number}:'));

  /// Houses given away or people moved to another house in this booth.
  bool _edited(_Booth b) {
    final key = '${b.ac.number}-${b.number}:';
    return _given.keys.any((k) => k.startsWith('dh:$key')) || _movedTo.keys.any((k) => k.startsWith('dv:$key'));
  }

  /// A booth's numbers with what was noted and changed in the demo.
  Map<String, dynamic> _overviewOf(_Booth b) {
    if (!_edited(b) && (_notes.isEmpty || !_touched(b))) return b.overview;
    final people = _people(b);
    final v = [for (final raw in people.voters) _noted(raw)];
    int n(bool Function(Map<String, dynamic>) f) => v.where(f).length;
    return {
      ...b.overview,
      'total': v.length,
      'men': n((x) => x['gender'] == 'male'),
      'women': n((x) => x['gender'] == 'female'),
      'first_time': n((x) => (x['age'] as int) <= 21),
      'seniors': n((x) => (x['age'] as int) >= 60),
      'households': people.houses.length,
      'updated': n((x) => x['updated_at'] != null),
      for (final l in const ['supporter', 'leaning_us', 'undecided', 'leaning_away', 'opposed'])
        l: n((x) => x['leaning'] == l),
      for (final s in const ['udf', 'bjp']) s: n((x) => x['side'] == s),
      for (final st in const ['abroad', 'away', 'shifted', 'married', 'died']) st: n((x) => x['status'] == st),
      for (final nd in const ['transport', 'home_vote', 'correction', 'follow_up'])
        nd: n((x) => (x['needs'] as List? ?? const []).contains(nd)),
    };
  }

  // ------------------------------------------------- booths, admins, polling

  /// The booths a branch picked, each with everyone in it. This and the changes
  /// below are kept on this phone, so that a restart does not lose them.
  final Map<String, List<_Pick>> _picks = {};

  /// House -> the other branch it was given to.
  final Map<String, String> _given = {};

  /// Voter -> the house someone moved them to, and the names given to houses.
  final Map<String, String> _movedTo = {};
  final Map<String, String> _houseNames = {};
  final Set<String> _houseChecked = {};

  /// House -> its family, for houses of one family name.
  final Map<String, String> _kin = {};
  final Map<String, (String?, DateTime)> _admins = {};
  final Map<String, String?> _secretaries = {};
  final Map<String, DateTime> _voted = {};

  static const _streetNames = ['School Road', 'Library Road', 'Market Road', 'Canal Road'];

  /// What a branch has: at first the booths of its place in the tree.
  List<_Pick> _picksOf(String branch) => _picks.putIfAbsent(
      branch, () => [for (final b in _nodeOf(branch)?.booths ?? const <_Booth>[]) _Pick(b.id, first: true)]);

  String get _picksKey => 'demo_booth_picks/${OrgSession.instance.memberId}';
  String? _picksRead;

  /// Once for each person signed in, before the first answer.
  Future<void> _readPicks() async {
    if (_picksRead == _mineFor || OrgSession.instance.memberId == null) return;
    _picksRead = _mineFor;
    try {
      await _readKept();
    } catch (e) {
      debugPrint('demo picks: $e');
    }
    if (_home?.level == OrgLevel.branch) {
      _picksOf(_home!.id);
      _giveSample();
      _applyPicks();
    }
  }

  Future<void> _readKept() async {
    final raw = (await SharedPreferences.getInstance()).getString(_picksKey);
    if (raw == null) return;
    final j = jsonDecode(raw) as Map;
    for (final (name, into) in [('given', _given), ('moved', _movedTo), ('names', _houseNames), ('kin', _kin)]) {
      into.addAll((j[name] as Map? ?? const {}).cast<String, String>());
    }
    _houseChecked.addAll((j['checked'] as List? ?? const []).cast<String>());
    _cache.clear();
    final branch = _home?.level == OrgLevel.branch ? _home!.id : null;
    if (branch == null || j['branch'] != branch) return;
    _picks[branch] = [
      for (final x in j['picks'] as List)
        // Not the booths of other branches that an older build could share.
        if (_byId[(x as Map)['booth']] case final b? when x['first'] == true || !_taken(b))
          _Pick(b.id, first: x['first'] == true),
    ];
  }

  /// A made-up example: another branch gave one house of three voters in its
  /// booth to the branch signed in.
  void _giveSample() {
    final home = _home!;
    if (_given.values.contains(home.id) || home.booths.isEmpty) return;
    final at = home.booths.first;
    final repo = OrgRepository.instance;
    final names = {for (final u in repo.unitsAt(OrgLevel.branch)) if (u.id != home.id) u.name};
    final near = [for (final b in _all) if (b.ac.number == at.ac.number && _taken(b) && !_held(b)) b]
      ..sort((a, b) {
        // A branch that is in the app first, then the nearest booth.
        final x = names.contains(_holder(a)?.$2), y = names.contains(_holder(b)?.$2);
        return x != y ? (x ? -1 : 1) : (a.number - at.number).abs().compareTo((b.number - at.number).abs());
      });
    for (final b in near.take(5)) {
      final house = _arranged(b).houses.entries.where((e) => e.value.length == 3).firstOrNull;
      if (house == null) continue;
      _given[house.key] = home.id;
      _cache.remove(b.id);
      return;
    }
  }

  /// The branch signed in has this booth, not only a few people in it. True
  /// for everyone who is not of one branch.
  bool _held(_Booth b) =>
      _home?.level != OrgLevel.branch || (_picks[_home!.id] ?? const <_Pick>[]).any((x) => x.booth == b.id);

  void _keepPicks() {
    final branch = _home?.level == OrgLevel.branch ? _home!.id : null;
    final text = jsonEncode({
      'branch': branch,
      'picks': [
        for (final x in _picks[branch] ?? const <_Pick>[]) {'booth': x.booth, 'first': x.first},
      ],
      'given': _given, 'moved': _movedTo, 'names': _houseNames, 'kin': _kin, 'checked': _houseChecked.toList(),
    });
    SharedPreferences.getInstance().then((p) => p.setString(_picksKey, text)).ignore();
  }

  String _branchName(String id) {
    final repo = OrgRepository.instance;
    return _nodes[id]?.name ?? (repo.hasUnit(id) ? repo.unit(id).name : '');
  }

  /// Two booths in three have another, made-up branch already.
  static bool _taken(_Booth b) => b.number % 3 != 0;

  /// The one branch that has the booth.
  (String, String)? _holder(_Booth b) {
    for (final e in _picks.entries) {
      if (e.value.any((x) => x.booth == b.id)) return (e.key, _branchName(e.key));
    }
    if (!_taken(b)) return null;
    // In the full Kochi demo a booth has the branch named after its place.
    final name = b.spot?.branchName(b.nth) ?? _places[b.number % _places.length];
    return ('demo-branch-${b.id}', '$name Branch');
  }

  /// After a pick: the branch's voters are those of its booths.
  void _applyPicks() {
    for (final e in _picks.entries) {
      final old = _nodes[e.key];
      if (old == null) continue;
      final booths = {
        for (final x in e.value) if (_byId[x.booth] case final b?) b,
        // And those where another branch gave it a few people.
        for (final g in _given.entries)
          if (g.value == e.key)
            if (_byId['demo-${g.key.split(':')[1]}'] case final b?) b,
      }.toList();
      final node = _Node(old.id, old.name, old.level, booths);
      _nodes[old.id] = node;
      if (_home?.id == old.id) {
        _home = node;
        _mine = booths;
      } else if (_home?.under case final under?) {
        _home!.under = [for (final n in under) n.id == node.id ? node : n];
      }
    }
    _checked = [for (final b in _mine) if (b.dups > 0 && _held(b)) b];
  }

  Future<List<Map<String, dynamic>>> _choices(String branch, String? search) async {
    final picks = _picksOf(branch);
    final mine = [for (final x in picks) if (_byId[x.booth] case final b?) b];
    final q = (search ?? '').trim().toLowerCase();
    final at = mine.firstOrNull ?? _mine.firstOrNull ?? _all.first;
    final near = q.isEmpty
        ? ([for (final b in _all) if (b.ac.number == at.ac.number) b]
              ..sort((a, b) => (a.number - at.number).abs().compareTo((b.number - at.number).abs())))
            .take(16)
            .followedBy([for (final b in _mine) if (!_held(b)) b])
            .toSet()
        : [
            for (final b in _all)
              if (b.districtName == at.districtName && ('${b.number}' == q || b.station.toLowerCase().contains(q))) b,
          ].take(16);
    final list = [...mine, for (final b in near.toList()..sort((a, b) => a.number.compareTo(b.number))) if (!mine.contains(b)) b];
    return [
      for (final b in list)
        () {
          final own = mine.contains(b);
          final holder = _holder(b);
          return {
            'part_id': b.id, 'part_number': b.number, 'ac_number': b.ac.number, 'station': b.station,
            'local_body': b.body?.name, 'mine': own, 'voters': b.total, 'houses': b.households,
            'my_voters': own ? b.total - _givenIn(b).values.fold(0, (a, h) => a + h.voters) : _givenIn(b)[branch]?.voters ?? 0,
            'others': [if (!own && holder != null) {'id': holder.$1, 'name': holder.$2}],
          };
        }(),
    ];
  }

  Map<String, dynamic> _pick(String branch, String part) {
    final b = _byId[part];
    if (b == null) throw _noChange;
    final l = _picksOf(branch);
    if (!l.any((x) => x.booth == b.id)) {
      if (_holder(b) case final h?) {
        throw PostgrestException(
            message: 'This booth is already with ${h.$2}. Its secretary can give you the houses that are yours.');
      }
      l.add(_Pick(b.id, first: false));
    }
    _applyPicks();
    _keepPicks();
    return {'to_settle': 0, 'shared': false};
  }

  void _drop(String branch, String part) {
    final id = _byId[part]?.id;
    _picksOf(branch).removeWhere((x) => x.booth == id);
    _applyPicks();
    _keepPicks();
  }

  // --------------------------------------- houses of another branch, families

  /// Everyone in the booth, also those in houses given to another branch.
  _People _everyone(_Booth b) => _givenIn(b).isEmpty && _held(b) ? _people(b) : _arranged(b);

  /// The houses of a booth given away: branch -> how many.
  Map<String, ({int voters, int houses})> _givenIn(_Booth b) {
    final key = 'dh:${b.ac.number}-${b.number}:';
    final ids = [for (final id in _given.keys) if (id.startsWith(key)) id];
    if (ids.isEmpty) return const {};
    final houses = _arranged(b).houses;
    final out = <String, ({int voters, int houses})>{};
    for (final id in ids) {
      final n = houses[id]?.length ?? 0;
      if (n == 0) continue;
      final was = out[_given[id]!] ?? (voters: 0, houses: 0);
      out[_given[id]!] = (voters: was.voters + n, houses: was.houses + 1);
    }
    return out;
  }

  /// The made-up people with the changes made by hand.
  _People _arranged(_Booth b) => _People(b)..rearrange(_movedTo, _houseNames);

  void _rearrange(String id) {
    if (_byId['demo-${id.split(':').elementAtOrNull(1)}'] case final b?) _cache.remove(b.id);
    _keepPicks();
  }

  bool _leads(_Booth b) {
    final access = GeoRepository.instance.voterAccess;
    return access.pickBranches.any((x) => _picksOf(x.id).any((k) => k.booth == b.id)) ||
        access.booths.any((x) => _byId[x.id]?.id == b.id) ||
        OrgRepository.instance.isStateOffice(OrgSession.instance.memberId);
  }

  /// The branches of the same area, the same local committee first.
  List<Map<String, dynamic>> _branchOptions() {
    final repo = OrgRepository.instance;
    final all = repo.unitsAt(OrgLevel.branch);
    final home = _home != null && repo.hasUnit(_home!.id) ? repo.unit(_home!.id) : null;
    String local(OrgUnit u) => u.parentId != null && repo.hasUnit(u.parentId!) ? repo.unit(u.parentId!).name : '';
    final rows = [
      for (final u in all)
        if (home == null || repo.pathTo(u.id).any((x) => x.level == OrgLevel.district && repo.pathTo(home.id).any((y) => y.id == x.id)))
          (near: u.parentId == home?.parentId, local: local(u), unit: u),
    ]..sort((a, b) => a.near != b.near
        ? (a.near ? -1 : 1)
        : a.local != b.local
            ? a.local.compareTo(b.local)
            : a.unit.name.compareTo(b.unit.name));
    return [
      for (final r in rows) {'id': r.unit.id, 'name': r.unit.name, 'local_name': r.local, 'voters': 0},
    ];
  }

  List<Map<String, dynamic>> _branchHouses(Map<String, dynamic> p) {
    final b = _byId[p['p_part_id']];
    if (b == null) return const [];
    final holder = _holder(b);
    final q = (p['p_search'] as String? ?? '').trim().toLowerCase();
    final show = p['p_show'] as String?;
    final rows = <Map<String, dynamic>>[];
    for (final e in _everyone(b).houses.entries) {
      final given = _given[e.key];
      if (show == 'given' && given == null || show == 'check' || show == 'none' && holder != null) continue;
      if (q.isNotEmpty &&
          !e.value.any((v) =>
              '${v['serial_no']}' == q ||
              '${v['name_ml']} ${v['name_en']} ${v['household_label']}'.toLowerCase().contains(q))) {
        continue;
      }
      rows.add({
        'family_id': e.key, 'label_ml': e.value.first['household_label'],
        'member_names': e.value.take(3).map((v) => v['name_ml']).join(', '), 'members': e.value.length, 'numbered': true,
        'branch_id': given ?? holder?.$1, 'branch_name': given == null ? holder?.$2 : _branchName(given),
        'source': given == null ? 'booth' : 'hand',
      });
    }
    return [
      for (final r in rows.skip(p['p_offset'] as int? ?? 0).take(p['p_limit'] as int? ?? 100)) {...r, 'total_count': rows.length},
    ];
  }

  int _giveHouses(List<String> ids, String? branch) {
    for (final id in ids) {
      final b = _byId['demo-${id.split(':').elementAtOrNull(1)}'];
      if (b == null || !_leads(b)) throw _noChange;
      branch == null || branch == _holder(b)?.$1 ? _given.remove(id) : _given[id] = branch;
      _rearrange(id);
    }
    return ids.length;
  }

  String _familyMove(List<String> voters, String house) {
    final people = _peopleOf(voters.first);
    if (people == null || !people.houses.containsKey(house)) {
      throw const PostgrestException(message: 'That family is in a different booth.');
    }
    final old = {for (final v in people.voters) if (voters.contains(v['id'])) v['household_id'] as String}..remove(house);
    for (final id in voters) {
      _movedTo[id] = house;
    }
    _houseChecked.addAll([house, ...old]);
    _rearrange(house);
    return house;
  }

  String _familyNew(List<String> voters, String? label) {
    final people = _peopleOf(voters.first);
    if (people == null) throw _noChange;
    final id = 'dh:${voters.first.split(':')[1]}:n${DateTime.now().millisecondsSinceEpoch}';
    final first = people.voters.firstWhere((v) => v['id'] == voters.first);
    // A house given to another branch stays there with the people taken out of it.
    if (_given[first['household_id']] case final g?) _given[id] = g;
    _houseNames[id] = (label ?? '').trim().isEmpty ? first['house_raw'] as String : label!.trim();
    _houseChecked.addAll([id, for (final v in people.voters) if (voters.contains(v['id'])) v['household_id'] as String]);
    for (final v in voters) {
      _movedTo[v] = id;
    }
    _rearrange(id);
    return id;
  }

  /// People of other houses with the same house name.
  List<Map<String, dynamic>> _familySuggestions(String house) {
    final people = _peopleOf(house);
    String name(Object? label) => '$label'.replaceFirst(RegExp(r'^[\d/ ]+'), '');
    final mine = name(people?.houses[house]?.first['household_label']);
    return [
      for (final e in people?.houses.entries ?? const <MapEntry<String, List<Map<String, dynamic>>>>[])
        if (e.key != house && name(e.value.first['household_label']) == mine)
          for (final v in e.value)
            {...v, 'household_members': e.value.length, 'household_is_guess': true, 'reason': 'house'},
    ].take(12).toList();
  }

  String _linkHouses(List<String> ids) {
    final id = ids.map((x) => _kin[x]).whereType<String>().firstOrNull ?? 'dk:${ids.first}';
    final old = {for (final x in ids) if (_kin[x] case final k?) k};
    _kin.updateAll((_, k) => old.contains(k) ? id : k);
    for (final x in ids) {
      _kin[x] = id;
      _houseChecked.add(x);
    }
    _keepPicks();
    return id;
  }

  Map<String, dynamic> _tharavad(String id) => {
        'id': id, 'name': '', 'note': '',
        'families': [
          for (final e in _kin.entries)
            if (e.value == id && (_peopleOf(e.key)?.houses.containsKey(e.key) ?? false)) _brief(e.key),
        ],
      };

  /// One family in a line, for the pages that link families.
  Map<String, dynamic> _brief(String id) {
    final h = _householdRow(id);
    return {
      'id': h['id'], 'part_id': h['ac_part_id'], 'part_number': h['part_number'], 'label': h['label_ml'],
      'is_checked': h['is_guess'] != true, 'members': h['members'], 'names': h['member_names'],
      'with_us': h['with_us'], 'undecided': h['undecided'], 'against': h['against'], 'updated': h['updated'],
      'tharavad_id': h['tharavad_id'],
    };
  }

  Map<String, dynamic>? _split(String part) {
    final b = _byId[part];
    if (b == null) return null;
    final canPick = {for (final x in GeoRepository.instance.voterAccess.pickBranches) x.id};
    for (final id in canPick) {
      _picksOf(id);
    }
    final holder = _holder(b);
    final given = _givenIn(b);
    final voters = b.total - given.values.fold(0, (a, g) => a + g.voters);
    final houses = _everyone(b).houses.length;
    final ours = houses - given.values.fold(0, (a, g) => a + g.houses);
    return {
      'part_id': b.id, 'part_number': b.number, 'station': b.station, 'local_body': b.body?.name,
      'can_give': _leads(b), 'can_link': false, 'secretary': _secretaryName(b), 'voters': b.total, 'houses': houses,
      'no_branch': holder == null ? ours : 0, 'no_branch_voters': holder == null ? voters : 0,
      'branches': [
        if (holder != null)
          {'id': holder.$1, 'name': holder.$2, 'can_pick': canPick.contains(holder.$1), 'voters': voters, 'houses': ours},
      ],
      'given': [
        for (final e in given.entries)
          {'id': e.key, 'name': _branchName(e.key), 'voters': e.value.voters, 'houses': e.value.houses},
      ],
    };
  }

  /// Each branch's one voter admin. Until chosen, a member of the branch.
  List<Map<String, dynamic>> _adminList() {
    final repo = OrgRepository.instance;
    final home = _home;
    if (home == null || home.level != OrgLevel.branch) return const [];
    if (!_admins.containsKey(home.id)) {
      final me = OrgSession.instance.memberId;
      final first = repo.hasUnit(home.id)
          ? repo.peopleWithin(home.id).where((m) => m.isActive && m.id != me && m.id != _kochiSecretary).firstOrNull
          : null;
      _admins[home.id] = (first?.id, DateTime.now().subtract(const Duration(days: 24)));
    }
    final (id, since) = _admins[home.id]!;
    final known = id != null && repo.knowsMember(id);
    return [
      {
        'branch_id': home.id, 'branch_name': home.name, 'grant_id': known ? 'demo-grant:${home.id}' : null,
        'member_id': known ? id : null, 'member_name': known ? repo.member(id).name : null,
        'since': known ? since.toIso8601String() : null,
        'updated': known && DateTime.now().difference(since).inDays > 1 ? _mine.where(_held).fold(0, (a, b) => a + b.updated) ~/ 3 : 0,
      },
    ];
  }

  /// P. Shaji (9000000006), who can sign in as the booth secretary of booth 28
  /// of 80 Kochi. Chosen on the dev database too.
  static const _kochiSecretary = '6637d843-ed73-12ce-117f-ee5e9a29b1c5';

  static bool _hasKochiSecretary(_Booth b) =>
      b.ac.number == 80 && b.number == 28 && OrgRepository.instance.knowsMember(_kochiSecretary);

  String? _secretaryName(_Booth b) {
    final repo = OrgRepository.instance;
    if (_secretaries.containsKey(b.id)) {
      final id = _secretaries[b.id];
      return id != null && repo.knowsMember(id) ? repo.member(id).name : null;
    }
    if (_hasKochiSecretary(b)) return repo.member(_kochiSecretary).name;
    return b.number % 4 == 0 ? null : _workerNames[b.number % _workerNames.length];
  }

  /// The booths a branch picked, about two in three with a secretary.
  List<Map<String, dynamic>> _secretaryList() {
    final home = _home;
    if (home == null || home.level != OrgLevel.branch) return const [];
    final repo = OrgRepository.instance;
    final people = repo.hasUnit(home.id) ? [for (final m in repo.peopleWithin(home.id)) if (m.isActive) m] : const <Member>[];
    final out = <Map<String, dynamic>>[];
    for (final n in [home]) {
      for (final b in n.booths.where(_held)) {
        if (!_secretaries.containsKey(b.id)) {
          _secretaries[b.id] = _hasKochiSecretary(b) ? _kochiSecretary : people.isEmpty || out.length % 3 == 2 ? null : people[out.length % people.length].id;
        }
        final id = _secretaries[b.id];
        final has = id != null && repo.knowsMember(id);
        out.add({
          'part_id': b.id, 'ac_number': b.ac.number, 'ac_name': b.ac.name, 'part_number': b.number, 'station': b.station,
          'local_id': home.id, 'voters': b.total, 'visited': _overviewOf(b)['updated'], 'branches': n.name,
          'member_id': has ? id : null, 'member_name': has ? repo.member(id).name : null, 'member_branch': n.name,
        });
      }
    }
    return out;
  }

  /// Polling day: nobody has voted until it is ticked.
  Map<String, dynamic> _poll(Map<String, dynamic> p) {
    final b = _byId[p['p_part']];
    final canMark = GeoRepository.instance.canUpdateVoters;
    final seen = b == null ? const <Map<String, dynamic>>[] : [for (final v in _people(b).voters) _noted(v)];
    int n(String? side, bool votedOnly) => seen
        .where((v) => (side == null || v['side'] == side) && (!votedOnly || _voted.containsKey(v['id'])))
        .length;
    final show = p['p_show'] as String? ?? 'ours';
    final want = p['p_voted'] as bool?;
    final q = (p['p_search'] as String? ?? '').trim().toLowerCase();
    final found = [
      for (final v in seen)
        if ((show == 'all' || v['side'] == show) &&
            (want == null || _voted.containsKey(v['id']) == want) &&
            (q.isEmpty ||
                '${v['serial_no']}' == q ||
                (int.tryParse(q) == null && '${v['name_ml']} ${v['name_en']} ${v['house_raw']}'.toLowerCase().contains(q))))
          v,
    ];
    return {
      'can_mark': canMark,
      'counts': {
        'voters': seen.length, 'voted': n(null, true), 'ours': n('ours', false), 'ours_voted': n('ours', true),
        'can_win': n('can_win', false), 'can_win_voted': n('can_win', true),
      },
      'total': found.length,
      'rows': [
        for (final v in found.skip(p['p_offset'] as int? ?? 0).take(p['p_limit'] as int? ?? 200))
          {
            'id': v['id'], 'serial_no': v['serial_no'], 'name': v['name_ml'], 'name_en': v['name_en'], 'house': v['house_raw'],
            'age': v['age'], 'gender': v['gender'], 'side': v['side'], 'voted_at': _voted[v['id']]?.toIso8601String(),
            'can_mark': canMark,
          },
      ],
    };
  }

  /// Voters first visited during the demo.
  int get _fresh => _notes.isEmpty
      ? 0
      : [
          for (final b in _near)
            if (_touched(b))
              for (final raw in _people(b).voters)
                if (raw['updated_at'] == null && _noted(raw)['updated_at'] != null) 1,
        ].length;

  /// Few enough booths to read house by house at once.
  List<_Booth> get _near => _mine.take(4).toList();

  /// Today's work, for those who visit houses.
  Map<String, dynamic>? _today() {
    if (!GeoRepository.instance.voterAccess.canUpdate) return null;
    final rows = [
      for (final b in _near)
        for (final id in _people(b).houses.keys) _householdRow(id),
    ];
    final visit = [for (final h in rows) if ((h['updated'] as int) < (h['members'] as int)) h];
    // A family somebody has started comes first, then the order of the roll.
    final begun = [for (final h in visit) if (h['updated'] != 0) h], fresh = [for (final h in visit) if (h['updated'] == 0) h];
    final again = [for (final h in rows) if (h['follow_up'] != 0) h];
    Map<String, dynamic> house(String list, Map<String, dynamic> h) => {
          'list': list, 'id': h['id'], 'label': h['label_ml'], 'part_id': h['ac_part_id'], 'part_number': h['part_number'],
          'members': h['members'], 'todo': (h['members'] as int) - (h['updated'] as int), 'names': h['member_names'],
        };
    final events = _events();
    final today = DateTime.now().toIso8601String().substring(0, 10);
    final kinds = <String, int>{};
    for (final e in events.where((e) => e['kind'] != 'death')) {
      kinds[e['kind'] as String] = (kinds[e['kind']] ?? 0) + 1;
    }
    return {
      'families': rows.length, 'visit': visit.length, 'again': again.length, 'match': 0,
      'dups': _checked.fold(0, (a, b) => a + b.dups), 'flags': _checked.fold(0, (a, b) => a + b.flags),
      'sees_events': true, 'events': kinds,
      'events_today': events.where((e) => e['on_date'] == today && e['kind'] != 'death').length,
      'done_by_me': _notes.length,
      'houses': [
        for (final h in [...begun, ...fresh].take(30)) house('visit', h),
        for (final h in again.take(30)) house('again', h),
      ],
    };
  }

  /// The last voters noted, newest first.
  List<Map<String, dynamic>> _recent(int limit) {
    final seen = [
      for (final b in _near)
        for (final raw in _people(b).voters)
          if (_noted(raw) case final v when v['updated_at'] != null) {...v, 'voter_id': v['id'], 'part_id': b.id},
    ]..sort((a, b) => '${b['updated_at']}'.compareTo('${a['updated_at']}'));
    return seen.take(limit).toList();
  }

  /// Birthdays, weddings and the like: a few in each booth, over this week.
  List<Map<String, dynamic>> _events() {
    final now = DateTime.now();
    final out = <Map<String, dynamic>>[];
    for (final b in _near.where(_held)) {
      final people = _people(b);
      final all = people.voters;
      if (all.isEmpty) continue;
      final r = math.Random(b.ac.number * 733 + b.number * 17 + now.day);
      for (final (kind, day) in const [
        ('birthday', 0), ('birthday', 1), ('anniversary', 2), ('birthday', 4), ('wedding', 5), ('anniversary', 6), ('death', -3),
      ]) {
        final v = all.skip(r.nextInt(all.length)).firstWhere(
              (v) => switch (kind) {
                'wedding' => (v['age'] as int) < 32,
                'anniversary' => (v['age'] as int) > 38,
                'death' => (v['age'] as int) > 68,
                _ => v['status'] != 'died',
              },
              orElse: () => all.first,
            );
        final age = v['age'] as int;
        out.add({
          'kind': kind,
          'on_date': DateTime(now.year, now.month, now.day + day).toIso8601String().substring(0, 10),
          'years': switch (kind) { 'birthday' => age + 1, 'anniversary' => age - 26, _ => null },
          'name': v['name_ml'], 'phone': null, 'off_roll': false, 'household_id': v['household_id'],
          'household_label': v['household_label'], 'part_id': b.id, 'part_number': b.number, 'branch_name': null,
        });
      }
    }
    return out..sort((a, b) => '${a['on_date']}'.compareTo('${b['on_date']}'));
  }

  /// The voters of each branch, for a branch or local committee.
  List<Map<String, dynamic>> _slices(String? body) {
    final home = _home;
    final branches = switch (home?.level) {
      OrgLevel.branch => [home!],
      OrgLevel.local => _open(home!),
      _ => [
          for (final a in GeoRepository.instance.voterAccess.adminBranches)
            if (_nodes[a.id] case final n?) n,
        ],
    };
    return [
      for (final n in branches)
        for (final b in n.booths)
          if (body == null || b.body?.id == body)
            if (_overviewOf(b) case final o)
              {
                'part_id': b.id, 'part_number': b.number, 'station_name': b.station, 'can_link': false, 'branch_id': n.id,
                'branch_name': n.name, 'voters': o['total'], 'families': o['households'], 'updated': o['updated'],
                'with_us': (o['supporter'] as int) + (o['leaning_us'] as int),
              },
    ];
  }

  Future<void> _ensureBooths() async {
    if (_all.isNotEmpty) return;
    final repo = GeoRepository.instance;
    if (!repo.loaded || repo.allConstituencies.isEmpty) {
      try {
        await repo.load();
      } catch (_) {
        // Answer with what there is; the next call tries again.
      }
    }
    final made = _makeBooths();
    if (made.isEmpty) return;
    _all = made;
    _byId = {for (final b in made) b.id: b};
    _nodes.clear();
    _mineFor = null;
  }

  static List<_Booth> _makeBooths() {
    final repo = GeoRepository.instance;
    final bodies = <String, List<GeoLocalBody>>{};
    for (final lb in repo.allLocalBodies) {
      for (final ac in repo.constituenciesOf(lb.id)) {
        bodies.putIfAbsent(ac.id, () => []).add(lb);
      }
    }
    final now = DateTime.now();
    final out = <_Booth>[];
    for (final ac in repo.allConstituencies) {
      final district = repo.districtOf(ac) ?? '';
      final key = fieldMapKey(district);
      // Each district moves at its own pace, so the map has colour.
      final dr = math.Random(key.codeUnits.fold<int>(7, (a, c) => (a * 31 + c) & 0xffffff));
      final districtPace = 0.06 + dr.nextDouble() * 0.66;
      // What the house visits find, made to look real: each constituency
      // starts from its real 2026 shares, our side a little up (the district's
      // mood, 3 to 8 points) and a little more because people are polite to
      // a party worker at the door. Kochi keeps its own spots below.
      final mood = 3 + dr.nextDouble() * 5;
      final abroad = const {'d-malappuram', 'd-kozhikode', 'd-kannur'}.contains(key) ? 0.08 : 0.035;
      final r = math.Random(ac.number * 7919);
      final acPace = (districtPace + (r.nextDouble() - 0.5) * 0.22).clamp(0.02, 0.92);
      final here = bodies[ac.id] ?? const <GeoLocalBody>[];
      final count = 150 + r.nextInt(42);
      final fr = math.Random(ac.number * 104729);
      final real = ac.number >= 1 && ac.number <= electionSeats.length ? electionSeats[ac.number - 1].shares : const [38.0, 47.0, 14.0];
      final local = (fr.nextDouble() - 0.5) * 8;
      // Supporters among those noted: our 2026 share, the mood, the local
      // swing, and the politeness that the prediction takes off again.
      final acWithUs = ((real[0] + mood + local + 3.25) / 100).clamp(0.12, 0.72);
      final acOpposed = ((real[1] + real[2] - mood - 4) / 100).clamp(0.08, 0.75);
      final bjpShare = real[1] + real[2] == 0 ? 0.2 : real[2] / (real[1] + real[2]);
      if (ac.number == 80 && here.length > 1) {
        // Kochi in full: its wards, both panchayats and their committees.
        var n = 0;
        for (final s in _kochi) {
          final body = here.where((x) => s.ward == null ? x.name == s.local : x.name.contains('Corporation')).firstOrNull;
          for (var k = 0; k < s.booths; k++) {
            out.add(_Booth(
              ac: ac,
              districtName: district,
              body: body,
              number: ++n,
              pace: (s.pace + (r.nextDouble() - 0.5) * 0.22).clamp(0.0, 0.97),
              withUs: s.withUs,
              bjpShare: bjpShare,
              abroadRate: abroad,
              r: r,
              now: now,
              spot: s,
              nth: k,
            ));
          }
        }
        continue;
      }
      for (var n = 1; n <= count; n++) {
        out.add(_Booth(
          ac: ac,
          districtName: district,
          body: here.isEmpty ? null : here[(n - 1) * here.length ~/ count],
          number: n,
          pace: (acPace + (r.nextDouble() - 0.5) * 0.3).clamp(0.0, 0.97),
          withUs: acWithUs,
          opposedShare: acOpposed,
          bjpShare: bjpShare,
          abroadRate: abroad,
          r: r,
          now: now,
        ));
      }
    }
    return out;
  }

  List<_Booth> _scope(Map<String, dynamic> p) {
    if (p['p_part_id'] case final String id) return [if (_byId[id] case final b?) b];
    if (p['p_branch_id'] case final String id) return _nodes[id]?.booths ?? const [];
    if (p['p_local_body_id'] case final String id) return [for (final b in _all) if (b.body?.id == id) b];
    return const [];
  }

  /// Vattiyoorkavu shows how a city constituency is listed by place.
  static const _placeNames = [
    ('Kinavoor', 'കിണവൂർ'),
    ('Pathirappally', 'പാതിരപ്പള്ളി'),
    ('Thekkeveedu', 'തെക്കേവീട്'),
    ('Kudappanakunnu', 'കുടപ്പനകുന്ന്'),
    ('Nalanchira', 'നാലാഞ്ചിറ'),
    ('Vazhayila', 'വഴയില'),
    ('Kachani', 'കാച്ചാണി'),
    ('Nettayam', 'നെട്ടയം'),
    ('Kodunganoor', 'കൊടുങ്ങാനൂർ'),
    ('Vattiyoorkavu', 'വട്ടിയൂർക്കാവ്'),
    ('Thirumala', 'തിരുമല'),
    ('Sasthamangalam', 'ശാസ്തമംഗലം'),
    ('Pangode', 'പാങ്ങോട്'),
    ('Kanjirampara', 'കാഞ്ഞിരംപാറ'),
    ('Kowdiar', 'കവടിയാർ'),
    ('Kesavadasapuram', 'കേശവദാസപുരം'),
    ('Kuravankonam', 'കുറവൻകോണം'),
    ('Nanthancode', 'നന്തൻകോട്'),
    ('Pattom', 'പട്ടം'),
    ('Kannammoola', 'കണ്ണമ്മൂല'),
  ];

  List<Map<String, dynamic>> _cityPlaces() {
    final booths = [for (final b in _all) if (b.ac.number == 133) b];
    final mine = {for (final b in _mine) b.id};
    return [
      for (final b in _mine)
        if (b.spot case final s? when s.ward != null)
          {'part_id': b.id, 'place_id': 'demo-place-80-${s.en}', 'name_en': s.en, 'name_ml': s.ml, 'also': const []},
      for (var i = 0; i < booths.length; i++)
        if (mine.contains(booths[i].id))
          if (_placeNames[i * _placeNames.length ~/ booths.length] case (final en, final ml))
            {'part_id': booths[i].id, 'place_id': 'demo-place-$en', 'name_en': en, 'name_ml': ml, 'also': const []},
    ];
  }

  List<Map<String, dynamic>> _workers() {
    final out = <Map<String, dynamic>>[];
    final now = DateTime.now();
    final byAc = <int, List<_Booth>>{};
    for (final b in _mine.where(_held)) {
      byAc.putIfAbsent(b.ac.number, () => []).add(b);
    }
    for (final e in byAc.entries) {
      final r = math.Random(e.key * 131);
      for (var w = 0; w < 8; w++) {
        for (var k = 0; k < 3; k++) {
          final b = e.value[r.nextInt(e.value.length)];
          if (b.updated == 0) continue;
          out.add({
            'member_name': _workerNames[(e.key * 5 + w * 3) % _workerNames.length],
            'part_id': b.id,
            'updated': b.updated ~/ 2,
            'today': b.week ~/ 12,
            'this_week': b.week ~/ 2,
            'last_at': now.subtract(Duration(minutes: 20 + r.nextInt(2800))).toIso8601String(),
          });
        }
      }
    }
    return out;
  }

  /// With what was noted on this phone, so a visit moves the list's top too.
  Map<String, dynamic> _summary(List<_Booth> booths) {
    final out = <String, dynamic>{};
    for (final b in booths) {
      final o = _overviewOf(b);
      for (final k in b.counts.keys) {
        out[k] = ((out[k] as int?) ?? 0) + (o[k] as int);
      }
    }
    return out;
  }

  // ------------------------------------------------------------- committees

  final Map<String, _Node> _nodes = {};

  _Node _rootNode() {
    final root = OrgRepository.instance.root;
    return _nodes.putIfAbsent(root.id, () => _Node(root.id, root.name, OrgLevel.state, _all));
  }

  /// The committees under this one, known by their id from then on.
  List<_Node> _open(_Node node) {
    final under = node.under ??= _under(node);
    for (final u in under) {
      _nodes[u.id] = u;
    }
    return under;
  }

  /// Null id: the person's own committee.
  Map<String, dynamic>? _tree(String? id) {
    final node = id == null ? _home ?? _rootNode() : _nodes[id];
    if (node == null) return null;
    final under = _open(node);
    return {
      'unit': node.json,
      'children': [for (final u in under) u.json],
    };
  }

  /// The real committees first; where the app has none yet, made-up ones, so
  /// that every level can be opened. One booth to a branch.
  static List<_Node> _under(_Node n) {
    final repo = OrgRepository.instance;
    final real = repo.hasUnit(n.id) ? repo.childrenOf(n.id) : const <OrgUnit>[];
    if (n.level == OrgLevel.branch) return const [];
    if (n.level == OrgLevel.state) {
      final by = <String, List<_Booth>>{};
      for (final b in n.booths) {
        by.putIfAbsent(fieldMapKey(b.districtName), () => []).add(b);
      }
      return [for (final u in real) _Node(u.id, u.name, OrgLevel.district, by[u.id] ?? const [])];
    }
    final level = OrgLevel.values[n.level.index + 1];
    final groups = <(String, List<_Booth>)>[];
    if (level == OrgLevel.branch) {
      for (final (i, b) in n.booths.indexed) {
        if (b.spot case final s?) {
          groups.add((s.branchName(b.nth), [b]));
          continue;
        }
        final again = i ~/ _places.length;
        groups.add(('${_places[i % _places.length]}${again == 0 ? '' : ' ${again + 1}'}', [b]));
      }
    } else {
      final by = <String, List<_Booth>>{};
      for (final b in n.booths) {
        by.putIfAbsent(level == OrgLevel.area ? b.ac.name : (b.spot?.local ?? b.body?.name ?? b.ac.name), () => [])
            .add(b);
      }
      for (final e in by.entries) {
        // A city is too much for one local committee.
        final size = level == OrgLevel.local && e.value.length > 24 && e.value.first.spot == null ? 16 : e.value.length;
        for (var i = 0; i < e.value.length; i += size) {
          groups.add((
            size == e.value.length ? e.key : '${e.key} ${i ~/ size + 1}',
            e.value.sublist(i, math.min(i + size, e.value.length)),
          ));
        }
      }
    }
    // A real committee takes the group with its name, or else the next free one.
    final of = <int, OrgUnit>{};
    final rest = <OrgUnit>[];
    for (final u in real) {
      final i = groups.indexWhere((g) => u.name.startsWith(g.$1));
      if (i >= 0 && !of.containsKey(i)) {
        of[i] = u;
      } else {
        rest.add(u);
      }
    }
    for (var i = 0; i < groups.length && rest.isNotEmpty; i++) {
      if (!of.containsKey(i)) of[i] = rest.removeAt(0);
    }
    return [
      for (final (i, g) in groups.indexed)
        if (of[i] case final u?)
          _Node(u.id, u.name, level, g.$2)
        else
          _Node('demo:${n.id}:$i', level == OrgLevel.branch ? '${g.$1} Branch' : '${g.$1} ${level.title}', level, g.$2),
      for (final u in rest) _Node(u.id, u.name, level, const []),
    ];
  }

  // ---------------------------------------------------------------- people

  final LinkedHashMap<String, _People> _cache = LinkedHashMap();

  /// What was noted during the demo, until it is switched off or closed.
  final Map<String, Map<String, dynamic>> _notes = {};

  _People _people(_Booth b) {
    var p = _cache.remove(b.id);
    if (p == null) {
      p = _arranged(b);
      // The branch that gave houses away no longer has them; the booth
      // secretary still has the whole booth.
      if (_home?.level == OrgLevel.branch) {
        final ours = {for (final e in _given.entries) if (e.value == _home!.id) e.key};
        final guest = !_held(b) && p.houses.keys.any(ours.contains);
        p.without(guest
            ? {for (final id in p.houses.keys) if (!ours.contains(id)) id}
            : {for (final e in _given.entries) if (e.value != _home!.id) e.key});
      }
    }
    _cache[b.id] = p;
    if (_cache.length > 30) _cache.remove(_cache.keys.first);
    return p;
  }

  /// 'dh:80-12:5' and 'dv:80-12:340' name their booth.
  _People? _peopleOf(String id) {
    final b = _byId['demo-${id.split(':').elementAtOrNull(1)}'];
    return b == null ? null : _people(b);
  }

  Map<String, dynamic> _noted(Map<String, dynamic> v) {
    final n = _notes[v['id']];
    if (n == null) return v;
    final life = (n['p_life'] as Map?)?.cast<String, dynamic>() ?? const <String, dynamic>{};
    String? text(String k) => (n[k] as String?)?.trim().isEmpty ?? true ? null : n[k] as String;
    final empty = n['p_leaning'] == null &&
        n['p_side'] == null &&
        n['p_community'] == null &&
        n['p_status'] == null &&
        (n['p_needs'] as List? ?? const []).isEmpty &&
        text('p_phone') == null &&
        text('p_employment') == null &&
        text('p_remark') == null;
    return {
      ...v,
      'leaning': n['p_leaning'],
      'side': n['p_side'],
      'community': n['p_community'],
      'status': n['p_status'],
      'needs': n['p_needs'],
      'phone': text('p_phone'),
      'employment': text('p_employment'),
      'remark': text('p_remark'),
      ...life,
      'updated_at': empty ? null : DateTime.now().toIso8601String(),
      'updated_by_name': empty ? null : 'You',
    };
  }

  Future<List<Map<String, dynamic>>> _list(Map<String, dynamic> p) async {
    final q = (p['p_search'] as String? ?? '').trim().toLowerCase();
    final status = p['p_status'] as String?;
    final leaning = p['p_leaning'] as String?;
    bool has(Map<String, dynamic> v, String k) => (v[k] as String? ?? '').toLowerCase().contains(q);
    bool ok(Map<String, dynamic> v) {
      final age = v['age'] as int;
      final st = v['status'] as String?;
      if (p['p_household_id'] != null && v['household_id'] != p['p_household_id']) return false;
      if (p['p_section'] != null) return false;
      if (p['p_gender'] != null && v['gender'] != p['p_gender']) return false;
      if (p['p_age_min'] case final int a when age < a) return false;
      if (p['p_age_max'] case final int a when age > a) return false;
      if (status != null &&
          !switch (status) {
            'none' => st == null,
            'moved' => st == 'shifted' || st == 'married',
            'not_here' => st == 'abroad' || st == 'away',
            _ => st == status,
          }) {
        return false;
      }
      if (leaning != null && (leaning == 'none' ? v['leaning'] != null : v['leaning'] != leaning)) return false;
      for (final (k, f) in const [('p_side', 'side'), ('p_community', 'community'), ('p_job', 'employment')]) {
        final want = p[k] as String?;
        if (want == null) continue;
        final has = v[f] as String?;
        final known = f != 'employment' || VoterJob.values.any((j) => j.db == has);
        if (want == 'none' ? has != null : (f == 'employment' && want == 'other') ? has == null || known : has != want) {
          return false;
        }
      }
      if (p['p_need'] != null && !(v['needs'] as List? ?? const []).contains(p['p_need'])) return false;
      if (p['p_updated'] case final bool u when (v['updated_at'] != null) != u) return false;
      if (p['p_has_phone'] case final bool u when (v['phone'] != null) != u) return false;
      return q.isEmpty ||
          '${v['serial_no']}' == q ||
          has(v, 'name_ml') ||
          has(v, 'name_en') ||
          has(v, 'relation_name_ml') ||
          has(v, 'house_raw') ||
          (v['epic'] as String).toLowerCase().startsWith(q);
    }

    final found = <Map<String, dynamic>>[];
    for (final (i, b) in _scope(p).indexed) {
      if (i % 3 == 2) await Future<void>.delayed(Duration.zero);
      for (final raw in _people(b).voters) {
        final v = _noted(raw);
        if (ok(v)) found.add(v);
      }
    }
    final from = math.min(p['p_offset'] as int? ?? 0, found.length);
    return [
      for (final v in found.sublist(from, math.min(from + (p['p_limit'] as int? ?? 200), found.length)))
        {...v, 'total_count': found.length},
    ];
  }

  /// A branch or a booth, counted from the same made-up people as its lists,
  /// so every number opens a list of just as many.
  Future<Map<String, dynamic>> _dashboard(Map<String, dynamic> p) async {
    final side = <String, int>{}, gender = <String, int>{}, age = <String, int>{};
    final community = <String, int>{}, job = <String, int>{}, polling = <String, int>{};
    void add(Map<String, int> m, String k) => m[k] = (m[k] ?? 0) + 1;
    var voters = 0, houses = 0, visited = 0;
    final booths = <Map<String, dynamic>>[];
    for (final (i, b) in _scope(p).indexed) {
      if (i % 3 == 2) await Future<void>.delayed(Duration.zero);
      final people = _people(b);
      houses += people.houses.length;
      var seen = 0, ours = 0, noted = 0;
      for (final raw in people.voters) {
        final v = _noted(raw);
        voters++;
        if (v['updated_at'] != null) seen++;
        final sd = v['side'] as String?;
        if (sd != null) noted++;
        if (sd == 'ours') ours++;
        add(side, sd ?? 'none');
        add(gender, v['gender'] as String);
        final a = v['age'] as int;
        add(age, a <= 25 ? '18-25' : a <= 40 ? '26-40' : a <= 55 ? '41-55' : a <= 70 ? '56-70' : '71+');
        add(community, v['community'] as String? ?? 'none');
        final j = v['employment'] as String?;
        add(job, j == null ? 'none' : VoterJob.values.any((x) => x.db == j) ? j : 'other');
        final needs = v['needs'] as List? ?? const [];
        if (needs.contains('transport')) add(polling, 'transport');
        if (needs.contains('home_vote')) add(polling, 'home_vote');
        if (needs.contains('follow_up')) add(polling, 'visit_again');
        final st = v['status'];
        if (st == 'died') add(polling, 'died');
        if (v['vote_plan'] == 'coming') add(polling, st == null ? 'will_vote' : 'abroad_coming');
      }
      visited += seen;
      booths.add({
        'part_id': b.id, 'part_number': b.number, 'ac_number': b.ac.number, 'voters': people.voters.length,
        'visited': seen, 'ours': ours, 'noted': noted,
      });
    }
    return {
      'voters': voters, 'houses': houses, 'visited': visited, 'side': side, 'gender': gender, 'age': age,
      'community': community, 'job': job, 'polling': polling, 'booths': booths,
    };
  }

  // --------------------------------------------------- the evening's walk

  /// House -> times nobody was home, the last of them, and when somebody was.
  final Map<String, (int, DateTime?, DateTime?)> _went = {};
  final Map<String, String?> _holds = {};
  final Map<String, Map<String, int>?> _shares = {};

  /// A few houses where nobody was home before.
  static int _firstTries(String house) {
    final n = int.tryParse(house.split(':').last);
    if (n == null) return 0; // A house added by hand.
    return n % 17 == 4 ? 2 : (n % 7 == 3 ? 1 : 0);
  }

  Map<String, dynamic> _walk(Map<String, dynamic> p) {
    const holds = ['local', 'thinking', 'family', 'upset', 'silent', 'local', 'thinking'];
    final houses = <Map<String, dynamic>>[], teams = <String, Map<String, dynamic>>{};
    for (final b in _scope(p)) {
      final people = _people(b);
      for (final e in people.houses.entries) {
        final v = [for (final raw in e.value) _noted(raw)];
        final asked = p['p_branch_id'] as String? ?? (_home?.level == OrgLevel.branch ? _home!.id : null);
        final to = asked ?? _given[e.key];
        final (branch, name) = to != null ? (to, _branchName(to)) : _branchAt(b);
        teams.putIfAbsent('$branch/${b.id}', () => _teamOf(b, branch, name));
        final seen = [for (final x in v) if (x['updated_at'] != null) DateTime.parse(x['updated_at'] as String)]..sort();
        final before = seen.isEmpty ? _firstTries(e.key) : 0;
        final (missed, tried, met) = _went[e.key] ??
            (before, before == 0 ? null : DateTime.now().subtract(Duration(days: 3 + e.key.length % 5)), null);
        final last = [if (seen.isNotEmpty) seen.last, if (met != null) met]..sort();
        // Met since then: the tries before no longer count.
        final tries = tried != null && last.isNotEmpty && last.last.isAfter(tried) ? 0 : missed;
        houses.add({
          'id': e.key, 'label': v.first['household_label'],
          'key': latKey('${v.first['house_en']} ${_houseNames[e.key] ?? ''}'), 'part_id': b.id, 'part_number': b.number, 'branch_id': branch,
          'tries': tries, 'last_try': tried?.toIso8601String(),
          'last_at': last.lastOrNull?.toIso8601String(),
          'last_by': met != null ? 'You' : v.map((x) => x['updated_by_name']).whereType<String>().firstOrNull,
          'people': [
            for (final x in v)
              {
                'id': x['id'], 'name': x['name_ml'], 'key': latKey('${x['name_en']}'), 'sn': x['serial_no'],
                'side': x['side'], 'status': x['status'],
                'visited': x['updated_at'] != null, 'needs': x['needs'],
                'hold': _holds.containsKey(x['id'])
                    ? _holds[x['id']]
                    : (x['side'] == 'can_win' || x['side'] == 'neutral') && !_notes.containsKey(x['id']) && (x['serial_no'] as int) % 6 != 0
                        ? holds[(x['serial_no'] as int) % holds.length]
                        : null,
              },
          ],
        });
      }
    }
    return {'houses': houses, 'teams': teams.values.toList()};
  }

  /// The branch that has this booth; its real committee where there is one.
  (String, String) _branchAt(_Booth b) {
    final (id, name) = _holder(b) ?? ('demo-branch-${b.id}', b.spot?.branchName(b.nth) ?? 'Branch');
    final repo = OrgRepository.instance;
    if (repo.hasUnit(id)) return (id, name);
    final real = repo.unitsAt(OrgLevel.branch).where((u) => u.name == name).firstOrNull;
    return real == null ? (id, name) : (real.id, name);
  }

  /// The branch secretary, the branch's voter admin and the booth secretary.
  Map<String, dynamic> _teamOf(_Booth b, String branch, String name) {
    final repo = OrgRepository.instance;
    final me = OrgSession.instance.memberId;
    final access = GeoRepository.instance.voterAccess;
    final team = <String, (String, String)>{};
    void add(String? id, String role) {
      if (id != null && repo.knowsMember(id)) team.putIfAbsent(id, () => (repo.member(id).name, role));
    }

    if (repo.hasUnit(branch)) {
      final sec = repo.secretaryOf(branch)?.id;
      add(sec, 'Branch secretary');
      if (access.adminBranches.any((x) => x.id == branch)) add(me, 'Branch voter admin');
      if (!_admins.containsKey(branch)) {
        _admins[branch] = (
          repo.peopleWithin(branch).where((m) => m.isActive && m.id != sec && m.id != _kochiSecretary).firstOrNull?.id,
          DateTime.now().subtract(const Duration(days: 24)),
        );
      }
      add(_admins[branch]!.$1, 'Branch voter admin');
    }
    if (access.booths.any((x) => _byId[x.id] == b)) {
      add(me, 'Booth secretary');
    } else {
      add(_secretaries.containsKey(b.id) ? _secretaries[b.id] : (_hasKochiSecretary(b) ? _kochiSecretary : null), 'Booth secretary');
    }
    final chosen = _shares['$branch/${b.id}'];
    return {
      'branch_id': branch, 'branch_name': name, 'part_id': b.id, 'part_number': b.number,
      'can_share': access.secretary && access.level == 'branch' && _home?.id == branch,
      'members': [
        for (final e in team.entries) {'id': e.key, 'name': e.value.$1, 'role': e.value.$2, 'weight': chosen?[e.key]},
      ],
    };
  }

  /// The graphs of the full report, from the same made-up people.
  Map<String, dynamic> _report(Map<String, dynamic> p) {
    const sides = ['ours', 'can_win', 'neutral', 'udf', 'bjp', 'other'];
    Map<String, dynamic> cut([Map<String, dynamic> more = const {}]) =>
        {...more, 'voters': 0, 'visited': 0, for (final s in sides) s: 0};
    final all = cut(), streets = <String, Map<String, dynamic>>{};
    final age = {for (final k in const ['18-25', '26-40', '41-55', '56-70', '71+']) k: cut({'key': k})};
    final gender = <String, Map<String, dynamic>>{}, job = <String, Map<String, dynamic>>{};
    final homes = {for (final k in const ['ours', 'mixed', 'neutral', 'against', 'none']) k: 0};
    final groups = {
      for (final k in const ['first_time', 'seniors', 'away', 'transport', 'home_vote', 'visit_again', 'died']) k: 0,
    };
    final now = DateTime.now();
    final monday = DateTime(now.year, now.month, now.day - (now.weekday - 1));
    final weeks = List.filled(8, 0);
    for (final b in _scope(p)) {
      final people = _people(b);
      for (final e in people.houses.entries) {
        final said = <String>{};
        var left = false;
        Map<String, dynamic>? street;
        for (final raw in e.value) {
          final v = _noted(raw);
          final side = v['side'] as String?, at = v['updated_at'] as String?;
          final a = v['age'] as int, n = v['section_number'] as int;
          final j = v['employment'] as String?;
          street = streets.putIfAbsent(
              '${b.id}/$n',
              () => cut({
                    'key': n, 'name_en': _streetNames[(n - 1) % _streetNames.length], 'part_number': b.number,
                    'houses': 0, 'houses_left': 0,
                  }));
          for (final c in [
            all,
            street,
            age[a <= 25 ? '18-25' : a <= 40 ? '26-40' : a <= 55 ? '41-55' : a <= 70 ? '56-70' : '71+']!,
            gender.putIfAbsent(v['gender'] as String, () => cut({'key': v['gender']})),
            if (j != null)
              job.putIfAbsent(VoterJob.values.any((x) => x.db == j) ? j : 'other',
                  () => cut({'key': VoterJob.values.any((x) => x.db == j) ? j : 'other'})),
          ]) {
            c['voters'] = (c['voters'] as int) + 1;
            if (at != null) c['visited'] = (c['visited'] as int) + 1;
            if (side != null) c[side] = (c[side] as int) + 1;
          }
          if (at == null) {
            left = true;
          } else {
            final d = DateTime.parse(at);
            final w = 7 - (monday.difference(DateTime(d.year, d.month, d.day)).inHours / 168).ceil();
            if (w >= 0) weeks[math.min(7, w)]++;
          }
          if (side != null) said.add(side);
          final needs = v['needs'] as List? ?? const [];
          for (final (k, yes) in [
            ('first_time', a <= 21), ('seniors', a >= 71), ('away', v['status'] == 'abroad' || v['status'] == 'away'),
            ('transport', needs.contains('transport')), ('home_vote', needs.contains('home_vote')),
            ('visit_again', needs.contains('follow_up')), ('died', v['status'] == 'died'),
          ]) {
            if (yes) groups[k] = groups[k]! + 1;
          }
        }
        street!['houses'] = (street['houses'] as int) + 1;
        if (left) street['houses_left'] = (street['houses_left'] as int) + 1;
        final us = said.contains('ours') || said.contains('can_win');
        final not = said.any((s) => s == 'udf' || s == 'bjp' || s == 'other');
        final k = said.isEmpty ? 'none' : us ? (not || said.contains('neutral') ? 'mixed' : 'ours') : not ? 'against' : 'neutral';
        homes[k] = homes[k]! + 1;
      }
    }
    return {
      'all': all, 'age': age.values.toList(), 'gender': gender.values.toList(), 'job': job.values.toList(),
      'streets': streets.values.toList(), 'homes': homes, 'groups': groups,
      'weeks': [
        for (final (i, n) in weeks.indexed)
          {'start': DateTime(monday.year, monday.month, monday.day - 7 * (7 - i)).toIso8601String().substring(0, 10), 'visits': n},
      ],
    };
  }

  Future<List<Map<String, dynamic>>> _households(Map<String, dynamic> p) async {
    final q = (p['p_search'] as String? ?? '').trim().toLowerCase();
    final out = <Map<String, dynamic>>[];
    for (final (i, b) in _scope(p).indexed) {
      if (i % 3 == 2) await Future<void>.delayed(Duration.zero);
      for (final id in _people(b).houses.keys) {
        final h = _householdRow(id);
        if (q.isEmpty ||
            (h['label_ml'] as String).toLowerCase().contains(q) ||
            (h['_search'] as String).toLowerCase().contains(q)) {
          out.add(h);
        }
      }
    }
    return out;
  }

  Map<String, dynamic> _householdRow(String id) {
    final people = _peopleOf(id)!;
    final m = [for (final v in people.houses[id]!) _noted(v)];
    int n(bool Function(Map<String, dynamic>) f) => m.where(f).length;
    final done = n((v) => v['updated_at'] != null);
    return {
      'id': id,
      'ac_part_id': people.booth.id,
      'part_number': people.booth.number,
      'label_ml': m.first['household_label'],
      'house_no': m.first['house_no'],
      'is_guess': done == 0 && !_houseChecked.contains(id),
      'tharavad_id': _kin[id],
      'members': m.length,
      'men': n((v) => v['gender'] == 'male'),
      'women': n((v) => v['gender'] == 'female'),
      'first_time': n((v) => (v['age'] as int) <= 21),
      'oldest': m.map((v) => v['age'] as int).reduce(math.max),
      'updated': done,
      'with_us': n((v) => v['leaning'] == 'supporter' || v['leaning'] == 'leaning_us'),
      'undecided': n((v) => v['leaning'] == 'undecided'),
      'against': n((v) => v['leaning'] == 'leaning_away' || v['leaning'] == 'opposed'),
      'follow_up': n((v) => (v['needs'] as List? ?? const []).contains('follow_up')),
      'member_names': m.take(3).map((v) => v['name_ml']).join(', '),
      'checked_by_name': done == 0 ? null : m.firstWhere((v) => v['updated_at'] != null)['updated_by_name'],
      'others': people.others[id]?.length ?? 0,
      '_search': m.map((v) => '${v['name_ml']} ${v['name_en']}').join(' '),
    };
  }

  Future<Map<String, dynamic>> _duplicates(Map<String, dynamic> p) async {
    final body = p['p_local_body_id'];
    final groups = <Map<String, dynamic>>[];
    for (final b in _checked) {
      if (body != null && b.body?.id != body) continue;
      await Future<void>.delayed(Duration.zero);
      for (final pair in _people(b).dups) {
        groups.add({'group_no': groups.length + 1, 'reason': 'name', 'same_house': false, 'voters': pair});
      }
    }
    return {
      'to_check': groups.length,
      'same': 0,
      'different': 0,
      'groups': p['p_show'] == 'check' ? groups : const <Object>[],
    };
  }

  Future<List<Map<String, dynamic>>> _flagList(Map<String, dynamic> p) async {
    const reasons = ['empty_house', 'not_seen', 'not_a_home', 'too_many', 'no_such_house'];
    const notes = [
      'The house is locked and the well is dry. Neighbours say nobody lives here.',
      'Neighbours have not seen this person for years.',
      'There is a shop at this address, not a home.',
      'Fourteen voters are listed at this one house.',
      'This house number is not on the road.',
    ];
    const stages = ['suspected', 'suspected', 'checked', 'filed'];
    final body = p['p_local_body_id'];
    final out = <Map<String, dynamic>>[];
    for (final b in _checked) {
      if (body != null && b.body?.id != body) continue;
      await Future<void>.delayed(Duration.zero);
      for (final v in _people(b).flagged) {
        final i = out.length;
        final upTo = stages[i % stages.length];
        final at = DateTime.now().subtract(Duration(days: 3 + i % 20));
        out.add({
          'id': 'df:$i',
          'reason': reasons[i % reasons.length],
          'stage': upTo,
          'part_id': b.id,
          'part_number': b.number,
          'epic': v['epic'],
          'serial': v['serial_no'],
          'name': v['name_ml'],
          'age': v['age'],
          'house': v['house_raw'],
          'relation_name': v['relation_name_ml'],
          'on_roll': true,
          'steps': [
            for (final (k, s) in const ['suspected', 'checked', 'filed'].indexed)
              if (k <= const ['suspected', 'checked', 'filed'].indexOf(upTo))
                {
                  'stage': s,
                  'note': k == 0 ? notes[i % notes.length] : '',
                  'by': _workerNames[(i + k) % _workerNames.length],
                  'at': at.add(Duration(days: k)).toIso8601String(),
                },
          ],
        });
      }
    }
    return out;
  }
}

/// Rows made one at a time, as they are read: there are about 24,000 booths.
class _Rows extends ListBase<Map<String, dynamic>> {
  _Rows(this.length, this.at);

  @override
  final int length;
  final Map<String, dynamic> Function(int) at;

  @override
  set length(int _) => throw UnsupportedError('fixed');

  @override
  Map<String, dynamic> operator [](int index) => at(index);

  @override
  void operator []=(int index, Map<String, dynamic> value) => throw UnsupportedError('fixed');
}

class _Booth {
  _Booth({
    required this.ac,
    required this.districtName,
    required this.body,
    required this.number,
    required double pace,
    required double withUs,
    double? opposedShare,
    required double bjpShare,
    required double abroadRate,
    required math.Random r,
    required DateTime now,
    this.spot,
    this.nth = 0,
  })  : id = 'demo-${ac.number}-$number',
        total = spot == null ? 720 + r.nextInt(640) : 700 + r.nextInt(480) {
    women = (total * (0.505 + r.nextDouble() * 0.035)).round();
    updated = (total * pace).round();
    firstTime = (total * (0.022 + r.nextDouble() * 0.018)).round();
    seniors = (total * (0.16 + r.nextDouble() * 0.06)).round();
    households = (total / (3.4 + r.nextDouble() * 0.6)).round();
    int share(double f) => (updated * f).round();
    if (opposedShare != null) {
      // From the real result: supporters, the other side, and the rest
      // neutral or not saying.
      final sup = share(withUs * (0.95 + r.nextDouble() * 0.1)), can = share(0.05 + r.nextDouble() * 0.05);
      final away = share(0.03 + r.nextDouble() * 0.03);
      var neutral = share(0.07 + r.nextDouble() * 0.06);
      var against = math.max(0, updated - sup - can - away - neutral - share(0.03));
      final want = share(opposedShare);
      if (against > want) {
        neutral += against - want;
        against = want;
      }
      supporter = sup;
      leaningUs = can;
      leaningAway = away;
      undecided = neutral;
      opposed = against;
    } else {
      supporter = share(withUs * (0.75 + r.nextDouble() * 0.2));
      leaningUs = share(0.06 + r.nextDouble() * 0.07);
      undecided = share(0.14 + r.nextDouble() * 0.10);
      leaningAway = share(0.06 + r.nextDouble() * 0.07);
      opposed = math.max(0, updated - supporter - leaningUs - undecided - leaningAway - share(0.04));
    }
    bjp = (opposed * bjpShare).round();
    udf = opposed - bjp;
    abroad = share(abroadRate * (0.6 + r.nextDouble() * 0.8));
    away = share(0.015);
    shifted = share(0.01);
    married = share(0.007);
    died = share(0.008);
    transport = share(0.03);
    homeVote = share(0.015);
    correction = share(0.02);
    followUp = share(0.06);
    adults = share(0.014 + r.nextDouble() * 0.01);
    children = share(0.16 + r.nextDouble() * 0.06);
    turning18 = math.min(children, share(0.011));
    week = r.nextInt(100) < 18 ? 0 : (updated * (0.04 + r.nextDouble() * 0.14)).round();
    lastUpdate = updated == 0
        ? null
        : now.subtract(week > 0 ? Duration(minutes: 10 + r.nextInt(60 * 72)) : Duration(days: 8 + r.nextInt(30)));
    if (spot != null ? number % 23 == 5 : ac.number % 3 == 0 && number == 7 + ac.number % 20) {
      dups = 1 + r.nextInt(3);
      flags = 1 + r.nextInt(2);
    }
  }

  final String id;
  final GeoConstituency ac;
  final String districtName;
  final GeoLocalBody? body;
  final int number;
  final int total;
  late final int women, updated, firstTime, seniors, households;
  late final int supporter, leaningUs, undecided, leaningAway, opposed, udf, bjp;
  late final int abroad, away, shifted, married, died;
  late final int transport, homeVote, correction, followUp;
  late final int adults, children, turning18, week;
  late final DateTime? lastUpdate;

  /// Its ward or part of the panchayat, where the demo knows it, and which
  /// booth of that place this is.
  final _Spot? spot;
  final int nth;

  int dups = 0;
  int flags = 0;

  static const _schools = ['Govt. LP School', 'Govt. UP School', 'Govt. High School', 'AMLP School', 'Anganwadi', 'Community Hall'];
  String get station => spot == null
      ? '${_schools[number % _schools.length]}, ${body?.name ?? ac.name}'
      : '${const ['Govt. LP School', 'Govt. High School', 'Community Hall', 'Anganwadi'][nth ~/ 2 % 4]}, ${spot!.en}, Room ${nth % 2 + 1}';

  Map<String, int> get counts => {
        'total': total, 'men': total - women, 'women': women, 'first_time': firstTime, 'seniors': seniors,
        'households': households, 'updated': updated, 'supporter': supporter, 'leaning_us': leaningUs,
        'undecided': undecided, 'leaning_away': leaningAway, 'opposed': opposed, 'udf': udf, 'bjp': bjp, 'abroad': abroad, 'away': away,
        'shifted': shifted, 'married': married, 'died': died, 'transport': transport, 'home_vote': homeVote,
        'correction': correction, 'follow_up': followUp,
      };

  Map<String, dynamic> get overview => {
        ...counts,
        'part_id': id, 'district_id': ac.districtId, 'district_name': districtName, 'ac_id': ac.id,
        'ac_number': ac.number, 'ac_name': ac.name, 'local_body_id': body?.id, 'local_body_name': body?.name,
        'part_number': number, 'station_name': station, 'last_update': lastUpdate?.toIso8601String(),
      };

  Map<String, dynamic> get offRoll =>
      {'part_id': id, 'adults': adults, 'turning18': turning18, 'children': children};
}

/// One ward of the city, or one part of a panchayat, in the full Kochi demo.
/// The place names are real; every number is made up.
class _Spot {
  const _Spot(this.local, this.ward, this.en, this.ml, this.booths, this.pace, this.withUs, [this.branch]);

  /// The local committee, without "Local Committee".
  final String local;

  /// Null in a panchayat.
  final int? ward;
  final String en;
  final String ml;
  final int booths;
  final double pace;
  final double withUs;

  /// The first branch, where it is not named after the place.
  final String? branch;

  static const _more = ['Junction', 'Library', 'School', 'Market', 'Post Office', 'Health Centre', 'Canal'];

  /// One branch to a booth: the place's own first, then by a landmark.
  String branchName(int nth) => nth == 0 ? branch ?? en : '$en ${_more[(nth - 1) % _more.length]}';
}

const _kochi = [
  _Spot('Fort Kochi', 1, 'Fort Kochi', 'ഫോർട്ട് കൊച്ചി', 7, 0.64, 0.41, 'Beach Road'),
  _Spot('Fort Kochi', 2, 'Kalvathy', 'കൽവത്തി', 7, 0.71, 0.46),
  _Spot('Fort Kochi', 3, 'Earavely', 'ഈരവേലി', 7, 0.48, 0.38),
  _Spot('Fort Kochi', 27, 'Fort Kochi Veli', 'ഫോർട്ട് കൊച്ചി വെളി', 6, 0.82, 0.49, 'Veli'),
  _Spot('Fort Kochi', 28, 'Amaravathy', 'അമരാവതി', 7, 0.77, 0.44, 'Amaravathi'),
  _Spot('Mattancherry', 4, 'Karippalam', 'കരിപ്പാലം', 6, 0.36, 0.35),
  _Spot('Mattancherry', 5, 'Mattancherry', 'മട്ടാഞ്ചേരി', 7, 0.55, 0.40, 'Bazaar Road'),
  _Spot('Mattancherry', 6, 'Kochangadi', 'കൊച്ചങ്ങാടി', 7, 0.42, 0.37),
  _Spot('Mattancherry', 7, 'Cheralayi', 'ചെറളായി', 6, 0.29, 0.31),
  _Spot('Mattancherry', 8, 'Panayapilly', 'പനയപ്പിള്ളി', 7, 0.51, 0.43),
  _Spot('Mattancherry', 9, 'Chakkamadom', 'ചക്കാമാടം', 7, 0.68, 0.45, 'Chakkamadam'),
  _Spot('Thoppumpady', 10, 'Karuvelippady', 'കരുവേലിപ്പടി', 7, 0.58, 0.44),
  _Spot('Thoppumpady', 11, 'Thoppumpady', 'തോപ്പുംപടി', 7, 0.73, 0.47),
  _Spot('Thoppumpady', 12, 'Tharebhagam', 'തറേഭാഗം', 6, 0.33, 0.39),
  _Spot('Thoppumpady', 25, 'Chullikkal', 'ചുള്ളിക്കൽ', 7, 0.61, 0.42),
  _Spot('Thoppumpady', 26, 'Nazareth', 'നസ്രത്ത്', 6, 0.45, 0.36),
  _Spot('Palluruthy', 21, 'Pullardesam', 'പുല്ലാർദേശം', 6, 0.39, 0.41),
  _Spot('Palluruthy', 22, 'Mundamveli', 'മുണ്ടംവേലി', 7, 0.66, 0.48),
  _Spot('Palluruthy', 23, 'Manassery', 'മാനാശ്ശേരി', 7, 0.52, 0.43),
  _Spot('Palluruthy', 24, 'Mulamkuzhi', 'മൂലംകുഴി', 6, 0.24, 0.37),
  _Spot('Kumbalangi', null, 'Kumbalangi North', 'കുമ്പളങ്ങി വടക്ക്', 7, 0.70, 0.46),
  _Spot('Kumbalangi', null, 'Kallancherry', 'കല്ലഞ്ചേരി', 7, 0.57, 0.42),
  _Spot('Kumbalangi', null, 'Kumbalangi South', 'കുമ്പളങ്ങി തെക്ക്', 7, 0.41, 0.40),
  _Spot('Chellanam', null, 'Cheriyakadavu', 'ചെറിയകടവ്', 7, 0.47, 0.39),
  _Spot('Chellanam', null, 'Kannamaly', 'കണ്ണമാലി', 7, 0.62, 0.45),
  _Spot('Chellanam', null, 'Kandakkadavu', 'കണ്ടക്കടവ്', 7, 0.35, 0.38),
  _Spot('Chellanam', null, 'Chellanam', 'ചെല്ലാനം', 7, 0.54, 0.43),
];

/// A booth a branch picked, with everyone in it.
class _Pick {
  const _Pick(this.booth, {required this.first});

  final String booth;

  /// Its own from the start.
  final bool first;
}

class _Node {
  _Node(this.id, this.name, this.level, this.booths);

  final String id;
  final String name;
  final OrgLevel level;
  final List<_Booth> booths;
  List<_Node>? under;

  late final Map<String, dynamic> json = _json();

  Map<String, dynamic> _json() {
    int sum(int Function(_Booth) f) => booths.fold(0, (a, b) => a + f(b));
    DateTime? last;
    for (final b in booths) {
      final at = b.lastUpdate;
      if (at != null && (last == null || at.isAfter(last))) last = at;
    }
    return {
      'id': id, 'name': name, 'level': level.name,
      'branches': booths.length, 'started': booths.length, 'active': booths.where((b) => b.week > 0).length,
      'voters': sum((b) => b.total), 'families': sum((b) => b.households), 'updated': sum((b) => b.updated),
      'with_us': sum((b) => b.supporter + b.leaningUs), 'undecided': sum((b) => b.undecided),
      'against': sum((b) => b.leaningAway + b.opposed), 'first_time': sum((b) => b.firstTime),
      'seniors': sum((b) => b.seniors), 'away': sum((b) => b.abroad + b.away), 'died': sum((b) => b.died),
      'moved': sum((b) => b.shifted + b.married), 'not_on_list': sum((b) => b.adults),
      'turning18': sum((b) => b.turning18), 'children': sum((b) => b.children),
      'transport': sum((b) => b.transport), 'home_vote': sum((b) => b.homeVote),
      'follow_up': sum((b) => b.followUp), 'week': sum((b) => b.week), 'last_update': last?.toIso8601String(),
      'no_branch': 0, 'dups': sum((b) => b.dups), 'flags': sum((b) => b.flags),
    };
  }
}

// ------------------------------------------------------- one booth's people

class _Person {
  _Person(this.house, this.role, this.male, this.age);

  final int house;

  /// 0 head, 1 wife, 2 child, 3 the head's mother.
  final int role;
  bool male;
  int age;
  int name = 0;
  String? leaning;
  bool bjp = false;
  String? status;
  final Set<String> needs = {};
  DateTime? at;
}

/// The voters and families of one booth, made to fit its numbers exactly.
class _People {
  _People(this.booth) {
    _make();
  }

  final _Booth booth;
  final List<Map<String, dynamic>> voters = [];
  final Map<String, List<Map<String, dynamic>>> houses = {};
  final Map<String, List<Map<String, dynamic>>> others = {};
  final List<List<Map<String, dynamic>>> dups = [];
  final List<Map<String, dynamic>> flagged = [];

  /// Leaves out the houses that belong to another branch.
  void without(Set<String> away) {
    if (!houses.keys.any(away.contains)) return;
    voters.removeWhere((v) => away.contains(v['household_id']));
    houses.removeWhere((id, _) => away.contains(id));
    others.removeWhere((id, _) => away.contains(id));
    dups.removeWhere((pair) => pair.any((v) => away.contains(v['household_id'])));
    flagged.removeWhere((v) => away.contains(v['household_id']));
  }

  /// Puts people in the houses they were moved to, and gives houses their new
  /// names. An empty house goes; those not on the roll go with its people.
  void rearrange(Map<String, String> movedTo, Map<String, String> names) {
    final from = <String, String>{};
    for (final v in voters) {
      if (movedTo[v['id']] case final to? when to != v['household_id']) {
        from[v['household_id'] as String] = to;
        v['household_id'] = to;
      }
    }
    if (from.isEmpty && !houses.keys.any(names.containsKey)) return;
    final label = {for (final e in houses.entries) e.key: e.value.first['house_raw'] as String};
    houses.clear();
    for (final v in voters) {
      final id = v['household_id'] as String;
      v['household_label'] = names[id] ?? label[id] ?? v['house_raw'];
      houses.putIfAbsent(id, () => []).add(v);
    }
    for (final e in from.entries) {
      if (houses.containsKey(e.key)) continue;
      if (others.remove(e.key) case final l?) others.putIfAbsent(e.value, () => []).addAll(l);
    }
  }

  void _make() {
    final b = booth;
    final key = '${b.ac.number}-${b.number}';
    final r = math.Random(b.ac.number * 1009 + b.number);
    final now = DateTime.now();

    final sizes = List.filled(b.households, 2);
    for (var left = b.total - 2 * b.households; left > 0;) {
      final i = r.nextInt(sizes.length);
      if (sizes[i] < 7) {
        sizes[i]++;
        left--;
      }
    }
    final all = <_Person>[];
    for (final (h, size) in sizes.indexed) {
      final head = 44 + r.nextInt(28);
      all.add(_Person(h, 0, true, head));
      all.add(_Person(h, 1, false, head - 2 - r.nextInt(6)));
      for (var k = 2; k < size; k++) {
        if (k == 4) {
          all.add(_Person(h, 3, false, math.min(94, head + 20)));
        } else {
          all.add(_Person(h, 2, r.nextBool(), 22 + r.nextInt(math.max(1, math.min(18, head - 41)))));
        }
      }
    }

    // Fit the booth's own counts: young, old, women.
    final mixed = [...all]..shuffle(r);
    void fit(int want, bool Function(_Person) counted, bool Function(_Person) canAdd, void Function(_Person) add,
        bool Function(_Person) canDrop, void Function(_Person) drop) {
      var have = all.where(counted).length;
      for (final p in mixed) {
        if (have == want) return;
        if (have < want && !counted(p) && canAdd(p)) {
          add(p);
          have++;
        } else if (have > want && counted(p) && canDrop(p)) {
          drop(p);
          have--;
        }
      }
    }

    fit(b.firstTime, (p) => p.age <= 21, (p) => p.role == 2, (p) => p.age = 18 + r.nextInt(4), (_) => false, (_) {});
    fit(b.seniors, (p) => p.age >= 60, (p) => p.role < 2, (p) => p.age = 60 + r.nextInt(18), (p) => p.role < 2,
        (p) => p.age = 48 + r.nextInt(12));
    fit(b.women, (p) => !p.male, (p) => p.role == 2, (p) => p.male = false, (p) => p.role == 2, (p) => p.male = true);
    for (final p in all) {
      p.name = r.nextInt(p.male ? _men.length : _women.length);
    }

    // House visits: whole families, one after another.
    final order = [for (var i = 0; i < sizes.length; i++) i]..shuffle(r);
    final members = <int, List<_Person>>{};
    for (final p in all) {
      members.putIfAbsent(p.house, () => []).add(p);
    }
    final seen = [for (final h in order) ...members[h]!].take(b.updated).toList();
    for (final (i, p) in seen.indexed) {
      p.at = now.subtract(i < b.week
          ? Duration(minutes: 30 + r.nextInt(60 * 24 * 6))
          : Duration(days: 8 + r.nextInt(50), minutes: r.nextInt(600)));
    }
    // Families mostly lean together: in threes.
    final threes = <List<String>>[];
    for (final (l, n) in [
      ('supporter', b.supporter),
      ('leaning_us', b.leaningUs),
      ('undecided', b.undecided),
      ('leaning_away', b.leaningAway),
      ('opposed', b.opposed),
    ]) {
      for (var i = 0; i < n; i += 3) {
        threes.add(List.filled(math.min(3, n - i), l));
      }
    }
    threes.shuffle(r);
    for (final (i, l) in [for (final t in threes) ...t].indexed) {
      if (i < seen.length) seen[i].leaning = l;
    }
    // Families together, as many as the booth's own count says.
    final against = [for (final p in seen) if (p.leaning == 'opposed') p];
    for (final (i, p) in against.indexed) {
      p.bjp = i >= b.udf;
    }
    final pool = [...seen]..shuffle(r);
    void pick(int n, bool Function(_Person) fits, bool Function(_Person) free, void Function(_Person) mark) {
      var left = n;
      for (final likely in const [true, false]) {
        for (final p in pool) {
          if (left == 0) return;
          if (free(p) && (!likely || fits(p))) {
            mark(p);
            left--;
          }
        }
      }
    }

    bool here(_Person p) => p.status == null;
    pick(b.died, (p) => p.age >= 60, here, (p) => p.status = 'died');
    pick(b.abroad, (p) => p.male && p.age >= 22 && p.age < 55, here, (p) => p.status = 'abroad');
    pick(b.married, (p) => !p.male && p.role == 2, here, (p) => p.status = 'married');
    pick(b.away, (p) => p.age < 40, here, (p) => p.status = 'away');
    pick(b.shifted, (p) => p.age < 60, here, (p) => p.status = 'shifted');
    void need(String n, int count, bool Function(_Person) fits) =>
        pick(count, (p) => here(p) && fits(p), (p) => !p.needs.contains(n), (p) => p.needs.add(n));
    need('home_vote', b.homeVote, (p) => p.age >= 75);
    need('transport', b.transport, (p) => p.age >= 60 && p.needs.isEmpty);
    need('correction', b.correction, (_) => true);
    need('follow_up', b.followUp, (p) => p.leaning == 'undecided');

    for (final (i, p) in all.indexed) {
      final (ml, en) = p.male ? _men[p.name] : _women[p.name];
      final (houseMl, houseEn) = _houses[(p.house * 7 + b.number) % _houses.length];
      final no = '${1 + (b.number + p.house ~/ 90) % 22}/${101 + p.house}';
      final head = members[p.house]!.first;
      final id = 'dh:$key:${p.house}';
      final v = <String, dynamic>{
        'id': 'dv:$key:${i + 1}',
        'ac_part_id': b.id,
        'part_number': b.number,
        'section_number': 1 + p.house * 4 ~/ sizes.length,
        'serial_no': i + 1,
        // Not a form the Election Commission uses, so nobody takes it for real.
        'epic': 'DEMO${b.ac.number.toString().padLeft(3, '0')}${b.number.toString().padLeft(3, '0')}${(i + 1).toString().padLeft(4, '0')}',
        'name_ml': ml,
        'name_en': en,
        'relation_type': p.role == 1 ? 'husband' : (p.role == 3 ? 'husband' : 'father'),
        'relation_name_ml': p.role == 1 || p.role == 2 ? _men[head.name].$1 : _men[(p.house * 5 + 3) % _men.length].$1,
        'house_raw': '$no $houseMl',
        'house_en': houseEn,
        'house_no': no,
        'age': p.age,
        'gender': p.male ? 'male' : 'female',
        'household_id': id,
        'household_label': '$no $houseMl',
        'needs': p.needs.toList(),
      };
      if (p.leaning != null) {
        v['leaning'] = p.leaning;
        v['side'] = switch (p.leaning) {
          'supporter' => 'ours',
          'leaning_us' => 'can_win',
          'undecided' => 'neutral',
          'leaning_away' => 'other',
          _ => p.bjp ? 'bjp' : 'udf',
        };
      }
      if (p.at != null) {
        // The made-up head's family, one community in a house.
        if (p.house % 9 != 4) {
          v['community'] = const {3, 6, 10, 14, 18, 22, 25, 28}.contains(head.name)
              ? 'muslim'
              : const {4, 7, 12, 24}.contains(head.name)
                  ? 'christian'
                  : 'hindu';
        }
        final j = _jobFor(p, i);
        if (j != null) v['employment'] = j;
        if (p.status == null && (p.leaning == 'supporter' || p.leaning == 'leaning_us') && i % 5 != 0) {
          v['vote_plan'] = 'coming';
        }
        v['updated_at'] = p.at!.toIso8601String();
        v['updated_by_name'] = _workerNames[(b.ac.number * 5 + p.house % 8 * 3) % _workerNames.length];
      }
      if (p.status != null) {
        v['status'] = p.status;
        v['status_on'] = p.at!.subtract(Duration(days: 20 + i % 300)).toIso8601String().substring(0, 10);
        v['status_place'] = switch (p.status) {
          'abroad' => const ['Dubai', 'Riyadh', 'Doha', 'Muscat', 'Kuwait'][i % 5],
          'away' => const ['Bengaluru', 'Chennai', 'Mumbai', 'Delhi'][i % 4],
          'shifted' || 'married' => const ['Thrissur', 'Kozhikode', 'Kollam', 'Palakkad'][i % 4],
          _ => '',
        };
        if (p.status == 'abroad' || p.status == 'away') {
          v['vote_plan'] = const ['coming', 'not_coming', 'not_sure'][i % 3];
        }
      }
      voters.add(v);
      houses.putIfAbsent(id, () => []).add(v);
    }

    // Two entries that look like one person.
    final spare = [for (final (i, p) in all.indexed) if (p.role == 2 && p.male && p.age > 24 && p.status == null) voters[i]];
    for (var k = 0; k < b.dups && k * 2 + 1 < spare.length; k++) {
      final one = spare[k], two = spare[spare.length - 1 - k];
      for (final f in const ['name_ml', 'name_en', 'relation_type', 'relation_name_ml', 'age']) {
        two[f] = one[f];
      }
      dups.add([one, two]);
    }
    for (var k = 0; k < b.flags && k < spare.length ~/ 3; k++) {
      flagged.add(spare[spare.length ~/ 2 + k]);
    }

    // Not on the roll: children, and adults not enrolled.
    final visited = {for (final p in seen) p.house}.toList();
    if (visited.isEmpty) return;
    for (var k = 0; k < b.children + b.adults; k++) {
      final child = k < b.children;
      final h = visited[(k * 3 + k ~/ visited.length) % visited.length];
      final head = members[h]!.first;
      final male = r.nextBool();
      final (ml, _) = male ? _men[r.nextInt(_men.length)] : _women[r.nextInt(_women.length)];
      final turning = k < b.turning18;
      final age = turning ? 17 : (child ? 1 + r.nextInt(16) : 19 + r.nextInt(16));
      others.putIfAbsent('dh:$key:$h', () => []).add({
        'id': 'dp:$key:$k',
        'name': ml,
        'gender': male ? 'male' : 'female',
        if (turning)
          'born_on': DateTime(now.year - 17, now.month, now.day - 1 - r.nextInt(355)).toIso8601String().substring(0, 10),
        'born_year': now.year - age,
        'relation': child ? 'grandchild' : (male ? 'son' : 'daughter'),
        'relative_id': houses['dh:$key:$h']!.first['id'],
        'relative_name': _men[head.name].$1,
        'study_work': age < 4 ? '' : (child ? 'Class ${math.min(12, math.max(1, age - 5))}' : 'Private job'),
        if (!child) 'vote_place': 'not_enrolled',
        'updated_by': _workerNames[h % _workerNames.length],
      });
    }
  }
}

/// A likely job for a made-up person; one in eight is not noted.
String? _jobFor(_Person p, int i) {
  if (i % 8 == 3) return null;
  if (p.status == 'abroad') return 'gulf';
  if (p.age >= 62) return i % 3 == 0 ? 'farmer' : 'retired';
  if (p.age <= 22) return 'student';
  final l = p.male
      ? const ['daily_wage', 'private', 'daily_wage', 'business', 'govt', 'farmer', 'private', 'fishing', 'daily_wage', 'no_job']
      : const ['homemaker', 'private', 'homemaker', 'daily_wage', 'govt', 'homemaker', 'private', 'no_job', 'homemaker', 'business'];
  return l[(i * 7 + p.age) % l.length];
}

const _workerNames = [
  'Sreejith K', 'Fathima P', 'Anoop M', 'Shabna T', 'Rajeev V', 'Nisha C', 'Muhammed Rafi', 'Divya S',
  'Suresh Babu', 'Ramla K', 'Akhil Dev', 'Sajitha N', 'Haris V P', 'Bindu R', 'Vishnu P', 'Jaseela M',
  'Manoj K', 'Remya T', 'Abdul Salam', 'Anitha V', 'Prasanth E', 'Sameera K', 'Sudheesh A', 'Lekha M',
];

const _men = [
  ('രാജൻ', 'Rajan'), ('സുരേഷ്', 'Suresh'), ('അനിൽകുമാർ', 'Anilkumar'), ('മുഹമ്മദ് റഫീഖ്', 'Muhammed Rafeeq'),
  ('ജോസഫ്', 'Joseph'), ('വിജയൻ', 'Vijayan'), ('അബ്ദുൽ റഹ്മാൻ', 'Abdul Rahman'), ('തോമസ്', 'Thomas'),
  ('ബാബു', 'Babu'), ('ഷാജി', 'Shaji'), ('നൗഷാദ്', 'Noushad'), ('പ്രകാശൻ', 'Prakasan'), ('ജോർജ്', 'George'),
  ('മനോജ്', 'Manoj'), ('അഷ്റഫ്', 'Ashraf'), ('രമേശൻ', 'Ramesan'), ('സന്തോഷ്', 'Santhosh'), ('ബിജു', 'Biju'),
  ('ഹംസ', 'Hamza'), ('വിനോദ്', 'Vinod'), ('അഖിൽ', 'Akhil'), ('സജീവൻ', 'Sajeevan'), ('ഇബ്രാഹിം', 'Ibrahim'),
  ('കൃഷ്ണൻകുട്ടി', 'Krishnankutty'), ('ആന്റണി', 'Antony'), ('സലീം', 'Saleem'), ('ദിനേശൻ', 'Dinesan'),
  ('രതീഷ്', 'Ratheesh'), ('ബഷീർ', 'Basheer'), ('പ്രദീപ്', 'Pradeep'),
];

const _women = [
  ('ലീല', 'Leela'), ('ശോഭന', 'Shobhana'), ('ഫാത്തിമ', 'Fathima'), ('മേരി', 'Mary'), ('സുമതി', 'Sumathi'),
  ('ആമിന', 'Amina'), ('ബിന്ദു', 'Bindu'), ('രാധ', 'Radha'), ('ഷീബ', 'Sheeba'), ('അന്നമ്മ', 'Annamma'),
  ('സുഹറ', 'Suhara'), ('ഗീത', 'Geetha'), ('രമ്യ', 'Remya'), ('നസീമ', 'Naseema'), ('ഉഷ', 'Usha'),
  ('ജെസ്സി', 'Jessy'), ('സിന്ധു', 'Sindhu'), ('ഖദീജ', 'Khadeeja'), ('അമ്പിളി', 'Ambili'), ('ലത', 'Latha'),
  ('റസിയ', 'Rasiya'), ('പ്രീത', 'Preetha'), ('ആതിര', 'Athira'), ('റോസമ്മ', 'Rosamma'), ('ഷംല', 'Shamla'),
  ('അഞ്ജു', 'Anju'), ('വസന്ത', 'Vasantha'), ('സെലിൻ', 'Celin'), ('നിഷ', 'Nisha'), ('ഹസീന', 'Haseena'),
];

const _houses = [
  ('കിഴക്കേവീട്', 'Kizhakkeveedu'), ('പുത്തൻപുര', 'Puthenpura'), ('തെക്കേതിൽ', 'Thekkethil'),
  ('വടക്കേപ്പറമ്പിൽ', 'Vadakkeparambil'), ('പടിഞ്ഞാറേക്കര', 'Padinjarekkara'), ('മേലേതിൽ', 'Melethil'),
  ('താഴത്തുവീട്ടിൽ', 'Thazhathuveettil'), ('കുന്നുംപുറം', 'Kunnumpuram'), ('ചിറയിൽ', 'Chirayil'),
  ('പാലക്കൽ', 'Palakkal'), ('കളത്തിൽ', 'Kalathil'), ('നടുവിലെ വീട്', 'Naduvile Veedu'),
  ('പുതിയപുരയിൽ', 'Puthiyapurayil'), ('കാട്ടിൽ', 'Kattil'), ('മണ്ണിൽ', 'Mannil'), ('വലിയവീട്ടിൽ', 'Valiyaveettil'),
];

const _places = [
  'Angadi', 'Market', 'Temple Road', 'School Junction', 'Kizhakkekkara', 'Padinjarekkara', 'Thekkummuri',
  'Vadakkummuri', 'Canal Road', 'Library', 'Bus Stand', 'Ferry', 'Kunnumpuram', 'Chirakkal', 'Post Office',
  'Hospital Junction',
];
