import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;

import '../../backend/backend.dart';
import '../../l10n/l10n.dart';
import '../../organisation/data/org_models.dart';
import '../../organisation/data/org_repository.dart';
import '../../organisation/data/org_session.dart';
import '../../organisation/org_ui.dart';
import '../../organisation/utils/org_format.dart';
import '../../organisation/widgets/top_toast.dart';
import '../geo_repository.dart';
import '../geo_ui.dart';

// Voter admins: members a secretary chooses to look after the voters of one
// or more of their branches. They see and update those voters only; they do
// not link houses, upload rolls or choose others. It lasts until a secretary
// changes it. The database checks all of this again.

/// One member looking after one branch (or who used to).
class VoterAdminRow {
  VoterAdminRow.fromRow(Map<String, dynamic> r)
      : memberId = r['member_id'] as String,
        memberName = r['member_name'] as String? ?? '',
        branchId = r['branch_id'] as String,
        branchName = r['branch_name'] as String? ?? '',
        givenBy = r['given_by'] as String?,
        givenAt = DateTime.parse(r['given_at'] as String).toLocal(),
        removedBy = r['removed_by'] as String?,
        removedAt = DateTime.tryParse(r['removed_at'] as String? ?? '')?.toLocal(),
        updated = (r['updated'] as num?)?.toInt() ?? 0,
        lastUpdate = DateTime.tryParse(r['last_update'] as String? ?? '')?.toLocal();

  final String memberId;
  final String memberName;
  final String branchId;
  final String branchName;
  final String? givenBy;
  final DateTime givenAt;
  final String? removedBy;
  final DateTime? removedAt;

  /// Voters of this branch whose latest update is theirs.
  final int updated;
  final DateTime? lastUpdate;

  static Future<List<VoterAdminRow>> load({bool past = false}) async {
    final rows = await Backend.db.rpc('voter_admins', params: {'p_past': past}) as List;
    return [for (final r in rows) VoterAdminRow.fromRow((r as Map).cast<String, dynamic>())];
  }

  /// The member's branches from now on, among this secretary's own. Empty: none.
  static Future<void> save(String memberId, List<String> branchIds) =>
      Backend.db.rpc('voter_admin_set', params: {'p_member_id': memberId, 'p_branch_ids': branchIds});
}

/// The committees the signed-in person is secretary of.
List<OrgUnit> _myUnits() => [
      for (final s in OrgRepository.instance.seatsOf(OrgSession.instance.memberId ?? ''))
        if (s.role == CommitteeRole.secretary) s.unit,
    ];

/// Every branch under those committees.
List<OrgUnit> _myBranches() {
  final repo = OrgRepository.instance;
  final by = <String, OrgUnit>{
    for (final u in _myUnits())
      for (final b in repo.subtreeOf(u.id))
        if (b.level == OrgLevel.branch) b.id: b,
  };
  return by.values.toList()..sort((a, b) => a.name.compareTo(b.name));
}

class VoterAdminsCard extends StatelessWidget {
  const VoterAdminsCard({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => OrgCard(
        onTap: onTap,
        child: const Row(
          children: [
            Icon(Icons.manage_accounts_rounded, color: OrgColors.brandRed),
            SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Voter admins',
                      style: TextStyle(color: OrgColors.text, fontSize: 15.5, fontWeight: FontWeight.w800)),
                  Text('Choose members to look after the voters of your branches',
                      style: TextStyle(color: OrgColors.muted, fontSize: 12.5)),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
          ],
        ),
      );
}

/// Shown to a voter admin on the Voters tab: what they were given, by whom.
class MyVoterAdminNote extends StatelessWidget {
  const MyVoterAdminNote({super.key, required this.branches});

  final List<AdminBranch> branches;

