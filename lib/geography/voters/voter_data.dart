import 'package:flutter/material.dart' show Color, IconData, Icons, debugPrint;

import '../../l10n/l10n.dart' show AppLanguage, trAs;
import 'voter_demo.dart';


// Voters from official roll PDFs, plus what party workers record about them.
// The app never reads the voter tables directly: every call goes through a
// database function that checks the person's area and records the read in
// voter_access_log. Field updates are audited.

/// Which list to show: one booth, a whole local body, one ward, or one party
/// branch's voters (all of them, or those inside a local body).
class VoterScope {
  const VoterScope.booth(String this.partId) : localBodyId = null, wardId = null, branchId = null;
  const VoterScope.localBody(String this.localBodyId) : partId = null, wardId = null, branchId = null;
  const VoterScope.ward(String this.wardId) : partId = null, localBodyId = null, branchId = null;
  const VoterScope.branch(this.localBodyId, String this.branchId) : partId = null, wardId = null;

  /// Voters whose house is not linked to a branch yet.
  static const String noBranch = 'none';

  final String? partId;
  final String? localBodyId;
  final String? wardId;

  /// A branch (unit) id, or [noBranch].
  final String? branchId;

  Map<String, dynamic> get params => {
        'p_part_id': partId,
        'p_local_body_id': localBodyId,
        'p_ward_id': wardId,
        'p_branch_id': branchId,
      };
}

/// Totals by side, in five groups: the counts on every overview page.
/// Worked out from [VoterSide] (UDF and BJP share the last group).
enum VoterLeaning {
  supporter('supporter', 'Ours', Color(0xFFB80A0A)),
  leaningUs('leaning_us', 'Can win', Color(0xFFE0603A)),
  undecided('undecided', 'Neutral', Color(0xFF9A8F88)),
  leaningAway('leaning_away', 'Other', Color(0xFF5E5E5E)),
  opposed('opposed', 'UDF / BJP', Color(0xFF1F5FAE));

  const VoterLeaning(this.db, this._label, this.color);

  final String db;
  final String _label;
  /// "Other" here is people, so Malayalam says മറ്റുള്ളവർ.
  String get label => this == leaningAway ? trAs(_label, 'people') : _label;
  final Color color;

  bool get withUs => this == supporter || this == leaningUs;

  static VoterLeaning? parse(Object? v) => values.where((s) => s.db == v).firstOrNull;
}

/// Which side the voter is on, as the worker heard or saw in person. Never
/// guessed from a name, religion, caste or community.
enum VoterSide {
  ours('ours', 'Ours', Color(0xFFB3121B)),
  canWin('can_win', 'Can win', Color(0xFFE0603A)),
  neutral('neutral', 'Neutral', Color(0xFF9A8F88)),
  udf('udf', 'UDF', Color(0xFF1F5FAE)),
  bjp('bjp', 'BJP', Color(0xFFE8780C)),
  other('other', 'Other', Color(0xFF5E5E5E));

  const VoterSide(this.db, this._label, this.color);

  final String db;
  final String _label;
  /// "Other" here is people, so Malayalam says മറ്റുള്ളവർ.
  String get label => this == other ? trAs(_label, 'people') : _label;
  final Color color;

  /// The group it is counted in on the overview pages.
  VoterLeaning get bucket => switch (this) {
        ours => VoterLeaning.supporter,
        canWin => VoterLeaning.leaningUs,
        neutral => VoterLeaning.undecided,
        other => VoterLeaning.leaningAway,
        udf || bjp => VoterLeaning.opposed,
      };

  static VoterSide? parse(Object? v) => values.where((s) => s.db == v).firstOrNull;

  /// Notes made before sides: supporter, leaning to us and undecided move
  /// across; leaning away and opposed are asked again.
  static VoterSide? fromLeaning(Object? v) => switch (v) {
        'supporter' => ours,
        'leaning_us' => canWin,
        'undecided' => neutral,
        _ => null,
      };
}

/// The voter's community, only as they told it; optional.
enum VoterCommunity {
  hindu('hindu', 'Hindu'),
  muslim('muslim', 'Muslim'),
  christian('christian', 'Christian'),
  other('other', 'Other'),
  notTold('not_told', 'Not told');

  const VoterCommunity(this.db, this._label);

  final String db;
  final String _label;
  /// "Other" here is people, so Malayalam says മറ്റുള്ളവർ.
  String get label => this == other ? trAs(_label, 'people') : _label;

  static VoterCommunity? parse(Object? v) => values.where((s) => s.db == v).firstOrNull;
}

