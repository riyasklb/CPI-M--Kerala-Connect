import 'package:flutter/material.dart' hide Text;

import '../../l10n/l10n.dart';
import '../../organisation/org_ui.dart';
import '../geo_actions.dart';
import '../geo_models.dart';
import '../geo_repository.dart';
import '../geo_ui.dart';
import 'booths_screen.dart';
import 'wards_screen.dart';

/// Everything waiting for this verifier: wards, polling stations, booths,
/// ward–booth links and roll PDFs that are not verified yet.
class GeoReviewScreen extends StatefulWidget {
  const GeoReviewScreen({super.key});

  @override
  State<GeoReviewScreen> createState() => _GeoReviewScreenState();
}

class _GeoReviewScreenState extends State<GeoReviewScreen> {
  GeoItemKind? _kind;

  static String _kindLabel(GeoItemKind k) => switch (k) {
        GeoItemKind.link => 'Ward–booth links',
        GeoItemKind.booth => 'Booths',
        GeoItemKind.roll => 'Roll PDFs',
        GeoItemKind.ward => 'Wards',
        GeoItemKind.station => 'Polling stations',
      };

  @override
  Widget build(BuildContext context) {
    final repo = GeoRepository.instance;
    return ListenableBuilder(
      listenable: repo,
      builder: (context, _) {
        final all = repo.reviewQueue;
        final kinds = [for (final k in GeoItemKind.values) if (all.any((i) => i.kind == k)) k];
        final shown = all.where((i) => _kind == null || i.kind == _kind).toList()
          ..sort((a, b) => a.kind.index.compareTo(b.kind.index));
        return GeoPage(
          title: 'Waiting for your check',
          children: [
            const GeoNote(
              'Verify only what an official document confirms. Ward–booth links ask which document.',
              icon: Icons.verified_user_outlined,
            ),
            const SizedBox(height: 8),
            if (kinds.length > 1)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                    label: Text('All (${all.length})'),
                    selected: _kind == null,
                    onSelected: (_) => setState(() => _kind = null),
                  ),
                  for (final k in kinds)
                    ChoiceChip(
                      label: Text('${_kindLabel(k)} (${all.where((i) => i.kind == k).length})'),
                      selected: _kind == k,
                      onSelected: (_) => setState(() => _kind = k),
                    ),
                ],
              ),
            const SizedBox(height: 12),
            if (shown.isEmpty)
              const EmptyHint(icon: Icons.task_alt_rounded, message: 'Nothing waiting. Everything in your area is checked.')
            else
              for (final item in shown)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _ReviewTile(item: item, kindLabel: _kindLabel(item.kind)),
                ),
          ],
        );
      },
    );
  }
}

class _ReviewTile extends StatelessWidget {
  const _ReviewTile({required this.item, required this.kindLabel});

  final GeoReviewItem item;
  final String kindLabel;

  void _open(BuildContext context) {
    final page = item.wardId != null
        ? WardDetailScreen(wardId: item.wardId!)
        : item.partId != null
            ? BoothDetailScreen(partId: item.partId!)
            : null;
    if (page == null) return;
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    return OrgCard(
      onTap: () => _open(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              TextPill(text: kindLabel, color: OrgColors.brandRed),
              const Spacer(),
              GeoStatusPill(item.status),
            ],
          ),
          const SizedBox(height: 8),
          Text(item.title, style: const TextStyle(color: OrgColors.text, fontSize: 15, fontWeight: FontWeight.w800)),
          if (item.subtitle.isNotEmpty)
            Text(item.subtitle, style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
          if (item.detail.isNotEmpty) GeoNote(item.detail, icon: Icons.lightbulb_outline_rounded),
          const SizedBox(height: 10),
          GeoReviewButtons(kind: item.kind, id: item.id, status: item.status),
        ],
      ),
    );
  }
}
