import 'package:flutter/material.dart' hide Text;

import '../backend/backend.dart';
import '../l10n/l10n.dart';
import '../organisation/data/org_models.dart';
import '../organisation/data/org_repository.dart';
import '../organisation/org_ui.dart';
import '../organisation/widgets/member_sheet.dart';
import 'access_data.dart' show AccessJob, AccessService;

/// One thing the signed-in person may do, and where: a role at a place.
/// Read from the database's my_jobs(), which only ever returns the
/// caller's own live access.
class MyGrant {
  MyGrant.fromRow(Map<String, dynamic> r)
      : id = r['grant_id'] as String,
        roleCode = r['role_code'] as String? ?? '',
        roleName = r['role_name'] as String,
        roleDescription = r['role_description'] as String? ?? '',
        placeName = r['place_name'] as String? ?? '',
        permissions = [for (final p in (r['permissions'] as List? ?? const [])) p as String],
        responsibilities = [for (final p in (r['responsibilities'] as List? ?? const [])) p as String],
        endsAt = DateTime.tryParse(r['ends_at'] as String? ?? '')?.toLocal(),
        givenAt = DateTime.tryParse(r['granted_at'] as String? ?? '')?.toLocal(),
        givenById = r['granted_by_id'] as String?,
        givenByName = r['granted_by_name'] as String?,
        givenByRole = r['granted_by_role'] as String?,
        note = r['note'] as String?,
        isNew = r['is_new'] as bool? ?? false;

  final String id;
  final String roleCode;
  final String roleName;
  final String roleDescription;
  final String placeName;
  final List<String> permissions;
  final List<String> responsibilities;
  final DateTime? endsAt;
  final DateTime? givenAt;
  final String? givenById;
  final String? givenByName;
  final String? givenByRole;
  final String? note;
  final bool isNew;

  static Future<List<MyGrant>> load() async {
    final rows = await Backend.db.rpc('my_jobs') as List;
    return [for (final r in rows) MyGrant.fromRow((r as Map).cast<String, dynamic>())];
  }

  static Future<void> markSeen(Iterable<String> ids) async {
    try {
      await Backend.db.rpc('my_jobs_seen', params: {'p_ids': ids.toList()});
    } catch (_) {
      // Shown again next time; nothing else depends on it.
    }
  }
}

String _date(DateTime d) => '${d.day.toString().padLeft(2, '0')}-${d.month.toString().padLeft(2, '0')}-${d.year}';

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
    // Access may have changed since sign-in; keep the "Manage access" button honest.
    AccessService.refresh();
    MyGrant.load().then((g) {
      if (mounted) setState(() => _grants = g);
    }).catchError((Object _) {
      if (mounted) setState(() => _grants = const []);
    });
  }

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
              child: OrgCard(padding: const EdgeInsets.all(14), child: GrantDetails(grant: g)),
            ),
        ],
      ),
    );
  }
}

/// A grant in full: role and place, who gave it, what it lets you do and
/// what you are expected to do. Used on Profile and in the new-access notice.
class GrantDetails extends StatelessWidget {
  const GrantDetails({super.key, required this.grant, this.showHeader = true});

  final MyGrant grant;
  final bool showHeader;