/// One-tap job choices, kept as codes. Older notes typed in words are read
/// back where they match.
enum VoterJob {
  govt('govt', 'Govt job'),
  private('private', 'Private job'),
  dailyWage('daily_wage', 'Daily wage'),
  gulf('gulf', 'Gulf / abroad'),
  farmer('farmer', 'Farmer'),
  fishing('fishing', 'Fishing'),
  business('business', 'Business'),
  homemaker('homemaker', 'Homemaker'),
  student('student', 'Student'),
  retired('retired', 'Retired'),
  noJob('no_job', 'No job');

  const VoterJob(this.db, this.label);

  final String db;
  final String label;

  static VoterJob? parse(String? v) {
    final t = (v ?? '').trim().toLowerCase();
    if (t.isEmpty) return null;
    for (final j in values) {
      if (j.db == t || j.label.toLowerCase() == t) return j;
    }
    return switch (t) {
      'government job' => govt,
      'working abroad' => gulf,
      'self-employed' => business,
      'unemployed' => noJob,
      _ => null,
    };
  }
}

/// Where the voter is now. Null means living here.
enum VoterStatus {
  abroad('abroad', 'Abroad', Icons.flight_takeoff_rounded),
  away('away', 'Elsewhere in India', Icons.train_rounded),
  shifted('shifted', 'Shifted for good', Icons.moving_rounded),
  married('married', 'Moved after marriage', Icons.favorite_border_rounded),
  died('died', 'Died', Icons.do_not_disturb_on_outlined),
  duplicate('duplicate', 'Duplicate entry', Icons.copy_all_rounded);

  const VoterStatus(this.db, this.label, this.icon);

  final String db;
  final String label;
  final IconData icon;

  /// Cannot vote from this booth: shown greyed out.
  bool get gone => this == died || this == duplicate || this == shifted || this == married;

  /// Lives somewhere else: a place can be noted.
  bool get hasPlace => this == abroad || this == away || this == shifted || this == married;

  /// Still votes here, so it matters whether they will come.
  bool get mayCome => this == abroad || this == away;

  static VoterStatus? parse(Object? v) => values.where((s) => s.db == v).firstOrNull;
}

/// Someone away from home: will they come to vote?
enum VotePlan {
  coming('coming', 'Coming to vote'),
  notComing('not_coming', 'Not coming'),
  notSure('not_sure', 'Not sure');

  const VotePlan(this.db, this.label);

  final String db;
  final String label;

  static VotePlan? parse(Object? v) => values.where((s) => s.db == v).firstOrNull;
}

/// "2026-03-01" for the database.
String? dbDate(DateTime? d) => d == null
    ? null
    : '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// The dates and places behind a voter's life: since when and where they
/// moved, when they died, birthday and wedding.
class VoterLife {
  const VoterLife({this.statusOn, this.statusPlace = '', this.votePlan, this.bornOn, this.weddingOn});

  VoterLife.fromRow(Map<String, dynamic> r)
      : statusOn = DateTime.tryParse(r['status_on'] as String? ?? ''),
        statusPlace = r['status_place'] as String? ?? '',
        votePlan = VotePlan.parse(r['vote_plan']),
        bornOn = DateTime.tryParse(r['born_on'] as String? ?? ''),
        weddingOn = DateTime.tryParse(r['wedding_on'] as String? ?? '');

  final DateTime? statusOn;
  final String statusPlace;
  final VotePlan? votePlan;
  final DateTime? bornOn;
  final DateTime? weddingOn;

  Map<String, dynamic> get params => {
        'status_on': dbDate(statusOn),
        'status_place': statusPlace.trim(),
        'vote_plan': votePlan?.db,
        'born_on': dbDate(bornOn),
        'wedding_on': dbDate(weddingOn),
      };

  @override
  bool operator ==(Object other) =>
      other is VoterLife &&
      other.statusOn == statusOn &&
      other.statusPlace.trim() == statusPlace.trim() &&
      other.votePlan == votePlan &&
      other.bornOn == bornOn &&
      other.weddingOn == weddingOn;

