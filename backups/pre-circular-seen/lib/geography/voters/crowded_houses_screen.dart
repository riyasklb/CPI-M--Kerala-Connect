import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;

import '../../backend/backend.dart';
import '../../l10n/l10n.dart';
import '../../organisation/org_ui.dart';
import '../geo_ui.dart';
import 'voter_data.dart';
import 'voter_list_screen.dart';

// House numbers with many voters on them (rpc voter_crowded_houses). A big
// joint family is normal; many voters under several different house names
// on one number is worth checking on the ground.

class CrowdedVoter {
  CrowdedVoter.fromJson(Map<String, dynamic> j)
      : id = '${j['id']}',
        serial = (j['serial'] as num?)?.toInt() ?? 0,
        nameMl = '${j['name_ml'] ?? ''}',
        nameEn = '${j['name_en'] ?? ''}',
        relationType = j['relation_type'] as String?,
        relationMl = '${j['relation_ml'] ?? ''}',
        houseName = '${j['house_name_ml'] ?? ''}',
        age = (j['age'] as num?)?.toInt(),
        gender = j['gender'] as String?,
        epic = '${j['epic'] ?? ''}';

  final String id;
  final int serial;
  final String nameMl;
  final String nameEn;
  final String? relationType;
  final String relationMl;
  final String houseName;
  final int? age;
  final String? gender;
  final String epic;

  String get relationLabel => switch (relationType) {
        'father' => 'Father',
        'mother' => 'Mother',
        'husband' => 'Husband',
        'wife' => 'Wife',
        _ => 'Relative',
      };
}

class CrowdedHouse {
  CrowdedHouse.fromRow(Map<String, dynamic> r)
      : partId = '${r['ac_part_id']}',
        partNumber = (r['part_number'] as num?)?.toInt() ?? 0,
        houseNo = '${r['house_no'] ?? ''}',
        voterCount = (r['voter_count'] as num?)?.toInt() ?? 0,
        nameCount = (r['name_count'] as num?)?.toInt() ?? 0,
        familyCount = (r['family_count'] as num?)?.toInt() ?? 0,
        houseNames = [for (final n in (r['house_names'] as List?) ?? const []) '$n'],
        voters = [
          for (final v in (r['voters'] as List?) ?? const [])
            CrowdedVoter.fromJson(Map<String, dynamic>.from(v as Map)),
        ];

  final String partId;
  final int partNumber;
  final String houseNo;
  final int voterCount;

  /// Different house names under this number (spelling and "house" ignored).
  final int nameCount;
  final int familyCount;
  final List<String> houseNames;
  final List<CrowdedVoter> voters;

  bool get mixed => nameCount > 1;
}

Future<List<CrowdedHouse>> loadCrowdedHouses(String? localBodyId, int min) async {
  final rows = await Backend.db.rpc('voter_crowded_houses', params: {
    if (localBodyId != null) 'p_local_body_id': localBodyId,
    'p_min': min,
  }) as List<dynamic>;
  return [for (final r in rows) CrowdedHouse.fromRow(Map<String, dynamic>.from(r as Map))];
}

class CrowdedHousesScreen extends StatefulWidget {
  const CrowdedHousesScreen({super.key, this.localBodyId, required this.name});

  final String? localBodyId;
  final String name;

  @override
  State<CrowdedHousesScreen> createState() => _CrowdedHousesScreenState();
}

class _CrowdedHousesScreenState extends State<CrowdedHousesScreen> {
  static const _limits = [6, 8, 10];

