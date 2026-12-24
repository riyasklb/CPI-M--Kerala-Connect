import 'dart:async';

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;

import '../backend/push_service.dart';
import '../home/page_bar.dart';
import '../home/party_style.dart';
import '../l10n/l10n.dart';
import '../organisation/data/org_api.dart' show MeetingReply, OrgApi, OrgApiError;
import '../organisation/data/org_models.dart' show Meeting;
import '../organisation/data/org_repository.dart';
import '../organisation/data/org_session.dart';
import '../organisation/org_ui.dart' show showOrgSheet, showOrgSnack;
import '../organisation/utils/org_format.dart' show daysFromToday, formatDayMonth, formatTime;
import '../organisation/widgets/meeting_attendance.dart' show CantAttendSheet, isCalledTo;
import '../organisation/widgets/skeleton.dart' show Shimmer, SkeletonBox;
import '../organisation/widgets/top_toast.dart' show ToastKind;
import 'notifications_store.dart';

void openNotifications(BuildContext context) {
  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const NotificationsScreen()));
}

/// Everything the app told this person in the last 30 days, newest first,
/// grouped by day. Tapping one opens what it is about; a meeting can be
/// answered right here.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final _store = Notifications.instance;
  int _tab = 0; // 0 all, 1 unread
  Map<String, MeetingReply> _replies = const {};
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    unawaited(_store.load());
    unawaited(_loadReplies());
  }

  Future<void> _loadReplies() async {
    try {
      final r = await OrgApi.myReplies();
      if (mounted) setState(() => _replies = r);
    } on OrgApiError {
      // The buttons still work without the earlier answers.
    }
  }

  Future<void> _refresh() => Future.wait([_store.load(), _loadReplies()]);

  void _open(AppNotification n) {
    unawaited(_store.markRead(n));
    if (_opens(n)) PushService.instance.open(n.data);
  }

  Future<void> _answer(AppNotification n, Meeting m, bool coming) async {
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
      unawaited(_store.markRead(n));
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

  /// The meeting a notification can still answer, if any: the person is
  /// called to it, did not call it, and it has not happened yet.
  Meeting? _answerable(AppNotification n) {
    if (n.kind != 'meeting') return null;
    final id = n.data['meeting_id'];
    final repo = OrgRepository.instance;
    if (id is! String || !repo.hasMeeting(id)) return null;
    final m = repo.meeting(id);
    final ok = isCalledTo(m) &&
        !OrgSession.instance.runs(m.unitId) &&
        !m.isHeld &&
        !m.attendanceMarked &&
        m.startsAt.isAfter(DateTime.now().subtract(const Duration(hours: 3)));
    return ok ? m : null;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([_store, AppLanguage.instance]),
      builder: (context, _) {
        final all = _store.items;
        final unread = _store.unread;
        final shown = _tab == 1 ? all.where((n) => !n.read).toList() : all;

        // Buttons only on the newest notification about each meeting.
        final answerFor = <int, Meeting>{};
        final seen = <String>{};
        for (final n in shown) {
          final m = _answerable(n);
          if (m != null && seen.add(m.id)) answerFor[n.id] = m;
        }

        final groups = <String, List<AppNotification>>{};
        for (final n in shown) {
          groups.putIfAbsent(_group(n.at), () => []).add(n);
        }

        return Scaffold(
          backgroundColor: Pal.page,
          appBar: palAppBar(
            'Notifications',
            subtitle: unread > 0 ? '$unread ${tr('unread')}' : tr('Last 30 days'),
            actions: [
              if (unread > 0)
                TextButton(
                  onPressed: _store.markAllRead,
                  style: TextButton.styleFrom(foregroundColor: Pal.red),
                  child: const Text('Mark all read', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                ),
            ],
          ),
          body: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: LineTabs(
                  labels: const ['All', 'Unread'],
                  counts: [all.length, unread],
                  alert: const {1},
                  index: _tab,
                  onTap: (i) => setState(() => _tab = i),
                ),
              ),
              Expanded(
                child: RefreshIndicator(
                  color: Pal.red,
                  onRefresh: _refresh,
                  child: !_store.loaded && (_store.loading || !_store.failed)
                      ? const _Loading()
                      : ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(18, 6, 18, 40),
                          children: [
                            if (_store.failed)
                              const _Empty(
                                icon: Icons.cloud_off_rounded,
                                title: 'Could not load notifications.',
                                line: 'Pull down to try again.',
                              )
                            else if (shown.isEmpty)
                              _tab == 1
                                  ? const _Empty(
                                      icon: Icons.done_all_rounded,
                                      title: 'Nothing unread.',
                                      line: 'You have seen everything.',
                                    )
                                  : const _Empty(
                                      icon: Icons.notifications_none_rounded,
                                      title: 'No notifications yet.',
                                      line: 'Meetings, tasks, circulars and posts to share show here for 30 days.',
                                    ),
                            for (final g in groups.entries) ...[
                              Padding(
                                padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
                                child: Text(g.key.toUpperCase(),
                                    style: const TextStyle(
                                        color: Pal.muted, fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 0.8)),
                              ),
                              PaperCard(
                                padding: EdgeInsets.zero,
                                radius: 18,
                                child: Column(
                                  children: [
                                    for (var i = 0; i < g.value.length; i++) ...[
                                      if (i > 0) const Divider(height: 1, indent: 64, color: Pal.line),
                                      _Row(
                                        n: g.value[i],
                                        first: i == 0,
                                        last: i == g.value.length - 1,
                                        opens: _opens(g.value[i]),
                                        meeting: answerFor[g.value[i].id],
                                        reply: answerFor[g.value[i].id] == null
                                            ? null
                                            : _replies[answerFor[g.value[i].id]!.id],
                                        sending: _sending,
                                        onTap: () => _open(g.value[i]),
                                        onAnswer: (coming) =>
                                            _answer(g.value[i], answerFor[g.value[i].id]!, coming),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Today, Yesterday, This week, Earlier.
String _group(DateTime at) {
  final d = daysFromToday(at);
  if (d >= 0) return tr('Today');
  if (d == -1) return tr('Yesterday');
  if (d >= -6) return tr('This week');
  return tr('Earlier');
}

/// "7:05 pm" today, "Yesterday", else "18 Dec".
String _when(DateTime at) {
  final d = daysFromToday(at);
  if (d >= 0) return formatTime(at);
  if (d == -1) return tr('Yesterday');
  return formatDayMonth(at);
}

/// Whether tapping it opens a page (some are only a note).
bool _opens(AppNotification n) => const {
      'meeting', 'task', 'circular', 'poll', 'complaint', 'member', 'media', 'media_removed',
      'study', 'study_review', 'study_request', 'mo_study', 'mo_study_review', 'voter_events',
      'mo_programme', 'mo_campaign', 'mo_note', 'mo_post', 'mo_post_removed',
    }.contains(n.kind);

IconData _icon(String kind) => switch (kind) {
      'meeting' => Icons.event_rounded,
      'task' => Icons.assignment_turned_in_rounded,
      'circular' => Icons.mail_rounded,
      'poll' => Icons.how_to_vote_rounded,
      'complaint' => Icons.outgoing_mail,
      'member' => Icons.person_add_alt_1_rounded,
      'media' || 'media_removed' || 'media_admin' || 'mo_post' || 'mo_post_removed' => Icons.campaign_rounded,
      'study' || 'study_review' || 'study_admin' || 'study_request' || 'mo_study' || 'mo_study_review' =>
        Icons.menu_book_rounded,
      'voter_events' => Icons.family_restroom_rounded,
      'voter_admin' => Icons.how_to_reg_rounded,
      'mo_programme' || 'mo_campaign' || 'mo_note' || 'mass_org' => Icons.groups_rounded,
      'notice' => Icons.info_outline_rounded,
      _ => Icons.notifications_rounded,
    };

class _Row extends StatelessWidget {
  const _Row({
    required this.n,
    required this.first,
    required this.last,
    required this.opens,
    required this.meeting,
    required this.reply,
    required this.sending,
    required this.onTap,
    required this.onAnswer,
  });

  final AppNotification n;
  final bool first;
  final bool last;
  final bool opens;

  /// A meeting still to answer: Coming / Can't attend on the row.
  final Meeting? meeting;
  final MeetingReply? reply;
  final bool sending;
  final VoidCallback onTap;
  final ValueChanged<bool> onAnswer;

  static const _green = Color(0xFF1E8E4E);
  static const _greenSoft = Color(0xFFE6F4EC);

  @override
  Widget build(BuildContext context) {
    final unread = !n.read;
    final r = reply;
    return Material(
      color: unread ? Pal.redSoft.withValues(alpha: 0.35) : Colors.transparent,
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(first ? 18 : 0),
        bottom: Radius.circular(last ? 18 : 0),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: unread ? Pal.redSoft : Pal.cream,
                ),
                child: Icon(_icon(n.kind), size: 19, color: unread ? Pal.red : Pal.muted),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: m.Text(
                            trNotice(n.title),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Pal.ink,
                              fontSize: 14.5,
                              height: 1.3,
                              fontWeight: unread ? FontWeight.w700 : FontWeight.w500,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(_when(n.at),
                              style: TextStyle(
                                  color: unread ? Pal.red : Pal.muted,
                                  fontSize: 11.5,
                                  fontWeight: unread ? FontWeight.w700 : FontWeight.w400)),
                        ),
                      ],
                    ),
                    if (n.body.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      m.Text(trNotice(n.body),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Pal.muted, fontSize: 13, height: 1.35)),
                    ],
                    if (meeting != null) ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          _Answer(
                            label: 'Coming',
                            icon: Icons.check_rounded,
                            picked: r?.coming == true,
                            color: _green,
                            soft: _greenSoft,
                            onTap: sending ? null : () => onAnswer(true),
                          ),
                          const SizedBox(width: 8),
                          _Answer(
                            label: 'Can’t attend',
                            icon: Icons.close_rounded,
                            picked: r != null && !r.coming,
                            color: Pal.red,
                            soft: Pal.redSoft,
                            onTap: sending ? null : () => onAnswer(false),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 6),
              SizedBox(
                width: 10,
                child: Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: unread
                      ? Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(color: Pal.red, shape: BoxShape.circle),
                        )
                      : opens
                          ? const Icon(Icons.chevron_right_rounded, size: 16, color: Pal.muted)
                          : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Answer extends StatelessWidget {
  const _Answer({
    required this.label,
    required this.icon,
    required this.picked,
    required this.color,
    required this.soft,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool picked;
  final Color color;
  final Color soft;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final fg = picked ? Colors.white : color;
    return Material(
      color: picked ? color : soft,
      shape: const StadiumBorder(),
      child: InkWell(
        onTap: onTap,
        customBorder: const StadiumBorder(),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(picked ? Icons.check_circle_rounded : icon, size: 16, color: fg),
              const SizedBox(width: 5),
              Text(label, style: TextStyle(color: fg, fontWeight: FontWeight.w700, fontSize: 13)),
            ],
          ),
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.icon, required this.title, required this.line});

  final IconData icon;
  final String title;
  final String line;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 70, 24, 24),
      child: Column(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: const BoxDecoration(color: Pal.redSoft, shape: BoxShape.circle),
            child: Icon(icon, color: Pal.red, size: 30),
          ),
          const SizedBox(height: 16),
          Text(title, textAlign: TextAlign.center, style: Pal.serif(size: 18, weight: FontWeight.w600)),
          const SizedBox(height: 6),
          Text(line, textAlign: TextAlign.center, style: const TextStyle(color: Pal.muted, fontSize: 13.5, height: 1.4)),
        ],
      ),
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) {
    Widget row() => const Padding(
          padding: EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SkeletonBox(width: 38, height: 38, circle: true),
              SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SkeletonBox(height: 13),
                    SizedBox(height: 8),
                    SkeletonBox(width: 180, height: 11),
                  ],
                ),
              ),
            ],
          ),
        );
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(18, 22, 18, 40),
      children: [
        Shimmer(
          child: PaperCard(
            padding: EdgeInsets.zero,
            radius: 18,
            child: Column(children: [for (var i = 0; i < 5; i++) row()]),
          ),
        ),
      ],
    );
  }
}
