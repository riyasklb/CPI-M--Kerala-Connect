import 'dart:async';

import 'package:flutter/material.dart' hide Text;
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../home/party_style.dart';
import '../../l10n/l10n.dart';
import '../../organisation/org_ui.dart';
import '../geo_repository.dart';
import '../geo_ui.dart';
import 'branch_data.dart';
import 'family_circle.dart';
import 'family_circle_data.dart';
import 'family_people.dart';
import 'house_visit_screen.dart';
import 'voter_data.dart';
import 'voter_update_screen.dart';
import 'voter_widgets.dart';

// Families: one family's page, with the tools the area's voter admin uses to
// fix the grouping by hand (add people, move someone to another family or a
// new one, rename, mark as checked). Families start as a guess from the
// roll; once someone changes or checks one it is "ours" and stays as it is,
// even when a newer roll is loaded.

String familyErrorText(Object e) {
  if (e is PostgrestException && e.code == 'P0001') return e.message;
  return geoErrorText(e);
}

/// "Checked by Nasar" or "Guessed from the roll".
class FamilyCheckPill extends StatelessWidget {
  const FamilyCheckPill({super.key, required this.checked, this.by, this.compact = false});

  final bool checked;
  final String? by;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final color = checked ? OrgColors.success : OrgColors.warning;
    final text = checked
        ? (by == null || compact ? 'Checked' : 'Checked by $by')
        : (compact ? 'Guess' : 'Guessed from the roll');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(checked ? Icons.verified_rounded : Icons.help_outline_rounded, size: 13, color: color),
          const SizedBox(width: 4),
          Flexible(
            child: Text(text,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }
}

/// One family: its members, house visits, and the grouping tools.
class FamilyScreen extends StatefulWidget {
  const FamilyScreen({super.key, required this.scope, required this.house, this.visiting = false});

  final VoterScope scope;
  final VoterHousehold house;

  /// Opened from the visit page: only the grouping, no way back into a visit.
  final bool visiting;

  /// Opens a family. True when anything changed (visits or grouping).
  static Future<bool> open(BuildContext context, VoterScope scope, VoterHousehold house, {bool visiting = false}) async {
    final changed = await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => FamilyScreen(scope: scope, house: house, visiting: visiting),
    ));
    return changed ?? false;
  }

  @override
  State<FamilyScreen> createState() => _FamilyScreenState();
}

class _FamilyScreenState extends State<FamilyScreen> {
  List<Voter>? _members;

  /// Children and others who are not on the roll.
  List<FamilyPerson> _others = const [];
  bool _changed = false;
  bool _busy = false;

  /// Members list (update, grouping) or the influence tree.
  bool _showTree = false;
  /// Picking members to move or take out. The visit page opens it like this.
  late bool _editing = widget.visiting && _canChange;
  final Set<String> _ticked = {};

  /// The other houses of the same family name.
  late String? _kin = widget.house.tharavadId;
  List<FamilyBrief> _kinHouses = const [];

  late String _label = widget.house.label;
  late bool _checked = widget.house.isChecked;
  late String? _checkedBy = widget.house.checkedBy;

  /// Only those who visit the house change the family.
  bool get _canChange => GeoRepository.instance.canUpdateVoters;

