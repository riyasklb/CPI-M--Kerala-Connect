import 'package:flutter/material.dart' hide Text;

import '../../home/party_style.dart';
import '../../l10n/l10n.dart';
import '../data/org_api.dart';

/// Community make-up and job-through-the-party in a committee's tree, as
/// totals only: no names, small groups combined, small counts hidden.
class CommunityTotalsCard extends StatefulWidget {
  const CommunityTotalsCard({super.key, required this.unitId});

  final String unitId;

  @override
  State<CommunityTotalsCard> createState() => _CommunityTotalsCardState();
}

class _CommunityTotalsCardState extends State<CommunityTotalsCard> {
  late Future<CommunityTotals> _future = OrgApi.communityTotals(widget.unitId);

  @override
  void didUpdateWidget(CommunityTotalsCard old) {
    super.didUpdateWidget(old);
    if (old.unitId != widget.unitId) _future = OrgApi.communityTotals(widget.unitId);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const StarTitle('Community make-up'),
        const SizedBox(height: 4),
        const Text('Totals only, recorded with each member’s consent. No names are shown.',
            style: TextStyle(color: Pal.muted, fontSize: 12.5, height: 1.35)),
        const SizedBox(height: 12),
        FutureBuilder<CommunityTotals>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const PaperCard(
                child: SizedBox(height: 60, child: Center(child: CircularProgressIndicator(color: Pal.red))),
              );
            }
            if (snap.hasError) {
              return PaperCard(child: Text('${snap.error}', style: const TextStyle(color: Pal.muted)));
            }
            final t = snap.data!;
            final top = t.groups.isEmpty ? 1 : t.groups.first.count;
            return PaperCard(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      _Figure(value: '${t.members}', label: 'Active members'),
                      _Figure(value: '${t.recorded}', label: 'Community recorded'),
                      _Figure(
                        value: t.partyJobs != null ? '${t.partyJobs}' : (t.partyJobsFew ? '<${t.minGroup}' : '0'),
                        label: 'Job through the party',
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const Divider(height: 1, color: Pal.line),
                  const SizedBox(height: 14),
                  if (t.tooFew)
                    Text(
                      'Fewer than ${t.minGroup} members have a community recorded, so no breakdown is shown.',
                      style: const TextStyle(color: Pal.inkSoft, fontSize: 13, height: 1.35),
                    )
                  else ...[
                    for (final g in t.groups) _Bar(name: g.name, count: g.count, of: t.recorded, top: top),
                    if (t.smallGroups > 0)
                      _Bar(
                        name: 'Other communities (fewer than ${t.minGroup} each)',
                        count: t.smallGroups,
                        of: t.recorded,
                        top: top,
                        muted: true,
                      ),
                  ],
                  if (t.notRecorded > 0) ...[
                    const SizedBox(height: 6),
                    Text('${t.notRecorded} not recorded',
                        style: const TextStyle(color: Pal.muted, fontSize: 12.5)),
                  ],
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value, style: Pal.serif(size: 22, weight: FontWeight.w700, height: 1.1)),
          Text(label, maxLines: 2, style: const TextStyle(color: Pal.muted, fontSize: 11.5, height: 1.25)),
        ],
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.name, required this.count, required this.of, required this.top, this.muted = false});

  final String name;
  final int count;
  final int of;
  final int top;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final pct = of == 0 ? 0 : (100 * count / of).round();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: muted ? Pal.muted : Pal.ink, fontSize: 13.5, fontWeight: FontWeight.w600)),
              ),
              Text('$count · $pct%', style: const TextStyle(color: Pal.inkSoft, fontSize: 12.5)),
            ],
          ),
          const SizedBox(height: 5),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: top == 0 ? 0 : (count / top).clamp(0, 1).toDouble(),
              minHeight: 7,
              color: muted ? Pal.muted.withValues(alpha: 0.5) : Pal.red,
              backgroundColor: Pal.cream,
            ),
          ),
        ],
      ),
    );
  }
}
