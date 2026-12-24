import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import 'access/my_access.dart' show NewAccessNotice;
import 'backend/backend.dart';
import 'backend/push_service.dart';
import 'chat/chat_list_screen.dart';
import 'geography/voters/voters_tab.dart';
import 'geography/geo_repository.dart';
import 'chat/chat_service.dart';
import 'home/home_pages.dart';
import 'home/login_screen.dart';
import 'home/public_content.dart';
import 'home/public_pages.dart';
import 'home/public_updates_screen.dart';
import 'home/splash_screen.dart';
import 'home/visitor/commitments_carousel.dart';
import 'home/videos/videos_screen.dart';
import 'home/visitor/explore_org_screen.dart';
import 'home/visitor/get_involved_screen.dart';
import 'home/visitor/news_feed_screen.dart';
import 'home/visitor/voter_help_screen.dart';
import 'organisation/data/org_models.dart';
import 'organisation/data/org_repository.dart';
import 'organisation/data/org_session.dart';
import 'organisation/org_forms.dart';
import 'organisation/org_routes.dart';
import 'organisation/org_ui.dart';
import 'organisation/screens/circulars_screen.dart';
import 'organisation/screens/meetings_screen.dart';
import 'organisation/screens/organisation_hub_screen.dart';
import 'organisation/screens/polls_screen.dart' show OpenPollBanner;
import 'media/media_feed_screen.dart' show openMediaFeed;
import 'study/study_home_screen.dart' show openStudyCentre, StudyHomeScreen;
import 'home/look.dart';
import 'home/member_home_screen.dart';
import 'home/media_hub_screen.dart';
import 'home/party_style.dart' show openAsPage, PartyEmblem;
import 'organisation/screens/tasks_screen.dart';
import 'organisation/utils/org_format.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'l10n/language_picker.dart';
import 'l10n/l10n.dart';
import 'app_environment.dart';
import 'app_features.dart';
import 'organisation/widgets/account_actions.dart';
import 'organisation/widgets/circular_extras.dart';
import 'organisation/widgets/top_toast.dart';
import 'mass_org/mass_org_screens.dart' show MassOrgShell;


/// The switch says prod, but there is no live database yet.
class _NotSetUp extends StatelessWidget {
  const _NotSetUp();

  @override
  Widget build(BuildContext context) => const MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          body: Center(
            child: Padding(
              padding: EdgeInsets.all(32),
              child: Text(
                'The live database is not set up yet.\n\n'
                'Add its address and key in lib/app_environment.dart, or change appEnv back to AppEnv.dev.',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ),
      );
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!AppEnvironment.current.ready) {
    runApp(const _NotSetUp());
    return;
  }
  await AppLanguage.instance.load();
  await Backend.init();
  await PushService.instance.init();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
    ),
  );
  runApp(const CpimApp());
}

class CpimApp extends StatelessWidget {
  const CpimApp({super.key});

  @override
  Widget build(BuildContext context) {
    final language = AppLanguage.instance;
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      scaffoldMessengerKey: Backend.messengerKey,
      navigatorKey: appNavigatorKey,
      title: 'CPI(M) Kerala',
      // Malayalam calendar, buttons and screen-reader text when Malayalam is on.
      locale: language.locale,
      supportedLocales: [for (final l in AppLang.values) l.locale],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: ThemeData(
        useMaterial3: true,
        fontFamily: 'Inter',
        // Inter has no Malayalam letters; Noto Sans Malayalam draws them.
        fontFamilyFallback: const ['NotoSansMalayalam'],
        scaffoldBackgroundColor: const Color(0xFFFFFFFF),
        // Party red for buttons, switches, pickers and dialogs (not the
        // Material purple).
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFFB3121B),
          primary: const Color(0xFFB3121B),
          surface: const Color(0xFFFFFFFF),
        ),
        progressIndicatorTheme: const ProgressIndicatorThemeData(color: Color(0xFFB3121B)),
        dialogTheme: const DialogThemeData(
          backgroundColor: Color(0xFFFFFFFF),
          titleTextStyle: TextStyle(
            fontFamily: 'Fraunces',
            fontFamilyFallback: ['NotoSerifMalayalam', 'NotoSansMalayalam'],
            fontSize: 20,
            fontWeight: FontWeight.w600,
            color: Color(0xFF17110F),
          ),
        ),
        // Page titles in the serif used across the app.
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFFFFFFFF),
          surfaceTintColor: Colors.transparent,
          foregroundColor: Color(0xFF17110F),
          titleTextStyle: TextStyle(
            fontFamily: 'Fraunces',
            fontFamilyFallback: ['NotoSerifMalayalam', 'NotoSansMalayalam'],
            fontSize: 21,
            fontWeight: FontWeight.w600,
            color: Color(0xFF17110F),
          ),
        ),
        dividerTheme: const DividerThemeData(color: Color(0xFFEBDDD2), thickness: 0.6),
      ),
      builder: (context, child) => LanguageScope(child: child!),
      home: const AppGate(),
    );
  }
}

/// Shows the splash while connecting to the server (restoring a saved
/// login), then the login screen until the user logs in or taps "Skip for
/// now".
class AppGate extends StatefulWidget {
  const AppGate({super.key});

  @override
  State<AppGate> createState() => _AppGateState();
}

class _AppGateState extends State<AppGate> {
  bool _skipped = false;
  bool _ready = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _connect();
  }

  Future<void> _connect() async {
    if (_failed) setState(() => _failed = false);
    // News, programmes and photos load alongside; the app opens without them.
    unawaited(PublicContent.instance.load());
    // Let the splash animation finish even when the connection is quick.
    final minimum = Future<void>.delayed(
      _ready ? Duration.zero : SplashScreen.introLength + const Duration(milliseconds: 500),
    );
    try {
      if (Backend.hasSession &&
          await Backend.restoreSession() == SignInResult.ok) {
        // Logged in from last time.
      } else {
        if (Backend.hasSession) await Backend.signOut();
        await Backend.loadPublic();
      }
      await minimum;
      if (mounted) setState(() => _ready = true);
    } catch (error) {
      debugPrint('Could not connect: $error');
      await minimum;
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 650),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: Tween<double>(begin: 1.04, end: 1).animate(animation),
          child: child,
        ),
      ),
      child: !_ready
          ? SplashScreen(key: const ValueKey('splash'), failed: _failed, onRetry: _connect)
          : ListenableBuilder(
              key: const ValueKey('app'),
              listenable: OrgSession.instance,
              builder: (context, _) {
                if (OrgSession.instance.isGuest && !_skipped) {
                  return LoginScreen(onSkip: () => setState(() => _skipped = true));
                }
                // DYFI / SFI people who are not party members: their own space.
                if (OrgSession.instance.isMassOrg) return const MassOrgShell();
                return const CpimHomeScreen();
              },
            ),
    );
  }
}

