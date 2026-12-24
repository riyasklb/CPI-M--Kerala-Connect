import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../backend/backend.dart';
import '../home/page_bar.dart';
import '../home/party_style.dart';
import '../l10n/l10n.dart';
import '../organisation/org_ui.dart';
import '../organisation/utils/org_format.dart';
import '../organisation/widgets/member_manage.dart' show runMemberAction;
import '../study/study_store.dart';
import 'mass_org_look.dart';
import 'mass_org_store.dart';

// DYFI / SFI Study: each organisation's own library, on the same screens as
// the party's Study Centre (lib/study, with StudyStore.forOrg). This file
// holds only what differs: who the study admins are.

class _MoStudyAdmin {
  _MoStudyAdmin.fromRow(Map<String, dynamic> r)
      : id = '${r['id']}',
        unitId = '${r['unit_id']}',
        unitName = '${r['unit_name'] ?? ''}',
        name = '${r['full_name'] ?? ''}',
        givenAt = DateTime.tryParse('${r['given_at']}')?.toLocal(),
        givenBy = r['given_by_name'] as String?,
        canEnd = r['can_end'] == true;

  final String id;
  final String unitId;
  final String unitName;
  final String name;
  final DateTime? givenAt;
  final String? givenBy;
  final bool canEnd;
}

Future<T> _call<T>(Future<T> Function() body) async {
  try {
    return await body();
  } on PostgrestException catch (e) {
    throw MemberActionError(e.code == 'P0001' ? e.message : 'Could not save. Please try again.');
  } catch (_) {
    throw const MemberActionError('Check the internet connection and try again.');
  }
}

void openMoStudyAdmins(BuildContext context, String orgId) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => MoStudyAdminsScreen(orgId: orgId)));

/// Who adds and approves material, besides the secretaries and presidents.
/// A secretary or president names study admins for their committee or one
/// below it (not a unit); a study admin can name more within their area.
class MoStudyAdminsScreen extends StatefulWidget {
  const MoStudyAdminsScreen({super.key, required this.orgId});

  final String orgId;

  @override
  State<MoStudyAdminsScreen> createState() => _MoStudyAdminsScreenState();
}

class _MoStudyAdminsScreenState extends State<MoStudyAdminsScreen> {
  late Future<List<_MoStudyAdmin>> _load = _fetch();

  Future<List<_MoStudyAdmin>> _fetch() => _call(() async {
        final r = await Backend.db.rpc('mo_study_admins', params: {'p_org': widget.orgId});
        return [for (final x in r as List) _MoStudyAdmin.fromRow(Map<String, dynamic>.from(x as Map))];
      });

  void _reload() => setState(() => _load = _fetch());

  /// Committees this person may name a study admin for: where they lead or
  /// are study admin, and those below, above unit level.
  List<MoUnit> get _places {
    final store = MassOrgStore.instance;
    final rights = StudyStore.forOrg(widget.orgId).rights;
    final roots = {
      for (final r in store.myRoles)
        if ((r.kind == MoRoleKind.secretary || r.kind == MoRoleKind.president) && store.hasUnit(r.unitId)) r.unitId,
      ...rights.adminUnitIds,
    };
    return [
      for (final root in roots)
        if (store.hasUnit(root) && store.unit(root).orgId == widget.orgId) ...[
          if (!store.unit(root).isUnit) store.unit(root),
          for (final u in store.below(root)) if (!u.isUnit) u,
        ],
    ].fold<Map<String, MoUnit>>({}, (m, u) => m..[u.id] = u).values.toList();
  }

