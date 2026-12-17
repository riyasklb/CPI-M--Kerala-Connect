import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../../backend/backend.dart';
import '../data/org_models.dart';
import '../data/org_repository.dart';
import '../data/org_session.dart';
import '../org_tiles.dart';
import '../org_ui.dart';
import 'top_toast.dart';
import 'branch_picker.dart' show showBranchPicker;
import 'form_widgets.dart';
import 'my_profile_edit.dart' show GenderField;
import '../../l10n/l10n.dart';
import '../data/org_api.dart';
import '../utils/org_format.dart' show formatDate;

// Keeping the member rolls: add and edit members, transfer them, change
// their status and their positions on committees. Every change goes to the
// server, which checks it is inside the secretary's own area.

/// Runs [action] with a small "Saving…" overlay; shows [done] when it
/// worked and the server's reason when it did not. True when it worked.
Future<bool> runMemberAction(
  BuildContext context,
  Future<void> Function() action, {
  required String done,
}) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    useRootNavigator: true,
    builder: (_) => const PopScope(
      canPop: false,
      child: Center(
        child: Card(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.5, color: OrgColors.brandRed),
                ),
                SizedBox(width: 14),
                Text('Saving…', style: TextStyle(fontWeight: FontWeight.w600)),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  try {
    await action();
    navigator.pop();
    if (context.mounted) showOrgSnack(context, done, kind: ToastKind.success);
    return true;
  } on MemberActionError catch (e) {
    navigator.pop();
    if (context.mounted) showOrgSnack(context, e.message, kind: ToastKind.error, title: 'Not saved');
    return false;
  }
}

// ------------------------------------------------------------ add / edit

/// Add a member (to [branchId], or a branch chosen in the form), or edit
/// [member]'s details. With [seatOn], the new member is also put on that
/// committee, and only branches under it can be chosen: this is how any
/// committee secretary adds a new person to their own committee.
Future<void> showMemberForm(BuildContext context, {Member? member, String? branchId, OrgUnit? seatOn}) {
  return showOrgSheet<void>(context, _MemberForm(member: member, branchId: branchId, seatOn: seatOn));
}

class _MemberForm extends StatefulWidget {
  const _MemberForm({this.member, this.branchId, this.seatOn});

  final Member? member;
  final String? branchId;
  final OrgUnit? seatOn;

  @override
  State<_MemberForm> createState() => _MemberFormState();
}

class _MemberFormState extends State<_MemberForm> {
  late final _name = TextEditingController(text: widget.member?.name ?? '');
  late final _phone = TextEditingController(text: widget.member?.localPhone ?? '');
  late final _occupation = TextEditingController(text: widget.member?.occupation ?? '');
  late final _since = TextEditingController(
    text: widget.member == null
        ? '${DateTime.now().year}'
        : (widget.member!.memberSince > 0 ? '${widget.member!.memberSince}' : ''),
  );
  late final _number = TextEditingController(text: widget.member?.membershipNumber ?? '');
  late String? _branchId = widget.branchId;
  final Map<String, String> _errors = {};

  // Date of birth, and the details only secretaries above see (kept apart,
  // with the member's consent).
  DateTime? _birth;

  /// Null until read or chosen, so a failed load never clears it.
  String? _gender;
  final _caste = TextEditingController();
  final _jobPlace = TextEditingController();
  bool? _partyJob;
  bool _consent = false;
  bool _privateLoading = false;

  @override
  void initState() {
    super.initState();
    final m = widget.member;
    if (m != null) _loadPrivate(m.id);
  }

  Future<void> _loadPrivate(String id) async {
    setState(() => _privateLoading = true);
    try {
      final v = await OrgApi.memberPrivate(id);
      if (!mounted) return;
      setState(() {
        _birth = v.birthDate;
        _gender = v.gender;
        _caste.text = v.caste;
        _partyJob = v.partyJob;
        _jobPlace.text = v.partyJobPlace;
        _consent = v.consent;
      });
    } on OrgApiError {
      // Leave the fields empty; saving still works.
    } finally {
      if (mounted) setState(() => _privateLoading = false);
    }
  }

