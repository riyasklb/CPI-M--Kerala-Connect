import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../../organisation/data/org_repository.dart';
import '../../organisation/org_tiles.dart';
import '../../organisation/org_ui.dart';
import '../../organisation/screens/membership_screen.dart';
import '../../organisation/widgets/form_widgets.dart';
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
  void initState() {
    super.initState();
    for (final c in [_name, _phone, _age]) {
      c.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    for (final c in [_name, _phone, _age, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  String get _digits => _phone.text.replaceAll(RegExp(r'[^0-9]'), '');

  bool get _ready =>
      _name.text.trim().isNotEmpty &&
      _digits.length == 10 &&
      (int.tryParse(_age.text.trim()) ?? 0) >= 16 &&
      _branchId != null &&
      _skills.isNotEmpty &&
      _consent;

  Future<void> _pickBranch() async {
    final picked = await showBranchPicker(context, selectedId: _branchId);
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
    if (_name.text.trim().isEmpty) errors['name'] = 'Enter your name';
    if (_digits.length != 10) errors['phone'] = 'Enter a 10-digit mobile number';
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
      phone: _digits,
      age: age!,
      branchId: _branchId!,
      skills: _skills.toList(),
      availability: _availability,
      note: _note.text.trim(),
    );
    final branch = OrgRepository.instance.unit(signup.branchId);
    Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
      builder: (_) => FormSuccessScreen(
        icon: Icons.volunteer_activism_rounded,
        title: 'Thank you, ${signup.name.split(' ').first}!',
        message: 'Your offer has gone to ${branch.name}. Someone from the branch '
            'will call you on +91 ${signup.phone}.',
        tags: [...signup.skills, signup.availability],
        steps: const [
          'The branch secretary sees your offer.',
          'They call you to talk about what you would like to do.',
          'You are added to the next programme or relief work that needs you.',
        ],
      ),
    ));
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
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          const FormIntroBand(
            icon: Icons.volunteer_activism_rounded,
            title: 'Give your time to your community',
            text: 'You don’t need to be a party member to volunteer. Your offer goes '
                'to the branch you choose.',
          ),
          FormCard(
            icon: Icons.person_rounded,
            title: 'About you',
            children: [
              TextField(
                controller: _name,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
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
                      textInputAction: TextInputAction.next,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(10),
                      ],
                      decoration: orgInput('Mobile', icon: Icons.phone_outlined)
                          .copyWith(errorText: trn(_errors['phone']), prefixText: '+91 '),
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 104,
                    child: TextField(
                      controller: _age,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(3),
                      ],
                      decoration: orgInput('Age', icon: Icons.cake_outlined)
                          .copyWith(errorText: trn(_errors['age'])),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ChoiceField(
                icon: Icons.place_outlined,
                label: 'Nearest branch',
                placeholder: 'Choose your branch',
                value: branch?.name,
                detail: branch == null ? null : unitPathLabel(branch),
                error: trn(_errors['branch']),
                onTap: _pickBranch,
              ),
            ],
          ),
          FormCard(
            icon: Icons.handshake_rounded,
            title: 'How would you like to help?',
            subtitle: 'Pick all that apply',
            children: [
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 2.9,
                children: [
                  for (final (icon, label) in volunteerSkills)
                    SelectTile(
                      compact: true,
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
              if (_errors['skills'] != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8, left: 4),
                  child: Text(
                    _errors['skills']!,
                    style: const TextStyle(color: OrgColors.brandRed, fontSize: 12),
                  ),
                ),
            ],
          ),
          FormCard(
            icon: Icons.schedule_rounded,
            title: 'When are you free?',
            children: [
              PillChoice(
                options: volunteerAvailability,
                value: _availability,
                onChanged: (v) => setState(() => _availability = v),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _note,
                minLines: 2,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
                decoration: orgInput(
                  'Anything else? (optional)',
                  hint: 'Languages, a vehicle, first-aid training…',
                ).copyWith(alignLabelWithHint: true),
              ),
            ],
          ),
          ConsentTile(
            value: _consent,
            error: trn(_errors['consent']),
            text: 'I agree that the branch may call or message me about volunteering. '
                'My details are used only for this.',
            onChanged: (v) => setState(() {
              _consent = v;
              _errors.remove('consent');
            }),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: SendButton(label: 'Send to my branch', ready: _ready, onPressed: _submit),
      ),
    );
  }
}
