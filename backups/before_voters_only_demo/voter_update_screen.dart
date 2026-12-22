import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../home/party_style.dart';
import '../../l10n/l10n.dart';
import '../../organisation/org_ui.dart';
import '../geo_repository.dart';
import '../geo_ui.dart';
import 'life_fields.dart';
import 'suspicious_votes.dart' show ReportVoteScreen;
import 'voter_data.dart';
import 'voter_widgets.dart';
import 'voter_demo.dart';

/// One voter: the roll details, and our side's update. "Save & next" moves
/// through the list it was opened from, for quick house-to-house work.
/// Returns true when anything was saved.
class VoterUpdateScreen extends StatefulWidget {
  const VoterUpdateScreen({super.key, required this.voters, required this.index, this.onSaved});

  final List<Voter> voters;
  final int index;

  /// Called with the voter after each save, so the list can show it at once.
  final ValueChanged<Voter>? onSaved;

  static Future<bool> open(BuildContext context, List<Voter> voters, int index, {ValueChanged<Voter>? onSaved}) async {
    final saved = await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => VoterUpdateScreen(voters: voters, index: index, onSaved: onSaved),
    ));
    return saved ?? false;
  }

  @override
  State<VoterUpdateScreen> createState() => _VoterUpdateScreenState();
}

class _VoterUpdateScreenState extends State<VoterUpdateScreen> {
  late final List<Voter> _list = [...widget.voters];
  late int _i = widget.index;
  final _scroll = ScrollController();
  final _phone = TextEditingController();
  final _job = TextEditingController();
  final _remark = TextEditingController();
  final _place = TextEditingController();
  DateTime? _statusOn;
  VotePlan? _plan;
  DateTime? _bornOn;
  DateTime? _weddingOn;
  VoterSide? _side;
  VoterCommunity? _community;

  /// A one-tap job, or null with [_otherJob] for a job typed in words.
  VoterJob? _jobPick;
  bool _otherJob = false;
  VoterStatus? _status;
  Set<VoterNeed> _needs = {};
  bool _saving = false;
  bool _savedAny = false;

  Voter get _v => _list[_i];

  /// Electoral admins, area and district secretaries look on; the database refuses their changes.
  bool get _canChange => GeoRepository.instance.canUpdateVoters;

  /// Everyone of this house in the list it was opened from.
  List<Voter> get _family => _v.householdId == null
      ? const []
      : [for (final o in _list) if (o.householdId == _v.householdId) o];

  bool get _hasNext => _i < _list.length - 1;

  VoterUpdate get _draft => VoterUpdate(
        side: _side,
        community: _community,
        status: _status,
        needs: _needs,
        phone: _phone.text,
        employment: _jobPick?.db ?? (_otherJob ? _job.text : ''),
        remark: _remark.text,
        life: VoterLife(
          statusOn: _status == null || _status == VoterStatus.duplicate ? null : _statusOn,
          statusPlace: _status?.hasPlace ?? false ? _place.text : '',
          votePlan: _status == null || _status!.mayCome ? _plan : null,
          bornOn: _bornOn,
          weddingOn: _weddingOn,
        ),
      );

  /// The saved update, with an older job typed in words read as a choice.
  VoterUpdate get _saved {
    final u = _v.update;
    final j = VoterJob.parse(u.employment);
    if (j == null || j.db == u.employment) return u;
    return VoterUpdate(
      side: u.side,
      community: u.community,
      status: u.status,
      needs: u.needs,
      phone: u.phone,
      employment: j.db,
      remark: u.remark,
      life: u.life,
    );
  }

  bool get _dirty => _draft != _saved;

