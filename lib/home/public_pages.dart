import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../organisation/data/org_repository.dart';
import '../organisation/org_tiles.dart';
import '../organisation/org_ui.dart';
import '../organisation/screens/membership_screen.dart';
import '../organisation/widgets/form_widgets.dart';
import '../l10n/l10n.dart';

/// Kinds of local problem people report most, so the branch knows at a
/// glance who to send.
const List<(IconData, String)> issueCategories = [
  (Icons.add_road_rounded, 'Roads'),
  (Icons.water_drop_rounded, 'Water'),
  (Icons.bolt_rounded, 'Electricity'),
  (Icons.storefront_rounded, 'Ration'),
  (Icons.elderly_rounded, 'Pension'),
  (Icons.local_hospital_rounded, 'Health'),
  (Icons.delete_outline_rounded, 'Waste'),
  (Icons.more_horiz_rounded, 'Other'),
];

/// "Report an issue" for anyone: goes to the chosen branch, where the
/// secretaries above it see it under Membership -> Issues from the public.
class PublicIssueScreen extends StatefulWidget {
  const PublicIssueScreen({super.key});

  @override
  State<PublicIssueScreen> createState() => _PublicIssueScreenState();
}

class _PublicIssueScreenState extends State<PublicIssueScreen> {
  final _issue = TextEditingController();
  final _place = TextEditingController();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  String? _category;
  String? _branchId;
  bool _consent = false;
  final Map<String, String> _errors = {};

  @override
  void initState() {
    super.initState();
    for (final c in [_issue, _name, _phone]) {
      c.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    for (final c in [_issue, _place, _name, _phone]) {
      c.dispose();
    }
    super.dispose();
  }

  String get _digits => _phone.text.replaceAll(RegExp(r'[^0-9]'), '');

  bool get _ready =>
      _category != null &&
      _issue.text.trim().length >= 10 &&
      _branchId != null &&
      _name.text.trim().isNotEmpty &&
      _digits.length == 10 &&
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

  void _send() {
    final errors = <String, String>{};
    final issue = _issue.text.trim();
    if (_category == null) errors['category'] = 'Pick what the issue is about';
    if (issue.length < 10) errors['issue'] = 'Describe the issue in a sentence or two';
    if (_branchId == null) errors['branch'] = 'Choose the branch for your area';
    if (_name.text.trim().isEmpty) errors['name'] = 'Enter your name';
    if (_digits.length != 10) errors['phone'] = 'Enter a 10-digit mobile number';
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
    final repo = OrgRepository.instance;
    final branch = repo.unit(_branchId!);
    final place = _place.text.trim();
    repo.submitIssue(
      name: _name.text.trim(),
      phone: _digits,
      branchId: branch.id,
      description: [
        '[$_category]',
        issue,
        if (place.isNotEmpty) '(Place: $place)',
      ].join(' '),
    );
    Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
      builder: (_) => FormSuccessScreen(
        icon: Icons.mark_email_read_rounded,
        title: 'Issue sent',
        message: 'Your report has gone to ${branch.name}. A party worker will call you on +91 $_digits.',
        tags: [_category!, branch.place],
        steps: const [
          'The branch secretary reads your report.',
          'A party worker calls you to understand the problem.',
          'The branch takes it up with the panchayat, municipality or the office concerned.',
        ],
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final branchId = _branchId;
    final branch = branchId == null ? null : OrgRepository.instance.unit(branchId);
    return Scaffold(
      backgroundColor: OrgColors.background,
      appBar: AppBar(
        backgroundColor: OrgColors.background,
        surfaceTintColor: Colors.transparent,
        title: const Text('Report an issue', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          const FormIntroBand(
            icon: Icons.campaign_rounded,
            title: 'Tell us what needs fixing',
            text: 'Roads, water, ration, pensions or anything else in your area. '
                'Your local branch will follow up.',
          ),
          FormCard(
            icon: Icons.category_rounded,
            title: 'What is it about?',
            subtitle: 'Pick the closest one',
            children: [
              GridView.count(
                crossAxisCount: 4,
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 0.7,
                children: [
                  for (final (icon, label) in issueCategories)
                    SelectTile(
                      icon: icon,
                      label: label,
                      selected: _category == label,
                      onTap: () => setState(() {
                        _category = label;
                        _errors.remove('category');
                      }),
                    ),
                ],
              ),
              if (_errors['category'] != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8, left: 4),
                  child: Text(
                    _errors['category']!,
                    style: const TextStyle(color: OrgColors.brandRed, fontSize: 12),
                  ),
                ),
            ],
          ),
          FormCard(
            icon: Icons.edit_note_rounded,
            title: 'Describe the problem',
            subtitle: 'What is wrong, since when, and who it affects',
            children: [
              TextField(
                controller: _issue,
                minLines: 4,
                maxLines: 8,
                maxLength: 600,
                textCapitalization: TextCapitalization.sentences,
                decoration: orgInput(
                  'What is the issue?',
                  hint: 'e.g. No piped water in ward 7 for two weeks',
                ).copyWith(errorText: trn(_errors['issue']), alignLabelWithHint: true),
              ),
              const SizedBox(height: 4),
              TextField(
                controller: _place,
                textCapitalization: TextCapitalization.sentences,
                decoration: orgInput(
                  'Where exactly? (optional)',
                  hint: 'Landmark, ward or house name',
                  icon: Icons.place_outlined,
                ),
              ),
            ],
          ),
          FormCard(
            icon: Icons.home_work_rounded,
            title: 'Your area',
            subtitle: 'The report goes to this branch',
            children: [
              ChoiceField(
                icon: Icons.home_work_outlined,
                label: 'Branch',
                placeholder: 'Choose the branch near you',
                value: branch?.name,
                detail: branch == null ? null : unitPathLabel(branch),
                error: trn(_errors['branch']),
                onTap: _pickBranch,
              ),
            ],
          ),
          FormCard(
            icon: Icons.person_rounded,
            title: 'Your contact',
            subtitle: 'So a party worker can call you back',
            children: [
              TextField(
                controller: _name,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                decoration: orgInput('Your name', icon: Icons.person_outline_rounded)
                    .copyWith(errorText: trn(_errors['name'])),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(10),
                ],
                decoration: orgInput('Mobile number', icon: Icons.phone_outlined)
                    .copyWith(errorText: trn(_errors['phone']), prefixText: '+91 '),
              ),
              const SizedBox(height: 12),
              ConsentTile(
                value: _consent,
                error: trn(_errors['consent']),
                text: 'I agree that my name and number are shared with the branch, only to '
                    'follow up on this issue.',
                onChanged: (v) => setState(() {
                  _consent = v;
                  _errors.remove('consent');
                }),
              ),
            ],
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: SendButton(label: 'Send to branch', ready: _ready, onPressed: _send),
      ),
    );
  }
}
