import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;

import '../../backend/backend.dart';
import '../../l10n/l10n.dart';
import '../../organisation/data/org_session.dart';
import '../../organisation/org_ui.dart';
import 'crowded_houses_screen.dart';
import 'duplicate_voters_screen.dart';
import 'suspicious_votes.dart';
import 'voter_widgets.dart';

/// How many possible duplicates nobody has checked, and how many suspicious
/// votes are still open, for any set of booths or one branch. Numbers only,
/// loaded once and shared by every level from the State to a booth.
class VoterChecks extends ChangeNotifier {
  VoterChecks._();

  static final VoterChecks instance = VoterChecks._();

  List<_Count> _dups = const [];
  List<_Count> _flags = const [];
  String? _of;

  /// Another person signed in on this phone: their numbers are not these.
  bool get _mine => _of != null && _of == OrgSession.instance.memberId;

  Future<void> load() async {
    final me = OrgSession.instance.memberId;
    try {
      final r = (await Backend.db.rpc('voter_check_counts') as Map).cast<String, dynamic>();
      _dups = _Count.list(r['dups']);
      _flags = _Count.list(r['flags']);
      _of = me;
      notifyListeners();
    } catch (e) {
      debugPrint('voter_check_counts: $e');
    }
  }

  static int _sum(List<_Count> list, Set<String>? parts, String? branchId) => list.fold(
      0,
      (n, c) => (parts == null || c.parts.any(parts.contains)) && (branchId == null || c.branches.contains(branchId))
          ? n + c.n
          : n);

  /// Null booths: everything the person may see.
  int duplicates({Set<String>? parts, String? branchId}) => _mine ? _sum(_dups, parts, branchId) : 0;
  int suspicious({Set<String>? parts, String? branchId}) => _mine ? _sum(_flags, parts, branchId) : 0;
}

class _Count {
  _Count(this.parts, this.branches, this.n);

  final List<String> parts;
  final List<String> branches;
  final int n;

  static List<_Count> list(Object? v) => [
        for (final x in v as List? ?? const [])
          _Count(
            [for (final p in (x as Map)['p'] as List? ?? const []) p as String],
            [for (final b in x['b'] as List? ?? const []) b as String],
            (x['n'] as num).toInt(),
          ),
      ];
}

/// "3 duplicates · 2 suspicious" under an area, booth or branch. Nothing when
/// there is nothing to check.
class CheckPills extends StatelessWidget {
  const CheckPills({super.key, this.parts, this.branchId});

  final Set<String>? parts;
  final String? branchId;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: VoterChecks.instance,
        builder: (context, _) {
          final d = VoterChecks.instance.duplicates(parts: parts, branchId: branchId);
          final f = VoterChecks.instance.suspicious(parts: parts, branchId: branchId);
          if (d + f == 0) return const SizedBox.shrink();
          return Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                if (d > 0)
                  IconPill(
                    icon: Icons.people_alt_outlined,
                    text: d == 1 ? '1 duplicate' : '${voterNum(d)} duplicates',
                    color: OrgColors.warning,
                  ),
                if (f > 0)
                  IconPill(icon: Icons.flag_outlined, text: '${voterNum(f)} suspicious', color: OrgColors.brandRed),
              ],
            ),
          );
        },
      );
}

/// Cleaning the roll: possible duplicates, crowded houses and the suspicious
/// votes someone reported. For one local body, some booths (a district or a
/// constituency), or everything a person sees.
class RollChecks extends StatelessWidget {
  const RollChecks({super.key, required this.localBodyId, this.parts, required this.name, required this.onOpen});

  final String? localBodyId;

  /// The booths of the area shown, for the numbers (and the lists, where the
  /// area is not a local body). Null: everything.
  final Set<String>? parts;
  final String name;
  final Future<void> Function(Widget page) onOpen;

  Future<void> _open(Widget page) async {
    await onOpen(page);
    await VoterChecks.instance.load();
  }

  @override
  Widget build(BuildContext context) {
    final only = localBodyId == null ? parts : null;
    return ListenableBuilder(
      listenable: VoterChecks.instance,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _CheckCard(
            icon: Icons.people_alt_outlined,
            title: 'Possible duplicates',
            subtitle: 'Same name, relative and age listed twice',
            count: VoterChecks.instance.duplicates(parts: parts),
            onTap: () => _open(DuplicateVotersScreen(localBodyId: localBodyId, parts: only, name: name)),
          ),
          const SizedBox(height: 10),
          _CheckCard(
            icon: Icons.flag_outlined,
            title: 'Suspicious votes',
            subtitle: 'Reported entries, from checking to Form 7',
            count: VoterChecks.instance.suspicious(parts: parts),
            onTap: () => _open(SuspiciousVotesScreen(localBodyId: localBodyId, parts: only, name: name)),
          ),
          if (only == null) ...[
            const SizedBox(height: 10),
            _CheckCard(
              icon: Icons.holiday_village_outlined,
              title: 'Crowded houses',
              subtitle: 'Many voters on one house number',
              onTap: () => _open(CrowdedHousesScreen(localBodyId: localBodyId, name: name)),
            ),
          ],
        ],
      ),
    );
  }
}

class _CheckCard extends StatelessWidget {
  const _CheckCard({required this.icon, required this.title, required this.subtitle, required this.onTap, this.count});

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  /// How many are waiting. Null: not counted.
  final int? count;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: OrgColors.cardTop,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: OrgColors.line),
          ),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: OrgColors.warning.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(icon, color: OrgColors.warning, size: 19),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: const TextStyle(color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w700)),
                    Text(subtitle, style: const TextStyle(color: OrgColors.muted, fontSize: 12)),
                  ],
                ),
              ),
              if ((count ?? 0) > 0) ...[
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                  decoration: BoxDecoration(color: OrgColors.brandRed, borderRadius: BorderRadius.circular(20)),
                  child: m.Text(voterNum(count!),
                      style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w800)),
                ),
                const SizedBox(width: 4),
              ],
              const Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
            ],
          ),
        ),
      ),
    );
  }
}