  @override
  int get hashCode => Object.hash(statusOn, statusPlace.trim(), votePlan, bornOn, weddingOn);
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
    this.side,
    this.community,
    this.job,
  });

  final String search;
  final String? gender;
  final int? ageMin;
  final int? ageMax;
  final bool overseasOnly;

  /// A [VoterStatus] db value, 'none' for living here, 'moved' (shifted or
  /// married), 'not_here' (abroad or elsewhere), or null for any.
  final String? status;

  /// A [VoterLeaning] db value, 'none' for not assessed, or null for any.
  final String? leaning;

  /// A [VoterNeed] db value or null.
  final String? need;

  /// true: updated by us; false: not updated yet; null: any.
  final bool? updated;
  final bool? hasPhone;
  final String? householdId;

  /// A [VoterSide], [VoterCommunity] or [VoterJob] db value, 'none' for not
  /// noted ('other' for a job typed in words), or null for any. Set from the
  /// dashboard.
  final String? side;
  final String? community;
  final String? job;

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
        side != null,
        community != null,
        job != null,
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
        side: side,
        community: community,
        job: job,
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
        'p_side': side,
        'p_community': community,
        'p_job': job,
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
        side = VoterSide.parse(r['side']) ?? VoterSide.fromLeaning(r['leaning']),
        community = VoterCommunity.parse(r['community']),
        status = VoterStatus.parse(r['status']),
        needs = (r['needs'] as List? ?? const []).map(VoterNeed.parse).whereType<VoterNeed>().toSet(),
        phone = r['phone'] as String?,
        employment = r['employment'] as String?,
        remark = r['remark'] as String? ?? '',
        updatedAt = DateTime.tryParse(r['updated_at'] as String? ?? '')?.toLocal(),
        updatedBy = r['updated_by_name'] as String?,
        branchName = r['branch_name'] as String?,
        life = VoterLife.fromRow(r),
        total = _i(r['total_count']);

  Voter._copy(
    Voter v, {
    required this.leaning,
    required this.side,
    required this.community,
    required this.status,
    required this.needs,
    required this.phone,
    required this.employment,
    required this.remark,
    required this.life,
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
        branchName = v.branchName,
        total = v.total;

  /// This voter after a save, without reloading the list.
  Voter withUpdate(VoterUpdate u, {String? by}) => Voter._copy(
        this,
        leaning: u.leaning,
        side: u.side,
        community: u.community,
        status: u.status,
        needs: u.needs,
        phone: u.phone.isEmpty ? null : u.phone,
        employment: u.employment.isEmpty ? null : u.employment,
        remark: u.remark,
        life: u.life,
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

  /// The party branch this voter's house is linked to.
  final String? branchName;

  // Our side: what party workers recorded.
  /// The group the voter is counted in (from [side]).
  final VoterLeaning? leaning;
  final VoterSide? side;
  final VoterCommunity? community;
  final VoterStatus? status;
  final Set<VoterNeed> needs;
  final String? phone;
  final String? employment;
  final String remark;
  final VoterLife life;
  final DateTime? updatedAt;
  final String? updatedBy;

  /// Rows matching the filter in all pages (from the database).
  final int total;

  /// Our side has recorded something about this voter.
  bool get isUpdated => updatedAt != null;

  VoterUpdate get update => VoterUpdate(
        side: side,
        community: community,
        status: status,
        needs: needs,
        phone: phone ?? '',
        employment: employment ?? '',
        remark: remark,
        life: life,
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
    this.side,
    this.community,
    this.status,
    this.needs = const {},
    this.phone = '',
    this.employment = '',
    this.remark = '',
    this.life = const VoterLife(),
  });

  final VoterSide? side;
  final VoterCommunity? community;
  final VoterStatus? status;
  final Set<VoterNeed> needs;
  final String phone;
  final String employment;
  final String remark;
  final VoterLife life;

  /// The group the side is counted in.
  VoterLeaning? get leaning => side?.bucket;

  bool get isEmpty =>
      life.bornOn == null &&
      life.weddingOn == null &&
      life.votePlan == null &&
      side == null &&
      community == null &&
      status == null &&
      needs.isEmpty &&
      phone.trim().isEmpty &&
      employment.trim().isEmpty &&
      remark.trim().isEmpty;

  @override
  bool operator ==(Object other) =>
      other is VoterUpdate &&
      other.side == side &&
      other.community == community &&
      other.status == status &&
      other.needs.length == needs.length &&
      other.needs.containsAll(needs) &&
      other.phone.trim() == phone.trim() &&
      other.employment.trim() == employment.trim() &&
      other.remark.trim() == remark.trim() &&
      other.life == life;

  @override
  int get hashCode =>
      Object.hash(side, community, status, needs.length, phone.trim(), employment.trim(), remark.trim(), life);
}

class VoterHousehold {
  VoterHousehold.fromRow(Map<String, dynamic> r)
      : id = r['id'] as String,
        partId = r['ac_part_id'] as String,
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
        followUp = _i(r['follow_up']),
        memberNames = r['member_names'] as String? ?? '',
        checkedBy = r['checked_by_name'] as String?,
        checkedAt = DateTime.tryParse(r['checked_at'] as String? ?? '')?.toLocal(),
        tharavadId = r['tharavad_id'] as String?,
        tharavadName = r['tharavad_name'] as String?,
        keyName = r['key_name'] as String?,
        influencerCount = _i(r['influencer_count']),
        others = _i(r['others']),
        maybeOnRoll = _i(r['maybe_on_roll']);

  final String id;
  final String partId;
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

  /// The oldest few members, for recognising the family in a list.
  final String memberNames;

  /// Who checked or last changed this family by hand (null while it is
  /// still the automatic guess from the roll).
  final String? checkedBy;
  final DateTime? checkedAt;

  /// The tharavad this family is linked into, if any.
  final String? tharavadId;
  final String? tharavadName;

  /// The member the family listens to.
  final String? keyName;

  /// People recorded as able to influence this family.
  final int influencerCount;

  /// People added by hand who are not on the roll.
  final int others;

  /// How many of them may have come on the roll since.
  final int maybeOnRoll;

  bool get allUpdated => members > 0 && updated >= members;

  /// Grouped by our side, not guessed from the roll.
  bool get isChecked => !isGuess;
}

/// Someone who may belong to a family: named as a member's relative on the
/// roll, or living at a house with the same name.
class FamilySuggestion {
  FamilySuggestion.fromRow(Map<String, dynamic> r)
      : id = r['id'] as String,
        serial = _i(r['serial_no']),
        name = r['name_ml'] as String,
        relationType = r['relation_type'] as String?,
        relationName = r['relation_name_ml'] as String?,
        house = r['house_raw'] as String?,
        age = r['age'] == null ? null : _i(r['age']),
        gender = r['gender'] as String?,
        familyId = r['household_id'] as String?,
        familyLabel = r['household_label'] as String?,
        familyMembers = _i(r['household_members']),
        familyIsGuess = r['household_is_guess'] as bool? ?? true,
        isRelative = r['reason'] == 'relative';

  final String id;
  final int serial;
  final String name;
  final String? relationType;
  final String? relationName;
  final String? house;
  final int? age;
  final String? gender;
  final String? familyId;
  final String? familyLabel;
  final int familyMembers;
  final bool familyIsGuess;

  /// Named as a relative (otherwise only the house name matches).
  final bool isRelative;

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
    final rows = await voterRpc('voter_summary', params: scope.params) as List;
    return VoterSummary.fromRow((rows.first as Map).cast<String, dynamic>());
  }

  static Future<List<Voter>> list(VoterScope scope, VoterFilter filter, {int offset = 0}) async {
    final rows = await voterRpc('voter_list', params: {
      ...scope.params,
      ...filter.params,
      'p_limit': pageSize,
      'p_offset': offset,
    }) as List;
    return [for (final r in rows) Voter.fromRow((r as Map).cast<String, dynamic>())];
  }

  static Future<List<VoterHousehold>> households(VoterScope scope, {String search = ''}) async {
    final rows = await voterRpc('voter_households', params: {
      'p_part_id': scope.partId,
      'p_local_body_id': scope.localBodyId,
      'p_search': search.trim().isEmpty ? null : search.trim(),
      'p_branch_id': scope.branchId,
    }) as List;
    return [for (final r in rows) VoterHousehold.fromRow((r as Map).cast<String, dynamic>())];
  }

  // ------------------------------------------------------------ families

  static Future<List<FamilySuggestion>> familySuggestions(String familyId) async {
    final rows = await voterRpc('voter_family_suggestions', params: {'p_household_id': familyId}) as List;
    return [for (final r in rows) FamilySuggestion.fromRow((r as Map).cast<String, dynamic>())];
  }

  /// Moves people into a family of the same booth. The family becomes ours.
  /// "Same for family": side and community for everyone in the voter's house.
  static Future<void> familyApply(String voterId, {VoterSide? side, VoterCommunity? community}) =>
      voterRpc('voter_family_apply', params: {
        'p_voter_id': voterId,
        'p_side': side?.db,
        'p_community': community?.db,
      });

  static Future<void> familyMove(List<String> voterIds, String familyId) =>
      voterRpc('voter_family_move', params: {'p_voter_ids': voterIds, 'p_household_id': familyId});

  /// Starts a new family with these people. Returns its id.
  static Future<String> familyNew(List<String> voterIds, {String? label}) async =>
      await voterRpc('voter_family_new', params: {'p_voter_ids': voterIds, 'p_label': label}) as String;

  /// Renames a family and marks it as checked.
  static Future<void> familyUpdate(String familyId, {String? label}) =>
      voterRpc('voter_family_update', params: {'p_household_id': familyId, 'p_label': label, 'p_checked': true});

  /// Saves our side's update. An empty update removes it, so the voter
  /// shows as not updated again.
  static Future<void> save(String voterId, VoterUpdate u) => voterRpc('voter_set_note', params: {
        'p_voter_id': voterId,
        // The group too, for the demo; the database works it out from the side.
        'p_leaning': u.leaning?.db,
        'p_side': u.side?.db,
        'p_community': u.community?.db,
        'p_status': u.status?.db,
        'p_needs': [for (final n in u.needs) n.db],
        'p_phone': u.phone.trim(),
        'p_employment': u.employment.trim(),
        'p_remark': u.remark.trim(),
        'p_life': u.life.params,
      });
}