  @override
  void initState() {
    super.initState();
    _fill();
    for (final c in [_phone, _job, _remark, _place]) {
      c.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    _phone.dispose();
    _job.dispose();
    _remark.dispose();
    _place.dispose();
    super.dispose();
  }

  void _fill() {
    final u = _v.update;
    _side = u.side;
    _community = u.community;
    _status = u.status;
    _needs = {...u.needs};
    _phone.text = u.phone;
    _jobPick = VoterJob.parse(u.employment);
    _otherJob = _jobPick == null && u.employment.trim().isNotEmpty;
    _job.text = _jobPick == null ? u.employment : '';
    _remark.text = u.remark;
    _place.text = u.life.statusPlace;
    _statusOn = u.life.statusOn;
    _plan = u.life.votePlan;
    _bornOn = u.life.bornOn;
    _weddingOn = u.life.weddingOn;
  }

  /// A different answer to "Where is the voter now?": the old date and
  /// place no longer fit.
  void _setStatus(VoterStatus? s) {
    if (s == _status) return;
    final back = s == _v.status;
    setState(() {
      _status = s;
      _statusOn = back ? _v.life.statusOn : null;
      _plan = back ? _v.life.votePlan : null;
    });
    _place.text = back ? _v.life.statusPlace : '';
  }

  String? _phoneProblem(String text) {
    var digits = text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return null;
    if (digits.length == 12 && digits.startsWith('91')) digits = digits.substring(2);
    if (!RegExp(r'^[6-9][0-9]{9}$').hasMatch(digits)) return 'Enter a 10-digit mobile number.';
    return null;
  }

  Future<bool> _save() async {
    final problem = _phoneProblem(_phone.text);
    if (problem != null) {
      showOrgSnack(context, problem);
      return false;
    }
    final draft = _draft;
    setState(() => _saving = true);
    try {
      await VoterData.save(_v.id, draft);
      if (!mounted) return false;
      final updated = _v.withUpdate(draft, by: tr('You'));
      setState(() {
        _list[_i] = updated;
        _saving = false;
        _savedAny = true;
      });
      widget.onSaved?.call(updated);
      return true;
    } catch (e) {
      if (!mounted) return false;
      setState(() => _saving = false);
      final text = e.toString();
      showOrgSnack(context, text.contains('10-digit') ? 'Enter a 10-digit mobile number.' : geoErrorText(e));
      return false;
    }
  }

  /// "Same for family": this voter's side and community for everyone on the
  /// roll in the house. Saves this voter first.
  Future<void> _sameForFamily() async {
    final v = _v;
    if (v.householdId == null || (_side == null && _community == null)) return;
    final what = [if (_side != null) tr(_side!.label), if (_community != null) tr(_community!.label)].join(' · ');
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Same for the whole family?'),
        content: Text('$what — ${tr('for everyone on the roll in this house. You can change anyone who is different.')}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(backgroundColor: OrgColors.brandRed),
            child: const Text('Yes, for all'),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    if (_dirty && !await _save()) return;
    setState(() => _saving = true);
    try {
      await VoterData.familyApply(v.id, side: _side, community: _community);
      if (!mounted) return;
      setState(() {
        for (var k = 0; k < _list.length; k++) {
          final o = _list[k];
          if (o.householdId != v.householdId || k == _i) continue;
          final u = o.update;
          final changed = o.withUpdate(
            VoterUpdate(
              side: _side ?? u.side,
              community: _community ?? u.community,
              status: u.status,
              needs: u.needs,
              phone: u.phone,
              employment: u.employment,
              remark: u.remark,
              life: u.life,
            ),
            by: tr('You'),
          );
          _list[k] = changed;
          widget.onSaved?.call(changed);
        }
        _saving = false;
        _savedAny = true;
      });
      showOrgSnack(context, 'Saved for the whole family.');
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showOrgSnack(context, geoErrorText(e));
    }
  }

  Future<void> _saveOnly() async {
    if (await _save() && mounted) {
      showOrgSnack(context, _draft.isEmpty ? 'Update removed.' : 'Saved.');
    }
  }

  Future<void> _saveAndNext() async {
    if (!await _save() || !mounted) return;
    _moveTo(_i + 1);
  }

  void _moveTo(int i) {
    if (i < 0 || i >= _list.length) return;
    setState(() {
      _i = i;
      _fill();
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  /// Unsaved changes: save, drop them, or stay.
  Future<bool> _okToLeave() async {
    if (!_dirty) return true;
    final choice = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Save changes?'),
        content: const Text('You changed this voter\'s details but did not save.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, 'stay'), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(context, 'discard'), child: const Text('Discard')),
          FilledButton(
            onPressed: () => Navigator.pop(context, 'save'),
            style: FilledButton.styleFrom(backgroundColor: OrgColors.brandRed),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (choice == 'save') return _save();
    return choice == 'discard';
  }

  Future<void> _go(int i) async {
    if (await _okToLeave() && mounted) _moveTo(i);
  }

  Future<void> _leave() async {
    if (await _okToLeave() && mounted) Navigator.of(context).pop(_savedAny);
  }

  Future<void> _call() async {
    final digits = _phone.text.replaceAll(RegExp(r'[^0-9+]'), '');
    if (digits.isEmpty) return;
    final ok = await launchUrl(Uri(scheme: 'tel', path: digits));
    if (!ok && mounted) showOrgSnack(context, 'Could not open the phone app.');
  }

  @override
  Widget build(BuildContext context) {
    final v = _v;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: Scaffold(
        backgroundColor: OrgColors.background,
        appBar: AppBar(
          backgroundColor: OrgColors.background,
          surfaceTintColor: Colors.transparent,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Booth ${v.partNumber} · Serial ${v.serial}', style: Pal.serif(size: 19)),
              if (_list.length > 1 || VoterDemo.instance.active)
                Text(
                    [
                      if (VoterDemo.instance.active) tr('Demo'),
                      if (_list.length > 1) tr('${_i + 1} of ${_list.length} in this list'),
                    ].join(' · '),
                    style: const TextStyle(fontFamily: Pal.sansFont, fontFamilyFallback: Pal.sansFallback, color: OrgColors.muted, fontSize: 12, fontWeight: FontWeight.w400)),
            ],
          ),
          actions: [
            if (_list.length > 1) ...[
              IconButton(
                tooltip: tr('Previous voter'),
                onPressed: _i > 0 && !_saving ? () => _go(_i - 1) : null,
                icon: const Icon(Icons.chevron_left_rounded),
              ),
              IconButton(
                tooltip: tr('Next voter'),
                onPressed: _hasNext && !_saving ? () => _go(_i + 1) : null,
                icon: const Icon(Icons.chevron_right_rounded),
              ),
            ],
          ],
        ),
        body: ListView(
          controller: _scroll,
          padding: EdgeInsets.fromLTRB(20, 4, 20, 24 + MediaQuery.paddingOf(context).bottom),
          children: [
            _RollCard(voter: v),
            if (_family.length > 1) ...[
              const SizedBox(height: 16),
              _FamilyStrip(voters: _family, chosen: v.id, onTap: _saving ? null : (o) => _go(_list.indexOf(o))),
            ],
            const SizedBox(height: 16),
            _UpdatedBanner(voter: v, dirty: _dirty),
            const SizedBox(height: 14),
            _Noted(steps: [
              ('Side', _side != null),
              ('Job', _jobPick != null || (_otherJob && _job.text.trim().isNotEmpty)),
              ('Community', _community != null),
              ('Will vote', _plan != null || (_status != null && !_status!.mayCome)),
            ]),
            if (!_canChange)
              const GeoNote(
                  'You can look, not change. The branch secretary, the voter admin or the booth secretary notes the visits.',
                  icon: Icons.visibility_outlined),
            for (final part in <Widget>[
              SmallHeading('Side', trailing: _clear(_side != null, () => _side = null)),
              _SidePicker(value: _side, onPick: (l) => setState(() => _side = _side == l ? null : l)),
              const SmallHeading('Job'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final j in VoterJob.values)
                    SoftChip(
                      label: j.label,
                      color: OrgColors.text,
                      selected: _jobPick == j,
                      onTap: () => setState(() {
                        _jobPick = _jobPick == j ? null : j;
                        _otherJob = false;
                      }),
                    ),
                  SoftChip(
                    label: 'Other',
                    icon: Icons.edit_outlined,
                    color: OrgColors.text,
                    selected: _otherJob,
                    onTap: () => setState(() {
                      _otherJob = !_otherJob;
                      _jobPick = null;
                    }),
                  ),
                ],
              ),
              if (_otherJob) ...[
                const SizedBox(height: 8),
                TextField(
                  controller: _job,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: orgInput('Which job?', icon: Icons.work_outline_rounded),
                ),
              ],
              SmallHeading('Community', trailing: _clear(_community != null, () => _community = null)),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final c in VoterCommunity.values)
                    SoftChip(
                      label: c.label,
                      color: OrgColors.text,
                      selected: _community == c,
                      onTap: () => setState(() => _community = _community == c ? null : c),
                    ),
                ],
              ),
              const GeoNote('Note side and community only as the voter told you or as you saw yourself. '
                  'Never guess them from a name.',
                  icon: Icons.privacy_tip_outlined),
              if (v.householdId != null && (_side != null || _community != null))
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: _saving ? null : _sameForFamily,
                    icon: const Icon(Icons.groups_rounded, size: 18, color: OrgColors.brandRed),
                    label: const Text('Same side and community for the whole family',
                        style: TextStyle(color: OrgColors.brandRed, fontWeight: FontWeight.w600)),
                  ),
                ),
              const SmallHeading('Where is the voter now?'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  SoftChip(
                    label: 'Here',
                    icon: Icons.home_outlined,
                    selected: _status == null,
                    onTap: () => _setStatus(null),
                  ),
                  for (final s in VoterStatus.values)
                    SoftChip(
                      label: s.label,
                      icon: s.icon,
                      color: OrgColors.warning,
                      selected: _status == s,
                      onTap: () => _setStatus(s),
                    ),
                ],
              ),
              if (_status != null && _status != VoterStatus.duplicate)
                StatusDetails(
                  status: _status!,
                  on: _statusOn,
                  onDate: (d) => setState(() => _statusOn = d),
                  place: _place,
                  plan: _plan,
                  onPlan: (p) => setState(() => _plan = p),
                ),
              if (_status == null) ...[
                const SmallHeading('Will they vote?'),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final p in VotePlan.values)
                      SoftChip(
                        label: switch (p) {
                          VotePlan.coming => 'Yes',
                          VotePlan.notComing => 'No',
                          VotePlan.notSure => 'Not sure',
                        },
                        color: OrgColors.success,
                        selected: _plan == p,
                        onTap: () => setState(() => _plan = _plan == p ? null : p),
                      ),
                  ],
                ),
              ],
              const SmallHeading('Needs'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final n in VoterNeed.values)
                    SoftChip(
                      label: n.label,
                      icon: n.icon,
                      color: OrgColors.info,
                      selected: _needs.contains(n),
                      onTap: () => setState(() => _needs.contains(n) ? _needs.remove(n) : _needs.add(n)),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              OrgCard(
                padding: EdgeInsets.zero,
                child: Theme(
                  data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                  child: ExpansionTile(
                    // A new voter starts folded, or open where something is noted.
                    key: ValueKey('more-${v.id}'),
                    initiallyExpanded: (v.phone ?? '').isNotEmpty ||
                        v.remark.isNotEmpty ||
                        v.life.bornOn != null ||
                        v.life.weddingOn != null,
                    iconColor: OrgColors.brandRed,
                    collapsedIconColor: OrgColors.muted,
                    childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 16),
                    expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                    title: const Text('Phone, remark and more (optional)',
                        style: TextStyle(color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w600)),
                    subtitle: const Text('Phone, remark, birthday, wedding day',
                        style: TextStyle(color: OrgColors.muted, fontSize: 12.5)),
                    children: [
                    const SmallHeading('Phone'),
                    TextField(
                      controller: _phone,
                      keyboardType: TextInputType.phone,
                      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9+ ]')), LengthLimitingTextInputFormatter(16)],
                      decoration: orgInput('Mobile number (optional)', icon: Icons.phone_outlined).copyWith(
                        errorText: trn(_phoneProblem(_phone.text)),
                        suffixIcon: _phone.text.trim().isEmpty
                            ? null
                            : IconButton(
                                tooltip: tr('Call'),
                                onPressed: _call,
                                icon: const Icon(Icons.call_rounded, color: OrgColors.success),
                              ),
                      ),
                    ),
                    const SmallHeading('Remark'),
                    TextField(
                      controller: _remark,
                      minLines: 2,
                      maxLines: 5,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: orgInput('What should the next visitor know?', icon: Icons.notes_rounded),
                    ),
                    const SmallHeading('Birthday and wedding'),
                    DateField(
                      label: 'Date of birth',
                      icon: Icons.cake_outlined,
                      value: _bornOn,
                      start: DateTime(DateTime.now().year - (_v.age ?? 40)),
                      onChanged: (d) => setState(() => _bornOn = d),
                    ),
                    const SizedBox(height: 10),
                    DateField(
                      label: 'Wedding day',
                      icon: Icons.celebration_outlined,
                      value: _weddingOn,
                      future: true,
                      onChanged: (d) => setState(() => _weddingOn = d),
                    ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              const GeoNote('Seen only by those who look after these voters. Every change is recorded.',
                  icon: Icons.lock_outline_rounded),
              if (v.isUpdated) ...[
                const SizedBox(height: 4),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: _saving
                        ? null
                        : () {
                            setState(() {
                              _side = null;
                              _community = null;
                              _jobPick = null;
                              _otherJob = false;
                              _status = null;
                              _needs = {};
                              _statusOn = null;
                              _plan = null;
                              _bornOn = null;
                              _weddingOn = null;
                            });
                            _place.clear();
                            _phone.clear();
                            _job.clear();
                            _remark.clear();
                          },
                    icon: const Icon(Icons.restart_alt_rounded, size: 18, color: OrgColors.muted),
                    label: const Text('Clear our update', style: TextStyle(color: OrgColors.muted)),
                  ),
                ),
              ],
            ])
              _canChange ? part : IgnorePointer(child: part),
            if (GeoRepository.instance.canCheckRoll)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _saving ? null : () => ReportVoteScreen.open(context, v),
                  icon: const Icon(Icons.flag_outlined, size: 18, color: OrgColors.brandRed),
                  label: const Text('Report a suspicious vote', style: TextStyle(color: OrgColors.brandRed)),
                ),
              ),
          ],
        ),
        bottomNavigationBar: !_canChange && !_hasNext ? null : Container(
          padding: EdgeInsets.fromLTRB(16, 10, 16, 10 + MediaQuery.paddingOf(context).bottom),
          decoration: const BoxDecoration(
            color: OrgColors.fill,
            border: Border(top: BorderSide(color: OrgColors.line)),
          ),
          child: Row(
            children: [
              if (_canChange)
                Expanded(
                child: _hasNext
                    ? OutlinedButton(
                        onPressed: _saving || !_dirty ? null : _saveOnly,
                        style: orgOutlinedButton,
                        child: const FittedBox(fit: BoxFit.scaleDown, child: Text('Save', maxLines: 1)),
                      )
                    : FilledButton(
                        onPressed: _saving || !_dirty ? null : _saveOnly,
                        style: orgFilledButton,
                        child: Text(_saving ? 'Saving…' : 'Save'),
                      ),
              ),
              if (_hasNext) ...[
                if (_canChange) const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: FilledButton.icon(
                    onPressed: _saving ? null : (_dirty ? _saveAndNext : () => _moveTo(_i + 1)),
                    style: orgFilledButton,
                    icon: const Icon(Icons.arrow_forward_rounded),
                    label: Text(_saving ? 'Saving…' : (_dirty ? 'Save · next' : 'Next voter')),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// Keeps its room when hidden: the choices below must not move under a
  /// thumb that is already on its way to the next one.
  Widget _clear(bool shown, VoidCallback clear) => Visibility(
        visible: shown,
        maintainSize: true,
        maintainAnimation: true,
        maintainState: true,
        child: TextButton(
          onPressed: () => setState(clear),
          style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
          child: const Text('Clear', style: TextStyle(color: OrgColors.muted)),
        ),
      );
}

/// What the official roll says. Read only.
class _RollCard extends StatelessWidget {
  const _RollCard({required this.voter});

  final Voter voter;

  @override
  Widget build(BuildContext context) {
    final v = voter;
    Widget fact(IconData icon, String text) => Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 16, color: OrgColors.muted),
              const SizedBox(width: 8),
              Expanded(child: Text(text, style: const TextStyle(color: OrgColors.text, fontSize: 13))),
            ],
          ),
        );
    return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(v.name, style: Pal.serif(size: 28, height: 1.15)),
          const SizedBox(height: 4),
          Text(
            [if (v.nameEn != null) v.nameEn!, '${v.age ?? '–'}', tr(v.genderLabel)].join(', '),
            style: const TextStyle(color: Pal.inkSoft, fontSize: 15, fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 6),
          if (v.relationName != null) fact(Icons.family_restroom_rounded, '${tr(v.relationLabel)}: ${v.relationName}'),
          if (v.house != null) fact(Icons.home_outlined, v.house!),
          if (v.branchName != null) fact(Icons.account_tree_outlined, v.branchName!),
          if (v.epic != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(
                children: [
                  const Icon(Icons.badge_outlined, size: 16, color: OrgColors.muted),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text('${tr('Voter ID')}: ${v.epic}',
                        style: const TextStyle(color: OrgColors.text, fontSize: 13, fontWeight: FontWeight.w600)),
                  ),
                  InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: v.epic!));
                      showOrgSnack(context, 'Voter ID copied.');
                    },
                    child: const Padding(
                      padding: EdgeInsets.all(4),
                      child: Icon(Icons.copy_rounded, size: 16, color: OrgColors.muted),
                    ),
                  ),
                ],
              ),
            ),
          if (v.section == 999) fact(Icons.public_rounded, 'Overseas (Pravasi) section of the roll'),
          if (v.age == null) fact(Icons.info_outline_rounded, 'Age is not printed on the roll for this voter.'),
          const SizedBox(height: 10),
          const Text('From the official roll. It cannot be changed here.',
              style: TextStyle(color: OrgColors.muted, fontSize: 12)),
        ],
    );
  }
}

