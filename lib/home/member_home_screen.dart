import 'dart:async';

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
import '../media/media_feed_screen.dart' show openMediaFeed;
import '../media/media_store.dart' show MediaStore;
import '../notifications/notifications_screen.dart' show openNotifications;
import '../notifications/notifications_store.dart' show Notifications;
import '../organisation/data/org_api.dart' show MeetingReply, OrgApi, OrgApiError;
import '../organisation/org_ui.dart' show showOrgSheet, showOrgSnack;
import '../organisation/widgets/meeting_attendance.dart' show CantAttendSheet, isCalledTo;
import '../organisation/widgets/task_sheet.dart' show showTaskSheet;
import '../organisation/widgets/top_toast.dart' show ToastKind;
import '../organisation/widgets/member_photo.dart' show MemberPhotoImage;
import '../organisation/widgets/refresh_list.dart';
import 'home_pages.dart' show openNewsPost;
import 'party_style.dart';
import 'public_content.dart';

// Colours of the Home screen: white page and cards, party red.
class _C {
  static const Color card = Color(0xFFFFFFFF);
  static const Color red = Color(0xFFB3121B);
  static const Color redDeep = Color(0xFF7E0A0F);
  static const Color redSoft = Color(0xFFF7E3DF);
  static const Color ink = Color(0xFF17110F);
  static const Color body = Color(0xFF3E3430);
  static const Color muted = Color(0xFF6F625B);
  static const Color beige = Color(0xFFF0E1D2);

  static List<BoxShadow> get shadow => [
        BoxShadow(color: const Color(0xFF7A3A2A).withValues(alpha: 0.08), blurRadius: 28, offset: const Offset(0, 12)),
      ];
}

TextStyle _serif(double size, {Color color = _C.ink, FontWeight weight = FontWeight.w700, FontStyle? style, double? height}) =>
    TextStyle(
      fontFamily: 'Fraunces',
      fontFamilyFallback: const ['NotoSerifMalayalam', 'NotoSansMalayalam'],
      fontSize: size,
      fontWeight: weight,
      fontStyle: style,
      color: color,
      height: height,
      letterSpacing: -0.3,
    );