  @override
  Widget build(BuildContext context) {
    final g = grant;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showHeader) ...[
          _Header(grant: g),
          const SizedBox(height: 12),
        ],
        _GivenBy(grant: g),
        if (g.note != null) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            decoration: BoxDecoration(
              color: OrgColors.background,
              borderRadius: BorderRadius.circular(10),
              border: const Border(left: BorderSide(color: OrgColors.brandRed, width: 3)),
            ),
            child: Text('“${g.note}”',
                style: const TextStyle(color: OrgColors.text, fontSize: 13, fontStyle: FontStyle.italic, height: 1.35)),
          ),
        ],
        const SizedBox(height: 14),
        const _ListTitle('You can'),
        for (final p in g.permissions)
          _Line(text: p, icon: Icons.check_circle_rounded, color: OrgColors.success),
        if (g.responsibilities.isNotEmpty) ...[
          const SizedBox(height: 12),
          const _ListTitle('Your responsibilities'),
          for (final r in g.responsibilities)
            _Line(text: r, icon: Icons.flag_rounded, color: OrgColors.brandRed),
        ],
        if (g.endsAt != null) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              const Icon(Icons.event_busy_rounded, size: 15, color: OrgColors.warning),
              const SizedBox(width: 6),
              Text('${tr('Until')} ${_date(g.endsAt!)}',
                  style: const TextStyle(color: OrgColors.warning, fontSize: 12.5, fontWeight: FontWeight.w700)),
            ],
          ),
        ],
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.grant});

  final MyGrant grant;

  @override
  Widget build(BuildContext context) {
    return Row(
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
              Text(grant.roleName,
                  style: const TextStyle(color: OrgColors.text, fontSize: 15, fontWeight: FontWeight.w800)),
              Row(
                children: [
                  const Icon(Icons.location_on_outlined, size: 14, color: OrgColors.muted),
                  const SizedBox(width: 3),
                  Expanded(
                    child: Text(
                        grant.roleCode == AccessJob.voter ? grant.placeName : '${grant.placeName} and everything in it',
                        style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// "Given by E. Harikumar · Fort Kochi Local Committee · 08-12-2026". Tap to
/// see the giver and call them.
class _GivenBy extends StatelessWidget {
  const _GivenBy({required this.grant});

  final MyGrant grant;

  @override
  Widget build(BuildContext context) {
    final g = grant;
    final repo = OrgRepository.instance;
    final id = g.givenById;
    final name = g.givenByName;
    final known = id != null && repo.knowsMember(id);
    final member = id == null || name == null
        ? null
        : known
            ? repo.member(id)
            : Member(id: id, name: name, occupation: '', memberSince: 0, phoneSuffix: '••');
    final sub = [
      if (g.givenByRole != null) g.givenByRole!,
      if (g.givenAt != null) _date(g.givenAt!),
    ].join(' · ');
    return Material(
      color: OrgColors.background,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: known ? () => showMemberSheet(context, id) : null,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
          child: Row(
            children: [
              if (member != null)
                InitialsAvatar(member: member, size: 34)
              else
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: OrgColors.muted.withValues(alpha: 0.12),
                  ),
                  child: const Icon(Icons.admin_panel_settings_rounded, size: 18, color: OrgColors.muted),
                ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name == null ? tr('Set up by the app team') : '${tr('Given by')} $name',
                      style: const TextStyle(color: OrgColors.text, fontSize: 13.5, fontWeight: FontWeight.w700),
                    ),
                    if (sub.isNotEmpty)
                      Text(sub, style: const TextStyle(color: OrgColors.muted, fontSize: 12)),
                    if (known)
                      const Text('Ask them if you have questions',
                          style: TextStyle(color: OrgColors.info, fontSize: 11.5, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
              if (known) const Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
            ],
          ),
        ),
      ),
    );
  }
}

class _ListTitle extends StatelessWidget {
  const _ListTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Text(text,
            style: const TextStyle(
                color: OrgColors.muted, fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: 0.4)),
      );
}

class _Line extends StatelessWidget {
  const _Line({required this.text, required this.icon, required this.color});

  final String text;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(padding: const EdgeInsets.only(top: 1), child: Icon(icon, size: 16, color: color)),
            const SizedBox(width: 8),
            Expanded(child: Text(text, style: const TextStyle(color: OrgColors.text, fontSize: 13, height: 1.3))),
          ],
        ),
      );
}

/// Once, when someone has been given access they haven't seen yet, tell
/// them who gave it, what it lets them do and what is expected of them.
class NewAccessNotice {
  NewAccessNotice._();

  static bool _showing = false;

  static Future<void> maybeShow(BuildContext context) async {
    if (_showing) return;
    List<MyGrant> fresh;
    try {
      fresh = (await MyGrant.load()).where((g) => g.isNew).toList();
    } catch (_) {
      return;
    }
    if (fresh.isEmpty || !context.mounted) return;
    _showing = true;
    try {
      await showOrgSheet<void>(context, _NoticeSheet(grants: fresh));
    } finally {
      _showing = false;
      await MyGrant.markSeen(fresh.map((g) => g.id));
    }
  }
}

class _NoticeSheet extends StatelessWidget {
  const _NoticeSheet({required this.grants});

  final List<MyGrant> grants;

  @override
  Widget build(BuildContext context) {
    final givers = {for (final g in grants) g.givenByName ?? ''}.toList();
    final title = givers.length == 1 && givers.first.isNotEmpty
        ? '${givers.first} gave you access'
        : 'You have new access';
    return OrgSheet(
      title: title,
      subtitle: tr('Read this once so you know what is expected of you.'),
      children: [
        for (final g in grants) ...[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: OrgColors.line),
            ),
            child: GrantDetails(grant: g),
          ),
          const SizedBox(height: 12),
        ],
        const Text('You can see this any time on your Profile, under "What I can do".',
            style: TextStyle(color: OrgColors.muted, fontSize: 12.5)),
        const SizedBox(height: 14),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          style: orgFilledButton,
          child: const Text('Got it'),
        ),
      ],
    );
  }
}
