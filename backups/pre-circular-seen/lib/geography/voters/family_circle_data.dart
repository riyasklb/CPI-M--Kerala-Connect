import '../../backend/backend.dart';
import 'voter_data.dart';

// Tharavads, key people and influence around a family. Read and changed only
// through database functions that check the person's area and log every
// call. People are kept by voter ID, so a newer roll keeps the links.

int _i(Object? v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;
List<Map<String, dynamic>> _list(Object? v) =>
    [for (final x in (v as List? ?? const [])) (x as Map).cast<String, dynamic>()];

/// A family in one line: counts, leanings, key person.
class FamilyBrief {
  FamilyBrief.fromJson(Map<String, dynamic> j)
      : id = j['id'] as String,
        partId = j['part_id'] as String,
        partNumber = _i(j['part_number']),
        label = j['label'] as String? ?? '–',
        isChecked = j['is_checked'] as bool? ?? false,
        tharavadId = j['tharavad_id'] as String?,
        members = _i(j['members']),
        names = j['names'] as String? ?? '',
        withUs = _i(j['with_us']),
        undecided = _i(j['undecided']),
        against = _i(j['against']),
        updated = _i(j['updated']),
        keyId = (j['key'] as Map?)?['id'] as String?,
        keyName = (j['key'] as Map?)?['name'] as String?;

  final String id;
  final String partId;
  final int partNumber;
  final String label;
  final bool isChecked;
  final String? tharavadId;
  final int members;
  final String names;
  final int withUs;
  final int undecided;
  final int against;
  final int updated;
  final String? keyId;
  final String? keyName;

  /// For opening the family page.
  VoterHousehold get asHousehold => VoterHousehold.fromRow({
        'id': id,
        'ac_part_id': partId,
        'part_number': partNumber,
        'label_ml': label,
        'is_guess': !isChecked,
        'members': members,
        'updated': updated,
        'with_us': withUs,
        'undecided': undecided,
        'against': against,
        'member_names': names,
        'tharavad_id': tharavadId,
        'key_name': keyName,
      });
}

/// A voter in one line, with their family and our side's leaning.
class PersonBrief {
  PersonBrief.fromJson(Map<String, dynamic> j)
      : id = j['id'] as String,
        name = j['name'] as String? ?? '',
        age = j['age'] == null ? null : _i(j['age']),
        gender = j['gender'] as String?,
        serial = _i(j['serial']),
        house = j['house'] as String?,
        leaning = VoterLeaning.parse(j['leaning']),
        familyId = j['family_id'] as String?,
        familyLabel = j['family_label'] as String?;

  final String id;
  final String name;
  final int? age;
  final String? gender;
  final int serial;
  final String? house;
  final VoterLeaning? leaning;
  final String? familyId;
  final String? familyLabel;
}

/// Someone who can influence a family (or one member of it).
class InfluenceLink {
  InfluenceLink.fromJson(Map<String, dynamic> j)
      : id = j['id'] as String,
        note = j['note'] as String? ?? '',
        familyId = j['family_id'] as String?,
        familyLabel = j['family_label'] as String?,
        person = j['voter'] == null ? null : PersonBrief.fromJson((j['voter'] as Map).cast<String, dynamic>()),
        targetId = (j['target'] as Map?)?['id'] as String?,
        targetName = (j['target'] as Map?)?['name'] as String?,
        by = j['by'] as String?;

  final String id;
  final String note;
  final String? familyId;
  final String? familyLabel;

  /// Null when the voter is no longer on the roll.
  final PersonBrief? person;

  /// One member of the family; null means the whole family.
  final String? targetId;
  final String? targetName;
  final String? by;
}

/// A family this family's members can influence.
class OutgoingInfluence {
  OutgoingInfluence.fromJson(Map<String, dynamic> j)
      : id = j['id'] as String,
        note = j['note'] as String? ?? '',
        byMember = j['by_member'] as String? ?? '',
        byMemberId = j['by_member_id'] as String?,
        family = FamilyBrief.fromJson((j['family'] as Map).cast<String, dynamic>()),
        targetName = j['target'] as String?;

  final String id;
  final String note;
  final String byMember;
  final String? byMemberId;
  final FamilyBrief family;
  final String? targetName;
}

/// A family found on the roll to be related, and how.
class RelatedFamily {
  RelatedFamily.fromJson(Map<String, dynamic> j)
      : family = FamilyBrief.fromJson((j['family'] as Map).cast<String, dynamic>()),
        links = [for (final l in (j['links'] as List? ?? const [])) '$l'];

  final FamilyBrief family;
  final List<String> links;
}

class TharavadBrief {
  TharavadBrief.fromJson(Map<String, dynamic> j)
      : id = j['id'] as String,
        name = j['name'] as String? ?? '',
        note = j['note'] as String? ?? '',
        families = [for (final f in _list(j['families'])) FamilyBrief.fromJson(f)],
        influencers = [for (final x in _list(j['influencers'])) InfluenceLink.fromJson(x)];

  final String id;
  final String name;
  final String note;

  /// In the family circle: the other families. On the tharavad page: all.
  final List<FamilyBrief> families;
  final List<InfluenceLink> influencers;

  int get voters => families.fold(0, (a, f) => a + f.members);
}

class FamilyCircle {
  FamilyCircle.fromJson(Map<String, dynamic> j)
      : family = FamilyBrief.fromJson((j['family'] as Map).cast<String, dynamic>()),
        tharavad = j['tharavad'] == null ? null : TharavadBrief.fromJson((j['tharavad'] as Map).cast<String, dynamic>()),
        related = [for (final r in _list(j['related'])) RelatedFamily.fromJson(r)],
        influencers = [for (final x in _list(j['influencers'])) InfluenceLink.fromJson(x)],
        influences = [for (final x in _list(j['influences'])) OutgoingInfluence.fromJson(x)];

  final FamilyBrief family;
  final TharavadBrief? tharavad;
  final List<RelatedFamily> related;
  final List<InfluenceLink> influencers;
  final List<OutgoingInfluence> influences;
}

class FamilyCircleData {
  FamilyCircleData._();

  static Map<String, dynamic> _map(Object? r) => (r as Map).cast<String, dynamic>();

  static Future<FamilyCircle> circle(String familyId) async =>
      FamilyCircle.fromJson(_map(await Backend.db.rpc('voter_family_circle', params: {'p_household_id': familyId})));

  static Future<TharavadBrief> tharavad(String tharavadId) async =>
      TharavadBrief.fromJson(_map(await Backend.db.rpc('voter_tharavad', params: {'p_tharavad_id': tharavadId})));

  /// Links families into one tharavad (an existing one, or a new one).
  static Future<String> link(List<String> familyIds, {String? name, String? tharavadId}) async =>
      await Backend.db.rpc('voter_tharavad_link',
          params: {'p_household_ids': familyIds, 'p_name': name, 'p_tharavad_id': tharavadId}) as String;

  static Future<void> unlink(String familyId) =>
      Backend.db.rpc('voter_tharavad_unlink', params: {'p_household_id': familyId});

  static Future<void> renameTharavad(String id, String name, {String? note}) =>
      Backend.db.rpc('voter_tharavad_rename', params: {'p_tharavad_id': id, 'p_name': name, 'p_note': note});

  /// The member the family listens to (null clears it).
  static Future<void> setKey(String familyId, String? voterId) =>
      Backend.db.rpc('voter_family_set_key', params: {'p_household_id': familyId, 'p_voter_id': voterId});

  static Future<void> addInfluence(String voterId, String familyId, {String? targetVoterId, String note = ''}) =>
      Backend.db.rpc('voter_influence_add', params: {
        'p_voter_id': voterId,
        'p_household_id': familyId,
        'p_target_voter_id': targetVoterId,
        'p_note': note.trim(),
      });

  static Future<void> removeInfluence(String id) => Backend.db.rpc('voter_influence_remove', params: {'p_id': id});
}
