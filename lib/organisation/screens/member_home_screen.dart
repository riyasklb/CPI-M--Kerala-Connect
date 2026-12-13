import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../data/org_models.dart';
import '../data/org_repository.dart';
import '../data/org_session.dart';
import '../org_tiles.dart';
import '../org_ui.dart';
import '../../home/party_style.dart';
import '../utils/org_format.dart' show relativeDay;
import '../../chat/chat_list_screen.dart';
import '../../chat/chat_service.dart';
import 'meetings_screen.dart';
import 'tasks_screen.dart';
import 'complaints_screen.dart';
import '../widgets/member_sheet.dart';
import '../widgets/org_visuals.dart';
import '../widgets/account_actions.dart';
import 'local_issues_screen.dart';
import 'polls_screen.dart';
import 'birthdays_screen.dart';
import '../../l10n/l10n.dart';
import '../../app_features.dart';

/// Party tab for an ordinary branch member: their membership card, branch,
/// meetings, own tasks, branch circulars and fellow members. Read-only
/// except for updating their own tasks.
class MemberHomeScreen extends StatelessWidget {
  const MemberHomeScreen({super.key});

  /// Stable, made-up membership number for the demo member.
  static String membershipNumber(Member m) {
    final n = m.id.codeUnits.fold<int>(7, (sum, c) => (sum * 31 + c) % 9000);
    return 'EKM-FK-${(n + 1000).toString()}';
  }

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final session = OrgSession.instance;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: ListenableBuilder(
        listenable: Listenable.merge([repo, session, ChatService.instance]),
        builder: (context, _) {
          final me = session.me;
          final branch = session.unit;
          final path = repo.pathTo(branch.id);
          final secretary = repo.secretaryOf(branch.id);
          final next = repo.nextMeetingFor(branch.id);
          final lastHeld = repo.heldMeetings(branch.id).firstOrNull;
          final myTasks = repo.actionsAssignedTo(me.id);
          final circulars = repo.circularsTo(branch.id).take(3).toList();
          final others = [
            for (final s in branch.seats)
              if (s.memberId != me.id) (member: repo.member(s.memberId), role: s.role),
          ];
          var step = 0;
          Widget reveal(Widget child) => FadeSlideIn(index: step++, child: child);

          return ListView(
            key: ValueKey(me.id),
            padding: const EdgeInsets.only(bottom: 130),
            children: [
              LightHeader(title: tr('Party'), subtitle: branch.name),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    reveal(_MembershipCard(
                      member: me,
                      number: membershipNumber(me),
                      branch: branch,
                      local: path.length >= 2 ? path[path.length - 2] : null,
                    )),
                    const SizedBox(height: 22),
                    reveal(const StarTitle('Meetings & work')),
                    const SizedBox(height: 10),
                    reveal(TileGrid(children: [
                      if (AppFeatures.meetings)
                        ModuleTile(
                          icon: Icons.event_note_rounded,
                          color: Pal.voters,
                          title: 'Meetings',
                          subtitle: next == null
                              ? 'Branch meetings and general body'
                              : '${tr('Next')}: ${relativeDay(next.startsAt)}',
                          onTap: () => openAsPage(context, const OrgMeetingsScreen()),
                        ),
                      if (AppFeatures.tasks)
                        ModuleTile(
                          icon: Icons.assignment_turned_in_rounded,
                          color: Pal.gold,
                          title: 'My tasks',
                          subtitle: myTasks.where((a) => !a.isDone).isEmpty
                              ? 'Nothing given to you'
                              : '${myTasks.where((a) => !a.isDone).length} ${tr('open')}',
                          alert: myTasks.any((a) => a.isOverdue),
                          onTap: () => openAsPage(context, const OrgTasksScreen()),
                        ),
                      if (AppFeatures.chat)
                        ModuleTile(
                          icon: Icons.forum_rounded,
                          color: Pal.media,
                          title: 'Chats',
                          subtitle: 'Your branch group',
                          count: ChatService.instance.totalUnread,
                          onTap: () => openAsPage(context, const ChatListScreen()),
                        ),
                    ])),
                    const SizedBox(height: 22),
                    reveal(const OrgSectionTitle('Your branch')),
                    const SizedBox(height: 10),
                    reveal(OrgCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Icon(branch.level.icon, color: branch.level.color),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      branch.name,
                                      style: const TextStyle(
                                        color: OrgColors.text,
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    Text(
                                      unitPathLabel(branch) ?? branch.place,
                                      style: const TextStyle(
                                        color: OrgColors.muted,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          if (secretary != null) ...[
                            const Divider(height: 22, color: OrgColors.line),
                            _PersonRow(
                              member: secretary,
                              role: CommitteeRole.secretary.labelAt(branch.level),
                            ),
                          ],
                        ],
                      ),
                    )),
                    const SizedBox(height: 22),
                    reveal(const OrgSectionTitle('Quick actions')),
                    const SizedBox(height: 10),
                    reveal(Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _Shortcut(
                            icon: Icons.forum_rounded,
                            title: 'Local issues',
                            subtitle: 'Report a problem in your area',
                            onTap: () => openLocalIssues(context),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _Shortcut(
                            icon: Icons.how_to_vote_rounded,
                            title: 'Quick polls',
                            subtitle: 'Vote on your committee\'s questions',
                            onTap: () => openPolls(context),
                          ),
                        ),
                      ],
                    )),
                    if (myDistrict() != null) ...[
                      const SizedBox(height: 10),
                      reveal(_Shortcut(
                        icon: Icons.outgoing_mail,
                        title: 'Complaint',
                        subtitle: 'Straight to the district secretary. Nobody in between sees it.',
                        onTap: () => openComplaints(context),
                      )),
                    ],
                    const BirthdaysCard(padding: EdgeInsets.only(top: 22)),
                    if (AppFeatures.meetings) ...[
                    const SizedBox(height: 22),
                    reveal(const OrgSectionTitle('Meetings')),
                    const SizedBox(height: 10),
                    if (next == null && lastHeld == null)
                      const EmptyHint(
                        icon: Icons.event_busy_rounded,
                        message: 'No branch meetings yet.',
                      ),
                    if (next != null)
                      reveal(Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: MeetingTile(meeting: next),
                      )),
                    if (lastHeld != null) ...[
                      const Padding(
                        padding: EdgeInsets.only(bottom: 6),
                        child: Text(
                          'LATEST MINUTES',
                          style: TextStyle(
                            color: OrgColors.muted,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ),
                      reveal(MeetingTile(meeting: lastHeld)),
                    ],
                    ],
                    if (AppFeatures.tasks) ...[
                    const SizedBox(height: 22),
                    reveal(OrgSectionTitle(
                      'My tasks',
                      trailing: Text(
                        '${myTasks.length} open',
                        style: const TextStyle(color: OrgColors.muted, fontSize: 12.5),
                      ),
                    )),
                    const SizedBox(height: 10),
                    if (myTasks.isEmpty)
                      const EmptyHint(
                        icon: Icons.task_alt_rounded,
                        message: 'Nothing assigned to you right now.',
                      )
                    else
                      for (final a in myTasks)
                        reveal(Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: ActionTile(action: a),
                        )),
                    ],
                    if (OrgSession.instance.receivesCirculars && circulars.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      reveal(const OrgSectionTitle('Circulars to your branch')),
                      const SizedBox(height: 10),
                      for (final c in circulars)
                        reveal(Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: CircularTile(circular: c, viewingUnitId: branch.id),
                        )),
                    ],
                    const SizedBox(height: 12),
                    reveal(OrgSectionTitle(
                      'Branch members',
                      trailing: Text(
                        '${branch.seats.length}',
                        style: const TextStyle(color: OrgColors.muted, fontSize: 12.5),
                      ),
                    )),
                    const SizedBox(height: 10),
                    reveal(OrgCard(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                      child: Column(
                        children: [
                          for (var i = 0; i < others.length; i++) ...[
                            if (i > 0) const Divider(height: 1, color: OrgColors.line),
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: _PersonRow(
                                member: others[i].member,
                                role: others[i].role.labelAt(branch.level),
                              ),
                            ),
                          ],
                        ],
                      ),
                    )),
                    const SizedBox(height: 16),
                    const Text(
                      'Members see their own branch only. The branch secretary '
                      'receives the State circulars.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: OrgColors.muted, fontSize: 11.5),
                    ),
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

class _Header extends StatelessWidget {
  const _Header({required this.member, required this.branch});

