import 'package:flutter/material.dart' hide Text;

import '../../home/party_style.dart';
import '../../l10n/l10n.dart';
import '../data/org_api.dart';
import '../data/org_models.dart';
import '../org_ui.dart';
import '../utils/org_format.dart';
import 'member_photo.dart';

const Map<String, String> _genders = {'male': 'Male', 'female': 'Female', 'other': 'Others'};

/// Empty when not given.
String genderLabel(String gender) => _genders[gender] == null ? '' : tr(_genders[gender]!);

/// Male, Female or Others; tap the chosen one again to clear it.
class GenderField extends StatelessWidget {
  const GenderField({super.key, required this.value, required this.onChanged});

  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Gender', style: TextStyle(color: Pal.muted, fontSize: 13, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final g in _genders.entries)
                ChoiceChip(
                  label: Text(g.value),
                  selected: value == g.key,
                  onSelected: (on) => onChanged(on ? g.key : ''),
                  showCheckmark: false,
                  selectedColor: Pal.red,
                  backgroundColor: Pal.paper,
                  shape: const StadiumBorder(),
                  side: BorderSide(color: value == g.key ? Pal.red : Pal.line),
                  labelStyle: TextStyle(color: value == g.key ? Colors.white : Pal.ink, fontWeight: FontWeight.w600),
                ),
            ],
          ),
        ],
      );
}

const List<String> bloodGroups = ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'];

/// "About me": the member's own details, with their secretaries able to see
/// them too. Phone and name are kept by the secretary.
class AboutMeCard extends StatelessWidget {
  const AboutMeCard({
    super.key,
    required this.member,
    required this.details,
    this.onEdit,
  });

  final Member member;
  final MemberDetails? details;

  /// Set when the viewer may change these details (the member themselves).
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final d = details;
    String or(String v) => v.trim().isEmpty ? '' : v.trim();
    final rows = <(IconData, String, String)>[
      (Icons.call_outlined, 'Phone', member.displayPhone),
      (Icons.mail_outline_rounded, 'Email', or(d?.email ?? '')),
      (Icons.cake_outlined, 'Date of birth', d?.birthDate == null ? '' : formatDate(d!.birthDate!)),
      (Icons.person_outline_rounded, 'Gender', genderLabel(d?.gender ?? '')),
      (Icons.bloodtype_outlined, 'Blood group', or(d?.bloodGroup ?? '')),
      (Icons.work_outline_rounded, 'Occupation', or(member.occupation)),
      (Icons.school_outlined, 'Education', or(d?.education ?? '')),
      (Icons.home_outlined, 'Address', or(d?.address ?? '')),
      if (member.memberSince > 0) (Icons.flag_outlined, 'Member since', '${member.memberSince}'),
      if (member.membershipNumber.isNotEmpty) (Icons.badge_outlined, 'Membership number', member.membershipNumber),
    ];
    return PaperCard(
      padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
      child: Column(
        children: [
          for (final (i, (icon, label, value)) in rows.indexed) ...[
            if (i > 0) const Divider(height: 1, color: Pal.line, indent: 46),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 11),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: Pal.red.withValues(alpha: 0.09)),
                    child: Icon(icon, size: 17, color: Pal.red),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(label, style: const TextStyle(color: Pal.muted, fontSize: 11.5, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 1),
                        value.isEmpty
                            ? (onEdit == null
                                ? const Text('Not given', style: TextStyle(color: Pal.muted, fontSize: 14.5))
                                : InkWell(
                                    onTap: onEdit,
                                    child: const Text('Add',
                                        style: TextStyle(color: Pal.red, fontSize: 14.5, fontWeight: FontWeight.w600)),
                                  ))
                            : Text(value, style: const TextStyle(color: Pal.ink, fontSize: 14.5, height: 1.35)),
                      ],
                    ),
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

/// The member edits their own details. Name and phone number are shown but
/// changed only by the secretary (the phone number is the login).
class EditMyProfileScreen extends StatefulWidget {
  const EditMyProfileScreen({super.key, required this.member, required this.details});

  final Member member;
  final MemberDetails? details;

  @override
  State<EditMyProfileScreen> createState() => _EditMyProfileScreenState();
}

class _EditMyProfileScreenState extends State<EditMyProfileScreen> {
  late final _occupation = TextEditingController(text: widget.member.occupation);
  late final _email = TextEditingController(text: widget.details?.email ?? '');
  late final _education = TextEditingController(text: widget.details?.education ?? '');
  late final _address = TextEditingController(text: widget.details?.address ?? '');
  late DateTime? _birth = widget.details?.birthDate;
  late String _blood = widget.details?.bloodGroup ?? '';
  late String _gender = widget.details?.gender ?? '';
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _occupation.dispose();
    _email.dispose();
    _education.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _pickBirth() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _birth ?? DateTime(now.year - 35, 1, 1),
      firstDate: DateTime(1910),
      lastDate: DateTime(now.year - 15, now.month, now.day),
      initialEntryMode: DatePickerEntryMode.calendar,
    );
    if (d != null) setState(() => _birth = d);
  }

