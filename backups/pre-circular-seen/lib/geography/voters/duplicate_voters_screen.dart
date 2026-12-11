import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;

import '../../backend/backend.dart';
import '../../l10n/l10n.dart';
import '../../organisation/org_ui.dart';
import '../geo_ui.dart';
import 'voter_data.dart';
import 'voter_list_screen.dart';

// Possible duplicate voters (rpc voter_duplicates): the same voter ID twice,
// or the same name + relative's name + gender with ages a year apart at
// most. Only suggestions: two people can share a name, so each one is
// checked on the ground before anything is filed.

enum DupReason { epic, sameHouse, name }

class DupVoter {
  DupVoter.fromRow(Map<String, dynamic> r)
      : id = '${r['id']}',
        partId = '${r['ac_part_id']}',
        partNumber = (r['part_number'] as num?)?.toInt() ?? 0,
        serial = (r['serial_no'] as num?)?.toInt() ?? 0,
        epic = '${r['epic'] ?? ''}',
        nameMl = '${r['name_ml'] ?? ''}',
        nameEn = '${r['name_en'] ?? ''}',
        relationType = r['relation_type'] as String?,
        relationMl = '${r['relation_name_ml'] ?? ''}',
        house = '${r['house_raw'] ?? ''}',
        age = (r['age'] as num?)?.toInt(),
        gender = r['gender'] as String?;

  final String id;
  final String partId;
  final int partNumber;
  final int serial;
  final String epic;
  final String nameMl;
  final String nameEn;
  final String? relationType;
  final String relationMl;
  final String house;
  final int? age;
  final String? gender;

  String get relationLabel => switch (relationType) {
        'father' => 'Father',
        'mother' => 'Mother',
        'husband' => 'Husband',
        'wife' => 'Wife',
        _ => 'Relative',
      };
}

class DupGroup {
  DupGroup(this.number, this.reason, this.voters);

  final int number;
  final DupReason reason;
  final List<DupVoter> voters;
}

Future<List<DupGroup>> loadDuplicateVoters(String? localBodyId) async {
  final rows = await Backend.db.rpc('voter_duplicates', params: {
    if (localBodyId != null) 'p_local_body_id': localBodyId,
  }) as List<dynamic>;
  final groups = <int, DupGroup>{};
  for (final raw in rows) {
    final r = Map<String, dynamic>.from(raw as Map);
    final n = (r['group_no'] as num).toInt();
    final reason = r['reason'] == 'epic'
        ? DupReason.epic
        : (r['same_house'] == true ? DupReason.sameHouse : DupReason.name);
    groups.putIfAbsent(n, () => DupGroup(n, reason, [])).voters.add(DupVoter.fromRow(r));
  }
  return groups.values.toList()..sort((a, b) => a.number.compareTo(b.number));
}

class DuplicateVotersScreen extends StatefulWidget {
  const DuplicateVotersScreen({super.key, this.localBodyId, required this.name});

  final String? localBodyId;
  final String name;

  @override
  State<DuplicateVotersScreen> createState() => _DuplicateVotersScreenState();
}

