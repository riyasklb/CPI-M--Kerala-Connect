import 'dart:math' as math;

import 'voter_data.dart';

// Sample figures for the Voter overview demo.
//
// Place names are real: Kerala's 14 districts, 78 taluks and 140 assembly
// constituencies, and the seven grama panchayats of 47 Thavanur. Every
// number (voters, booths, updates, leaning, needs, workers) is made up,
// generated the same way each time, and every screen that shows it says
// "Sample data". Real booths already loaded (Edappal 181, 185, 186) are
// placed inside the sample with their real figures, and open their real
// voter lists.

class SampleDistrict {
  const SampleDistrict(this.key, this.name, this.taluks);

  /// Map key, e.g. 'd-malappuram'.
  final String key;
  final String name;
  final List<String> taluks;
}

const List<SampleDistrict> keralaDistricts = [
  SampleDistrict('d-kasaragod', 'Kasaragod', ['Manjeshwaram', 'Kasaragod', 'Vellarikundu', 'Hosdurg']),
  SampleDistrict('d-kannur', 'Kannur', ['Payyanur', 'Taliparamba', 'Kannur', 'Iritty', 'Thalassery']),
  SampleDistrict('d-wayanad', 'Wayanad', ['Mananthavady', 'Sulthan Bathery', 'Vythiri']),
  SampleDistrict('d-kozhikode', 'Kozhikode', ['Vatakara', 'Koyilandy', 'Thamarassery', 'Kozhikode']),
  SampleDistrict('d-malappuram', 'Malappuram',
      ['Kondotty', 'Eranad', 'Nilambur', 'Perinthalmanna', 'Tirurangadi', 'Tirur', 'Ponnani']),
  SampleDistrict('d-palakkad', 'Palakkad',
      ['Pattambi', 'Ottapalam', 'Mannarkkad', 'Attappady', 'Palakkad', 'Chittur', 'Alathur']),
  SampleDistrict('d-thrissur', 'Thrissur',
      ['Thalappilly', 'Kunnamkulam', 'Chavakkad', 'Thrissur', 'Mukundapuram', 'Kodungallur', 'Chalakudy']),
  SampleDistrict('d-ernakulam', 'Ernakulam',
      ['Aluva', 'North Paravur', 'Kochi', 'Kanayannur', 'Kunnathunad', 'Muvattupuzha', 'Kothamangalam']),
  SampleDistrict('d-idukki', 'Idukki', ['Devikulam', 'Udumbanchola', 'Thodupuzha', 'Idukki', 'Peermade']),
  SampleDistrict('d-kottayam', 'Kottayam', ['Meenachil', 'Vaikom', 'Kottayam', 'Changanassery', 'Kanjirappally']),
  SampleDistrict('d-alappuzha', 'Alappuzha',
      ['Cherthala', 'Ambalappuzha', 'Kuttanad', 'Karthikappally', 'Mavelikkara', 'Chengannur']),
  SampleDistrict('d-pathanamthitta', 'Pathanamthitta',
      ['Thiruvalla', 'Mallappally', 'Ranni', 'Kozhencherry', 'Konni', 'Adoor']),
  SampleDistrict('d-kollam', 'Kollam',
      ['Karunagappally', 'Kunnathoor', 'Kottarakkara', 'Pathanapuram', 'Punalur', 'Kollam']),
  SampleDistrict('d-thiruvananthapuram', 'Thiruvananthapuram',
      ['Varkala', 'Chirayinkeezhu', 'Nedumangad', 'Thiruvananthapuram', 'Kattakkada', 'Neyyattinkara']),
];

