import 'package:flutter/material.dart' hide Text;

import '../backend/backend.dart';
import '../l10n/l10n.dart';
import '../media/media_store.dart';
import '../organisation/data/org_models.dart';
import '../organisation/data/org_repository.dart';
import '../organisation/data/org_session.dart';
import '../organisation/org_ui.dart';
import '../study/study_store.dart';
import 'access_hub_screen.dart';

// Access, in one place. A committee position gives its own access; on top of
// that a person can be made Media admin or Study admin (committees).
// Voters are not given here (owner, 23 December 2026): the branch secretary and
// the booth secretary each choose one voter admin on the Voters tab, and there
// are no electoral admins. The database decides who may give what, and where.

/// One of the four jobs.
class AccessJob {
  AccessJob.fromRow(Map<String, dynamic> r)
      : code = r['code'] as String,
        name = r['name'] as String,
        description = r['description'] as String? ?? '',
        canGive = r['can_give'] as bool? ?? false;

  static const voter = 'branch_voter';
  static const electoral = 'electoral_admin';
  static const media = 'media_admin';
  static const study = 'study_admin';

  /// Party member who follows up DYFI / SFI for a party Area Committee.
  static const dyfi = 'dyfi_incharge';
  static const sfi = 'sfi_incharge';

  /// Not given, counted or listed on the Access screen.
  static const notHere = {voter, electoral};

  final String code;
  final String name;
  final String description;

  /// The signed-in person may give it somewhere.
  final bool canGive;
}

({Color color, IconData icon}) accessJobLook(String job) => switch (job) {
      AccessJob.voter => (color: const Color(0xFF0F6E56), icon: Icons.how_to_vote_rounded),
      AccessJob.electoral => (color: const Color(0xFF2563A8), icon: Icons.account_balance_rounded),
      AccessJob.media => (color: const Color(0xFF993C1D), icon: Icons.campaign_rounded),
      AccessJob.study => (color: const Color(0xFF854F0B), icon: Icons.menu_book_rounded),
      AccessJob.dyfi => (color: const Color(0xFFB3121B), icon: Icons.groups_rounded),
      AccessJob.sfi => (color: const Color(0xFFD32F2F), icon: Icons.school_rounded),
      _ => (color: OrgColors.muted, icon: Icons.key_rounded),
    };

/// What the signed-in person can give, and the one way into the Access screen.
class AccessService {
  AccessService._();

  /// Can give at least one job: shows the Access shortcuts.
  static final canGive = ValueNotifier<bool>(false);

  /// Access given by an earlier secretary, waiting for "Keep" or "Remove".
  static final review = ValueNotifier<int>(0);

  static List<AccessJob> jobs = const [];

  static List<AccessJob> get givable => [for (final j in jobs) if (j.canGive) j];

  static Future<void> refresh() async {
    try {
      final r = (await Backend.db.rpc('access_me') as Map).cast<String, dynamic>();
      jobs = [
        for (final j in r['jobs'] as List? ?? const [])
          if (!AccessJob.notHere.contains((j as Map)['code'])) AccessJob.fromRow(j.cast<String, dynamic>()),
      ];
      review.value = (r['review'] as num?)?.toInt() ?? 0;
      canGive.value = givable.isNotEmpty;
    } catch (_) {
      jobs = const [];
      review.value = 0;
      canGive.value = false;
    }
  }

  /// [job] opens it on one job, [place] on the people who work at one place.
  static Future<void> open(BuildContext context, {String? job, AccessPlace? place}) => Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => AccessHubScreen(job: job, place: place)));
}

/// A constituency or panchayat, as the voter pages name it.
class AccessPlace {
  const AccessPlace.localBody(this.id, this.name) : type = 'local_body';
  const AccessPlace.constituency(this.id, this.name) : type = 'assembly_constituency';

  final String type;
  final String id;
  final String name;

  /// How the access functions name it.
  String get code => type == 'local_body' ? 'lb:$id' : 'ac:$id';