  @override
  Widget build(BuildContext context) {
    final givers = {for (final b in branches) if (b.givenBy != null) b.givenBy!}.join(', ');
    return OrgCard(
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.verified_user_rounded, color: OrgColors.brandRed, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('You are a voter admin',
                    style: TextStyle(color: OrgColors.text, fontSize: 14.5, fontWeight: FontWeight.w800)),
                const SizedBox(height: 2),
                Text([for (final b in branches) tr(b.name)].join(' · '),
                    style: const TextStyle(color: OrgColors.text, fontSize: 13)),
                if (givers.isNotEmpty)
                  Text('Given by $givers', style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
                const SizedBox(height: 6),
                const Text('You can see and update the voters of these houses. Keep what you see private.',
                    style: TextStyle(color: OrgColors.muted, fontSize: 12.5, height: 1.35)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class VoterAdminsScreen extends StatefulWidget {
  const VoterAdminsScreen({super.key});

  @override
  State<VoterAdminsScreen> createState() => _VoterAdminsScreenState();
}

class _VoterAdminsScreenState extends State<VoterAdminsScreen> {
  List<VoterAdminRow>? _now;
  List<VoterAdminRow> _past = const [];
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await Future.wait([VoterAdminRow.load(), VoterAdminRow.load(past: true)]);
      if (!mounted) return;
      setState(() {
        _now = r[0];
        _past = r[1];
        _failed = false;
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  List<String> _branchesOf(String memberId) =>
      [for (final a in _now ?? const <VoterAdminRow>[]) if (a.memberId == memberId) a.branchId];

  Future<void> _add() async {
    final picked = await showOrgSheet<Member>(context, _MemberSheet(current: {
      for (final a in _now ?? const <VoterAdminRow>[]) a.memberId,
    }));
    if (picked != null && mounted) await _edit(picked.id, picked.name);
  }

  Future<void> _edit(String memberId, String name) async {
    final before = _branchesOf(memberId);
    final want = await showOrgSheet<List<String>>(
        context, _BranchSheet(name: name, branches: _myBranches(), chosen: before));
    if (want == null || !mounted) return;
    try {
      await VoterAdminRow.save(memberId, want);
      if (!mounted) return;
      showOrgSnack(
        context,
        want.isEmpty
            ? 'Removed. They can no longer open these voters.'
            : before.isEmpty
                ? 'Voter admin added. They have been told.'
                : 'Saved.',
        kind: ToastKind.success,
      );
    } catch (e) {
      if (mounted) showOrgSnack(context, geoErrorText(e), kind: ToastKind.error);
    }
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final now = _now;
    final people = <String, List<VoterAdminRow>>{};
    for (final a in now ?? const <VoterAdminRow>[]) {
      people.putIfAbsent(a.memberId, () => []).add(a);
    }
    return GeoPage(
      title: 'Voter admins',
      action: now == null
          ? null
          : FloatingActionButton.extended(
              onPressed: _add,
              backgroundColor: OrgColors.brandRed,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.person_add_alt_1_rounded),
              label: const Text('Add voter admin'),
            ),
      children: [
        const GeoNote(
          'A voter admin can see and update the voters of the branches you choose. They cannot link houses, '
          'upload rolls or choose other admins. It lasts until you change it.',
        ),
        const SizedBox(height: 8),
        if (now == null && !_failed)
          const SkeletonList(count: 3)
        else if (now == null)
          OrgCard(
            onTap: _load,
            child: const EmptyHint(icon: Icons.cloud_off_rounded, message: 'Could not load. Tap to try again.'),
          )
        else if (people.isEmpty)
          const OrgCard(
            child: EmptyHint(
              icon: Icons.manage_accounts_outlined,
              message: 'No voter admins yet. Add a member who will do house visits.',
            ),
          )
        else
          for (final rows in people.values)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _AdminCard(rows: rows, onTap: () => _edit(rows.first.memberId, rows.first.memberName)),
            ),
        if (_past.isNotEmpty) ...[
          const SizedBox(height: 14),
          const OrgSectionTitle('Removed before'),
          const SizedBox(height: 8),
          for (final a in _past)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  m.Text('${a.memberName} · ${tr(a.branchName)}',
                      style: const TextStyle(color: OrgColors.text, fontSize: 13.5, fontWeight: FontWeight.w600)),
                  m.Text(
                    [
                      '${formatDayMonth(a.givenAt)} – ${formatDayMonth(a.removedAt ?? a.givenAt)}',
                      if (a.removedBy != null) tr('Removed by ${a.removedBy}'),
                    ].join(' · '),
                    style: const TextStyle(color: OrgColors.muted, fontSize: 12),
                  ),
                ],
              ),
            ),
        ],
      ],
    );
  }
}

class _AdminCard extends StatelessWidget {
  const _AdminCard({required this.rows, required this.onTap});

  final List<VoterAdminRow> rows;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final a = rows.first;
    final updated = rows.fold(0, (n, r) => n + r.updated);
    final last = [for (final r in rows) if (r.lastUpdate != null) r.lastUpdate!]..sort();
    return OrgCard(
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Avatar(memberId: a.memberId, name: a.memberName),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                m.Text(a.memberName,
                    style: const TextStyle(color: OrgColors.text, fontSize: 15, fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final r in rows)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                        decoration: BoxDecoration(
                          color: OrgColors.brandRed.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(r.branchName,
                            style: const TextStyle(
                                color: OrgColors.brandRed, fontSize: 12, fontWeight: FontWeight.w700)),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                m.Text(
                  [
                    if (updated == 0)
                      tr('No voters updated yet')
                    else ...[
                      tr(updated == 1 ? '1 voter updated' : '$updated voters updated'),
                      if (last.isNotEmpty) tr('Last on ${formatDayMonth(last.last)}'),
                    ],
                  ].join(' · '),
                  style: const TextStyle(color: OrgColors.text, fontSize: 12.5),
                ),
                m.Text(
                  [
                    if (a.givenBy != null) tr('Given by ${a.givenBy}'),
                    formatDayMonth(a.givenAt),
                  ].join(' · '),
                  style: const TextStyle(color: OrgColors.muted, fontSize: 12),
                ),
              ],
            ),
          ),
          const Icon(Icons.edit_rounded, color: OrgColors.muted, size: 19),
        ],
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.memberId, required this.name});

