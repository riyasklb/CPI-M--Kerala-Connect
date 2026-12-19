import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../backend/backend.dart';
import '../backend/push_service.dart';
import '../home/party_style.dart';
import '../l10n/l10n.dart';
import '../l10n/language_picker.dart';
import '../organisation/org_ui.dart';
import '../organisation/widgets/form_widgets.dart';
import '../organisation/widgets/member_manage.dart' show runMemberAction;
import '../organisation/widgets/org_visuals.dart' show FadeSlideIn;
import '../organisation/widgets/refresh_list.dart';
import 'mass_org_campaigns.dart';
import 'mass_org_programmes.dart';
import 'mass_org_reports.dart';
import 'mass_org_store.dart';

// The DYFI / SFI space: a committee card, its office-bearers, and the
// committees or members below it. Office-bearers keep their own rolls here:
// add members, name the reporter, record a new secretary or president after
// a conference (the committee above does that). Programmes and reports come
// next.

/// Opens the person's own DYFI / SFI space as a page (party members who also
/// hold a DYFI / SFI role come in from the Party tab).
void openMassOrgSpace(BuildContext context) => Navigator.of(context)
    .push(MaterialPageRoute<void>(builder: (_) => const MassOrgHomeScreen(asPage: true)));

void openMassOrgUnit(BuildContext context, String unitId) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => MassOrgUnitScreen(unitId: unitId)));

/// The whole app for someone who is in DYFI or SFI but not a party member.
class MassOrgShell extends StatefulWidget {
  const MassOrgShell({super.key});

  @override
  State<MassOrgShell> createState() => _MassOrgShellState();
}

class _MassOrgShellState extends State<MassOrgShell> {
  @override
  void initState() {
    super.initState();
    // A tapped programme notice opens its page now.
    WidgetsBinding.instance.addPostFrameCallback((_) => PushService.instance.homeReady(true));
  }

  @override
  void dispose() {
    PushService.instance.homeReady(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const Scaffold(
        backgroundColor: Pal.page,
        body: MassOrgHomeScreen(),
      );
}

/// The person's committees. With one committee it opens straight on it.
class MassOrgHomeScreen extends StatelessWidget {
  const MassOrgHomeScreen({super.key, this.asPage = false});

  /// Opened from the Party tab: has a back button and no sign-out.
  final bool asPage;

  @override
  Widget build(BuildContext context) {
    final store = MassOrgStore.instance;
    final body = ListenableBuilder(
      listenable: Listenable.merge([store, AppLanguage.instance]),
      builder: (context, _) {
        if (!store.loaded && store.loading) {
          return const Center(child: CircularProgressIndicator(color: Pal.red));
        }
        final units = store.myUnits;
        if (units.isEmpty) {
          return _Scroll(
            asPage: asPage,
            home: true,
            title: 'DYFI · SFI',
            subtitle: 'Your committee',
            children: [
              PaperCard(
                child: Text(
                  store.failed
                      ? 'Could not load. Pull down to try again.'
                      : 'You hold no DYFI or SFI position now. Ask your unit secretary.',
                  style: const TextStyle(color: Pal.muted, height: 1.4),
                ),
              ),
            ],
          );
        }
        if (units.length == 1) return _UnitBody(unitId: units.first.id, asPage: asPage, home: true);
        return _Scroll(
          asPage: asPage,
          home: true,
          title: [for (final o in {for (final u in units) u.orgId}) store.orgShort(o)].join(' · '),
          subtitle: 'Your committees',
          children: [
            for (final (i, u) in units.indexed)
              FadeSlideIn(
                index: i,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _UnitRow(
                    unit: u,
                    line: '${store.orgShort(u.orgId)} · ${[
                      for (final k in store.myKindsAt(u.id)) tr(k.label),
                    ].join(', ')}',
                    onTap: () => openMassOrgUnit(context, u.id),
                  ),
                ),
              ),
          ],
        );
      },
    );
    return asPage ? Scaffold(backgroundColor: Pal.page, body: body) : body;
  }
}

/// One committee or unit, as a page of its own.
class MassOrgUnitScreen extends StatelessWidget {
  const MassOrgUnitScreen({super.key, required this.unitId});

