// Booths and wards: plain records read from the geography tables.
//
// Two official datasets stay apart here, as in the database:
//   * SEC local-body polling stations ([GeoStation]) belong to a ward.
//   * ECI Assembly booths ([GeoPart]) belong to an Assembly constituency.
// [GeoMapping] is the only link between a ward and a booth.

enum GeoStatus {
  verified('verified', 'Verified'),
  unverified('unverified', 'Not checked'),
  candidate('candidate', 'Suggested'),
  rejected('rejected', 'Rejected');

  const GeoStatus(this.db, this.label);

  final String db;
  final String label;

  static GeoStatus parse(Object? v) =>
      values.firstWhere((s) => s.db == v, orElse: () => GeoStatus.unverified);

  /// Waiting for someone who can verify.
  bool get needsReview => this == unverified || this == candidate;
}

DateTime? _date(Object? v) => v == null ? null : DateTime.tryParse(v as String);
int? _int(Object? v) => v == null ? null : (v as num).toInt();

class GeoLocalBody {
  GeoLocalBody.fromRow(Map<String, dynamic> r)
      : id = r['id'] as String,
        name = r['name'] as String,
        nameMl = r['name_ml'] as String?,
        secCode = r['sec_code'] as String?,
        bodyType = r['body_type'] as String,
        districtId = r['district_id'] as String?,
        block = r['block'] as String?,
        taluk = r['taluk'] as String?,
        wardCount = _int(r['ward_count']);

  final String id;
  final String name;
  final String? nameMl;
  final String? secCode;
  final String bodyType;
  final String? districtId;
  final String? block;
  final String? taluk;
  final int? wardCount;
}

class GeoConstituency {
  GeoConstituency.fromRow(Map<String, dynamic> r)
      : id = r['id'] as String,
        number = _int(r['ac_number'])!,
        districtId = r['district_id'] as String?,
        name = r['name'] as String,
        nameMl = r['name_ml'] as String?,
        pcNumber = _int(r['pc_number']),
        pcName = r['pc_name'] as String?;

  final String id;
  final int number;
  final String name;
  final String? nameMl;
  final int? pcNumber;
  final String? pcName;
  final String? districtId;

  String get label => '$number – $name';
}

class GeoWard {
  GeoWard.fromRow(Map<String, dynamic> r)
      : id = r['id'] as String,
        localBodyId = r['local_body_id'] as String,
        code = r['ward_code'] as String,
        number = _int(r['ward_number'])!,
        name = r['ward_name'] as String,
        nameMl = r['ward_name_ml'] as String?,
        status = GeoStatus.parse(r['status']);

  final String id;
  final String localBodyId;
  final String code;
  final int number;
  final String name;
  final String? nameMl;
  final GeoStatus status;
}

/// SEC local-body polling station. Codes restart at 001 in every ward.
class GeoStation {
  GeoStation.fromRow(Map<String, dynamic> r)
      : id = r['id'] as String,
        wardId = r['ward_id'] as String,
        code = r['station_code'] as String,
        name = r['station_name'] as String,
        building = r['building'] as String?,
        roomOrSide = r['room_or_side'] as String?,
        status = GeoStatus.parse(r['status']);

  final String id;
  final String wardId;
  final String code;
  final String name;
  final String? building;
  final String? roomOrSide;
  final GeoStatus status;
}

/// ECI Assembly booth ("part"), numbered across the whole constituency.
class GeoPart {
  GeoPart.fromRow(Map<String, dynamic> r)
      : id = r['id'] as String,
        acId = r['ac_id'] as String,
        partNumber = _int(r['part_number'])!,
        stationNumber = _int(r['polling_station_number']),
        nameMl = r['polling_station_name_ml'] as String?,
        nameEn = r['polling_station_name_en'] as String?,
        addressMl = r['address_ml'] as String?,
        stationType = r['station_type'] as String?,
        auxiliaryCount = _int(r['auxiliary_station_count']) ?? 0,
        localBodyId = r['local_body_id'] as String?,
        policeStation = r['police_station'] as String?,
        postOffice = r['post_office'] as String?,
        pincode = r['pincode'] as String?,
        status = GeoStatus.parse(r['status']);

  final String id;
  final String acId;
  final int partNumber;
  final int? stationNumber;
  final String? nameMl;
  final String? nameEn;
  final String? addressMl;
  final String? stationType;
  final int auxiliaryCount;
  final String? localBodyId;
  final String? policeStation;
  final String? postOffice;
  final String? pincode;
  final GeoStatus status;

  /// English name first; the Malayalam one when that is all there is.
  String get title => nameEn ?? nameMl ?? 'Booth $partNumber';
}