// ----------------------------------------------------------- overview

/// One booth's totals for the overview (counts only).
/// People noted in the families of a booth who are not on its roll.
class OffRollCounts {
  const OffRollCounts({this.adults = 0, this.turning18 = 0, this.children = 0});

  OffRollCounts.fromRow(Map<String, dynamic> r)
      : adults = _i(r['adults']),
        turning18 = _i(r['turning18']),
        children = _i(r['children']);

  /// Adults not enrolled anywhere.
  final int adults;

  /// Children who turn 18 in the next 12 months.
  final int turning18;

  /// Everyone under 18.
  final int children;
}

/// The place a city booth is in, from the streets printed on its roll
/// ("Pattom part 1"). Not a ward: the roll does not say the ward.
class BoothPlace {
  BoothPlace.fromRow(Map<String, dynamic> r)
      : id = r['place_id'] as String,
        _en = r['name_en'] as String,
        _ml = r['name_ml'] as String,
        _also = [for (final x in r['also'] as List? ?? const []) (x as Map).cast<String, dynamic>()];

  final String id;
  final String _en;
  final String _ml;
  final List<Map<String, dynamic>> _also;

  String get name => AppLanguage.instance.isMalayalam ? _ml : _en;

  /// Other places some of the booth's voters live in.
  List<String> get also => [for (final x in _also) x[AppLanguage.instance.isMalayalam ? 'ml' : 'en'] as String];
}