/// The 140 assembly constituencies: number, name, district key.
const List<(int, String, String)> keralaConstituencies = [
  (1, 'Manjeshwaram', 'd-kasaragod'), (2, 'Kasaragod', 'd-kasaragod'), (3, 'Udma', 'd-kasaragod'),
  (4, 'Kanhangad', 'd-kasaragod'), (5, 'Thrikaripur', 'd-kasaragod'),
  (6, 'Payyanur', 'd-kannur'), (7, 'Kalliasseri', 'd-kannur'), (8, 'Taliparamba', 'd-kannur'),
  (9, 'Irikkur', 'd-kannur'), (10, 'Azhikode', 'd-kannur'), (11, 'Kannur', 'd-kannur'),
  (12, 'Dharmadom', 'd-kannur'), (13, 'Thalassery', 'd-kannur'), (14, 'Kuthuparamba', 'd-kannur'),
  (15, 'Mattanur', 'd-kannur'), (16, 'Peravoor', 'd-kannur'),
  (17, 'Mananthavady', 'd-wayanad'), (18, 'Sulthan Bathery', 'd-wayanad'), (19, 'Kalpetta', 'd-wayanad'),
  (20, 'Vatakara', 'd-kozhikode'), (21, 'Kuttiady', 'd-kozhikode'), (22, 'Nadapuram', 'd-kozhikode'),
  (23, 'Koyilandy', 'd-kozhikode'), (24, 'Perambra', 'd-kozhikode'), (25, 'Balussery', 'd-kozhikode'),
  (26, 'Elathur', 'd-kozhikode'), (27, 'Kozhikode North', 'd-kozhikode'), (28, 'Kozhikode South', 'd-kozhikode'),
  (29, 'Beypore', 'd-kozhikode'), (30, 'Kunnamangalam', 'd-kozhikode'), (31, 'Koduvally', 'd-kozhikode'),
  (32, 'Thiruvambady', 'd-kozhikode'),
  (33, 'Kondotty', 'd-malappuram'), (34, 'Eranad', 'd-malappuram'), (35, 'Nilambur', 'd-malappuram'),
  (36, 'Wandoor', 'd-malappuram'), (37, 'Manjeri', 'd-malappuram'), (38, 'Perinthalmanna', 'd-malappuram'),
  (39, 'Mankada', 'd-malappuram'), (40, 'Malappuram', 'd-malappuram'), (41, 'Vengara', 'd-malappuram'),
  (42, 'Vallikkunnu', 'd-malappuram'), (43, 'Tirurangadi', 'd-malappuram'), (44, 'Tanur', 'd-malappuram'),
  (45, 'Tirur', 'd-malappuram'), (46, 'Kottakkal', 'd-malappuram'), (47, 'Thavanur', 'd-malappuram'),
  (48, 'Ponnani', 'd-malappuram'),
  (49, 'Thrithala', 'd-palakkad'), (50, 'Pattambi', 'd-palakkad'), (51, 'Shornur', 'd-palakkad'),
  (52, 'Ottapalam', 'd-palakkad'), (53, 'Kongad', 'd-palakkad'), (54, 'Mannarkkad', 'd-palakkad'),
  (55, 'Malampuzha', 'd-palakkad'), (56, 'Palakkad', 'd-palakkad'), (57, 'Tarur', 'd-palakkad'),
  (58, 'Chittur', 'd-palakkad'), (59, 'Nenmara', 'd-palakkad'), (60, 'Alathur', 'd-palakkad'),
  (61, 'Chelakkara', 'd-thrissur'), (62, 'Kunnamkulam', 'd-thrissur'), (63, 'Guruvayur', 'd-thrissur'),
  (64, 'Manalur', 'd-thrissur'), (65, 'Wadakkanchery', 'd-thrissur'), (66, 'Ollur', 'd-thrissur'),
  (67, 'Thrissur', 'd-thrissur'), (68, 'Nattika', 'd-thrissur'), (69, 'Kaipamangalam', 'd-thrissur'),
  (70, 'Irinjalakuda', 'd-thrissur'), (71, 'Puthukkad', 'd-thrissur'), (72, 'Chalakudy', 'd-thrissur'),
  (73, 'Kodungallur', 'd-thrissur'),
  (74, 'Perumbavoor', 'd-ernakulam'), (75, 'Angamaly', 'd-ernakulam'), (76, 'Aluva', 'd-ernakulam'),
  (77, 'Kalamassery', 'd-ernakulam'), (78, 'Paravur', 'd-ernakulam'), (79, 'Vypin', 'd-ernakulam'),
  (80, 'Kochi', 'd-ernakulam'), (81, 'Thrippunithura', 'd-ernakulam'), (82, 'Ernakulam', 'd-ernakulam'),
  (83, 'Thrikkakara', 'd-ernakulam'), (84, 'Kunnathunad', 'd-ernakulam'), (85, 'Piravom', 'd-ernakulam'),
  (86, 'Muvattupuzha', 'd-ernakulam'), (87, 'Kothamangalam', 'd-ernakulam'),
  (88, 'Devikulam', 'd-idukki'), (89, 'Udumbanchola', 'd-idukki'), (90, 'Thodupuzha', 'd-idukki'),
  (91, 'Idukki', 'd-idukki'), (92, 'Peerumade', 'd-idukki'),
  (93, 'Pala', 'd-kottayam'), (94, 'Kaduthuruthy', 'd-kottayam'), (95, 'Vaikom', 'd-kottayam'),
  (96, 'Ettumanoor', 'd-kottayam'), (97, 'Kottayam', 'd-kottayam'), (98, 'Puthuppally', 'd-kottayam'),
  (99, 'Changanassery', 'd-kottayam'), (100, 'Kanjirappally', 'd-kottayam'), (101, 'Poonjar', 'd-kottayam'),
  (102, 'Aroor', 'd-alappuzha'), (103, 'Cherthala', 'd-alappuzha'), (104, 'Alappuzha', 'd-alappuzha'),
  (105, 'Ambalappuzha', 'd-alappuzha'), (106, 'Kuttanad', 'd-alappuzha'), (107, 'Haripad', 'd-alappuzha'),
  (108, 'Kayamkulam', 'd-alappuzha'), (109, 'Mavelikara', 'd-alappuzha'), (110, 'Chengannur', 'd-alappuzha'),
  (111, 'Thiruvalla', 'd-pathanamthitta'), (112, 'Ranni', 'd-pathanamthitta'), (113, 'Aranmula', 'd-pathanamthitta'),
  (114, 'Konni', 'd-pathanamthitta'), (115, 'Adoor', 'd-pathanamthitta'),
  (116, 'Karunagapally', 'd-kollam'), (117, 'Chavara', 'd-kollam'), (118, 'Kunnathur', 'd-kollam'),
  (119, 'Kottarakkara', 'd-kollam'), (120, 'Pathanapuram', 'd-kollam'), (121, 'Punalur', 'd-kollam'),
  (122, 'Chadayamangalam', 'd-kollam'), (123, 'Kundara', 'd-kollam'), (124, 'Kollam', 'd-kollam'),
  (125, 'Eravipuram', 'd-kollam'), (126, 'Chathannoor', 'd-kollam'),
  (127, 'Varkala', 'd-thiruvananthapuram'), (128, 'Attingal', 'd-thiruvananthapuram'),
  (129, 'Chirayinkeezhu', 'd-thiruvananthapuram'), (130, 'Nedumangad', 'd-thiruvananthapuram'),
  (131, 'Vamanapuram', 'd-thiruvananthapuram'), (132, 'Kazhakkoottam', 'd-thiruvananthapuram'),
  (133, 'Vattiyoorkavu', 'd-thiruvananthapuram'), (134, 'Thiruvananthapuram', 'd-thiruvananthapuram'),
  (135, 'Nemom', 'd-thiruvananthapuram'), (136, 'Aruvikkara', 'd-thiruvananthapuram'),
  (137, 'Parassala', 'd-thiruvananthapuram'), (138, 'Kattakkada', 'd-thiruvananthapuram'),
  (139, 'Kovalam', 'd-thiruvananthapuram'), (140, 'Neyyattinkara', 'd-thiruvananthapuram'),
];

