import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;
import 'package:flutter/services.dart';

import '../../backend/backend.dart';
import '../../home/party_style.dart';
import '../../l10n/l10n.dart';
import '../../organisation/org_ui.dart';
import '../../organisation/widgets/top_toast.dart';
import '../geo_ui.dart';
import 'family_screens.dart' show familyErrorText;
import 'life_fields.dart';
import 'voter_data.dart';
import 'voter_widgets.dart';

// Family members who are not on the roll: children, adults not enrolled,
// people whose vote is somewhere else. Noted only after the family agrees,
// and never with a leaning. When one of them later comes on the roll, the
// family page asks "Same person?", so nobody is there twice.

enum FamilyRelation {
  son('son', 'Son'),
  daughter('daughter', 'Daughter'),
  husband('husband', 'Husband'),
  wife('wife', 'Wife'),
  father('father', 'Father'),
  mother('mother', 'Mother'),
  brother('brother', 'Brother'),
  sister('sister', 'Sister'),
  sonInLaw('son_in_law', 'Son-in-law'),
  daughterInLaw('daughter_in_law', 'Daughter-in-law'),
  grandchild('grandchild', 'Grandchild'),
  other('other', 'Other relative');

  const FamilyRelation(this.db, this.label);

  final String db;
  final String label;

  static FamilyRelation? parse(Object? v) => values.where((s) => s.db == v).firstOrNull;
}

/// Why an adult is not on this roll.
enum VotePlace {
  notEnrolled('not_enrolled', 'Not enrolled anywhere'),
  elsewhere('elsewhere', 'Votes somewhere else');

  const VotePlace(this.db, this.label);

  final String db;
  final String label;

  static VotePlace? parse(Object? v) => values.where((s) => s.db == v).firstOrNull;
}

/// The voter on the roll who may be this person.
class RollMatch {
  RollMatch.fromJson(Map<String, dynamic> r)
      : name = r['name'] as String? ?? '',
        age = (r['age'] as num?)?.toInt(),
        serial = (r['serial'] as num?)?.toInt() ?? 0,
        relationName = r['relation_name'] as String?,
        house = r['house'] as String?;

  final String name;
  final int? age;
  final int serial;
  final String? relationName;
  final String? house;
}

class FamilyPerson {
  FamilyPerson.fromJson(Map<String, dynamic> r)
      : id = r['id'] as String,
        name = r['name'] as String,
        gender = r['gender'] as String?,
        bornYear = (r['born_year'] as num?)?.toInt(),
        relation = FamilyRelation.parse(r['relation']),
        relativeId = r['relative_id'] as String?,
        relativeName = r['relative_name'] as String?,
        studyWork = r['study_work'] as String? ?? '',
        phone = r['phone'] as String? ?? '',
        epic = r['epic'] as String? ?? '',
        votePlace = VotePlace.parse(r['vote_place']),
        status = VoterStatus.parse(r['status']),
        life = VoterLife.fromRow(r),
        note = r['note'] as String? ?? '',
        updatedBy = r['updated_by'] as String?,
        match = r['match'] == null ? null : RollMatch.fromJson((r['match'] as Map).cast<String, dynamic>());

  final String id;
  final String name;
  final String? gender;
  final int? bornYear;
  final FamilyRelation? relation;
  final String? relativeId;
  final String? relativeName;
  final String studyWork;
  final String phone;
  final String epic;
  final VotePlace? votePlace;
  final VoterStatus? status;
  final VoterLife life;
  final String note;
  final String? updatedBy;
  final RollMatch? match;

  int? get age => ageOf(life.bornOn, bornYear);

  static int? ageOf(DateTime? born, int? year) {
    final now = DateTime.now();
    if (born != null) {
      final had = now.month > born.month || (now.month == born.month && now.day >= born.day);
      return now.year - born.year - (had ? 0 : 1);
    }
    return year == null ? null : now.year - year;
  }

  static Future<List<FamilyPerson>> load(String familyId) async {
    final rows = await Backend.db.rpc('voter_family_people', params: {'p_household_id': familyId}) as List;
    return [for (final r in rows) FamilyPerson.fromJson((r as Map).cast<String, dynamic>())];
  }

  static Future<void> save(String familyId, Map<String, dynamic> data, {String? id}) =>
      Backend.db.rpc('voter_person_save', params: {'p_household_id': familyId, 'p_data': data, 'p_id': id});

  static Future<void> remove(String id) => Backend.db.rpc('voter_person_remove', params: {'p_id': id});

  static Future<void> answerMatch(String id, {required bool same}) =>
      Backend.db.rpc('voter_person_match', params: {'p_id': id, 'p_same': same});