  bool get _hasRestricted => _caste.text.trim().isNotEmpty || _partyJob != null;

  Future<void> _pickBirth() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _birth ?? DateTime(now.year - 30, 1, 1),
      firstDate: DateTime(1920),
      lastDate: now,
      initialDatePickerMode: DatePickerMode.year,
    );
    if (picked != null) setState(() => _birth = picked);
  }

  MemberPrivate get _private => MemberPrivate(
        birthDate: _birth,
        gender: _gender,
        caste: _consent ? _caste.text.trim() : '',
        partyJob: _consent ? _partyJob : null,
        partyJobPlace: _consent && _partyJob == true ? _jobPlace.text.trim() : '',
        consent: _consent && _hasRestricted,
      );

  Future<void> _savePrivate(String memberId) async {
    try {
      await OrgApi.setMemberPrivate(memberId, _private);
    } on OrgApiError catch (e) {
      throw MemberActionError(e.message);
    }
  }

  /// Someone else already in the app with the number typed in.
  PhoneMatch? _match;
  String _lookedUp = '';

  bool get _adding => widget.member == null;

  /// Looks the number up once it has 10 digits, so a secretary sees at once
  /// that the person is already in the app (and is offered to use them).
  Future<void> _checkPhone(String text) async {
    final digits = text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length != 10) {
      if (_match != null || _lookedUp.isNotEmpty) {
        setState(() {
          _match = null;
          _lookedUp = '';
        });
      }
      return;
    }
    if (digits == _lookedUp) return;
    _lookedUp = digits;
    final found = await Backend.lookupMemberByPhone(digits);
    if (!mounted || _lookedUp != digits) return;
    setState(() => _match = (found != null && found.id != widget.member?.id) ? found : null);
  }

  Future<void> _useExisting(PhoneMatch m) async {
    final navigator = Navigator.of(context);
    final seatOn = widget.seatOn;
    final bool ok;
    if (seatOn != null) {
      ok = await runMemberAction(
        context,
        () => Backend.setSeat(seatOn.id, m.id, CommitteeRole.member),
        done: '${m.name} added to ${seatOn.name}.',
      );
    } else {
      final to = OrgRepository.instance.unit(_branchId!);
      ok = await runMemberAction(
        context,
        () => Backend.transferMember(m.id, to.id),
        done: '${m.name} moved to ${to.name}.',
      );
    }
    if (ok && mounted) navigator.pop();
  }

  @override
  void dispose() {
    for (final c in [_name, _phone, _occupation, _since, _number, _caste, _jobPlace]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final errors = <String, String>{};
    final digits = _phone.text.replaceAll(RegExp(r'[^0-9]'), '');
    final since = int.tryParse(_since.text.trim());
    if (_name.text.trim().isEmpty) errors['name'] = 'Enter the member’s name';
    if (digits.length != 10) errors['phone'] = 'Enter a 10-digit mobile number';
    if (_since.text.trim().isNotEmpty && (since == null || since < 1920 || since > DateTime.now().year)) {
      errors['since'] = 'Enter a year like 2018';
    }
    if (_adding && _branchId == null) errors['branch'] = 'Choose the branch';
    if (_match != null) errors['phone'] = 'This number is already in the app';
    if (_hasRestricted && !_consent) errors['consent'] = 'Tick this, or leave caste and party job empty';
    setState(() {
      _errors
        ..clear()
        ..addAll(errors);
    });
    if (errors.isNotEmpty) return;
    final navigator = Navigator.of(context);
    final ok = await runMemberAction(
      context,
      () async {
        if (_adding) {
          final id = await Backend.addMember(
            name: _name.text.trim(),
            phone: digits,
            branchId: _branchId!,
            occupation: _occupation.text.trim(),
            memberSince: since,
            membershipNumber: _number.text.trim(),
          );
          // Added from a committee: put them on it too.
          final seatOn = widget.seatOn;
          if (id != null && seatOn != null && seatOn.id != _branchId) {
            await Backend.setSeat(seatOn.id, id, CommitteeRole.member);
          }
          if (id != null && (_birth != null || _gender != null || _hasRestricted)) await _savePrivate(id);
        } else {
          await Backend.updateMember(
            memberId: widget.member!.id,
            name: _name.text.trim(),
            phone: digits,
            occupation: _occupation.text.trim(),
            memberSince: since,
            membershipNumber: _number.text.trim(),
          );
          if (!_privateLoading) await _savePrivate(widget.member!.id);
        }
      },
      done: !_adding
          ? 'Details saved.'
          : widget.seatOn != null && widget.seatOn!.id != _branchId
              ? '${_name.text.trim()} added to ${widget.seatOn!.name}.'
              : '${_name.text.trim()} added to the rolls.',
    );
    if (ok && mounted) navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final branch = _branchId == null ? null : repo.unit(_branchId!);
    return OrgSheet(
      title: !_adding
          ? 'Edit details'
          : widget.seatOn != null && widget.seatOn!.level != OrgLevel.branch
              ? 'New member for ${widget.seatOn!.name}'
              : 'Add a member',
      subtitle: !_adding
          ? widget.member!.name
          : widget.seatOn != null && widget.seatOn!.level != OrgLevel.branch
              ? 'Someone not in the app yet. Choose their own branch too.'
              : 'Put a party member on the rolls of a branch',
      children: [
        TextField(
          controller: _name,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          decoration: orgInput('Full name', icon: Icons.person_outline_rounded)
              .copyWith(errorText: trn(_errors['name'])),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _phone,
          keyboardType: TextInputType.phone,
          textInputAction: TextInputAction.next,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)],
          onChanged: _checkPhone,
          decoration: orgInput('Mobile number', icon: Icons.phone_outlined)
              .copyWith(errorText: trn(_errors['phone']), prefixText: '+91 '),
        ),
        if (_match case final m?) ...[
          const SizedBox(height: 10),
          _ExistingMemberCard(
            match: m,
            seatOn: widget.seatOn,
            branchId: _branchId,
            editing: !_adding,
            onUse: () => _useExisting(m),
          ),
        ],
        const SizedBox(height: 12),
        TextField(
          controller: _occupation,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.next,
          decoration: orgInput('Occupation', icon: Icons.work_outline_rounded),
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 130,
              child: TextField(
                controller: _since,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4)],
                decoration: orgInput('Member since', icon: Icons.event_outlined)
                    .copyWith(errorText: trn(_errors['since'])),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _number,
                textCapitalization: TextCapitalization.characters,
                decoration: orgInput('Membership no. (optional)', icon: Icons.badge_outlined),
              ),
            ),
          ],
        ),
        if (_adding) ...[
          const SizedBox(height: 12),
          ChoiceField(
            icon: Icons.home_work_outlined,
            label: 'Branch',
            placeholder: 'Choose the branch',
            value: branch?.name,
            detail: branch == null ? null : unitPathLabel(branch),
            error: trn(_errors['branch']),
            onTap: widget.branchId != null
                ? () {}
                : () async {
                    final picked = await showBranchPicker(
                      context,
                      selectedId: _branchId,
                      withinUnitId: widget.seatOn?.id,
                    );
                    if (picked != null) {
                      setState(() {
                        _branchId = picked;
                        _errors.remove('branch');
                      });
                    }
                  },
          ),
        ],
        const SizedBox(height: 12),
        PickerField(
          icon: Icons.cake_outlined,
          label: 'Date of birth',
          value: _birth == null ? tr('Not given') : formatDate(_birth!),
          onTap: _pickBirth,
        ),
        const SizedBox(height: 14),
        GenderField(value: _gender ?? '', onChanged: (v) => setState(() => _gender = v)),
        const SizedBox(height: 14),
        _RestrictedBox(
          loading: _privateLoading,
          caste: _caste,
          partyJob: _partyJob,
          jobPlace: _jobPlace,
          consent: _consent,
          consentError: _errors['consent'],
          onPartyJob: (v) => setState(() => _partyJob = v),
          onConsent: (v) => setState(() {
            _consent = v;
            _errors.remove('consent');
          }),
          onChanged: () => setState(() {}),
        ),
        const SizedBox(height: 4),
        const FormNote(
          text: 'The member can sign in to the app with this mobile number.',
          icon: Icons.phone_iphone_rounded,
        ),
        const SizedBox(height: 16),
        SendButton(
          label: _adding ? 'Add member' : 'Save',
          icon: _adding ? Icons.person_add_alt_1_rounded : Icons.check_rounded,
          onPressed: _save,
        ),
      ],
    );
  }
}

