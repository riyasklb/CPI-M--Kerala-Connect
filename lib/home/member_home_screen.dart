import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;
import 'package:flutter/services.dart';

import '../backend/backend.dart' show Backend;
import '../chat/chat_list_screen.dart';
import '../chat/chat_service.dart';
import '../geography/geo_repository.dart';
import '../geography/voters/house_visit_screen.dart';
import '../geography/voters/my_walk.dart';
import '../geography/voters/voter_data.dart' show VoterSide;
import '../geography/voters/voter_walk.dart';
import '../geography/voters/voter_widgets.dart' show voterNum;
import '../l10n/l10n.dart';
import '../media/media_feed_screen.dart' show openMediaFeed;
import '../media/media_store.dart' show MediaStore;
import '../notifications/notifications_screen.dart' show openNotifications;
import '../notifications/notifications_store.dart' show Notifications;
import '../organisation/data/org_api.dart' show MeetingReply, OrgApi, OrgApiError;
import '../organisation/data/org_models.dart';
import '../organisation/data/org_repository.dart';
import '../organisation/data/org_session.dart';
import '../organisation/org_routes.dart';
import '../organisation/org_ui.dart' show showOrgSheet, showOrgSnack;
import '../organisation/screens/circulars_screen.dart';
import '../organisation/screens/polls_screen.dart' show OpenPollBanner;
import '../organisation/screens/task_list_screen.dart';
import '../organisation/utils/org_format.dart';
import '../organisation/widgets/account_actions.dart';
import '../organisation/widgets/meeting_attendance.dart' show CantAttendSheet, isCalledTo;
import '../organisation/widgets/member_photo.dart' show MemberPhotoImage;
import '../organisation/widgets/refresh_list.dart';
import '../organisation/widgets/skeleton.dart' show SkeletonBlock;
import '../organisation/widgets/task_sheet.dart' show showTaskSheet;
import '../organisation/widgets/top_toast.dart' show ToastKind;
import 'look.dart';
import 'party_style.dart' show PartyEmblem, openAsPage;

// Home for a signed-in member, in the new look (look.dart).
//
// Only what waits for this person:
//  1. one red block: this evening's walk for those who visit houses,
//     otherwise the next meeting;
//  2. "Today": the meeting, the nearest task, posts to share, circulars and
//     unread chats, each with its one button;
//  3. three numbers, for those who visit houses.
// The four modules are in the bottom bar and news is in Media, so neither is
// repeated here.

const _weekdays = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
const _months = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December',
];

class HomeDashboard extends StatefulWidget {
  const HomeDashboard({super.key, required this.onOpenTab});

  /// Switches the bottom bar to 'Party', 'Voters', 'Study' or 'Media'.
  final void Function(String tab) onOpenTab;

  @override
  State<HomeDashboard> createState() => _HomeDashboardState();
}

class _HomeDashboardState extends State<HomeDashboard> {
  /// The walk last loaded, so that coming back to Home does not blink.
  static ({String member, MyWalk walk})? _kept;

  MyWalk? _walk;
  bool _walkLoading = false;
  bool _walkTried = false;

  /// The member's answers to meetings, by meeting id.
  Map<String, MeetingReply> _replies = const {};

