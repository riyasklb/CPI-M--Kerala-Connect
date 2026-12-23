import 'dart:async';

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../backend/backend.dart';
import '../../home/page_bar.dart';
import '../../home/party_style.dart';
import '../../l10n/l10n.dart';
import '../../organisation/data/org_models.dart';
import '../../organisation/data/org_repository.dart';
import '../../organisation/data/org_session.dart';
import '../../organisation/org_ui.dart';
import '../../organisation/utils/org_format.dart' show formatDate, formatIndian;
import '../../organisation/widgets/top_toast.dart' show ToastKind;
import '../geo_repository.dart';
import 'voter_dashboard_screen.dart' show VoterDashboardScreen;
import 'voter_data.dart' show VoterScope;
import 'voter_demo.dart' show voterRpc;

// The few people who work on voters (voters plan, step 1):
// * the branch secretary chooses ONE voter admin from the branch;
// * the branch secretary chooses one booth secretary for each booth the branch
//   picked (a shared booth: the branch that picked it first);
// * the booth secretary chooses ONE voter admin for the booth.
// Nobody else gives voter access.
// The database checks the same rules.

/// Runs a change with a "Saving…" wait; shows the database's own message
/// when it says no. True when saved.
Future<bool> _save(BuildContext context, Future<void> Function() action, String done) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  unawaited(showDialog<void>(
    context: context,
    barrierDismissible: false,
    useRootNavigator: true,
    builder: (_) => const PopScope(
      canPop: false,
      child: Center(
        child: Card(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Pal.red)),
                SizedBox(width: 14),
                Text('Saving…', style: TextStyle(fontWeight: FontWeight.w600)),
              ],
            ),
          ),
        ),
      ),
    ),
  ));
  try {
    await action();
    navigator.pop();
    if (context.mounted) showOrgSnack(context, done, kind: ToastKind.success);
    unawaited(GeoRepository.instance.load().catchError((Object _) {}));
    return true;
  } catch (e) {
    navigator.pop();
    final msg = e is PostgrestException && e.message.isNotEmpty ? e.message : 'Please try again.';
    if (context.mounted) showOrgSnack(context, msg, kind: ToastKind.error, title: 'Not saved');
    return false;
  }
}

/// Pick one active member from [people]; [current] is shown first as chosen.
Future<Member?> _pickMember(BuildContext context, String title, String? subtitle, List<Member> people) {
  return showOrgSheet<Member>(context, _MemberPicker(title: title, subtitle: subtitle, people: people));
}

class _MemberPicker extends StatefulWidget {
  const _MemberPicker({required this.title, required this.subtitle, required this.people});

  final String title;
  final String? subtitle;
  final List<Member> people;

  @override
  State<_MemberPicker> createState() => _MemberPickerState();
}

class _MemberPickerState extends State<_MemberPicker> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final q = _q.trim().toLowerCase();
    final shown = [
      for (final p in widget.people)
        if (q.isEmpty || p.name.toLowerCase().contains(q) || p.phone.contains(q)) p,
    ];
    return OrgSheet(
      title: widget.title,
      subtitle: widget.subtitle,
      children: [
        if (widget.people.length > 6) ...[
          TextField(
            autocorrect: false,
            onChanged: (v) => setState(() => _q = v),
            decoration: InputDecoration(
              hintText: tr('Name or phone'),
              prefixIcon: const Icon(Icons.search_rounded),
              isDense: true,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
          const SizedBox(height: 8),
        ],
        if (shown.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Text('No one found.', textAlign: TextAlign.center, style: TextStyle(color: Pal.muted)),
          ),
        for (final p in shown.take(60))
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: InitialsAvatar(member: p, size: 38),
            title: m.Text(p.name, style: const TextStyle(fontWeight: FontWeight.w600, color: Pal.ink)),
            subtitle: p.memberSince > 0 ? Text('${tr('Member since')} ${p.memberSince}') : null,
            trailing: const Icon(Icons.chevron_right_rounded, color: Pal.muted),
            onTap: () => Navigator.of(context).pop(p),
          ),
      ],
    );
  }
}

List<Member> _activeWithin(String unitId, {Set<String> leaveOut = const {}}) {
  final me = OrgSession.instance.memberId;
  return [
    for (final p in OrgRepository.instance.peopleWithin(unitId))
      if (p.isActive && p.id != me && !leaveOut.contains(p.id)) p,
  ]..sort((a, b) => a.name.compareTo(b.name));
}

Widget _loading() => const Padding(
      padding: EdgeInsets.only(top: 60),
      child: Center(child: CircularProgressIndicator(color: Pal.red)),
    );