class GeoSection {
  GeoSection.fromRow(Map<String, dynamic> r)
      : id = r['id'] as String,
        partId = r['part_id'] as String,
        number = _int(r['section_number'])!,
        nameMl = r['section_name_ml'] as String,
        nameEn = r['section_name_en'] as String?;

  final String id;
  final String partId;
  final int number;
  final String nameMl;
  final String? nameEn;
}

/// A suggested or confirmed link between a ward and an Assembly booth.
class GeoMapping {
  GeoMapping.fromRow(Map<String, dynamic> r)
      : id = r['id'] as String,
        wardId = r['ward_id'] as String,
        partId = r['ac_part_id'] as String,
        status = GeoStatus.parse(r['status']),
        evidence = r['evidence'] as String? ?? '',
        missingEvidence = r['missing_evidence'] as String? ?? '',
        sourceId = r['source_id'] as String?,
        reviewedAt = _date(r['reviewed_at']);

  final String id;
  final String wardId;
  final String partId;
  final GeoStatus status;
  final String evidence;
  final String missingEvidence;
  final String? sourceId;
  final DateTime? reviewedAt;
}

/// Official roll PDF for a booth: details and totals only, never voters.
class GeoRollDoc {
  GeoRollDoc.fromRow(Map<String, dynamic> r)
      : id = r['id'] as String,
        partId = r['ac_part_id'] as String,
        revisionYear = _int(r['revision_year'])!,
        rollType = r['roll_type'] as String,
        revisionLabel = r['revision_label'] as String?,
        qualifyingDate = _date(r['qualifying_date']),
        publishedDate = _date(r['published_date']),
        language = r['language'] as String,
        withImages = r['with_images'] as bool? ?? false,
        pageCount = _int(r['page_count']),
        fileName = r['file_name'] as String?,
        storagePath = r['storage_path'] as String?,
        sourceUrl = r['source_url'] as String?,
        male = _int(r['electors_male']),
        female = _int(r['electors_female']),
        thirdGender = _int(r['electors_third_gender']),
        total = _int(r['electors_total']),
        status = GeoStatus.parse(r['status']),
        importedAt = _date(r['imported_at'])?.toLocal(),
        createdAt = _date(r['created_at']) ?? DateTime.now();

  final String id;
  final String partId;
  final int revisionYear;
  final String rollType;
  final String? revisionLabel;
  final DateTime? qualifyingDate;
  final DateTime? publishedDate;
  final String language;
  final bool withImages;
  final int? pageCount;
  final String? fileName;
  final String? storagePath;
  final String? sourceUrl;
  final int? male;
  final int? female;
  final int? thirdGender;
  final int? total;
  final GeoStatus status;

  /// When its voters were loaded; null when only the PDF is kept.
  final DateTime? importedAt;
  final DateTime createdAt;
}

class GeoSource {
  GeoSource.fromRow(Map<String, dynamic> r)
      : id = r['id'] as String,
        code = r['code'] as String,
        publisher = r['publisher'] as String,
        title = r['title'] as String,
        url = r['url'] as String?,
        accessedOn = _date(r['accessed_on']);

  final String id;
  final String code;
  final String publisher;
  final String title;
  final String? url;
  final DateTime? accessedOn;
}

/// Someone's geography role: one local body or one Assembly constituency.
class GeoRole {
  GeoRole.fromRow(Map<String, dynamic> r)
      : id = r['id'] as String,
        memberId = r['member_id'] as String,
        scope = r['scope'] as String,
        localBodyId = r['local_body_id'] as String?,
        acId = r['ac_id'] as String?,
        canVerify = r['can_verify'] as bool? ?? false,
        active = r['active'] as bool? ?? true,
        isGrant = r['source'] == 'access_grants';

  final String id;
  final String memberId;
  final String scope;
  final String? localBodyId;
  final String? acId;
  final bool canVerify;
  final bool active;

  /// From the new access grants (person + role + place) rather than the
  /// old geo_admins table. Grants are changed in access_grants.
  final bool isGrant;
}

/// Something waiting in the review list.
enum GeoItemKind { ward, station, booth, link, roll }

class GeoReviewItem {
  const GeoReviewItem({
    required this.kind,
    required this.id,
    required this.title,
    required this.subtitle,
    required this.status,
    this.detail = '',
    this.wardId,
    this.partId,
  });

  final GeoItemKind kind;
  final String id;
  final String title;
  final String subtitle;
  final GeoStatus status;
  final String detail;

  /// The ward or booth page to open for more detail.
  final String? wardId;
  final String? partId;
}
