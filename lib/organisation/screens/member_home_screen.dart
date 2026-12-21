import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;
import 'package:flutter/services.dart';

import '../../app_features.dart';
import '../../chat/chat_list_screen.dart';
import '../../chat/chat_service.dart';
import '../../home/party_style.dart';
import '../../l10n/l10n.dart';
import '../data/org_models.dart';
import '../data/org_repository.dart';
import '../data/org_session.dart';
import '../org_routes.dart';
import '../org_ui.dart';
import '../utils/org_format.dart' show daysFromToday, relativeDay;
import '../widgets/account_actions.dart' show openProfile;
import '../widgets/member_sheet.dart';
import '../widgets/org_visuals.dart';
import 'birthdays_screen.dart';
import 'circulars_screen.dart';
import 'committee_detail_screen.dart' show CommitteeTab;
import 'complaints_screen.dart';
import 'meetings_screen.dart';
import 'org_search_screen.dart';
import 'polls_screen.dart';
import 'tasks_screen.dart';

/// Party tab for an ordinary branch member, in the same shape as the
/// secretary's: the membership card, the branch and its secretary, four
/// tiles, then one quiet list. Each thing is shown once; the meetings and
/// tasks themselves are behind their tiles (and on Home's Today card).
class MemberHomeScreen extends StatelessWidget {
  const MemberHomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final session = OrgSession.instance;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: ListenableBuilder(
        listenable: Listenable.merge([repo, session, ChatService.instance, Polls.instance, Birthdays.instance]),
        builder: (context, _) {
          final me = session.me;
          final branch = session.unit;
          final path = repo.pathTo(branch.id);
          final local = path.length >= 2 ? path[path.length - 2] : null;
          final secretary = repo.secretaryOf(branch.id);
          final next = repo.nextMeetingFor(branch.id);
          final open = repo.actionsAssignedTo(me.id).where((a) => !a.isDone).toList();
          final late = open.where((a) => a.isOverdue).length;
          final circulars = session.receivesCirculars
              ? repo.circularsFor(me.id).where((c) => daysFromToday(c.dueBy) >= 0).length
              : 0;
          final chats = ChatService.instance.totalUnread;
          final polls = Polls.instance;
          final pollOpen = polls.items.any((p) => p.isOpen);

          var step = 0;
          Widget reveal(Widget child) => FadeSlideIn(index: step++, child: child);

          final tiles = <ModuleTile>[
            if (AppFeatures.meetings)
              ModuleTile(
                icon: Icons.calendar_month_rounded,
                sketch: 'assets/images/home/tile_meetings.webp',
                title: 'Meetings',
                subtitle: next == null ? 'No date yet' : '${tr('Next')}: ${relativeDay(next.startsAt)}',
                onTap: () => openAsPage(context, const OrgMeetingsScreen()),
              ),
            if (AppFeatures.tasks)
              ModuleTile(
                icon: Icons.assignment_turned_in_rounded,
                sketch: 'assets/images/home/tile_tasks.webp',
                title: 'My tasks',
                subtitle: late > 0
                    ? '$late ${tr('overdue')}'
                    : open.isEmpty
                        ? 'Nothing given to you'
                        : '${open.length} ${tr('open')}',
                alert: late > 0,
                onTap: () => openAsPage(context, const OrgTasksScreen()),
              ),
            if (session.receivesCirculars)
              ModuleTile(
                icon: Icons.mail_rounded,
                sketch: 'assets/images/home/tile_circulars.webp',
                title: 'Circulars',
                subtitle: circulars == 0 ? 'From the State' : '$circulars ${tr('to act on')}',
                count: circulars,
                onTap: () => Navigator.of(context)
                    .push(MaterialPageRoute<void>(builder: (_) => const CircularsScreen())),
              ),
            if (AppFeatures.chat)
              ModuleTile(
                icon: Icons.forum_rounded,
                sketch: 'assets/images/home/tile_chats.webp',
                title: 'Chats',
                subtitle: chats == 0 ? 'Your branch group' : '$chats ${tr('unread')}',
                count: chats,
                onTap: () => openAsPage(context, const ChatListScreen()),
              ),
          ];

          final more = <ModuleTile>[
            ModuleTile(
              icon: Icons.contacts_rounded,
              sketch: 'assets/images/home/tile_committees.webp',
              title: 'Branch members',
              subtitle: '${branch.seats.length} ${tr('in this branch')}',
              onTap: () => openCommittee(context, branch.id, tab: CommitteeTab.members),
            ),
            if (pollOpen)
              ModuleTile(
                icon: Icons.how_to_vote_rounded,
                sketch: 'assets/images/home/tile_polls.webp',
                title: 'Quick polls',
                subtitle: polls.waiting > 0 ? '${polls.waiting} ${tr('waiting for your vote')}' : 'Vote on questions',
                count: polls.waiting,
                onTap: () => openPolls(context),
              ),
            if (canSendComplaint())
              ModuleTile(
                icon: Icons.outgoing_mail,
                sketch: 'assets/images/home/tile_complaints.webp',
                title: 'Complaint',
                subtitle: 'Straight to the district secretary',
                onTap: () => openComplaints(context),
              ),
            if (Birthdays.instance.thisWeek.isNotEmpty) birthdaysTile(context),
          ];

          return RedWavePage(
            child: PullToRefreshList(
              key: ValueKey(me.id),
              padding: const EdgeInsets.only(bottom: 130),
              children: [
                LightHeader(
                  title: tr('Party'),
                  subtitle: branch.name,
                  trailing: HairlineButton(
                    icon: Icons.search_rounded,
                    tooltip: tr('Search'),
                    onTap: () => Navigator.of(context)
                        .push(MaterialPageRoute<void>(builder: (_) => const OrgSearchScreen())),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 10, 18, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      reveal(_MembershipCard(member: me)),
                      const SizedBox(height: 14),
                      reveal(_BranchCard(branch: branch, local: local, secretary: secretary)),
                      if (tiles.isNotEmpty) ...[
                        const SizedBox(height: 28),
                        reveal(const StarTitle('Meetings & work')),
                        const SizedBox(height: 14),
                        reveal(TileGrid(children: tiles)),
                      ],
                      const SizedBox(height: 28),
                      reveal(const StarTitle('More')),
                      const SizedBox(height: 14),
                      reveal(ModuleList(items: more)),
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

/// The membership card: name, the real membership number and the year
/// the member joined. Red, like the committee card on a secretary's tab.
class _MembershipCard extends StatelessWidget {
  const _MembershipCard({required this.member});

  final Member member;

  @override
  Widget build(BuildContext context) {
    final number = member.membershipNumber.trim();
    final radius = BorderRadius.circular(24);
    TextStyle label() => TextStyle(
          color: Colors.white.withValues(alpha: 0.72),
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.8,
        );
    const value = TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w700, letterSpacing: 0.3);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(color: Pal.redDeep.withValues(alpha: 0.32), blurRadius: 28, offset: const Offset(0, 12)),
        ],
      ),
      child: Material(
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: const BoxDecoration(gradient: Pal.hero),
          child: InkWell(
            onTap: () => openProfile(context),
            child: Stack(
              children: [
                // A soft sheen across the card, like light on a flag.
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Colors.white.withValues(alpha: 0.0),
                          Colors.white.withValues(alpha: 0.10),
                          Colors.white.withValues(alpha: 0.0),
                          Colors.white.withValues(alpha: 0.07),
                          Colors.white.withValues(alpha: 0.0),
                        ],
                        stops: const [0.30, 0.45, 0.58, 0.72, 0.86],
                      ),
                    ),
                  ),
                ),
                // The emblem, faint, in the corner.
                const Positioned(
                  right: -14,
                  bottom: -18,
                  child: Opacity(opacity: 0.10, child: PartyEmblem(size: 130, color: Colors.white)),
                ),
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const PartyEmblem(size: 26, color: Colors.white),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text('CPI(M) MEMBER', style: label().copyWith(fontSize: 11.5, letterSpacing: 1.2)),
                          ),
                          const Icon(Icons.chevron_right_rounded, size: 24, color: Colors.white),
                        ],
                      ),
                      const SizedBox(height: 16),
                      m.Text(
                        member.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: Pal.serifFont,
                          fontFamilyFallback: Pal.serifFallback,
                          letterSpacing: -0.3,
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.w600,
                          height: 1.2,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Container(height: 1, color: Colors.white.withValues(alpha: 0.18)),
                      const SizedBox(height: 14),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (number.isNotEmpty)
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(tr('Membership no.').toUpperCase(), style: label()),
                                  const SizedBox(height: 3),
                                  m.Text(number, maxLines: 1, overflow: TextOverflow.ellipsis, style: value),
                                ],
                              ),
                            ),
                          if (member.memberSince > 0)
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(tr('Member since').toUpperCase(), style: label()),
                                  const SizedBox(height: 3),
                                  m.Text('${member.memberSince}', style: value),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ],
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