Widget _failed(VoidCallback retry) => PaperCard(
      onTap: retry,
      child: const EmptyHint(icon: Icons.cloud_off_rounded, message: 'Could not load. Tap to try again.'),
    );

// ======================================================================
// Voter admin: one member of the branch works on its voters with the secretary.

void openVoterAdmin(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const VoterAdminScreen()));

class _AdminRow {
  _AdminRow(Map<String, dynamic> r)
      : branchId = r['branch_id'] as String,
        branchName = r['branch_name'] as String? ?? '',
        grantId = r['grant_id'] as String?,
        memberId = r['member_id'] as String?,
        memberName = r['member_name'] as String?,
        since = r['since'] == null ? null : DateTime.parse('${r['since']}').toLocal(),
        updated = (r['updated'] as num?)?.toInt() ?? 0;

  final String branchId;
  final String branchName;
  final String? grantId;
  final String? memberId;
  final String? memberName;
  final DateTime? since;
  final int updated;
}

class VoterAdminScreen extends StatefulWidget {
  const VoterAdminScreen({super.key});

  @override
  State<VoterAdminScreen> createState() => _VoterAdminScreenState();
}

class _VoterAdminScreenState extends State<VoterAdminScreen> {
  List<_AdminRow>? _rows;
  bool _failedLoad = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final rows = await voterRpc('branch_voter_admin_list') as List;
      if (mounted) {
        setState(() {
          _rows = [for (final r in rows) _AdminRow(Map<String, dynamic>.from(r as Map))];
          _failedLoad = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _failedLoad = true);
    }
  }

  Future<void> _choose(_AdminRow b) async {
    final people = _activeWithin(b.branchId, leaveOut: {if (b.memberId != null) b.memberId!});
    final p = await _pickMember(
      context,
      tr('Choose the voter admin'),
      b.memberName == null ? tr(b.branchName) : '${tr('This ends the access of')} ${b.memberName}',
      people,
    );
    if (p == null || !mounted) return;
    final ok = await _save(
      context,
      () => voterRpc('access_give', params: {
        'p_member': p.id,
        'p_job': 'branch_voter',
        'p_places': [b.branchId],
      }),
      '${p.name} ${tr('is now the voter admin')}',
    );
    if (ok) _load();
  }

  Future<void> _remove(_AdminRow b) async {
    if (b.grantId == null) return;
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('${tr('Remove')} ${b.memberName}?'),
        content: const Text('Their updates stay. They can no longer open your branch\'s voters.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(foregroundColor: Pal.red),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    final ok = await _save(
      context,
      () => voterRpc('access_remove', params: {'p_job': 'branch_voter', 'p_id': b.grantId}),
      'Voter admin removed',
    );
    if (ok) _load();
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    return Scaffold(
      backgroundColor: Pal.page,
      appBar: palAppBar('Voter admin', subtitle: tr('One member works on the voters with you')),
      body: RefreshIndicator(
        color: Pal.red,
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(18, 8, 18, 40 + MediaQuery.paddingOf(context).bottom),
          children: [
            if (rows == null)
              _failedLoad ? _failed(_load) : _loading()
            else if (rows.isEmpty)
              const PaperCard(
                child: EmptyHint(
                  icon: Icons.manage_accounts_rounded,
                  message: 'The branch secretary chooses the voter admin of the branch.',
                ),
              )
            else
              for (final b in rows) ...[
                if (rows.length > 1)
                  Padding(
                    padding: const EdgeInsets.only(left: 4, bottom: 8, top: 4),
                    child: Text(b.branchName, style: Pal.serif(size: 16, weight: FontWeight.w600)),
                  ),
                _AdminCard(row: b, onChoose: () => _choose(b), onRemove: () => _remove(b)),
                const SizedBox(height: 16),
              ],
            const SizedBox(height: 4),
            const _Rule(
              icon: Icons.info_outline_rounded,
              text: 'A branch has one voter admin. Choosing someone new ends the earlier one\'s access; their updates stay.',
            ),
            const _Rule(
              icon: Icons.lock_outline_rounded,
              text: 'The voter admin sees and updates the voters of this branch only, like you.',
            ),
          ],
        ),
      ),
    );
  }
}

class _AdminCard extends StatelessWidget {
  const _AdminCard({
    required this.row,
    required this.onChoose,
    required this.onRemove,
    this.hint,
    this.empty = 'Choose one member of your branch',
  });

  final _AdminRow row;

