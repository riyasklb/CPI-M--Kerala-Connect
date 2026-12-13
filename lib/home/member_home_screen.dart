import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../chat/chat_list_screen.dart';
import '../chat/chat_service.dart';
import '../geography/geo_repository.dart';
import '../l10n/l10n.dart';
import '../l10n/language_picker.dart';
import '../organisation/data/org_models.dart';
import '../organisation/data/org_repository.dart';
import '../organisation/data/org_session.dart';
import '../organisation/org_routes.dart';
import '../organisation/screens/circulars_screen.dart';
import '../organisation/screens/polls_screen.dart' show OpenPollBanner;
import '../organisation/screens/task_list_screen.dart';
import '../organisation/utils/org_format.dart';
import '../organisation/widgets/account_actions.dart';
import '../organisation/widgets/meeting_attendance.dart' show isCalledTo;
import 'home_pages.dart' show openNewsPost;
import 'party_style.dart';
import 'public_content.dart';
import 'public_updates_screen.dart' show openPublicEvent;

/// Home for a signed-in member: who they are, what waits for them today,
/// the four modules, and the latest from the party. Light, ivory and white;
/// red only for the emblem and what needs attention.
class HomeDashboard extends StatelessWidget {
  const HomeDashboard({super.key, required this.onOpenTab});