/// Home for a signed-in member: a greeting over the party flag, what waits
/// today, the modules, and the latest from the party.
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

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final session = OrgSession.instance;
    final content = PublicContent.instance;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: ListenableBuilder(
        listenable: Listenable.merge([repo, session, content, ChatService.instance, GeoRepository.instance, AppLanguage.instance, Notifications.instance]),
        builder: (context, _) {
          final me = session.me;
          final hasVoters = GeoRepository.instance.hasAccess;
          final news = content.publishedPosts.take(3).toList();
          return DecoratedBox(
            decoration: const BoxDecoration(color: Pal.page),
            child: Stack(
              children: [
                // The red wave behind the bottom bar.
                const Positioned(left: 0, right: 0, bottom: 0, height: 70, child: _RedWave()),
                PullToRefreshList(
                  padding: EdgeInsets.zero,
                  children: [
                    _Hero(greeting: _greeting(), name: me.name, initials: me.initials, photoPath: me.photoPath),
                    Transform.translate(
                      offset: const Offset(0, -52),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const _TodayCard(),
                            const OpenPollBanner(padding: EdgeInsets.only(top: 14)),
                            const SizedBox(height: 24),
                            _SectionTitle('Your work', onSeeAll: () => onOpenTab('Party')),
                            const SizedBox(height: 12),
                            _PartyBanner(onTap: () => onOpenTab('Party')),
                            if (hasVoters) ...[
                              const SizedBox(height: 14),
                              _WideWhiteCard(
                                icon: Icons.how_to_vote_rounded,
                                title: 'Voters',
                                subtitle: 'Booths, houses and families',
                                onTap: () => onOpenTab('Voters'),
                              ),
                            ],
                            const SizedBox(height: 12),
                            IntrinsicHeight(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Expanded(
                                    child: _SketchTile(
                                      icon: const Icon(Icons.menu_book_outlined, color: _C.red, size: 30),
                                      title: 'Study',
                                      subtitle: 'Classes, documents, books',
                                      sketch: 'assets/images/home/study_sketch.webp',
                                      onTap: () => onOpenTab('Study'),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: _SketchTile(
                                      icon: Container(
                                        width: 38,
                                        height: 38,
                                        decoration: const BoxDecoration(shape: BoxShape.circle, color: _C.redSoft),
                                        child: const Icon(Icons.play_arrow_rounded, color: _C.red, size: 28),
                                      ),
                                      title: 'Media',
                                      subtitle: 'Posts to share, and news',
                                      sketch: 'assets/images/home/rally_sketch.webp',
                                      onTap: () => onOpenTab('Media'),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (news.isNotEmpty) ...[
                              const SizedBox(height: 26),
                              _SectionTitle('From the party', onSeeAll: () => onOpenTab('Media')),
                              const SizedBox(height: 12),
                              for (final n in news) ...[
                                _NewsCard(post: n),
                                const SizedBox(height: 10),
                              ],
                            ],
                            const SizedBox(height: 90),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                // Keeps the clock and battery readable over scrolled content.
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  height: MediaQuery.paddingOf(context).top,
                  child: const ColoredBox(color: Color(0xF5FFFFFF)),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

// ------------------------------------------------------------------ hero

class _Hero extends StatelessWidget {
  const _Hero({required this.greeting, required this.name, required this.initials, this.photoPath});

  final String greeting;
  final String name;
  final String initials;

  /// The member's own photo, shown in the round button at the top.
  final String? photoPath;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final width = MediaQuery.sizeOf(context).width;
    return SizedBox(
      height: top + 300,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // The flag over the rally, fading into the page on the left and
          // at the bottom.
          Positioned(
            right: -width * 0.03,
            top: top + 58,
            width: width * 0.78,
            child: ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (r) => const LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [Color(0x00000000), Color(0x99000000), Color(0xFF000000)],
                stops: [0.0, 0.34, 0.58],
              ).createShader(r),
              child: ShaderMask(
                blendMode: BlendMode.dstIn,
                shaderCallback: (r) => const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFF000000), Color(0xFF000000), Color(0x00000000)],
                  stops: [0.0, 0.72, 1.0],
                ).createShader(r),
                child: Image.asset('assets/images/home/hero_flag.webp', fit: BoxFit.contain),
              ),
            ),
          ),
          // Top bar.
          Positioned(
            left: 20,
            right: 16,
            top: top + 8,
            child: Row(
              children: [
                const PartyEmblem(size: 40, color: _C.red),
                const SizedBox(width: 10),
                Container(width: 1.2, height: 32, color: _C.red.withValues(alpha: 0.8)),
                const SizedBox(width: 10),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text('CPI(M)',
                            maxLines: 1,
                            style: TextStyle(color: _C.red, fontSize: 21, fontWeight: FontWeight.w800, height: 1.05, letterSpacing: 0.2)),
                      ),
                      SizedBox(height: 2),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text('KERALA CONNECT',
                            maxLines: 1,
                            style: TextStyle(color: _C.ink, fontSize: 8.6, fontWeight: FontWeight.w500, letterSpacing: 3.0)),
                      ),
                    ],
                  ),
                ),
                _TopButton(
                  tooltip: tr('Language'),
                  onTap: () => showLanguagePicker(context),
                  child: const Icon(Icons.translate_rounded, size: 18, color: _C.ink),
                ),
                const SizedBox(width: 8),
                _TopButton(
                  tooltip: tr('Chats'),
                  badge: ChatService.instance.totalUnread,
                  onTap: () => openAsPage(context, const ChatListScreen()),
                  child: const Icon(Icons.chat_bubble_rounded, size: 16, color: _C.ink),
                ),
                const SizedBox(width: 8),
                _TopButton(
                  tooltip: tr('Notifications'),
                  badge: Notifications.instance.unread,
                  onTap: () => openNotifications(context),
                  child: const Icon(Icons.notifications_rounded, size: 19, color: _C.ink),
                ),
                const SizedBox(width: 8),
                _TopButton(
                  tooltip: tr('Profile'),
                  color: _C.beige,
                  onTap: () => openProfile(context),
                  child: photoPath == null
                      ? Text(initials, style: const TextStyle(color: _C.ink, fontWeight: FontWeight.w600, fontSize: 13.5))
                      : SizedBox(
                          width: 38,
                          height: 38,
                          child: ClipOval(
                            child: MemberPhotoImage(
                              path: photoPath!,
                              cacheWidth: 120,
                              fallback: Center(
                                child: Text(initials,
                                    style: const TextStyle(color: _C.ink, fontWeight: FontWeight.w600, fontSize: 13.5)),
                              ),
                            ),
                          ),
                        ),
                ),
              ],
            ),
          ),
          // Greeting.
          Positioned(
            left: 24,
            top: top + 112,
            width: width * 0.58,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(greeting, style: _serif(17, color: _C.body, weight: FontWeight.w400)),
                const SizedBox(height: 2),
                Text(name, maxLines: 2, overflow: TextOverflow.ellipsis, style: _serif(30, height: 1.08)),
                const SizedBox(height: 10),
                Container(width: 30, height: 2, color: _C.red),
                const SizedBox(height: 10),
                Text('Together for a Progressive Kerala',
                    maxLines: 2,
                    style: _serif(12.5, color: _C.body, weight: FontWeight.w400, style: FontStyle.italic)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TopButton extends StatelessWidget {
  const _TopButton({required this.child, required this.onTap, this.badge = 0, this.tooltip, this.color});

  final Widget child;
  final VoidCallback onTap;
  final int badge;
  final String? tooltip;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip ?? '',
      child: Badge(
        isLabelVisible: badge > 0,
        label: Text(badge > 99 ? '99+' : '$badge'),
        backgroundColor: _C.red,
        offset: const Offset(-2, 2),
        child: Material(
          color: color ?? Colors.white.withValues(alpha: 0.75),
          shape: const CircleBorder(),
          elevation: 0,
          shadowColor: Colors.transparent,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Container(
              width: 38,
              height: 38,
              alignment: Alignment.center,
              decoration: BoxDecoration(shape: BoxShape.circle, boxShadow: _C.shadow),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

// ----------------------------------------------------------------- today

/// What waits for the member today, each with the thing to do right there:
/// answer the next meeting, update a task, share today's posts, read a
/// circular. Nothing here needs another page to get done.
class _TodayCard extends StatefulWidget {
  const _TodayCard();

  @override
  State<_TodayCard> createState() => _TodayCardState();
}

class _TodayCardState extends State<_TodayCard> {
  /// The member's answers to meetings, by meeting id.
  Map<String, MeetingReply> _replies = const {};

  /// The meeting the answers were last loaded for.
  String? _repliesFor;
  bool _sending = false;

  Future<void> _loadReplies(String meetingId) async {
    _repliesFor = meetingId;
    try {
      final r = await OrgApi.myReplies();
      if (mounted) setState(() => _replies = r);
    } on OrgApiError {
      // The buttons still work; the earlier answer just isn't shown.
    }
  }

  Future<void> _answer(Meeting m, bool coming) async {
    if (_sending) return;
    final MeetingReply? picked = coming
        ? const MeetingReply(coming: true)
        : await showOrgSheet<MeetingReply>(context, CantAttendSheet(meeting: m));
    if (picked == null || !mounted) return;
    setState(() => _sending = true);
    try {
      await OrgApi.reply(m.id, picked);
      if (!mounted) return;
      setState(() => _replies = {..._replies, m.id: picked});
      showOrgSnack(
        context,
        coming ? 'Thank you. See you at the meeting.' : 'Your secretary will see you as on leave.',
        kind: ToastKind.success,
      );
    } on OrgApiError catch (e) {
      if (mounted) showOrgSnack(context, e.message, kind: ToastKind.error, title: 'Not sent');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: MediaStore.instance,
      builder: (context, _) => _build(context),
    );
  }

  Widget _build(BuildContext context) {
    final repo = OrgRepository.instance;
    final session = OrgSession.instance;
    final meId = session.memberId;
    final now = DateTime.now();
    final next = repo
        .upcomingMeetings()
        .where((m) => daysFromToday(m.startsAt) >= 0 && (isCalledTo(m) || session.runs(m.unitId)))
        .firstOrNull;
    final runsNext = next != null && session.runs(next.unitId);
    final canAnswer = next != null &&
        !runsNext &&
        isCalledTo(next) &&
        !next.isHeld &&
        !next.attendanceMarked &&
        next.startsAt.isAfter(now.subtract(const Duration(hours: 3)));
    if (canAnswer && _repliesFor != next.id) unawaited(_loadReplies(next.id));

    final open = meId == null
        ? <ActionItem>[]
        : (repo.actionsAssignedTo(meId).where((a) => !a.isDone).toList()..sort((a, b) => a.due.compareTo(b.due)));
    final soon = open.where((a) => a.isOverdue || daysFromToday(a.due) <= 7).toList();
    final toShare = MediaStore.instance.toShare;
    final circulars = session.receivesCirculars
        ? repo.circularsFor(session.memberId).where((c) => daysFromToday(c.dueBy) >= 0).length
        : 0;

    void openTasks() => Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => TaskListScreen(
            title: tr('My tasks'),
            subtitle: tr('Given to you'),
            load: () => repo.actionsAssignedTo(meId!).where((a) => !a.isDone).toList()
              ..sort((a, b) => a.due.compareTo(b.due)),
          ),
        ));
    void openCirculars() =>
        Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const CircularsScreen()));

    final rows = <Widget>[
      if (soon.isNotEmpty)
        _TodayRow(
          icon: Icons.assignment_turned_in_rounded,
          title: soon.first.title,
          subtitle: [
            _dueLine(soon.first),
            if (soon.length > 1) '+${soon.length - 1} ${tr('more')}',
          ].join(' · '),
          alert: soon.first.isOverdue,
          action: 'Update',
          onAction: () => showTaskSheet(context, soon.first.id),
          onTap: soon.length > 1 ? openTasks : () => showTaskSheet(context, soon.first.id),
        ),
      if (toShare > 0)
        _TodayRow(
          icon: Icons.campaign_rounded,
          title: '$toShare ${tr(toShare == 1 ? 'post to share' : 'posts to share')}',
          subtitle: tr('On WhatsApp, Facebook and Instagram'),
          action: 'Share',
          onAction: () => openMediaFeed(context),
        ),
      if (circulars > 0)
        _TodayRow(
          icon: Icons.mark_email_unread_rounded,
          title: '$circulars ${tr(circulars == 1 ? 'circular to act on' : 'circulars to act on')}',
          subtitle: tr('From the State Committee'),
          action: 'Read',
          onAction: openCirculars,
        ),
    ];

    if (next == null && rows.isEmpty) {
      return _WhiteCard(
        padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
        child: Row(
          children: [
            const _IconBox(icon: Icons.check_circle_outline_rounded),
            const SizedBox(width: 14),
            Container(width: 1.2, height: 46, color: _C.red.withValues(alpha: 0.7)),
            const SizedBox(width: 14),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Today', style: TextStyle(color: _C.red, fontWeight: FontWeight.w700, fontSize: 12.5)),
                  SizedBox(height: 2),
                  Text('Nothing waiting for you today.',
                      style: TextStyle(color: _C.ink, fontWeight: FontWeight.w600, fontSize: 14.5)),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return _WhiteCard(
      padding: const EdgeInsets.fromLTRB(14, 14, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 2, bottom: 10),
            child: Row(
              children: [
                const Text('Today', style: TextStyle(color: _C.red, fontWeight: FontWeight.w700, fontSize: 12.5)),
                const Spacer(),
                Text(formatDayMonth(now), style: const TextStyle(color: _C.muted, fontSize: 12)),
              ],
            ),
          ),
          if (next != null)
            _MeetingToday(
              meeting: next,
              reply: _replies[next.id],
              canAnswer: canAnswer,
              runs: runsNext,
              sending: _sending,
              onOpen: () => openMeeting(context, next.id),
              onComing: () => _answer(next, true),
              onCant: () => _answer(next, false),
            ),
          for (var i = 0; i < rows.length; i++) ...[
            if (next != null || i > 0)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 10),
                child: Divider(height: 1, thickness: 0.6, color: Color(0xFFEADDD3)),
              ),
            rows[i],
          ],
        ],
      ),
    );
  }
}

/// "Due tomorrow", or "Was due 18 Dec" for a late task.
String _dueLine(ActionItem a) {
  final ml = AppLanguage.instance.isMalayalam;
  if (a.isOverdue) {
    return ml ? '${formatDayMonth(a.due)}-ന് തീരേണ്ടതായിരുന്നു' : 'Was due ${formatDayMonth(a.due)}';
  }
  final day = relativeDay(a.due);
  return ml ? '$day തീർക്കണം' : 'Due ${day.toLowerCase()}';
}

/// The next meeting, large, with "Will you come?" answered right here.
class _MeetingToday extends StatelessWidget {
  const _MeetingToday({
    required this.meeting,
    required this.reply,
    required this.canAnswer,
    required this.runs,
    required this.sending,
    required this.onOpen,
    required this.onComing,
    required this.onCant,
  });

  final Meeting meeting;
  final MeetingReply? reply;
  final bool canAnswer;

  /// The member is the secretary who called it.
  final bool runs;
  final bool sending;
  final VoidCallback onOpen;
  final VoidCallback onComing;
  final VoidCallback onCant;

  static const _green = Color(0xFF1E8E4E);
  static const _greenSoft = Color(0xFFE6F4EC);

  @override
  Widget build(BuildContext context) {
    final m = meeting;
    final r = reply;
    Widget line(IconData icon, String text) => Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Row(
            children: [
              Icon(icon, size: 14, color: _C.body),
              const SizedBox(width: 7),
              Expanded(
                child: Text(text,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: _C.body, fontSize: 12.5)),
              ),
            ],
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          onTap: onOpen,
          borderRadius: BorderRadius.circular(12),
          child: Row(
            children: [
              const _IconBox(icon: Icons.calendar_month_rounded),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(m.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: _C.ink, fontWeight: FontWeight.w700, fontSize: 15.5, letterSpacing: -0.2, height: 1.25)),
                    const SizedBox(height: 3),
                    line(Icons.schedule_rounded, '${relativeDay(m.startsAt)}, ${formatTime(m.startsAt)}'),
                    if (m.venue.isNotEmpty) line(Icons.location_on_outlined, m.venue),
                    if (runs && !m.isHeld) line(Icons.groups_rounded, tr('Open to see who is coming')),
                  ],
                ),
              ),
              const _ChevronDot(),
            ],
          ),
        ),
        if (canAnswer) ...[
          const SizedBox(height: 12),
          const Text('Will you come?', style: TextStyle(color: _C.muted, fontWeight: FontWeight.w600, fontSize: 12.5)),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _AnswerButton(
                  label: 'Coming',
                  icon: Icons.check_rounded,
                  picked: r?.coming == true,
                  color: _green,
                  soft: _greenSoft,
                  onTap: sending ? null : onComing,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _AnswerButton(
                  label: 'Can’t attend',
                  icon: Icons.close_rounded,
                  picked: r != null && !r.coming,
                  color: _C.red,
                  soft: _C.redSoft,
                  onTap: sending ? null : onCant,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _AnswerButton extends StatelessWidget {
  const _AnswerButton({
    required this.label,
    required this.icon,
    required this.picked,
    required this.color,
    required this.soft,
    required this.onTap,
  });

  final String label;
  final IconData icon;

  /// The member's answer: shown filled.
  final bool picked;
  final Color color;
  final Color soft;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final fg = picked ? Colors.white : color;
    return Material(
      color: picked ? color : soft,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: SizedBox(
          height: 44,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(picked ? Icons.check_circle_rounded : icon, size: 18, color: fg),
              const SizedBox(width: 6),
              Flexible(
                child: Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: fg, fontWeight: FontWeight.w700, fontSize: 14)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A smaller line of the Today card with its one action on the right.
class _TodayRow extends StatelessWidget {
  const _TodayRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.action,
    required this.onAction,
    this.onTap,
    this.alert = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String action;
  final VoidCallback onAction;

  /// Tapping the line itself; the action when not given.
  final VoidCallback? onTap;
  final bool alert;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap ?? onAction,
      borderRadius: BorderRadius.circular(12),
      child: Row(
        children: [
          SizedBox(width: 46, child: Icon(icon, size: 21, color: _C.red)),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: alert ? _C.red : _C.ink, fontWeight: FontWeight.w600, fontSize: 14)),
                const SizedBox(height: 2),
                Text(subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: alert ? _C.red : _C.muted, fontSize: 12.5)),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Material(
            color: _C.redSoft,
            shape: const StadiumBorder(),
            child: InkWell(
              onTap: onAction,
              customBorder: const StadiumBorder(),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                child: Text(action, style: const TextStyle(color: _C.red, fontWeight: FontWeight.w700, fontSize: 13)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _IconBox extends StatelessWidget {
  const _IconBox({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 46,
      height: 46,
      decoration: BoxDecoration(color: _C.redSoft, borderRadius: BorderRadius.circular(14)),
      child: Icon(icon, color: _C.red, size: 25),
    );
  }
}

class _ChevronDot extends StatelessWidget {
  const _ChevronDot({this.onDark = false});

  final bool onDark;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: onDark ? Colors.transparent : _C.redSoft.withValues(alpha: 0.7),
        border: onDark ? Border.all(color: Colors.white.withValues(alpha: 0.75), width: 1.2) : null,
      ),
      child: Icon(Icons.chevron_right_rounded, color: onDark ? Colors.white : _C.red, size: 20),
    );
  }
}

// --------------------------------------------------------------- sections

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title, {this.onSeeAll});

  final String title;
  final VoidCallback? onSeeAll;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 3.5,
          height: 20,
          decoration: BoxDecoration(color: _C.red, borderRadius: BorderRadius.circular(2)),
        ),
        const SizedBox(width: 12),
        Expanded(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: _serif(20.5, weight: FontWeight.w600))),
        if (onSeeAll != null)
          InkWell(
            onTap: onSeeAll,
            borderRadius: BorderRadius.circular(16),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('See all', style: TextStyle(color: _C.red, fontWeight: FontWeight.w600, fontSize: 13)),
                  SizedBox(width: 4),
                  Icon(Icons.chevron_right_rounded, color: _C.red, size: 19),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _WhiteCard extends StatelessWidget {
  const _WhiteCard({required this.child, this.onTap, this.padding = const EdgeInsets.all(16), this.radius = 22});

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(borderRadius: r, boxShadow: _C.shadow),
      child: Material(
        color: _C.card,
        borderRadius: r,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              borderRadius: r,
              border: Border.all(color: Pal.edge),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// The Party module: a red banner with the emblem and the rally.
class _PartyBanner extends StatelessWidget {
  const _PartyBanner({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(22);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: r,
        boxShadow: [
          BoxShadow(color: _C.redDeep.withValues(alpha: 0.30), blurRadius: 26, offset: const Offset(0, 12)),
        ],
      ),
      child: Material(
        borderRadius: r,
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [_C.redDeep, Color(0xFF9E0E15), Color(0xFFC8232A)],
            ),
          ),
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              height: 96,
              child: Stack(
                children: [
                  // The rally with flags, dark red, fading in from the left.
                  Positioned(
                    right: -6,
                    bottom: -4,
                    width: 190,
                    child: ShaderMask(
                      blendMode: BlendMode.dstIn,
                      shaderCallback: (b) => const LinearGradient(
                        colors: [Color(0x00000000), Color(0xCC000000)],
                        stops: [0.0, 0.5],
                      ).createShader(b),
                      child: Image.asset(
                        'assets/images/home/rally_sketch.webp',
                        color: const Color(0xFF8E0A10),
                        colorBlendMode: BlendMode.multiply,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 14, 0),
                    child: Row(
                      children: [
                        Container(
                          width: 64,
                          height: 64,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.black.withValues(alpha: 0.10),
                            border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
                          ),
                          alignment: Alignment.center,
                          child: const PartyEmblem(size: 36, color: Colors.white),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Party', style: _serif(24, color: Colors.white, weight: FontWeight.w600)),
                              const SizedBox(height: 2),
                              const Text('Meetings, members, reports',
                                  maxLines: 2,
                                  style: TextStyle(color: Color(0xF2FFFFFF), fontSize: 13, height: 1.3)),
                            ],
                          ),
                        ),
                        const _ChevronDot(onDark: true),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WideWhiteCard extends StatelessWidget {
  const _WideWhiteCard({required this.icon, required this.title, required this.subtitle, required this.onTap});

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return _WhiteCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
      child: Row(
        children: [
          _IconBox(icon: icon),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: _serif(20, weight: FontWeight.w600)),
                Text(subtitle, style: const TextStyle(color: _C.muted, fontSize: 12.5)),
              ],
            ),
          ),
          const _ChevronDot(),
        ],
      ),
    );
  }
}

/// Study or Media: icon, title, a line, and a faint red sketch.
class _SketchTile extends StatelessWidget {
  const _SketchTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.sketch,
    required this.onTap,
  });

  final Widget icon;
  final String title;
  final String subtitle;
  final String sketch;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return _WhiteCard(
      onTap: onTap,
      padding: EdgeInsets.zero,
      radius: 20,
      child: Stack(
        children: [
          Positioned(
            right: -4,
            bottom: -2,
            width: 104,
            child: Opacity(opacity: 0.42, child: Image.asset(sketch)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 10, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(height: 38, child: Align(alignment: Alignment.centerLeft, child: icon)),
                    const Spacer(),
                    const _ChevronDot(),
                  ],
                ),
                const SizedBox(height: 12),
                Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: _serif(20, weight: FontWeight.w600)),
                const SizedBox(height: 2),
                Padding(
                  padding: const EdgeInsets.only(right: 18),
                  child: Text(subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: _C.body, fontSize: 12.5, height: 1.3)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _NewsCard extends StatelessWidget {
  const _NewsCard({required this.post});

  final NewsPost post;

  @override
  Widget build(BuildContext context) {
    return _WhiteCard(
      onTap: () => openNewsPost(context, post),
      padding: EdgeInsets.zero,
      radius: 20,
      child: SizedBox(
        height: 86,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 108,
              child: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(colors: [Color(0xFFC8232A), _C.redDeep]),
                ),
                child: PublicImage(
                  post.imagePath,
                  cacheWidth: 400,
                  fallback: const Center(child: PartyEmblem(size: 36, color: Colors.white)),
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(post.title,
                              maxLines: 2, overflow: TextOverflow.ellipsis, style: _serif(15, weight: FontWeight.w600, height: 1.22)),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              const Icon(Icons.calendar_month_outlined, size: 14, color: _C.red),
                              const SizedBox(width: 6),
                              Text(formatDate(post.publishedAt), style: const TextStyle(color: _C.body, fontSize: 12.5)),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const _ChevronDot(),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A soft red wave along the bottom of the screen, behind the bottom bar.
class _RedWave extends StatelessWidget {
  const _RedWave();

  @override
  Widget build(BuildContext context) => const CustomPaint(painter: _WavePainter());
}

class _WavePainter extends CustomPainter {
  const _WavePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final back = Path()
      ..moveTo(0, h * 0.62)
      ..cubicTo(w * 0.30, h * 0.30, w * 0.62, h * 0.95, w, h * 0.18)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(back, Paint()..color = _C.red.withValues(alpha: 0.18));
    final front = Path()
      ..moveTo(0, h * 0.82)
      ..cubicTo(w * 0.35, h * 0.55, w * 0.70, h * 1.05, w, h * 0.45)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(
      front,
      Paint()
        ..shader = const LinearGradient(colors: [Color(0xFFC8232A), _C.redDeep]).createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(_WavePainter oldDelegate) => false;
}
