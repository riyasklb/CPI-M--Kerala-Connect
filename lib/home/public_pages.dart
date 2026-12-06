import 'package:flutter/material.dart' hide Text;

import '../organisation/data/org_repository.dart';
import '../organisation/org_tiles.dart';
import '../organisation/org_ui.dart';
import '../organisation/screens/membership_screen.dart';
import '../l10n/l10n.dart';

/// "Report an issue" for anyone: goes to the chosen branch, where the
/// secretaries above it see it under Membership -> Issues from the public.
class PublicIssueScreen extends StatefulWidget {
  const PublicIssueScreen({super.key});

  @override
  State<PublicIssueScreen> createState() => _PublicIssueScreenState();
}

class _PublicIssueScreenState extends State<PublicIssueScreen> {
  final _issue = TextEditingController();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  String? _branchId;
  final Map<String, String> _errors = {};

  @override
  void dispose() {
    for (final c in [_issue, _name, _phone]) {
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

  void _send() {
    final errors = <String, String>{};
    final issue = _issue.text.trim();
    if (issue.length < 10) errors['issue'] = 'Describe the issue in a sentence or two';
    if (_name.text.trim().isEmpty) errors['name'] = 'Enter your name';
    if (_phone.text.replaceAll(RegExp(r'[^0-9]'), '').length < 10) {
      errors['phone'] = 'Enter a 10-digit mobile number';
    }
    if (_branchId == null) errors['branch'] = 'Choose the branch for your area';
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
    repo.submitIssue(
      name: _name.text.trim(),
      phone: _phone.text.trim(),
      branchId: branch.id,
      description: issue,
    );
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text('Sent to ${branch.name}. They will contact you.'),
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
          const Text(
            'Tell the local branch about a problem in your area: roads, water, '
            'ration, pensions or anything else. A party worker will follow up.',
            style: TextStyle(color: OrgColors.muted, fontSize: 13.5, height: 1.4),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _issue,
            minLines: 4,
            maxLines: 8,
            textCapitalization: TextCapitalization.sentences,
            decoration: orgInput('What is the issue?', hint: 'Describe it and where it is')
                .copyWith(errorText: trn(_errors['issue'])),
          ),
          const SizedBox(height: 12),
          InkWell(
            onTap: _pickBranch,
            borderRadius: BorderRadius.circular(14),
            child: InputDecorator(
              decoration: orgInput('Your area (branch)', icon: Icons.home_work_outlined)
                  .copyWith(
                errorText: trn(_errors['branch']),
                suffixIcon: const Icon(Icons.arrow_drop_down_rounded),
              ),
              child: Text(
                branch == null
                    ? 'Choose the branch near you'
                    : '${branch.name} · ${unitPathLabel(branch) ?? branch.place}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14.5,
                  color: branch == null ? OrgColors.muted : OrgColors.text,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            decoration: orgInput('Your name', icon: Icons.person_outline_rounded)
                .copyWith(errorText: trn(_errors['name'])),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            decoration: orgInput('Mobile number', icon: Icons.phone_outlined)
                .copyWith(errorText: trn(_errors['phone'])),
          ),
          const SizedBox(height: 10),
          const Text(
            'Your name and number are shared only with the branch, to follow up '
            'on this issue.',
            style: TextStyle(color: OrgColors.muted, fontSize: 12),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: FilledButton.icon(
          onPressed: _send,
          style: orgFilledButton,
          icon: const Icon(Icons.send_rounded),
          label: const Text('Send to branch'),
        ),
      ),
    );
  }
}