  final String unitId;

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Pal.page,
        body: ListenableBuilder(
          listenable: Listenable.merge([MassOrgStore.instance, AppLanguage.instance]),
          builder: (context, _) => MassOrgStore.instance.hasUnit(unitId)
              ? _UnitBody(unitId: unitId, asPage: true)
              : const SizedBox.shrink(),
        ),
      );
}

// ------------------------------------------------------------------- layout

class _Scroll extends StatelessWidget {
  const _Scroll({required this.title, required this.subtitle, required this.children, this.asPage = false, this.home = false});

  final String title;
  final String subtitle;
  final List<Widget> children;
  final bool asPage;

  /// The app's first page for a DYFI / SFI person: language and sign-out here.
  final bool home;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: RedWavePage(
        child: PullToRefreshList(
          onRefresh: () => MassOrgStore.instance.load(),
          padding: EdgeInsets.fromLTRB(18, top + 10, 18, 120),
          children: [
            Row(
              children: [
                if (Navigator.of(context).canPop()) ...[
                  HairlineButton(
                    icon: Icons.arrow_back_rounded,
                    size: 42,
                    tooltip: tr('Back'),
                    onTap: () => Navigator.of(context).maybePop(),
                  ),
                  const SizedBox(width: 12),
                ],
                const Spacer(),
                if (home && !asPage) ...[
                  HairlineButton(
                    icon: Icons.translate_rounded,
                    size: 42,
                    tooltip: tr('Language'),
                    onTap: () => showLanguagePicker(context),
                  ),
                  const SizedBox(width: 10),
                  HairlineButton(
                    icon: Icons.logout_rounded,
                    size: 42,
                    tooltip: tr('Sign out'),
                    onTap: () => _signOut(context),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 14),
            Text(title, style: Pal.serif(size: 32)),
            const SizedBox(height: 6),
            Container(width: 34, height: 3, color: Pal.red),
            const SizedBox(height: 8),
            Text(subtitle, style: const TextStyle(color: Pal.muted, fontStyle: FontStyle.italic, fontSize: 14)),
            const SizedBox(height: 18),
            ...children,
          ],
        ),
      ),
    );
  }

  Future<void> _signOut(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(tr('Sign out?')),
        content: Text(tr('You can sign in again with your mobile number.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Cancel'))),
          FilledButton(style: orgFilledButton, onPressed: () => Navigator.pop(c, true), child: Text(tr('Sign out'))),
        ],
      ),
    );
    if (ok == true) await Backend.signOut();
  }
}

class _UnitBody extends StatelessWidget {
  const _UnitBody({required this.unitId, this.asPage = false, this.home = false});

  final String unitId;
  final bool asPage;
  final bool home;

