import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../backend/backend.dart';
import '../backend/push_service.dart';
import '../home/page_bar.dart';
import '../home/party_style.dart';
import '../l10n/l10n.dart';
import '../l10n/language_picker.dart';
import '../organisation/org_ui.dart';
import '../organisation/utils/org_format.dart';
import '../organisation/widgets/org_visuals.dart' show FadeSlideIn;
import '../organisation/widgets/refresh_list.dart';
import 'mass_org_campaigns.dart';
import 'mass_org_party.dart' show orgColor;
import 'mass_org_programmes.dart';
import 'mass_org_reports.dart';
import '../organisation/screens/meetings_screen.dart' show MonthCalendarView;
import 'mass_org_profile.dart';
import 'mass_org_screens.dart' show MassOrgCommitteeView, MoLeadersCard;
import 'mass_org_store.dart';

// The DYFI / SFI space as tabs, laid out like the rest of the app:
//   office-bearers and the reporter: Home · Programmes · Committee · Share
//   members:                         Home · Programmes · Share
// Home puts first what needs doing today; the other tabs hold the full
// lists. Red for DYFI, blue for SFI.

enum _Tab { home, committee, programmes, media }

/// The DYFI / SFI space. Full screen for DYFI / SFI people; a page with a
/// back button for party members who also hold a DYFI / SFI position.
class MassOrgTabs extends StatefulWidget {
  const MassOrgTabs({super.key, this.asPage = false});

  final bool asPage;

  @override
  State<MassOrgTabs> createState() => _MassOrgTabsState();
}

class _MassOrgTabsState extends State<MassOrgTabs> {
  _Tab _tab = _Tab.home;
  String? _unitId;

  @override
  void initState() {
    super.initState();
    if (!widget.asPage) {
      // A tapped notice opens its programme or report now.
      WidgetsBinding.instance.addPostFrameCallback((_) => PushService.instance.homeReady(true));
    }
  }

  @override
  void dispose() {
    if (!widget.asPage) PushService.instance.homeReady(false);
    super.dispose();
  }

  void _go(_Tab t) {
    HapticFeedback.selectionClick();
    setState(() => _tab = t);
  }

  Future<void> _chooseUnit(List<MoUnit> units) async {
    final store = MassOrgStore.instance;
    final picked = await showOrgSheet<String>(
      context,
      OrgSheet(
        title: 'Your committees',
        children: [
          for (final u in units)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(
                backgroundColor: orgColor(u.orgId).withValues(alpha: 0.12),
                child: Icon(Icons.groups_rounded, color: orgColor(u.orgId)),
              ),
              title: Text(u.label, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text('${store.orgShort(u.orgId)} · ${[for (final k in store.myKindsAt(u.id)) tr(k.label)].join(', ')}'),
              trailing: u.id == _unitId ? Icon(Icons.check_rounded, color: orgColor(u.orgId)) : null,
              onTap: () => Navigator.of(context).pop(u.id),
            ),
        ],
      ),
    );
    if (picked != null && mounted) setState(() => _unitId = picked);
  }

  @override
  Widget build(BuildContext context) {
    final page = ListenableBuilder(
      listenable: Listenable.merge([MassOrgStore.instance, AppLanguage.instance]),
      builder: (context, _) {
        final store = MassOrgStore.instance;
        if (!store.loaded && store.loading) {
          return const Center(child: CircularProgressIndicator(color: Pal.red));
        }
        final units = store.myUnits;
        if (units.isEmpty) return _NoPosition(asPage: widget.asPage);
        final unit = units.firstWhere((u) => u.id == _unitId, orElse: () => units.first);
        _unitId = unit.id;
        final office = store.seesBelow(unit.id);
        const tabs = _Tab.values;
        final accent = orgColor(unit.orgId);
        final body = switch (_tab) {
          _Tab.home => _HomeTab(
              unit: unit,
              asPage: widget.asPage,
              onTab: _go,
              onSwitch: units.length > 1 ? () => _chooseUnit(units) : null,
            ),
          _Tab.committee => MassOrgCommitteeView(unitId: unit.id),
          _Tab.programmes => _ProgrammesTab(unit: unit),
          _Tab.media => _MediaTab(unit: unit),
        };
        return Stack(
          children: [
            Positioned.fill(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                child: KeyedSubtree(key: ValueKey('${_tab.name}-${unit.id}'), child: body),
              ),
            ),
            Positioned(
              left: 13,
              right: 13,
              bottom: MediaQuery.paddingOf(context).bottom + 2,
              child: _BottomNav(
                tabs: tabs,
                selected: _tab,
                accent: accent,
                onTap: _go,
                badges: {
                  _Tab.home: office ? _needs(store, unit.id).length : 0,
                  _Tab.media: _toShare(store, unit).length,
                },
              ),
            ),
          ],
        );
      },
    );
    return Scaffold(backgroundColor: Pal.page, body: page);
  }
}