/// Whether these booths are better listed place by place: all in one
/// corporation or town, with at least two booths to a place. A long list is
/// split even when some places have only one booth. Panchayat booths have no
/// place, so they stay one list.
bool groupByPlace(List<BoothOverview> booths) {
  if (booths.map((b) => b.localBodyId).toSet().length > 1) return false;
  final places = {for (final b in booths) if (b.place case final p?) p.id};
  if (places.length < 2) return false;
  return places.length * 2 <= booths.length || (booths.length > 30 && places.length * 4 <= booths.length * 3);
}

/// Booth numbers, runs written short: 91–102, 108, 109, 117.
String boothNumbers(List<BoothOverview> booths) {
  final n = [for (final b in booths) b.partNumber]..sort();
  final out = <String>[];
  for (var i = 0; i < n.length;) {
    var j = i;
    while (j + 1 < n.length && n[j + 1] == n[j] + 1) {
      j++;
    }
    if (j - i >= 2) {
      out.add('${n[i]}–${n[j]}');
    } else {
      out.addAll([for (var k = i; k <= j; k++) '${n[k]}']);
    }
    i = j + 1;
  }
  return out.join(', ');
}

class BoothOverview {
  BoothOverview.fromRow(Map<String, dynamic> r)
      : partId = r['part_id'] as String,
        districtId = r['district_id'] as String?,
        districtName = r['district_name'] as String?,
        acId = r['ac_id'] as String,
        acNumber = _i(r['ac_number']),
        acName = r['ac_name'] as String? ?? '',
        localBodyId = r['local_body_id'] as String?,
        localBodyName = r['local_body_name'] as String?,
        partNumber = _i(r['part_number']),
        stationName = r['station_name'] as String?,
        total = _i(r['total']),
        men = _i(r['men']),
        women = _i(r['women']),
        firstTime = _i(r['first_time']),
        seniors = _i(r['seniors']),
        households = _i(r['households']),
        updated = _i(r['updated']),
        leanings = {for (final l in VoterLeaning.values) l: _i(r[l.db])},
        udf = _i(r['udf']),
        bjp = _i(r['bjp']),
        statuses = {for (final s in VoterStatus.values) s: _i(r[s.db])},
        needs = {for (final n in VoterNeed.values) n: _i(r[n.db])},
        withPhone = _i(r['with_phone']),
        lastUpdate = DateTime.tryParse(r['last_update'] as String? ?? '')?.toLocal(),
        taluk = null,
        isSample = false;