class CpimHomeScreen extends StatefulWidget {
  const CpimHomeScreen({super.key});

  @override
  State<CpimHomeScreen> createState() => _CpimHomeScreenState();
}

class _CpimHomeScreenState extends State<CpimHomeScreen> {
  final PageController _newsController = PageController();
  int _currentNewsPage = 0;
  int _selectedNavIndex = 0;

  static const Color _brandRed = Color(0xFFB80A0A);
  static const Color _deepRed = Color(0xFF7A0404);
  static const Color _bgPage = Color(0xFFFFFFFF);
  static const Color _darkText = Color(0xFF141414);

  PublicContent get _content => PublicContent.instance;

  /// Latest news for the Home carousel (what the public sees).
  List<NewsPost> get _newsItems => _content.publishedPosts.take(5).toList();

  /// Newest gallery photos for the Home strip.
  List<GalleryPhoto> get _galleryPhotos => _content.publishedPhotos.take(12).toList();

  @override
  void initState() {
    super.initState();
    Backend.arrivedCircular.addListener(_onCircularArrived);
    // A tapped push notification can open its circular or chat now.
    WidgetsBinding.instance.addPostFrameCallback((_) => PushService.instance.homeReady(true));
    // Someone gave this person access since they last looked: say who, once.
    if (!OrgSession.instance.isGuest) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) NewAccessNotice.maybeShow(context);
      });
    }
  }

  @override
  void dispose() {
    Backend.arrivedCircular.removeListener(_onCircularArrived);
    PushService.instance.homeReady(false);
    _newsController.dispose();
    super.dispose();
  }

  /// A new State circular reached this secretary's committee while the app
  /// is open: say so, with a way straight to it.
  void _onCircularArrived() {
    final id = Backend.arrivedCircular.value;
    if (id == null || !mounted || !_repo.hasCircular(id)) return;
    final c = _repo.circular(id);
    showTopToast(
      c.title,
      title: c.isUrgent ? 'URGENT CIRCULAR · STATE COMMITTEE' : 'NEW CIRCULAR · STATE COMMITTEE',
      kind: ToastKind.circular,
      actionLabel: 'Open',
      onAction: () => openCircular(context, id),
      duration: const Duration(seconds: 7),
    );
    Backend.arrivedCircular.value = null;
  }

  // ------------------------------------------------ navigation from Home
  OrgRepository get _repo => OrgRepository.instance;
  OrgSession get _session => OrgSession.instance;

  void _goToTab(int index) => setState(() => _selectedNavIndex = index);

  /// A member's tabs, in order; the bottom bar and the pages follow this.
  /// One tab per module. Meetings, tasks, circulars and chats live inside
  /// the Party tab (chats also from the icon on Home).
  static List<String> get _memberTabs => [
        'Home',
        'Party',
        // Voter lists and house visits, for people with booths or wards.
        if (GeoRepository.instance.hasAccess) 'Voters',
        'Study',
        'Media',
      ];

  /// Members: their meetings (or, with meetings off, the public programmes).
  void _openMeetingsOrEvents() =>
      AppFeatures.meetings ? openAsPage(context, const OrgMeetingsScreen()) : _openEvents();

  bool get _isGuest => _session.isGuest;

  void _push(Widget page) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

  void _openNewsList() => openPublicUpdates(context);

  void _openEvents() => openPublicUpdates(context, UpdatesTab.programmes);

  void _openSignIn() => _push(const LoginScreen());

  PublicEvent? get _nextPublicEvent => _content.nextEvent;


  void _openCirculars() => Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => const CircularsScreen()));

  void _openNews(NewsPost item) => openNewsPost(context, item);

  void _openGallery(int index) => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => GalleryViewer(photos: _galleryPhotos, initialIndex: index),
        ),
      );

  /// "Report an Issue": logs it as a task for the signed-in committee.
  Future<void> _reportIssue() async {
    final action = await showAddActionSheet(context, _session.unit);
    if (action != null && mounted) {
      showOrgSnack(context, 'Added to ${_session.unit.name} tasks.');
    }
  }

  Future<void> _scheduleMeeting() async {
    final meeting = await showScheduleMeetingSheet(context, _session.unit);
    if (meeting != null && mounted) openMeeting(context, meeting.id);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bgPage,
      body: Stack(
        children: [
          // Subtle bottom skyline watermark behind the floating nav bar
          Positioned(
            left: 0,
            right: 0,
            // sits right on top of the bar, as in the reference
            bottom: MediaQuery.of(context).padding.bottom + 2 + 54 - 3,
            child: Opacity(
              opacity: 1,
              child: SizedBox(
                height: 35,
                child: Image.asset(
                  'assets/images/kerala_skyline.png',
                  fit: BoxFit.fill,
                  errorBuilder: (_, __, ___) =>
                      const CustomPaint(painter: _SkylinePainter()),
                ),
              ),
            ),
          ),

          // Scrollable body: Home here; the other tabs come from lib/organisation.
          if (_selectedNavIndex == 0 && !_isGuest && _session.memberId != null)
            Positioned.fill(
              child: HomeDashboard(
                onOpenTab: (t) {
                  final i = _memberTabs.indexOf(t);
                  if (i >= 0) _goToTab(i);
                },
              ),
            )
          else if (_selectedNavIndex != 0)
            Positioned.fill(
              child: StatusBarScrim(
                // Every member tab has a white page and dark status icons.
                light: !_isGuest,
                // Rebuild when someone signs in or out.
                child: ListenableBuilder(
                  listenable: Listenable.merge([_session, GeoRepository.instance]),
                  builder: (context, _) => _organisationTab(_selectedNavIndex),
                ),
              ),
            )
          else
          ListenableBuilder(
            listenable: Listenable.merge([_repo, _session, _content]),
            builder: (context, _) => SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 104),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildHeroWithQuickActions(context),
                if (!_isGuest && _session.memberId != null)
                  const OpenPollBanner(padding: EdgeInsets.fromLTRB(16.5, 14, 16.5, 0)),
                const SizedBox(height: 22),
                _buildSectionHeader(
                  title: 'Latest News',
                  actionLabel: 'View All',
                  onTap: _isGuest ? () => _goToTab(1) : _openNewsList,
                ),
                const SizedBox(height: 9),
                _buildLatestNewsCarousel(),
                const SizedBox(height: 15),
                _buildSectionHeader(
                  title: 'Upcoming Events',
                  actionLabel: 'View Calendar',
                  onTap: _isGuest ? _openEvents : _openMeetingsOrEvents,
                ),
                const SizedBox(height: 9),
                // Visitors see public programmes; members see their meetings
                // (or the programmes too, while meetings are off).
                if (_isGuest || !AppFeatures.meetings)
                  _buildPublicEventCard(_nextPublicEvent)
                else
                  _buildUpcomingEventCard(_repo.nextMeetingFor(_session.unitId)),
                if (_isGuest) ...[
                  const SizedBox(height: 18),
                  _buildExplorePartyBanner(),
                ],
                // Members: study and posters live here, not in the Party tab
                // (the Party tab is the organisation only).
                if (!_isGuest && _session.memberId != null) ...[
                  const SizedBox(height: 18),
                  _buildMemberCorner(),
                ],
                const SizedBox(height: 21),
                _buildSectionHeader(
                  title: 'What We Stand For',
                  actionLabel: 'Read',
                  onTap: () => _push(
                    const CommitmentViewer(items: partyCommitments),
                  ),
                ),
                const SizedBox(height: 10),
                const CommitmentsCarousel(),
                const SizedBox(height: 21),
                _buildSectionHeader(
                  title: 'Videos',
                  actionLabel: 'View All',
                  onTap: () => openVideosScreen(context),
                ),
                const SizedBox(height: 10),
                const HomeVideosStrip(),
                const SizedBox(height: 21),
                _buildSectionHeader(
                  title: 'Photo Gallery',
                  actionLabel: 'View All',
                  onTap: () => openPublicUpdates(context, UpdatesTab.photos),
                ),
                const SizedBox(height: 10),
                _buildPhotoGallery(),
              ],
            ),
          ),
          ),

          // Floating Pill Bottom Navigation Bar
          // Visitors keep their floating bar; members get the flat white one
          // of the new look.
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: ListenableBuilder(
              listenable: Listenable.merge([_session, _repo, ChatService.instance, GeoRepository.instance]),
              builder: (context, _) => _isGuest
                  ? Padding(
                      padding: EdgeInsets.fromLTRB(13, 0, 13, MediaQuery.of(context).padding.bottom + 2),
                      child: _buildFloatingBottomNav(),
                    )
                  : LxNavBar(tabs: _memberTabs, selected: _selectedNavIndex, onTap: _goToTab),
            ),
          ),
        ],
      ),
    );
  }

  /// Hero banner + layered red wave + overlapping 4 quick-action cards
  Widget _buildHeroWithQuickActions(BuildContext context) {
    final topPadding = MediaQuery.of(context).padding.top;
    final screenWidth = MediaQuery.of(context).size.width;
    // Top of the logo row; everything in the hero is laid out from here,
    // using the proportions of the reference mockup.
    final heroTop = topPadding - 12;
    // The bottom ribbon + blush curve is painted on top of the photo so it
    // follows the reference exactly (see _HeroRibbonPainter).
    const heroImageAspect = 1672 / 941;
    // Sized so the flag fills the right side (as in the reference) and the
    // photo's ribbon + crowd run down to the quick-action cards.
    final heroImageWidth = 1.269 * screenWidth;
    final heroImageTop = heroTop - 18;
    final heroHeight = math.max(
      heroImageTop + heroImageWidth / heroImageAspect,
      heroTop + 300,
    );

    return Stack(
      clipBehavior: Clip.none,
      children: [
        // Hero background container
        SizedBox(
          height: heroHeight,
          width: double.infinity,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Deep red base (shows above the photo, behind the status bar)
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF8E0606), Color(0xFFB01010), Color(0xFF9A0A0A)],
                  ),
                ),
              ),

              // Rally & red flag photo: placed so the big flag sits on the
              // right, below the header, with the crowd under it (as in the
              // reference).
              Positioned(
                left: -0.209 * screenWidth,
                top: heroImageTop,
                width: heroImageWidth,
                child: ShaderMask(
                  shaderCallback: (rect) => const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: [0.0, 0.14],
                    colors: [Colors.transparent, Colors.white],
                  ).createShader(rect),
                  blendMode: BlendMode.dstIn,
                  child: Image.asset(
                'assets/images/hero_rally_sunrise.jpg',
                fit: BoxFit.fitWidth,
                errorBuilder: (_, __, ___) => Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Color(0xFF5D0000),
                        Color(0xFF9C0A0A),
                        Color(0xFFD61313),
                        Color(0xFF4B0000),
                      ],
                    ),
                  ),
                ),
              ),
                ),
              ),

              // Legibility overlays; faded out before the photo's bottom curve so
              // the blush part of the curve keeps the page colour.
              ShaderMask(
                shaderCallback: (rect) => const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [0.84, 0.93],
                  colors: [Colors.white, Colors.transparent],
                ).createShader(rect),
                blendMode: BlendMode.dstIn,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                      // Deep crimson vignette overlay for legibility on the left & top
                      Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.centerLeft,
                            end: Alignment.centerRight,
                            stops: const [0.0, 0.42, 0.66, 1.0],
                            colors: [
                              const Color(0xFF6B0000).withOpacity(0.62),
                              const Color(0xFF7D0303).withOpacity(0.40),
                              const Color(0xFF8C0808).withOpacity(0.08),
                              Colors.transparent,
                            ],
                          ),
                        ),
                      ),

                      // Top darkening gradient for status bar & header clarity
                      Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.center,
                            colors: [
                              const Color(0xFF520000).withOpacity(0.55),
                              Colors.transparent,
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),

              // Reference ribbon: thick red sweep on the left that slides under
              // the cards, thin band rising to the top-right, white below.
              Positioned.fill(
                child: CustomPaint(
                  painter: _HeroRibbonPainter(
                    top: heroTop,
                    pageColor: _bgPage,
                  ),
                ),
              ),

              // Header & Hero Copy
              Padding(
                padding: EdgeInsets.fromLTRB(20, heroTop, 18, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildTopBar(),
                    const SizedBox(height: 27),
                    const Text(
                      'Together\nfor a Democratic,\nSocialist Kerala',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 19.4,
                        fontWeight: FontWeight.w700,
                        height: 1.13,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 7),
                    Container(
                      width: 63,
                      height: 3,
                      decoration: BoxDecoration(
                        color: const Color(0xFFE61919),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'People • Progress • Equality',
                      style: TextStyle(
                        color: const Color(0xFFFFD9D9).withOpacity(0.95),
                        fontSize: 9,
                        fontStyle: FontStyle.italic,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                    const SizedBox(height: 13),
                    Row(
                      children: [
                        _buildKnowMoreButton(),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        // Overlapping 3 Quick Action Cards
        Padding(
          padding: EdgeInsets.only(top: heroTop + 248, left: 16.5, right: 16.5),
          child: Row(
            children: [
              // Updates -> circulars
              Expanded(
                child: _QuickActionCard(
                  icon: Icons.newspaper_rounded,
                  title: 'Updates',
                  subtitle: 'News & Media',
                  onTap: _isGuest
                      ? () => _goToTab(1)
                      : _session.receivesCirculars
                          ? _openCirculars
                          : _openNewsList,
                ),
              ),
              const SizedBox(width: 8.5),
              // Events -> Meetings tab (badge: meetings waiting for minutes)
              Expanded(
                child: _QuickActionCard(
                  icon: Icons.calendar_month_rounded,
                  title: 'Events',
                  subtitle: 'Programmes',
                  badge: _session.isSecretary && AppFeatures.meetings
                      ? _repo.awaitingMinutesWithin(_session.unitId).length
                      : 0,
                  onTap: _isGuest ? _openEvents : _openMeetingsOrEvents,
                ),
              ),
              const SizedBox(width: 8.5),
              Expanded(
                child: _QuickActionCard(
                  icon: Icons.handshake_rounded,
                  title: 'Public\nServices',
                  subtitle: 'Report an Issue',
                  onTap: _session.isSecretary ? _reportIssue : () => _push(const PublicIssueScreen()),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTopBar() {
    return Row(
      children: [
        // Emblem logo
        SizedBox(
          width: 48,
          height: 46,
          child: Image.asset(
            'assets/images/cpim_emblem.png',
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => const Icon(
              Icons.star_rounded,
              color: Colors.white,
              size: 42,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Container(
          width: 1,
          height: 48,
          color: Colors.white.withOpacity(0.6),
        ),
        const SizedBox(width: 9),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  'CPI(M)',
                  maxLines: 1,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18.5,
                    fontWeight: FontWeight.w700,
                    height: 1.05,
                  ),
                ),
              ),
              SizedBox(height: 4),
              Text(
                'COMMUNIST PARTY OF INDIA\n(MARXIST)',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 7.8,
                  fontWeight: FontWeight.w500,
                  height: 1.25,
                  letterSpacing: 0,
                ),
              ),
            ],
          ),
        ),

        // Notification bell
        Stack(
          clipBehavior: Clip.none,
          children: [
            IconButton(
              tooltip: tr(_isGuest
                  ? 'Sign in'
                  : _session.receivesCirculars
                      ? 'Circulars'
                      : 'Profile'),
              onPressed: _isGuest
                  ? _openSignIn
                  : _session.receivesCirculars
                      ? _openCirculars
                      : () => openProfile(context),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
              icon: Icon(
                _isGuest || !_session.receivesCirculars
                    ? Icons.account_circle_outlined
                    : Icons.notifications_none_rounded,
                color: Colors.white,
                size: 23,
              ),
            ),
          ],
        ),
        const SizedBox(width: 10),

        // Language switch (English / മലയാളം)
        const LanguageChip(),
      ],
    );
  }

  Widget _buildKnowMoreButton() {
    return InkWell(
      onTap: () => _goToTab(1),
      borderRadius: BorderRadius.circular(24),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.06),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: Colors.white.withOpacity(0.85),
            width: 1.2,
          ),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Know More',
              style: TextStyle(
                color: Colors.white,
                fontSize: 8.8,
                fontWeight: FontWeight.w600,
              ),
            ),
            SizedBox(width: 6),
            Icon(Icons.arrow_forward_rounded, color: Colors.white, size: 12),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader({
    required String title,
    required String actionLabel,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 17),
      child: Row(
        children: [
          Container(
            width: 3,
            height: 15,
            decoration: BoxDecoration(
              color: _brandRed,
              borderRadius: BorderRadius.circular(1.5),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            title,
            style: const TextStyle(
              color: _darkText,
              fontSize: 14.8,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.2,
            ),
          ),
          const Spacer(),
          GestureDetector(
            onTap: onTap,
            child: Row(
              children: [
                Text(
                  actionLabel,
                  style: const TextStyle(
                    color: _brandRed,
                    fontSize: 8.8,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 3),
                const Icon(
                  Icons.arrow_forward_rounded,
                  color: _brandRed,
                  size: 13,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLatestNewsCarousel() {
    final items = _newsItems;
    if (items.isEmpty) {
      return SizedBox(
        height: 91,
        child: Center(
          child: _content.isLoading || !_content.hasLoaded
              ? const CircularProgressIndicator(color: _brandRed, strokeWidth: 2.4)
              : Text(
                  _content.failed ? 'Could not load the news.' : 'No news yet.',
                  style: const TextStyle(color: Color(0xFF6E6565), fontSize: 12.5),
                ),
        ),
      );
    }
    final current = _currentNewsPage.clamp(0, items.length - 1);
    return Column(
      children: [
        SizedBox(
          height: 91,
          child: PageView.builder(
            controller: _newsController,
            itemCount: items.length,
            onPageChanged: (index) => setState(() => _currentNewsPage = index),
            itemBuilder: (context, index) {
              final item = items[index];
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 17),
                child: GestureDetector(
                  onTap: () => _openNews(item),
                  child: Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFFFAF3F3),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.white, width: 1.5),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF7A0404).withOpacity(0.08),
                        blurRadius: 14,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      // Left Image
                      ClipRRect(
                        borderRadius: const BorderRadius.only(
                          topLeft: Radius.circular(10.5),
                          bottomLeft: Radius.circular(10.5),
                        ),
                        child: SizedBox(
                          width: 141,
                          height: double.infinity,
                          child: PublicImage(
                            item.imagePath,
                            alignment: Alignment.topCenter,
                            cacheWidth: 420,
                            fallback: Container(
                              color: _brandRed.withOpacity(0.85),
                              child: const Icon(
                                Icons.article_outlined,
                                color: Colors.white70,
                                size: 36,
                              ),
                            ),
                          ),
                        ),
                      ),

                      // Right Content
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(13, 10, 9, 8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFA80808),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  item.tag,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 7,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Expanded(
                                child: Padding(
                                  // keep the headline clear of the arrow, as in the reference
                                  padding: const EdgeInsets.only(right: 24),
                                  child: Text(
                                  item.title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: _darkText,
                                    fontSize: 13.2,
                                    fontWeight: FontWeight.w700,
                                    height: 1.18,
                                  ),
                                ),
                                ),
                              ),
                              Row(
                                children: [
                                  const Icon(
                                    Icons.access_time_rounded,
                                    size: 10,
                                    color: Color(0xFF6E6565),
                                  ),
                                  const SizedBox(width: 4),
                                  Expanded(
                                    child: Text(
                                      item.meta,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Color(0xFF6E6565),
                                        fontSize: 8.3,
                                        fontWeight: FontWeight.w400,
                                      ),
                                    ),
                                  ),
                                  Container(
                                    width: 18,
                                    height: 18,
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      shape: BoxShape.circle,
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black.withOpacity(0.08),
                                          blurRadius: 4,
                                          offset: const Offset(0, 2),
                                        ),
                                      ],
                                    ),
                                    child: const Icon(
                                      Icons.arrow_forward_rounded,
                                      size: 11,
                                      color: _darkText,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 11),
        // Pagination Dots
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(items.length, (i) {
            final isActive = i == current;
            return AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              margin: const EdgeInsets.symmetric(horizontal: 2.5),
              width: isActive ? 10 : 7,
              height: 4,
              decoration: BoxDecoration(
                color: isActive ? _brandRed : const Color(0xFFDDC8C8),
                borderRadius: BorderRadius.circular(4),
              ),
            );
          }),
        ),
      ],
    );
  }

  /// Next meeting for the signed-in committee (or the units below it).
  Widget _buildUpcomingEventCard(Meeting? meeting) {
    if (meeting == null) return _buildNoMeetingCard();
    final unit = _repo.unit(meeting.unitId);
    return _buildEventCard(
      d: meeting.startsAt,
      title: meeting.unitId == _session.unitId ? meeting.title : '${unit.name} meeting',
      venue: meeting.venue,
      onOpen: () => openMeeting(context, meeting.id),
    );
  }

  /// Next public programme, for visitors.
  Widget _buildPublicEventCard(PublicEvent? event) {
    if (event == null) return _buildNoMeetingCard();
    return _buildEventCard(
      d: event.startsAt,
      title: event.title,
      venue: event.venue,
      onOpen: () => openPublicEvent(context, event),
    );
  }

  /// Event card in the reference style (date block, details, red button).
  Widget _buildEventCard({
    required DateTime d,
    required String title,
    required String venue,
    required VoidCallback onOpen,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.5),
      child: GestureDetector(
        onTap: onOpen,
        child: Container(
        height: 70,
        decoration: BoxDecoration(
          color: const Color(0xFFF9F1F1),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white, width: 1.5),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF7A0404).withOpacity(0.08),
              blurRadius: 14,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10.5),
          child: Stack(
            children: [
              // Subtle faded crowd image on the right side
              Positioned.fill(
                child: ShaderMask(
                  shaderCallback: (rect) => const LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    stops: [0.22, 0.72, 1.0],
                    colors: [
                      Colors.transparent,
                      Color(0x55FFFFFF),
                      Color(0xBBFFFFFF),
                    ],
                  ).createShader(rect),
                  blendMode: BlendMode.dstIn,
                  child: Image.asset(
                    'assets/images/Gemini_Generated_Image_vnrhwevnrhwevnrh.png',
                    fit: BoxFit.cover,
                    cacheWidth: 900,
                    errorBuilder: (_, __, ___) => Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Colors.transparent,
                            _brandRed.withOpacity(0.14),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),

              // Foreground Event Info
              Row(
                children: [
                  // Date column
                  SizedBox(
                    width: 75,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          monthShort(d).toUpperCase(),
                          style: const TextStyle(
                            color: _brandRed,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.3,
                          ),
                        ),
                        Text(
                          twoDigits(d.day),
                          style: const TextStyle(
                            color: _deepRed,
                            fontSize: 25,
                            fontWeight: FontWeight.w700,
                            height: 1.0,
                          ),
                        ),
                        Text(
                          weekdayShort(d),
                          style: const TextStyle(
                            color: Color(0xFF3E3535),
                            fontSize: 9.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Vertical divider
                  Container(
                    width: 1,
                    height: 54,
                    color: const Color(0xFFDFCACA),
                  ),

                  // Event Title, Venue & Time
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              title,
                              maxLines: 1,
                              style: const TextStyle(
                                color: _darkText,
                                fontSize: 10.2,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              const Icon(
                                Icons.location_on_outlined,
                                size: 10.5,
                                color: Color(0xFF4A4040),
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  venue,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Color(0xFF3A3232),
                                    fontSize: 8.2,
                                    fontWeight: FontWeight.w400,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Row(
                            children: [
                              const Icon(
                                Icons.access_time_rounded,
                                size: 10.5,
                                color: Color(0xFF4A4040),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                '${formatTime(d)} · ${relativeDay(d)}',
                                style: const TextStyle(
                                  color: Color(0xFF3A3232),
                                  fontSize: 8.2,
                                  fontWeight: FontWeight.w400,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Register Pill Button
                  Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: InkWell(
                      onTap: onOpen,
                      borderRadius: BorderRadius.circular(22),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 7.5,
                        ),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFFD91212), Color(0xFFA50606)],
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                          ),
                          borderRadius: BorderRadius.circular(22),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFFB80A0A).withOpacity(0.35),
                              blurRadius: 8,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'View',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 9.2,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            SizedBox(width: 4),
                            Icon(
                              Icons.arrow_forward_rounded,
                              color: Colors.white,
                              size: 12,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }

  Widget _buildNoMeetingCard() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.5),
      child: Container(
        height: 70,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: const Color(0xFFF9F1F1),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white, width: 1.5),
        ),
        child: Row(
          children: [
            const Icon(Icons.event_busy_rounded, color: _brandRed, size: 22),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                _isGuest || !AppFeatures.meetings ? 'No programmes announced yet' : 'No meetings scheduled yet',
                style: const TextStyle(color: _darkText, fontSize: 10.5, fontWeight: FontWeight.w600),
              ),
            ),
            if (!_isGuest && AppFeatures.meetings && _session.isSecretary)
              TextButton(
                onPressed: _scheduleMeeting,
                style: TextButton.styleFrom(foregroundColor: _brandRed),
                child: const Text('Schedule', style: TextStyle(fontSize: 10)),
              ),
          ],
        ),
      ),
    );
  }

  /// Visitors: a way into "Explore the party" (the Party tab).
  /// Two cards for signed-in members: party study and posters to share.
  Widget _buildMemberCorner() {
    Widget card({
      required IconData icon,
      required String title,
      required String subtitle,
      required List<Color> colors,
      required VoidCallback onTap,
    }) {
      return Expanded(
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            height: 96,
            padding: const EdgeInsets.fromLTRB(13, 12, 10, 11),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: colors,
              ),
              boxShadow: [
                BoxShadow(
                  color: _deepRed.withValues(alpha: 0.18),
                  blurRadius: 14,
                  offset: const Offset(0, 7),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withValues(alpha: 0.16),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
                  ),
                  child: Icon(icon, color: Colors.white, size: 17),
                ),
                const Spacer(),
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white70, fontSize: 11),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.5),
      child: Row(
        children: [
          card(
            icon: Icons.local_library_rounded,
            title: 'Party study',
            subtitle: 'Classes, documents, books',
            colors: const [Color(0xFF5D0000), Color(0xFF9E0B0B)],
            onTap: () => openStudyCentre(context),
          ),
          const SizedBox(width: 10),
          card(
            icon: Icons.campaign_rounded,
            title: "Today's posts",
            subtitle: 'Share on WhatsApp',
            colors: const [Color(0xFF8E0606), Color(0xFFC81212)],
            onTap: () => openMediaFeed(context),
          ),
        ],
      ),
    );
  }

  Widget _buildExplorePartyBanner() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.5),
      child: GestureDetector(
        onTap: () => _goToTab(2),
        child: Container(
          height: 92,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: const LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [Color(0xFF8E0606), Color(0xFFC81212)],
            ),
            boxShadow: [
              BoxShadow(
                color: _deepRed.withValues(alpha: 0.22),
                blurRadius: 16,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Stack(
            children: [
              Positioned(
                right: -18,
                top: -14,
                bottom: -14,
                child: Opacity(
                  opacity: 0.16,
                  child: Image.asset('assets/images/cpim_emblem.png', fit: BoxFit.contain),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 14, 12),
                child: Row(
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withValues(alpha: 0.16),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.4)),
                      ),
                      child: const Icon(Icons.account_tree_rounded, color: Colors.white, size: 22),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Explore the party',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          SizedBox(height: 3),
                          Text(
                            'Structure, committees, leaders and offices',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: Colors.white70, fontSize: 12, height: 1.3),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.arrow_forward_rounded, color: Colors.white),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPhotoGallery() {
    final photos = _galleryPhotos;
    if (photos.isEmpty) {
      return SizedBox(
        height: 64,
        child: Center(
          child: Text(
            _content.hasLoaded ? 'No photos yet.' : '',
            style: const TextStyle(color: Color(0xFF6E6565), fontSize: 12.5),
          ),
        ),
      );
    }
    return SizedBox(
      height: 64,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 16.5),
        scrollDirection: Axis.horizontal,
        itemCount: photos.length,
        separatorBuilder: (_, __) => const SizedBox(width: 4),
        itemBuilder: (context, index) {
          return GestureDetector(
            onTap: () => _openGallery(index),
            child: Container(
            width: 98,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(7),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.1),
                  blurRadius: 8,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(7),
              child: PublicImage(
                photos[index].imagePath,
                cacheWidth: 360,
                fallback: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        _brandRed.withOpacity(0.9),
                        _deepRed.withOpacity(0.95),
                      ],
                    ),
                  ),
                  child: const Icon(
                    Icons.photo_library_outlined,
                    color: Colors.white70,
                  ),
                ),
              ),
            ),
            ),
          );
        },
      ),
    );
  }

  /// Organisation, Meetings and Tasks tabs.
  /// Visitors get News, Party (explore the organisation), Join (and Voter
  /// help, when switched on) instead.
  Widget _organisationTab(int index) => _isGuest
      ? switch (index) {
          1 => const NewsFeedScreen(),
          2 => const ExploreOrganisationScreen(),
          4 when AppFeatures.voterHelp => const VoterHelpScreen(),
          _ => const GetInvolvedScreen(),
        }
      : switch (_memberTabs[index.clamp(0, _memberTabs.length - 1)]) {
        'Party' => const OrganisationHubScreen(),
        'Voters' => const VotersTab(),
        'Study' => const StudyHomeScreen(),
        'Media' => const MediaHubScreen(),
        _ => const OrganisationHubScreen(),
      };

  Widget _buildFloatingBottomNav() {
    // Signed out while on a members-only tab: back to Home.
    final visitorTabs = AppFeatures.voterHelp ? 5 : 4;
    if (_isGuest && _selectedNavIndex >= visitorTabs) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _selectedNavIndex = 0);
      });
    }
    // Filled icons for every tab, as in the reference. Visitors get
    // public tabs; members get their party work.
    final items = _isGuest
        ? const [
            (icon: Icons.home_rounded, label: 'Home'),
            (icon: Icons.newspaper_rounded, label: 'News'),
            (icon: Icons.account_tree_rounded, label: 'Party'),
            (icon: Icons.volunteer_activism_rounded, label: 'Join'),
            if (AppFeatures.voterHelp) (icon: Icons.how_to_vote_rounded, label: 'Voter'),
          ]
        : [
            for (final t in _memberTabs)
              (
                icon: switch (t) {
                  'Home' => Icons.home_rounded,
                  'Party' => Icons.account_tree_rounded,
                  'Voters' => Icons.how_to_vote_rounded,
                  'Study' => Icons.menu_book_rounded,
                  _ => Icons.play_circle_filled_rounded,
                },
                label: t,
              ),
          ];

    return Container(
      height: 58,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(29),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF7A1A10).withOpacity(0.14),
            blurRadius: 28,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Frosted-glass bar (clipped), with the tabs drawn unclipped on top
          // so the selected tab's glow can spill outside the bar.
          Positioned.fill(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(29),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(29),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.white.withOpacity(0.96),
                  const Color(0xFFFFF8F5).withOpacity(0.94),
                ],
              ),
              border: Border.all(
                color: Colors.white,
                width: 1.2,
              ),
            ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: List.generate(items.length, (index) {
                final isSelected = _selectedNavIndex == index;
                final item = items[index];
                return Expanded(
                  child: LayoutBuilder(builder: (context, slot) => GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => setState(() => _selectedNavIndex = index),
                    child: SizedBox(
                      height: 58,
                      child: Stack(
                      clipBehavior: Clip.none,
                      alignment: Alignment.center,
                      children: [
                        // Glowing red rounded-square for the selected tab
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 240),
                          curve: Curves.easeOutCubic,
                          height: 50,
                          // A pill filling most of the tab's slot.
                          width: slot.maxWidth - 6,
                          padding: const EdgeInsets.symmetric(horizontal: 7),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(21),
                            // The selected tab: a dark ink pill.
                            color: null,
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Builder(builder: (context) {
                                // Unread chat messages on the Chats tab.
                                final count = switch (item.label) {
                                  'Chats' => ChatService.instance.totalUnread,
                                  _ => 0,
                                };
                                return Badge(
                                isLabelVisible: count > 0,
                                label: Text(count > 99 ? '99+' : '$count'),
                                backgroundColor: const Color(0xFFD50F0F),
                                textColor: Colors.white,
                                offset: const Offset(9, -5),
                                child: item.label == 'Party' && !_isGuest
                                    ? PartyEmblem(
                                        size: 23,
                                        color: isSelected ? const Color(0xFFB3121B) : const Color(0xFF4A403B),
                                      )
                                    : Icon(
                                        item.icon,
                                        size: 23,
                                        color: isSelected
                                            ? const Color(0xFFB3121B)
                                            : const Color(0xFF4A403B),
                                      ),
                              );
                              }),
                              const SizedBox(height: 2),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                item.label,
                                maxLines: 1,
                                softWrap: false,
                                style: TextStyle(
                                  color: isSelected
                                      ? const Color(0xFFB3121B)
                                      : const Color(0xFF3A3532),
                                  fontSize: 10.5,
                                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                                  height: 1.1,
                                ),
                              ),
                              ),
                            ],
                          ),
                        ),
                        // Short red underline sitting on the bar's bottom edge
                        Positioned(
                          bottom: 0,
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 240),
                            width: isSelected ? 30 : 0,
                            height: 3,
                            decoration: BoxDecoration(
                              color: const Color(0xFFB3121B),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                      ],
                    ),
                    ),
                  )),
                );
              }),
            ),
          ),
        ],
      ),
    );
  }
}