  /// Said under the name instead of since when and how much.
  final String? hint;
  final String empty;
  final VoidCallback onChoose;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final has = row.memberId != null;
    final person = has && OrgRepository.instance.hasMember(row.memberId!) ? OrgRepository.instance.member(row.memberId!) : null;
    return PaperCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (person != null)
                InitialsAvatar(member: person, size: 44)
              else
                Container(
                  width: 44,
                  height: 44,
                  decoration: const BoxDecoration(color: Pal.redSoft, shape: BoxShape.circle),
                  child: const Icon(Icons.person_add_alt_1_rounded, color: Pal.red, size: 22),
                ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    has
                        ? m.Text(row.memberName ?? '',
                            style: const TextStyle(color: Pal.ink, fontSize: 16, fontWeight: FontWeight.w700))
                        : const Text('No voter admin yet',
                            style: TextStyle(color: Pal.ink, fontSize: 16, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(
                      has
                          ? hint != null
                              ? tr(hint!)
                              : [
                              if (row.since != null) '${tr('Since')} ${formatDate(row.since!)}',
                              '${row.updated} ${tr('voters updated')}',
                            ].join(' · ')
                          : tr(empty),
                      style: const TextStyle(color: Pal.muted, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              if (has) ...[
                Expanded(
                  child: OutlinedButton(
                    onPressed: onRemove,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Pal.red,
                      side: const BorderSide(color: Pal.line),
                      minimumSize: const Size.fromHeight(44),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    child: const Text('Remove'),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: FilledButton(
                  onPressed: onChoose,
                  style: FilledButton.styleFrom(
                    backgroundColor: Pal.red,
                    minimumSize: const Size.fromHeight(44),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  child: Text(has ? 'Change' : 'Choose'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Rule extends StatelessWidget {
  const _Rule({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10, left: 4, right: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 16, color: Pal.muted),
            const SizedBox(width: 8),
            Expanded(child: Text(text, style: const TextStyle(color: Pal.muted, fontSize: 12.5, height: 1.4))),
          ],
        ),
      );
}

// ======================================================================
// The booth's voter admin: chosen by the booth secretary, works on every
// voter of the booth.

Future<void> openBoothVoterAdmin(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const BoothVoterAdminScreen()));

class BoothVoterAdminScreen extends StatefulWidget {
  const BoothVoterAdminScreen({super.key});

  @override
  State<BoothVoterAdminScreen> createState() => _BoothVoterAdminScreenState();
}

class _BoothVoterAdminScreenState extends State<BoothVoterAdminScreen> {
  List<BoothJob> _booths = GeoRepository.instance.voterAccess.booths;

  Future<void> _reload() async {
    try {
      await GeoRepository.instance.load();
    } catch (_) {
      // What is on the page stays.
    }
    if (mounted) setState(() => _booths = GeoRepository.instance.voterAccess.booths);
  }

  Future<void> _choose(BoothJob b) async {
    final List<Member> people;
    try {
      final rows = await Backend.db.rpc('booth_voter_admin_people', params: {'p_part': b.id}) as List;
      people = [
        for (final r in rows)
          if ((r as Map)['member_id'] != b.adminId)
            OrgRepository.instance.knowsMember(r['member_id'] as String)
                ? OrgRepository.instance.member(r['member_id'] as String)
                : Member(
                    id: r['member_id'] as String,
                    name: r['member_name'] as String? ?? '',
                    occupation: '',
                    memberSince: 0,
                    phoneSuffix: '••'),
      ];
    } catch (_) {
      if (mounted) showOrgSnack(context, 'Could not load. Tap to try again.', kind: ToastKind.error);
      return;
    }
    if (!mounted) return;
    final p = await _pickMember(
      context,
      '${tr('Voter admin for booth')} ${b.partNumber}',
      b.adminName == null ? tr('A member of your local committee') : '${tr('This ends the access of')} ${b.adminName}',
      people,
    );
    if (p == null || !mounted) return;
    final ok = await _save(
      context,
      () => Backend.db.rpc('booth_voter_admin_set', params: {'p_part': b.id, 'p_member': p.id}),
      '${p.name} ${tr('is now the voter admin')}',
    );
    if (ok) await _reload();
  }

  Future<void> _remove(BoothJob b) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('${tr('Remove')} ${b.adminName}?'),
        content: const Text('Their updates stay. They can no longer open your booth\'s voters.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(foregroundColor: Pal.red),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    final ok = await _save(
      context,
      () => Backend.db.rpc('booth_voter_admin_remove', params: {'p_part': b.id}),
      'Voter admin removed',
    );
    if (ok) await _reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Pal.page,
        appBar: palAppBar('Voter admin', subtitle: tr('One member works on the booth with you')),
        body: RefreshIndicator(
          color: Pal.red,
          onRefresh: _reload,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(18, 8, 18, 40 + MediaQuery.paddingOf(context).bottom),
            children: [
              if (_booths.isEmpty)
                const PaperCard(
                  child: EmptyHint(
                    icon: Icons.manage_accounts_rounded,
                    message: 'The booth secretary chooses the voter admin of the booth.',
                  ),
                ),
              for (final b in _booths) ...[
                Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 8, top: 4),
                  child: Text('${tr('Booth')} ${b.partNumber}', style: Pal.serif(size: 16, weight: FontWeight.w600)),
                ),
                _AdminCard(
                  row: _AdminRow({
                    'branch_id': b.id,
                    'member_id': b.adminId,
                    'member_name': b.adminName,
                  }),
                  hint: 'Every voter of the booth',
                  empty: 'Choose one member of your local committee',
                  onChoose: () => _choose(b),
                  onRemove: () => _remove(b),
                ),
                const SizedBox(height: 16),
              ],
              const SizedBox(height: 4),
              const _Rule(
                icon: Icons.info_outline_rounded,
                text: 'A booth has one voter admin. Choosing someone new ends the earlier one\'s access; their updates stay.',
              ),
              const _Rule(
                icon: Icons.lock_outline_rounded,
                text: 'The voter admin sees and updates every voter of this booth. It ends when the booth secretary changes.',
              ),
            ],
          ),
        ),
      );
}

// ======================================================================
// Booth secretaries: the branch secretary chooses one for each booth.

void openBoothSecretaries(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const BoothSecretariesScreen()));

class _BoothRow {
  _BoothRow(Map<String, dynamic> r)
      : partId = r['part_id'] as String,
        acNumber = (r['ac_number'] as num?)?.toInt() ?? 0,
        acName = r['ac_name'] as String? ?? '',
        partNumber = (r['part_number'] as num?)?.toInt() ?? 0,
        station = r['station'] as String? ?? '',
        localId = r['local_id'] as String,
        voters = (r['voters'] as num?)?.toInt() ?? 0,
        visited = (r['visited'] as num?)?.toInt() ?? 0,
        branches = r['branches'] as String? ?? '',
        memberId = r['member_id'] as String?,
        memberName = r['member_name'] as String?,
        memberBranch = r['member_branch'] as String?;

  final String partId;
  final int acNumber;
  final String acName;
  final int partNumber;
  final String station;
  final String localId;
  final int voters;
  final int visited;
  final String branches;
  final String? memberId;
  final String? memberName;
  final String? memberBranch;

  int get visitedPct => voters == 0 ? 0 : (visited * 100 / voters).round();
}

class BoothSecretariesScreen extends StatefulWidget {
  const BoothSecretariesScreen({super.key});

  @override
  State<BoothSecretariesScreen> createState() => _BoothSecretariesScreenState();
}

class _BoothSecretariesScreenState extends State<BoothSecretariesScreen> {
  List<_BoothRow>? _rows;
  bool _failedLoad = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final rows = await voterRpc('booth_secretary_list') as List;
      if (mounted) {
        setState(() {
          _rows = [for (final r in rows) _BoothRow(Map<String, dynamic>.from(r as Map))];
          _failedLoad = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _failedLoad = true);
    }
  }

  Future<void> _open(_BoothRow b) async {
    final choice = await showOrgSheet<String>(
      context,
      OrgSheet(
        title: '${tr('Booth')} ${b.partNumber}',
        subtitle: b.memberId == null ? tr('No booth secretary yet') : '${tr('Booth secretary')}: ${b.memberName}',
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.space_dashboard_outlined, color: Pal.red),
            title: const Text('Open booth page', style: TextStyle(fontWeight: FontWeight.w600)),
            onTap: () => Navigator.of(context).pop('page'),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(b.memberId == null ? Icons.person_add_alt_1_rounded : Icons.swap_horiz_rounded, color: Pal.red),
            title: Text(b.memberId == null ? 'Choose booth secretary' : 'Choose someone else',
                style: const TextStyle(fontWeight: FontWeight.w600)),
            onTap: () => Navigator.of(context).pop('choose'),
          ),
          if (b.memberId != null)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.person_remove_rounded, color: Pal.red),
              title: const Text('Remove', style: TextStyle(fontWeight: FontWeight.w600)),
              onTap: () => Navigator.of(context).pop('remove'),
            ),
        ],
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'page') {
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => VoterDashboardScreen(scope: VoterScope.booth(b.partId), title: '${tr('Booth')} ${b.partNumber}'),
      ));
      if (mounted) _load();
      return;
    }
    if (choice == 'remove') {
      final ok = await _save(
        context,
        () => voterRpc('booth_secretary_remove', params: {'p_part': b.partId}),
        'Booth secretary removed',
      );
      if (ok) _load();
      return;
    }
    final people = _activeWithin(b.localId, leaveOut: {if (b.memberId != null) b.memberId!});
    final p = await _pickMember(
      context,
      '${tr('Booth secretary for booth')} ${b.partNumber}',
      b.station.isEmpty ? null : b.station,
      people,
    );
    if (p == null || !mounted) return;
    final ok = await _save(
      context,
      () => voterRpc('booth_secretary_set', params: {'p_part': b.partId, 'p_member': p.id}),
      '${p.name} ${tr('is now the booth secretary')}',
    );
    if (ok) _load();
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    final empty = rows?.where((b) => b.memberId == null).length ?? 0;
    return Scaffold(
      backgroundColor: Pal.page,
      appBar: palAppBar(
        'Booth secretaries',
        subtitle: rows == null
            ? null
            : '${rows.length} ${tr(rows.length == 1 ? 'booth' : 'booths')}${empty > 0 ? ' · $empty ${tr('without one')}' : ''}',
      ),
      body: RefreshIndicator(
        color: Pal.red,
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(18, 8, 18, 40 + MediaQuery.paddingOf(context).bottom),
          children: [
            if (rows == null)
              _failedLoad ? _failed(_load) : _loading()
            else if (rows.isEmpty)
              const PaperCard(
                child: EmptyHint(
                  icon: Icons.how_to_vote_outlined,
                  message: 'Your booths show here once you pick them in Our booths.',
                ),
              )
            else
              PaperCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (var i = 0; i < rows.length; i++) ...[
                      if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16, color: Pal.line),
                      _BoothTile(row: rows[i], onTap: () => _open(rows[i])),
                    ],
                  ],
                ),
              ),
            const SizedBox(height: 16),
            const _Rule(
              icon: Icons.info_outline_rounded,
              text: 'A booth secretary sees and updates every voter of the booth, whichever branch the house belongs to.',
            ),
            const _Rule(
              icon: Icons.groups_rounded,
              text: 'Choose a member of your branch. For a booth two branches picked, the branch that picked it first chooses.',
            ),
          ],
        ),
      ),
    );
  }
}