  /// Sample figures for the demo overview (or a real booth placed in it).
  BoothOverview.sample({
    required this.partId,
    required this.districtId,
    required this.districtName,
    required this.acId,
    required this.acNumber,
    required this.acName,
    required this.localBodyId,
    required this.localBodyName,
    required this.partNumber,
    required this.stationName,
    required this.total,
    required this.men,
    required this.women,
    required this.firstTime,
    required this.seniors,
    required this.households,
    required this.updated,
    required this.leanings,
    required this.statuses,
    required this.needs,
    required this.withPhone,
    required this.lastUpdate,
    required this.taluk,
    this.udf = 0,
    this.bjp = 0,
    this.isSample = true,
  });

  /// This real booth, placed in the sample state under the given names.
  BoothOverview placedAs({
    required String districtId,
    required String districtName,
    required String acId,
    required String? localBodyId,
    required String? taluk,
  }) =>
      BoothOverview.sample(
        partId: partId,
        districtId: districtId,
        districtName: districtName,
        acId: acId,
        acNumber: acNumber,
        acName: acName,
        localBodyId: localBodyId,
        localBodyName: localBodyName,
        partNumber: partNumber,
        stationName: stationName,
        total: total,
        men: men,
        women: women,
        firstTime: firstTime,
        seniors: seniors,
        households: households,
        updated: updated,
        leanings: leanings,
        statuses: statuses,
        needs: needs,
        withPhone: withPhone,
        lastUpdate: lastUpdate,
        taluk: taluk,
        udf: udf,
        bjp: bjp,
        isSample: false,
      )
        ..offRoll = offRoll
        ..place = place;

  final String partId;
  final String? districtId;
  final String? districtName;
  final String acId;
  final int acNumber;
  final String acName;
  final String? localBodyId;
  final String? localBodyName;
  final int partNumber;
  final String? stationName;
  final int total;
  final int men;
  final int women;
  final int firstTime;
  final int seniors;
  final int households;
  final int updated;
  final Map<VoterLeaning, int> leanings;
  final Map<VoterStatus, int> statuses;
  final Map<VoterNeed, int> needs;
  final int withPhone;
  final DateTime? lastUpdate;

  /// Of those against us, which front. Set after loading; 0 where the count
  /// does not say.
  int udf;
  int bjp;

  /// Revenue taluk (sample data only for now).
  final String? taluk;

  /// Made-up figures for the demo, not from a roll.
  final bool isSample;

  /// Only loaded where the page shows them.
  OffRollCounts offRoll = const OffRollCounts();

  /// Null outside cities, and where the roll prints no place.
  BoothPlace? place;

  double get progress => total == 0 ? 0 : updated / total;
  int get withUs => (leanings[VoterLeaning.supporter] ?? 0) + (leanings[VoterLeaning.leaningUs] ?? 0);
  int get assessed => leanings.values.fold(0, (a, b) => a + b);
}

/// Totals over many booths.
class OverviewTotals {
  OverviewTotals(List<BoothOverview> booths)
      : booths = booths.length,
        constituencies = booths.map((b) => b.acId).toSet().length,
        total = booths.fold(0, (a, b) => a + b.total),
        men = booths.fold(0, (a, b) => a + b.men),
        women = booths.fold(0, (a, b) => a + b.women),
        firstTime = booths.fold(0, (a, b) => a + b.firstTime),
        seniors = booths.fold(0, (a, b) => a + b.seniors),
        households = booths.fold(0, (a, b) => a + b.households),
        updated = booths.fold(0, (a, b) => a + b.updated),
        withPhone = booths.fold(0, (a, b) => a + b.withPhone),
        udf = booths.fold(0, (a, b) => a + b.udf),
        bjp = booths.fold(0, (a, b) => a + b.bjp),
        leanings = {
          for (final l in VoterLeaning.values) l: booths.fold(0, (a, b) => a + (b.leanings[l] ?? 0)),
        },
        statuses = {
          for (final s in VoterStatus.values) s: booths.fold(0, (a, b) => a + (b.statuses[s] ?? 0)),
        },
        needs = {
          for (final n in VoterNeed.values) n: booths.fold(0, (a, b) => a + (b.needs[n] ?? 0)),
        },
        lastUpdate = booths
            .map((b) => b.lastUpdate)
            .whereType<DateTime>()
            .fold<DateTime?>(null, (a, b) => a == null || b.isAfter(a) ? b : a);