/// Frosted Quick-Action Card (Updates, Events, Public Services, Membership)
class _QuickActionCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  /// Red count in the corner (things waiting for you); hidden when 0.
  final int badge;

  const _QuickActionCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.onTap,
    this.badge = 0,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          _card(),
          if (badge > 0)
            Positioned(
              top: -4,
              right: -3,
              child: Container(
                constraints: const BoxConstraints(minWidth: 17),
                height: 17,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: const Color(0xFFE01010),
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: Colors.white, width: 1.5),
                ),
                child: Text(
                  '$badge',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                    height: 1,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _card() {
    return Container(
      height: 77,
      padding: const EdgeInsets.fromLTRB(5, 8, 5, 7),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFFFEFAFA),
            Color(0xFFF3E2E2),
          ],
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white, width: 1.4),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF7A0404).withOpacity(0.12),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          Icon(icon, color: const Color(0xFFC80B0B), size: 28),
          const SizedBox(height: 1),
          Expanded(
            child: Center(
              // Scale down instead of breaking words ("Membership",
              // "Public\nServices") on narrow phones.
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  title,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  style: const TextStyle(
                    color: Color(0xFF141414),
                    fontSize: 8.8,
                    fontWeight: FontWeight.w700,
                    height: 1.08,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 2),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    subtitle,
                    maxLines: 1,
                    style: const TextStyle(
                      color: Color(0xFF4A3F3F),
                      fontSize: 7,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 3),
              Container(
                width: 12,
                height: 12,
                decoration: const BoxDecoration(
                  color: Color(0xFFE3CECE),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.arrow_forward_rounded,
                  size: 8.5,
                  color: Color(0xFF2B2222),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Bottom of the hero, traced from the reference mockup. All y values are
/// points below [top] (the logo row); x values are fractions of the width.
class _HeroRibbonPainter extends CustomPainter {
  final double top;
  final Color pageColor;

  const _HeroRibbonPainter({required this.top, required this.pageColor});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    Offset p(double fx, double y) => Offset(fx * w, top + y);

    // Lower edge of the ribbon = upper edge of the blush area.
    // Right edge high (199) -> under card 3 (247) -> left edge low (292).
    void lowerEdge(Path path) {
      final a = p(0.60, 247), c1 = p(0.86, 213), c2 = p(0.70, 238);
      path
        ..cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, a.dx, a.dy);
      final b = p(0, 292), d1 = p(0.36, 257), d2 = p(0.13, 276);
      path.cubicTo(d1.dx, d1.dy, d2.dx, d2.dy, b.dx, b.dy);
    }

    // 1. Red ribbon: thick on the left, tapering to a thin band that rises
    //    to the top-right corner.
    final ribbon = Path()..moveTo(0, top + 222);
    var c1 = p(0.30, 226), c2 = p(0.48, 243), e = p(0.62, 237);
    ribbon.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, e.dx, e.dy);
    c1 = p(0.76, 229);
    c2 = p(0.90, 196);
    e = p(1.0, 180);
    ribbon
      ..cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, e.dx, e.dy)
      ..lineTo(w, top + 199);
    lowerEdge(ribbon);
    ribbon.close();

    final bounds = Rect.fromLTWH(0, top + 175, w, 125);
    canvas.drawPath(
      ribbon,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFFC80E0E),
            Color(0xFFE82020),
            Color(0xFFB20909),
            Color(0xFFDD1717),
            Color(0xFFA80707),
          ],
          stops: [0.0, 0.3, 0.55, 0.78, 1.0],
        ).createShader(bounds),
    );

    // Silk sheen along the top of the ribbon.
    final sheen = Path()..moveTo(0, top + 226);
    c1 = p(0.30, 230);
    c2 = p(0.48, 246);
    e = p(0.62, 240);
    sheen.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, e.dx, e.dy);
    canvas.drawPath(
      sheen,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..color = Colors.white.withOpacity(0.10)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
    // Thin glossy highlight on the ribbon's upper edge (as in the reference).
    final rimTop = Path()..moveTo(0, top + 223.5);
    c1 = p(0.30, 227.5);
    c2 = p(0.48, 244.5);
    e = p(0.62, 238.5);
    rimTop.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, e.dx, e.dy);
    c1 = p(0.76, 230.5);
    c2 = p(0.90, 197.5);
    e = p(1.0, 181.5);
    rimTop.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, e.dx, e.dy);
    canvas.drawPath(
      rimTop,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = const Color(0xFFFFB3B3).withOpacity(0.55)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.6),
    );

    // 2. Blush area below the ribbon (the page colour).
    final blush = Path()..moveTo(w, top + 199);
    lowerEdge(blush);
    blush
      ..lineTo(0, size.height)
      ..lineTo(w, size.height)
      ..close();
    canvas.drawPath(blush, Paint()..color = pageColor);

    // Soft white rim where the blush meets the ribbon.
    final rim = Path()..moveTo(w, top + 199);
    lowerEdge(rim);
    canvas.drawPath(
      rim,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = Colors.white.withOpacity(0.55)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5),
    );
  }

  @override
  bool shouldRepaint(covariant _HeroRibbonPainter old) =>
      old.top != top || old.pageColor != pageColor;
}