  /// Switches the bottom bar to 'Party', 'Voters', 'Study' or 'Media'.
  final void Function(String tab) onOpenTab;

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good morning,';
    if (h < 17) return 'Good afternoon,';
    return 'Good evening,';
  }

  String _roleLine() {
    final s = OrgSession.instance;
    final unit = s.unit;
    return switch (s.role) {
      SessionRole.secretary => '${tr(unit.level == OrgLevel.branch ? 'Branch Secretary' : 'Secretary')} · ${unit.name}',
      SessionRole.committeeMember => '${tr('Committee member')} · ${unit.name}',
      SessionRole.branchMember => '${tr('Member')} · ${unit.name}',
      _ => unit.name,
    };
  }

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final session = OrgSession.instance;
    final content = PublicContent.instance;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: ListenableBuilder(
        listenable: Listenable.merge([repo, session, content, ChatService.instance, GeoRepository.instance, AppLanguage.instance]),
        builder: (context, _) {
          final me = session.me;
          final hasVoters = GeoRepository.instance.hasAccess;
          final news = content.publishedPosts.take(3).toList();
          final programme = content.nextEvent;
          final top = MediaQuery.paddingOf(context).top;
          return ColoredBox(
            color: Pal.ivory,
            child: Column(
              children: [
                // ---- top bar, pinned
                Container(
                  padding: EdgeInsets.fromLTRB(16, top + 8, 16, 10),
                  color: Pal.ivory,
                  child: Row(
                  children: [
                    const PartyEmblem(size: 30),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('CPI(M)', style: Pal.serif(size: 19, height: 1.1)),
                          Text('KERALA CONNECT', style: Pal.eyebrow(size: 8.6)),
                        ],
                      ),
                    ),
                    HairlineButton(
                      icon: Icons.translate_rounded,
                      onTap: () => showLanguagePicker(context),
                      tooltip: tr('Language'),
                    ),
                    const SizedBox(width: 8),
                    HairlineButton(
                      icon: Icons.forum_rounded,
                      badge: ChatService.instance.totalUnread,
                      tooltip: tr('Chats'),
                      onTap: () => openAsPage(context, const ChatListScreen()),
                    ),
                    const SizedBox(width: 8),
                    InkWell(
                      onTap: () => openProfile(context),
                      customBorder: const CircleBorder(),
                      child: Container(
                        width: 40,
                        height: 40,
                        alignment: Alignment.center,
                        decoration: const BoxDecoration(shape: BoxShape.circle, gradient: Pal.hero),
                        child: Text(me.initials,
                            style: Pal.serif(size: 15, color: Pal.goldLight)),
                      ),
                    ),
                  ],
                ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(18, 10, 18, 120),
                    children: [
                // ---- greeting
                _GreetingCard(greeting: _greeting(), name: me.name, role: _roleLine()),
                const OpenPollBanner(padding: EdgeInsets.only(top: 14)),
                const SizedBox(height: 28),
                // ---- today
                const StarTitle('Today'),
                const SizedBox(height: 12),
                const _TodayCard(),
                const SizedBox(height: 30),
                // ---- modules
                const StarTitle('Your work'),
                const SizedBox(height: 12),
                if (!hasVoters) ...[
                  _WideModule(onTap: () => onOpenTab('Party')),
                  const SizedBox(height: 10),
                ],
                TileGrid(children: [
                  if (hasVoters)
                    ModuleTile(
                      emblem: true,
                      color: Pal.party,
                      title: 'Party',
                      subtitle: 'Meetings, tasks, circulars, members',
                      onTap: () => onOpenTab('Party'),
                    ),
                  if (hasVoters)
                    ModuleTile(
                      icon: Icons.how_to_vote_rounded,
                      color: Pal.voters,
                      title: 'Voters',
                      subtitle: 'Booths, houses and families',
                      onTap: () => onOpenTab('Voters'),
                    ),
                  ModuleTile(
                    icon: Icons.menu_book_rounded,
                    color: Pal.study,
                    title: 'Study',
                    subtitle: 'Classes, documents, books',
                    onTap: () => onOpenTab('Study'),
                  ),
                  ModuleTile(
                    icon: Icons.campaign_rounded,
                    color: Pal.media,
                    title: 'Media',
                    subtitle: 'News, posters and videos to share',
                    onTap: () => onOpenTab('Media'),
                  ),
                ]),
                if (news.isNotEmpty) ...[
                  const SizedBox(height: 30),
                  StarTitle('From the party', action: tr('See all'), onAction: () => onOpenTab('Media')),
                  const SizedBox(height: 8),
                  PaperCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        for (final (i, n) in news.indexed) ...[
                          if (i > 0) const Divider(height: 1, thickness: 0.6, indent: 92, color: Pal.line),
                          InkWell(
                            onTap: () => openNewsPost(context, n),
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Row(
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(12),
                                    child: SizedBox(
                                      width: 68,
                                      height: 56,
                                      child: PublicImage(
                                        n.imagePath,
                                        cacheWidth: 220,
                                        fallback: Container(
                                          color: Pal.cream,
                                          alignment: Alignment.center,
                                          child: const PartyEmblem(size: 26),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(n.title,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: Pal.serif(size: 15, height: 1.3)),
                                        const SizedBox(height: 3),
                                        Text(n.meta,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(color: Pal.muted, fontSize: 11.5)),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
                if (programme != null) ...[
                  const SizedBox(height: 30),
                  const StarTitle('Next programme'),
                  const SizedBox(height: 8),
                  PaperCard(
                    onTap: () => openPublicEvent(context, programme),
                    child: Row(
                      children: [
                        _DateBlock(date: programme.startsAt),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(programme.title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: Pal.serif(size: 16)),
                              const SizedBox(height: 2),
                              Text('${formatTime(programme.startsAt)} · ${programme.venue}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: Pal.muted, fontSize: 12.5)),
                            ],
                          ),
                        ),
                        const Icon(Icons.chevron_right_rounded, color: Pal.muted),
                      ],
                    ),
                  ),
                ],
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// The Party module as one wide card (when the modules don't pair up).
class _WideModule extends StatelessWidget {
  const _WideModule({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PaperCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(16, 16, 12, 16),
      child: Row(
        children: [
          const ModuleBadge(emblem: true, color: Pal.party, size: 50),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Party', style: Pal.serif(size: 20)),
                const SizedBox(height: 2),
                const Text('Meetings, tasks, circulars, members, reports',
                    style: TextStyle(color: Pal.muted, fontSize: 12.5, height: 1.35)),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: Pal.muted.withValues(alpha: 0.8)),
        ],
      ),
    );
  }
}

class _GreetingCard extends StatelessWidget {
  const _GreetingCard({required this.greeting, required this.name, required this.role});

  final String greeting;
  final String name;
  final String role;

  @override
  Widget build(BuildContext context) {
    const ivoryText = Color(0xFFFBF5EC);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: Pal.hero,
        borderRadius: BorderRadius.circular(26),
        boxShadow: [
          BoxShadow(color: const Color(0xFF2E1916).withValues(alpha: 0.26), blurRadius: 30, offset: const Offset(0, 14)),
        ],
      ),
      child: Stack(
        children: [
          // The emblem, very faint, as a watermark.
          Positioned(
            right: -30,
            top: -14,
            child: PartyEmblem(size: 190, color: Pal.goldLight.withValues(alpha: 0.07)),
          ),
          // A fine gold frame just inside the edge.
          Positioned.fill(
            child: Container(
              margin: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Pal.goldLight.withValues(alpha: 0.20), width: 0.8),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(greeting,
                    style: const TextStyle(color: Pal.goldLight, fontSize: 13, fontWeight: FontWeight.w500, letterSpacing: 0.3)),
                const SizedBox(height: 4),
                Text(name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Pal.serif(size: 30, color: ivoryText, height: 1.15)),
                const SizedBox(height: 18),
                Row(
                  children: [
                    const PartyStar(size: 9, color: Pal.goldLight),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(role,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: ivoryText.withValues(alpha: 0.78),
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                              letterSpacing: 0.2)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// What waits for the member: the next meeting they are called to, their
/// tasks this week, circulars still current. One tap to each.
class _TodayCard extends StatelessWidget {
  const _TodayCard();

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final session = OrgSession.instance;
    final meId = session.memberId;
    final next = repo
        .upcomingMeetings()
        .where((m) => daysFromToday(m.startsAt) >= 0 && (isCalledTo(m) || session.runs(m.unitId)))
        .firstOrNull;
    final mine = meId == null ? <ActionItem>[] : repo.actionsAssignedTo(meId).where((a) => !a.isDone).toList();
    final late = mine.where((a) => a.isOverdue).length;
    final week = mine.where((a) => !a.isOverdue && daysFromToday(a.due) <= 7).length;
    final circulars = session.receivesCirculars
        ? repo.circularsTo(session.unitId).where((c) => daysFromToday(c.dueBy) >= 0).length
        : 0;
    final rows = <Widget>[
      if (next != null)
        _TodayRow(
          icon: Icons.event_rounded,
          color: Pal.voters,
          title: next.title,
          detail: '${relativeDay(next.startsAt)}, ${formatTime(next.startsAt)} · ${next.venue}',
          onTap: () => openMeeting(context, next.id),
        ),
      if (late > 0 || week > 0)
        _TodayRow(
          icon: Icons.assignment_turned_in_rounded,
          color: late > 0 ? Pal.red : Pal.gold,
          title: late > 0
              ? '$late ${tr(late == 1 ? 'task past its date' : 'tasks past their date')}'
              : '$week ${tr(week == 1 ? 'task due this week' : 'tasks due this week')}',
          detail: late > 0 && week > 0 ? '$week ${tr('more due this week')}' : tr('Tap to update how it is going'),
          alert: late > 0,
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => TaskListScreen(
              title: tr('My tasks'),
              subtitle: tr('Given to you'),
              load: () => repo.actionsAssignedTo(meId!).where((a) => !a.isDone).toList()
                ..sort((a, b) => a.due.compareTo(b.due)),
            ),
          )),
        ),
      if (circulars > 0)
        _TodayRow(
          icon: Icons.mark_email_unread_rounded,
          color: Pal.media,
          title: '$circulars ${tr(circulars == 1 ? 'circular to act on' : 'circulars to act on')}',
          detail: tr('From the State Committee'),
          onTap: () => Navigator.of(context)
              .push(MaterialPageRoute<void>(builder: (_) => const CircularsScreen())),
        ),
    ];
    return PaperCard(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: rows.isEmpty
          ? const Padding(
              padding: EdgeInsets.all(16),
              child: Row(
                children: [
                  Icon(Icons.check_circle_rounded, color: Color(0xFF1E8E4E)),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text('Nothing waiting for you today.',
                        style: TextStyle(color: Pal.ink, fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
            )
          : Column(
              children: [
                for (final (i, r) in rows.indexed) ...[
                  if (i > 0) const Divider(height: 1, thickness: 0.6, indent: 68, color: Pal.line),
                  r,
                ],
              ],
            ),
    );
  }
}

class _TodayRow extends StatelessWidget {
  const _TodayRow({
    required this.icon,
    required this.color,
    required this.title,
    required this.detail,
    required this.onTap,
    this.alert = false,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String detail;
  final VoidCallback onTap;
  final bool alert;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 13, 10, 13),
        child: Row(
          children: [
            ModuleBadge(icon: icon, color: color, size: 38),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          color: alert ? Pal.red : Pal.ink, fontWeight: FontWeight.w600, fontSize: 14.5)),
                  Text(detail,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Pal.muted, fontSize: 12.2)),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, size: 20, color: Pal.muted.withValues(alpha: 0.7)),
          ],
        ),
      ),
    );
  }
}

class _DateBlock extends StatelessWidget {
  const _DateBlock({required this.date});

  final DateTime date;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 54,
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: Pal.cream.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Pal.line, width: 0.8),
      ),
      child: Column(
        children: [
          Text(monthShort(date).toUpperCase(), style: Pal.eyebrow(color: Pal.gold, size: 10)),
          Text('${date.day}', style: Pal.serif(size: 24, height: 1.15)),
          Text(weekdayShort(date), style: const TextStyle(color: Pal.muted, fontSize: 11)),
        ],
      ),
    );
  }
}
