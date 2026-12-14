import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;

import '../home/party_style.dart';
import '../l10n/l10n.dart';
import '../organisation/data/org_repository.dart';
import '../organisation/data/org_session.dart';
import '../organisation/org_ui.dart' show orgInput, showOrgSheet, OrgSheet;
import '../organisation/utils/org_format.dart';
import '../organisation/widgets/top_toast.dart';
import 'study_models.dart';
import 'study_store.dart';
import 'study_widgets.dart';

void openStudyAdmins(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const StudyAdminsScreen()));

/// Study admins: people who add material and approve others' additions for
/// a committee and everything below it. Any secretary appoints them for
/// their own committee; a study admin can appoint more within theirs.
class StudyAdminsScreen extends StatefulWidget {
  const StudyAdminsScreen({super.key});

  @override
  State<StudyAdminsScreen> createState() => _StudyAdminsScreenState();
}

class _StudyAdminsScreenState extends State<StudyAdminsScreen> {
  final _store = StudyStore.instance;
  late Future<List<StudyAdmin>> _load = _store.admins();

  void _reload() => setState(() => _load = _store.admins());

  /// Committees the signed-in member can appoint study admins for.
  List<String> get _scopes {
    final s = OrgSession.instance;
    return {
      if (s.isSecretary) s.unitId,
      ..._store.rights.adminUnitIds,
    }.where(OrgRepository.instance.hasUnit).toList();
  }

  bool _canManage(StudyAdmin a) {
    final repo = OrgRepository.instance;
    if (_store.rights.stateOffice) return true;
    return _scopes.any((s) => a.unitId == s || (repo.hasUnit(a.unitId) && repo.isWithin(a.unitId, s)));
  }

  Future<void> _appoint() async {
    final scopes = _scopes;
    if (scopes.isEmpty) return;
    final picked = await showOrgSheet<(String, String)>(context, _AppointSheet(scopes: scopes));
    if (picked == null) return;
    try {
      await _store.appointAdmin(picked.$1, picked.$2);
      showTopToast('Study admin appointed. They have been told.', kind: ToastKind.success);
      _reload();
    } on StudyError catch (e) {
      showTopToast(e.message, title: 'Not saved', kind: ToastKind.error);
    }
  }

  Future<void> _remove(StudyAdmin a) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Remove this study admin?'),
        content: m.Text(OrgRepository.instance.hasMember(a.memberId) ? OrgRepository.instance.member(a.memberId).name : ''),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            style: TextButton.styleFrom(foregroundColor: Pal.red),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (yes != true) return;
    try {
      await _store.removeAdmin(a.id);
      showTopToast('Removed.', kind: ToastKind.success);
      _reload();
    } on StudyError catch (e) {
      showTopToast(e.message, title: 'Not saved', kind: ToastKind.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    return Scaffold(
      backgroundColor: Pal.ivory,
      appBar: AppBar(
        backgroundColor: Pal.ivory,
        surfaceTintColor: Colors.transparent,
        title: Text('Study admins', style: Pal.serif(size: 20, weight: FontWeight.w700)),
      ),
      floatingActionButton: _scopes.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: _appoint,
              backgroundColor: Pal.red,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.person_add_alt_1_rounded),
              label: const Text('Appoint'),
            ),
      body: FutureBuilder<List<StudyAdmin>>(
        future: _load,
        builder: (context, snap) {
          final list = snap.data ?? const <StudyAdmin>[];
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 100),
            children: [
              PaperCard(
                padding: const EdgeInsets.all(14),
                child: const Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.info_outline_rounded, color: Pal.study, size: 20),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Study admins add books, class notes, research and history for a committee and everything below it, and approve what others add there. Nobody approves their own additions.',
                        style: TextStyle(color: Pal.inkSoft, fontSize: 13, height: 1.45),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              if (snap.connectionState != ConnectionState.done)
                const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator(color: Pal.red)))
              else if (list.isEmpty)
                const StudyEmpty(icon: Icons.admin_panel_settings_outlined, title: 'No study admins yet')
              else
                PaperCard(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  child: Column(
                    children: [
                      for (var k = 0; k < list.length; k++) ...[
                        if (k > 0) const Divider(height: 1, indent: 60, color: Pal.line),
                        ListTile(
                          leading: CircleAvatar(
                            backgroundColor: Pal.study.withValues(alpha: 0.12),
                            foregroundColor: Pal.study,
                            child: const Icon(Icons.local_library_rounded, size: 20),
                          ),
                          title: m.Text(
                            repo.hasMember(list[k].memberId) ? repo.member(list[k].memberId).name : tr('Member'),
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          subtitle: m.Text([
                            if (repo.hasUnit(list[k].unitId)) repo.unit(list[k].unitId).name,
                            '${tr('since')} ${formatDayMonth(list[k].since)}',
                          ].join(' · ')),
                          trailing: _canManage(list[k])
                              ? IconButton(
                                  tooltip: tr('Remove'),
                                  onPressed: () => _remove(list[k]),
                                  icon: const Icon(Icons.person_remove_alt_1_outlined, color: Pal.muted),
                                )
                              : null,
                        ),
                      ],
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// Pick the committee (if more than one) and the member.
class _AppointSheet extends StatefulWidget {
  const _AppointSheet({required this.scopes});

  final List<String> scopes;

  @override
  State<_AppointSheet> createState() => _AppointSheetState();
}

class _AppointSheetState extends State<_AppointSheet> {
  late String _scope = widget.scopes.first;
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final unit = repo.unit(_scope);
    // Office-bearers of the committee first, then members homed under it.
    final ids = <String>{
      for (final s in unit.seats) s.memberId,
      for (final mb in repo.membersHomedWithin(_scope, activeOnly: true)) mb.id,
    }.where(repo.hasMember).toList();
    final shown = [
      for (final id in ids)
        if (_q.isEmpty || repo.member(id).name.toLowerCase().contains(_q.toLowerCase())) id,
    ].take(60).toList();
    return OrgSheet(
      title: 'Appoint a study admin',
      subtitle: unit.name,
      children: [
        if (widget.scopes.length > 1) ...[
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final s in widget.scopes)
                ChoiceChip(
                  label: m.Text(repo.unit(s).name),
                  selected: s == _scope,
                  onSelected: (_) => setState(() => _scope = s),
                  selectedColor: Pal.red,
                  labelStyle: TextStyle(color: s == _scope ? Colors.white : Pal.ink, fontWeight: FontWeight.w600),
                  showCheckmark: false,
                ),
            ],
          ),
          const SizedBox(height: 10),
        ],
        TextField(
          onChanged: (v) => setState(() => _q = v.trim()),
          decoration: orgInput('Search members', icon: Icons.search_rounded),
        ),
        const SizedBox(height: 6),
        for (final id in shown)
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            leading: CircleAvatar(
              backgroundColor: Pal.redSoft,
              foregroundColor: Pal.redDeep,
              child: m.Text(repo.member(id).name.replaceAll(RegExp(r'^([A-Z]\.\s*)+'), '').characters.first,
                  style: const TextStyle(fontWeight: FontWeight.w800)),
            ),
            title: m.Text(repo.member(id).name, style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: () {
              final seat = unit.seats.where((s) => s.memberId == id).firstOrNull;
              return seat == null ? null : Text(seat.role.labelAt(unit.level));
            }(),
            onTap: () => Navigator.of(context).pop((id, _scope)),
          ),
        if (shown.isEmpty)
          const Padding(padding: EdgeInsets.all(16), child: Text('No member found.', style: TextStyle(color: Pal.muted))),
      ],
    );
  }
}