/// Taluk for a constituency in the sample (a constituency can span two;
/// the sample puts it in one).
const Map<int, String> _acTaluk = {
  33: 'Kondotty', 34: 'Eranad', 35: 'Nilambur', 36: 'Nilambur', 37: 'Eranad', 38: 'Perinthalmanna',
  39: 'Perinthalmanna', 40: 'Eranad', 41: 'Tirurangadi', 42: 'Tirurangadi', 43: 'Tirurangadi',
  44: 'Tirur', 45: 'Tirur', 46: 'Tirur', 47: 'Ponnani', 48: 'Ponnani',
};

/// The seven grama panchayats of 47 Thavanur: name, taluk, wards, booth range.
const List<(String, String, int, int, int)> _thavanurPanchayats = [
  ('Thavanur', 'Ponnani', 21, 1, 28),
  ('Kalady', 'Ponnani', 18, 29, 52),
  ('Vattamkulam', 'Ponnani', 21, 53, 82),
  ('Purathur', 'Tirur', 20, 83, 108),
  ('Mangalam', 'Tirur', 20, 109, 134),
  ('Triprangode', 'Tirur', 22, 135, 162),
  ('Edappal', 'Ponnani', 21, 163, 192),
];

const _workerNames = [
  'Sreejith K', 'Fathima P', 'Anoop M', 'Shabna T', 'Rajeev V', 'Nisha C', 'Muhammed Rafi', 'Divya S',
  'Suresh Babu', 'Ramla K', 'Akhil Dev', 'Sajitha N', 'Haris V P', 'Bindu R', 'Vishnu P', 'Jaseela M',
  'Manoj K', 'Remya T', 'Abdul Salam', 'Anitha V', 'Prasanth E', 'Sameera K', 'Sudheesh A', 'Lekha M',
];

class SampleOverview {
  SampleOverview._(this.booths, this.wards, this.workers);

