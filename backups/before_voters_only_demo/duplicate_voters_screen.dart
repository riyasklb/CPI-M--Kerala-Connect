import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;

import '../../l10n/l10n.dart';
import '../../organisation/org_ui.dart';
import '../../organisation/widgets/top_toast.dart';
import '../geo_ui.dart';
import 'family_screens.dart' show familyErrorText;
import 'suspicious_votes.dart' show FlagStage;
import 'voter_data.dart';
import 'voter_list_screen.dart';
import 'voter_widgets.dart';
import 'voter_demo.dart';
import 'voter_demo_bar.dart';

// Possible duplicate voters (rpc voter_duplicate_list): the same voter ID twice,
// or the same name + relative's name + gender with ages a year apart at
// most. Only suggestions: two people can share a name, so each one is
// checked on the ground before anything is filed. "Different people" takes a
// pair off the list; "Same person" sends the extra entry to Suspicious votes.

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
        gender = r['gender'] as String?,
        flag = r['flag'] == null ? null : FlagStage.parse(r['flag']);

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

  /// Where the report on this entry stands, if there is one.
  final FlagStage? flag;

  String get relationLabel => switch (relationType) {
        'father' => 'Father',
        'mother' => 'Mother',
        'husband' => 'Husband',
        'wife' => 'Wife',
        _ => 'Relative',
      };
}

class DupGroup {
  DupGroup.fromJson(Map<String, dynamic> r)
      : number = (r['group_no'] as num).toInt(),
        reason = r['reason'] == 'epic'
            ? DupReason.epic
            : (r['same_house'] == true ? DupReason.sameHouse : DupReason.name),
        voters = [for (final v in r['voters'] as List) DupVoter.fromRow((v as Map).cast<String, dynamic>())],
        checkId = r['check_id'] as String?,
        note = r['note'] as String? ?? '',
        checkedBy = r['checked_by'] as String?,
        checkedAt = DateTime.tryParse(r['checked_at'] as String? ?? '')?.toLocal();

  final int number;
  final DupReason reason;
  final List<DupVoter> voters;

  /// The decision, once someone made one.
  final String? checkId;
  final String note;
  final String? checkedBy;
  final DateTime? checkedAt;
}

enum DupShow {
  check('check', 'To check'),
  same('same', 'Same person'),
  different('different', 'Different people');

  const DupShow(this.db, this.label);

  final String db;
  final String label;
}

class DupList {
  DupList.fromJson(Map<String, dynamic> r)
      : counts = {
          DupShow.check: (r['to_check'] as num?)?.toInt() ?? 0,
          DupShow.same: (r['same'] as num?)?.toInt() ?? 0,
          DupShow.different: (r['different'] as num?)?.toInt() ?? 0,
        },
        groups = [
          for (final g in r['groups'] as List? ?? const []) DupGroup.fromJson((g as Map).cast<String, dynamic>()),
        ];

  final Map<DupShow, int> counts;
  final List<DupGroup> groups;
}

Future<DupList> loadDuplicateVoters(String? localBodyId, DupShow show) async => DupList.fromJson(
    (await voterRpc('voter_duplicate_list', params: {'p_local_body_id': localBodyId, 'p_show': show.db}) as Map)
        .cast<String, dynamic>());

class DuplicateVotersScreen extends StatefulWidget {
  const DuplicateVotersScreen({super.key, this.localBodyId, this.parts, required this.name});

  final String? localBodyId;

  /// Only groups with an entry in one of these booths (a district or a
  /// constituency). Null: all.
  final Set<String>? parts;
  final String name;

  @override
  State<DuplicateVotersScreen> createState() => _DuplicateVotersScreenState();
}