/// The member's branch, the committee above it, and the branch secretary
/// with Call and WhatsApp.
class _BranchCard extends StatelessWidget {
  const _BranchCard({required this.branch, required this.local, required this.secretary});

  final OrgUnit branch;
  final OrgUnit? local;
  final Member? secretary;

  @override
  Widget build(BuildContext context) {
    final s = secretary;
    return PaperCard(
      padding: const EdgeInsets.fromLTRB(16, 16, 10, 14),
      onTap: () => openCommittee(context, branch.id),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(color: Pal.redSoft, borderRadius: BorderRadius.circular(13)),
                child: Icon(branch.level.icon, size: 21, color: Pal.red),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Your branch',
                        style: TextStyle(color: Pal.red, fontSize: 12, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 1),
                    Text(branch.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Pal.serif(size: 17, weight: FontWeight.w600)),
                    if (local != null)
                      Text('${tr('Under')} ${tr(local!.name)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Pal.muted, fontSize: 12.5)),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: Pal.muted),
            ],
          ),
          if (s != null) ...[
            const Padding(
              padding: EdgeInsets.only(top: 14, bottom: 10, right: 6),
              child: Divider(height: 1, color: Pal.line),
            ),
            Row(
              children: [
                InkWell(
                  onTap: () => showMemberSheet(context, s.id),
                  borderRadius: BorderRadius.circular(24),
                  child: InitialsAvatar(member: s, size: 40),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      m.Text(s.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Pal.ink, fontSize: 14.5, fontWeight: FontWeight.w700)),
                      Text(CommitteeRole.secretary.labelAt(branch.level),
                          style: const TextStyle(color: Pal.muted, fontSize: 12.5)),
                    ],
                  ),
                ),
                _RoundAction(
                  icon: Icons.call_rounded,
                  color: const Color(0xFF1E8E4E),
                  soft: const Color(0xFFE6F4EC),
                  tooltip: tr('Call'),
                  onTap: () => contactMember(context, s, ContactMethod.call),
                ),
                const SizedBox(width: 8),
                _RoundAction(
                  icon: Icons.chat_rounded,
                  color: const Color(0xFF1FA855),
                  soft: const Color(0xFFE6F4EC),
                  tooltip: 'WhatsApp',
                  onTap: () => contactMember(context, s, ContactMethod.whatsapp),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _RoundAction extends StatelessWidget {
  const _RoundAction({
    required this.icon,
    required this.color,
    required this.soft,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final Color soft;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: soft,
        shape: const CircleBorder(),
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: SizedBox(width: 42, height: 42, child: Icon(icon, size: 20, color: color)),
        ),
      ),
    );
  }
}