class _DuplicateVotersScreenState extends State<DuplicateVotersScreen> {
  List<DupGroup>? _groups;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _failed = false);
    try {
      final g = await loadDuplicateVoters(widget.localBodyId);
      if (mounted) setState(() => _groups = g);
    } catch (e) {
      debugPrint('voter_duplicates: $e');
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final groups = _groups;
    final sure = groups?.where((g) => g.reason == DupReason.epic).length ?? 0;
    return GeoPage(
      title: 'Possible duplicates',
      children: [
        m.Text(widget.name, style: const TextStyle(color: OrgColors.muted, fontSize: 13)),
        const SizedBox(height: 10),
        OrgCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('How they are found',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
              const SizedBox(height: 8),
              const _Rule(
                color: OrgColors.brandRed,
                text: 'Same voter ID (EPIC) listed twice: almost surely a duplicate.',
              ),
              const _Rule(
                color: OrgColors.warning,
                text: 'Same name, same relative, same gender, age a year apart or less.',
              ),
              const SizedBox(height: 4),
              const GeoNote(
                'Two people can share a name. Check each one on the ground before filing an objection (Form 7).',
                icon: Icons.warning_amber_rounded,
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (groups == null && !_failed)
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
        else if (groups!.isEmpty)
          const OrgCard(
            child: EmptyHint(
                icon: Icons.verified_rounded, message: 'No possible duplicates found in this roll.'),
          )
        else ...[
          Row(
            children: [
              _Count(value: groups.length, label: 'to check', color: OrgColors.warning),
              const SizedBox(width: 10),
              _Count(value: sure, label: 'same voter ID', color: OrgColors.brandRed),
              const SizedBox(width: 10),
              _Count(
                value: groups.fold<int>(0, (s, g) => s + g.voters.length),
                label: 'voters',
                color: OrgColors.info,
              ),
            ],
          ),
          const SizedBox(height: 14),
          for (final g in groups)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _GroupCard(group: g),
            ),
        ],
      ],
    );
  }
}

class _Rule extends StatelessWidget {
  const _Rule({required this.color, required this.text});

  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Container(
                  width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(text, style: const TextStyle(fontSize: 13, height: 1.4))),
          ],
        ),
      );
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
              Text(label, style: const TextStyle(color: OrgColors.muted, fontSize: 11.5)),
            ],
          ),
        ),
      );
}

class _GroupCard extends StatelessWidget {
  const _GroupCard({required this.group});

  final DupGroup group;

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (group.reason) {
      DupReason.epic => ('Same voter ID', OrgColors.brandRed),
      DupReason.sameHouse => ('Same name, same house', OrgColors.warning),
      DupReason.name => ('Same name, different place', const Color(0xFF9A7428)),
    };
    final booths = {for (final v in group.voters) v.partNumber};
    return Container(
      decoration: BoxDecoration(
        color: OrgColors.cardTop,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: OrgColors.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 4, color: color),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 10, 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        TextPill(text: label, color: color),
                        const Spacer(),
                        Text(
                          booths.length > 1 ? 'In ${booths.length} booths' : 'Same booth',
                          style: const TextStyle(color: OrgColors.muted, fontSize: 11.5, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    for (final (i, v) in group.voters.indexed) ...[
                      if (i > 0) const Divider(height: 1, color: OrgColors.line),
                      _VoterRow(voter: v),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _VoterRow extends StatelessWidget {
  const _VoterRow({required this.voter});

  final DupVoter voter;

  @override
  Widget build(BuildContext context) {
    final v = voter;
    final g = switch (v.gender) { 'male' => 'M', 'female' => 'F', _ => '' };
    return InkWell(
      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => VoterListScreen(
          scope: VoterScope.booth(v.partId),
          filter: VoterFilter(search: v.epic.isNotEmpty ? v.epic : '${v.serial}'),
          title: 'Booth ${v.partNumber} voters',
        ),
      )),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: m.Text(v.nameMl,
                            style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800)),
                      ),
                      if (v.age != null) ...[
                        const SizedBox(width: 8),
                        m.Text('${v.age} $g',
                            style: const TextStyle(color: OrgColors.text, fontSize: 13, fontWeight: FontWeight.w700)),
                      ],
                    ],
                  ),
                  if (v.nameEn.isNotEmpty)
                    m.Text(v.nameEn, style: const TextStyle(color: OrgColors.info, fontSize: 12.5)),
                  const SizedBox(height: 2),
                  m.Text('${tr(v.relationLabel)}: ${v.relationMl}',
                      style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
                  if (v.house.isNotEmpty)
                    m.Text(v.house, style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
                  const SizedBox(height: 3),
                  m.Text(
                    [
                      tr('Booth ${v.partNumber} · Serial ${v.serial}'),
                      if (v.epic.isNotEmpty) v.epic,
                    ].join(' · '),
                    style: const TextStyle(color: OrgColors.text, fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
          ],
        ),
      ),
    );
  }
}