  Future<void> _save() async {
    final email = _email.text.trim();
    if (email.isNotEmpty && !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      setState(() => _error = tr('Check the email address.'));
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await OrgApi.updateMyProfile(
        occupation: _occupation.text.trim(),
        birthDate: _birth,
        email: email,
        address: _address.text.trim(),
        bloodGroup: _blood,
        education: _education.text.trim(),
        gender: _gender,
      );
      if (!mounted) return;
      Navigator.pop(context, true);
      showOrgSnack(context, tr('Profile saved.'));
    } on OrgApiError catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.member;
    return Scaffold(
      backgroundColor: Pal.page,
      appBar: AppBar(title: const Text('Edit profile')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(18, 8, 18, 32 + MediaQuery.paddingOf(context).bottom),
        children: [
          Center(
            child: GestureDetector(
              onTap: () => showPhotoOptions(context, m),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  InitialsAvatar(member: m, size: 96),
                  Positioned(
                    right: -2,
                    bottom: -2,
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Pal.red,
                        border: Border.all(color: Colors.white, width: 2.5),
                      ),
                      child: const Icon(Icons.photo_camera_rounded, size: 17, color: Colors.white),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Center(
            child: TextButton(
              onPressed: () => showPhotoOptions(context, m),
              child: Text(m.photoPath == null ? 'Add a photo' : 'Change photo',
                  style: const TextStyle(color: Pal.red, fontWeight: FontWeight.w600)),
            ),
          ),
          const SizedBox(height: 8),
          // Kept by the secretary.
          PaperCard(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Locked(icon: Icons.person_outline_rounded, label: 'Name', value: m.name),
                const Divider(height: 18, color: Pal.line),
                _Locked(icon: Icons.call_outlined, label: 'Phone (your login)', value: m.displayPhone),
                const SizedBox(height: 10),
                const Text('To change your name or phone number, ask your branch secretary.',
                    style: TextStyle(color: Pal.muted, fontSize: 12, height: 1.35)),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const StarTitle('About me'),
          const SizedBox(height: 12),
          TextField(
            controller: _occupation,
            textCapitalization: TextCapitalization.sentences,
            decoration: orgInput('Occupation', icon: Icons.work_outline_rounded),
          ),
          const SizedBox(height: 12),
          PickerField(
            icon: Icons.cake_outlined,
            label: 'Date of birth',
            value: _birth == null ? tr('Choose') : formatDate(_birth!),
            onTap: _pickBirth,
          ),
          const SizedBox(height: 14),
          GenderField(value: _gender, onChanged: (v) => setState(() => _gender = v)),
          const SizedBox(height: 14),
          const Text('Blood group', style: TextStyle(color: Pal.muted, fontSize: 13, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final g in bloodGroups)
                ChoiceChip(
                  label: Text(g),
                  selected: _blood == g,
                  onSelected: (on) => setState(() => _blood = on ? g : ''),
                  showCheckmark: false,
                  selectedColor: Pal.red,
                  backgroundColor: Pal.paper,
                  shape: const StadiumBorder(),
                  side: BorderSide(color: _blood == g ? Pal.red : Pal.line),
                  labelStyle: TextStyle(color: _blood == g ? Colors.white : Pal.ink, fontWeight: FontWeight.w600),
                ),
            ],
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _education,
            textCapitalization: TextCapitalization.sentences,
            decoration: orgInput('Education', hint: 'e.g. B.Com, ITI, SSLC', icon: Icons.school_outlined),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            decoration: orgInput('Email', icon: Icons.mail_outline_rounded),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _address,
            maxLines: 3,
            minLines: 2,
            textCapitalization: TextCapitalization.sentences,
            decoration: orgInput('Address', hint: 'House name, place, PIN', icon: Icons.home_outlined),
          ),
          const SizedBox(height: 10),
          const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.lock_outline_rounded, size: 15, color: Pal.muted),
              SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Only you and your secretaries see your email, address, gender, blood group and education.',
                  style: TextStyle(color: Pal.muted, fontSize: 12, height: 1.35),
                ),
              ),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: Pal.red, fontSize: 13)),
          ],
          const SizedBox(height: 18),
          FilledButton(
            onPressed: _saving ? null : _save,
            style: orgFilledButton,
            child: Text(_saving ? 'Saving…' : 'Save'),
          ),
        ],
      ),
    );
  }
}

class _Locked extends StatelessWidget {
  const _Locked({required this.icon, required this.label, required this.value});

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 19, color: Pal.muted),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: const TextStyle(color: Pal.muted, fontSize: 11.5, fontWeight: FontWeight.w600)),
              Text(value, style: const TextStyle(color: Pal.ink, fontSize: 15, fontWeight: FontWeight.w600)),
            ],
          ),
        ),
        const Icon(Icons.lock_outline_rounded, size: 16, color: Pal.muted),
      ],
    );
  }
}