  /// A house with nobody on the roll, and its first person. Returns the
  /// family's id.
  static Future<String> addFamily(NewHouse house, Map<String, dynamic> person) async =>
      await Backend.db.rpc('voter_family_add', params: {
        'p_part_id': house.partId,
        'p_branch_id': house.branchId,
        'p_label': house.label,
        'p_person': person,
      }) as String;
}

/// A family about to be added by hand.
class NewHouse {
  const NewHouse({required this.partId, required this.branchId, required this.label});

  final String partId;
  final String? branchId;
  final String label;
}

/// One family member who is not on the roll.
class FamilyPersonTile extends StatelessWidget {
  const FamilyPersonTile({super.key, required this.person, required this.onTap, required this.onAnswer});

  final FamilyPerson person;

  /// Null for someone who may only look.
  final VoidCallback? onTap;

  /// "Same person?": yes or no. Null while something is being saved.
  final ValueChanged<bool>? onAnswer;

  @override
  Widget build(BuildContext context) {
    final p = person;
    final age = p.age;
    final gone = p.status?.gone ?? false;
    final match = p.match;
    final relation = p.relation == null
        ? null
        : p.relativeName == null
            ? tr(p.relation!.label)
            : tr('${p.relation!.label} of ${p.relativeName}');
    return OrgCard(
      onTap: onTap,
      borderColor: match == null ? null : OrgColors.success.withValues(alpha: 0.5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: OrgColors.info.withValues(alpha: 0.10),
                child: Icon(
                  age != null && age < 18 ? Icons.child_care_rounded : Icons.person_outline_rounded,
                  color: OrgColors.info,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    m.Text(p.name,
                        style: TextStyle(
                          color: gone ? OrgColors.muted : OrgColors.text,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          decoration: gone ? TextDecoration.lineThrough : null,
                        )),
                    if (relation != null)
                      m.Text(relation, style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
                    if (p.studyWork.isNotEmpty)
                      m.Text(p.studyWork, style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
                    if (p.votePlace != null || p.status != null) ...[
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 5,
                        runSpacing: 5,
                        children: [
                          if (p.votePlace != null)
                            IconPill(
                              icon: Icons.how_to_vote_outlined,
                              text: p.votePlace!.label,
                              color: p.votePlace == VotePlace.notEnrolled ? OrgColors.brandRed : OrgColors.info,
                            ),
                          if (p.status != null)
                            IconPill(
                              icon: p.status!.icon,
                              text: [
                                p.status!.label,
                                if (p.life.statusPlace.isNotEmpty) p.life.statusPlace,
                              ].join(' · '),
                              color: OrgColors.warning,
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  m.Text('${age ?? '–'}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                  if (onTap != null) ...[
                    const SizedBox(height: 6),
                    const Icon(Icons.edit_outlined, size: 18, color: OrgColors.muted),
                  ],
                ],
              ),
            ],
          ),
          if (match != null && onTap != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: OrgColors.success.withValues(alpha: 0.07),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('Is this the same person on the roll?',
                      style: TextStyle(color: OrgColors.text, fontSize: 13.5, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  m.Text('${match.serial} · ${match.name} · ${match.age ?? '–'}',
                      style: const TextStyle(color: OrgColors.text, fontSize: 13.5, fontWeight: FontWeight.w600)),
                  if (match.relationName != null || match.house != null)
                    m.Text([match.relationName, match.house].whereType<String>().join(' · '),
                        style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: onAnswer == null ? null : () => onAnswer!(false),
                          style: orgOutlinedButton,
                          child: const FittedBox(child: Text('Not the same')),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton(
                          onPressed: onAnswer == null ? null : () => onAnswer!(true),
                          style: orgFilledButton,
                          child: const FittedBox(child: Text('Same person')),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Add or change a family member who is not on the roll. Returns the
/// family's id after saving or removing.
class FamilyPersonScreen extends StatefulWidget {
  const FamilyPersonScreen.member({super.key, required String this.familyId, required this.voters, this.person})
      : house = null;

  /// The first person of a house where nobody is on the roll.
  const FamilyPersonScreen.newHouse({super.key, required NewHouse this.house})
      : familyId = null,
        voters = const [],
        person = null;

  final String? familyId;
  final NewHouse? house;

  /// The family's voters, for "Son of …".
  final List<Voter> voters;
  final FamilyPerson? person;

  @override
  State<FamilyPersonScreen> createState() => _FamilyPersonScreenState();
}

class _FamilyPersonScreenState extends State<FamilyPersonScreen> {
  late final _old = widget.person;
  late final _name = TextEditingController(text: _old?.name ?? '');
  late final _age = TextEditingController(text: _old == null || _old.life.bornOn != null ? '' : '${_old.age ?? ''}');
  late final _work = TextEditingController(text: _old?.studyWork ?? '');
  late final _phone = TextEditingController(text: _old?.phone ?? '');
  late final _epic = TextEditingController(text: _old?.epic ?? '');
  late final _place = TextEditingController(text: _old?.life.statusPlace ?? '');
  late final _note = TextEditingController(text: _old?.note ?? '');
  late String? _gender = _old?.gender;
  late DateTime? _bornOn = _old?.life.bornOn;
  late FamilyRelation? _relation = _old?.relation;
  late String? _relativeId =
      _old?.relativeId ?? (_old == null && widget.voters.length == 1 ? widget.voters.first.id : null);
  late VotePlace? _votePlace = _old?.votePlace;
  late VoterStatus? _status = _old?.status;
  late DateTime? _statusOn = _old?.life.statusOn;
  late DateTime? _weddingOn = _old?.life.weddingOn;
  bool _agreed = false;
  bool _saving = false;

  int? get _years => _bornOn != null ? FamilyPerson.ageOf(_bornOn, null) : int.tryParse(_age.text.trim());
  bool get _isChild => (_years ?? 18) < 18;

  @override
  void initState() {
    super.initState();
    _age.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    for (final c in [_name, _age, _work, _phone, _epic, _place, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _problem() {
    if (_name.text.trim().isEmpty) return 'Enter the name.';
    final y = _years;
    if (y == null || y < 0 || y > 120) return 'Enter the date of birth or the age.';
    if (_old == null && !_agreed) return 'Ask the family first, then tick that they agreed.';
    return null;
  }

  Map<String, dynamic> get _data {
    final child = _isChild;
    final status = child && _status == VoterStatus.married ? null : _status;
    return {
      'name': _name.text.trim(),
      'gender': _gender,
      'born_on': dbDate(_bornOn),
      'born_year': _bornOn == null ? DateTime.now().year - (_years ?? 0) : null,
      'relation': _relation?.db,
      'relative_id': _relation == null ? null : _relativeId,
      'study_work': _work.text.trim(),
      'phone': _phone.text.trim(),
      'epic': child ? null : _epic.text.trim(),
      'vote_place': child ? null : _votePlace?.db,
      'status': status?.db,
      'status_on': status == null ? null : dbDate(_statusOn),
      'status_place': status?.hasPlace ?? false ? _place.text.trim() : null,
      'wedding_on': child ? null : dbDate(_weddingOn),
      'note': _note.text.trim(),
      'agreed': _agreed,
    };
  }

  Future<void> _save() async {
    final problem = _problem();
    if (problem != null) {
      showOrgSnack(context, problem, kind: ToastKind.error);
      return;
    }
    setState(() => _saving = true);
    try {
      var id = widget.familyId;
      if (id == null) {
        id = await FamilyPerson.addFamily(widget.house!, _data);
      } else {
        await FamilyPerson.save(id, _data, id: _old?.id);
      }
      if (mounted) Navigator.of(context).pop(id);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showOrgSnack(context, familyErrorText(e), kind: ToastKind.error);
    }
  }

  Future<void> _remove() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Remove this person?'),
        content: const Text('Everything noted about them is deleted.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            style: TextButton.styleFrom(foregroundColor: OrgColors.brandRed),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    setState(() => _saving = true);
    try {
      await FamilyPerson.remove(_old!.id);
      if (mounted) Navigator.of(context).pop(widget.familyId);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showOrgSnack(context, familyErrorText(e), kind: ToastKind.error);
    }
  }

  void _setStatus(VoterStatus? s) {
    if (s == _status) return;
    setState(() {
      _status = s;
      _statusOn = null;
    });
    _place.clear();
  }

  @override
  Widget build(BuildContext context) {
    final child = _isChild;
    return Scaffold(
      backgroundColor: OrgColors.background,
      appBar: AppBar(
        backgroundColor: OrgColors.background,
        surfaceTintColor: Colors.transparent,
        title: Text(_old == null ? 'Person not on the roll' : 'Change details', style: Pal.serif(size: 21)),
        actions: [
          if (_old != null)
            IconButton(
              tooltip: tr('Remove'),
              onPressed: _saving ? null : _remove,
              icon: const Icon(Icons.delete_outline_rounded),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          if (widget.house != null)
            m.Text(widget.house!.label,
                style: const TextStyle(color: OrgColors.muted, fontSize: 13.5, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            decoration: orgInput('Name', icon: Icons.person_outline_rounded),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (db, label) in const [('male', 'Male'), ('female', 'Female'), ('third_gender', 'Third gender')])
                SoftChip(
                  label: label,
                  selected: _gender == db,
                  onTap: () => setState(() => _gender = _gender == db ? null : db),
                ),
            ],
          ),
          const SmallHeading('Date of birth or age'),
          DateField(
            label: 'Date of birth',
            icon: Icons.cake_outlined,
            value: _bornOn,
            start: DateTime(DateTime.now().year - 10),
            onChanged: (d) {
              setState(() => _bornOn = d);
              if (d != null) _age.clear();
            },
          ),
          if (_bornOn == null) ...[
            const SizedBox(height: 10),
            TextField(
              controller: _age,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(3)],
              decoration: orgInput('Or only the age', icon: Icons.numbers_rounded),
            ),
          ],
          if (widget.voters.isNotEmpty || _relation != null) ...[
            const SmallHeading('Relation'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final r in FamilyRelation.values)
                  SoftChip(
                    label: r.label,
                    selected: _relation == r,
                    onTap: () => setState(() => _relation = _relation == r ? null : r),
                  ),
              ],
            ),
            if (_relation != null && widget.voters.isNotEmpty) ...[
              const SmallHeading('Of whom?'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final v in widget.voters)
                    SoftChip(
                      label: v.name,
                      color: OrgColors.text,
                      selected: _relativeId == v.id,
                      onTap: () => setState(() => _relativeId = _relativeId == v.id ? null : v.id),
                    ),
                ],
              ),
            ],
          ],
          const SmallHeading('Study or work'),
          TextField(
            controller: _work,
            textCapitalization: TextCapitalization.sentences,
            decoration: orgInput(child ? 'Class and school (optional)' : 'Study or work (optional)',
                icon: child ? Icons.school_outlined : Icons.work_outline_rounded),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9+ ]')), LengthLimitingTextInputFormatter(16)],
            decoration: orgInput(child ? 'A parent\'s phone (optional)' : 'Mobile number (optional)',
                icon: Icons.phone_outlined),
          ),
          if (!child) ...[
            const SmallHeading('Where is their vote?'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final p in VotePlace.values)
                  SoftChip(
                    label: p.label,
                    color: OrgColors.info,
                    selected: _votePlace == p,
                    onTap: () => setState(() => _votePlace = _votePlace == p ? null : p),
                  ),
              ],
            ),
            if (_votePlace == VotePlace.elsewhere || _epic.text.isNotEmpty) ...[
              const SizedBox(height: 10),
              TextField(
                controller: _epic,
                textCapitalization: TextCapitalization.characters,
                decoration: orgInput('Voter ID (optional)', icon: Icons.badge_outlined),
              ),
            ],
          ],
          const SmallHeading('Where are they now?'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              SoftChip(
                label: 'Living here',
                icon: Icons.home_outlined,
                selected: _status == null || (child && _status == VoterStatus.married),
                onTap: () => _setStatus(null),
              ),
              for (final s in VoterStatus.values)
                if (s != VoterStatus.duplicate && (!child || s != VoterStatus.married))
                  SoftChip(
                    label: s.label,
                    icon: s.icon,
                    color: OrgColors.warning,
                    selected: _status == s,
                    onTap: () => _setStatus(s),
                  ),
            ],
          ),
          if (_status != null && !(child && _status == VoterStatus.married))
            StatusDetails(
              status: _status!,
              on: _statusOn,
              onDate: (d) => setState(() => _statusOn = d),
              place: _place,
            ),
          if (!child) ...[
            const SmallHeading('Wedding'),
            DateField(
              label: 'Wedding day (optional)',
              icon: Icons.celebration_outlined,
              value: _weddingOn,
              future: true,
              onChanged: (d) => setState(() => _weddingOn = d),
            ),
          ],
          const SmallHeading('Note'),
          TextField(
            controller: _note,
            minLines: 2,
            maxLines: 4,
            maxLength: 500,
            textCapitalization: TextCapitalization.sentences,
            decoration: orgInput('Note (optional)', icon: Icons.notes_rounded),
          ),
          if (_old == null)
            CheckboxListTile(
              value: _agreed,
              onChanged: (v) => setState(() => _agreed = v ?? false),
              activeColor: OrgColors.brandRed,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(
                child ? 'A parent agreed that we note this' : 'The family agreed that we note this',
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
              ),
            ),
          const GeoNote(
            'Note only what the family tells you. We never note a leaning for someone who is not a voter here.',
            icon: Icons.privacy_tip_outlined,
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          decoration: const BoxDecoration(
            color: OrgColors.fill,
            border: Border(top: BorderSide(color: OrgColors.line)),
          ),
          child: FilledButton(
            onPressed: _saving ? null : _save,
            style: orgFilledButton,
            child: Text(_saving ? 'Saving…' : 'Save'),
          ),
        ),
      ),
    );
  }
}
