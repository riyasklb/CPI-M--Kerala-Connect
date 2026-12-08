import 'package:flutter/material.dart' hide Text;

import '../backend/backend.dart';
import '../l10n/l10n.dart';
import '../organisation/data/org_models.dart';
import '../organisation/data/org_repository.dart';
import '../organisation/org_ui.dart';

/// A place on the place tree that access can be given at.
class AccessPlace {
  const AccessPlace.localBody(String this.id, this.name) : type = 'local_body';
  const AccessPlace.constituency(String this.id, this.name) : type = 'assembly_constituency';
  const AccessPlace.district(String this.id, this.name) : type = 'district';
  const AccessPlace.kerala()
      : type = 'state',
        id = null,
        name = 'Kerala';

  final String type;
  final String? id;
  final String name;

  String get kind => switch (type) {
        'local_body' => 'panchayat',
        'assembly_constituency' => 'constituency',
        'district' => 'district',
        _ => 'state',
      };

  static final _uuid = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$');

  /// Only real places (not the sample figures) can carry access.
  static bool isReal(String? id) => id != null && _uuid.hasMatch(id);
}

/// Whether the signed-in person may give or remove access at [place].
Future<bool> canManageAccessAt(AccessPlace place) async {
  try {
    return await Backend.db.rpc('can_manage_place', params: {
      'p_place_type': place.type,
      'p_place_id': place.id,
    }) as bool;
  } catch (_) {
    return false;
  }
}

/// One person's access as seen from a place.
class PlaceGrant {
  PlaceGrant.fromRow(Map<String, dynamic> r)
      : grantId = r['grant_id'] as String,
        memberId = r['member_id'] as String,
        memberName = r['member_name'] as String,
        roleName = r['role_name'] as String,
        placeName = r['place_name'] as String? ?? '',
        relation = r['relation'] as String,
        endsAt = DateTime.tryParse(r['ends_at'] as String? ?? '')?.toLocal(),
        grantedBy = r['granted_by_name'] as String?,
        canRemove = r['can_remove'] as bool? ?? false;

  final String grantId;
  final String memberId;
  final String memberName;
  final String roleName;
  final String placeName;

  /// here, above (covers this place from a bigger area) or inside.
  final String relation;
  final DateTime? endsAt;
  final String? grantedBy;

  /// The signed-in person may take this access away.
  final bool canRemove;
}

String _date(DateTime d) => '${d.day.toString().padLeft(2, '0')}-${d.month.toString().padLeft(2, '0')}-${d.year}';

String _accessError(Object e) {
  final t = e.toString();
  if (t.contains('already_has_access')) return 'They already have this access here.';
  if (t.contains('to yourself')) return 'You cannot give access to yourself.';
  if (t.contains('cannot give this access') || t.contains('cannot remove this access')) {
    return 'You can only give access below your own, inside your area.';
  }
  if (t.contains('end date')) return 'Pick an end date in the future.';
  if (t.contains('SocketException') || t.contains('Failed host lookup')) return 'No internet connection. Try again.';
  return 'Could not save. Try again.';
}

/// Who has access at a place: given here, covering it from a bigger
/// area, or working inside it. The State office gives and removes access.
class PlaceAccessScreen extends StatefulWidget {
  const PlaceAccessScreen({super.key, required this.place});

  final AccessPlace place;

  static Future<void> open(BuildContext context, AccessPlace place) => Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => PlaceAccessScreen(place: place)));

  @override
  State<PlaceAccessScreen> createState() => _PlaceAccessScreenState();
}

