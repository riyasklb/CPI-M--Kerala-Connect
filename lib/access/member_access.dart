import 'package:flutter/material.dart' hide Text;

import '../l10n/l10n.dart';
import '../organisation/data/org_models.dart';
import '../organisation/org_ui.dart';
import 'access_data.dart';
import 'access_hub_screen.dart' show AccessGrantChip, openAccessPerson;
import 'give_access_sheet.dart';

/// On a member's page: the jobs they hold, and one button to give or change
/// them. Shows nothing to people who can't see or give access.
class MemberAccess extends StatefulWidget {
  const MemberAccess({super.key, required this.member});

  final Member member;

  @override
  State<MemberAccess> createState() => _MemberAccessState();
}

class _MemberAccessState extends State<MemberAccess> {
  List<AccessGrant>? _grants;
  late final bool _canGive = AccessService.canGive.value &&
      widget.member.isActive &&
      accessCandidates().any((x) => x.id == widget.member.id);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final l = await AccessList.load(memberId: widget.member.id);
      if (mounted) setState(() => _grants = l.rows);
    } catch (_) {
      if (mounted) setState(() => _grants = const []);
    }
  }

  Future<void> _open() async {
    final empty = _grants!.isEmpty;
    final changed = empty
        ? await GiveAccessSheet.show(context, person: widget.member)
        : await openAccessPerson(context, widget.member.id, widget.member.name);
    if (changed && mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final grants = _grants;
    if (grants == null || (grants.isEmpty && !_canGive)) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const OrgSectionTitle('Access'),
          const SizedBox(height: 10),
          if (grants.isEmpty)
            const Text('No extra access now.', style: TextStyle(color: OrgColors.muted, fontSize: 13))
          else
            Wrap(spacing: 6, runSpacing: 6, children: [for (final g in grants) AccessGrantChip(grant: g)]),
          if (_canGive || grants.any((g) => g.canRemove)) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _open,
              icon: const Icon(Icons.key_rounded, size: 18),
              label: Text(grants.isEmpty ? 'Give access' : 'Give or remove access'),
              style: orgOutlinedButton,
            ),
          ],
        ],
      ),
    );
  }
}
