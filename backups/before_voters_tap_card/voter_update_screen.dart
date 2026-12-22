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
  static const _jobs = [
    'Student',
    'Government job',
    'Private job',
    'Working abroad',
    'Self-employed',
    'Farmer',
    'Daily wage',
    'Homemaker',
    'Retired',
    'Unemployed',
  ];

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
  VoterLeaning? _leaning;
  VoterStatus? _status;
  Set<VoterNeed> _needs = {};
  bool _saving = false;
  bool _savedAny = false;

  Voter get _v => _list[_i];

  /// Electoral admins, area and district secretaries look on; the database refuses their changes.
  bool get _canChange => GeoRepository.instance.canUpdateVoters;

  bool get _hasNext => _i < _list.length - 1;

  VoterUpdate get _draft => VoterUpdate(
        leaning: _leaning,
        status: _status,
        needs: _needs,
        phone: _phone.text,
        employment: _job.text,
        remark: _remark.text,
        life: VoterLife(
          statusOn: _status == null || _status == VoterStatus.duplicate ? null : _statusOn,
          statusPlace: _status?.hasPlace ?? false ? _place.text : '',
          votePlan: _status?.mayCome ?? false ? _plan : null,
          bornOn: _bornOn,
          weddingOn: _weddingOn,
        ),
      );

  bool get _dirty => _draft != _v.update;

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
    _leaning = u.leaning;
    _status = u.status;
    _needs = {...u.needs};
    _phone.text = u.phone;
    _job.text = u.employment;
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
              if (_list.length > 1)
                Text('${_i + 1} of ${_list.length} in this list',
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
          padding: EdgeInsets.fromLTRB(16, 4, 16, 24 + MediaQuery.paddingOf(context).bottom),
          children: [
            _RollCard(voter: v),
            const SizedBox(height: 12),
            _UpdatedBanner(voter: v, dirty: _dirty),
            if (!_canChange)
              const GeoNote('You can look, not change. The branch or local secretary, or a voter admin, notes the visits.',
                  icon: Icons.visibility_outlined),
            for (final part in <Widget>[
              SmallHeading('Political leaning', trailing: _leaning == null ? null : _clear(() => _leaning = null)),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final l in VoterLeaning.values)
                    SoftChip(
                      label: l.label,
                      dot: l.color,
                      color: l.color,
                      selected: _leaning == l,
                      onTap: () => setState(() => _leaning = _leaning == l ? null : l),
                    ),
                ],
              ),
              const GeoNote('Mark only what the voter told you or what you saw yourself. '
                  'Never guess it from a name, religion, caste or community.',
                  icon: Icons.privacy_tip_outlined),
              const SmallHeading('Where is the voter now?'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  SoftChip(
                    label: 'Living here',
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
              const SizedBox(height: 12),
              OrgCard(
                padding: EdgeInsets.zero,
                child: Theme(
                  data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                  child: ExpansionTile(
                    // A new voter starts folded, or open where something is noted.
                    key: ValueKey('more-${v.id}'),
                    initiallyExpanded: v.update.employment.isNotEmpty || v.life.bornOn != null || v.life.weddingOn != null,
                    iconColor: OrgColors.brandRed,
                    collapsedIconColor: OrgColors.muted,
                    childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 16),
                    expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                    title: const Text('More details (optional)',
                        style: TextStyle(color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w600)),
                    subtitle: const Text('Occupation, birthday, wedding day',
                        style: TextStyle(color: OrgColors.muted, fontSize: 12.5)),
                    children: [
                    const SmallHeading('Occupation'),
                    TextField(
                      controller: _job,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: orgInput('Occupation (optional)', icon: Icons.work_outline_rounded),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final j in _jobs)
                          SoftChip(
                            label: j,
                            color: OrgColors.text,
                            selected: _job.text.trim() == j || _job.text.trim() == tr(j),
                            onTap: () => _job.text = _job.text.trim() == tr(j) ? '' : tr(j),
                          ),
                      ],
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
                              _leaning = null;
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
                    label: Text(_saving ? 'Saving…' : (_dirty ? 'Save & next' : 'Next voter')),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _clear(VoidCallback clear) => TextButton(
        onPressed: () => setState(clear),
        style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
        child: const Text('Clear', style: TextStyle(color: OrgColors.muted)),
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
    return OrgCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(v.name,
                    style: const TextStyle(fontFamily: Pal.serifFont, fontFamilyFallback: Pal.serifFallback, letterSpacing: -0.3, color: OrgColors.text, fontSize: 21, fontWeight: FontWeight.w600)),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: OrgColors.brandRed.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text('${v.age ?? '–'} · ${tr(v.genderLabel)}',
                    style: const TextStyle(color: OrgColors.brandRed, fontSize: 13, fontWeight: FontWeight.w600)),
              ),
            ],
          ),
          if (v.nameEn != null)
            Text(v.nameEn!, style: const TextStyle(color: OrgColors.info, fontSize: 14, fontWeight: FontWeight.w600)),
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
              style: TextStyle(color: OrgColors.muted, fontSize: 11.5)),
        ],
      ),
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
