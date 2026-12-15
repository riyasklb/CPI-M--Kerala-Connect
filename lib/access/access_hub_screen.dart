import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' hide Text;

import '../backend/backend.dart';
import '../l10n/l10n.dart';
import '../organisation/data/org_models.dart';
import '../organisation/data/org_repository.dart';
import '../organisation/org_ui.dart';
import 'place_access_screen.dart';

// One place to give and manage access: People, Places, History, and one
// "Give access" sheet. Modules (Voters now; Members, Committees, Circulars,
// News later) are roles in the database, so new ones appear here by themselves.

/// Whether the signed-in person can give any access. Drives the Access
/// shortcuts on the Party tab and Profile.
class AccessService {
  AccessService._();

  static final canGive = ValueNotifier<bool>(false);

  static Future<void> refresh() async {
    try {
      final rows = await Backend.db.rpc('my_grantable_roles') as List;
      canGive.value = rows.any((r) => (r as Map)['can_give'] == true);
    } catch (_) {
      canGive.value = false;
    }
  }

  static Future<void> open(BuildContext context, {int tab = 0}) => Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => AccessHubScreen(initialTab: tab)));
}

String accessDate(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}-${d.month.toString().padLeft(2, '0')}-${d.year}';

String _when(DateTime t) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(t.year, t.month, t.day);
  final hm = '${t.hour % 12 == 0 ? 12 : t.hour % 12}:${t.minute.toString().padLeft(2, '0')} ${t.hour < 12 ? 'AM' : 'PM'}';
  if (day == today) return '${tr('Today')} $hm';
  if (day == today.subtract(const Duration(days: 1))) return '${tr('Yesterday')} $hm';
  return accessDate(t);
}

