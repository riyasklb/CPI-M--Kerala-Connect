import 'package:flutter/material.dart' hide Text;

import '../l10n/l10n.dart';
import '../organisation/org_ui.dart';
import 'geo_models.dart';
import 'geo_repository.dart';
import 'geo_ui.dart';

/// Verify, reject or send back a record, with a message either way.
/// Verifying a ward–booth link first asks which official source confirms it.
Future<void> setGeoStatus(
  BuildContext context,
  GeoItemKind kind,
  String id,
  GeoStatus status,
) async {
  String? sourceId;
  if (kind == GeoItemKind.link && status == GeoStatus.verified) {
    sourceId = await showOrgSheet<String>(context, const _SourcePicker());
    if (sourceId == null) return;
  }
  try {
    await GeoRepository.instance.setStatus(kind, id, status, sourceId: sourceId);
    if (!context.mounted) return;
    showOrgSnack(context, switch (status) {
      GeoStatus.verified => 'Marked verified.',
      GeoStatus.rejected => 'Marked rejected.',
      _ => 'Sent back for checking.',
    });
  } catch (e) {
    if (context.mounted) showOrgSnack(context, geoErrorText(e));
  }
}

/// Verify / Reject buttons for someone who may verify this record.
class GeoReviewButtons extends StatelessWidget {
  const GeoReviewButtons({super.key, required this.kind, required this.id, required this.status});

  final GeoItemKind kind;
  final String id;
  final GeoStatus status;

  /// Verification is switched off for now: no buttons are shown.
  static const enabled = false;

  @override
  Widget build(BuildContext context) {
    if (!enabled) return const SizedBox.shrink();
    if (status == GeoStatus.verified || status == GeoStatus.rejected) {
      return Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: () => setGeoStatus(context, kind, id, GeoStatus.unverified),
          icon: const Icon(Icons.undo_rounded, size: 18),
          label: const Text('Send back for checking'),
          style: TextButton.styleFrom(foregroundColor: OrgColors.muted),
        ),
      );
    }
    return Row(
      children: [
        Expanded(
          child: FilledButton.icon(
            onPressed: () => setGeoStatus(context, kind, id, GeoStatus.verified),
            icon: const Icon(Icons.verified_rounded, size: 18),
            label: const Text('Verify'),
            style: orgFilledButton.copyWith(
              backgroundColor: const WidgetStatePropertyAll(OrgColors.success),
              minimumSize: const WidgetStatePropertyAll(Size.fromHeight(42)),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: OutlinedButton.icon(
            onPressed: () => setGeoStatus(context, kind, id, GeoStatus.rejected),
            icon: const Icon(Icons.block_rounded, size: 18),
            label: const Text('Reject'),
            style: orgOutlinedButton.copyWith(
              minimumSize: const WidgetStatePropertyAll(Size.fromHeight(42)),
            ),
          ),
        ),
      ],
    );
  }
}

/// Which official source confirms a ward–booth link. Returns its id.
class _SourcePicker extends StatefulWidget {
  const _SourcePicker();

  @override
  State<_SourcePicker> createState() => _SourcePickerState();
}

class _SourcePickerState extends State<_SourcePicker> {
  String? _picked;
  bool _adding = false;
  bool _saving = false;
  final _title = TextEditingController();
  final _publisher = TextEditingController(text: 'State Election Commission, Kerala');
  final _url = TextEditingController();

  @override
  void dispose() {
    _title.dispose();
    _publisher.dispose();
    _url.dispose();
    super.dispose();
  }

  Future<void> _done() async {
    if (!_adding) {
      Navigator.of(context).pop(_picked);
      return;
    }
    if (_title.text.trim().isEmpty || _publisher.text.trim().isEmpty) {
      showOrgSnack(context, 'Add the document title and who published it.');
      return;
    }
    setState(() => _saving = true);
    try {
      final id = await GeoRepository.instance.addSource(
        title: _title.text,
        publisher: _publisher.text,
        url: _url.text,
      );
      if (mounted) Navigator.of(context).pop(id);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        showOrgSnack(context, geoErrorText(e));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final sources = GeoRepository.instance.sources;
    return OrgSheet(
      title: 'Which document confirms this?',
      subtitle: 'A link is verified only with an official source.',
      children: [
        if (!_adding) ...[
          for (final s in sources)
            ListTile(
              onTap: () => setState(() => _picked = s.id),
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                _picked == s.id ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                color: _picked == s.id ? OrgColors.brandRed : OrgColors.muted,
              ),
              title: Text(s.title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              subtitle: Text(s.publisher, style: const TextStyle(fontSize: 12.5)),
            ),
          TextButton.icon(
            onPressed: () => setState(() => _adding = true),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Add another document'),
            style: TextButton.styleFrom(foregroundColor: OrgColors.brandRed),
          ),
        ] else ...[
          TextField(controller: _title, decoration: orgInput('Document title', icon: Icons.description_outlined)),
          const SizedBox(height: 12),
          TextField(controller: _publisher, decoration: orgInput('Published by', icon: Icons.account_balance_outlined)),
          const SizedBox(height: 12),
          TextField(
            controller: _url,
            keyboardType: TextInputType.url,
            decoration: orgInput('Link (optional)', icon: Icons.link_rounded),
          ),
        ],
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _saving || (!_adding && _picked == null) ? null : _done,
          style: orgFilledButton,
          child: Text(_saving ? 'Saving…' : 'Verify'),
        ),
      ],
    );
  }
}