  final List<BoothOverview> booths;
  final List<WardOverview> wards;
  final List<WorkerBooth> workers;

  /// Builds the sample state. [real] booths (and [realWards] names) of
  /// Edappal take their place inside it.
  static SampleOverview build({List<BoothOverview> real = const [], List<WardOverview> realWards = const []}) {
    final booths = <BoothOverview>[];
    final wards = <WardOverview>[];
    final workers = <WorkerBooth>[];
    final now = DateTime.now();
    final districtNames = {for (final d in keralaDistricts) d.key: d};
    final realByNumber = {for (final b in real) if (b.acNumber == 47) b.partNumber: b};
    // A panchayat whose booths are loaded keeps its real id and name, so its
    // wards and "All voters" open the real lists.
    final realLb = <String, (String?, String?)>{
      for (final p in _thavanurPanchayats)
        for (final b in realByNumber.values)
          if (b.partNumber >= p.$4 && b.partNumber <= p.$5 && b.localBodyId != null)
            p.$1: (b.localBodyId, b.localBodyName),
    };

    for (final (acNo, acName, dKey) in keralaConstituencies) {
      final d = districtNames[dKey]!;
      final dr = math.Random(dKey.codeUnits.fold<int>(7, (a, c) => (a * 31 + c) & 0xffffff));
      // Each district moves at its own pace, so the map has colour.
      final districtPace = 0.06 + dr.nextDouble() * 0.66;
      final r = math.Random(acNo * 7919);
      final acPace = (districtPace + (r.nextDouble() - 0.5) * 0.22).clamp(0.02, 0.92);
      final withUsBias = 0.30 + dr.nextDouble() * 0.22;
      final acTaluk = _acTaluk[acNo] ??
          d.taluks[(_indexInDistrict(acNo, dKey) * d.taluks.length / _countInDistrict(dKey)).floor()
              .clamp(0, d.taluks.length - 1)];
      final acId = 'ac-$acNo';
      final boothCount = acNo == 47 ? 192 : 150 + r.nextInt(42);
      final acBooths = <BoothOverview>[];

      for (var n = 1; n <= boothCount; n++) {
        String? lbId;
        String? lbName;
        var taluk = acTaluk;
        if (acNo == 47) {
          final p = _thavanurPanchayats.firstWhere((p) => n >= p.$4 && n <= p.$5);
          lbId = realLb[p.$1]?.$1 ?? 'lb-${p.$1.toLowerCase()}';
          lbName = realLb[p.$1]?.$2 ?? p.$1;
          taluk = p.$2;
        }
        final realBooth = realByNumber[n];
        if (realBooth != null) {
          acBooths.add(realBooth.placedAs(
            districtId: dKey,
            districtName: d.name,
            acId: acId,
            localBodyId: lbId,
            taluk: taluk,
          ));
          continue;
        }
        acBooths.add(_booth(r, now,
            partId: 'sample-$acNo-$n',
            d: d,
            acId: acId,
            acNo: acNo,
            acName: acName,
            lbId: lbId,
            lbName: lbName,
            number: n,
            taluk: taluk,
            pace: (acPace + (r.nextDouble() - 0.5) * 0.3).clamp(0.0, 0.97),
            withUsBias: withUsBias));
      }
      booths.addAll(acBooths);

      // Field workers: 6 to 12 per constituency, each in a few booths.
      final team = 6 + r.nextInt(7);
      final updated = acBooths.where((b) => b.isSample).toList();
      for (var w = 0; w < team; w++) {
        final name = _workerNames[(acNo * 5 + w * 3) % _workerNames.length];
        for (var k = 0; k < 2 + r.nextInt(3); k++) {
          if (updated.isEmpty) break;
          final b = updated[r.nextInt(updated.length)];
          final u = (b.updated / (1 + r.nextInt(3))).round();
          if (u == 0) continue;
          workers.add(WorkerBooth.sample(
            name: name,
            partId: b.partId,
            updated: u,
            today: (u * r.nextDouble() * 0.15).round(),
            thisWeek: (u * (0.3 + r.nextDouble() * 0.4)).round(),
            lastAt: now.subtract(Duration(minutes: 20 + r.nextInt(60 * 48))),
          ));
        }
      }

      // Wards of the Thavanur panchayats. Sample booths are spread over the
      // wards; real booths appear only where they are really linked.
      if (acNo == 47) {
        for (final (name, _, wardCount, from, to) in _thavanurPanchayats) {
          final lbId = realLb[name]?.$1 ?? 'lb-${name.toLowerCase()}';
          final inLb = acBooths.where((b) => b.partNumber >= from && b.partNumber <= to).toList();
          final spread = inLb.where((b) => b.isSample).toList();
          final realHere = {for (final b in inLb) if (!b.isSample) b.partId: b};
          final realWard = {for (final w in realWards) if (w.localBodyId == lbId) w.number: w};
          for (var w = 1; w <= wardCount; w++) {
            final rw = realWard[w];
            final linked = <BoothOverview>[
              for (var i = 0; i < spread.length; i++)
                if (i * wardCount ~/ spread.length == w - 1) spread[i],
              if (rw != null)
                for (final l in rw.linked)
                  if (realHere[l.partId] != null) realHere[l.partId]!,
            ];
            final total = linked.fold(0, (a, b) => a + b.total);
            final withUs = linked.fold(0, (a, b) => a + b.withUs);
            final und = linked.fold(0, (a, b) => a + (b.leanings[VoterLeaning.undecided] ?? 0));
            wards.add(WardOverview.sample(
              wardId: rw?.wardId ?? 'sample-ward-$lbId-$w',
              localBodyId: lbId,
              number: w,
              name: rw?.name,
              nameMl: rw?.nameMl,
              total: total,
              updated: linked.fold(0, (a, b) => a + b.updated),
              withUs: withUs,
              undecided: und,
              against: linked.fold(0, (a, b) => a + b.assessed) - withUs - und,
              linked: [
                for (final b in linked)
                  (
                    partId: b.partId,
                    number: b.partNumber,
                    verified: b.isSample ||
                        (rw?.linked.any((l) => l.partId == b.partId && l.verified) ?? false),
                  ),
              ],
            ));
          }
        }
      }
    }
    return SampleOverview._(booths, wards, workers);
  }