String accessErrorText(Object e) {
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

/// Colour and icon for each module.
({Color color, IconData icon, String label}) accessModule(String module) => switch (module) {
      'voters' => (color: const Color(0xFF0F6E56), icon: Icons.how_to_vote_rounded, label: 'Voters'),
      'members' => (color: const Color(0xFF534AB7), icon: Icons.badge_rounded, label: 'Members'),
      'committees' => (color: const Color(0xFF534AB7), icon: Icons.account_tree_rounded, label: 'Committees'),
      'circulars' => (color: const Color(0xFF854F0B), icon: Icons.mark_email_unread_rounded, label: 'Circulars'),
      'news' => (color: const Color(0xFF993C1D), icon: Icons.newspaper_rounded, label: 'News'),
      _ => (color: OrgColors.muted, icon: Icons.key_rounded, label: module),
    };

/// One live grant, as the People tab sees it.
class AccessGrant {
  AccessGrant.fromRow(Map<String, dynamic> r)
      : grantId = r['grant_id'] as String,
        memberId = r['member_id'] as String,
        memberName = r['member_name'] as String,
        roleCode = r['role_code'] as String,
        roleName = r['role_name'] as String,
        module = r['module'] as String? ?? 'voters',
        placeType = r['place_type'] as String,
        placeId = r['place_id'] as String?,
        placeName = r['place_name'] as String? ?? '',
        endsAt = DateTime.tryParse(r['ends_at'] as String? ?? '')?.toLocal(),
        grantedBy = r['granted_by_name'] as String?,
        canRemove = r['can_remove'] as bool? ?? false,
        isMe = r['is_me'] as bool? ?? false;

  final String grantId;
  final String memberId;
  final String memberName;
  final String roleCode;
  final String roleName;
  final String module;
  final String placeType;
  final String? placeId;
  final String placeName;
  final DateTime? endsAt;
  final String? grantedBy;
  final bool canRemove;
  final bool isMe;
}

Member _memberFor(String id, String name) {
  final repo = OrgRepository.instance;
  return repo.knowsMember(id)
      ? repo.member(id)
      : Member(id: id, name: name, occupation: '', memberSince: 0, phoneSuffix: '••');
}

class AccessHubScreen extends StatefulWidget {
  const AccessHubScreen({super.key, this.initialTab = 0});

  final int initialTab;

  @override
  State<AccessHubScreen> createState() => _AccessHubScreenState();
}

class _AccessHubScreenState extends State<AccessHubScreen> {
  int _rev = 0;

  void _changed() {
    setState(() => _rev++);
    AccessService.refresh();
  }

  Future<void> _give({Member? person}) async {
    final saved = await GiveAccessSheet.show(context, person: person);
    if (saved == true && mounted) {
      showOrgSnack(context, 'Access given.');
      _changed();
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      initialIndex: widget.initialTab,
      child: Scaffold(
        backgroundColor: OrgColors.background,
        appBar: AppBar(
          backgroundColor: OrgColors.background,
          surfaceTintColor: Colors.transparent,
          title: const Text('Access', style: TextStyle(fontWeight: FontWeight.w800)),
          bottom: TabBar(
            labelColor: OrgColors.brandRed,
            indicatorColor: OrgColors.brandRed,
            unselectedLabelColor: OrgColors.muted,
            labelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
            tabs: [Tab(text: tr('People')), Tab(text: tr('Places')), Tab(text: tr('History'))],
          ),
        ),
        floatingActionButton: FloatingActionButton.extended(
          backgroundColor: OrgColors.brandRed,
          foregroundColor: Colors.white,
          onPressed: () => _give(),
          icon: const Icon(Icons.person_add_alt_1_rounded),
          label: const Text('Give access'),
        ),
        body: TabBarView(
          children: [
            _PeopleTab(key: ValueKey('p$_rev'), onChanged: _changed, onGive: (m) => _give(person: m)),
            _PlacesTab(key: ValueKey('pl$_rev'), onChanged: _changed),
            _HistoryTab(key: ValueKey('h$_rev')),
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ people

class _PeopleTab extends StatefulWidget {
  const _PeopleTab({super.key, required this.onChanged, required this.onGive});

  final VoidCallback onChanged;
  final ValueChanged<Member> onGive;

  @override
  State<_PeopleTab> createState() => _PeopleTabState();
}

class _PeopleTabState extends State<_PeopleTab> {
  List<AccessGrant>? _grants;
  bool _failed = false;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final rows = await Backend.db.rpc('access_people') as List;
      if (mounted) {
        setState(() {
          _grants = [for (final r in rows) AccessGrant.fromRow((r as Map).cast<String, dynamic>())];
          _failed = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final grants = _grants;
    if (grants == null) {
      return Center(
        child: _failed
            ? OrgCard(onTap: _load, child: const EmptyHint(icon: Icons.cloud_off_rounded, message: 'Could not load. Tap to try again.'))
            : const CircularProgressIndicator(color: OrgColors.brandRed),
      );
    }
    final byPerson = <String, List<AccessGrant>>{};
    for (final g in grants) {
      byPerson.putIfAbsent(g.memberId, () => []).add(g);
    }
    final q = _query.trim().toLowerCase();
    final people = byPerson.values
        .where((l) => q.isEmpty || l.first.memberName.toLowerCase().contains(q))
        .toList()
      ..sort((a, b) {
        if (a.first.isMe != b.first.isMe) return a.first.isMe ? 1 : -1;
        return a.first.memberName.compareTo(b.first.memberName);
      });
    return RefreshIndicator(
      color: OrgColors.brandRed,
      onRefresh: _load,
      child: ListView(
        padding: EdgeInsets.fromLTRB(16, 12, 16, 110 + MediaQuery.paddingOf(context).bottom),
        children: [
          TextField(
            onChanged: (v) => setState(() => _query = v),
            decoration: orgInput('Search a person', icon: Icons.search_rounded),
          ),
          const SizedBox(height: 12),
          if (people.isEmpty)
            const EmptyHint(icon: Icons.person_off_outlined, message: 'No one has access in your area yet. Use "Give access" below.')
          else
            for (final list in people)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _PersonCard(
                  grants: list,
                  onTap: () async {
                    final changed = await showOrgSheet<bool>(context, _PersonSheet(grants: list, onGive: widget.onGive));
                    if (changed == true) widget.onChanged();
                  },
                ),
              ),
        ],
      ),
    );
  }
}

class _GrantChip extends StatelessWidget {
  const _GrantChip({required this.grant});

  final AccessGrant grant;

  @override
  Widget build(BuildContext context) {
    final m = accessModule(grant.module);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: m.color.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(8)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(m.icon, size: 13, color: m.color),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              '${tr(m.label)} · ${tr(grant.roleName)} · ${grant.placeName}',
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: m.color, fontSize: 11.5, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

class _PersonCard extends StatelessWidget {
  const _PersonCard({required this.grants, required this.onTap});

  final List<AccessGrant> grants;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final g = grants.first;
    final repo = OrgRepository.instance;
    final seat = repo.knowsMember(g.memberId) ? repo.seatsOf(g.memberId).firstOrNull : null;
    return OrgCard(
      onTap: onTap,
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InitialsAvatar(member: _memberFor(g.memberId, g.memberName), size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(g.memberName,
                          style: const TextStyle(color: OrgColors.text, fontSize: 15, fontWeight: FontWeight.w800)),
                    ),
                    if (g.isMe) ...[
                      const SizedBox(width: 6),
                      const TextPill(text: 'You', color: OrgColors.info),
                    ],
                  ],
                ),
                if (seat != null)
                  Text('${seat.role.labelAt(seat.unit.level)} · ${seat.unit.name}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: OrgColors.muted, fontSize: 12)),
                const SizedBox(height: 8),
                Wrap(spacing: 6, runSpacing: 6, children: [for (final x in grants) _GrantChip(grant: x)]),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
        ],
      ),
    );
  }
}

/// One person: each grant, with remove where allowed, and "Give more access".
class _PersonSheet extends StatefulWidget {
  const _PersonSheet({required this.grants, required this.onGive});

  final List<AccessGrant> grants;
  final ValueChanged<Member> onGive;

  @override
  State<_PersonSheet> createState() => _PersonSheetState();
}

class _PersonSheetState extends State<_PersonSheet> {
  late final List<AccessGrant> _grants = [...widget.grants];
  bool _changed = false;

  Future<void> _remove(AccessGrant g) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Remove ${g.memberName}\'s access?'),
        content: Text('${g.memberName} will no longer be able to use ${g.roleName} in ${g.placeName}. '
            'The record stays in the history.'),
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
      setState(() {
        _grants.remove(g);
        _changed = true;
      });
      showOrgSnack(context, 'Access removed.');
      if (_grants.isEmpty) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) showOrgSnack(context, accessErrorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final first = widget.grants.first;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_changed);
      },
      child: OrgSheet(
        title: first.memberName,
        subtitle: first.isMe ? tr('What you can do') : tr('What they can do'),
        children: [
          for (final g in _grants)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: OrgCard(
                padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
                child: Row(
                  children: [
                    Icon(accessModule(g.module).icon, color: accessModule(g.module).color),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(g.roleName,
                              style: const TextStyle(color: OrgColors.text, fontSize: 14.5, fontWeight: FontWeight.w800)),
                          Text('${g.placeName} ${tr('and everything in it')}',
                              style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
                          Text(
                            [
                              if (g.endsAt != null) '${tr('Until')} ${accessDate(g.endsAt!)}',
                              g.grantedBy == null ? tr('Set up by the app team') : '${tr('Given by')} ${g.grantedBy}',
                            ].join(' · '),
                            style: const TextStyle(color: OrgColors.muted, fontSize: 11.5),
                          ),
                        ],
                      ),
                    ),
                    if (g.canRemove)
                      IconButton(
                        tooltip: tr('Remove access'),
                        onPressed: () => _remove(g),
                        icon: const Icon(Icons.remove_circle_outline_rounded, color: OrgColors.muted),
                      ),
                  ],
                ),
              ),
            ),
          if (!first.isMe) ...[
            const SizedBox(height: 6),
            OutlinedButton.icon(
              onPressed: () {
                Navigator.of(context).pop(_changed);
                widget.onGive(_memberFor(first.memberId, first.memberName));
              },
              style: orgOutlinedButton,
              icon: const Icon(Icons.add_rounded),
              label: Text('Give ${first.memberName} more access'),
            ),
          ],
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ places

class _ManagedPlace {
  _ManagedPlace.fromRow(Map<String, dynamic> r)
      : type = r['place_type'] as String,
        id = r['place_id'] as String,
        name = r['place_name'] as String,
        detail = r['detail'] as String? ?? '';

  final String type;
  final String id;
  final String name;
  final String detail;

  AccessPlace get place =>
      type == 'local_body' ? AccessPlace.localBody(id, name) : AccessPlace.constituency(id, name);
}

Future<List<_ManagedPlace>> _managedPlaces({String? role}) async {
  // The server sends at most 1,000 rows at a time; the State office has more.
  const step = 1000;
  final out = <_ManagedPlace>[];
  while (true) {
    final rows = await Backend.db
        .rpc('my_manageable_places', params: {'p_role': role})
        .order('place_type', ascending: true)
        .order('place_name', ascending: true)
        .order('place_id', ascending: true)
        .range(out.length, out.length + step - 1) as List;
    out.addAll([for (final r in rows) _ManagedPlace.fromRow((r as Map).cast<String, dynamic>())]);
    if (rows.length < step) return out;
  }
}

class _PlacesTab extends StatefulWidget {
  const _PlacesTab({super.key, required this.onChanged});

  final VoidCallback onChanged;

  @override
  State<_PlacesTab> createState() => _PlacesTabState();
}

class _PlacesTabState extends State<_PlacesTab> {
  List<_ManagedPlace>? _places;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _managedPlaces().then((p) {
      if (mounted) setState(() => _places = p);
    }).catchError((Object _) {
      if (mounted) setState(() => _places = const []);
    });
  }

  @override
  Widget build(BuildContext context) {
    final places = _places;
    if (places == null) return const SkeletonList(padding: EdgeInsets.all(16));
    final q = _query.trim().toLowerCase();
    final matching = places.where((p) => q.isEmpty || p.name.toLowerCase().contains(q)).toList();
    final shown = matching.take(50).toList();
    return ListView(
      padding: EdgeInsets.fromLTRB(16, 12, 16, 110 + MediaQuery.paddingOf(context).bottom),
      children: [
        if (places.length > 8) ...[
          TextField(
            onChanged: (v) => setState(() => _query = v),
            decoration: orgInput('Find a constituency or panchayat', icon: Icons.search_rounded),
          ),
          const SizedBox(height: 12),
        ],
        const Text('Places where you can give access. Tap one to see who works there.',
            style: TextStyle(color: OrgColors.muted, fontSize: 12.5)),
        const SizedBox(height: 10),
        if (shown.isEmpty)
          const EmptyHint(icon: Icons.location_off_outlined, message: 'No places match.')
        else
          for (final p in shown)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: OrgCard(
                onTap: () async {
                  await PlaceAccessScreen.open(context, p.place);
                  widget.onChanged();
                },
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: OrgColors.brandRed.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        p.type == 'local_body' ? Icons.holiday_village_rounded : Icons.how_to_vote_rounded,
                        color: OrgColors.brandRed,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(p.name,
                              style: const TextStyle(color: OrgColors.text, fontSize: 15, fontWeight: FontWeight.w800)),
                          Text(p.detail, style: const TextStyle(color: OrgColors.muted, fontSize: 12)),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
                  ],
                ),
              ),
            ),
        if (matching.length > shown.length)
          const Text('More places match. Type more of the name to find one.',
              style: TextStyle(color: OrgColors.muted, fontSize: 12.5)),
      ],
    );
  }
}

