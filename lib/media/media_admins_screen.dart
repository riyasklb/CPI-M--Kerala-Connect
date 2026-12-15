import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;

import '../home/party_style.dart';
import '../l10n/l10n.dart';
import '../organisation/data/org_repository.dart';
import '../organisation/org_ui.dart' show orgInput, showOrgSheet, OrgSheet;
import '../organisation/utils/org_format.dart';
import '../organisation/widgets/top_toast.dart';
import 'media_skeletons.dart';
import 'media_store.dart';

void openMediaAdmins(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const MediaAdminsScreen()));

/// Media admins post in Today's posts for a committee and everything below
/// it, like its secretary. A secretary appoints them for their own
/// committee or one below it; a media admin can appoint more within theirs.
class MediaAdminsScreen extends StatefulWidget {
  const MediaAdminsScreen({super.key});

  @override
  State<MediaAdminsScreen> createState() => _MediaAdminsScreenState();
}

class _MediaAdminsScreenState extends State<MediaAdminsScreen> {
  final _store = MediaStore.instance;
  late Future<List<MediaAdmin>> _load = _store.admins();

  void _reload() => setState(() => _load = _store.admins());

  List<String> get _scopes =>
      [for (final u in _store.postUnits) if (OrgRepository.instance.hasUnit(u.id)) u.id];

  bool _canManage(MediaAdmin a) {
    final repo = OrgRepository.instance;
    return _scopes.any((s) => a.unitId == s || (repo.hasUnit(a.unitId) && repo.isWithin(a.unitId, s)));
  }

  Future<void> _appoint() async {
    final scopes = _scopes;
    if (scopes.isEmpty) return;
    final picked = await showOrgSheet<(String, String)>(context, _AppointSheet(scopes: scopes));
    if (picked == null) return;
    try {
      await _store.appointAdmin(picked.$1, picked.$2);
      showTopToast('Media admin appointed. They have been told.', kind: ToastKind.success);
      _reload();
    } on MediaError catch (e) {
      showTopToast(e.message, title: 'Not saved', kind: ToastKind.error);
    }
  }

  Future<void> _remove(MediaAdmin a) async {
    final repo = OrgRepository.instance;
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Remove this media admin?'),
        content: m.Text(repo.hasMember(a.memberId) ? repo.member(a.memberId).name : ''),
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
    } on MediaError catch (e) {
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
        title: Text('Media admins', style: Pal.serif(size: 20, weight: FontWeight.w700)),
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
      body: FutureBuilder<List<MediaAdmin>>(
        future: _load,
        builder: (context, snap) {
          final list = snap.data ?? const <MediaAdmin>[];
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 100),
            children: [
              const PaperCard(
                padding: EdgeInsets.all(14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.info_outline_rounded, color: Pal.media, size: 20),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Media admins post posters, videos and notices for a committee, just like its secretary. Their posts reach that committee and everything below it.',
                        style: TextStyle(color: Pal.inkSoft, fontSize: 13, height: 1.45),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              if (snap.connectionState != ConnectionState.done)
                MediaSkeleton(
                  child: PaperCard(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                    child: Column(children: [
                      for (var i = 0; i < 3; i++)
                        ListTile(
                          leading: const CircleAvatar(child: Icon(Icons.campaign_rounded, size: 20)),
                          title: m.Text(fakeText(2)),
                          subtitle: m.Text(fakeText(4)),
                        ),
                    ]),
                  ),
                )
              else if (list.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(30),
                  child: Text('No media admins yet.', textAlign: TextAlign.center, style: TextStyle(color: Pal.muted)),
                )
              else
                PaperCard(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  child: Column(
                    children: [
                      for (var k = 0; k < list.length; k++) ...[
                        if (k > 0) const Divider(height: 1, indent: 60, color: Pal.line),
                        ListTile(
                          leading: CircleAvatar(
                            backgroundColor: Pal.media.withValues(alpha: 0.12),
                            foregroundColor: Pal.media,
                            child: const Icon(Icons.campaign_rounded, size: 20),
                          ),
                          title: m.Text(
                            repo.hasMember(list[k].memberId) ? repo.member(list[k].memberId).name : tr('Member'),
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          subtitle: m.Text([
                            if (repo.hasUnit(list[k].unitId)) tr(repo.unit(list[k].unitId).name),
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
    final ids = <String>{
      for (final s in unit.seats) s.memberId,
      for (final mb in repo.membersHomedWithin(_scope, activeOnly: true)) mb.id,
    }.where(repo.hasMember).toList();
    final shown = [
      for (final id in ids)
        if (_q.isEmpty || repo.member(id).name.toLowerCase().contains(_q.toLowerCase())) id,
    ].take(60).toList();
    return OrgSheet(
      title: 'Appoint a media admin',
      subtitle: tr(unit.name),
      children: [
        if (widget.scopes.length > 1) ...[
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final s in widget.scopes)
                ChoiceChip(
                  label: Text(repo.unit(s).name),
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