  int _min = 8;
  List<CrowdedHouse>? _houses;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _failed = false;
      _houses = null;
    });
    try {
      final h = await loadCrowdedHouses(widget.localBodyId, _min);
      if (mounted) setState(() => _houses = h);
    } catch (e) {
      debugPrint('voter_crowded_houses: $e');
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final houses = _houses;
    return GeoPage(
      title: 'Crowded houses',
      children: [
        m.Text(widget.name, style: const TextStyle(color: OrgColors.muted, fontSize: 13)),
        const SizedBox(height: 10),
        const OrgCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('House numbers with many voters',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
              SizedBox(height: 6),
              Text(
                'A big joint family is normal. Many voters under different house names on one number '
                'is worth a visit: the number may be wrong, or some may not live there.',
                style: TextStyle(fontSize: 13, height: 1.45),
              ),
              SizedBox(height: 4),
              GeoNote('Voters without a house number (0/ or blank) are not counted here.'),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            const Text('At least', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(width: 10),
            for (final l in _limits)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text('$l'),
                  selected: _min == l,
                  onSelected: (_) {
                    if (_min == l) return;
                    setState(() => _min = l);
                    _load();
                  },
                  selectedColor: OrgColors.brandRed,
                  backgroundColor: Colors.white,
                  labelStyle: TextStyle(
                    color: _min == l ? Colors.white : OrgColors.text,
                    fontWeight: FontWeight.w700,
                  ),
                  side: BorderSide(color: _min == l ? OrgColors.brandRed : OrgColors.line),
                  showCheckmark: false,
                ),
              ),
            const Text('voters', style: TextStyle(fontWeight: FontWeight.w700)),
          ],
        ),
        const SizedBox(height: 14),
        if (houses == null && !_failed)
          const Padding(
            padding: EdgeInsets.only(top: 50),
            child: Center(child: CircularProgressIndicator(color: OrgColors.brandRed)),
          )
        else if (_failed)
          OrgCard(
            onTap: _load,
            child: const EmptyHint(
                icon: Icons.cloud_off_rounded, message: 'Could not load. Tap to try again.'),
          )
        else if (houses!.isEmpty)
          const OrgCard(
            child: EmptyHint(icon: Icons.verified_rounded, message: 'No house number has this many voters.'),
          )
        else ...[
          Row(
            children: [
              _Count(value: houses.length, label: 'house numbers', color: OrgColors.warning),
              const SizedBox(width: 10),
              _Count(value: houses.where((h) => h.mixed).length, label: 'with different house names',
                  color: OrgColors.brandRed),
              const SizedBox(width: 10),
              _Count(value: houses.fold<int>(0, (s, h) => s + h.voterCount), label: 'voters', color: OrgColors.info),
            ],
          ),
          const SizedBox(height: 14),
          for (final h in houses)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _HouseCard(house: h),
            ),
        ],
      ],
    );
  }
}

class _Count extends StatelessWidget {
  const _Count({required this.value, required this.label, required this.color});

  final int value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
          decoration: BoxDecoration(
            color: OrgColors.cardTop,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: OrgColors.line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              m.Text('$value',
                  style: TextStyle(color: color, fontSize: 20, fontWeight: FontWeight.w900, height: 1.1)),
              Text(label, maxLines: 2, style: const TextStyle(color: OrgColors.muted, fontSize: 11.5)),
            ],
          ),
        ),
      );
}

class _HouseCard extends StatelessWidget {
  const _HouseCard({required this.house});

  final CrowdedHouse house;

  @override
  Widget build(BuildContext context) {
    final h = house;
    final color = h.mixed ? OrgColors.brandRed : OrgColors.warning;
    return Container(
      decoration: BoxDecoration(
        color: OrgColors.cardTop,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: OrgColors.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.fromLTRB(14, 6, 10, 6),
          childrenPadding: const EdgeInsets.fromLTRB(14, 0, 10, 8),
          shape: const Border(),
          collapsedShape: const Border(),
          leading: Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(14),
            ),
            alignment: Alignment.center,
            child: m.Text('${h.voterCount}',
                style: TextStyle(color: color, fontSize: 20, fontWeight: FontWeight.w900)),
          ),
          title: m.Text(h.houseNo, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                m.Text(
                  [
                    tr('Booth ${h.partNumber}'),
                    tr('${h.voterCount} voters'),
                    if (h.familyCount > 0) tr('${h.familyCount} families'),
                  ].join(' · '),
                  style: const TextStyle(color: OrgColors.muted, fontSize: 12.5),
                ),
                if (h.mixed) ...[
                  const SizedBox(height: 4),
                  TextPill(text: tr('${h.nameCount} different house names'), color: OrgColors.brandRed),
                ],
                if (h.houseNames.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  m.Text(h.houseNames.join(' · '),
                      style: const TextStyle(color: OrgColors.text, fontSize: 12.5, fontWeight: FontWeight.w600)),
                ],
              ],
            ),
          ),
          children: [
            for (final v in h.voters) _VoterRow(voter: v, house: h),
          ],
        ),
      ),
    );
  }
}

class _VoterRow extends StatelessWidget {
  const _VoterRow({required this.voter, required this.house});

  final CrowdedVoter voter;
  final CrowdedHouse house;

  @override
  Widget build(BuildContext context) {
    final v = voter;
    final g = switch (v.gender) { 'male' => 'M', 'female' => 'F', _ => '' };
    return InkWell(
      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => VoterListScreen(
          scope: VoterScope.booth(house.partId),
          filter: VoterFilter(search: v.epic.isNotEmpty ? v.epic : '${v.serial}'),
          title: 'Booth ${house.partNumber} voters',
        ),
      )),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 34,
              child: m.Text('${v.serial}',
                  style: const TextStyle(color: OrgColors.brandRed, fontWeight: FontWeight.w800, fontSize: 13)),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  m.Text('${v.nameMl}${v.age != null ? '  ${v.age} $g' : ''}',
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                  m.Text('${tr(v.relationLabel)}: ${v.relationMl}',
                      style: const TextStyle(color: OrgColors.muted, fontSize: 12)),
                  if (v.houseName.isNotEmpty)
                    m.Text(v.houseName, style: const TextStyle(color: OrgColors.muted, fontSize: 12)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: OrgColors.muted, size: 20),
          ],
        ),
      ),
    );
  }
}