class _PlaceAccessScreenState extends State<PlaceAccessScreen> {
  List<PlaceGrant>? _grants;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final rows = await Backend.db.rpc('place_access', params: {
        'p_place_type': widget.place.type,
        'p_place_id': widget.place.id,
      }) as List;
      if (!mounted) return;
      setState(() {
        _grants = [for (final r in rows) PlaceGrant.fromRow((r as Map).cast<String, dynamic>())];
        _failed = false;
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _give() async {
    final saved = await showOrgSheet<bool>(context, _GiveAccessSheet(place: widget.place));
    if (saved == true && mounted) {
      showOrgSnack(context, 'Access given.');
      _load();
    }
  }

  Future<void> _remove(PlaceGrant g) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Remove ${g.memberName}\'s access?'),
        content: Text(
          '${g.memberName} will no longer be able to use ${g.roleName} in ${g.placeName}. '
          'The record stays in the history.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: OrgColors.brandRed),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (yes != true) return;
    try {
      await Backend.db.rpc('remove_access', params: {'p_grant_id': g.grantId});
      if (!mounted) return;
      showOrgSnack(context, 'Access removed.');
      _load();
    } catch (e) {
      if (mounted) showOrgSnack(context, _accessError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final grants = _grants;
    final here = grants?.where((g) => g.relation == 'here').toList() ?? const [];
    final above = grants?.where((g) => g.relation == 'above').toList() ?? const [];
    final inside = grants?.where((g) => g.relation == 'inside').toList() ?? const [];
    return Scaffold(
      backgroundColor: OrgColors.background,
      appBar: AppBar(
        backgroundColor: OrgColors.background,
        surfaceTintColor: Colors.transparent,
        title: const Text('Access', style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: OrgColors.brandRed,
        foregroundColor: Colors.white,
        onPressed: _give,
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: const Text('Give access'),
      ),
      body: RefreshIndicator(
        color: OrgColors.brandRed,
        onRefresh: _load,
        child: ListView(
          padding: EdgeInsets.fromLTRB(16, 4, 16, 110 + MediaQuery.paddingOf(context).bottom),
          children: [
            OrgCard(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: const BoxDecoration(shape: BoxShape.circle, gradient: OrgColors.header),
                    child: const Icon(Icons.location_on_rounded, color: Colors.white),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(widget.place.name,
                            style: const TextStyle(color: OrgColors.text, fontSize: 18, fontWeight: FontWeight.w900)),
                        Text('Access given here covers everything in this ${widget.place.kind}.',
                            style: const TextStyle(color: OrgColors.muted, fontSize: 12.5, height: 1.35)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            if (grants == null && !_failed)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 40),
                child: Center(child: CircularProgressIndicator(color: OrgColors.brandRed)),
              )
            else if (grants == null)
              OrgCard(
                onTap: _load,
                child: const EmptyHint(icon: Icons.cloud_off_rounded, message: 'Could not load access. Tap to try again.'),
              )
            else ...[
              const OrgSectionTitle('Given here'),
              const SizedBox(height: 8),
              if (here.isEmpty)
                const EmptyHint(
                  icon: Icons.person_off_outlined,
                  message: 'No one has access given at this place yet. Use "Give access" below.',
                )
              else
                for (final g in here) _GrantTile(grant: g, onRemove: g.canRemove ? () => _remove(g) : null),
              if (above.isNotEmpty) ...[
                const SizedBox(height: 14),
                const OrgSectionTitle('Covered from a bigger area'),
                const SizedBox(height: 4),
                const Text('These people also work here because their access covers this place.',
                    style: TextStyle(color: OrgColors.muted, fontSize: 12.5)),
                const SizedBox(height: 8),
                for (final g in above) _GrantTile(grant: g, showPlace: true),
              ],
              if (inside.isNotEmpty) ...[
                const SizedBox(height: 14),
                const OrgSectionTitle('Working inside'),
                const SizedBox(height: 4),
                Text('Access given at smaller places in this ${widget.place.kind}.',
                    style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
                const SizedBox(height: 8),
                for (final g in inside)
                  _GrantTile(grant: g, showPlace: true, onRemove: g.canRemove ? () => _remove(g) : null),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _GrantTile extends StatelessWidget {
  const _GrantTile({required this.grant, this.onRemove, this.showPlace = false});

  final PlaceGrant grant;
  final VoidCallback? onRemove;
  final bool showPlace;

  @override
  Widget build(BuildContext context) {
    final g = grant;
    final repo = OrgRepository.instance;
    final member = repo.knowsMember(g.memberId)
        ? repo.member(g.memberId)
        : Member(id: g.memberId, name: g.memberName, occupation: '', memberSince: 0, phoneSuffix: '••');
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: OrgCard(
        padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
        child: Row(
          children: [
            InitialsAvatar(member: member, size: 42),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(g.memberName,
                      style: const TextStyle(color: OrgColors.text, fontSize: 15, fontWeight: FontWeight.w800)),
                  Text(
                    showPlace ? '${g.roleName} · ${g.placeName}' : g.roleName,
                    style: const TextStyle(color: OrgColors.brandRed, fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                  if (g.endsAt != null || g.grantedBy != null)
                    Text(
                      [
                        if (g.endsAt != null) '${tr('Until')} ${_date(g.endsAt!)}',
                        if (g.grantedBy != null) '${tr('Given by')} ${g.grantedBy}',
                      ].join(' · '),
                      style: const TextStyle(color: OrgColors.muted, fontSize: 11.5),
                    ),
                ],
              ),
            ),
            if (onRemove != null)
              IconButton(
                tooltip: tr('Remove access'),
                onPressed: onRemove,
                icon: const Icon(Icons.remove_circle_outline_rounded, color: OrgColors.muted),
              ),
          ],
        ),
      ),
    );
  }
}

/// A role a person can be given, from the database catalogue.
class _Role {
  _Role.fromRow(Map<String, dynamic> r)
      : code = r['code'] as String,
        name = r['name'] as String,
        description = r['description'] as String? ?? '';

  final String code;
  final String name;
  final String description;
}

/// Pick a person, a role and (optionally) an end date. The place is fixed.
class _GiveAccessSheet extends StatefulWidget {
  const _GiveAccessSheet({required this.place});

  final AccessPlace place;

  @override
  State<_GiveAccessSheet> createState() => _GiveAccessSheetState();
}

class _GiveAccessSheetState extends State<_GiveAccessSheet> {
  String _query = '';
  Member? _person;
  List<_Role>? _roles;
  String? _role;
  DateTime? _until;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    Backend.db.rpc('grantable_roles', params: {
      'p_place_type': widget.place.type,
      'p_place_id': widget.place.id,
    }).then((rows) {
      if (!mounted) return;
      final roles = [for (final r in rows as List) _Role.fromRow((r as Map).cast<String, dynamic>())];
      setState(() {
        _roles = roles;
        if (roles.length == 1) _role = roles.first.code;
      });
    }).catchError((Object _) {
      if (mounted) setState(() => _roles = const []);
    });
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _until ?? now.add(const Duration(days: 90)),
      firstDate: now.add(const Duration(days: 1)),
      lastDate: now.add(const Duration(days: 365 * 3)),
    );
    if (d != null && mounted) setState(() => _until = d);
  }

  Future<void> _save() async {
    final person = _person;
    if (person == null || _role == null) return;
    setState(() => _saving = true);
    try {
      await Backend.db.rpc('give_access', params: {
        'p_member_id': person.id,
        'p_role_code': _role,
        'p_place_type': widget.place.type,
        'p_place_id': widget.place.id,
        'p_ends_at': _until == null
            ? null
            : DateTime(_until!.year, _until!.month, _until!.day, 23, 59).toUtc().toIso8601String(),
      });
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showOrgSnack(context, _accessError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final found = _query.trim().length < 2 ? const <Member>[] : repo.search(_query).members.take(6).toList();
    final roles = _roles;
    return OrgSheet(
      title: 'Give access',
      subtitle: widget.place.name,
      children: [
        const Text('1. Who', style: TextStyle(color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        if (_person != null)
          OrgCard(
            padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
            child: Row(
              children: [
                InitialsAvatar(member: _person!, size: 36),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(_person!.name,
                      style: const TextStyle(color: OrgColors.text, fontSize: 15, fontWeight: FontWeight.w800)),
                ),
                TextButton(
                  onPressed: () => setState(() => _person = null),
                  child: const Text('Change', style: TextStyle(color: OrgColors.brandRed)),
                ),
              ],
            ),
          )
        else ...[
          TextField(
            autofocus: true,
            onChanged: (v) => setState(() => _query = v),
            decoration: orgInput('Search a member by name', icon: Icons.search_rounded),
          ),
          for (final m in found)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: InitialsAvatar(member: m, size: 36),
              title: Text(m.name, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(
                [for (final s in repo.seatsOf(m.id).take(1)) s.unit.name].join(),
                style: const TextStyle(fontSize: 12),
              ),
              onTap: () => setState(() => _person = m),
            ),
          if (_query.trim().length >= 2 && found.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text('No member with that name.', style: TextStyle(color: OrgColors.muted)),
            ),
        ],
        const SizedBox(height: 16),
        const Text('2. What they can do', style: TextStyle(color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        if (roles == null)
          const Padding(
            padding: EdgeInsets.all(8),
            child: Center(child: CircularProgressIndicator(color: OrgColors.brandRed)),
          )
        else if (roles.isEmpty)
          const Text('You cannot give access at this place.', style: TextStyle(color: OrgColors.muted))
        else
          for (final r in roles)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: OrgCard(
                onTap: () => setState(() => _role = r.code),
                borderColor: _role == r.code ? OrgColors.brandRed : null,
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Icon(
                      _role == r.code ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                      color: _role == r.code ? OrgColors.brandRed : OrgColors.muted,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(r.name,
                              style: const TextStyle(color: OrgColors.text, fontSize: 14.5, fontWeight: FontWeight.w800)),
                          Text(r.description, style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
        const SizedBox(height: 8),
        const Text('3. Until (optional)', style: TextStyle(color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _pickDate,
          style: orgOutlinedButton,
          icon: const Icon(Icons.event_rounded),
          label: Text(_until == null ? 'No end date' : '${tr('Until')} ${_date(_until!)}'),
        ),
        if (_until != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => setState(() => _until = null),
              child: const Text('Remove end date', style: TextStyle(color: OrgColors.muted)),
            ),
          ),
        const SizedBox(height: 10),
        Text(
          'Covers everything in ${widget.place.name}.',
          style: const TextStyle(color: OrgColors.muted, fontSize: 12.5),
        ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: _saving || _person == null || _role == null ? null : _save,
          style: orgFilledButton,
          child: Text(_saving ? 'Saving…' : 'Give access'),
        ),
      ],
    );
  }
}