/// Faint Kerala skyline (palms, temple tower, church, mosque, buildings)
/// drawn above the bottom bar when assets/images/kerala_skyline.png is absent.
class _SkylinePainter extends CustomPainter {
  const _SkylinePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final base = size.height;
    const ink = Color(0xFF6E3A3A);
    final fill = Paint()..color = ink;
    final line = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    void block(double fx, double bw, double bh) =>
        canvas.drawRect(Rect.fromLTWH(fx * w, base - bh, bw, bh), fill);

    void palm(double fx, double ph) {
      final x = fx * w;
      final top = Offset(x + 5, base - ph);
      line.strokeWidth = 2.2;
      canvas.drawPath(
        Path()
          ..moveTo(x, base)
          ..quadraticBezierTo(x - 3, base - ph * 0.5, top.dx, top.dy),
        line,
      );
      line.strokeWidth = 1.5;
      const fronds = [
        Offset(-17, 5),
        Offset(-13, -5),
        Offset(-3, -10),
        Offset(9, -8),
        Offset(16, 4),
      ];
      for (final f in fronds) {
        canvas.drawPath(
          Path()
            ..moveTo(top.dx, top.dy)
            ..quadraticBezierTo(
              top.dx + f.dx * 0.5,
              top.dy + f.dy - 6,
              top.dx + f.dx,
              top.dy + f.dy,
            ),
          line,
        );
      }
    }