  @override
  Widget build(BuildContext context) {
    final store = MassOrgStore.instance;
    final u = store.unit(unitId);
    final org = store.orgShort(u.orgId);
    final mine = store.myKindsAt(unitId);
    final manage = store.canManage(unitId);
    final setOffice = store.canSetOffice(unitId);
    final seesBelow = store.seesBelow(unitId);
    final children = store.childrenOf(unitId);
    final members = store.membersAt(unitId);
    final childLevel = children.isEmpty ? null : store.levelOf(children.first);

    var step = 0;
    Widget reveal(Widget w) => FadeSlideIn(index: step++, child: w);

    return _Scroll(
      asPage: asPage,
      home: home,
      title: org,
      subtitle: mine.isEmpty
          ? store.levelName(u)
          : '${tr('You are')} ${[for (final k in mine) tr(k.label)].join(', ')}',
      children: [
        reveal(_UnitCard(unit: u)),
        const SizedBox(height: 26),
        reveal(const StarTitle('Office-bearers')),
        const SizedBox(height: 12),
        reveal(PaperCard(
          padding: EdgeInsets.zero,
          radius: 20,
          child: Column(
            children: [
              for (final (i, kind) in const [MoRoleKind.secretary, MoRoleKind.president, MoRoleKind.reporter].indexed) ...[
                if (i > 0) const Divider(height: 1, thickness: 0.6, indent: 66, color: Pal.line),
                _OfficeRow(
                  kind: kind,
                  role: store.holder(unitId, kind),
                  actionLabel: kind == MoRoleKind.reporter
                      ? (manage ? (store.holder(unitId, kind) == null ? 'Name one' : 'Change') : null)
                      : (setOffice ? 'Change' : null),
                  onAction: () => kind == MoRoleKind.reporter
                      ? showOrgSheet<void>(context, _ReporterSheet(unitId: unitId))
                      : showOrgSheet<void>(context, _PersonSheet.office(unitId: unitId, kind: kind)),
                ),
              ],
            ],
          ),
        )),
        if (manage && store.holder(unitId, MoRoleKind.reporter) == null)
          const FormNote(
            icon: Icons.photo_camera_outlined,
            text: 'Name one reporter who logs programmes with photos on the day.',
          ),
        if (children.isNotEmpty && seesBelow) ...[
          const SizedBox(height: 26),
          reveal(StarTitle('${tr(childLevel?.plural ?? 'Committees')} (${children.length})')),
          const SizedBox(height: 12),
          for (final c in children)
            reveal(Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _UnitRow(
                unit: c,
                line: _childLine(store, c),
                warn: store.holder(c.id, MoRoleKind.secretary) == null,
                onTap: () => openMassOrgUnit(context, c.id),
              ),
            )),
        ],
        if (u.isUnit && seesBelow) ...[
          const SizedBox(height: 26),
          reveal(StarTitle(
            '${tr('Members')} (${members.length})',
            action: manage ? tr('+ Add') : null,
            onAction: () => showOrgSheet<void>(context, _PersonSheet.member(unitId: unitId)),
          )),
          const SizedBox(height: 12),
          if (members.isEmpty)
            reveal(PaperCard(
              onTap: manage ? () => showOrgSheet<void>(context, _PersonSheet.member(unitId: unitId)) : null,
              child: Row(
                children: [
                  const _Disc(icon: Icons.person_add_alt_1_rounded),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      manage ? 'No members yet. Add the first one.' : 'No members yet.',
                      style: const TextStyle(color: Pal.muted),
                    ),
                  ),
                ],
              ),
            ))
          else
            reveal(PaperCard(
              padding: EdgeInsets.zero,
              radius: 20,
              child: Column(
                children: [
                  for (final (i, m) in members.indexed) ...[
                    if (i > 0) const Divider(height: 1, thickness: 0.6, indent: 66, color: Pal.line),
                    _MemberRow(role: m, canRemove: manage),
                  ],
                ],
              ),
            )),
        ],
        const SizedBox(height: 26),
        reveal(ProgrammesSection(unitId: unitId)),
        if (store.hasReportingBelow(unitId) && store.seesBelow(unitId)) ...[
          const SizedBox(height: 26),
          reveal(OverviewSection(unitId: unitId)),
        ],
        if (store.campaignsFor(unitId).isNotEmpty || store.canStartCampaign(unitId)) ...[
          const SizedBox(height: 26),
          reveal(CampaignSection(unitId: unitId)),
        ],
        if (store.isReportingUnit(unitId) && store.seesBelow(unitId)) ...[
          const SizedBox(height: 26),
          reveal(ReportSection(unitId: unitId)),
        ],
        if (!seesBelow) ...[
          if (u.parentId != null) ...[
            const SizedBox(height: 26),
            reveal(const StarTitle('Who leads you')),
            const SizedBox(height: 12),
            for (final a in u.ancestors.reversed.skip(1))
              if (store.hasUnit(a) && store.officeAt(a).isNotEmpty)
                reveal(Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _LeadersCard(unit: store.unit(a)),
                )),
          ],
        ],
      ],
    );
  }

  static String _childLine(MassOrgStore store, MoUnit c) {
    final sec = store.holder(c.id, MoRoleKind.secretary)?.person.name;
    final parts = <String>[
      sec == null ? tr('No secretary yet') : '${tr('Secretary')}: $sec',
      if (c.isUnit) '${store.membersAt(c.id).length} ${tr('members')}' else '${store.childrenOf(c.id).length} ${tr('below')}',
    ];
    return parts.join(' · ');
  }
}

// ------------------------------------------------------------------ pieces