/// What waits for an office-bearer, most pressing first.
List<_Need> _needs(MassOrgStore store, String unitId) {
  final out = <_Need>[];
  final due = MassOrgStore.dueMonth;
  if (store.canReport(unitId)) {
    final r = store.reportFor(unitId, due);
    if (r == null || !r.isSent) {
      final (status, color) = reportStatus(r, due);
      out.add(_Need(
        icon: Icons.assignment_late_rounded,
        color: color,
        text: '${monthName(due)} ${tr('report')} · $status',
        open: (c) => openReport(c, unitId, due),
      ));
    }
  }
  final notSent = [
    for (final b in store.reportingBelow(unitId))
      if (!(store.reportFor(b.id, due)?.isSent ?? false)) b,
  ];
  if (notSent.isNotEmpty && store.seesBelow(unitId)) {
    out.add(_Need(
      icon: Icons.hourglass_empty_rounded,
      color: Pal.red,
      text: '${notSent.length} ${tr(notSent.length == 1 ? 'committee has not sent the' : 'committees have not sent the')} '
          '${monthName(due)} ${tr('report')}',
      open: (c) => _push(c, 'At a glance', OverviewSection(unitId: unitId)),
    ));
  }
  final lead = store.isLeadership(unitId);
  final worried = [
    for (final b in store.reportingBelow(unitId))
      if ((store.reportFor(b.id, due)?.isSent ?? false) && store.reportFor(b.id, due)!.mood == 'serious') b,
  ];
  if (worried.isNotEmpty && lead) {
    out.add(_Need(
      icon: Icons.warning_amber_rounded,
      color: Pal.red,
      text: '${worried.length} ${tr(worried.length == 1 ? 'report says Serious' : 'reports say Serious')}: '
          '${worried.map((w) => w.label).join(', ')}',
      open: (c) => _push(c, 'At a glance', OverviewSection(unitId: unitId)),
    ));
  }
  for (final p in store.needingOutcome(unitId).where((p) => !lead || p.unitId == unitId).take(3)) {
    out.add(_Need(
      icon: Icons.add_a_photo_rounded,
      color: Pal.red,
      text: '${tr('Add what happened')}: ${p.title}',
      open: (c) => openProgramme(c, p.id),
    ));
  }
  return out;
}

class _Need {
  const _Need({required this.icon, required this.color, required this.text, required this.open});
  final IconData icon;
  final Color color;
  final String text;
  final void Function(BuildContext) open;
}

void _push(BuildContext context, String title, Widget child) => pushMoPage(context, title, child);

// --------------------------------------------------------------- page frame

/// Header (back / language / sign out, big title, coloured rule) over the
/// red wave, with pull to refresh.
class _Frame extends StatelessWidget {
  const _Frame({
    required this.title,
    required this.subtitle,
    required this.accent,
    required this.children,
    this.home = false,
    this.asPage = false,
    this.onSubtitleTap,
    this.action,
  });

  final String title;
  final String subtitle;
  final Color accent;
  final List<Widget> children;
  final bool home;
  final bool asPage;
  final VoidCallback? onSubtitleTap;
  final Widget? action;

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
                if (asPage && home) ...[
                  HairlineButton(
                    icon: Icons.arrow_back_rounded,
                    size: 42,
                    tooltip: tr('Back'),
                    onTap: () => Navigator.of(context).maybePop(),
                  ),
                ],
                const Spacer(),
                if (action != null) action!,
                if (home) ...[
                  const SizedBox(width: 10),
                  HairlineButton(
                    icon: Icons.translate_rounded,
                    size: 42,
                    tooltip: tr('Language'),
                    onTap: () => showLanguagePicker(context),
                  ),
                  if (!asPage) ...[
                    const SizedBox(width: 10),
                    HairlineButton(
                      icon: Icons.logout_rounded,
                      size: 42,
                      tooltip: tr('Sign out'),
                      onTap: () => _signOut(context),
                    ),
                  ],
                ],
              ],
            ),
            const SizedBox(height: 12),
            Text(title, style: Pal.serif(size: 32)),
            const SizedBox(height: 6),
            Container(width: 34, height: 3, color: accent),
            const SizedBox(height: 8),
            GestureDetector(
              onTap: onSubtitleTap,
              child: Row(
                children: [
                  Flexible(
                    child: Text(subtitle,
                        style: const TextStyle(color: Pal.muted, fontStyle: FontStyle.italic, fontSize: 14)),
                  ),
                  if (onSubtitleTap != null) ...[
                    const SizedBox(width: 6),
                    Icon(Icons.swap_horiz_rounded, size: 18, color: accent),
                  ],
                ],
              ),
            ),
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

class _NoPosition extends StatelessWidget {
  const _NoPosition({required this.asPage});

  final bool asPage;

  @override
  Widget build(BuildContext context) => _Frame(
        title: 'DYFI · SFI',
        subtitle: tr('Your committee'),
        accent: Pal.red,
        home: true,
        asPage: asPage,
        children: [
          PaperCard(
            child: Text(
              MassOrgStore.instance.failed
                  ? 'Could not load. Pull down to try again.'
                  : 'You hold no DYFI or SFI position now. Ask your unit secretary.',
              style: const TextStyle(color: Pal.muted, height: 1.4),
            ),
          ),
        ],
      );
}

// ------------------------------------------------------------------- Home

class _HomeTab extends StatelessWidget {
  const _HomeTab({required this.unit, required this.asPage, required this.onTab, this.onSwitch});

  final MoUnit unit;
  final bool asPage;
  final void Function(_Tab) onTab;
  final VoidCallback? onSwitch;

  static String _greeting() {
    final h = DateTime.now().hour;
    return h < 12 ? 'Good morning,' : (h < 17 ? 'Good afternoon,' : 'Good evening,');
  }