class _BoothTile extends StatelessWidget {
  const _BoothTile({required this.row, required this.onTap});

  final _BoothRow row;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final b = row;
    final has = b.memberId != null;
    final pct = b.visitedPct;
    final (bg, fg) = pct >= 50
        ? (const Color(0xFFE6F4EC), const Color(0xFF1E6B3E))
        : (const Color(0xFFFFF1DA), const Color(0xFF8A5A00));
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text('${tr('Booth')} ${b.partNumber}',
                          style: const TextStyle(color: Pal.ink, fontSize: 15, fontWeight: FontWeight.w700)),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
                        child: Text('$pct% ${tr('visited')}',
                            style: TextStyle(color: fg, fontSize: 11, fontWeight: FontWeight.w700)),
                      ),
                    ],
                  ),
                  if (b.station.isNotEmpty)
                    m.Text(b.station,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Pal.muted, fontSize: 12.5)),
                  Text(
                    [
                      '${formatIndian(b.voters)} ${tr('voters')}',
                      if (b.branches.isNotEmpty) b.branches,
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Pal.muted, fontSize: 12.5),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Icon(has ? Icons.person_rounded : Icons.person_outline_rounded,
                          size: 16, color: has ? Pal.ink : Pal.red),
                      const SizedBox(width: 4),
                      Flexible(
                        child: has
                            ? m.Text(
                                [b.memberName ?? '', if (b.memberBranch != null) tr(b.memberBranch!)].join(' · '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Pal.ink, fontSize: 13, fontWeight: FontWeight.w600),
                              )
                            : const Text('No booth secretary yet',
                                style: TextStyle(color: Pal.red, fontSize: 13, fontWeight: FontWeight.w600)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            has
                ? const Icon(Icons.chevron_right_rounded, color: Pal.muted)
                : Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(color: Pal.red, borderRadius: BorderRadius.circular(99)),
                    child: const Text('Choose',
                        style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700)),
                  ),
          ],
        ),
      ),
    );
  }
}

