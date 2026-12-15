import '../../backend/backend.dart';

// Which party branch each house belongs to. A booth and a branch do not share
// the same border, so a booth has one main branch, and some house numbers (or
// single houses, by hand) can go to another. The database works out every
// voter's branch from these, and does it again when a newer roll is loaded.

int _i(Object? v) => v == null ? 0 : (v as num).toInt();

/// A branch that can be picked for this panchayat.
class BranchOption {
  BranchOption.fromRow(Map<String, dynamic> r)
      : id = r['id'] as String,
        name = r['name'] as String,
        localName = r['local_name'] as String? ?? '',
        voters = _i(r['voters']);

  final String id;
  final String name;
  final String localName;

  /// Voters of this panchayat already linked to it.
  final int voters;
}

/// The voters of one booth that belong to one branch (or to none yet).
class BranchSlice {
  BranchSlice.fromRow(Map<String, dynamic> r)
      : partId = r['part_id'] as String,
        partNumber = _i(r['part_number']),
        stationName = r['station_name'] as String?,
        canLink = r['can_link'] as bool? ?? false,
        branchId = r['branch_id'] as String?,
        branchName = r['branch_name'] as String?,
        voters = _i(r['voters']),
        families = _i(r['families']),
        updated = _i(r['updated']),
        withUs = _i(r['with_us']);

  final String partId;
  final int partNumber;
  final String? stationName;
  final bool canLink;
  final String? branchId;
  final String? branchName;
  final int voters;
  final int families;
  final int updated;
  final int withUs;
}

/// One branch's voters across a panchayat's booths.
class BranchTotals {
  BranchTotals(this.slices);

  final List<BranchSlice> slices;

  String? get branchId => slices.first.branchId;
  String? get branchName => slices.first.branchName;
  int get voters => slices.fold(0, (a, s) => a + s.voters);
  int get families => slices.fold(0, (a, s) => a + s.families);
  int get updated => slices.fold(0, (a, s) => a + s.updated);
  int get withUs => slices.fold(0, (a, s) => a + s.withUs);
  List<int> get booths => ({for (final s in slices) s.partNumber}.toList())..sort();

  /// Biggest branch first; voters with no branch yet last.
  static List<BranchTotals> of(List<BranchSlice> all) {
    final by = <String?, List<BranchSlice>>{};
    for (final s in all) {
      by.putIfAbsent(s.branchId, () => []).add(s);
    }
    final none = by.remove(null);
    return [
      ...[for (final l in by.values) BranchTotals(l)]..sort((a, b) => b.voters.compareTo(a.voters)),
      if (none != null) BranchTotals(none),
    ];
  }
}

/// The main branch of a booth, or house numbers that go to another branch.
class BranchRule {
  BranchRule.fromJson(Map<String, dynamic> r)
      : id = r['id'] as String,
        branchId = r['branch_id'] as String,
        branchName = r['branch_name'] as String,
        prefix = (r['prefix'] as num?)?.toInt(),
        from = (r['from'] as num?)?.toInt(),
        to = (r['to'] as num?)?.toInt();

  final String id;
  final String branchId;
  final String branchName;

  /// The part before the slash: 12 in 12/400.
  final int? prefix;
  final int? from;
  final int? to;

  bool get isMain => prefix == null && from == null;

  String get label {
    final p = prefix == null ? '' : '$prefix/';
    if (from == null) return 'All houses starting $p';
    return from == to ? 'House number $p$from' : 'Houses $p$from to $p$to';
  }
}

/// A first part used on this booth's roll, with the numbers seen under it.
class HousePrefix {
  HousePrefix.fromJson(Map<String, dynamic> r)
      : prefix = _i(r['prefix']),
        families = _i(r['families']),
        min = (r['min'] as num?)?.toInt(),
        max = (r['max'] as num?)?.toInt();

  final int prefix;
  final int families;
  final int? min;
  final int? max;
}

class BranchBooth {
  BranchBooth.fromJson(Map<String, dynamic> r)
      : canLink = r['can_link'] as bool? ?? false,
        voters = _i(r['voters']),
        families = _i(r['families']),
        noNumber = _i(r['no_number']),
        none = _i(r['none']),
        check = _i(r['check']),
        prefixes = [
          for (final p in (r['prefixes'] as List? ?? const [])) HousePrefix.fromJson((p as Map).cast<String, dynamic>()),
        ],
        rules = [
          for (final p in (r['rules'] as List? ?? const [])) BranchRule.fromJson((p as Map).cast<String, dynamic>()),
        ],
        branches = [
          for (final b in (r['branches'] as List? ?? const []))
            (
              id: (b as Map)['id'] as String,
              name: b['name'] as String,
              voters: _i(b['voters']),
              families: _i(b['families']),
            ),
        ];

