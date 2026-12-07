import '../../backend/backend.dart';

// Voters from official roll PDFs. The app never reads the voter tables
// directly: every call goes through a database function that checks the
// person's area and records the read in voter_access_log.

/// Which list to show: one booth, a whole local body, or one ward.
class VoterScope {
  const VoterScope.booth(String this.partId) : localBodyId = null, wardId = null;
  const VoterScope.localBody(String this.localBodyId) : partId = null, wardId = null;
  const VoterScope.ward(String this.wardId) : partId = null, localBodyId = null;

  final String? partId;
  final String? localBodyId;
  final String? wardId;

  Map<String, dynamic> get params => {
        'p_part_id': partId,
        'p_local_body_id': localBodyId,
        'p_ward_id': wardId,
      };
}

/// Field status a worker can record. Stored as the db value.
enum VoterStatus {
  abroad('abroad', 'Abroad'),
  shifted('shifted', 'Shifted'),
  died('died', 'Died'),
  notVoting('not_voting', 'Not voting'),
  duplicate('duplicate', 'Duplicate entry');

  const VoterStatus(this.db, this.label);

  final String db;
  final String label;

  static VoterStatus? parse(Object? v) => values.where((s) => s.db == v).firstOrNull;
}

/// Filters for the voter list. Empty fields mean "any".
class VoterFilter {
  const VoterFilter({
    this.search = '',
    this.gender,
    this.ageMin,
    this.ageMax,
    this.overseasOnly = false,
    this.status,
    this.householdId,
  });

  final String search;
  final String? gender;
  final int? ageMin;
  final int? ageMax;
  final bool overseasOnly;

  /// A [VoterStatus] db value, 'none' for not marked, or null for any.
  final String? status;
  final String? householdId;

  bool get isEmpty =>
      search.trim().isEmpty && gender == null && ageMin == null && ageMax == null && !overseasOnly && status == null;

  VoterFilter copyWith({
    String? search,
    Object? gender = _keep,
    Object? ageMin = _keep,
    Object? ageMax = _keep,
    bool? overseasOnly,
    Object? status = _keep,
  }) =>
      VoterFilter(
        search: search ?? this.search,
        gender: gender == _keep ? this.gender : gender as String?,
        ageMin: ageMin == _keep ? this.ageMin : ageMin as int?,
        ageMax: ageMax == _keep ? this.ageMax : ageMax as int?,
        overseasOnly: overseasOnly ?? this.overseasOnly,
        status: status == _keep ? this.status : status as String?,
        householdId: householdId,
      );

  static const Object _keep = Object();

  Map<String, dynamic> get params => {
        'p_search': search.trim().isEmpty ? null : search.trim(),
        'p_gender': gender,
        'p_age_min': ageMin,
        'p_age_max': ageMax,
        'p_section': overseasOnly ? 999 : null,
        'p_household_id': householdId,
        'p_status': status,
      };
}

int _i(Object? v) => v == null ? 0 : (v as num).toInt();

class Voter {
  Voter.fromRow(Map<String, dynamic> r)
      : id = r['id'] as String,
        partId = r['ac_part_id'] as String,
        partNumber = _i(r['part_number']),
        section = _i(r['section_number']),
        serial = _i(r['serial_no']),
        epic = r['epic'] as String?,
        name = r['name_ml'] as String,
        relationType = r['relation_type'] as String?,
        relationName = r['relation_name_ml'] as String?,
        house = r['house_raw'] as String?,
        age = r['age'] == null ? null : _i(r['age']),
        gender = r['gender'] as String?,
        isOverseas = r['is_overseas'] as bool? ?? false,
        householdId = r['household_id'] as String?,
        householdLabel = r['household_label'] as String?,
        status = VoterStatus.parse(r['status']),
        employment = r['employment'] as String?,
        remark = r['remark'] as String? ?? '',
        total = _i(r['total_count']);

  final String id;
  final String partId;
  final int partNumber;
  final int section;
  final int serial;
  final String? epic;
  final String name;
  final String? relationType;
  final String? relationName;
  final String? house;
  final int? age;
  final String? gender;
  final bool isOverseas;
  final String? householdId;
  final String? householdLabel;
  final VoterStatus? status;
  final String? employment;
  final String remark;

  /// Rows matching the filter in all pages (from the database).
  final int total;

  String get relationLabel => switch (relationType) {
        'father' => 'Father',
        'mother' => 'Mother',
        'husband' => 'Husband',
        'wife' => 'Wife',
        _ => 'Relative',
      };

  String get genderShort => switch (gender) {
        'male' => 'M',
        'female' => 'F',
        'third_gender' => 'TG',
        _ => '',
      };
}

class VoterHousehold {
  VoterHousehold.fromRow(Map<String, dynamic> r)
      : id = r['id'] as String,
        partNumber = _i(r['part_number']),
        label = r['label_ml'] as String,
        houseNo = r['house_no'] as String?,
        isGuess = r['is_guess'] as bool? ?? true,
        members = _i(r['members']),
        men = _i(r['men']),
        women = _i(r['women']),
        firstTime = _i(r['first_time']),
        oldest = r['oldest'] == null ? null : _i(r['oldest']);

  final String id;
  final int partNumber;
  final String label;
  final String? houseNo;
  final bool isGuess;
  final int members;
  final int men;
  final int women;
  final int firstTime;
  final int? oldest;
}

class VoterSummary {
  VoterSummary.fromRow(Map<String, dynamic> r)
      : total = _i(r['total']),
        men = _i(r['men']),
        women = _i(r['women']),
        thirdGender = _i(r['third_gender']),
        firstTime = _i(r['first_time']),
        seniors = _i(r['seniors']),
        overseas = _i(r['overseas']),
        households = _i(r['households']),
        marked = _i(r['marked']);

  final int total;
  final int men;
  final int women;
  final int thirdGender;
  final int firstTime;
  final int seniors;
  final int overseas;
  final int households;
  final int marked;
}

class VoterData {
  VoterData._();

  static const int pageSize = 200;

  static Future<VoterSummary> summary(VoterScope scope) async {
    final rows = await Backend.db.rpc('voter_summary', params: scope.params) as List;
    return VoterSummary.fromRow((rows.first as Map).cast<String, dynamic>());
  }

  static Future<List<Voter>> list(VoterScope scope, VoterFilter filter, {int offset = 0}) async {
    final rows = await Backend.db.rpc('voter_list', params: {
      ...scope.params,
      ...filter.params,
      'p_limit': pageSize,
      'p_offset': offset,
    }) as List;
    return [for (final r in rows) Voter.fromRow((r as Map).cast<String, dynamic>())];
  }

  static Future<List<VoterHousehold>> households(VoterScope scope, {String search = ''}) async {
    final rows = await Backend.db.rpc('voter_households', params: {
      'p_part_id': scope.partId,
      'p_local_body_id': scope.localBodyId,
      'p_search': search.trim().isEmpty ? null : search.trim(),
    }) as List;
    return [for (final r in rows) VoterHousehold.fromRow((r as Map).cast<String, dynamic>())];
  }

  static Future<void> setNote(String voterId, {VoterStatus? status, String employment = '', String remark = ''}) =>
      Backend.db.rpc('voter_set_note', params: {
        'p_voter_id': voterId,
        'p_status': status?.db ?? '',
        'p_employment': employment,
        'p_remark': remark,
      });
}