// ----------------------------------------------------------------- history

class _HistoryTab extends StatefulWidget {
  const _HistoryTab({super.key});

  @override
  State<_HistoryTab> createState() => _HistoryTabState();
}

class _HistoryTabState extends State<_HistoryTab> {
  List<Map<String, dynamic>>? _rows;

  @override
  void initState() {
    super.initState();
    Backend.db.rpc('access_history', params: {'p_limit': 80}).then((rows) {
      if (mounted) setState(() => _rows = [for (final r in rows as List) (r as Map).cast<String, dynamic>()]);
    }).catchError((Object _) {
      if (mounted) setState(() => _rows = const []);
    });
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    if (rows == null) return const SkeletonList(padding: EdgeInsets.all(16));
    if (rows.isEmpty) {
      return const EmptyHint(icon: Icons.history_rounded, message: 'Access given or removed in your area shows here.');
    }
    return ListView.separated(
      padding: EdgeInsets.fromLTRB(16, 12, 16, 110 + MediaQuery.paddingOf(context).bottom),
      itemCount: rows.length,
      separatorBuilder: (_, __) => const Divider(height: 1, color: OrgColors.line),
      itemBuilder: (context, i) {
        final r = rows[i];
        final given = r['action'] == 'given';
        final by = r['by_name'] as String? ?? tr('The app team');
        final at = DateTime.tryParse(r['happened_at'] as String? ?? '')?.toLocal();
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: (given ? OrgColors.success : OrgColors.muted).withValues(alpha: 0.12),
                ),
                child: Icon(given ? Icons.add_rounded : Icons.remove_rounded,
                    size: 18, color: given ? OrgColors.success : OrgColors.muted),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      given
                          ? '$by gave ${r['member_name']} ${r['role_name']} at ${r['place_name']}'
                          : '$by removed ${r['member_name']}\'s ${r['role_name']} at ${r['place_name']}',
                      style: const TextStyle(color: OrgColors.text, fontSize: 13.5, height: 1.35),
                    ),
                    if (at != null)
                      Text(_when(at), style: const TextStyle(color: OrgColors.muted, fontSize: 11.5)),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// -------------------------------------------------------------- give sheet

class _RoleOption {
  _RoleOption.fromRow(Map<String, dynamic> r)
      : code = r['code'] as String,
        name = r['name'] as String,
        description = r['description'] as String? ?? '',
        module = r['module'] as String? ?? 'voters',
        canGive = r['can_give'] as bool? ?? false;

  final String code;
  final String name;
  final String description;
  final String module;
  final bool canGive;
}

/// Who → What → Where → Until. Used from the Access screen, a person, or a
/// place (then [place] is filled in).
class GiveAccessSheet extends StatefulWidget {
  const GiveAccessSheet({super.key, this.person, this.place});

  final Member? person;
  final AccessPlace? place;

  static Future<bool?> show(BuildContext context, {Member? person, AccessPlace? place}) =>
      showOrgSheet<bool>(context, GiveAccessSheet(person: person, place: place));

  @override
  State<GiveAccessSheet> createState() => _GiveAccessSheetState();
}

class _GiveAccessSheetState extends State<GiveAccessSheet> {
  late Member? _person = widget.person;
  String _query = '';
  List<_RoleOption>? _roles;
  String? _module;
  String? _role;
  List<_ManagedPlace>? _places;
  String? _placeId;
  DateTime? _until;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    Backend.db.rpc('my_grantable_roles').then((rows) {
      if (!mounted) return;
      final roles = [for (final r in rows as List) _RoleOption.fromRow((r as Map).cast<String, dynamic>())];
      setState(() {
        _roles = roles;
        _module = roles.where((r) => r.canGive).firstOrNull?.module ?? roles.firstOrNull?.module;
        final givable = roles.where((r) => r.canGive && r.module == _module).toList();
        if (givable.length == 1) _pickRole(givable.first.code);
      });
    }).catchError((Object _) {
      if (mounted) setState(() => _roles = const []);
    });
  }

  void _pickRole(String code) {
    setState(() {
      _role = code;
      _places = null;
      _placeId = null;
    });
    _managedPlaces(role: code).then((p) {
      if (!mounted || _role != code) return;
      setState(() {
        _places = p;
        final want = widget.place?.id;
        if (want != null && p.any((x) => x.id == want)) {
          _placeId = want;
        } else if (p.length == 1) {
          _placeId = p.first.id;
        }
      });
    }).catchError((Object _) {
      if (mounted) setState(() => _places = const []);
    });
  }

  static const int _fewPlaces = 12;
  String _placeQuery = '';

  /// The chosen place first, then what the search finds, a few at a time.
  List<_ManagedPlace> _placesShown(List<_ManagedPlace> all) {
    if (all.length <= _fewPlaces) return all;
    final q = _placeQuery.trim().toLowerCase();
    return [
      ...all.where((p) => p.id == _placeId),
      ...all.where((p) => p.id != _placeId && (q.isEmpty || p.name.toLowerCase().contains(q))).take(_fewPlaces),
    ];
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
    final place = _places?.where((p) => p.id == _placeId).firstOrNull;
    if (person == null || _role == null || place == null) return;
    setState(() => _saving = true);
    try {
      await Backend.db.rpc('give_access', params: {
        'p_member_id': person.id,
        'p_role_code': _role,
        'p_place_type': place.type,
        'p_place_id': place.id,
        'p_ends_at': _until == null
            ? null
            : DateTime(_until!.year, _until!.month, _until!.day, 23, 59).toUtc().toIso8601String(),
      });
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showOrgSnack(context, accessErrorText(e));
    }
  }

  Widget _step(String text) => Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 8),
        child: Text(text, style: const TextStyle(color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w800)),
      );

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final found = _query.trim().length < 2 ? const <Member>[] : repo.search(_query).members.take(6).toList();
    final roles = _roles;
    final modules = <String>{for (final r in roles ?? const <_RoleOption>[]) r.module}.toList();
    final places = _places;
    return OrgSheet(
      title: 'Give access',
      subtitle: widget.place?.name,
      children: [
        _step('1. Who'),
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
            onChanged: (v) => setState(() => _query = v),
            decoration: orgInput('Search a member by name', icon: Icons.search_rounded),
          ),
          for (final m in found)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: InitialsAvatar(member: m, size: 36),
              title: Text(m.name, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text([for (final s in repo.seatsOf(m.id).take(1)) s.unit.name].join(),
                  style: const TextStyle(fontSize: 12)),
              onTap: () => setState(() => _person = m),
            ),
          if (_query.trim().length >= 2 && found.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text('No member with that name.', style: TextStyle(color: OrgColors.muted)),
            ),
        ],
        _step('2. What they can do'),
        if (roles == null)
          const SkeletonList(count: 3)
        else ...[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final m in modules)
                ChoiceChip(
                  label: Text(accessModule(m).label),
                  selected: _module == m,
                  onSelected: (_) => setState(() {
                    _module = m;
                    _role = null;
                    _places = null;
                    _placeId = null;
                  }),
                ),
            ],
          ),
          const SizedBox(height: 10),
          for (final r in roles.where((r) => r.module == _module))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Opacity(
                opacity: r.canGive ? 1 : 0.55,
                child: OrgCard(
                  onTap: r.canGive ? () => _pickRole(r.code) : null,
                  borderColor: _role == r.code ? OrgColors.brandRed : null,
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      Icon(
                        !r.canGive
                            ? Icons.lock_outline_rounded
                            : _role == r.code
                                ? Icons.radio_button_checked_rounded
                                : Icons.radio_button_off_rounded,
                        color: _role == r.code ? OrgColors.brandRed : OrgColors.muted,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(r.name,
                                style: const TextStyle(color: OrgColors.text, fontSize: 14.5, fontWeight: FontWeight.w800)),
                            Text(
                              r.canGive ? r.description : tr('You cannot give this. Someone above you can.'),
                              style: const TextStyle(color: OrgColors.muted, fontSize: 12.5),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
        if (_role != null) ...[
          _step('3. Where'),
          if (places == null)
            const SkeletonList(count: 3)
          else if (places.isEmpty)
            const Text('There is no place where you can give this.', style: TextStyle(color: OrgColors.muted))
          else ...[
            if (places.length > _fewPlaces)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: TextField(
                  onChanged: (v) => setState(() => _placeQuery = v),
                  decoration: orgInput('Find a constituency or panchayat', icon: Icons.search_rounded),
                ),
              ),
            for (final p in _placesShown(places))
              RadioListTile<String>(
                contentPadding: EdgeInsets.zero,
                dense: true,
                value: p.id,
                groupValue: _placeId,
                activeColor: OrgColors.brandRed,
                onChanged: (v) => setState(() => _placeId = v),
                title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text('${tr(p.detail)} · ${tr('and everything in it')}', style: const TextStyle(fontSize: 12)),
              ),
          ],
          _step('4. Until (optional)'),
          OutlinedButton.icon(
            onPressed: _pickDate,
            style: orgOutlinedButton,
            icon: const Icon(Icons.event_rounded),
            label: Text(_until == null ? 'No end date' : '${tr('Until')} ${accessDate(_until!)}'),
          ),
          if (_until != null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => setState(() => _until = null),
                child: const Text('Remove end date', style: TextStyle(color: OrgColors.muted)),
              ),
            ),
        ],
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _saving || _person == null || _role == null || _placeId == null ? null : _save,
          style: orgFilledButton,
          child: Text(_saving ? 'Saving…' : 'Give access'),
        ),
      ],
    );
  }
}