/// Caste / community and "job through the party": seen only by the
/// secretaries above the member (and the member), recorded only with their
/// consent.
class _RestrictedBox extends StatelessWidget {
  const _RestrictedBox({
    required this.loading,
    required this.caste,
    required this.partyJob,
    required this.jobPlace,
    required this.consent,
    required this.consentError,
    required this.onPartyJob,
    required this.onConsent,
    required this.onChanged,
  });

  final bool loading;
  final TextEditingController caste;
  final bool? partyJob;
  final TextEditingController jobPlace;
  final bool consent;
  final String? consentError;
  final ValueChanged<bool?> onPartyJob;
  final ValueChanged<bool> onConsent;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF8EA),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFF1DCB4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              Icon(Icons.lock_outline_rounded, size: 17, color: OrgColors.warning),
              SizedBox(width: 6),
              Expanded(
                child: Text('Secretaries only',
                    style: TextStyle(fontWeight: FontWeight.w600, color: OrgColors.warning, fontSize: 13)),
              ),
            ],
          ),
          const SizedBox(height: 2),
          const Text(
            'Only the secretaries above this member see these. Other members never do.',
            style: TextStyle(color: OrgColors.muted, fontSize: 12),
          ),
          if (loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 14),
              child: Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2.4, color: OrgColors.brandRed),
                ),
              ),
            )
          else ...[
            const SizedBox(height: 12),
            TextField(
              controller: caste,
              onChanged: (_) => onChanged(),
              textCapitalization: TextCapitalization.words,
              decoration: orgInput('Caste / community', hint: 'Leave empty if not given', icon: Icons.groups_2_outlined),
            ),
            const SizedBox(height: 12),
            const Text('Job through the party',
                style: TextStyle(fontWeight: FontWeight.w600, color: OrgColors.text, fontSize: 13)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (label, value) in const [('Not recorded', null), ('Yes', true), ('No', false)])
                  ChoiceChip(
                    label: Text(label),
                    selected: partyJob == value,
                    onSelected: (_) => onPartyJob(value),
                    selectedColor: OrgColors.brandRed,
                    labelStyle: TextStyle(
                      color: partyJob == value ? Colors.white : OrgColors.text,
                      fontWeight: FontWeight.w600,
                    ),
                    backgroundColor: Colors.white,
                    side: const BorderSide(color: OrgColors.line),
                    showCheckmark: false,
                  ),
              ],
            ),
            if (partyJob == true) ...[
              const SizedBox(height: 10),
              TextField(
                controller: jobPlace,
                textCapitalization: TextCapitalization.sentences,
                decoration: orgInput('Where', hint: 'e.g. Co-operative bank, Edappal', icon: Icons.apartment_rounded),
              ),
            ],
            const SizedBox(height: 10),
            ConsentTile(
              value: consent,
              text: 'The member agreed to record these details',
              error: consentError,
              onChanged: onConsent,
            ),
          ],
        ],
      ),
    );
  }
}

