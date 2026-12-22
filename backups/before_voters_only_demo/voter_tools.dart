import 'dart:async';

import 'package:flutter/material.dart' hide Text;

import '../../home/party_style.dart';
import '../../organisation/org_ui.dart';
import '../geo_ui.dart';
import 'roll_checks.dart';
import 'voter_data.dart';
import 'voter_overview_screen.dart' show VoterRecentTile;
import 'voter_update_screen.dart';
import 'voter_demo_bar.dart';

// The pages behind the tiles of the Voters tab. Each job has one tile, and
// each tile opens one page.

/// "Check the roll", with how many wait. [parts] null: everything I may see.
class CheckRollTile extends StatelessWidget {
  const CheckRollTile({super.key, required this.onTap, this.parts});

  final VoidCallback onTap;
  final Set<String>? parts;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: VoterChecks.instance,
        builder: (context, _) {
          final n = VoterChecks.instance.duplicates(parts: parts) + VoterChecks.instance.suspicious(parts: parts);
          return ModuleTile(
            icon: Icons.fact_check_rounded,
            title: 'Check the roll',
            subtitle: 'Duplicates and suspicious votes',
            count: n,
            onTap: onTap,
          );
        },
      );
}

class CheckRollScreen extends StatelessWidget {
  const CheckRollScreen({super.key, required this.name, this.localBodyId, this.parts});

  final String name;
  final String? localBodyId;
  final Set<String>? parts;

  @override
  Widget build(BuildContext context) => GeoPage(
      tag: const DemoTag(),
        title: 'Check the roll',
        children: [
          const GeoNote('Find votes that may be wrong. Nothing is removed from the roll here.'),
          const SizedBox(height: 8),
          RollChecks(
            localBodyId: localBodyId,
            parts: parts,
            name: name,
            onOpen: (page) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page)),
          ),
        ],
      );
}

/// The newest house visits, with who noted them.
class LatestVisitsScreen extends StatefulWidget {
  const LatestVisitsScreen({super.key});

  @override
  State<LatestVisitsScreen> createState() => _LatestVisitsScreenState();
}

class _LatestVisitsScreenState extends State<LatestVisitsScreen> {
  List<RecentUpdate>? _list;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final l = await VoterOverviewData.recent(limit: 50);
      if (mounted) {
        setState(() {
          _list = l;
          _failed = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _open(RecentUpdate u) async {
    final v = await VoterOverviewData.voter(u);
    if (!mounted) return;
    if (v == null) {
      showOrgSnack(context, 'Could not open this voter.');
      return;
    }
    if (await VoterUpdateScreen.open(context, [v], 0)) unawaited(_load());
  }

  @override
  Widget build(BuildContext context) {
    final list = _list;
    return GeoPage(
      tag: const DemoTag(),
      title: 'Latest visits',
      children: [
        if (list == null && !_failed)
          const SkeletonList(count: 5)
        else if (list == null)
          OrgCard(
            onTap: _load,
            child: const EmptyHint(icon: Icons.cloud_off_rounded, message: 'Could not load. Tap to try again.'),
          )
        else if (list.isEmpty)
          const EmptyHint(icon: Icons.history_rounded, message: 'Updates from house visits will show here.')
        else
          for (final u in list)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: VoterRecentTile(update: u, onTap: () => _open(u)),
            ),
      ],
    );
  }
}