class _UnitCard extends StatelessWidget {
  const _UnitCard({required this.unit});

  final MoUnit unit;

  @override
  Widget build(BuildContext context) {
    final store = MassOrgStore.instance;
    final path = store.pathOf(unit);
    final below = store.below(unit.id);
    final units = below.where((u) => u.isUnit).length;
    final committees = below.length - units;
    final members = store.seesBelow(unit.id) ? store.membersUnder(unit.id) : null;
    Widget stat(String n, String label) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(12)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(n, style: Pal.number(size: 19, color: Colors.white)),
                Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 11.5)),
              ],
            ),
          ),
        );
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      decoration: BoxDecoration(gradient: Pal.hero, borderRadius: BorderRadius.circular(22), boxShadow: Pal.soft),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            [store.orgShort(unit.orgId), tr(store.levelName(unit)), if (unit.isCampus) tr('Campus')].join(' · '),
            style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 12.5, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(unit.label, style: Pal.serif(size: 22, color: Colors.white, height: 1.2)),
          if (path.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(path, style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 12.5)),
          ],
          if (unit.isCampus && unit.place.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(unit.place, style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 12.5)),
          ],
          if (below.isNotEmpty || members != null) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                if (committees > 0) ...[stat('$committees', tr('Committees')), const SizedBox(width: 8)],
                if (units > 0) ...[stat('$units', tr('Units')), const SizedBox(width: 8)],
                if (members != null) stat('$members', tr('Members')),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _Disc extends StatelessWidget {
  const _Disc({required this.icon, this.color = Pal.red});

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        width: 38,
        height: 38,
        decoration: const BoxDecoration(color: Pal.redSoft, shape: BoxShape.circle),
        child: Icon(icon, size: 19, color: color),
      );
}

Future<void> _call(String tenDigits) async {
  if (tenDigits.isEmpty) return;
  await launchUrl(Uri(scheme: 'tel', path: '+91$tenDigits'));
}

class _CallButton extends StatelessWidget {
  const _CallButton({required this.person});

  final MoPerson person;

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: tr('Call'),
        icon: const Icon(Icons.call_rounded, color: Pal.red, size: 20),
        onPressed: () => _call(person.tenDigits),
      );
}

class _OfficeRow extends StatelessWidget {
  const _OfficeRow({required this.kind, required this.role, this.actionLabel, required this.onAction});

  final MoRoleKind kind;
  final MoRole? role;
  final String? actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final icon = switch (kind) {
      MoRoleKind.secretary => Icons.badge_rounded,
      MoRoleKind.president => Icons.workspace_premium_rounded,
      MoRoleKind.reporter => Icons.photo_camera_rounded,
      MoRoleKind.member => Icons.person_rounded,
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
      child: Row(
        children: [
          _Disc(icon: icon),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(kind.label, style: const TextStyle(color: Pal.muted, fontSize: 12.5)),
                const SizedBox(height: 1),
                Text(
                  role?.person.name ?? tr('Not named yet'),
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: role == null ? Pal.muted : Pal.ink,
                  ),
                ),
              ],
            ),
          ),
          if (role != null) _CallButton(person: role!.person),
          if (actionLabel != null)
            TextButton(onPressed: onAction, child: Text(tr(actionLabel!), style: const TextStyle(color: Pal.red))),
        ],
      ),
    );
  }
}

class _MemberRow extends StatelessWidget {
  const _MemberRow({required this.role, required this.canRemove});

  final MoRole role;
  final bool canRemove;