/// Shown under the mobile number when someone already has it: who they are,
/// and the one sensible next step instead of adding them a second time.
class _ExistingMemberCard extends StatelessWidget {
  const _ExistingMemberCard({
    required this.match,
    required this.seatOn,
    required this.branchId,
    required this.editing,
    required this.onUse,
  });

  final PhoneMatch match;
  final OrgUnit? seatOn;
  final String? branchId;
  final bool editing;
  final VoidCallback onUse;

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final home = match.homeBranchId != null && repo.hasUnit(match.homeBranchId!)
        ? repo.unit(match.homeBranchId!)
        : null;
    final path = home == null ? null : unitPathLabel(home);
    final where = home == null ? tr('another branch') : (path == null ? home.name : '${home.name} · $path');
    final committee = seatOn != null && seatOn!.level != OrgLevel.branch ? seatOn : null;
    final alreadySeated = committee != null && committee.seats.any((s) => s.memberId == match.id);

    String? action;
    String note;
    if (editing) {
      note = 'Another member already has this number.';
    } else if (!match.active) {
      note = 'Their membership is not active. Open their profile to change their status.';
    } else if (!match.inMyArea) {
      note = 'Their branch is outside your area. Ask their secretary, or the committee above both, to transfer them.';
    } else if (committee != null) {
      if (alreadySeated) {
        note = 'Already on this committee.';
      } else {
        note = 'No need to add them again.';
        action = 'Add to ${committee.name}';
      }
    } else if (branchId == null) {
      note = 'Choose the branch below to move them there, or close this form.';
    } else if (match.homeBranchId == branchId) {
      note = 'Already in this branch.';
    } else {
      note = 'No need to add them again.';
      action = 'Move to ${repo.unit(branchId!).name}';
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF6E6),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFF1DCB4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.person_search_rounded, color: OrgColors.warning, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Already in the app: ${match.name}',
                  style: const TextStyle(fontWeight: FontWeight.w600, color: OrgColors.text),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(where, style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
          const SizedBox(height: 6),
          Text(note, style: const TextStyle(color: OrgColors.text, fontSize: 12.5, height: 1.35)),
          if (action != null) ...[
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: onUse,
              style: FilledButton.styleFrom(
                backgroundColor: OrgColors.brandRed,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              icon: const Icon(Icons.check_rounded, size: 18),
              label: Text(action),
            ),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- transfer

/// Moves [member] to another branch.
Future<void> transferMember(BuildContext context, Member member) async {
  final repo = OrgRepository.instance;
  final to = await showBranchPicker(context, selectedId: member.homeBranchId);
  if (to == null || to == member.homeBranchId || !context.mounted) return;
  final branch = repo.unit(to);
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: OrgColors.background,
      title: Text('Transfer ${member.name}?'),
      content: Text(
        'They move to ${branch.name} (${unitPathLabel(branch) ?? branch.place}). '
        'Their positions on other committees stay as they are.',
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          style: FilledButton.styleFrom(backgroundColor: OrgColors.brandRed),
          child: const Text('Transfer'),
        ),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  await runMemberAction(
    context,
    () => Backend.transferMember(member.id, to),
    done: '${member.name} transferred to ${branch.name}.',
  );
}

// ------------------------------------------------------------------ status

/// Marks [member] active, lapsed, deceased or removed.
Future<void> showStatusSheet(BuildContext context, Member member) {
  return showOrgSheet<void>(context, _StatusSheet(member: member));
}

class _StatusSheet extends StatefulWidget {
  const _StatusSheet({required this.member});

  final Member member;

  @override
  State<_StatusSheet> createState() => _StatusSheetState();
}

class _StatusSheetState extends State<_StatusSheet> {
  late MemberStatus _status = widget.member.status;
  late final _note = TextEditingController(text: widget.member.statusNote);

  static String _about(MemberStatus s) => switch (s) {
        MemberStatus.active => 'A member in good standing.',
        MemberStatus.lapsed => 'Did not renew. Leaves every committee; can rejoin later.',
        MemberStatus.deceased => 'Passed away. The record is kept.',
        MemberStatus.removed => 'Removed from the party by a decision. The record is kept.',
      };

  static IconData _icon(MemberStatus s) => switch (s) {
        MemberStatus.active => Icons.verified_rounded,
        MemberStatus.lapsed => Icons.history_rounded,
        MemberStatus.deceased => Icons.local_florist_rounded,
        MemberStatus.removed => Icons.block_rounded,
      };

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final navigator = Navigator.of(context);
    final ok = await runMemberAction(
      context,
      () => Backend.setMemberStatus(widget.member.id, _status, _note.text.trim()),
      done: '${widget.member.name}: ${tr(_status.label).toLowerCase()}.',
    );
    if (ok && mounted) navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    return OrgSheet(
      title: 'Membership status',
      subtitle: widget.member.name,
      children: [
        for (final s in MemberStatus.values)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: SelectTile(
              compact: true,
              icon: _icon(s),
              label: s.label,
              subtitle: _about(s),
              selected: _status == s,
              onTap: () => setState(() => _status = s),
            ),
          ),
        const SizedBox(height: 4),
        TextField(
          controller: _note,
          textCapitalization: TextCapitalization.sentences,
          decoration: orgInput('Note (optional)', hint: 'e.g. Did not renew for 2026', icon: Icons.notes_rounded),
        ),
        if (_status != MemberStatus.active && widget.member.isActive)
          const FormNote(
            icon: Icons.info_outline_rounded,
            text: 'They will be taken off every committee, including their branch.',
          ),
        const SizedBox(height: 16),
        SendButton(
          label: 'Save status',
          icon: Icons.check_rounded,
          ready: _status != widget.member.status || _note.text.trim() != widget.member.statusNote,
          onPressed: _save,
        ),
      ],
    );
  }
}

// --------------------------------------------------------------- positions

String roleLabel(CommitteeRole role, OrgUnit unit) => role.labelAt(unit.level);

/// Changes [member]'s position on [unit], or takes them off it.
Future<void> showPositionSheet(BuildContext context, OrgUnit unit, Member member) {
  return showOrgSheet<void>(context, _PositionSheet(unit: unit, member: member));
}

class _PositionSheet extends StatefulWidget {
  const _PositionSheet({required this.unit, required this.member});