/// Updated or not, by whom and when.
class _UpdatedBanner extends StatelessWidget {
  const _UpdatedBanner({required this.voter, required this.dirty});

  final Voter voter;
  final bool dirty;

  @override
  Widget build(BuildContext context) {
    final at = voter.updatedAt;
    final (icon, color, text) = dirty
        ? (Icons.edit_rounded, OrgColors.info, 'Not saved yet')
        : at == null
            ? (Icons.radio_button_unchecked_rounded, OrgColors.muted, 'Not visited yet. Note what you learn below.')
            : (
                Icons.check_circle_rounded,
                OrgColors.success,
                voter.updatedBy == null
                    ? 'Visited ${tr(voterDay(at))} ${voterClock(at)}'
                    : 'Visited by ${voter.updatedBy} · ${tr(voterDay(at))} ${voterClock(at)}',
              );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: TextStyle(color: color, fontSize: 13, fontWeight: FontWeight.w600))),
        ],
      ),
    );
  }
}

/// The six sides as large blocks: one tap, easy to hit while standing at a
/// door.
class _SidePicker extends StatelessWidget {
  const _SidePicker({required this.value, required this.onPick});

  final VoterSide? value;
  final ValueChanged<VoterSide> onPick;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final w = (box.maxWidth - 16) / 3 - 0.01;
        return Wrap(spacing: 8, runSpacing: 8, children: [
          for (final s in VoterSide.values)
            Semantics(
              button: true,
              selected: s == value,
              child: GestureDetector(
                onTap: () {
                  HapticFeedback.selectionClick();
                  onPick(s);
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  width: w,
                  height: 58,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: s == value ? s.color : s.color.withValues(alpha: 0.09),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: s == value ? s.color : s.color.withValues(alpha: 0.35), width: 1.2),
                  ),
                  child: Text(s.label,
                      style: TextStyle(
                        color: s == value && s.color.computeLuminance() < 0.22 ? Colors.white : Pal.ink,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                      )),
                ),
              ),
            ),
        ]);
      });
}