  final Member member;
  final OrgUnit branch;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Container(
      decoration: const BoxDecoration(
        gradient: OrgColors.header,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(20, top + 12, 16, 22),
      child: Row(
        children: [
          InitialsAvatar(member: member, size: 50, onDark: true),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Hello,',
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 13),
                ),
                Text(
                  member.name,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 21,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  'Branch Member · ${branch.name}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 12.5),
                ),
              ],
            ),
          ),
          Material(
            color: Colors.white.withValues(alpha: 0.14),
            shape: StadiumBorder(side: BorderSide(color: Colors.white.withValues(alpha: 0.4))),
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: () => openProfile(context),
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.person_outline_rounded, color: Colors.white, size: 17),
                    SizedBox(width: 4),
                    Text(
                      'Profile',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Digital membership card.
class _MembershipCard extends StatelessWidget {
  const _MembershipCard({
    required this.member,
    required this.number,
    required this.branch,
    required this.local,
  });

  final Member member;
  final String number;
  final OrgUnit branch;
  final OrgUnit? local;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFD01414), Color(0xFF8E0606), Color(0xFF5D0000)],
        ),
        boxShadow: [
          BoxShadow(
            color: OrgColors.deepRed.withValues(alpha: 0.3),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SizedBox(
                width: 30,
                height: 28,
                child: Image.asset(
                  'assets/images/cpim_emblem.png',
                  errorBuilder: (_, __, ___) =>
                      const Icon(Icons.star_rounded, color: Colors.white),
                ),
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'CPI(M) MEMBERSHIP',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Text(
                  'Active member',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            member.name,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'No. $number',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.85),
              fontSize: 13,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _CardField(
                  label: 'Branch',
                  value: branch.name.replaceAll(' Branch', ''),
                ),
              ),
              if (local != null)
                Expanded(
                  child: _CardField(
                    label: 'Local committee',
                    value: local!.place,
                  ),
                ),
              Expanded(
                child: _CardField(label: 'Member since', value: '${member.memberSince}'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CardField extends StatelessWidget {
  const _CardField({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          tr(label).toUpperCase(),
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.65),
            fontSize: 9.5,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.6,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

/// Name, role and call / WhatsApp buttons.
class _PersonRow extends StatelessWidget {
  const _PersonRow({required this.member, required this.role});

  final Member member;
  final String role;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => showMemberSheet(context, member.id),
      child: Row(
        children: [
          InitialsAvatar(member: member, size: 38),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  member.name,
                  style: const TextStyle(
                    color: OrgColors.text,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(role, style: const TextStyle(color: OrgColors.muted, fontSize: 12)),
              ],
            ),
          ),
          IconButton(
            tooltip: tr('Call ${member.name}'),
            visualDensity: VisualDensity.compact,
            onPressed: () => contactMember(context, member, ContactMethod.call),
            icon: const Icon(Icons.call_rounded, color: OrgColors.success, size: 21),
          ),
          IconButton(
            tooltip: tr('WhatsApp ${member.name}'),
            visualDensity: VisualDensity.compact,
            onPressed: () => contactMember(context, member, ContactMethod.whatsapp),
            icon: const Icon(Icons.chat_rounded, color: Color(0xFF1FA855), size: 21),
          ),
        ],
      ),
    );
  }
}


/// A square shortcut on the member's Party tab.
class _Shortcut extends StatelessWidget {
  const _Shortcut({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: OrgColors.cardTop,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          constraints: const BoxConstraints(minHeight: 118),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: OrgColors.line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: OrgColors.brandRed.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: OrgColors.brandRed, size: 20),
              ),
              const SizedBox(height: 10),
              Text(title,
                  style: const TextStyle(color: OrgColors.text, fontSize: 15, fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(subtitle, style: const TextStyle(color: OrgColors.muted, fontSize: 12, height: 1.3)),
            ],
          ),
        ),
      ),
    );
  }
}