  /// Totals of totals (e.g. all districts on the map).
  OverviewTotals.sum(Iterable<OverviewTotals> parts)
      : booths = parts.fold(0, (a, b) => a + b.booths),
        constituencies = parts.fold(0, (a, b) => a + b.constituencies),
        total = parts.fold(0, (a, b) => a + b.total),
        men = parts.fold(0, (a, b) => a + b.men),
        women = parts.fold(0, (a, b) => a + b.women),
        firstTime = parts.fold(0, (a, b) => a + b.firstTime),
        seniors = parts.fold(0, (a, b) => a + b.seniors),
        households = parts.fold(0, (a, b) => a + b.households),
        updated = parts.fold(0, (a, b) => a + b.updated),
        withPhone = parts.fold(0, (a, b) => a + b.withPhone),
        udf = parts.fold(0, (a, b) => a + b.udf),
        bjp = parts.fold(0, (a, b) => a + b.bjp),
        leanings = {for (final l in VoterLeaning.values) l: parts.fold(0, (a, b) => a + (b.leanings[l] ?? 0))},
        statuses = {for (final s in VoterStatus.values) s: parts.fold(0, (a, b) => a + (b.statuses[s] ?? 0))},
        needs = {for (final n in VoterNeed.values) n: parts.fold(0, (a, b) => a + (b.needs[n] ?? 0))},
        lastUpdate = parts
            .map((p) => p.lastUpdate)
            .whereType<DateTime>()
            .fold<DateTime?>(null, (a, b) => a == null || b.isAfter(a) ? b : a);

  final int booths;
  final int constituencies;
  final int total;
  final int men;
  final int women;
  final int firstTime;
  final int seniors;
  final int households;
  final int updated;
  final int withPhone;
  final int udf;
  final int bjp;
  final Map<VoterLeaning, int> leanings;
  final Map<VoterStatus, int> statuses;
  final Map<VoterNeed, int> needs;
  final DateTime? lastUpdate;

  int get assessed => leanings.values.fold(0, (a, b) => a + b);
  int get withUs => (leanings[VoterLeaning.supporter] ?? 0) + (leanings[VoterLeaning.leaningUs] ?? 0);
}

/// A party worker's field updates in one booth (the app totals them).
class WorkerBooth {
  WorkerBooth.fromRow(Map<String, dynamic> r)
      : name = r['member_name'] as String? ?? 'Unknown',
        partId = r['part_id'] as String,
        updated = _i(r['updated']),
        today = _i(r['today']),
        thisWeek = _i(r['this_week']),
        lastAt = DateTime.tryParse(r['last_at'] as String? ?? '')?.toLocal();

  const WorkerBooth.sample({
    required this.name,
    required this.partId,
    required this.updated,
    required this.today,
    required this.thisWeek,
    required this.lastAt,
  });

  final String name;
  final String partId;
  final int updated;
  final int today;
  final int thisWeek;
  final DateTime? lastAt;
}

/// A party worker's field updates over an area.
class VoterWorker {
  VoterWorker(this.name, List<WorkerBooth> rows)
      : updated = rows.fold(0, (a, b) => a + b.updated),
        today = rows.fold(0, (a, b) => a + b.today),
        thisWeek = rows.fold(0, (a, b) => a + b.thisWeek),
        booths = rows.length,
        lastAt = rows
            .map((r) => r.lastAt)
            .whereType<DateTime>()
            .fold<DateTime?>(null, (a, b) => a == null || b.isAfter(a) ? b : a);

  /// Workers active in the given booths, most updates first.
  static List<VoterWorker> forBooths(List<WorkerBooth> rows, Set<String> partIds) {
    final by = <String, List<WorkerBooth>>{};
    for (final r in rows) {
      if (partIds.contains(r.partId)) by.putIfAbsent(r.name, () => []).add(r);
    }
    final list = [for (final e in by.entries) VoterWorker(e.key, e.value)];
    list.sort((a, b) => b.updated.compareTo(a.updated));
    return list;
  }

  final String name;
  final int updated;
  final int today;
  final int thisWeek;
  final int booths;
  final DateTime? lastAt;
}

/// A ward: voters from the SEC ward roll (when loaded) and its linked booths.
class WardOverview {
  WardOverview.fromRow(Map<String, dynamic> r)
      : wardId = r['ward_id'] as String,
        localBodyId = r['local_body_id'] as String,
        number = _i(r['ward_number']),
        name = r['ward_name'] as String?,
        nameMl = r['ward_name_ml'] as String?,
        total = _i(r['total']),
        updated = _i(r['updated']),
        withUs = _i(r['with_us']),
        undecided = _i(r['undecided']),
        against = _i(r['against']),
        linked = [
          for (final b in (r['linked_booths'] as List? ?? const []))
            (
              partId: (b as Map)['part_id'] as String,
              number: _i(b['part_number']),
              verified: b['status'] == 'verified',
            ),
        ],
        isSample = false;