/// The others in the house, to go from one to the next without the list.
class _FamilyStrip extends StatelessWidget {
  const _FamilyStrip({required this.voters, required this.chosen, required this.onTap});

  final List<Voter> voters;
  final String chosen;
  final ValueChanged<Voter>? onTap;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 44,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: voters.length,
          separatorBuilder: (_, __) => const SizedBox(width: 8),
          itemBuilder: (context, i) {
            final v = voters[i];
            final on = v.id == chosen;
            return Material(
              color: on ? Pal.ink : const Color(0xFFF3EFEC),
              borderRadius: BorderRadius.circular(22),
              child: InkWell(
                borderRadius: BorderRadius.circular(22),
                onTap: on || onTap == null ? null : () => onTap!(v),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Row(children: [
                    if (v.isUpdated) ...[
                      Icon(Icons.check_circle_rounded, size: 16, color: on ? Colors.white : OrgColors.success),
                      const SizedBox(width: 6),
                    ],
                    Text('${v.name}, ${v.age ?? '–'}',
                        style: TextStyle(
                            color: on ? Colors.white : Pal.ink, fontSize: 13.5, fontWeight: FontWeight.w600)),
                  ]),
                ),
              ),
            );
          },
        ),
      );
}

/// What is known so far, in four steps.
class _Noted extends StatelessWidget {
  const _Noted({required this.steps});

  final List<(String, bool)> steps;

  @override
  Widget build(BuildContext context) => Row(children: [
        for (final (i, (label, done)) in steps.indexed) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                height: 5,
                decoration: BoxDecoration(
                  color: done ? OrgColors.success : const Color(0xFFE9E3DF),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              const SizedBox(height: 5),
              Text(label,
                  maxLines: 1,
                  style: TextStyle(
                      color: done ? Pal.ink : Pal.muted,
                      fontSize: 12,
                      fontWeight: done ? FontWeight.w600 : FontWeight.w400)),
            ]),
          ),
        ],
      ]);
}