  @override
  Widget build(BuildContext context) {
    final p = role.person;
    final store = MassOrgStore.instance;
    final extra = [
      for (final r in store.rolesAt(role.unitId))
        if (r.person.id == p.id && r.kind.isOffice) tr(r.kind.label),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 4, 8),
      child: Row(
        children: [
          CircleAvatar(
            radius: 19,
            backgroundColor: Pal.cream,
            child: Text(p.name.isEmpty ? '?' : p.name.characters.first.toUpperCase(),
                style: const TextStyle(color: Pal.inkSoft, fontWeight: FontWeight.w700)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(p.name, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
                Text(
                  [if (extra.isNotEmpty) extra.join(', '), if (p.memberId != null) tr('Also a party member'), '+91 ${p.tenDigits}']
                      .join(' · '),
                  style: const TextStyle(color: Pal.muted, fontSize: 12.5),
                ),
              ],
            ),
          ),
          _CallButton(person: p),
          if (canRemove)
            PopupMenuButton<String>(
              icon: const Icon(Icons.more_vert_rounded, color: Pal.muted),
              onSelected: (_) => _remove(context),
              itemBuilder: (_) => [PopupMenuItem(value: 'remove', child: Text(tr('Remove from unit')))],
            ),
        ],
      ),
    );
  }

  Future<void> _remove(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('${tr('Remove')} ${role.person.name}?'),
        content: Text(tr('They leave this unit and can no longer open it. Their record is kept with today\'s date.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Cancel'))),
          FilledButton(style: orgFilledButton, onPressed: () => Navigator.pop(c, true), child: Text(tr('Remove'))),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    await runMemberAction(context, () => MassOrgStore.instance.removeMember(role),
        done: '${role.person.name} ${tr('removed from the unit.')}');
  }
}

class _UnitRow extends StatelessWidget {
  const _UnitRow({required this.unit, required this.line, required this.onTap, this.warn = false});

  final MoUnit unit;
  final String line;
  final VoidCallback onTap;
  final bool warn;

  @override
  Widget build(BuildContext context) => PaperCard(
        onTap: onTap,
        padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
        radius: 18,
        child: Row(
          children: [
            _Disc(icon: unit.isCampus ? Icons.school_rounded : (unit.isUnit ? Icons.groups_rounded : Icons.account_tree_rounded)),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(unit.label, style: Pal.serif(size: 16)),
                  const SizedBox(height: 2),
                  Text(line, style: TextStyle(color: warn ? Pal.red : Pal.muted, fontSize: 12.5)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: Pal.red),
          ],
        ),
      );
}

class _LeadersCard extends StatelessWidget {
  const _LeadersCard({required this.unit});

  final MoUnit unit;

  @override
  Widget build(BuildContext context) {
    final office = MassOrgStore.instance.officeAt(unit.id);
    return PaperCard(
      padding: const EdgeInsets.fromLTRB(16, 12, 6, 8),
      radius: 18,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(unit.label, style: Pal.serif(size: 15.5)),
          for (final r in office)
            Row(
              children: [
                Expanded(
                  child: Text('${tr(r.kind.label)}: ${r.person.name}',
                      style: const TextStyle(fontSize: 13.5, color: Pal.inkSoft)),
                ),
                _CallButton(person: r.person),
              ],
            ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------- sheets

/// Adds a member to a unit, or records a new secretary / president.
class _PersonSheet extends StatefulWidget {
  const _PersonSheet.member({required this.unitId}) : kind = MoRoleKind.member;
  const _PersonSheet.office({required this.unitId, required this.kind});

  final String unitId;
  final MoRoleKind kind;

  @override
  State<_PersonSheet> createState() => _PersonSheetState();
}

class _PersonSheetState extends State<_PersonSheet> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  bool _adult = false;
  final Map<String, String> _errors = {};

  bool get _member => widget.kind == MoRoleKind.member;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final digits = _phone.text.replaceAll(RegExp(r'\D'), '');
    setState(() {
      _errors.clear();
      if (_name.text.trim().length < 2) _errors['name'] = 'Enter the full name.';
      if (!RegExp(r'^[6-9]\d{9}$').hasMatch(digits)) _errors['phone'] = 'Enter a 10-digit mobile number.';
      if (!_adult) _errors['adult'] = 'Only people aged 18 or over can be added.';
    });
    if (_errors.isNotEmpty) return;
    final store = MassOrgStore.instance;
    final navigator = Navigator.of(context);
    final name = _name.text.trim();
    final ok = await runMemberAction(
      context,
      () => _member
          ? store.addMember(widget.unitId, name: name, phone: digits, adult: _adult)
          : store.setOffice(widget.unitId, widget.kind, name: name, phone: digits, adult: _adult),
      done: _member ? '$name ${tr('added.')}' : '$name ${tr('is now')} ${tr(widget.kind.label)}.',
    );
    if (ok && mounted) navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final store = MassOrgStore.instance;
    final u = store.unit(widget.unitId);
    final current = _member ? null : store.holder(widget.unitId, widget.kind);
    return OrgSheet(
      title: _member ? 'Add a member' : '${tr('New')} ${tr(widget.kind.label)}',
      subtitle: u.label,
      children: [
        if (current != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              '${current.person.name} ${tr('steps down. Their record is kept.')}',
              style: const TextStyle(color: Pal.muted, fontSize: 13),
            ),
          ),
        TextField(
          controller: _name,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          autocorrect: false,
          decoration: orgInput('Full name', icon: Icons.person_outline_rounded).copyWith(errorText: trn(_errors['name'])),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _phone,
          keyboardType: TextInputType.phone,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)],
          decoration: orgInput('Mobile number', icon: Icons.phone_outlined)
              .copyWith(errorText: trn(_errors['phone']), prefixText: '+91 '),
        ),
        const SizedBox(height: 14),
        ConsentTile(
          value: _adult,
          text: 'This person is 18 or over',
          error: _errors['adult'],
          onChanged: (v) => setState(() {
            _adult = v;
            _errors.remove('adult');
          }),
        ),
        FormNote(
          icon: Icons.phone_iphone_rounded,
          text: _member
              ? 'They sign in with this number. They see their unit\'s programmes, not reports or other members.'
              : 'They sign in with this number and look after this committee from today.',
        ),
        const FormNote(
          text: 'Only the name and mobile number are kept. No address, caste or religion.',
        ),
        const SizedBox(height: 16),
        SendButton(
          label: _member ? 'Add member' : 'Save',
          icon: _member ? Icons.person_add_alt_1_rounded : Icons.check_rounded,
          ready: _name.text.trim().length > 1 && _phone.text.length == 10 && _adult,
          onPressed: _save,
        ),
      ],
    );
  }
}