  VoterScope get _booth => VoterScope.booth(widget.house.partId);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await Future.wait([
        VoterData.list(_booth, VoterFilter(householdId: widget.house.id)),
        FamilyPerson.load(widget.house.id).catchError((Object _) => const <FamilyPerson>[]),
      ]);
      if (!mounted) return;
      setState(() {
        _members = r[0] as List<Voter>;
        _others = r[1] as List<FamilyPerson>;
        _ticked.removeWhere((id) => !_members!.any((v) => v.id == id));
      });
      if (_kin != null) await _loadKin();
    } catch (_) {
      if (mounted) setState(() => _members = const []);
    }
  }

  Future<void> _loadKin() async {
    try {
      final t = await FamilyCircleData.tharavad(_kin!);
      if (mounted) setState(() => _kinHouses = [for (final f in t.families) if (f.id != widget.house.id) f]);
    } catch (e) {
      debugPrint('same family: $e');
    }
  }

  /// Runs a grouping change, then reloads the members.
  Future<bool> _run(Future<void> Function() action, String done) async {
    setState(() => _busy = true);
    try {
      await action();
      _changed = true;
      if (!mounted) return true;
      setState(() {
        _checked = true;
        _checkedBy ??= tr('you');
      });
      showOrgSnack(context, done);
      await _load();
      return true;
    } catch (e) {
      if (mounted) showOrgSnack(context, familyErrorText(e));
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Everyone on one page, as on a round of visits.
  Future<void> _visit() async {
    if (!await HouseVisitScreen.open(context, _booth, houseId: widget.house.id) || !mounted) return;
    _changed = true;
    await _load();
  }

  Future<void> _openVoter(int i) async {
    final m = _members;
    if (m == null || m.isEmpty) return;
    final changed = await VoterUpdateScreen.open(context, m, i, onSaved: (v) {
      final at = _members!.indexWhere((x) => x.id == v.id);
      if (at >= 0 && mounted) setState(() => _members![at] = v);
    });
    if (changed) _changed = true;
  }

  Future<void> _rename() async {
    final controller = TextEditingController(text: _label);
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: OrgColors.background,
        title: const Text('Family name'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: orgInput('House name', hint: 'e.g. 12/341 നെടിയോടത്ത് വളപ്പിൽ'),
          onSubmitted: (v) => Navigator.of(context).pop(v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(controller.text),
            style: FilledButton.styleFrom(backgroundColor: OrgColors.brandRed),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    final v = name?.trim() ?? '';
    if (v.isEmpty || v == _label) return;
    final ok = await _run(() => VoterData.familyUpdate(widget.house.id, label: v), 'Family renamed.');
    if (ok && mounted) setState(() => _label = v);
  }

  Future<void> _markChecked() =>
      _run(() => VoterData.familyUpdate(widget.house.id), 'Marked as checked.');

  Future<void> _addPeople() async {
    final members = _members ?? const <Voter>[];
    final ids = await showOrgSheet<List<String>>(
      context,
      _AddPeopleSheet(
        familyId: widget.house.id,
        partId: widget.house.partId,
        memberIds: {for (final m in members) m.id},
      ),
    );
    if (ids == null || ids.isEmpty) return;
    await _run(() => VoterData.familyMove(ids, widget.house.id),
        ids.length == 1 ? 'Added to this family.' : '${ids.length} people added to this family.');
  }

  /// Someone not on the roll: add, or change.
  Future<void> _editOther([FamilyPerson? p]) async {
    final done = await Navigator.of(context).push<String>(MaterialPageRoute(
      builder: (_) => FamilyPersonScreen.member(
        familyId: widget.house.id,
        voters: _members ?? const [],
        person: p,
      ),
    ));
    if (done == null || !mounted) return;
    _changed = true;
    setState(() {
      _checked = true;
      _checkedBy ??= tr('you');
    });
    showOrgSnack(context, 'Saved.');
    await _load();
    // The last person of a house with no voters was removed: it is gone.
    if (mounted && _others.isEmpty && (_members?.isEmpty ?? false)) Navigator.of(context).pop(true);
  }

  Future<void> _answer(FamilyPerson p, bool same) => _run(
        () => FamilyPerson.answerMatch(p.id, same: same),
        same ? 'Joined with the voter on the roll.' : 'Saved.',
      );

  /// Where the people who do not belong in this house live.
  Future<void> _moveOut(List<Voter> people) async {
    if (people.isEmpty) return;
    final everyone = people.length == (_members?.length ?? 0);
    final who = people.length == 1 ? people.first.name : '${people.length} people';
    final ids = [for (final v in people) v.id];
    final to = await showOrgSheet<String>(
      context,
      OrgSheet(
        title: people.length == 1 ? 'Where does $who live?' : 'Where do these ${people.length} people live?',
        subtitle: everyone ? 'Everyone in this house is ticked' : null,
        children: [
          _ActionRow(
            icon: Icons.groups_rounded,
            title: 'With another family',
            subtitle: 'Choose their house in this booth',
            onTap: () => Navigator.of(context).pop('move'),
          ),
          if (!everyone) ...[
            _ActionRow(
              icon: Icons.holiday_village_outlined,
              title: 'Same family, another house',
              subtitle: 'A new house with the same family name. The houses stay linked',
              onTap: () => Navigator.of(context).pop('kin'),
            ),
            _ActionRow(
              icon: Icons.add_home_outlined,
              title: 'In a house of their own',
              subtitle: 'Not related to this family',
              onTap: () => Navigator.of(context).pop('new'),
            ),
          ],
          if (people.length == 1)
            _ActionRow(
              icon: Icons.event_busy_outlined,
              title: 'Died, moved away or married',
              subtitle: 'Note it on their page. They stay on the list until the roll is corrected',
              onTap: () => Navigator.of(context).pop('open'),
            ),
        ],
      ),
    );
    if (to == null || !mounted) return;
    switch (to) {
      case 'open':
        final i = _members?.indexWhere((x) => x.id == people.first.id) ?? -1;
        if (i >= 0) await _openVoter(i);
        return;
      case 'move':
        final target = await showOrgSheet<VoterHousehold>(
          context,
          _FamilyPickerSheet(partId: widget.house.partId, excludeId: widget.house.id, title: 'Move $who to…', near: _nameOnly(_label), linked: {for (final f in _kinHouses) f.id}),
        );
        if (target == null) return;
        await _run(() => VoterData.familyMove(ids, target.id), '${tr('Moved to')} ${target.label}');
      case 'kin' || 'new':
        final kin = to == 'kin';
        final label = await showOrgSheet<String>(
          context,
          _HouseNameSheet(
            title: kin ? 'Their other house' : 'Their house',
            name: kin ? _nameOnly(_label) : '',
            note: kin ? 'Same family name, a different house. Both houses show on each other\'s page.' : null,
          ),
        );
        if (label == null) return;
        await _run(() async {
          final id = await VoterData.familyNew(ids, label: label);
          if (kin) _kin = await FamilyCircleData.link([widget.house.id, id]);
        }, '${tr('Moved to')} $label');
    }
    if (!mounted) return;
    setState(_ticked.clear);
    // Everyone moved out: this house is gone.
    if (_members?.isEmpty ?? false) Navigator.of(context).pop(true);
  }

  /// The family name without the house number in front of it.
  static String _nameOnly(String label) =>
      label.split(RegExp(r'\s+')).where((w) => !RegExp(r'\d').hasMatch(w)).join(' ');

  /// A house already on the list that is the same family.
  Future<void> _linkHouse() async {
    final h = await showOrgSheet<VoterHousehold>(
      context,
      _FamilyPickerSheet(
          partId: widget.house.partId, excludeId: widget.house.id, title: 'Which house is the same family?', search: _nameOnly(_label)),
    );
    if (h == null) return;
    await _run(() async => _kin = await FamilyCircleData.link([widget.house.id, h.id]), 'The two houses are linked.');
  }

  Future<void> _unlink() async {
    await _run(() => FamilyCircleData.unlink(widget.house.id), 'Not linked any more.');
    if (!mounted) return;
    setState(() {
      _kin = null;
      _kinHouses = const [];
    });
  }

  Widget _editBar() {
    final m = _members ?? const <Voter>[];
    final picked = [for (final v in m) if (_ticked.contains(v.id)) v];
    return Container(
      padding: EdgeInsets.fromLTRB(16, 10, 16, 10 + MediaQuery.paddingOf(context).bottom),
      decoration: const BoxDecoration(color: OrgColors.fill, border: Border(top: BorderSide(color: OrgColors.line))),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FilledButton.icon(
            onPressed: _busy || picked.isEmpty ? null : () => _moveOut(picked),
            style: orgFilledButton,
            icon: const Icon(Icons.logout_rounded),
            label: Text(picked.isEmpty
                ? 'Tick who does not live here'
                : picked.length == 1
                    ? 'Take 1 person out of this house'
                    : 'Take ${picked.length} people out of this house'),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              for (final (i, (icon, label, tap)) in [
                (Icons.person_add_alt_1_rounded, 'Add voter', _addPeople),
                (Icons.edit_outlined, 'Rename', _rename),
                (Icons.holiday_village_outlined, 'Link house', _linkHouse),
              ].indexed) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    onPressed: _busy || _members == null ? null : tap,
                    style: orgOutlinedButton.copyWith(padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 6, vertical: 8))),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Icon(icon, size: 20),
                      const SizedBox(height: 2),
                      FittedBox(fit: BoxFit.scaleDown, child: Text(label, maxLines: 1, style: const TextStyle(fontSize: 12.5))),
                    ]),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _tickRow(Voter v) {
    final on = _ticked.contains(v.id);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: OrgCard(
        padding: const EdgeInsets.fromLTRB(6, 10, 14, 10),
        borderColor: on ? OrgColors.brandRed : null,
        onTap: _busy ? null : () => setState(() => on ? _ticked.remove(v.id) : _ticked.add(v.id)),
        child: Row(
          children: [
            Checkbox(
              value: on,
              activeColor: OrgColors.brandRed,
              onChanged: _busy ? null : (_) => setState(() => on ? _ticked.remove(v.id) : _ticked.add(v.id)),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(v.name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                  if (v.relationName != null)
                    Text('${tr(v.relationLabel)}: ${v.relationName}', style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
                ],
              ),
            ),
            Text('${v.age ?? '–'} ${v.genderShort}', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
          ],
        ),
      ),
    );
  }

  /// The other houses of this family, each opening its own page.
  List<Widget> _kinSection() => [
        if (_kinHouses.isNotEmpty) ...[
          SmallHeading(
            'Same family, other houses (${_kinHouses.length})',
            trailing: !_editing
                ? null
                : TextButton(
                    onPressed: _busy ? null : _unlink,
                    style: TextButton.styleFrom(foregroundColor: OrgColors.brandRed),
                    child: const Text('Unlink'),
                  ),
          ),
          for (final f in _kinHouses)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: OrgCard(
                onTap: () async {
                  if (!await FamilyScreen.open(context, widget.scope, f.asHousehold, visiting: widget.visiting) || !mounted) return;
                  _changed = true;
                  await _load();
                },
                child: Row(
                  children: [
                    const Icon(Icons.home_outlined, color: OrgColors.brandRed, size: 22),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(f.label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                          Text('${f.members} · ${f.names}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
                  ],
                ),
              ),
            ),
        ],
      ];

  @override
  Widget build(BuildContext context) {
    final m = _members;
    final done = m?.where((v) => v.isUpdated).length ?? 0;
    final firstOpen = m == null ? -1 : m.indexWhere((v) => !v.isUpdated);
    final noVoters = m == null ? widget.house.members == 0 : m.isEmpty;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_changed);
      },
      child: Scaffold(
        backgroundColor: OrgColors.background,
        appBar: AppBar(
          backgroundColor: OrgColors.background,
          surfaceTintColor: Colors.transparent,
          title: Text(_label, maxLines: 1, overflow: TextOverflow.ellipsis, style: Pal.serif(size: 21)),
          actions: [
            if (_canChange && _members != null)
              TextButton.icon(
                onPressed: _busy
                    ? null
                    : () => setState(() {
                          _editing = !_editing;
                          _showTree = false;
                          _ticked.clear();
                        }),
                style: TextButton.styleFrom(foregroundColor: OrgColors.brandRed),
                icon: Icon(_editing ? Icons.check_rounded : Icons.edit_outlined, size: 19),
                label: Text(_editing ? trAs('Done', 'button') : 'Edit'),
              ),
          ],
          bottom: _busy
              ? const PreferredSize(
                  preferredSize: Size.fromHeight(2),
                  child: LinearProgressIndicator(minHeight: 2, color: OrgColors.brandRed),
                )
              : null,
        ),
        bottomNavigationBar: _editing ? _editBar() : null,
        body: RefreshIndicator(
          color: OrgColors.brandRed,
          onRefresh: _load,
          child: ListView(
            padding: EdgeInsets.fromLTRB(16, 4, 16, 32 + MediaQuery.paddingOf(context).bottom),
            children: [
              if (!_editing) OrgCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Flexible(child: FamilyCheckPill(checked: _checked, by: _checkedBy)),
                        const SizedBox(width: 8),
                        Text('Booth ${widget.house.partNumber}', style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
                        const Spacer(),
                        Text('${m?.length ?? widget.house.members} voters',
                            style: const TextStyle(color: OrgColors.text, fontSize: 12.5, fontWeight: FontWeight.w600)),
                      ],
                    ),
                    if (!noVoters) ...[
                      const SizedBox(height: 12),
                      UpdateProgress(done: done, total: m?.length ?? widget.house.members, compact: true),
                      if (!widget.visiting) const SizedBox(height: 12),
                      if (!widget.visiting) FilledButton.icon(
                        onPressed: m == null || m.isEmpty ? null : _canChange ? _visit : () => _openVoter(0),
                        style: orgFilledButton,
                        icon: const Icon(Icons.how_to_reg_rounded),
                        label: Text(!_canChange
                            ? 'Open voters'
                            : firstOpen < 0 && m != null
                                ? 'Review this family'
                                : 'Update this family'),
                      ),
                    ],
                    if (!_checked && _canChange) ...[
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: _busy || m == null ? null : _markChecked,
                        style: orgOutlinedButton,
                        icon: const Icon(Icons.verified_outlined),
                        label: const Text('This family is correct'),
                      ),
                    ],
                  ],
                ),
              ),
              if (!noVoters && !_editing) ...[
                const SizedBox(height: 14),
                _Segments(
                  showTree: _showTree,
                  membersLabel: m == null ? 'Members' : 'Members (${m.length + _others.length})',
                  onChanged: (v) => setState(() => _showTree = v),
                ),
              ],
              if (_showTree && !noVoters) ...[
                if (m == null)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: SkeletonList(),
                  )
                else
                  FamilyCircleSection(
                    key: ValueKey(Object.hashAll([for (final v in m) v.id])),
                    scope: widget.scope,
                    familyId: widget.house.id,
                    members: m,
                    onOpenVoter: (v) {
                      final i = m.indexWhere((x) => x.id == v.id);
                      if (i >= 0) _openVoter(i);
                    },
                    onChanged: () => setState(() {
                      _changed = true;
                      _checked = true;
                      _checkedBy ??= tr('you');
                    }),
                  ),
              ] else ...[
                SmallHeading(
                  m == null ? 'On the roll' : 'On the roll (${m.length})',
                  trailing: !_canChange || _editing ? null : TextButton.icon(
                    onPressed: _busy || m == null ? null : _addPeople,
                    icon: const Icon(Icons.person_add_alt_1_rounded, size: 19),
                    label: const Text('Add people'),
                    style: TextButton.styleFrom(foregroundColor: OrgColors.brandRed),
                  ),
                ),
                if (m == null)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: SkeletonList(),
                  )
                else if (m.isEmpty)
                  EmptyHint(
                    icon: Icons.group_off_rounded,
                    message: _others.isEmpty
                        ? 'Nobody is in this family now.'
                        : 'Nobody in this house is on this booth\'s roll.',
                  )
                else
                  for (var i = 0; i < m.length; i++)
                    if (_editing) _tickRow(m[i]) else Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Stack(
                        children: [
                          VoterTile(voter: m[i], onTap: () => _openVoter(i)),
                          if (_canChange)
                            Positioned(
                              right: 0,
                              bottom: 0,
                              child: IconButton(
                                tooltip: tr('Move or take out'),
                                visualDensity: VisualDensity.compact,
                                onPressed: _busy ? null : () => _moveOut([m[i]]),
                                icon: const Icon(Icons.more_horiz_rounded, color: OrgColors.muted),
                              ),
                            ),
                        ],
                      ),
                    ),
                ..._kinSection(),
                SmallHeading(
                  _others.isEmpty ? 'Not on the roll' : 'Not on the roll (${_others.length})',
                  trailing: !_canChange ? null : TextButton.icon(
                    onPressed: _busy || m == null ? null : _editOther,
                    icon: const Icon(Icons.add_rounded, size: 19),
                    label: const Text('Add'),
                    style: TextButton.styleFrom(foregroundColor: OrgColors.brandRed),
                  ),
                ),
                if (_others.isEmpty)
                  const Text('Children, and adults whose name is not on this roll.',
                      style: TextStyle(color: OrgColors.muted, fontSize: 12.5))
                else
                  for (final p in _others)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: FamilyPersonTile(
                        person: p,
                        onTap: _canChange ? () => _editOther(p) : null,
                        onAnswer: _busy || !_canChange ? null : (same) => _answer(p, same),
                      ),
                    ),
              ],
              if (!_showTree) const SizedBox(height: 4),
              if (!_showTree)
                GeoNote(!_canChange
                  ? 'You can look, not change. The branch secretary, the voter admin and the booth secretary look after the families.'
                  : _checked
                  ? 'Grouped by our side. It stays like this when a newer roll is loaded.'
                  : 'Guessed from the house number and name on the roll. Tap Edit if someone does not belong here; '
                      'any change marks the family as checked.'),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActionRow extends StatelessWidget {
  const _ActionRow({required this.icon, required this.title, required this.subtitle, required this.onTap});

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: CircleAvatar(
          backgroundColor: OrgColors.brandRed.withValues(alpha: 0.08),
          child: Icon(icon, color: OrgColors.brandRed, size: 21),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
        subtitle: Text(subtitle, style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
        onTap: onTap,
      );
}

// ------------------------------------------------------------ add people

/// Pick people to add: suggestions first (relatives named on the roll,
/// same house name), or search the booth. Returns the chosen voter ids.
class _AddPeopleSheet extends StatefulWidget {
  const _AddPeopleSheet({required this.familyId, required this.partId, required this.memberIds});

  /// Null for a family that is only being made now.
  final String? familyId;
  final String partId;
  final Set<String> memberIds;

  @override
  State<_AddPeopleSheet> createState() => _AddPeopleSheetState();
}

class _Person {
  _Person.fromSuggestion(FamilySuggestion s)
      : id = s.id,
        serial = s.serial,
        name = s.name,
        relation = s.relationName == null ? null : '${tr(s.relationLabel)}: ${s.relationName}',
        house = s.house,
        ageGender = '${s.age ?? '–'} ${s.genderShort}',
        familyLabel = s.familyLabel,
        familyMembers = s.familyMembers,
        isRelative = s.isRelative;

  _Person.fromVoter(Voter v)
      : id = v.id,
        serial = v.serial,
        name = v.name,
        relation = v.relationName == null ? null : '${tr(v.relationLabel)}: ${v.relationName}',
        house = v.house,
        ageGender = '${v.age ?? '–'} ${v.genderShort}',
        familyLabel = v.householdLabel,
        familyMembers = null,
        isRelative = false;

  final String id;
  final int serial;
  final String name;
  final String? relation;
  final String? house;
  final String ageGender;
  final String? familyLabel;
  final int? familyMembers;
  final bool isRelative;
}

class _AddPeopleSheetState extends State<_AddPeopleSheet> {
  List<_Person>? _suggested;
  List<_Person>? _found;
  bool _failed = false;
  String _query = '';
  Timer? _debounce;
  int _request = 0;
  final Map<String, _Person> _picked = {};

  @override
  void initState() {
    super.initState();
    _loadSuggestions();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _loadSuggestions() async {
    final id = widget.familyId;
    if (id == null) {
      _suggested = const [];
      return;
    }
    try {
      final s = await VoterData.familySuggestions(id);
      if (mounted) setState(() => _suggested = [for (final x in s) _Person.fromSuggestion(x)]);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _search(String q) {
    _query = q.trim();
    _debounce?.cancel();
    if (_query.isEmpty) {
      setState(() => _found = null);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      final req = ++_request;
      try {
        final list = await VoterData.list(VoterScope.booth(widget.partId), VoterFilter(search: _query));
        if (mounted && req == _request) {
          setState(() => _found = [
                for (final v in list)
                  if (!widget.memberIds.contains(v.id)) _Person.fromVoter(v),
              ]);
        }
      } catch (_) {
        if (mounted && req == _request) setState(() => _found = const []);
      }
    });
  }

  void _toggle(_Person p) => setState(() {
        if (_picked.remove(p.id) == null) _picked[p.id] = p;
      });

  @override
  Widget build(BuildContext context) {
    final searching = _query.isNotEmpty;
    final list = searching ? _found : _suggested;
    final relatives = list?.where((p) => p.isRelative).toList() ?? const <_Person>[];
    final sameHouse = list?.where((p) => !p.isRelative).toList() ?? const <_Person>[];
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.88,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Add people to this family',
                    style: TextStyle(fontFamily: Pal.serifFont, fontFamilyFallback: Pal.serifFallback, letterSpacing: -0.3, fontSize: 18, fontWeight: FontWeight.w600, color: OrgColors.text)),
                const SizedBox(height: 4),
                const Text('Tick everyone who lives in this house, then add them.',
                    style: TextStyle(color: OrgColors.muted, fontSize: 12.5)),
                const SizedBox(height: 12),
                TextField(
                  onChanged: _search,
                  textInputAction: TextInputAction.search,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: orgInput('Search this booth', hint: 'Name, house name or serial number', icon: Icons.search_rounded),
                ),
              ],
            ),
          ),
          Expanded(
            child: _failed && !searching
                ? const EmptyHint(icon: Icons.cloud_off_rounded, message: 'Could not load suggestions. Search instead.')
                : list == null
                    ? const SkeletonList()
                    : list.isEmpty
                        ? EmptyHint(
                            icon: Icons.person_search_rounded,
                            message: searching ? 'Nobody in this booth matches.' : 'No suggestions. Search the booth by name or house.',
                          )
                        : ListView(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                            children: [
                              if (searching) ...[
                                for (final p in list) _personRow(p),
                              ] else ...[
                                if (relatives.isNotEmpty) ...[
                                  const SmallHeading('Named as relatives on the roll'),
                                  for (final p in relatives) _personRow(p),
                                ],
                                if (sameHouse.isNotEmpty) ...[
                                  const SmallHeading('Same house name'),
                                  for (final p in sameHouse) _personRow(p),
                                ],
                              ],
                            ],
                          ),
          ),
          Container(
            padding: EdgeInsets.fromLTRB(16, 10, 16, 10 + MediaQuery.paddingOf(context).bottom),
            decoration: const BoxDecoration(
              color: OrgColors.fill,
              border: Border(top: BorderSide(color: OrgColors.line)),
            ),
            child: FilledButton.icon(
              onPressed: _picked.isEmpty ? null : () => Navigator.of(context).pop(_picked.keys.toList()),
              style: orgFilledButton,
              icon: const Icon(Icons.group_add_rounded),
              label: Text(_picked.isEmpty
                  ? 'Choose people to add'
                  : _picked.length == 1
                      ? 'Add 1 person'
                      : 'Add ${_picked.length} people'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _personRow(_Person p) {
    final on = _picked.containsKey(p.id);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: OrgCard(
        padding: const EdgeInsets.fromLTRB(6, 8, 12, 8),
        borderColor: on ? OrgColors.brandRed : null,
        onTap: () => _toggle(p),
        child: Row(
          children: [
            Checkbox(
              value: on,
              onChanged: (_) => _toggle(p),
              activeColor: OrgColors.brandRed,
              visualDensity: VisualDensity.compact,
            ),
            SizedBox(
              width: 34,
              child: Text('${p.serial}',
                  style: const TextStyle(color: OrgColors.brandRed, fontWeight: FontWeight.w600, fontSize: 14)),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(p.name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                  if (p.relation != null)
                    Text(p.relation!, style: const TextStyle(color: OrgColors.muted, fontSize: 12)),
                  if (p.house != null)
                    Text(p.house!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: OrgColors.muted, fontSize: 12)),
                  if (p.familyLabel != null) ...[
                    const SizedBox(height: 3),
                    Text(
                      p.familyMembers == null || p.familyMembers! <= 1
                          ? 'Now: on their own'
                          : 'Now with: ${p.familyLabel} (${p.familyMembers})',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: OrgColors.info, fontSize: 11.5, fontWeight: FontWeight.w600),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 6),
            Text(p.ageGender, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5)),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------- add a family

/// Adds a family by hand: the house, then its voters from the roll, or, when
/// nobody there is on the roll, its first person. Opens the new family.
/// True when one was added.
Future<bool> addFamilyByHand(BuildContext context, VoterScope scope) async {
  final (house, onRoll) = await showOrgSheet<(NewHouse, bool)>(context, _NewHouseSheet(scope: scope)) ?? (null, false);
  if (house == null || !context.mounted) return false;
  String? id;
  if (onRoll) {
    final ids = await showOrgSheet<List<String>>(
      context,
      _AddPeopleSheet(familyId: null, partId: house.partId, memberIds: const {}),
    );
    if (ids == null || ids.isEmpty) return false;
    try {
      id = await VoterData.familyNew(ids, label: house.label);
    } catch (e) {
      if (context.mounted) showOrgSnack(context, familyErrorText(e));
      return false;
    }
  } else {
    id = await Navigator.of(context).push<String>(MaterialPageRoute(
      builder: (_) => FamilyPersonScreen.newHouse(house: house),
    ));
  }
  if (id == null) return false;
  // If it cannot be opened now, it is saved and the list shows it.
  if (context.mounted) await openFamilyById(context, partId: house.partId, familyId: id);
  return true;
}

/// Opens a family known only by its id. False if it is not there any more.
Future<bool> openFamilyById(BuildContext context, {required String partId, required String familyId}) async {
  try {
    final scope = VoterScope.booth(partId);
    final all = await VoterData.households(scope);
    final house = all.where((h) => h.id == familyId).firstOrNull;
    if (house == null || !context.mounted) return false;
    await FamilyScreen.open(context, scope, house);
    return true;
  } catch (_) {
    return false;
  }
}

class _NewHouseSheet extends StatefulWidget {
  const _NewHouseSheet({required this.scope});

  final VoterScope scope;

  @override
  State<_NewHouseSheet> createState() => _NewHouseSheetState();
}

class _NewHouseSheetState extends State<_NewHouseSheet> {
  final _label = TextEditingController();

  /// Each booth and branch the house can be in.
  List<BranchSlice>? _places;
  BranchSlice? _place;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _label.addListener(() => setState(() {}));
    _load();
  }

  @override
  void dispose() {
    _label.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final s = widget.scope;
    try {
      final all = await BranchLinks.overview(s.localBodyId);
      final branch = s.branchId == VoterScope.noBranch ? null : s.branchId;
      final places = [
        for (final x in all)
          if ((s.partId == null || x.partId == s.partId) && (s.branchId == null || x.branchId == branch)) x,
      ];
      if (!mounted) return;
      setState(() {
        _places = places;
        _place = places.length == 1 ? places.first : null;
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _done(bool onRoll) {
    final p = _place!;
    Navigator.of(context).pop((NewHouse(partId: p.partId, branchId: p.branchId, label: _label.text.trim()), onRoll));
  }

  @override
  Widget build(BuildContext context) {
    final places = _places;
    final ready = _place != null && _label.text.trim().isNotEmpty;
    return OrgSheet(
      title: 'Add a family',
      children: [
        TextField(
          controller: _label,
          textCapitalization: TextCapitalization.words,
          decoration: orgInput('House name and number', hint: 'e.g. 12/341 നെടിയോടത്ത് വളപ്പിൽ', icon: Icons.home_outlined),
        ),
        if (_failed)
          const EmptyHint(icon: Icons.cloud_off_rounded, message: 'Could not load. Close this and try again.')
        else if (places == null)
          const Padding(
            padding: EdgeInsets.all(20),
            child: Center(child: CircularProgressIndicator(color: OrgColors.brandRed)),
          )
        else if (places.length > 1) ...[
          const SmallHeading('Where is the house?'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final p in places)
                SoftChip(
                  label: 'Booth ${p.partNumber} · ${p.branchName ?? 'No branch yet'}',
                  selected: _place == p,
                  onTap: () => setState(() => _place = p),
                ),
            ],
          ),
        ],
        const SizedBox(height: 18),
        FilledButton.icon(
          onPressed: ready ? () => _done(true) : null,
          style: orgFilledButton,
          icon: const Icon(Icons.how_to_vote_outlined),
          label: const Text('Choose its voters from the roll'),
        ),
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: ready ? () => _done(false) : null,
          style: orgOutlinedButton,
          child: const Text('Nobody there is on this roll'),
        ),
      ],
    );
  }
}

// --------------------------------------------------------- family picker

/// Choose another family of the same booth to move someone into.
class _FamilyPickerSheet extends StatefulWidget {
  const _FamilyPickerSheet({required this.partId, required this.excludeId, required this.title, this.search = '', this.near = '', this.linked = const {}});

  final String partId;
  final String excludeId;
  final String title;

  /// What the list starts with.
  final String search;

  /// Shown first: the houses linked to this one, then those with this name.
  final String near;
  final Set<String> linked;

  @override
  State<_FamilyPickerSheet> createState() => _FamilyPickerSheetState();
}

class _FamilyPickerSheetState extends State<_FamilyPickerSheet> {
  late final _query = TextEditingController(text: widget.search);
  List<VoterHousehold>? _families;
  Timer? _debounce;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _load(widget.search);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    super.dispose();
  }

  Future<void> _load(String q) async {
    final req = ++_request;
    try {
      final f = await VoterData.households(VoterScope.booth(widget.partId), search: q);
      if (mounted && req == _request) {
        final all = f.where((h) => h.id != widget.excludeId).toList();
        bool same(VoterHousehold h) => widget.near.isNotEmpty && _FamilyScreenState._nameOnly(h.label) == widget.near;
        setState(() => _families = [
              ...all.where((h) => widget.linked.contains(h.id)),
              ...all.where((h) => !widget.linked.contains(h.id) && same(h)),
              ...all.where((h) => !widget.linked.contains(h.id) && !same(h)),
            ]);
      }
    } catch (_) {
      if (mounted && req == _request) setState(() => _families = const []);
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = _families;
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.85,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(widget.title,
                    style: const TextStyle(fontFamily: Pal.serifFont, fontFamilyFallback: Pal.serifFallback, letterSpacing: -0.3, fontSize: 18, fontWeight: FontWeight.w600, color: OrgColors.text)),
                const SizedBox(height: 12),
                TextField(
                  controller: _query,
                  onChanged: (v) {
                    _debounce?.cancel();
                    _debounce = Timer(const Duration(milliseconds: 350), () => _load(v.trim()));
                  },
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: orgInput('Search families', hint: 'House name or a member\'s name', icon: Icons.search_rounded),
                ),
              ],
            ),
          ),
          Expanded(
            child: f == null
                ? const SkeletonList()
                : f.isEmpty
                    ? const EmptyHint(icon: Icons.home_outlined, message: 'No families match.')
                    : ListView.separated(
                        padding: EdgeInsets.fromLTRB(16, 0, 16, 24 + MediaQuery.paddingOf(context).bottom),
                        itemCount: f.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (context, i) {
                          final h = f[i];
                          return OrgCard(
                            onTap: () => Navigator.of(context).pop(h),
                            child: Row(
                              children: [
                                CircleAvatar(
                                  radius: 18,
                                  backgroundColor: OrgColors.brandRed.withValues(alpha: 0.08),
                                  child: Text('${h.members}',
                                      style: const TextStyle(color: OrgColors.brandRed, fontWeight: FontWeight.w600)),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(h.label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                                      if (h.memberNames.isNotEmpty)
                                        Text(h.memberNames,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(color: OrgColors.muted, fontSize: 12)),
                                    ],
                                  ),
                                ),
                                if (h.isChecked) const Icon(Icons.verified_rounded, color: OrgColors.success, size: 18),
                              ],
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}

/// The number and name of a house being added. Returns them as one label.
class _HouseNameSheet extends StatefulWidget {
  const _HouseNameSheet({required this.title, required this.name, this.note});

  final String title;
  final String name;
  final String? note;

  @override
  State<_HouseNameSheet> createState() => _HouseNameSheetState();
}

class _HouseNameSheetState extends State<_HouseNameSheet> {
  final _number = TextEditingController();
  late final _name = TextEditingController(text: widget.name);

  @override
  void dispose() {
    _number.dispose();
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => OrgSheet(
        title: widget.title,
        subtitle: widget.note,
        children: [
          TextField(
            controller: _number,
            autofocus: true,
            onChanged: (_) => setState(() {}),
            decoration: orgInput('House number, if known', hint: 'e.g. 12/342', icon: Icons.tag_rounded),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _name,
            onChanged: (_) => setState(() {}),
            textCapitalization: TextCapitalization.words,
            decoration: orgInput('Family or house name', icon: Icons.home_outlined),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _name.text.trim().isEmpty
                ? null
                : () => Navigator.of(context)
                    .pop([_number.text.trim(), _name.text.trim()].where((x) => x.isNotEmpty).join(' ')),
            style: orgFilledButton,
            child: const Text('Make this house'),
          ),
        ],
      );
}

/// "Members" or "Who influences whom" on a family's page.
class _Segments extends StatelessWidget {
  const _Segments({required this.showTree, required this.membersLabel, required this.onChanged});

  final bool showTree;
  final String membersLabel;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget seg(bool tree, IconData icon, String label) {
      final on = showTree == tree;
      return Expanded(
        child: GestureDetector(
          onTap: () => onChanged(tree),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
            decoration: BoxDecoration(
              color: on ? OrgColors.brandRed : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 17, color: on ? Colors.white : OrgColors.muted),
                const SizedBox(width: 6),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(label,
                        maxLines: 1,
                        style: TextStyle(
                          color: on ? Colors.white : OrgColors.text,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        )),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: OrgColors.cardTop,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: OrgColors.line),
      ),
      child: Row(
        children: [
          seg(false, Icons.groups_rounded, membersLabel),
          const SizedBox(width: 4),
          seg(true, Icons.account_tree_rounded, 'Who influences whom'),
        ],
      ),
    );
  }
}
