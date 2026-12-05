import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../../organisation/data/org_models.dart';
import '../../organisation/data/org_repository.dart';
import '../../organisation/org_tiles.dart';
import '../../organisation/org_ui.dart';
import '../../organisation/screens/membership_screen.dart';
import '../../l10n/l10n.dart';

const List<(IconData, String)> volunteerSkills = [
  (Icons.home_work_rounded, 'House visits'),
  (Icons.campaign_rounded, 'Campaigns'),
  (Icons.healing_rounded, 'Relief work'),
  (Icons.bloodtype_rounded, 'Blood donation'),
  (Icons.phone_android_rounded, 'Social media'),
  (Icons.computer_rounded, 'Office & data'),
  (Icons.theater_comedy_rounded, 'Cultural events'),
  (Icons.menu_book_rounded, 'Study classes'),
];

const List<String> volunteerAvailability = [
  'Weekends',
  'Weekday evenings',
  'During emergencies',
  'Flexible',
];

/// Public volunteer sign-up. The offer goes to the chosen branch.
class VolunteerScreen extends StatefulWidget {
  const VolunteerScreen({super.key});

  @override
  State<VolunteerScreen> createState() => _VolunteerScreenState();
}

class _VolunteerScreenState extends State<VolunteerScreen> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _age = TextEditingController();
  final _note = TextEditingController();
  final Set<String> _skills = {};
  String _availability = volunteerAvailability.first;
  String? _branchId;
  bool _consent = false;
  final Map<String, String> _errors = {};

  @override
  void dispose() {
    for (final c in [_name, _phone, _age, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickBranch() async {
    final picked = await showBranchPicker(context);
    if (picked != null) {
      setState(() {
        _branchId = picked;
        _errors.remove('branch');
      });
    }
  }

  void _submit() {
    final errors = <String, String>{};
    final age = int.tryParse(_age.text.trim());
    final digits = _phone.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (_name.text.trim().isEmpty) errors['name'] = 'Enter your name';
    if (digits.length != 10) errors['phone'] = 'Enter a 10-digit mobile number';
    if (age == null) {
      errors['age'] = 'Enter your age';
    } else if (age < 16) {
      errors['age'] = 'Volunteers must be 16 or older';
    }
    if (_branchId == null) errors['branch'] = 'Choose the branch near you';
    if (_skills.isEmpty) errors['skills'] = 'Pick at least one way to help';
    if (!_consent) errors['consent'] = 'Please confirm to continue';
    setState(() {
      _errors
        ..clear()
        ..addAll(errors);
    });
    if (errors.isNotEmpty) {
      showOrgSnack(context, 'Please complete the highlighted fields.');
      return;
    }
    final signup = OrgRepository.instance.submitVolunteer(
      name: _name.text.trim(),
      phone: digits,
      age: age!,
      branchId: _branchId!,
      skills: _skills.toList(),
      availability: _availability,
      note: _note.text.trim(),
    );
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(builder: (_) => _ThanksScreen(signup: signup)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final branch = _branchId == null ? null : repo.unit(_branchId!);
    return Scaffold(
      backgroundColor: OrgColors.background,
      appBar: AppBar(
        backgroundColor: OrgColors.background,
        surfaceTintColor: Colors.transparent,
        title: const Text('Volunteer', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 4, 16, 24 + MediaQuery.paddingOf(context).bottom),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: OrgColors.header,
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Row(
              children: [
                Icon(Icons.volunteer_activism_rounded, color: Colors.white, size: 34),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Give your time to your community. You don’t need to be a '
                    'party member to volunteer.',
                    style: TextStyle(color: Colors.white, fontSize: 13.5, height: 1.4),
                  ),
                ),
              ],
            ),
          ),
          const _Heading('About you'),
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            decoration: orgInput('Full name', icon: Icons.person_outline_rounded)
                .copyWith(errorText: trn(_errors['name'])),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextField(
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(10),
                  ],
                  decoration: orgInput('Mobile', icon: Icons.phone_outlined)
                      .copyWith(errorText: trn(_errors['phone'])),
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                width: 96,
                child: TextField(
                  controller: _age,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(3),
                  ],
                  decoration: orgInput('Age').copyWith(errorText: trn(_errors['age'])),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          PickerField(
            label: 'Nearest branch',
            value: branch?.name ?? 'Choose your branch',
            icon: Icons.place_outlined,
            onTap: _pickBranch,
          ),
          if (branch != null)
            Padding(
              padding: const EdgeInsets.only(left: 4, top: 4),
              child: Text(
                unitPathLabel(branch) ?? '',
                style: const TextStyle(color: OrgColors.muted, fontSize: 12),
              ),
            ),
          if (_errors['branch'] != null) _ErrorText(_errors['branch']!),
          const _Heading('How would you like to help?'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (icon, label) in volunteerSkills)
                _SkillChip(
                  icon: icon,
                  label: label,
                  selected: _skills.contains(label),
                  onTap: () => setState(() {
                    _skills.contains(label) ? _skills.remove(label) : _skills.add(label);
                    _errors.remove('skills');
                  }),
                ),
            ],
          ),
          if (_errors['skills'] != null) _ErrorText(_errors['skills']!),
          const _Heading('When are you free?'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final a in volunteerAvailability)
                ChoiceChip(
                  label: Text(a),
                  selected: _availability == a,
                  onSelected: (_) => setState(() => _availability = a),
                  selectedColor: OrgColors.brandRed,
                  backgroundColor: Colors.white,
                  side: BorderSide(
                    color: _availability == a ? OrgColors.brandRed : OrgColors.line,
                  ),
                  showCheckmark: false,
                  labelStyle: TextStyle(
                    color: _availability == a ? Colors.white : OrgColors.text,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _note,
            maxLines: 3,
            decoration: orgInput('Anything else? (optional)',
                hint: 'Languages, a vehicle, first-aid training…'),
          ),
          const SizedBox(height: 10),
          InkWell(
            onTap: () => setState(() {
              _consent = !_consent;
              _errors.remove('consent');
            }),
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Checkbox(
                    value: _consent,
                    activeColor: OrgColors.brandRed,
                    onChanged: (v) => setState(() {
                      _consent = v ?? false;
                      _errors.remove('consent');
                    }),
                  ),
                  const Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(top: 12),
                      child: Text(
                        'I agree that the branch may call or message me about '
                        'volunteering. My details are used only for this.',
                        style: TextStyle(fontSize: 13, height: 1.35),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_errors['consent'] != null) _ErrorText(_errors['consent']!),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: _submit,
            style: orgFilledButton,
            icon: const Icon(Icons.send_rounded),
            label: const Text('Send to my branch'),
          ),
        ],
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 20, 2, 10),
        child: Text(
          text,
          style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
        ),
      );
}

