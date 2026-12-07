import 'package:flutter/material.dart' show Color, IconData, Icons;

import '../../backend/backend.dart';

// Voters from official roll PDFs, plus what party workers record about them.
// The app never reads the voter tables directly: every call goes through a
// database function that checks the person's area and records the read in
// voter_access_log. Field updates are audited.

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

/// What the worker saw or heard from the voter in person. Never guessed
/// from a name, religion, caste or community.
enum VoterLeaning {
  supporter('supporter', 'Supporter', Color(0xFFB80A0A)),
  leaningUs('leaning_us', 'Leaning to us', Color(0xFFE0603A)),
  undecided('undecided', 'Undecided', Color(0xFFC77700)),
  leaningAway('leaning_away', 'Leaning away', Color(0xFF5B7083)),
  opposed('opposed', 'Opposed', Color(0xFF3B3B3B));

  const VoterLeaning(this.db, this.label, this.color);

  final String db;
  final String label;
  final Color color;

  bool get withUs => this == supporter || this == leaningUs;

  static VoterLeaning? parse(Object? v) => values.where((s) => s.db == v).firstOrNull;
}

/// Where the voter is now. Null means living here.
enum VoterStatus {
  abroad('abroad', 'Abroad', Icons.flight_takeoff_rounded),
  away('away', 'Elsewhere in India', Icons.train_rounded),
  shifted('shifted', 'Shifted for good', Icons.moving_rounded),
  died('died', 'Died', Icons.do_not_disturb_on_outlined),
  duplicate('duplicate', 'Duplicate entry', Icons.copy_all_rounded);

  const VoterStatus(this.db, this.label, this.icon);

  final String db;
  final String label;
  final IconData icon;

  /// Cannot vote from this booth: shown greyed out.
  bool get gone => this == died || this == duplicate || this == shifted;

  static VoterStatus? parse(Object? v) => values.where((s) => s.db == v).firstOrNull;
}

/// Practical help for polling day and the roll.
enum VoterNeed {
  transport('transport', 'Transport to booth', Icons.directions_car_rounded),
  homeVote('home_vote', 'Can\'t reach booth (home voting)', Icons.home_rounded),
  correction('correction', 'Roll correction needed', Icons.edit_note_rounded),
  followUp('follow_up', 'Visit again', Icons.replay_rounded);

  const VoterNeed(this.db, this.label, this.icon);

  final String db;
  final String label;
  final IconData icon;

  static VoterNeed? parse(Object? v) => values.where((s) => s.db == v).firstOrNull;
}

/// Filters for the voter list. Null fields mean "any".
class VoterFilter {
  const VoterFilter({
    this.search = '',
    this.gender,
    this.ageMin,
    this.ageMax,
    this.overseasOnly = false,
    this.status,
    this.leaning,
    this.need,
    this.updated,
    this.hasPhone,
    this.householdId,
  });

  final String search;
  final String? gender;
  final int? ageMin;
  final int? ageMax;
  final bool overseasOnly;

  /// A [VoterStatus] db value, 'none' for living here, or null for any.
  final String? status;

  /// A [VoterLeaning] db value, 'none' for not assessed, or null for any.
  final String? leaning;

  /// A [VoterNeed] db value or null.
  final String? need;

  /// true: updated by us; false: not updated yet; null: any.
  final bool? updated;
  final bool? hasPhone;
  final String? householdId;

  /// Filters other than search, for the "Filters (3)" count.
  int get count => [
        gender != null,
        ageMin != null || ageMax != null,
        overseasOnly,
        status != null,
        leaning != null,
        need != null,
        updated != null,
        hasPhone != null,
      ].where((on) => on).length;

  bool get isEmpty => search.trim().isEmpty && count == 0;

  VoterFilter copyWith({
    String? search,
    Object? gender = _keep,
    Object? ageMin = _keep,
    Object? ageMax = _keep,
    bool? overseasOnly,
    Object? status = _keep,
    Object? leaning = _keep,
    Object? need = _keep,
    Object? updated = _keep,
    Object? hasPhone = _keep,
  }) =>
      VoterFilter(
        search: search ?? this.search,
        gender: gender == _keep ? this.gender : gender as String?,
        ageMin: ageMin == _keep ? this.ageMin : ageMin as int?,
        ageMax: ageMax == _keep ? this.ageMax : ageMax as int?,
        overseasOnly: overseasOnly ?? this.overseasOnly,
        status: status == _keep ? this.status : status as String?,
        leaning: leaning == _keep ? this.leaning : leaning as String?,
        need: need == _keep ? this.need : need as String?,
        updated: updated == _keep ? this.updated : updated as bool?,
        hasPhone: hasPhone == _keep ? this.hasPhone : hasPhone as bool?,
        householdId: householdId,
      );

  /// Same search, no other filters.
  VoterFilter cleared() => VoterFilter(search: search, householdId: householdId);

  static const Object _keep = Object();