  static BoothOverview _booth(
    math.Random r,
    DateTime now, {
    required String partId,
    required SampleDistrict d,
    required String acId,
    required int acNo,
    required String acName,
    required String? lbId,
    required String? lbName,
    required int number,
    required String taluk,
    required double pace,
    required double withUsBias,
  }) {
    final total = 720 + r.nextInt(640);
    final women = (total * (0.505 + r.nextDouble() * 0.04)).round();
    final updated = (total * pace).round();
    int share(double f) => (updated * f).round();
    final sup = share(withUsBias * (0.75 + r.nextDouble() * 0.2));
    final lean = share(0.06 + r.nextDouble() * 0.07);
    final und = share(0.14 + r.nextDouble() * 0.10);
    final away = share(0.06 + r.nextDouble() * 0.07);
    final opp = math.max(0, updated - sup - lean - und - away - share(0.04));
    final abroadRate = d.key == 'd-malappuram' || d.key == 'd-kozhikode' || d.key == 'd-kannur' ? 0.08 : 0.035;
    return BoothOverview.sample(
      partId: partId,
      districtId: d.key,
      districtName: d.name,
      acId: acId,
      acNumber: acNo,
      acName: acName,
      localBodyId: lbId,
      localBodyName: lbName,
      partNumber: number,
      stationName: null,
      total: total,
      men: total - women,
      women: women,
      firstTime: (total * (0.022 + r.nextDouble() * 0.018)).round(),
      seniors: (total * (0.16 + r.nextDouble() * 0.06)).round(),
      households: (total / (3.4 + r.nextDouble() * 0.6)).round(),
      updated: updated,
      leanings: {
        VoterLeaning.supporter: sup,
        VoterLeaning.leaningUs: lean,
        VoterLeaning.undecided: und,
        VoterLeaning.leaningAway: away,
        VoterLeaning.opposed: opp,
      },
      statuses: {
        VoterStatus.abroad: share(abroadRate * (0.6 + r.nextDouble() * 0.8)),
        VoterStatus.away: share(0.015),
        VoterStatus.shifted: share(0.01),
        VoterStatus.died: share(0.006),
        VoterStatus.duplicate: share(0.003),
      },
      needs: {
        VoterNeed.transport: share(0.03),
        VoterNeed.homeVote: share(0.015),
        VoterNeed.correction: share(0.02),
        VoterNeed.followUp: share(0.06),
      },
      withPhone: share(0.4 + r.nextDouble() * 0.2),
      lastUpdate: updated == 0 ? null : now.subtract(Duration(minutes: 10 + r.nextInt(60 * 72))),
      taluk: taluk,
    );
  }

  static int _indexInDistrict(int acNo, String dKey) =>
      keralaConstituencies.where((c) => c.$3 == dKey && c.$1 < acNo).length;

  static int _countInDistrict(String dKey) => keralaConstituencies.where((c) => c.$3 == dKey).length;
}
