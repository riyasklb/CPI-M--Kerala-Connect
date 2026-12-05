import 'package:flutter/material.dart' hide Text;

import '../../backend/backend.dart';
import '../../l10n/l10n.dart';
import '../org_ui.dart';
import '../screens/profile_screen.dart';

/// Opens the logged-in member's profile (language, positions, sign out).
void openProfile(BuildContext context) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => Scaffold(
        backgroundColor: OrgColors.background,
        extendBodyBehindAppBar: true,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          foregroundColor: Colors.white,
          elevation: 0,
        ),
        body: const OrgProfileScreen(),
      ),
    ),
  );
}

/// Asks, then ends the login on this phone and on the server.
Future<void> confirmSignOut(BuildContext context) async {
  final yes = await showOrgSheet<bool>(
    context,
    OrgSheet(
      title: 'Sign out?',
      children: [
        const Text(
          'You will need your mobile number and a new code to log in again.',
          style: TextStyle(color: OrgColors.text, fontSize: 14, height: 1.45),
        ),
        const SizedBox(height: 18),
        Builder(
          builder: (context) => FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: orgFilledButton,
            child: const Text('Sign out'),
          ),
        ),
        const SizedBox(height: 8),
        Builder(
          builder: (context) => OutlinedButton(
            onPressed: () => Navigator.of(context).pop(false),
            style: orgOutlinedButton,
            child: const Text('Cancel'),
          ),
        ),
      ],
    ),
  );
  if (yes != true || !context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  Navigator.of(context).popUntil((route) => route.isFirst);
  await Backend.signOut();
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(const SnackBar(
      behavior: SnackBarBehavior.floating,
      content: Text('Signed out.'),
    ));
}