  Map<String, dynamic> get params => {
        'p_search': search.trim().isEmpty ? null : search.trim(),
        'p_gender': gender,
        'p_age_min': ageMin,
        'p_age_max': ageMax,
        'p_section': overseasOnly ? 999 : null,
        'p_household_id': householdId,
        'p_status': status,
        'p_leaning': leaning,
        'p_need': need,
        'p_updated': updated,
        'p_has_phone': hasPhone,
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
        nameEn = r['name_en'] as String?,
        relationType = r['relation_type'] as String?,
        relationName = r['relation_name_ml'] as String?,
        house = r['house_raw'] as String?,
        age = r['age'] == null ? null : _i(r['age']),
        gender = r['gender'] as String?,
        isOverseas = r['is_overseas'] as bool? ?? false,
        householdId = r['household_id'] as String?,
        householdLabel = r['household_label'] as String?,
        leaning = VoterLeaning.parse(r['leaning']),
        status = VoterStatus.parse(r['status']),
        needs = (r['needs'] as List? ?? const []).map(VoterNeed.parse).whereType<VoterNeed>().toSet(),
        phone = r['phone'] as String?,
        employment = r['employment'] as String?,
        remark = r['remark'] as String? ?? '',
        updatedAt = DateTime.tryParse(r['updated_at'] as String? ?? '')?.toLocal(),
        updatedBy = r['updated_by_name'] as String?,
        total = _i(r['total_count']);

  Voter._copy(
    Voter v, {
    required this.leaning,
    required this.status,
    required this.needs,
    required this.phone,
    required this.employment,
    required this.remark,
    required this.updatedAt,
    required this.updatedBy,
  })  : id = v.id,
        partId = v.partId,
        partNumber = v.partNumber,
        section = v.section,
        serial = v.serial,
        epic = v.epic,
        name = v.name,
        nameEn = v.nameEn,
        relationType = v.relationType,
        relationName = v.relationName,
        house = v.house,
        age = v.age,
        gender = v.gender,
        isOverseas = v.isOverseas,
        householdId = v.householdId,
        householdLabel = v.householdLabel,
        total = v.total;

  /// This voter after a save, without reloading the list.
  Voter withUpdate(VoterUpdate u, {String? by}) => Voter._copy(
        this,
        leaning: u.leaning,
        status: u.status,
        needs: u.needs,
        phone: u.phone.isEmpty ? null : u.phone,
        employment: u.employment.isEmpty ? null : u.employment,
        remark: u.remark,
        updatedAt: u.isEmpty ? null : DateTime.now(),
        updatedBy: u.isEmpty ? null : by,
      );

  final String id;
  final String partId;
  final int partNumber;
  final int section;
  final int serial;
  final String? epic;
  final String name;

  /// The name in English letters, worked out from the Malayalam (approximate).
  final String? nameEn;
  final String? relationType;
  final String? relationName;
  final String? house;
  final int? age;
  final String? gender;
  final bool isOverseas;
  final String? householdId;
  final String? householdLabel;

  // Our side: what party workers recorded.
  final VoterLeaning? leaning;
  final VoterStatus? status;
  final Set<VoterNeed> needs;
  final String? phone;
  final String? employment;
  final String remark;
  final DateTime? updatedAt;
  final String? updatedBy;

  /// Rows matching the filter in all pages (from the database).
  final int total;

  /// Our side has recorded something about this voter.
  bool get isUpdated => updatedAt != null;

  VoterUpdate get update => VoterUpdate(
        leaning: leaning,
        status: status,
        needs: needs,
        phone: phone ?? '',
        employment: employment ?? '',
        remark: remark,
      );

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

  String get genderLabel => switch (gender) {
        'male' => 'Man',
        'female' => 'Woman',
        'third_gender' => 'Third gender',
        _ => '',
      };
}

/// The editable part of a voter: what our side records.
class VoterUpdate {
  const VoterUpdate({
    this.leaning,
    this.status,
    this.needs = const {},
    this.phone = '',
    this.employment = '',
    this.remark = '',
  });

  final VoterLeaning? leaning;
  final VoterStatus? status;
  final Set<VoterNeed> needs;
  final String phone;
  final String employment;
  final String remark;

  bool get isEmpty =>
      leaning == null &&
      status == null &&
      needs.isEmpty &&
      phone.trim().isEmpty &&
      employment.trim().isEmpty &&
      remark.trim().isEmpty;

  @override
  bool operator ==(Object other) =>
      other is VoterUpdate &&
      other.leaning == leaning &&
      other.status == status &&
      other.needs.length == needs.length &&
      other.needs.containsAll(needs) &&
      other.phone.trim() == phone.trim() &&
      other.employment.trim() == employment.trim() &&
      other.remark.trim() == remark.trim();

  @override
  int get hashCode => Object.hash(leaning, status, needs.length, phone.trim(), employment.trim(), remark.trim());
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
        oldest = r['oldest'] == null ? null : _i(r['oldest']),
        updated = _i(r['updated']),
        withUs = _i(r['with_us']),
        undecided = _i(r['undecided']),
        against = _i(r['against']),
        followUp = _i(r['follow_up']);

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
  final int updated;
  final int withUs;
  final int undecided;
  final int against;
  final int followUp;

  bool get allUpdated => updated >= members;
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
        updated = _i(r['updated']),
        leanings = {for (final l in VoterLeaning.values) l: _i(r[l.db])},
        statuses = {for (final s in VoterStatus.values) s: _i(r[s.db])},
        needs = {for (final n in VoterNeed.values) n: _i(r[n.db])},
        withPhone = _i(r['with_phone']);

  final int total;
  final int men;
  final int women;
  final int thirdGender;
  final int firstTime;
  final int seniors;
  final int overseas;
  final int households;
  final int updated;
  final Map<VoterLeaning, int> leanings;
  final Map<VoterStatus, int> statuses;
  final Map<VoterNeed, int> needs;
  final int withPhone;

  int get assessed => leanings.values.fold(0, (a, b) => a + b);
  double get progress => total == 0 ? 0 : updated / total;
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

  /// Saves our side's update. An empty update removes it, so the voter
  /// shows as not updated again.
  static Future<void> save(String voterId, VoterUpdate u) => Backend.db.rpc('voter_set_note', params: {
        'p_voter_id': voterId,
        'p_leaning': u.leaning?.db,
        'p_status': u.status?.db,
        'p_needs': [for (final n in u.needs) n.db],
        'p_phone': u.phone.trim(),
        'p_employment': u.employment.trim(),
        'p_remark': u.remark.trim(),
      });
}