  Future<void> _add() async {
    final store = MassOrgStore.instance;
    final places = _places;
    if (places.isEmpty) return;
    MoUnit? unit = places.length == 1 ? places.first : null;
    if (unit == null) {
      unit = await showOrgSheet<MoUnit>(
        context,
        OrgSheet(
          title: 'For which committee?',
          children: [
            for (final u in places.take(60))
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                leading: const Icon(Icons.account_tree_outlined),
                title: m.Text(u.label, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(store.levelName(u)),
                onTap: () => Navigator.of(context).pop(u),
              ),
          ],
        ),
      );
    }
    if (unit == null || !mounted) return;
    final people = store.peopleUnder(unit.id);
    final search = ValueNotifier<String>('');
    final picked = await showOrgSheet<MoPerson>(
      context,
      OrgSheet(
        title: 'Name a study admin',
        subtitle: unit.label,
        children: [
          TextField(
            decoration: orgInput('Search', icon: Icons.search_rounded),
            onChanged: (v) => search.value = v.trim().toLowerCase(),
          ),
          const SizedBox(height: 8),
          ValueListenableBuilder<String>(
            valueListenable: search,
            builder: (c, q, _) => Column(children: [
              for (final p in people.where((p) => q.isEmpty || p.name.toLowerCase().contains(q)).take(40))
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                  leading: const Icon(Icons.person_outline_rounded),
                  title: m.Text(p.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                  onTap: () => Navigator.of(c).pop(p),
                ),
            ]),
          ),
        ],
      ),
    );
    search.dispose();
    if (picked == null || !mounted) return;
    final where = unit;
    await runMemberAction(
      context,
      () => _call(() => Backend.db.rpc('mo_set_study_admin', params: {'p_unit': where.id, 'p_person': picked.id})),
      done: 'Study admin named',
    );
    _reload();
    await StudyStore.forOrg(widget.orgId).load();
  }

  @override
  Widget build(BuildContext context) {
    final look = MoLook.of(widget.orgId);
    return Scaffold(
      backgroundColor: Pal.page,
      appBar: palAppBar(tr('Study admins'), subtitle: MassOrgStore.instance.orgShort(widget.orgId)),
      body: FutureBuilder<List<_MoStudyAdmin>>(
        future: _load,
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: m.Text(
                  snap.error is MemberActionError ? tr((snap.error as MemberActionError).message) : tr('Could not load.'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Pal.muted),
                ),
              ),
            );
          }
          if (!snap.hasData) return const Center(child: CircularProgressIndicator(color: Pal.red));
          final admins = snap.data!;
          return ListView(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 40 + MediaQuery.paddingOf(context).bottom),
            children: [
              const Text(
                'Secretaries and presidents of committees above unit level add material; the State secretary and president look after the whole library. Study admins can add and approve material for their committee and everything below it.',
                style: TextStyle(color: Pal.muted, height: 1.4),
              ),
              const SizedBox(height: 14),
              if (admins.isEmpty)
                const PaperCard(child: Text('No study admins yet.', style: TextStyle(color: Pal.muted)))
              else
                PaperCard(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(children: [
                    for (var i = 0; i < admins.length; i++) ...[
                      if (i > 0) const Divider(height: 1, indent: 56, color: Pal.line),
                      ListTile(
                        leading: CircleAvatar(
                          backgroundColor: look.accent.withValues(alpha: 0.1),
                          foregroundColor: look.accent,
                          child: const Icon(Icons.auto_stories_rounded, size: 20),
                        ),
                        title: m.Text(admins[i].name, style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: m.Text([
                          admins[i].unitName,
                          if (admins[i].givenAt != null) '${tr('Since')} ${relativeDay(admins[i].givenAt!)}',
                          if (admins[i].givenBy != null) '${tr('by')} ${admins[i].givenBy}',
                        ].join(' · ')),
                        trailing: admins[i].canEnd
                            ? IconButton(
                                tooltip: tr('Remove'),
                                icon: const Icon(Icons.close_rounded, color: Pal.muted),
                                onPressed: () async {
                                  await runMemberAction(
                                    context,
                                    () => _call(() => Backend.db.rpc('mo_end_study_admin', params: {'p_id': admins[i].id})),
                                    done: 'Removed',
                                  );
                                  _reload();
                                },
                              )
                            : null,
                      ),
                    ],
                  ]),
                ),
              const SizedBox(height: 14),
              if (_places.isNotEmpty)
                OutlinedButton.icon(
                  onPressed: _add,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: look.accent,
                    side: BorderSide(color: look.accent.withValues(alpha: 0.5)),
                    minimumSize: const Size.fromHeight(50),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  icon: const Icon(Icons.person_add_alt_rounded),
                  label: const Text('Name a study admin'),
                ),
            ],
          );
        },
      ),
    );
  }
}