  /// The meeting the answers were last loaded for.
  String? _repliesFor;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    final kept = _kept;
    if (kept != null && kept.member == OrgSession.instance.memberId) _walk = kept.walk;
    _walkLoading = _walk == null && GeoRepository.instance.canUpdateVoters;
    GeoRepository.instance.addListener(_onGeo);
    unawaited(_loadWalk());
  }

  @override
  void dispose() {
    GeoRepository.instance.removeListener(_onGeo);
    super.dispose();
  }

  /// Voter access arrives a moment after sign-in.
  void _onGeo() {
    if (_walkTried || !mounted || !GeoRepository.instance.canUpdateVoters) return;
    unawaited(_loadWalk());
  }

  Future<void> _loadWalk() async {
    final member = OrgSession.instance.memberId;
    if (member == null || !GeoRepository.instance.canUpdateVoters) {
      if (mounted && (_walk != null || _walkLoading)) {
        setState(() {
          _walk = null;
          _walkLoading = false;
        });
      }
      return;
    }
    _walkTried = true;
    MyWalk? w;
    try {
      w = await MyWalk.load();
    } catch (e) {
      debugPrint('home walk: $e');
      w = _walk;
    }
    _kept = w == null ? null : (member: member, walk: w);
    if (!mounted) return;
    setState(() {
      _walk = w;
      _walkLoading = false;
    });
  }

  Future<void> _refresh() async {
    await Backend.refresh();
    await _loadWalk();
  }

  // ------------------------------------------------------------- the walk

  Future<void> _startWalk() async {
    final w = _walk;
    if (w == null) return;
    final t = w.today;
    if (t.stops.isEmpty) return;
    if (t.state == WalkState.fresh) await EveningWalk.begin(w.scope, t.stops);
    if (!mounted) return;
    await HouseVisitScreen.open(context, w.scope, stops: [for (final h in t.stops) h.id]);
    if (mounted) unawaited(_loadWalk());
  }

  /// Today's walk is done: other houses.
  Future<void> _moreHouses() async {
    final w = _walk;
    if (w == null) return;
    await EveningWalk.clear(w.scope);
    if (!mounted) return;
    setState(() => _walk = w.afresh);
    _kept = (member: OrgSession.instance.memberId ?? '', walk: _walk!);
  }

  // ---------------------------------------------------------- the meeting

  Future<void> _loadReplies(String meetingId) async {
    _repliesFor = meetingId;
    try {
      final r = await OrgApi.myReplies();
      if (mounted) setState(() => _replies = r);
    } on OrgApiError {
      // The buttons still work; the earlier answer just isn't shown.
    }
  }

  Future<void> _answer(Meeting meeting, bool coming) async {
    if (_sending) return;
    final MeetingReply? picked = coming
        ? const MeetingReply(coming: true)
        : await showOrgSheet<MeetingReply>(context, CantAttendSheet(meeting: meeting));
    if (picked == null || !mounted) return;
    setState(() => _sending = true);
    try {
      await OrgApi.reply(meeting.id, picked);
      if (!mounted) return;
      setState(() => _replies = {..._replies, meeting.id: picked});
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

  // ----------------------------------------------------------------- page

  /// The member's committee; empty until the committees are loaded.
  String _unitName() {
    try {
      return OrgSession.instance.isDataAdmin ? '' : OrgSession.instance.unit.name;
    } catch (_) {
      return '';
    }
  }

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good morning,';
    if (h < 17) return 'Good afternoon,';
    return 'Good evening,';
  }

  String _dateLine(DateTime now) => AppLanguage.instance.isMalayalam
      ? '${weekdayShort(now)}, ${formatDayMonth(now)}'
      : '${_weekdays[now.weekday - 1]}, ${now.day} ${_months[now.month - 1]}';

  /// "Tomorrow", or the weekday for a day further off.
  String _dayWord(DateTime d) => daysFromToday(d).abs() <= 1 ? relativeDay(d) : weekdayShort(d);

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: ListenableBuilder(
        listenable: Listenable.merge([
          OrgRepository.instance,
          OrgSession.instance,
          ChatService.instance,
          GeoRepository.instance,
          AppLanguage.instance,
          Notifications.instance,
          MediaStore.instance,
        ]),
        builder: (context, _) => _page(context),
      ),
    );
  }

  Widget _page(BuildContext context) {
    final repo = OrgRepository.instance;
    final session = OrgSession.instance;
    final me = session.me;
    final meId = session.memberId;
    final now = DateTime.now();
    final top = MediaQuery.paddingOf(context).top;

    // The next meeting, and whether this person still has to answer it.
    final next = repo
        .upcomingMeetings()
        .where((mt) => daysFromToday(mt.startsAt) >= 0 && (isCalledTo(mt) || session.runs(mt.unitId)))
        .firstOrNull;
    final runsNext = next != null && session.runs(next.unitId);
    final canAnswer = next != null &&
        !runsNext &&
        isCalledTo(next) &&
        !next.isHeld &&
        !next.attendanceMarked &&
        next.startsAt.isAfter(now.subtract(const Duration(hours: 3)));
    if (canAnswer && _repliesFor != next.id) unawaited(_loadReplies(next.id));
    final reply = next == null ? null : _replies[next.id];

    // What else waits.
    final open = meId == null
        ? <ActionItem>[]
        : (repo.actionsAssignedTo(meId).where((a) => !a.isDone).toList()..sort((a, b) => a.due.compareTo(b.due)));
    final soon = open.where((a) => a.isOverdue || daysFromToday(a.due) <= 7).toList();
    final toShare = MediaStore.instance.toShare;
    final circulars = session.receivesCirculars
        ? repo.circularsFor(session.memberId).where((c) => daysFromToday(c.dueBy) >= 0).length
        : 0;
    final chats = ChatService.instance.totalUnread;

    void openTasks() => Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => TaskListScreen(
            title: tr('My tasks'),
            subtitle: tr('Given to you'),
            load: () => repo.actionsAssignedTo(meId!).where((a) => !a.isDone).toList()
              ..sort((a, b) => a.due.compareTo(b.due)),
          ),
        ));

    final walk = _walk;
    final meetingOnTop = walk == null && !_walkLoading && next != null;

    Widget answers(Meeting mt) => Row(
          children: [
            Expanded(
              child: LxButton(
                'Coming',
                fill: reply?.coming == true ? LxFill.black : LxFill.line,
                icon: reply?.coming == true ? Icons.check_rounded : null,
                onTap: _sending ? null : () => _answer(mt, true),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: LxButton(
                'Can’t attend',
                fill: reply != null && !reply.coming ? LxFill.black : LxFill.line,
                icon: reply != null && !reply.coming ? Icons.check_rounded : null,
                onTap: _sending ? null : () => _answer(mt, false),
              ),
            ),
          ],
        );

    final rows = <LxFigRow>[
      if (next != null && !meetingOnTop)
        LxFigRow(
          figure: '${next.startsAt.day}',
          caption: _dayWord(next.startsAt),
          title: next.title,
          subtitle: [formatTime(next.startsAt), if (next.venue.isNotEmpty) next.venue].join(' · '),
          trailing: canAnswer ? null : LxButton('Open', onTap: () => openMeeting(context, next.id)),
          below: canAnswer ? answers(next) : null,
          onTap: () => openMeeting(context, next.id),
        ),
      if (soon.isNotEmpty)
        LxFigRow(
          figure: '${soon.first.due.day}',
          caption: soon.first.isOverdue ? 'Late' : _dayWord(soon.first.due),
          alert: soon.first.isOverdue,
          title: soon.first.title,
          subtitle: [
            _dueLine(soon.first),
            if (soon.length > 1) '+${soon.length - 1} ${tr('more')}',
          ].join(' · '),
          trailing: LxButton('Update', onTap: () => showTaskSheet(context, soon.first.id)),
          onTap: soon.length > 1 ? openTasks : () => showTaskSheet(context, soon.first.id),
        ),
      if (toShare > 0)
        LxFigRow(
          figure: '$toShare',
          title: toShare == 1 ? 'Post to share' : 'Posts to share',
          subtitle: tr('On WhatsApp, Facebook and Instagram'),
          trailing: LxButton('Share', onTap: () => openMediaFeed(context)),
          onTap: () => openMediaFeed(context),
        ),
      if (circulars > 0)
        LxFigRow(
          figure: '$circulars',
          title: circulars == 1 ? 'Circular to act on' : 'Circulars to act on',
          subtitle: tr('From the State Committee'),
          trailing: LxButton('Read',
              onTap: () => Navigator.of(context)
                  .push(MaterialPageRoute<void>(builder: (_) => const CircularsScreen()))),
          onTap: () =>
              Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const CircularsScreen())),
        ),
      if (chats > 0)
        LxFigRow(
          figure: chats > 99 ? '99+' : '$chats',
          title: chats == 1 ? 'Unread message' : 'Unread messages',
          subtitle: tr('In your chats'),
          trailing: LxButton('Open', onTap: () => openAsPage(context, const ChatListScreen())),
          onTap: () => openAsPage(context, const ChatListScreen()),
        ),
    ];

    return Material(
      color: Lx.page,
      child: Stack(
        children: [
          PullToRefreshList(
            padding: EdgeInsets.only(bottom: 120 + MediaQuery.paddingOf(context).bottom),
            onRefresh: _refresh,
            children: [
              _TopBar(
                top: top,
                unit: _unitName(),
                unread: Notifications.instance.unread,
                initials: me.initials,
                photoPath: me.photoPath,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 30, 24, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    m.Text(_dateLine(now), style: const TextStyle(color: Lx.muted, fontSize: 14.5)),
                    const SizedBox(height: 8),
                    Text(_greeting(), style: Lx.serif(44, height: 1.04, spacing: -0.6)),
                    Text(me.name,
                        maxLines: 2, overflow: TextOverflow.ellipsis, style: Lx.serif(44, height: 1.04, spacing: -0.6)),
                  ],
                ),
              ),
              if (walk != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 26, 16, 0),
                  child: _WalkBlock(
                    walk: walk,
                    onStart: _startWalk,
                    onMore: _moreHouses,
                    onOpen: () => widget.onOpenTab('Voters'),
                  ),
                )
              else if (_walkLoading)
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 26, 16, 0),
                  child: SkeletonBlock(height: 330, radius: 24),
                )
              else if (next != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 26, 16, 0),
                  child: _MeetingBlock(
                    meeting: next,
                    reply: reply,
                    canAnswer: canAnswer,
                    runs: runsNext,
                    sending: _sending,
                    onOpen: () => openMeeting(context, next.id),
                    onComing: () => _answer(next, true),
                    onCant: () => _answer(next, false),
                  ),
                ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 24),
                child: OpenPollBanner(padding: EdgeInsets.only(top: 18)),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 40, 24, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const LxTitle('Today'),
                    const SizedBox(height: 2),
                    if (rows.isEmpty)
                      const Padding(
                        padding: EdgeInsets.only(top: 14),
                        child: Text('Nothing waiting for you today.',
                            style: TextStyle(color: Lx.muted, fontSize: 15, height: 1.4)),
                      )
                    else
                      for (final (i, r) in rows.indexed)
                        i == rows.length - 1
                            ? LxFigRow(
                                figure: r.figure,
                                caption: r.caption,
                                title: r.title,
                                subtitle: r.subtitle,
                                trailing: r.trailing,
                                below: r.below,
                                onTap: r.onTap,
                                alert: r.alert,
                                last: true,
                              )
                            : r,
                  ],
                ),
              ),
              if (walk != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 22, 24, 0),
                  child: LxStats(
                    [
                      (
                        voterNum(walk.walk.housesSeen),
                        '${tr('of')} ${voterNum(walk.walk.houses.length)} ${tr('houses visited')}',
                      ),
                      (voterNum(walk.walk.voters), tr('voters')),
                      (voterNum(walk.walk.ofSide(VoterSide.ours)), tr('ours')),
                    ],
                    onTap: () => widget.onOpenTab('Voters'),
                  ),
                ),
            ],
          ),
          // Keeps the clock and battery readable over scrolled content.
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: top,
            child: const ColoredBox(color: Lx.page),
          ),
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