  final OrgUnit unit;
  final Member member;

  @override
  State<_PositionSheet> createState() => _PositionSheetState();
}

class _PositionSheetState extends State<_PositionSheet> {
  late CommitteeRole? _role =
      widget.unit.seats.where((s) => s.memberId == widget.member.id).firstOrNull?.role;

  bool get _isHomeBranch => widget.member.homeBranchId == widget.unit.id;

  Future<void> _save() async {
    final navigator = Navigator.of(context);
    final ok = await runMemberAction(
      context,
      () => Backend.setSeat(widget.unit.id, widget.member.id, _role!),
      done: '${widget.member.name} is now ${roleLabel(_role!, widget.unit).toLowerCase()}.',
    );
    if (ok && mounted) navigator.pop();
  }

  Future<void> _remove() async {
    final navigator = Navigator.of(context);
    final ok = await runMemberAction(
      context,
      () => Backend.removeSeat(widget.unit.id, widget.member.id),
      done: '${widget.member.name} taken off ${widget.unit.name}.',
    );
    if (ok && mounted) navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final current = widget.unit.seats.where((s) => s.memberId == widget.member.id).firstOrNull?.role;
    return OrgSheet(
      title: 'Position on ${widget.unit.name}',
      subtitle: widget.member.name,
      children: [
        for (final r in CommitteeRole.values)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: SelectTile(
              compact: true,
              icon: switch (r) {
                CommitteeRole.secretary => Icons.star_rounded,
                CommitteeRole.secretariat => Icons.groups_2_rounded,
                CommitteeRole.member => Icons.person_rounded,
              },
              label: roleLabel(r, widget.unit),
              subtitle: r == CommitteeRole.secretary
                  ? 'The current secretary stays on as a member'
                  : null,
              selected: _role == r,
              onTap: () => setState(() => _role = r),
            ),
          ),
        const SizedBox(height: 8),
        SendButton(
          label: 'Save position',
          icon: Icons.check_rounded,
          ready: _role != null && _role != current,
          onPressed: () {
            if (_role != null && _role != current) _save();
          },
        ),
        if (current != null && !_isHomeBranch) ...[
          const SizedBox(height: 10),
          Center(
            child: TextButton.icon(
              onPressed: _remove,
              style: TextButton.styleFrom(foregroundColor: OrgColors.brandRed),
              icon: const Icon(Icons.person_remove_outlined, size: 18),
              label: Text('Take off ${widget.unit.name}'),
            ),
          ),
        ],
      ],
    );
  }
}

