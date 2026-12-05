import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../organisation/data/org_models.dart';
import '../organisation/data/org_repository.dart';
import '../organisation/data/org_session.dart';
import '../organisation/org_ui.dart';
import '../organisation/screens/membership_screen.dart';

/// Member sign-in. Real login will send a one-time code to the member's
/// registered mobile number; until that is connected, demo accounts are
/// offered below the form. Pops with true once signed in.
class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key});

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _phone = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  void _sendCode() {
    final digits = _phone.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length != 10) {
      setState(() => _error = 'Enter your 10-digit mobile number');
      return;
    }
    setState(() => _error = null);
    showOrgSheet<void>(
      context,
      OrgSheet(
        title: 'Codes are not sent yet',
        children: [
          const Text(
            'In the live app a 6-digit code is sent by SMS to registered party '
            'members. For now, sign in with one of the demo accounts.',
            style: TextStyle(color: OrgColors.text, fontSize: 14, height: 1.45),
          ),
          const SizedBox(height: 18),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            style: orgFilledButton,
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  void _signedIn(String name) {
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop(true);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text('Signed in as $name.'),
      ));
  }

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final member = OrgSession.demoMember();
    return Scaffold(
      backgroundColor: OrgColors.background,
      appBar: AppBar(
        backgroundColor: OrgColors.background,
        surfaceTintColor: Colors.transparent,
        title: const Text('Sign in', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(20, 4, 20, 24 + MediaQuery.paddingOf(context).bottom),
        children: [
          const Text(
            'For party members',
            style: TextStyle(color: OrgColors.text, fontSize: 22, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          const Text(
            'Use the mobile number registered with your branch. We will send a '
            'one-time code.',
            style: TextStyle(color: OrgColors.muted, fontSize: 13.5, height: 1.4),
          ),
          const SizedBox(height: 18),
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            maxLength: 10,
            decoration: orgInput('Mobile number', icon: Icons.phone_outlined).copyWith(
              prefixText: '+91 ',
              errorText: _error,
              counterText: '',
            ),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _sendCode,
            style: orgFilledButton,
            child: const Text('Send code'),
          ),
          const SizedBox(height: 10),
          TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const MembershipScreen()),
            ),
            style: TextButton.styleFrom(foregroundColor: OrgColors.brandRed),
            child: const Text('Not a member yet? Apply for membership'),
          ),
          const SizedBox(height: 18),
          const Row(
            children: [
              Expanded(child: Divider(color: OrgColors.line)),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 10),
                child: Text(
                  'DEMO ACCOUNTS',
                  style: TextStyle(
                    color: OrgColors.muted,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
              Expanded(child: Divider(color: OrgColors.line)),
            ],
          ),
          const SizedBox(height: 12),
          for (final id in OrgSession.demoUnitIds)
            Builder(builder: (context) {
              final unit = repo.unit(id);
              final secretary = repo.secretaryOf(id)!;
              return _AccountTile(
                member: secretary,
                subtitle: '${CommitteeRole.secretary.labelAt(unit.level)}, ${unit.name}',
                onTap: () {
                  OrgSession.instance.signInAs(id);
                  _signedIn(secretary.name);
                },
              );
            }),
          _AccountTile(
            member: member,
            subtitle: 'Branch Member, ${repo.unit(OrgSession.demoMemberBranchId).name}',
            onTap: () {
              OrgSession.instance
                  .signInAsMember(member.id, OrgSession.demoMemberBranchId);
              _signedIn(member.name);
            },
          ),
        ],
      ),
    );
  }
}

class _AccountTile extends StatelessWidget {
  const _AccountTile({required this.member, required this.subtitle, required this.onTap});

  final Member member;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: OrgCard(
        padding: const EdgeInsets.all(12),
        onTap: onTap,
        child: Row(
          children: [
            InitialsAvatar(member: member, size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    member.name,
                    style: const TextStyle(
                      color: OrgColors.text,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: OrgColors.muted, fontSize: 12),
                  ),
                ],
              ),
            ),
            const Icon(Icons.login_rounded, color: OrgColors.brandRed),
          ],
        ),
      ),
    );
  }
}

/// Shown on the Party, Meetings and Tasks tabs to visitors who are not
/// signed in.
class MembersOnlyScreen extends StatelessWidget {
  const MembersOnlyScreen({super.key, required this.title, required this.icon});

  final String title;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Column(
        children: [
          Container(
            width: double.infinity,
            decoration: const BoxDecoration(
              gradient: OrgColors.header,
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
            ),
            padding: EdgeInsets.fromLTRB(20, top + 12, 20, 22),
            child: Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withValues(alpha: 0.15),
                  ),
                  child: Icon(icon, color: Colors.white),
                ),
                const SizedBox(width: 12),
                Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(28, 0, 28, 120),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    width: 76,
                    height: 76,
                    alignment: Alignment.center,
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: OrgColors.brandRed.withValues(alpha: 0.10),
                    ),
                    child: const Icon(Icons.lock_outline_rounded,
                        color: OrgColors.brandRed, size: 34),
                  ),
                  const Text(
                    'For party members',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: OrgColors.text,
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Sign in with your registered mobile number to see your '
                    'committee, meetings and tasks.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: OrgColors.muted, fontSize: 14, height: 1.4),
                  ),
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<bool>(builder: (_) => const SignInScreen()),
                    ),
                    style: orgFilledButton,
                    icon: const Icon(Icons.login_rounded),
                    label: const Text('Sign in'),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(builder: (_) => const MembershipScreen()),
                    ),
                    style: TextButton.styleFrom(foregroundColor: OrgColors.brandRed),
                    child: const Text('Not a member yet? Apply'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