/// The secretary names the reporter: one person from this committee or below.
class _ReporterSheet extends StatefulWidget {
  const _ReporterSheet({required this.unitId});

  final String unitId;

  @override
  State<_ReporterSheet> createState() => _ReporterSheetState();
}

class _ReporterSheetState extends State<_ReporterSheet> {
  String _query = '';

  Future<void> _pick(String? personId, String done) async {
    final navigator = Navigator.of(context);
    final ok = await runMemberAction(context, () => MassOrgStore.instance.setReporter(widget.unitId, personId), done: done);
    if (ok && mounted) navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final store = MassOrgStore.instance;
    final u = store.unit(widget.unitId);
    final current = store.holder(widget.unitId, MoRoleKind.reporter);
    final secretary = store.holder(widget.unitId, MoRoleKind.secretary)?.person.id;
    final q = _query.trim().toLowerCase();
    final people = [
      for (final p in store.peopleUnder(widget.unitId))
        if (p.id != secretary && (q.isEmpty || p.name.toLowerCase().contains(q) || p.tenDigits.contains(q))) p,
    ];
    return OrgSheet(
      title: 'Reporter',
      subtitle: '${u.label} · ${tr('logs programmes with photos on the day')}',
      children: [
        TextField(
          autocorrect: false,
          onChanged: (v) => setState(() => _query = v),
          decoration: orgInput('Name or phone number', icon: Icons.search_rounded),
        ),
        const SizedBox(height: 10),
        if (people.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Text(
              u.isUnit ? 'Add members first, then name one of them.' : 'No one found.',
              style: const TextStyle(color: Pal.muted),
            ),
          ),
        for (final p in people.take(40))
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              p.id == current?.person.id ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
              color: p.id == current?.person.id ? Pal.red : Pal.muted,
            ),
            title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text('+91 ${p.tenDigits}'),
            onTap: p.id == current?.person.id ? null : () => _pick(p.id, '${p.name} ${tr('is now the reporter.')}'),
          ),
        if (current != null) ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(
            style: orgOutlinedButton,
            icon: const Icon(Icons.person_remove_alt_1_rounded),
            label: Text(tr('No reporter')),
            onPressed: () => _pick(null, tr('Reporter removed.')),
          ),
        ],
      ],
    );
  }
}
