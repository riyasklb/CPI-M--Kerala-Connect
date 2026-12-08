import 'package:flutter/material.dart' hide Text;

import '../backend/backend.dart';
import '../l10n/l10n.dart';
import '../organisation/org_ui.dart';

/// One thing the signed-in person may do, and where: a role at a place.
/// Read from the database's my_access(), which only ever returns the
/// caller's own live grants.
class MyGrant {
  MyGrant.fromRow(Map<String, dynamic> r)
      : roleName = r['role_name'] as String,
        roleDescription = r['role_description'] as String? ?? '',
        placeName = r['place_name'] as String? ?? '',
        permissions = [for (final p in (r['permissions'] as List? ?? const [])) p as String],
        endsAt = DateTime.tryParse(r['ends_at'] as String? ?? '')?.toLocal();

  final String roleName;
  final String roleDescription;
  final String placeName;
  final List<String> permissions;
  final DateTime? endsAt;

  static Future<List<MyGrant>> load() async {
    final rows = await Backend.db.rpc('my_access') as List;
    return [for (final r in rows) MyGrant.fromRow((r as Map).cast<String, dynamic>())];
  }
}

/// "What I can do": each grant in plain words. Shows nothing when the
/// person has no grants (their committee seats are listed separately).
class WhatICanDoCard extends StatefulWidget {
  const WhatICanDoCard({super.key});

  @override
  State<WhatICanDoCard> createState() => _WhatICanDoCardState();
}

class _WhatICanDoCardState extends State<WhatICanDoCard> {
  List<MyGrant>? _grants;

  @override
  void initState() {
    super.initState();
    MyGrant.load().then((g) {
      if (mounted) setState(() => _grants = g);
    }).catchError((Object _) {
      if (mounted) setState(() => _grants = const []);
    });
  }

  String _date(DateTime d) => '${d.day.toString().padLeft(2, '0')}-${d.month.toString().padLeft(2, '0')}-${d.year}';

  @override
  Widget build(BuildContext context) {
    final grants = _grants;
    if (grants == null || grants.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const OrgSectionTitle('What I can do'),
          const SizedBox(height: 10),
          for (final g in grants)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: OrgCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: OrgColors.brandRed.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(Icons.verified_user_rounded, color: OrgColors.brandRed, size: 21),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(g.roleName,
                                  style: const TextStyle(
                                      color: OrgColors.text, fontSize: 15, fontWeight: FontWeight.w800)),
                              Row(
                                children: [
                                  const Icon(Icons.location_on_outlined, size: 14, color: OrgColors.muted),
                                  const SizedBox(width: 3),
                                  Expanded(
                                    child: Text(
                                      '${g.placeName} and everything in it',
                                      style: const TextStyle(color: OrgColors.muted, fontSize: 12.5),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    for (final p in g.permissions)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Row(
                          children: [
                            const Icon(Icons.check_circle_rounded, size: 16, color: OrgColors.success),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(p, style: const TextStyle(color: OrgColors.text, fontSize: 13)),
                            ),
                          ],
                        ),
                      ),
                    if (g.endsAt != null) ...[
                      const SizedBox(height: 6),
                      Text('${tr('Until')} ${_date(g.endsAt!)}',
                          style: const TextStyle(color: OrgColors.warning, fontSize: 12, fontWeight: FontWeight.w700)),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