  WardOverview.sample({
    required this.wardId,
    required this.localBodyId,
    required this.number,
    required this.name,
    required this.nameMl,
    required this.total,
    required this.updated,
    required this.withUs,
    required this.undecided,
    required this.against,
    required this.linked,
  }) : isSample = true;

  final String wardId;
  final String localBodyId;
  final int number;
  final String? name;
  final String? nameMl;
  final int total;
  final int updated;
  final int withUs;
  final int undecided;
  final int against;
  final List<({String partId, int number, bool verified})> linked;
  final bool isSample;
}

/// One of the latest field updates.
class RecentUpdate {
  RecentUpdate.fromRow(Map<String, dynamic> r)
      : voterId = r['voter_id'] as String,
        partId = r['part_id'] as String,
        partNumber = _i(r['part_number']),
        serial = _i(r['serial_no']),
        name = r['name_ml'] as String,
        nameEn = r['name_en'] as String?,
        age = r['age'] == null ? null : _i(r['age']),
        gender = r['gender'] as String?,
        leaning = VoterLeaning.parse(r['leaning']),
        status = VoterStatus.parse(r['status']),
        needs = (r['needs'] as List? ?? const []).map(VoterNeed.parse).whereType<VoterNeed>().toSet(),
        by = r['updated_by_name'] as String?,
        at = DateTime.tryParse(r['updated_at'] as String? ?? '')?.toLocal() ?? DateTime.now();

  final String voterId;
  final String partId;
  final int partNumber;
  final int serial;
  final String name;
  final String? nameEn;
  final int? age;
  final String? gender;
  final VoterLeaning? leaning;
  final VoterStatus? status;
  final Set<VoterNeed> needs;
  final String? by;
  final DateTime at;
}

class VoterOverviewData {
  VoterOverviewData._();

  /// [people]: also the people noted who are not on the roll.
  static Future<List<BoothOverview>> booths({bool people = false}) async {
    final r = await Future.wait([
      voterRpc('voter_overview').then((v) => v as List),
      _places(),
      _sides(),
      if (people) voterRpc('voter_off_roll_counts').then((v) => v as List),
    ]);
    final places = {
      for (final x in r[1]) (x as Map)['part_id'] as String: BoothPlace.fromRow(x.cast<String, dynamic>()),
    };
    final off = {
      if (people)
        for (final x in r[3]) (x as Map)['part_id'] as String: OffRollCounts.fromRow(x.cast<String, dynamic>()),
    };
    final sides = {
      for (final x in r[2]) (x as Map)['part_id'] as String: (_i(x['udf']), _i(x['bjp'])),
    };
    return [
      for (final x in r[0])
        if (BoothOverview.fromRow((x as Map).cast<String, dynamic>()) case final b)
          b
            ..udf = sides[b.partId]?.$1 ?? b.udf
            ..bjp = sides[b.partId]?.$2 ?? b.bjp
            ..offRoll = off[b.partId] ?? const OffRollCounts()
            ..place = places[b.partId],
    ];
  }

  /// Booths are still listed, only not by place, when this fails.
  static Future<List> _places() async {
    try {
      return await voterRpc('voter_places') as List;
    } catch (e) {
      debugPrint('voter_places: $e');
      return const [];
    }
  }

  /// UDF and BJP apart; on a database without this count they stay together.
  static Future<List> _sides() async {
    try {
      return await voterRpc('voter_side_counts') as List;
    } catch (e) {
      debugPrint('voter_side_counts: $e');
      return const [];
    }
  }

  static Future<List<WorkerBooth>> workers() async {
    final rows = await voterRpc('voter_workers') as List;
    return [for (final r in rows) WorkerBooth.fromRow((r as Map).cast<String, dynamic>())];
  }

  static Future<List<WardOverview>> wards() async {
    final rows = await voterRpc('voter_overview_wards') as List;
    return [for (final r in rows) WardOverview.fromRow((r as Map).cast<String, dynamic>())];
  }

  static Future<List<RecentUpdate>> recent({int limit = 30}) async {
    final rows = await voterRpc('voter_recent_updates', params: {'p_limit': limit}) as List;
    return [for (final r in rows) RecentUpdate.fromRow((r as Map).cast<String, dynamic>())];
  }

  /// The full voter row for one update, to open it.
  static Future<Voter?> voter(RecentUpdate u) async {
    final list = await VoterData.list(VoterScope.booth(u.partId), VoterFilter(search: '${u.serial}'));
    return list.where((v) => v.id == u.voterId).firstOrNull;
  }
}