  final bool canLink;
  final int voters;
  final int families;

  /// Families with no house number on the roll.
  final int noNumber;

  /// Families with no branch yet.
  final int none;

  /// Families with no number, in a booth shared by branches, that nobody has
  /// looked at yet.
  final int check;
  final List<HousePrefix> prefixes;
  final List<BranchRule> rules;
  final List<({String id, String name, int voters, int families})> branches;

  BranchRule? get main => rules.where((r) => r.isMain).firstOrNull;
  List<BranchRule> get others => rules.where((r) => !r.isMain).toList();
}

/// One family on the roll and the branch it is in.
class BranchHouse {
  BranchHouse.fromRow(Map<String, dynamic> r)
      : familyId = r['family_id'] as String,
        label = r['label_ml'] as String? ?? '–',
        names = r['member_names'] as String? ?? '',
        members = _i(r['members']),
        numbered = r['numbered'] as bool? ?? false,
        branchId = r['branch_id'] as String?,
        branchName = r['branch_name'] as String?,
        byHand = r['source'] == 'hand',
        total = _i(r['total_count']);

  final String familyId;
  final String label;
  final String names;
  final int members;
  final bool numbered;
  final String? branchId;
  final String? branchName;
  final bool byHand;
  final int total;
}

enum BranchHouseShow {
  all(null, 'All houses'),
  check('check', 'No house number'),
  none('none', 'No branch yet');

  const BranchHouseShow(this.db, this.label);

  final String? db;
  final String label;
}

class BranchLinks {
  BranchLinks._();

  static const int pageSize = 100;

  static List<Map<String, dynamic>> _rows(Object? r) =>
      [for (final x in r as List) (x as Map).cast<String, dynamic>()];

  // Null panchayat: every booth this secretary looks after.

  static Future<List<BranchOption>> options(String? localBodyId) async => [
        for (final r in _rows(await Backend.db.rpc('voter_branch_options', params: {'p_local_body_id': localBodyId})))
          BranchOption.fromRow(r),
      ];

  static Future<List<BranchSlice>> overview(String? localBodyId) async => [
        for (final r in _rows(await Backend.db.rpc('voter_branch_overview', params: {'p_local_body_id': localBodyId})))
          BranchSlice.fromRow(r),
      ];

  static Future<BranchBooth> booth(String partId) async => BranchBooth.fromJson(
      (await Backend.db.rpc('voter_branch_booth', params: {'p_part_id': partId}) as Map).cast<String, dynamic>());

  static Future<({int families, int voters})> preview(String partId, {int? prefix, int? from, int? to}) async {
    final r = _rows(await Backend.db.rpc('voter_branch_preview', params: {
      'p_part_id': partId,
      'p_prefix': prefix,
      'p_from': from,
      'p_to': to,
    })).first;
    return (families: _i(r['families']), voters: _i(r['voters']));
  }

  /// No numbers and no first part: the booth's main branch.
  static Future<void> setRule(String partId, String branchId, {int? prefix, int? from, int? to}) =>
      Backend.db.rpc('voter_branch_rule_set', params: {
        'p_part_id': partId,
        'p_branch_id': branchId,
        'p_prefix': prefix,
        'p_from': from,
        'p_to': to,
      });

  static Future<void> removeRule(String ruleId) =>
      Backend.db.rpc('voter_branch_rule_remove', params: {'p_rule_id': ruleId});

  static Future<List<BranchHouse>> houses(String partId, BranchHouseShow show, {String search = '', int offset = 0}) async =>
      [
        for (final r in _rows(await Backend.db.rpc('voter_branch_houses', params: {
          'p_part_id': partId,
          'p_show': show.db,
          'p_search': search.trim().isEmpty ? null : search.trim(),
          'p_limit': pageSize,
          'p_offset': offset,
        })))
          BranchHouse.fromRow(r),
      ];

  /// Null branch: undo the hand pick, back to the booth's own rules.
  static Future<void> setHouses(List<String> familyIds, String? branchId) =>
      Backend.db.rpc('voter_branch_set_houses', params: {'p_family_ids': familyIds, 'p_branch_id': branchId});
}