  final String memberId;
  final String name;

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    return InitialsAvatar(
      member: repo.hasMember(memberId)
          ? repo.member(memberId)
          : Member(id: memberId, name: name, occupation: '', memberSince: 0, phoneSuffix: ''),
    );
  }
}

/// Pick a member of the secretary's own area.
class _MemberSheet extends StatefulWidget {
  const _MemberSheet({required this.current});

  /// Already voter admins.
  final Set<String> current;

  @override
  State<_MemberSheet> createState() => _MemberSheetState();
}

class _MemberSheetState extends State<_MemberSheet> {
  static const int _most = 40;

  late final List<Member> _all = _members();
  String _q = '';

  List<Member> _members() {
    final repo = OrgRepository.instance;
    final me = OrgSession.instance.memberId;
    final by = <String, Member>{};
    for (final u in _myUnits()) {
      for (final mb in repo.membersHomedWithin(u.id, activeOnly: true)) {
        by[mb.id] = mb;
      }
      for (final below in repo.subtreeOf(u.id)) {
        for (final s in below.seats) {
          if (repo.hasMember(s.memberId) && repo.member(s.memberId).isActive) by[s.memberId] = repo.member(s.memberId);
        }
      }
    }
    by.remove(me);
    String key(Member m) => m.name.replaceFirst(RegExp(r'^([A-Z]\.\s*)+'), '');
    return by.values.toList()..sort((a, b) => key(a).compareTo(key(b)));
  }

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final q = _q.toLowerCase();
    final found = [for (final x in _all) if (q.isEmpty || x.name.toLowerCase().contains(q)) x];
    return OrgSheet(
      title: 'Choose a member',
      subtitle: 'Next you choose their branches',
      children: [
        TextField(
          onChanged: (v) => setState(() => _q = v.trim()),
          decoration: orgInput('Search members', icon: Icons.search_rounded),
        ),
        const SizedBox(height: 6),
        for (final x in found.take(_most))
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            leading: InitialsAvatar(member: x),
            title: m.Text(x.name, style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: m.Text([
              if (x.homeBranchId != null && repo.hasUnit(x.homeBranchId!))
                tr(repo.unit(x.homeBranchId!).name)
              else if (repo.seatsOf(x.id).isNotEmpty)
                tr(repo.seatsOf(x.id).first.unit.name),
              if (widget.current.contains(x.id)) tr('Voter admin'),
            ].join(' · ')),
            onTap: () => Navigator.of(context).pop(x),
          ),
        if (found.length > _most)
          const Padding(
            padding: EdgeInsets.all(12),
            child: Text('Type a name to see more members.', style: TextStyle(color: OrgColors.muted, fontSize: 12.5)),
          ),
        if (found.isEmpty)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text('No member found.', style: TextStyle(color: OrgColors.muted)),
          ),
      ],
    );
  }
}

