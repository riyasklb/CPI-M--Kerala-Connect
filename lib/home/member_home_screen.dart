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
import '../organisation/widgets/member_photo.dart' show MemberPhotoImage;
import '../organisation/widgets/refresh_list.dart';
import 'home_pages.dart' show openNewsPost;
import 'party_style.dart';
import 'public_content.dart';
import 'public_updates_screen.dart' show openPublicEvent;

// Colours of the Home screen: warm blush ivory, white cards, party red.
class _C {
  static const Color bgTop = Color(0xFFF7EFE8);
  static const Color bgBottom = Color(0xFFF3E8DF);
  static const Color card = Color(0xFFFFFBF8);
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
        listenable: Listenable.merge([repo, session, content, ChatService.instance, GeoRepository.instance, AppLanguage.instance]),
        builder: (context, _) {
          final me = session.me;
          final hasVoters = GeoRepository.instance.hasAccess;
          final news = content.publishedPosts.take(3).toList();
          final programme = content.nextEvent;
          return DecoratedBox(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [_C.bgTop, _C.bgBottom],
              ),
            ),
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
                                      subtitle: 'News, posters and videos',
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
                            if (programme != null) ...[
                              const SizedBox(height: 20),
                              const _SectionTitle('Next programme'),
                              const SizedBox(height: 12),
                              _ProgrammeCard(event: programme),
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
                  child: const ColoredBox(color: Color(0xF5F7EFE8)),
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

class _TodayItem {
  const _TodayItem({required this.icon, required this.title, required this.lines, required this.onTap, this.alert = false});

  final IconData icon;
  final String title;
  final List<(IconData, String)> lines;
  final VoidCallback onTap;
  final bool alert;
}

/// What waits for the member: the next meeting they are called to, their
/// tasks this week, circulars still current. The first is shown large.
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
    void openTasks() => Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => TaskListScreen(
            title: tr('My tasks'),
            subtitle: tr('Given to you'),
            load: () => repo.actionsAssignedTo(meId!).where((a) => !a.isDone).toList()
              ..sort((a, b) => a.due.compareTo(b.due)),
          ),
        ));
    final items = <_TodayItem>[
      if (next != null)
        _TodayItem(
          icon: Icons.calendar_month_rounded,
          title: next.title,
          lines: [
            (Icons.schedule_rounded, '${relativeDay(next.startsAt)}, ${formatTime(next.startsAt)}'),
            if (next.venue.isNotEmpty) (Icons.location_on_outlined, next.venue),
          ],
          onTap: () => openMeeting(context, next.id),
        ),
      if (late > 0 || week > 0)
        _TodayItem(
          icon: Icons.assignment_turned_in_rounded,
          alert: late > 0,
          title: late > 0
              ? '$late ${tr(late == 1 ? 'task past its date' : 'tasks past their date')}'
              : '$week ${tr(week == 1 ? 'task due this week' : 'tasks due this week')}',
          lines: [
            (Icons.edit_note_rounded,
                late > 0 && week > 0 ? '$week ${tr('more due this week')}' : tr('Tap to update how it is going')),
          ],
          onTap: openTasks,
        ),
      if (circulars > 0)
        _TodayItem(
          icon: Icons.mark_email_unread_rounded,
          title: '$circulars ${tr(circulars == 1 ? 'circular to act on' : 'circulars to act on')}',
          lines: [(Icons.account_balance_outlined, tr('From the State Committee'))],
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const CircularsScreen())),
        ),
    ];

    return _WhiteCard(
      onTap: items.isEmpty ? null : items.first.onTap,
      padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
      child: items.isEmpty
          ? Row(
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
            )
          : Column(
              children: [
                _TodayMain(item: items.first),
                for (final extra in items.skip(1)) ...[
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Divider(height: 1, thickness: 0.6, color: Color(0xFFEADDD3)),
                  ),
                  _TodayExtra(item: extra),
                ],
              ],
            ),
    );
  }
}

class _TodayMain extends StatelessWidget {
  const _TodayMain({required this.item});

  final _TodayItem item;

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        children: [
          _IconBox(icon: item.icon),
          const SizedBox(width: 14),
          Container(width: 1.2, color: _C.red.withValues(alpha: 0.7)),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Text('Today', style: TextStyle(color: _C.red, fontWeight: FontWeight.w700, fontSize: 12.5)),
                const SizedBox(height: 2),
                Text(item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: item.alert ? _C.red : _C.ink, fontWeight: FontWeight.w700, fontSize: 15.5, letterSpacing: -0.2)),
                const SizedBox(height: 3),
                for (final (icon, text) in item.lines)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Row(
                      children: [
                        Icon(icon, size: 14, color: _C.body),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(text,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: _C.body, fontSize: 12.5)),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const _ChevronDot(),
        ],
      ),
    );
  }
}

class _TodayExtra extends StatelessWidget {
  const _TodayExtra({required this.item});

  final _TodayItem item;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: item.onTap,
      borderRadius: BorderRadius.circular(12),
      child: Row(
        children: [
          SizedBox(width: 46, child: Icon(item.icon, size: 20, color: _C.red)),
          const SizedBox(width: 15),
          Expanded(
            child: Text(item.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: item.alert ? _C.red : _C.ink, fontWeight: FontWeight.w600, fontSize: 13.5)),
          ),
          const Icon(Icons.chevron_right_rounded, color: _C.red, size: 22),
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
              border: Border.all(color: Colors.white, width: 1.2),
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

class _ProgrammeCard extends StatelessWidget {
  const _ProgrammeCard({required this.event});

  final PublicEvent event;

  @override
  Widget build(BuildContext context) {
    final d = event.startsAt;
    return _WhiteCard(
      onTap: () => openPublicEvent(context, event),
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      child: Row(
        children: [
          Container(
            width: 54,
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(color: _C.redSoft, borderRadius: BorderRadius.circular(18)),
            child: Column(
              children: [
                Text(monthShort(d).toUpperCase(),
                    style: const TextStyle(color: _C.red, fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 1)),
                Text('${d.day}', style: _serif(22, height: 1.1)),
                Text(weekdayShort(d), style: const TextStyle(color: _C.muted, fontSize: 11.5)),
              ],
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(event.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: _serif(15, weight: FontWeight.w600)),
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Icon(Icons.location_on_outlined, size: 16, color: _C.body),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text('${formatTime(d)} · ${event.venue}',
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: _C.body, fontSize: 12.5)),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const _ChevronDot(),
        ],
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
