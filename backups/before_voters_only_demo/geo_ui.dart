import 'package:flutter/material.dart' hide Text;
import 'package:url_launcher/url_launcher.dart';

import '../home/party_style.dart';
import '../l10n/l10n.dart';
import '../organisation/org_ui.dart';
import 'geo_models.dart';

extension GeoStatusStyle on GeoStatus {
  Color get color => switch (this) {
        GeoStatus.verified => OrgColors.success,
        GeoStatus.unverified => OrgColors.warning,
        GeoStatus.candidate => OrgColors.info,
        GeoStatus.rejected => OrgColors.muted,
      };

  IconData get icon => switch (this) {
        GeoStatus.verified => Icons.verified_rounded,
        GeoStatus.unverified => Icons.help_outline_rounded,
        GeoStatus.candidate => Icons.lightbulb_outline_rounded,
        GeoStatus.rejected => Icons.block_rounded,
      };
}

class GeoStatusPill extends StatelessWidget {
  const GeoStatusPill(this.status, {super.key});

  final GeoStatus status;

  // Status badges are hidden for now: uploaded data is shown as it loads.
  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

/// Plain screen with the app's light app bar, for pages opened from the tab.
class GeoPage extends StatelessWidget {
  const GeoPage({super.key, required this.title, required this.children, this.action, this.tag});

  final String title;

  /// A small mark at the end of the title bar ("Demo").
  final Widget? tag;
  final List<Widget> children;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: OrgColors.background,
      appBar: AppBar(
        backgroundColor: OrgColors.background,
        surfaceTintColor: Colors.transparent,
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: Pal.serif(size: 21)),
        actions: [if (tag != null) tag!],
      ),
      floatingActionButton: action,
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 4, 16, 96 + MediaQuery.paddingOf(context).bottom),
        children: children,
      ),
    );
  }
}

/// Label on the left, value on the right, for detail cards.
class GeoFact extends StatelessWidget {
  const GeoFact(this.label, this.value, {super.key});

  final String label;
  final String? value;

  @override
  Widget build(BuildContext context) {
    final v = value;
    if (v == null || v.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 118,
            child: Text(label, style: const TextStyle(color: OrgColors.muted, fontSize: 13)),
          ),
          Expanded(
            child: Text(
              v,
              style: const TextStyle(color: OrgColors.text, fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

/// Small grey note under a card: where the data came from, or a caution.
class GeoNote extends StatelessWidget {
  const GeoNote(this.text, {super.key, this.icon = Icons.info_outline_rounded});

  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 15, color: OrgColors.muted),
          const SizedBox(width: 6),
          Expanded(
            child: Text(text, style: const TextStyle(color: OrgColors.muted, fontSize: 12.5, height: 1.4)),
          ),
        ],
      ),
    );
  }
}

/// Opens a web link in the browser; says so if it cannot.
Future<void> openGeoLink(BuildContext context, String? url) async {
  final uri = url == null ? null : Uri.tryParse(url);
  final ok = uri != null && await launchUrl(uri, mode: LaunchMode.externalApplication);
  if (!ok && context.mounted) showOrgSnack(context, 'Could not open the link.');
}

/// Shows a save error from the database in plain words.
String geoErrorText(Object error) {
  final text = error.toString();
  for (final own in const [
    'This booth is already loaded. Ask the committee above to link its houses to your branches.',
    'A newer roll is already loaded for this booth. This older one was not added.',
    'Only the branch or local secretary, or a voter admin, can change this voter.',
    'You can choose voter admins only for your own branches.',
    'Choose an active member from your own area.',
    'You already look after these voters.',
    'Only the branch or local secretary, or a voter admin, can change this family.',
    'That date is in the future.',
  ]) {
    if (text.contains(own)) return own;
  }
  if (text.contains('Only a verifier')) return 'Only a verifier for this area can mark it verified.';
  if (text.contains('row-level security') || text.contains('42501')) {
    return 'You can only change records in your own area.';
  }
  if (text.contains('duplicate key') || text.contains('23505') || text.contains('already exists')) {
    return 'That is already saved.';
  }
  if (text.contains('verified_needs_review')) return 'Pick the official source before verifying.';
  if (text.contains('SocketException') || text.contains('Failed host lookup')) {
    return 'No internet connection. Check your connection and try again.';
  }
  return 'Could not save. Try again.';
}
