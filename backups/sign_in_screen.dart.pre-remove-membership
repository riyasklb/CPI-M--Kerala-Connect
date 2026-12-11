import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../organisation/org_ui.dart';
import '../organisation/screens/membership_screen.dart';
import 'login_screen.dart';
import '../l10n/l10n.dart';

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
                    'committee and the State circulars.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: OrgColors.muted, fontSize: 14, height: 1.4),
                  ),
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<bool>(builder: (_) => const LoginScreen()),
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