  @override
  Widget build(BuildContext context) {
    final store = MassOrgStore.instance;
    final accent = orgColor(unit.orgId);
    final office = store.seesBelow(unit.id);
    final canLog = store.canLog(unit.id);
    final mine = store.myKindsAt(unit.id);
    final lead = store.isLeadership(unit.id);
    // A State or district committee: its own programmes, not every unit's.
    final upcoming = [for (final p in store.upcomingFor(unit.id)) if (!lead || p.unitId == unit.id) p];
    final next = upcoming.firstOrNull;
    final campaigns = [for (final c in store.campaignsFor(unit.id)) if (c.isRunning) c];
    final needs = office ? _needs(store, unit.id) : const <_Need>[];
    final toShare = _toShare(store, unit);
    final me = store.me;
    final top = MediaQuery.paddingOf(context).top;
    var step = 0;
    Widget reveal(Widget w) => FadeSlideIn(index: step++, child: w);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: RedWavePage(
        child: PullToRefreshList(
          onRefresh: () => MassOrgStore.instance.load(),
          padding: EdgeInsets.fromLTRB(18, top + 8, 18, 120),
          children: [
            // The app bar of the party Home: brand, language, profile.
            Row(
              children: [
                if (asPage) ...[
                  HairlineButton(
                    icon: Icons.arrow_back_rounded,
                    size: 42,
                    tooltip: tr('Back'),
                    onTap: () => Navigator.of(context).maybePop(),
                  ),
                  const SizedBox(width: 10),
                ],
                _OrgBadge(orgId: unit.orgId, accent: accent),
                const Spacer(),
                HairlineButton(
                  icon: Icons.translate_rounded,
                  size: 42,
                  tooltip: tr('Language'),
                  onTap: () => showLanguagePicker(context),
                ),
                const SizedBox(width: 10),
                GestureDetector(
                  onTap: () => openMoProfile(context, asPage: asPage),
                  child: CircleAvatar(
                    radius: 21,
                    backgroundColor: accent.withValues(alpha: 0.12),
                    child: Text(_initials(me?.name ?? ''),
                        style: TextStyle(color: accent, fontWeight: FontWeight.w700, fontSize: 14)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 22),
            Text(tr(_greeting()), style: Pal.serif(size: 20, color: Pal.inkSoft, weight: FontWeight.w400)),
            Text(me?.name ?? '', style: Pal.serif(size: 30)),
            const SizedBox(height: 6),
            Container(width: 34, height: 3, color: accent),
            const SizedBox(height: 8),
            GestureDetector(
              onTap: onSwitch,
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      '${[for (final k in mine) tr(k.label)].join(', ')} · ${unit.label}',
                      style: const TextStyle(color: Pal.muted, fontStyle: FontStyle.italic, fontSize: 14),
                    ),
                  ),
                  if (onSwitch != null) ...[
                    const SizedBox(width: 6),
                    Icon(Icons.swap_horiz_rounded, size: 18, color: accent),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 20),
            if (office && needs.isNotEmpty) ...[
              reveal(const StarTitle('Needs you')),
              const SizedBox(height: 10),
              reveal(PaperCard(
                padding: EdgeInsets.zero,
                radius: 18,
                child: Column(
                  children: [
                    for (final (i, n) in needs.indexed) ...[
                      if (i > 0) const Divider(height: 1, thickness: 0.6, indent: 54, color: Pal.line),
                      InkWell(
                        onTap: () => n.open(context),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 13, 10, 13),
                          child: Row(
                            children: [
                              Icon(n.icon, color: n.color, size: 22),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Text(n.text,
                                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14, height: 1.3)),
                              ),
                              const Icon(Icons.chevron_right_rounded, color: Pal.muted),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              )),
              const SizedBox(height: 22),
            ],
            if (lead) ...[
              reveal(StarTitle('${tr('This month in')} ${_place(unit)}')),
              const SizedBox(height: 10),
              reveal(_Pulse(unit: unit, accent: accent)),
              const SizedBox(height: 22),
            ],
            if (!lead || next != null) ...[
              reveal(StarTitle(
                lead ? 'Our committee\'s programmes' : 'Next programme',
                action: upcoming.length > 1 ? '${tr('All')} (${upcoming.length})' : null,
                onAction: () => onTab(_Tab.programmes),
              )),
              const SizedBox(height: 10),
              reveal(next == null ? _NoNext(unit: unit, canLog: canLog) : _NextCard(programme: next, accent: accent)),
              const SizedBox(height: 10),
            ],
            if (canLog && (next != null || lead))
              reveal(OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: accent,
                  side: BorderSide(color: accent.withValues(alpha: 0.4)),
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                icon: const Icon(Icons.add_rounded),
                label: Text(tr('Plan a programme')),
                onPressed: () => showPlanProgramme(context, unit.id),
              )),
            if (campaigns.isNotEmpty) ...[
              const SizedBox(height: 14),
              for (final c in campaigns.take(2))
                reveal(Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _CampaignBanner(campaign: c, accent: accent),
                )),
            ],
            const SizedBox(height: 18),
            // "Your work", as on the party Home.
            reveal(const StarTitle('Your work')),
            const SizedBox(height: 12),
            reveal(_CommitteeHero(unit: unit, accent: accent, onTap: () => onTab(_Tab.committee))),
            const SizedBox(height: 12),
            reveal(TileGrid(children: [
              ModuleTile(
                icon: Icons.event_available_rounded,
                title: 'Programmes',
                subtitle: '${upcoming.length} ${tr('coming up')}',
                onTap: () => onTab(_Tab.programmes),
              ),
              ModuleTile(
                icon: Icons.play_circle_filled_rounded,
                title: 'Media',
                subtitle: toShare.isEmpty ? tr('Posts to share') : '${toShare.length} ${tr('new to share')}',
                count: toShare.length,
                onTap: () => onTab(_Tab.media),
              ),
              if (office && store.isReportingUnit(unit.id))
                ModuleTile(
                  icon: Icons.assignment_rounded,
                  title: 'Monthly report',
                  subtitle: reportLine(unit.id),
                  alert: !(store.reportFor(unit.id, MassOrgStore.dueMonth)?.isSent ?? false),
                  onTap: () => pushMoPage(context, 'Monthly report', ReportSection(unitId: unit.id)),
                ),
              if (office && store.hasReportingBelow(unit.id))
                ModuleTile(
                  icon: Icons.dashboard_rounded,
                  title: 'At a glance',
                  subtitle: '${store.reportingBelow(unit.id).length} '
                      '${tr(store.levelOf(store.reportingBelow(unit.id).first)?.plural ?? 'below')}',
                  onTap: () => pushMoPage(context, 'At a glance', OverviewSection(unitId: unit.id)),
                ),
              if (store.campaignsFor(unit.id).isNotEmpty || store.canStartCampaign(unit.id))
                ModuleTile(
                  icon: Icons.campaign_rounded,
                  title: 'Campaigns',
                  subtitle: campaigns.isEmpty ? tr('None running') : '${campaigns.length} ${tr('running')}',
                  onTap: () => pushMoPage(context, 'Campaigns', CampaignSection(unitId: unit.id)),
                ),
            ])),
            if (!office && unit.parentId != null) ...[
              const SizedBox(height: 24),
              reveal(const StarTitle('Who leads you')),
              const SizedBox(height: 10),
              for (final a in unit.ancestors.reversed.take(3))
                if (store.hasUnit(a) && store.officeAt(a).isNotEmpty)
                  reveal(Padding(padding: const EdgeInsets.only(bottom: 10), child: MoLeadersCard(unit: store.unit(a)))),
            ],
          ],
        ),
      ),
    );
  }
}

String _initials(String name) {
  final parts = name.replaceAll('.', ' ').split(' ').where((p) => p.trim().isNotEmpty).toList();
  if (parts.isEmpty) return '?';
  final first = parts.length > 1 ? parts[parts.length - 2] : parts.first;
  return (first[0] + parts.last[0]).toUpperCase();
}

/// "DYFI · KERALA CONNECT", where the party Home has its logo.
class _OrgBadge extends StatelessWidget {
  const _OrgBadge({required this.orgId, required this.accent});

  final String orgId;
  final Color accent;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(color: accent, borderRadius: BorderRadius.circular(11)),
            child: Icon(orgId == 'sfi' ? Icons.school_rounded : Icons.groups_rounded, color: Colors.white, size: 21),
          ),
          const SizedBox(width: 9),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(MassOrgStore.instance.orgShort(orgId),
                  style: TextStyle(color: accent, fontWeight: FontWeight.w800, fontSize: 17, height: 1.0)),
              const SizedBox(height: 2),
              const Text('KERALA CONNECT',
                  style: TextStyle(color: Pal.muted, fontSize: 8.5, letterSpacing: 2.2, fontWeight: FontWeight.w600)),
            ],
          ),
        ],
      );
}