// ------------------------------------------------------------------ top

/// The emblem and the committee on the left; notifications and the member's
/// own page on the right. Language is on the member's page; chats are in
/// Party, and unread ones show under "Today".
class _TopBar extends StatelessWidget {
  const _TopBar({required this.top, required this.unit, required this.unread, required this.initials, this.photoPath});

  final double top;
  final String unit;
  final int unread;
  final String initials;
  final String? photoPath;

  @override
  Widget build(BuildContext context) {
    final letters = Text(initials, style: const TextStyle(color: Lx.ink, fontWeight: FontWeight.w600, fontSize: 14));
    return Padding(
      padding: EdgeInsets.fromLTRB(24, top + 10, 18, 0),
      child: Row(
        children: [
          const PartyEmblem(size: 30, color: Lx.red),
          const SizedBox(width: 10),
          Expanded(
            child: Text(unit,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Lx.muted, fontSize: 14, fontWeight: FontWeight.w500)),
          ),
          Tooltip(
            message: tr('Notifications'),
            child: InkResponse(
              onTap: () => openNotifications(context),
              radius: 26,
              child: SizedBox(
                width: 46,
                height: 46,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    const Icon(Icons.notifications_none_rounded, size: 26, color: Lx.ink),
                    if (unread > 0)
                      Positioned(
                        top: 10,
                        right: 11,
                        child: Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: Lx.red,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          Tooltip(
            message: tr('Profile'),
            child: InkResponse(
              onTap: () => openProfile(context),
              radius: 26,
              child: Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Lx.ink)),
                child: photoPath == null
                    ? letters
                    : SizedBox(
                        width: 42,
                        height: 42,
                        child: ClipOval(
                          child: MemberPhotoImage(path: photoPath!, cacheWidth: 120, fallback: Center(child: letters)),
                        ),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// -------------------------------------------------------- the red block

/// This evening's walk: how many houses, and one button.
class _WalkBlock extends StatelessWidget {
  const _WalkBlock({required this.walk, required this.onStart, required this.onMore, required this.onOpen});

  final MyWalk walk;
  final VoidCallback onStart;
  final VoidCallback onMore;

  /// Opens the Voters tab.
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final t = walk.today;
    final n = t.stops.length;
    final first = t.first;
    String houses(int k) => tr(k == 1 ? 'house' : 'houses');

    final Widget words;
    final Widget button;
    switch (t.state) {
      case WalkState.fresh:
        words = LxBigFigure(
          figure: '$n',
          word: houses(n),
          line: [
            if (first > 0) '$first ${tr(first == 1 ? 'first visit' : 'first visits')}',
            if (n > first) '${n - first} ${tr('to talk again')}',
          ].join(', '),
        );
        button = LxButton('Start walking', fill: LxFill.white, wide: true, onTap: onStart);
      case WalkState.going:
        final left = n - t.done;
        words = LxBigFigure(
          figure: '$left',
          word: '${houses(left)} ${tr('left')}',
          line: '${t.done} ${tr('of')} $n ${tr('done')}',
        );
        button = LxButton('${tr('Next')}: ${t.next?.label ?? ''}', raw: true, fill: LxFill.white, wide: true, onTap: onStart);
      case WalkState.done:
        words = LxBigFigure(
          figure: '${t.done}',
          word: '${houses(t.done)} ${tr('done')}',
          line: tr('Walk done for today. Well done.'),
        );
        button = LxButton('Go to more houses', fill: LxFill.white, wide: true, onTap: onMore);
      case WalkState.none:
        words = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Nothing to visit today', style: Lx.serif(38, color: Colors.white, height: 1.05)),
            const SizedBox(height: 8),
            m.Text(
              t.nextDue == null
                  ? tr('Every house is visited.')
                  : '${tr('The next second visits are due on')} ${formatDate(t.nextDue!)}.',
              style: const TextStyle(color: Lx.tint, fontSize: 13.5, height: 1.35),
            ),
          ],
        );
        button = LxButton('Open voters', fill: LxFill.white, wide: true, onTap: onOpen);
    }

    return LxHero(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onOpen,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text('This evening', style: TextStyle(color: Lx.tint, fontSize: 13.5)),
                    ),
                    m.Text(walk.place, style: const TextStyle(color: Lx.tint, fontSize: 13.5)),
                  ],
                ),
                const SizedBox(height: 12),
                words,
                if (n > 0) ...[
                  const SizedBox(height: 20),
                  SizedBox(
                    height: 46,
                    child: CustomPaint(
                      painter: _RoutePainter([
                        for (final h in t.stops) h.goneToday(t.now) ? 2 : (h.first ? 0 : 1),
                      ]),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 22),
          button,
        ],
      ),
    );
  }
}

/// The houses of the walk as marks along a path: filled for a first visit,
/// a ring for a second talk, faint once gone to.
class _RoutePainter extends CustomPainter {
  _RoutePainter(this.kinds);

  final List<int> kinds;

  @override
  void paint(Canvas canvas, Size size) {
    Offset at(double t) => Offset(
          6 + t * (size.width - 12),
          size.height / 2 + size.height * 0.3 * math.sin(t * 2 * math.pi * 1.1 + 0.5),
        );
    final path = Path()..moveTo(at(0).dx, at(0).dy);
    for (var i = 1; i <= 60; i++) {
      final p = at(i / 60);
      path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0xFFE0A3A7),
    );
    final n = kinds.length;
    final r = n > 16 ? 3.4 : 4.4;
    for (var i = 0; i < n; i++) {
      final c = at(n == 1 ? 0.5 : i / (n - 1));
      switch (kinds[i]) {
        case 0:
          canvas.drawCircle(c, r, Paint()..color = Colors.white);
        case 1:
          canvas.drawCircle(c, r, Paint()..color = Lx.red);
          canvas.drawCircle(
            c,
            r - 0.75,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.5
              ..color = Colors.white,
          );
        default:
          canvas.drawCircle(c, r, Paint()..color = Lx.redLine);
      }
    }
  }

  @override
  bool shouldRepaint(_RoutePainter old) => old.kinds.join() != kinds.join();
}

/// The next meeting, large, with "Will you come?" answered right here.
class _MeetingBlock extends StatelessWidget {
  const _MeetingBlock({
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

  @override
  Widget build(BuildContext context) {
    final mt = meeting;
    final r = reply;
    final coming = r?.coming == true;
    final cant = r != null && !r.coming;
    return LxHero(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onOpen,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Next meeting', style: TextStyle(color: Lx.tint, fontSize: 13.5)),
                const SizedBox(height: 14),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: m.Text(relativeDay(mt.startsAt),
                      maxLines: 1, style: Lx.serif(64, color: Colors.white, height: 1.0, spacing: -1)),
                ),
                m.Text(formatTime(mt.startsAt), style: Lx.serif(34, color: Colors.white, italic: true, height: 1.1)),
                const SizedBox(height: 16),
                Text(mt.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600, height: 1.25)),
                if (mt.venue.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  m.Text(mt.venue,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Lx.tint, fontSize: 13.5)),
                ],
              ],
            ),
          ),
          const SizedBox(height: 22),
          if (canAnswer)
            Row(
              children: [
                Expanded(
                  child: LxButton(
                    'Coming',
                    height: 52,
                    fill: cant ? LxFill.onRed : LxFill.white,
                    icon: coming ? Icons.check_rounded : null,
                    onTap: sending ? null : onComing,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: LxButton(
                    'Can’t attend',
                    height: 52,
                    fill: cant ? LxFill.white : LxFill.onRed,
                    icon: cant ? Icons.check_rounded : null,
                    onTap: sending ? null : onCant,
                  ),
                ),
              ],
            )
          else
            LxButton(runs && !mt.isHeld ? 'See who is coming' : 'Open', fill: LxFill.white, wide: true, onTap: onOpen),
        ],
      ),
    );
  }
}