  static final _uuid = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$');

  /// Only real places (not the sample figures) can carry access.
  static bool isReal(String? id) => id != null && _uuid.hasMatch(id);
}

/// Whether the signed-in person may give or remove access at [place].
Future<bool> canManageAccessAt(AccessPlace place) async {
  try {
    return await Backend.db.rpc('can_manage_place', params: {
      'p_place_type': place.type,
      'p_place_id': place.id,
    }) as bool;
  } catch (_) {
    return false;
  }
}

/// One job one person holds at one place now.
class AccessGrant {
  AccessGrant.fromRow(Map<String, dynamic> r)
      : id = r['id'] as String,
        job = r['job'] as String,
        jobName = r['job_name'] as String? ?? '',
        memberId = r['member_id'] as String,
        memberName = r['name'] as String? ?? '',
        place = r['place'] as String? ?? '',
        detail = r['detail'] as String? ?? '',
        givenBy = r['given_by'] as String?,
        givenAt = DateTime.tryParse(r['given_at'] as String? ?? '')?.toLocal(),
        endsAt = DateTime.tryParse(r['ends_at'] as String? ?? '')?.toLocal(),
        canRemove = r['can_remove'] as bool? ?? false,
        isMe = r['me'] as bool? ?? false,
        updated = (r['updated'] as num?)?.toInt(),
        lastUpdate = DateTime.tryParse(r['last_update'] as String? ?? '')?.toLocal();

  final String id;
  final String job;
  final String jobName;
  final String memberId;
  final String memberName;
  final String place;

  /// The committee or district the place is in.
  final String detail;
  final String? givenBy;
  final DateTime? givenAt;
  final DateTime? endsAt;
  final bool canRemove;
  final bool isMe;

  /// Voter admins: voters of this branch whose latest update is theirs.
  final int? updated;
  final DateTime? lastUpdate;

  Future<void> remove() => Backend.db.rpc('access_remove', params: {'p_job': job, 'p_id': id});
  Future<void> keep() => Backend.db.rpc('access_keep', params: {'p_job': job, 'p_id': id});
}

/// Everyone with access the signed-in person may see.
class AccessList {
  const AccessList({required this.rows, required this.counts, required this.people});

  final List<AccessGrant> rows;

  /// People per job, whichever job is being shown.
  final Map<String, int> counts;
  final int people;

  static Future<AccessList> load({
    String? job,
    String query = '',
    String? memberId,
    AccessPlace? place,
    bool review = false,
  }) async {
    final r = (await Backend.db.rpc('access_list', params: {
      'p_job': job,
      'p_query': query,
      'p_member': memberId,
      'p_place': place?.code,
      'p_review': review,
    }) as Map)
        .cast<String, dynamic>();
    return AccessList(
      rows: [for (final x in r['rows'] as List? ?? const []) AccessGrant.fromRow((x as Map).cast<String, dynamic>())],
      counts: {
        for (final e in ((r['counts'] as Map?) ?? const {}).entries) '${e.key}': (e.value as num).toInt(),
      },
      people: (r['people'] as num?)?.toInt() ?? 0,
    );
  }
}

/// A place a job can be given at, and who holds it there.
class JobPlace {
  JobPlace.fromRow(Map<String, dynamic> r)
      : id = r['id'] as String,
        name = r['name'] as String? ?? '',
        kind = r['kind'] as String? ?? '',
        detail = r['detail'] as String? ?? '',
        voters = (r['voters'] as num?)?.toInt(),
        people = [
          for (final p in r['people'] as List? ?? const []) (id: (p as Map)['id'] as String, name: p['name'] as String),
        ];

  /// A committee's id, or "ac:…" / "lb:…".
  final String id;
  final String name;
  final String kind;
  final String detail;

  /// Branches: voters linked to it. None until its houses are linked.
  final int? voters;
  final List<({String id, String name})> people;

  bool get isConstituency => id.startsWith('ac:');
  bool get isLocalBody => id.startsWith('lb:');