/// The big card of "Your work": the person's committee, like the Party card
/// on the party Home.
class _CommitteeHero extends StatelessWidget {
  const _CommitteeHero({required this.unit, required this.accent, required this.onTap});

  final MoUnit unit;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final store = MassOrgStore.instance;
    final below = store.below(unit.id);
    final units = below.where((u) => u.isUnit).length;
    final committees = below.length - units;
    final office = store.officeAt(unit.id).length;
    final members = store.canSeeMembers(unit.id) || store.membersUnder(unit.id) > 0 ? store.membersUnder(unit.id) : null;
    Widget stat(String n, String label) => Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(n, style: Pal.number(size: 20, color: Colors.white)),
              Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 11.5)),
            ],
          ),
        );
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 16, 14, 16),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [accent, Color.lerp(accent, Colors.black, 0.3)!],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(22),
          boxShadow: Pal.soft,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(13)),
                  child: const Icon(Icons.account_tree_rounded, color: Colors.white),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(tr('Committee'), style: Pal.serif(size: 20, color: Colors.white)),
                      Text(unit.label, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 12.5)),
                    ],
                  ),
                ),
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white.withValues(alpha: 0.6))),
                  child: const Icon(Icons.chevron_right_rounded, color: Colors.white, size: 20),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                stat('$office', tr('Office-bearers')),
                if (committees > 0) stat('$committees', tr('Committees')),
                if (units > 0) stat('$units', tr('Units')),
                if (members != null) stat('$members', tr('Members')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// "Kerala", "Malappuram": the committee's name without the level.
String _place(MoUnit u) => u.label.replaceAll(RegExp(r'\s*(State|District)\s+Committee$'), '').trim();

/// For a State or district committee: the month across everything below.
class _Pulse extends StatelessWidget {
  const _Pulse({required this.unit, required this.accent});

  final MoUnit unit;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final store = MassOrgStore.instance;
    final now = DateTime.now();
    final monthStart = DateTime(now.year, now.month);
    final from30 = now.subtract(const Duration(days: 30));
    final progs = [for (final p in store.programmesUnder(unit.id)) if (!p.isCancelled) p];
    final held = progs.where((p) => p.isHeld && !p.startsAt.isBefore(monthStart)).toList();
    final tookPart = held.fold<int>(0, (s, p) => s + (p.attended ?? 0));
    final coming = progs.where((p) => p.isOpen).length;
    final units = [for (final u in store.below(unit.id)) if (u.isUnit) u];
    final active = {for (final p in progs) if (p.startsAt.isAfter(from30) && p.startsAt.isBefore(now)) p.unitId};
    final activeUnits = units.where((u) => active.contains(u.id)).length;
    final due = MassOrgStore.dueMonth;
    final below = store.reportingBelow(unit.id);
    final sent = below.where((b) => store.reportFor(b.id, due)?.isSent ?? false).length;
    Widget stat(String n, String label) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(12)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(n, style: Pal.number(size: 19, color: Colors.white)),
                Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 11.5)),
              ],
            ),
          ),
        );
    return GestureDetector(
      onTap: () => _push(context, 'At a glance', OverviewSection(unitId: unit.id)),
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [accent, Color.lerp(accent, Colors.black, 0.3)!],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(22),
          boxShadow: Pal.soft,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                stat('${held.length}', tr('Held')),
                const SizedBox(width: 8),
                stat('$tookPart', tr('Took part')),
                const SizedBox(width: 8),
                stat('$coming', tr('Coming up')),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '$sent ${tr('of')} ${below.length} ${tr(store.levelOf(below.first)?.plural ?? 'below')} '
                    '${tr('sent the')} ${monthName(due)} ${tr('report')}',
                    style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                ),
                const Icon(Icons.chevron_right_rounded, color: Colors.white),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: below.isEmpty ? 0 : sent / below.length,
                minHeight: 6,
                backgroundColor: Colors.white.withValues(alpha: 0.2),
                valueColor: const AlwaysStoppedAnimation(Colors.white),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '$activeUnits ${tr('of')} ${units.length} ${tr('units held a programme in the last 30 days')}',
              style: TextStyle(color: Colors.white.withValues(alpha: 0.88), fontSize: 12.5),
            ),
          ],
        ),
      ),
    );
  }
}