/// Puts a member from the area onto [unit] (a committee above branch level).
Future<void> showAddToCommitteeSheet(BuildContext context, OrgUnit unit) {
  return showOrgSheet<void>(context, _AddToCommitteeSheet(unit: unit));
}

class _AddToCommitteeSheet extends StatefulWidget {
  const _AddToCommitteeSheet({required this.unit});

  final OrgUnit unit;

  @override
  State<_AddToCommitteeSheet> createState() => _AddToCommitteeSheetState();
}

class _AddToCommitteeSheetState extends State<_AddToCommitteeSheet> {
  String _query = '';
  Member? _picked;
  CommitteeRole _role = CommitteeRole.member;

  Future<void> _save() async {
    final navigator = Navigator.of(context);
    final ok = await runMemberAction(
      context,
      () => Backend.setSeat(widget.unit.id, _picked!.id, _role),
      done: '${_picked!.name} added to ${widget.unit.name}.',
    );
    if (ok && mounted) navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final seated = {for (final s in widget.unit.seats) s.memberId};
    final q = _query.trim().toLowerCase();
    // The State office can also seat people who are in no branch yet.
    final unattached = repo.isStateOffice(OrgSession.instance.memberId)
        ? repo.unattachedMembers()
        : const <Member>[];
    final candidates = [...repo.membersHomedWithin(widget.unit.id, activeOnly: true), ...unattached]
        .where((m) => !seated.contains(m.id))
        .where((m) => q.isEmpty || m.name.toLowerCase().contains(q) || m.phone.contains(q))
        .take(40)
        .toList();
    return OrgSheet(
      title: 'Add to ${widget.unit.name}',
      subtitle: 'Members whose branch is in this area',
      children: [
        if (_picked == null) ...[
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const CircleAvatar(
              radius: 20,
              backgroundColor: Color(0x14B80A0A),
              child: Icon(Icons.person_add_alt_1_rounded, color: OrgColors.brandRed, size: 20),
            ),
            title: const Text('New person', style: TextStyle(fontWeight: FontWeight.w600)),
            subtitle: const Text('Not in the app yet: add them and put them on this committee'),
            trailing: const Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
            onTap: () {
              final host = Navigator.of(context);
              host.pop();
              showMemberForm(host.context, seatOn: widget.unit);
            },
          ),
          const Divider(height: 18, color: OrgColors.line),
          TextField(
            onChanged: (v) => setState(() => _query = v),
            autocorrect: false,
            enableSuggestions: false,
            decoration: orgInput('Search by name or number', icon: Icons.search_rounded),
          ),
          const SizedBox(height: 10),
          if (candidates.isEmpty)
            const EmptyHint(icon: Icons.person_search_rounded, message: 'No one matches your search.')
          else
            for (final m in candidates)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: InitialsAvatar(member: m, size: 40),
                title: Text(m.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(
                  m.homeBranchId == null ? tr('Not in a branch yet') : repo.unit(m.homeBranchId!).name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const Icon(Icons.add_circle_outline_rounded, color: OrgColors.brandRed),
                onTap: () => setState(() => _picked = m),
              ),
        ] else ...[
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: InitialsAvatar(member: _picked!, size: 44),
            title: Text(_picked!.name, style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text(_picked!.displayPhone),
            trailing: TextButton(
              onPressed: () => setState(() => _picked = null),
              child: const Text('Change'),
            ),
          ),
          const SizedBox(height: 8),
          for (final r in [CommitteeRole.member, CommitteeRole.secretariat, CommitteeRole.secretary])
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: SelectTile(
                compact: true,
                icon: switch (r) {
                  CommitteeRole.secretary => Icons.star_rounded,
                  CommitteeRole.secretariat => Icons.groups_2_rounded,
                  CommitteeRole.member => Icons.person_rounded,
                },
                label: roleLabel(r, widget.unit),
                selected: _role == r,
                onTap: () => setState(() => _role = r),
              ),
            ),
          const SizedBox(height: 8),
          SendButton(label: 'Add to committee', icon: Icons.group_add_rounded, onPressed: _save),
        ],
      ],
    );
  }
}