  /// "Panchayat · Malappuram", "Fort Kochi Local Committee".
  String get subtitle => [
        if (isConstituency || isLocalBody) tr(kind),
        if (detail.isNotEmpty) tr(detail),
      ].join(' · ');
}

class JobPlaces {
  const JobPlaces({required this.rows, required this.total, required this.empty});

  final List<JobPlace> rows;
  final int total;

  /// Places where nobody holds this job yet.
  final int empty;

  static Future<JobPlaces> load(String job, {String query = '', bool onlyEmpty = false, String? placeId}) async {
    final r = (await Backend.db.rpc('access_places', params: {
      'p_job': job,
      'p_query': query,
      'p_empty': onlyEmpty,
      'p_place': placeId,
    }) as Map)
        .cast<String, dynamic>();
    return JobPlaces(
      rows: [for (final x in r['rows'] as List? ?? const []) JobPlace.fromRow((x as Map).cast<String, dynamic>())],
      total: (r['total'] as num?)?.toInt() ?? 0,
      empty: (r['empty'] as num?)?.toInt() ?? 0,
    );
  }
}

String accessDate(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}-${d.month.toString().padLeft(2, '0')}-${d.year}';

String accessErrorText(Object e) {
  final t = e.toString();
  if (t.contains('already_has_access')) return 'They already have this access here.';
  if (t.contains('to yourself')) return 'You cannot give access to yourself.';
  if (t.contains('own area')) return 'Choose an active member from your own area.';
  if (t.contains('cannot give this access') || t.contains('cannot remove this access')) {
    return 'You can only give access below your own, inside your area.';
  }
  if (t.contains('end date')) return 'Pick an end date in the future.';
  if (t.contains('SocketException') || t.contains('Failed host lookup')) return 'No internet connection. Try again.';
  return 'Could not save. Try again.';
}

Member accessMember(String id, String name) {
  final repo = OrgRepository.instance;
  return repo.knowsMember(id)
      ? repo.member(id)
      : Member(id: id, name: name, occupation: '', memberSince: 0, phoneSuffix: '••');
}

/// Active members the signed-in person can give access to: their own
/// committees' people. The database checks this again.
List<Member> accessCandidates() {
  final repo = OrgRepository.instance;
  final me = OrgSession.instance.memberId ?? '';
  final scopes = repo.isStateOffice(me)
      ? {repo.root.id}
      : {
          for (final s in repo.seatsOf(me))
            if (s.role == CommitteeRole.secretary) s.unit.id,
          for (final u in MediaStore.instance.postUnits) u.id,
          ...StudyStore.party.rights.adminUnitIds,
        };
  final by = <String, Member>{};
  for (final scope in scopes.where(repo.hasUnit)) {
    for (final m in repo.membersHomedWithin(scope, activeOnly: true)) {
      by[m.id] = m;
    }
    for (final u in repo.subtreeOf(scope)) {
      for (final s in u.seats) {
        if (repo.hasMember(s.memberId) && repo.member(s.memberId).isActive) by[s.memberId] = repo.member(s.memberId);
      }
    }
  }
  if (repo.isStateOffice(me)) {
    for (final m in repo.unattachedMembers()) {
      by[m.id] = m;
    }
  }
  by.remove(me);
  String key(Member m) => m.name.replaceFirst(RegExp(r'^([A-Z]\.\s*)+'), '');
  return by.values.toList()..sort((a, b) => key(a).compareTo(key(b)));
}

/// "Local secretary · Fort Kochi Local Committee", or their branch.
String accessSeatLine(String memberId) {
  final repo = OrgRepository.instance;
  if (!repo.knowsMember(memberId)) return '';
  final seat = repo.seatsOf(memberId).firstOrNull;
  if (seat != null) return '${tr(seat.role.labelAt(seat.unit.level))} · ${tr(seat.unit.name)}';
  final home = repo.member(memberId).homeBranchId;
  return home != null && repo.hasUnit(home) ? tr(repo.unit(home).name) : '';
}