/// Tick the branches this member looks after. Returns the ticked ones;
/// empty means remove.
class _BranchSheet extends StatefulWidget {
  const _BranchSheet({required this.name, required this.branches, required this.chosen});

  final String name;
  final List<OrgUnit> branches;
  final List<String> chosen;

  @override
  State<_BranchSheet> createState() => _BranchSheetState();
}

class _BranchSheetState extends State<_BranchSheet> {
  late final Set<String> _on = {
    ...widget.chosen,
    // A branch secretary has only one to give.
    if (widget.chosen.isEmpty && widget.branches.length == 1) widget.branches.first.id,
  };
  String _q = '';

  bool get _changed => _on.length != widget.chosen.length || !_on.containsAll(widget.chosen);

  Future<void> _remove() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Remove this voter admin?'),
        content: const Text('They will no longer be able to open these voters. What they updated stays.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            style: TextButton.styleFrom(foregroundColor: OrgColors.brandRed),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (yes == true && mounted) Navigator.of(context).pop(const <String>[]);
  }

  @override
  Widget build(BuildContext context) {
    final q = _q.toLowerCase();
    final repo = OrgRepository.instance;
    final shown = [
      // The ticked ones stay in view while searching.
      for (final b in widget.branches)
        if (q.isEmpty || _on.contains(b.id) || b.name.toLowerCase().contains(q)) b,
    ];
    return OrgSheet(
      title: 'Which branches?',
      subtitle: widget.name,
      children: [
        if (widget.branches.length > 8) ...[
          TextField(
            onChanged: (v) => setState(() => _q = v.trim()),
            decoration: orgInput('Find a branch', icon: Icons.search_rounded),
          ),
          const SizedBox(height: 6),
        ],
        for (final b in shown.take(60))
          CheckboxListTile(
            value: _on.contains(b.id),
            onChanged: (v) => setState(() => v == true ? _on.add(b.id) : _on.remove(b.id)),
            activeColor: OrgColors.brandRed,
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            title: Text(b.name, style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: b.parentId != null && repo.hasUnit(b.parentId!) ? Text(repo.unit(b.parentId!).name) : null,
          ),
        if (shown.isEmpty)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text('No branches match.', style: TextStyle(color: OrgColors.muted)),
          ),
        const SizedBox(height: 14),
        FilledButton(
          style: orgFilledButton,
          onPressed: _on.isEmpty || !_changed ? null : () => Navigator.of(context).pop(_on.toList()),
          child: const Text('Save'),
        ),
        if (widget.chosen.isNotEmpty) ...[
          const SizedBox(height: 8),
          TextButton(
            onPressed: _remove,
            style: TextButton.styleFrom(foregroundColor: OrgColors.brandRed),
            child: const Text('Remove voter admin'),
          ),
        ],
      ],
    );
  }
}