class _NextCard extends StatelessWidget {
  const _NextCard({required this.programme, required this.accent});

  final MoProgramme programme;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final store = MassOrgStore.instance;
    final p = programme;
    final answer = store.myAnswer(p);
    final invited = store.isInvited(p);
    final other = store.hasUnit(p.unitId) ? store.unit(p.unitId).label : '';
    Future<void> set(String? a) async {
      HapticFeedback.selectionClick();
      try {
        await store.respond(p, a);
      } catch (e) {
        if (context.mounted) showOrgSnack(context, e.toString());
      }
    }

    Widget choice(String value, String label, IconData icon) {
      final on = answer == value;
      return Expanded(
        child: GestureDetector(
          onTap: () => set(on ? null : value),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.symmetric(vertical: 11),
            decoration: BoxDecoration(
              color: on ? Colors.white : Colors.white.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white.withValues(alpha: on ? 1 : 0.45)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 18, color: on ? accent : Colors.white),
                const SizedBox(width: 6),
                Text(tr(label), style: TextStyle(color: on ? accent : Colors.white, fontWeight: FontWeight.w700)),
              ],
            ),
          ),
        ),
      );
    }

    return GestureDetector(
      onTap: () => openProgramme(context, p.id),
      child: Container(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [accent, Color.lerp(accent, Colors.black, 0.3)!],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(22),
          boxShadow: Pal.soft,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${weekdayShort(p.startsAt)}, ${formatDayMonth(p.startsAt)} · ${formatTime(p.startsAt)} · ${relativeDay(p.startsAt)}',
                    style: TextStyle(color: Colors.white.withValues(alpha: 0.88), fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                ),
                const Icon(Icons.chevron_right_rounded, color: Colors.white),
              ],
            ),
            const SizedBox(height: 4),
            Text(p.title, style: Pal.serif(size: 22, color: Colors.white, height: 1.2)),
            const SizedBox(height: 4),
            Text(
              [if (p.venue.isNotEmpty) p.venue, other, '${p.going} ${tr('coming')}'].join(' · '),
              style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 13),
            ),
            if (p.campaign.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(20)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.campaign_rounded, size: 14, color: Colors.white),
                    const SizedBox(width: 5),
                    Text(p.campaign, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            ],
            if (invited) ...[
              const SizedBox(height: 14),
              Row(
                children: [
                  choice('yes', 'I\'ll come', Icons.check_rounded),
                  const SizedBox(width: 10),
                  choice('no', 'Can\'t come', Icons.close_rounded),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _NoNext extends StatelessWidget {
  const _NoNext({required this.unit, required this.canLog});

  final MoUnit unit;
  final bool canLog;

  @override
  Widget build(BuildContext context) => PaperCard(
        radius: 20,
        onTap: canLog ? () => showPlanProgramme(context, unit.id) : null,
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(color: orgColor(unit.orgId).withValues(alpha: 0.12), shape: BoxShape.circle),
              child: Icon(canLog ? Icons.add_rounded : Icons.event_available_rounded, color: orgColor(unit.orgId)),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(tr(canLog ? 'Plan a programme' : 'Nothing planned yet'),
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                  const SizedBox(height: 2),
                  Text(
                    tr(canLog
                        ? 'Members get a notice now and reminders the evening before and on the day.'
                        : 'When your unit plans a programme, it shows here with a reminder the day before.'),
                    style: const TextStyle(color: Pal.muted, fontSize: 12.5, height: 1.35),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
}

class _CampaignBanner extends StatelessWidget {
  const _CampaignBanner({required this.campaign, required this.accent});

  final MoCampaign campaign;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final left = campaign.endsOn.difference(DateTime.now()).inDays + 1;
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => openCampaign(context, campaign.id),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 11, 10, 11),
        decoration: BoxDecoration(
          color: accent.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: accent.withValues(alpha: 0.25)),
        ),
        child: Row(
          children: [
            Icon(Icons.campaign_rounded, color: accent),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${tr('Campaign')}: ${campaign.title}',
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                  Text('$left ${tr(left == 1 ? 'day left' : 'days left')}',
                      style: TextStyle(color: accent, fontSize: 12.5, fontWeight: FontWeight.w600)),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: accent),
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------------- Programmes

class _ProgrammesTab extends StatefulWidget {
  const _ProgrammesTab({required this.unit});

  final MoUnit unit;

  @override
  State<_ProgrammesTab> createState() => _ProgrammesTabState();
}

class _ProgrammesTabState extends State<_ProgrammesTab> {
  bool _calendar = false;
  late DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  late DateTime _day = _today;

  static DateTime get _today {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  static bool _same(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  @override
  Widget build(BuildContext context) {
    final unit = widget.unit;
    final store = MassOrgStore.instance;
    final accent = orgColor(unit.orgId);
    final canLog = store.canLog(unit.id);
    final lead = store.isLeadership(unit.id);
    bool own(MoProgramme p) => !lead || p.unitId == unit.id;
    final waiting = [for (final p in store.needingOutcome(unit.id)) if (own(p)) p];
    final upcoming = [for (final p in store.upcomingFor(unit.id)) if (own(p)) p];
    final past = [for (final p in store.pastFor(unit.id)) if (!waiting.contains(p) && own(p)) p];
    final from30 = DateTime.now().subtract(const Duration(days: 30));
    final across = lead
        ? ([for (final p in store.programmesUnder(unit.id)) if (p.isHeld && p.unitId != unit.id && p.startsAt.isAfter(from30)) p]
          ..sort((a, b) => b.startsAt.compareTo(a.startsAt)))
        : const <MoProgramme>[];
    // Everything this person sees, for the calendar.
    final all = {
      for (final p in [...store.upcomingFor(unit.id), ...store.pastFor(unit.id), ...waiting])
        if (!p.isCancelled) p.id: p,
    }.values.toList();
    Widget list(List<MoProgramme> ps) => Column(
          children: [
            for (final p in ps)
              Padding(padding: const EdgeInsets.only(bottom: 10), child: ProgrammeRow(programme: p, unitId: unit.id)),
          ],
        );
    final onDay = [for (final p in all) if (_same(p.startsAt, _day)) p]..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    return _Frame(
      title: tr('Programmes'),
      subtitle: unit.label,
      accent: accent,
      action: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextButton.icon(
            onPressed: () => setState(() => _calendar = !_calendar),
            style: TextButton.styleFrom(foregroundColor: accent),
            icon: Icon(_calendar ? Icons.view_agenda_outlined : Icons.calendar_month_rounded, size: 20),
            label: Text(tr(_calendar ? 'List' : 'Calendar'), style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
          if (canLog) ...[
            const SizedBox(width: 4),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: accent,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(21)),
                minimumSize: const Size(0, 42),
              ),
              icon: const Icon(Icons.add_rounded, size: 20),
              label: Text(tr('Plan')),
              onPressed: () => showPlanProgramme(context, unit.id),
            ),
          ],
        ],
      ),
      children: _calendar
          ? [
              MonthCalendarView(
                month: _month,
                selected: _day,
                today: _today,
                marks: (d) => [
                  if (all.any((p) => _same(p.startsAt, d) && p.unitId == unit.id)) accent,
                  if (all.any((p) => _same(p.startsAt, d) && p.unitId != unit.id)) const Color(0xFF2E8B57),
                ],
                onMonth: (m) => setState(() => _month = m),
                onSelect: (d) => setState(() {
                  _day = d;
                  if (d.month != _month.month || d.year != _month.year) _month = DateTime(d.year, d.month);
                }),
                onToday: () => setState(() {
                  _day = _today;
                  _month = DateTime(_today.year, _today.month);
                }),
              ),
              const SizedBox(height: 10),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 16,
                children: [
                  _Dot(color: accent, label: unit.label),
                  _Dot(color: const Color(0xFF2E8B57), label: tr('Committees above and below')),
                ],
              ),
              const SizedBox(height: 18),
              StarTitle('${weekdayShort(_day)}, ${formatDayMonth(_day)}'),
              const SizedBox(height: 10),
              if (onDay.isEmpty)
                PaperCard(
                  radius: 18,
                  onTap: canLog && !_day.isBefore(_today) ? () => showPlanProgramme(context, unit.id) : null,
                  child: Text(
                    tr(canLog && !_day.isBefore(_today) ? 'Nothing on this day. Tap to plan a programme.' : 'Nothing on this day.'),
                    style: const TextStyle(color: Pal.muted),
                  ),
                )
              else
                list(onDay),
            ]
          : [
              if (waiting.isNotEmpty) ...[
                StarTitle('${tr('Add what happened')} (${waiting.length})'),
                const SizedBox(height: 10),
                list(waiting),
                const SizedBox(height: 16),
              ],
              StarTitle('${tr('Coming up')} (${upcoming.length})'),
              const SizedBox(height: 10),
              if (upcoming.isEmpty) _NoNext(unit: unit, canLog: canLog) else list(upcoming),
              const SizedBox(height: 16),
              StarTitle('${tr('Done')} (${past.length})'),
              const SizedBox(height: 4),
              Text(tr('Last 60 days'), style: const TextStyle(color: Pal.muted, fontSize: 12.5)),
              const SizedBox(height: 10),
              if (past.isEmpty)
                const PaperCard(radius: 18, child: Text('No programme added yet.', style: TextStyle(color: Pal.muted)))
              else
                list(past),
              if (lead) ...[
                const SizedBox(height: 16),
                StarTitle('${tr('Across')} ${_place(unit)} (${across.length})'),
                const SizedBox(height: 4),
                Text(tr('Held by the committees below in the last 30 days.'),
                    style: const TextStyle(color: Pal.muted, fontSize: 12.5)),
                const SizedBox(height: 10),
                if (across.isEmpty)
                  const PaperCard(radius: 18, child: Text('No programme added yet.', style: TextStyle(color: Pal.muted)))
                else
                  list(across.take(25).toList()),
              ],
            ],
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 8, height: 8, decoration: BoxDecoration(shape: BoxShape.circle, color: color)),
          const SizedBox(width: 6),
          Text(label, style: const TextStyle(color: Pal.inkSoft, fontSize: 12)),
        ],
      );
}

// ------------------------------------------------------------------ Media

/// Posts made from this person's programmes and campaigns, newest first:
/// what was done (with its photos), invites to what is coming, campaigns.
List<_Post> _posts(MassOrgStore store, MoUnit unit) {
  final lead = store.isLeadership(unit.id);
  final from = DateTime.now().subtract(const Duration(days: 30));
  final seen = <String>{};
  final done = [
    for (final p in lead ? store.programmesUnder(unit.id) : [...store.pastFor(unit.id), ...store.upcomingFor(unit.id)])
      if (p.isHeld && p.startsAt.isAfter(from) && (p.photos.isNotEmpty || p.outcome.isNotEmpty) && seen.add(p.id)) p,
  ]..sort((a, b) => (b.loggedAt ?? b.startsAt).compareTo(a.loggedAt ?? a.startsAt));
  final invites = [for (final p in store.upcomingFor(unit.id)) if (!lead || p.unitId == unit.id) p].take(5);
  return [
    for (final c in store.campaignsFor(unit.id)) if (c.isRunning) _Post.campaign(c),
    for (final p in done.take(20)) _Post.done(p),
    for (final p in invites) _Post.invite(p),
  ];
}

/// Posts not yet shared from this phone.
List<_Post> _toShare(MassOrgStore store, MoUnit unit) =>
    [for (final p in _posts(store, unit)) if (!store.wasShared(p.key)) p];

class _Post {
  _Post.done(MoProgramme this.programme) : campaign = null, invite = false;
  _Post.invite(MoProgramme this.programme) : campaign = null, invite = true;
  _Post.campaign(MoCampaign this.campaign) : programme = null, invite = false;

  final MoProgramme? programme;
  final MoCampaign? campaign;
  final bool invite;

  String get key => campaign != null ? 'c:${campaign!.id}' : '${invite ? 'i' : 'p'}:${programme!.id}';
}

class _MediaTab extends StatelessWidget {
  const _MediaTab({required this.unit});

  final MoUnit unit;

  @override
  Widget build(BuildContext context) {
    final store = MassOrgStore.instance;
    final accent = orgColor(unit.orgId);
    final posts = _posts(store, unit);
    final fresh = [for (final p in posts) if (!store.wasShared(p.key)) p];
    final shared = [for (final p in posts) if (store.wasShared(p.key)) p];
    return _Frame(
      title: tr('Media'),
      subtitle: '${fresh.length} ${tr('new to share')} · ${shared.length} ${tr('shared')}',
      accent: accent,
      children: [
        if (posts.isEmpty)
          const PaperCard(
            radius: 18,
            child: Text(
              'Nothing to share yet. When your committees add what happened with photos, or a campaign starts, the posts appear here.',
              style: TextStyle(color: Pal.muted, height: 1.4),
            ),
          ),
        for (final p in fresh)
          Padding(padding: const EdgeInsets.only(bottom: 14), child: _PostCard(post: p, accent: accent)),
        if (shared.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 8, 0, 10),
            child: Row(children: [
              const Icon(Icons.check_circle_rounded, color: _whatsappGreen, size: 18),
              const SizedBox(width: 6),
              Text(tr('Shared'), style: Pal.serif(size: 17)),
            ]),
          ),
          for (final p in shared)
            Padding(padding: const EdgeInsets.only(bottom: 14), child: _PostCard(post: p, accent: accent)),
        ],
        const Padding(
          padding: EdgeInsets.fromLTRB(6, 4, 6, 0),
          child: Text(
            'Posts are made from your programmes and campaigns. Photos of children at school programmes should not be shared.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Pal.muted, fontSize: 12),
          ),
        ),
      ],
    );
  }
}

const Color _whatsappGreen = Color(0xFF1FAF55);

/// One post, in the look of the party Media cards: who, when, the picture,
/// the words, and a big share button.
class _PostCard extends StatefulWidget {
  const _PostCard({required this.post, required this.accent});

  final _Post post;
  final Color accent;

  @override
  State<_PostCard> createState() => _PostCardState();
}

class _PostCardState extends State<_PostCard> {
  bool _busy = false;

  String _text() {
    final store = MassOrgStore.instance;
    final post = widget.post;
    final c = post.campaign;
    if (c != null) {
      return [
        c.title,
        if (c.description.isNotEmpty) c.description,
        '${formatDayMonth(c.startsOn)} – ${formatDayMonth(c.endsOn)}',
        '#${c.title.replaceAll(' ', '')}',
        '',
        '${store.orgShort(c.orgId)} ${store.hasUnit(c.unitId) ? store.unit(c.unitId).label : ''}',
      ].join('\n');
    }
    final p = post.programme!;
    final unit = store.hasUnit(p.unitId) ? store.unit(p.unitId).label : '';
    final org = store.orgShort(p.orgId);
    if (post.invite) {
      return [
        '${tr('Join us')}: ${p.title}',
        '${weekdayShort(p.startsAt)}, ${formatDayMonth(p.startsAt)} · ${formatTime(p.startsAt)}',
        if (p.venue.isNotEmpty) p.venue,
        if (p.campaign.isNotEmpty) '#${p.campaign.replaceAll(' ', '')}',
        '',
        '$org $unit',
      ].join('\n');
    }
    return [
      p.title,
      '${formatDayMonth(p.startsAt)}${p.venue.isEmpty ? '' : ' · ${p.venue}'}',
      '${p.attended ?? 0} ${tr('took part')}.',
      if (p.outcome.isNotEmpty) p.outcome,
      if (p.campaign.isNotEmpty) '#${p.campaign.replaceAll(' ', '')}',
      '',
      '$org $unit',
    ].join('\n');
  }

  Future<void> _share({required bool withPhotos}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final p = widget.post.programme;
      final files = <XFile>[];
      if (withPhotos && p != null && !widget.post.invite) {
        for (final path in p.photos.take(4)) {
          final bytes = await MassOrgStore.instance.photoBytes(path);
          if (bytes != null) files.add(XFile.fromData(bytes, mimeType: 'image/jpeg', name: '${files.length + 1}.jpg'));
        }
      }
      final r = await SharePlus.instance.share(ShareParams(text: _text(), files: files.isEmpty ? null : files));
      if (r.status != ShareResultStatus.dismissed) MassOrgStore.instance.markShared(widget.post.key);
    } catch (_) {
      if (mounted) showOrgSnack(context, tr('Could not share. Please try again.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = MassOrgStore.instance;
    final post = widget.post;
    final accent = widget.accent;
    final p = post.programme;
    final c = post.campaign;
    final who = c != null
        ? (store.hasUnit(c.unitId) ? store.unit(c.unitId).label : '')
        : (store.hasUnit(p!.unitId) ? store.unit(p.unitId).label : '');
    final when = c != null
        ? '${tr('Campaign')} · ${formatDayMonth(c.startsOn)} – ${formatDayMonth(c.endsOn)}'
        : post.invite
            ? '${tr('Coming up')} · ${relativeDay(p!.startsAt)}'
            : relativeDay(p!.startsAt);
    final shared = store.wasShared(post.key);
    return Container(
      decoration: BoxDecoration(
        color: Pal.paper,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Pal.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
            child: Row(
              children: [
                Container(width: 4, height: 32, decoration: BoxDecoration(color: accent, borderRadius: BorderRadius.circular(2))),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(who, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: accent, fontWeight: FontWeight.w600, fontSize: 13)),
                      Text(when, style: const TextStyle(color: Pal.muted, fontSize: 11.5)),
                    ],
                  ),
                ),
                if (shared) const Icon(Icons.check_circle_rounded, color: _whatsappGreen, size: 20),
              ],
            ),
          ),
          _PostVisual(post: post, accent: accent),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
            child: Text(
              () {
                final body = _text().split('\n\n').first;
                final hasPhoto = p != null && !post.invite && p.photos.isNotEmpty;
                // Without a photo the coloured poster already shows the title.
                return hasPhoto ? body : body.split('\n').skip(1).join('\n');
              }(),
              maxLines: 6,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14.5, height: 1.45),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            child: Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _busy ? null : () => _share(withPhotos: true),
                    style: FilledButton.styleFrom(
                      backgroundColor: _whatsappGreen,
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(50),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                    ),
                    icon: _busy
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Icon(Icons.chat_rounded, size: 20),
                    label: Text(tr(p != null && p.photos.isNotEmpty && !post.invite ? 'Share with photos' : 'Share')),
                  ),
                ),
                if (p != null) ...[
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 50,
                    height: 50,
                    child: OutlinedButton(
                      onPressed: () => openProgramme(context, p.id),
                      style: OutlinedButton.styleFrom(
                        padding: EdgeInsets.zero,
                        foregroundColor: Pal.ink,
                        side: const BorderSide(color: Pal.line),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      child: Icon(Icons.open_in_new_rounded, size: 20, semanticLabel: tr('Open')),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PostVisual extends StatelessWidget {
  const _PostVisual({required this.post, required this.accent});

  final _Post post;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final store = MassOrgStore.instance;
    final p = post.programme;
    final photo = p != null && !post.invite ? p.photos.firstOrNull : null;
    if (photo != null) {
      return AspectRatio(
        aspectRatio: 4 / 3,
        child: Stack(
          fit: StackFit.expand,
          children: [
            FutureBuilder<String?>(
              future: store.photoUrl(photo),
              builder: (context, snap) => snap.data == null
                  ? Container(color: Pal.cream)
                  : Image.network(snap.data!, fit: BoxFit.cover),
            ),
            if (p!.photos.length > 1)
              Positioned(
                right: 10,
                bottom: 10,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(20)),
                  child: Text('+${p.photos.length - 1}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                ),
              ),
          ],
        ),
      );
    }
    // No photo: a poster-like panel in the organisation's colour.
    final c = post.campaign;
    final big = c?.title ?? p!.title;
    final small = c != null
        ? tr('Campaign')
        : post.invite
            ? '${weekdayShort(p!.startsAt)}, ${formatDayMonth(p.startsAt)} · ${formatTime(p.startsAt)}'
            : '${p!.attended ?? 0} ${tr('took part')}';
    return Container(
      height: 170,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [accent, Color.lerp(accent, Colors.black, 0.35)!],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Icon(c != null ? Icons.campaign_rounded : (post.invite ? Icons.event_rounded : Icons.groups_rounded),
              color: Colors.white.withValues(alpha: 0.85), size: 28),
          const Spacer(),
          Text(small, style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 13, fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text(big, maxLines: 2, overflow: TextOverflow.ellipsis, style: Pal.serif(size: 24, color: Colors.white, height: 1.15)),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------- bottom bar

/// The app's floating pill bar, with the organisation's colour.
class _BottomNav extends StatelessWidget {
  const _BottomNav({
    required this.tabs,
    required this.selected,
    required this.accent,
    required this.onTap,
    this.badges = const {},
  });

  final List<_Tab> tabs;
  final _Tab selected;
  final Color accent;
  final void Function(_Tab) onTap;
  final Map<_Tab, int> badges;

  static (IconData, String) _look(_Tab t) => switch (t) {
        _Tab.home => (Icons.home_rounded, 'Home'),
        _Tab.committee => (Icons.account_tree_rounded, 'Committee'),
        _Tab.programmes => (Icons.event_rounded, 'Programmes'),
        _Tab.media => (Icons.play_circle_filled_rounded, 'Media'),
      };

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 58,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(29),
        boxShadow: [BoxShadow(color: accent.withValues(alpha: 0.14), blurRadius: 28, offset: const Offset(0, 10))],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(29),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(29),
              color: Colors.white.withValues(alpha: 0.95),
              border: Border.all(color: Colors.white, width: 1.2),
            ),
            child: Row(
              children: [
                for (final t in tabs)
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onTap(t),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Badge(
                                isLabelVisible: (badges[t] ?? 0) > 0,
                                label: Text('${badges[t]}'),
                                backgroundColor: const Color(0xFFD50F0F),
                                textColor: Colors.white,
                                offset: const Offset(9, -5),
                                child: Icon(_look(t).$1, size: 23, color: t == selected ? accent : const Color(0xFF4A403B)),
                              ),
                              const SizedBox(height: 2),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  _look(t).$2,
                                  maxLines: 1,
                                  style: TextStyle(
                                    color: t == selected ? accent : const Color(0xFF3A3532),
                                    fontSize: 10.5,
                                    fontWeight: t == selected ? FontWeight.w700 : FontWeight.w500,
                                    height: 1.1,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          Positioned(
                            bottom: 0,
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 240),
                              width: t == selected ? 30 : 0,
                              height: 3,
                              decoration: BoxDecoration(color: accent, borderRadius: BorderRadius.circular(2)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