class _ErrorText extends StatelessWidget {
  const _ErrorText(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(left: 12, top: 6),
        child: Text(text, style: const TextStyle(color: Color(0xFFB3261E), fontSize: 12)),
      );
}

class _SkillChip extends StatelessWidget {
  const _SkillChip({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? OrgColors.brandRed.withValues(alpha: 0.1) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? OrgColors.brandRed : OrgColors.line,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(selected ? Icons.check_circle_rounded : icon,
                size: 18, color: selected ? OrgColors.brandRed : OrgColors.muted),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 13,
                color: selected ? OrgColors.brandRed : OrgColors.text,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ThanksScreen extends StatelessWidget {
  const _ThanksScreen({required this.signup});

  final VolunteerSignup signup;

  @override
  Widget build(BuildContext context) {
    final branch = OrgRepository.instance.unit(signup.branchId);
    return Scaffold(
      backgroundColor: OrgColors.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
          child: Column(
            children: [
              const Spacer(),
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0.4, end: 1),
                duration: const Duration(milliseconds: 600),
                curve: Curves.elasticOut,
                builder: (context, v, child) => Transform.scale(scale: v, child: child),
                child: Container(
                  width: 96,
                  height: 96,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: OrgColors.header,
                    boxShadow: [
                      BoxShadow(
                        color: OrgColors.brandRed.withValues(alpha: 0.35),
                        blurRadius: 24,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                  child: const Icon(Icons.volunteer_activism_rounded,
                      color: Colors.white, size: 46),
                ),
              ),
              const SizedBox(height: 22),
              Text(
                'Thank you, ${signup.name.split(' ').first}!',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              Text(
                'Your offer has gone to ${branch.name}. Someone from the branch '
                'will call you on ${signup.phone}.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: OrgColors.muted, fontSize: 14, height: 1.45),
              ),
              const SizedBox(height: 18),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final s in signup.skills)
                    TextPill(text: s, color: OrgColors.brandRed),
                  TextPill(text: signup.availability, color: OrgColors.info),
                ],
              ),
              const Spacer(),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                style: orgFilledButton,
                child: const Text('OK'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