class _DuplicateVotersScreenState extends State<DuplicateVotersScreen> {
  DupList? _list;
  DupShow _show = DupShow.check;
  bool _failed = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final show = _show;
    setState(() => _failed = false);
    try {
      final g = await loadDuplicateVoters(widget.localBodyId, show);
      if (mounted && show == _show) setState(() => _list = g);
    } catch (e) {
      debugPrint('voter_duplicate_list: $e');
      if (mounted) setState(() => _failed = true);
    }
  }

  void _pick(DupShow s) {
    if (s == _show) return;
    setState(() {
      _show = s;
      _list = null;
    });
    _load();
  }

  Future<void> _run(Future<void> Function() action, String done) async {
    setState(() => _busy = true);
    try {
      await action();
      if (mounted) showOrgSnack(context, done, kind: ToastKind.success);
      await _load();
    } catch (e) {
      if (mounted) showOrgSnack(context, familyErrorText(e), kind: ToastKind.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _different(DupGroup g) => _run(
        () => voterRpc('voter_duplicate_check', params: {
          'p_voter_ids': [for (final v in g.voters) v.id],
          'p_verdict': 'different',
        }),
        'Saved. They are off the list.',
      );

  Future<void> _same(DupGroup g) async {
    final keep = await showOrgSheet<String>(context, _KeepSheet(group: g));
    if (keep == null || !mounted) return;
    await _run(
      () => voterRpc('voter_duplicate_check', params: {
        'p_voter_ids': [for (final v in g.voters) v.id],
        'p_verdict': 'same',
        'p_remove': [for (final v in g.voters) if (v.id != keep) v.id],
      }),
      'Saved. The extra entry is in Suspicious votes, to check.',
    );
  }

  Future<void> _again(DupGroup g) => _run(
        () => voterRpc('voter_duplicate_undo', params: {'p_check_id': g.checkId}),
        'Back on the list to check.',
      );

  @override
  Widget build(BuildContext context) {
    final list = _list;
    final only = widget.parts;
    final groups = only == null
        ? list?.groups
        : list?.groups.where((g) => g.voters.any((v) => only.contains(v.partId))).toList();
    final sure = groups?.where((g) => g.reason == DupReason.epic).length ?? 0;
    return GeoPage(
      tag: const DemoTag(),
      title: 'Possible duplicates',
      children: [
        m.Text(widget.name, style: const TextStyle(color: OrgColors.muted, fontSize: 13)),
        const SizedBox(height: 10),
        OrgCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('How they are found',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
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
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final s in DupShow.values)
              SoftChip(
                label: list == null || (only != null && s != _show)
                    ? tr(s.label)
                    : '${tr(s.label)} (${only == null ? list.counts[s] : groups!.length})',
                selected: _show == s,
                onTap: () => _pick(s),
              ),
          ],
        ),
        const SizedBox(height: 14),
        if (groups == null && !_failed)
          const Padding(
            padding: EdgeInsets.only(top: 50),
            child: SkeletonList(),
          )
        else if (_failed)
          OrgCard(
            onTap: _load,
            child: const EmptyHint(
                icon: Icons.cloud_off_rounded, message: 'Could not load. Tap to try again.'),
          )
        else if (groups!.isEmpty)
          OrgCard(
            child: EmptyHint(
                icon: Icons.verified_rounded,
                message: _show != DupShow.check
                    ? 'Nothing here.'
                    : (list!.counts[DupShow.same]! + list.counts[DupShow.different]! > 0
                        ? 'All possible duplicates are checked.'
                        : 'No possible duplicates found in this roll.')),
          )
        else ...[
          if (_show == DupShow.check) Row(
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
              child: _GroupCard(
                group: g,
                onDifferent: _busy || _show != DupShow.check ? null : () => _different(g),
                onSame: _busy || _show != DupShow.check ? null : () => _same(g),
                onAgain: _busy || g.checkId == null ? null : () => _again(g),
              ),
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
                  style: TextStyle(color: color, fontSize: 20, fontWeight: FontWeight.w700, height: 1.1)),
              Text(label, style: const TextStyle(color: OrgColors.muted, fontSize: 11.5)),
            ],
          ),
        ),
      );
}

/// Which of the entries is the right one? The others go to the check list.
class _KeepSheet extends StatelessWidget {
  const _KeepSheet({required this.group});

  final DupGroup group;

  @override
  Widget build(BuildContext context) => OrgSheet(
        title: 'Which entry is correct?',
        subtitle: 'The house where they really live. The other entry goes to the list to check.',
        children: [
          for (final v in group.voters)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: OrgCard(
                onTap: () => Navigator.of(context).pop(v.id),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    m.Text('${v.nameMl}${v.age == null ? '' : ' · ${v.age}'}',
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                    if (v.house.isNotEmpty)
                      m.Text(v.house, style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
                    m.Text([tr('Booth ${v.partNumber} · Serial ${v.serial}'), if (v.epic.isNotEmpty) v.epic].join(' · '),
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            ),
        ],
      );
}

class _GroupCard extends StatelessWidget {
  const _GroupCard({required this.group, this.onDifferent, this.onSame, this.onAgain});

  final DupGroup group;
  final VoidCallback? onDifferent;
  final VoidCallback? onSame;
  final VoidCallback? onAgain;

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
                    if (group.checkId == null)
                      Padding(
                        padding: const EdgeInsets.only(top: 6, bottom: 8),
                        child: Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed: onDifferent,
                                style: orgOutlinedButton,
                                child: const FittedBox(child: Text('Different people')),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: FilledButton(
                                onPressed: onSame,
                                style: orgFilledButton,
                                child: const FittedBox(child: Text('Same person')),
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      Row(
                        children: [
                          Expanded(
                            child: m.Text(
                              [
                                if (group.checkedBy != null) tr('Checked by ${group.checkedBy}'),
                                if (group.checkedAt != null) tr(voterDay(group.checkedAt!)),
                              ].join(' · '),
                              style: const TextStyle(color: OrgColors.muted, fontSize: 12),
                            ),
                          ),
                          TextButton(onPressed: onAgain, child: const Text('Check again')),
                        ],
                      ),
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
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                      ),
                      if (v.age != null) ...[
                        const SizedBox(width: 8),
                        m.Text('${v.age} $g',
                            style: const TextStyle(color: OrgColors.text, fontSize: 13, fontWeight: FontWeight.w600)),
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
                  if (v.flag != null) ...[
                    const SizedBox(height: 4),
                    TextPill(text: v.flag!.label, color: v.flag!.color),
                  ],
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