    void templeTower(double fx, double gw, double gh) {
      final cx = fx * w;
      var y = base;
      for (var i = 0; i < 5; i++) {
        final tw = gw * (1 - i * 0.17);
        final th = gh * (i == 0 ? 0.24 : 0.17);
        canvas.drawRect(Rect.fromLTWH(cx - tw / 2, y - th, tw, th), fill);
        y -= th;
      }
      canvas.drawRect(Rect.fromLTWH(cx - 2, y - 6, 4, 6), fill);
    }

    void church(double fx) {
      final cx = fx * w;
      canvas.drawRect(Rect.fromLTWH(cx - 10, base - 20, 20, 20), fill);
      canvas.drawPath(
        Path()
          ..moveTo(cx - 12, base - 20)
          ..lineTo(cx, base - 31)
          ..lineTo(cx + 12, base - 20)
          ..close(),
        fill,
      );
      canvas.drawRect(Rect.fromLTWH(cx - 2.5, base - 44, 5, 14), fill);
      line.strokeWidth = 1.6;
      canvas.drawLine(Offset(cx, base - 52), Offset(cx, base - 44), line);
      canvas.drawLine(Offset(cx - 3, base - 49), Offset(cx + 3, base - 49), line);
    }

    void mosque(double fx) {
      final cx = fx * w;
      canvas.drawRect(Rect.fromLTWH(cx - 14, base - 14, 28, 14), fill);
      canvas.drawArc(
        Rect.fromCircle(center: Offset(cx, base - 14), radius: 11),
        math.pi,
        math.pi,
        true,
        fill,
      );
      for (final dx in [-20.0, 16.5]) {
        canvas.drawRect(Rect.fromLTWH(cx + dx, base - 34, 3.5, 34), fill);
        canvas.drawCircle(Offset(cx + dx + 1.75, base - 35), 2.6, fill);
      }
    }

    canvas.drawRect(Rect.fromLTWH(0, base - 3, w, 3), fill);
    palm(0.03, 34);
    palm(0.08, 26);
    block(0.13, 14, 22);
    block(0.17, 10, 30);
    templeTower(0.27, 34, 48);
    block(0.36, 16, 26);
    palm(0.43, 30);
    church(0.51);
    block(0.58, 12, 34);
    block(0.62, 18, 20);
    mosque(0.72);
    palm(0.8, 32);
    block(0.85, 14, 24);
    palm(0.93, 36);
    palm(0.985, 26);
  }

  @override
  bool shouldRepaint(covariant _SkylinePainter oldDelegate) => false;
}
