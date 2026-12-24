import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import 'organisation/org_ui.dart';
import 'organisation/screens/meetings_screen.dart';
import 'organisation/screens/organisation_hub_screen.dart';
import 'organisation/screens/tasks_screen.dart';


void main() {
  WidgetsFlutterBinding.ensureInitialized();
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
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'CPI(M) Kerala',
      theme: ThemeData(
        useMaterial3: true,
        fontFamily: 'Inter',
        scaffoldBackgroundColor: const Color(0xFFF6EDED),
      ),
      home: const CpimHomeScreen(),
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
  String _selectedLanguage = 'മലയാളം';

  static const Color _brandRed = Color(0xFFB80A0A);
  static const Color _deepRed = Color(0xFF7A0404);
  static const Color _bgBlush = Color(0xFFF6EDED);
  static const Color _darkText = Color(0xFF141414);

  final List<_NewsItem> _newsItems = const [
    _NewsItem(
      tag: 'Party News',
      title: 'People’s welfare remains our commitment: CPI(M)',
      meta: 'Jul 28, 2025 • 5 min read',
      imageAsset: 'assets/images/news_cm_speaker.jpg',
    ),
    _NewsItem(
      tag: 'State Committee',
      title: 'Public outreach campaign expands across all 14 districts',
      meta: 'Jul 26, 2025 • 4 min read',
      imageAsset: 'assets/images/leaders_rally.jpg',
    ),
    _NewsItem(
      tag: 'Statement',
      title: 'Strengthening local self-governance and cooperative sector',
      meta: 'Jul 24, 2025 • 3 min read',
      imageAsset: 'assets/images/grassroots_flag.jpg',
    ),
  ];

  final List<String> _galleryAssets = const [
    'assets/images/Gemini_Generated_Image_vnrhwevnrhwevnrh.png',
    'assets/images/grassroots_flag.jpg',
    'assets/images/leaders_rally.jpg',
    'assets/images/cm_press_meet.jpg',
    'assets/images/cm_portrait.jpg',
  ];

  @override
  void dispose() {
    _newsController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bgBlush,
      body: Stack(
        children: [
          // Subtle bottom skyline watermark behind the floating nav bar
          Positioned(
            left: 0,
            right: 0,
            bottom: MediaQuery.of(context).padding.bottom + 46,
            child: Opacity(
              opacity: 0.16,
              child: SizedBox(
                height: 46,
                child: Image.asset(
                  'assets/images/kerala_skyline.png',
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) =>
                      const CustomPaint(painter: _SkylinePainter()),
                ),
              ),
            ),
          ),

          // Scrollable body: Home here; the other tabs come from lib/organisation.
          if (_selectedNavIndex != 0)
            Positioned.fill(child: StatusBarScrim(child: _organisationTab(_selectedNavIndex)))
          else
          SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 104),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildHeroWithQuickActions(context),
                const SizedBox(height: 22),
                _buildSectionHeader(
                  title: 'Latest News',
                  actionLabel: 'View All',
                  onTap: () {},
                ),
                const SizedBox(height: 9),
                _buildLatestNewsCarousel(),
                const SizedBox(height: 15),
                _buildSectionHeader(
                  title: 'Upcoming Events',
                  actionLabel: 'View Calendar',
                  onTap: () {},
                ),
                const SizedBox(height: 9),
                _buildUpcomingEventCard(),
                const SizedBox(height: 21),
                _buildSectionHeader(
                  title: 'Photo Gallery',
                  actionLabel: 'View All',
                  onTap: () {},
                ),
                const SizedBox(height: 10),
                _buildPhotoGallery(),
              ],
            ),
          ),

          // Floating Pill Bottom Navigation Bar
          Positioned(
            left: 13,
            right: 13,
            bottom: MediaQuery.of(context).padding.bottom + 2,
            child: _buildFloatingBottomNav(),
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
    final heroTop = topPadding - 4;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        // Hero background container
        SizedBox(
          height: heroTop + 296,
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
                left: -0.109 * screenWidth,
                top: heroTop - 11,
                width: 1.154 * screenWidth,
                child: ShaderMask(
                  shaderCallback: (rect) => const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: [0.0, 0.16],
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

              // Sweeping layered wave at bottom of Hero
              Positioned(
                left: 0,
                right: 0,
                bottom: -1,
                height: 100,
                child: CustomPaint(
                  painter: _HeroWavePainter(bottomFillColor: _bgBlush),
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
                    _buildKnowMoreButton(),
                  ],
                ),
              ),
            ],
          ),
        ),

        // Overlapping 4 Quick Action Cards
        Padding(
          padding: EdgeInsets.only(top: heroTop + 248, left: 16.5, right: 16.5),
          child: Row(
            children: const [
              Expanded(
                child: _QuickActionCard(
                  icon: Icons.newspaper_rounded,
                  title: 'Updates',
                  subtitle: 'News & Media',
                ),
              ),
              SizedBox(width: 8.5),
              Expanded(
                child: _QuickActionCard(
                  icon: Icons.calendar_month_rounded,
                  title: 'Events',
                  subtitle: 'Programmes',
                ),
              ),
              SizedBox(width: 8.5),
              Expanded(
                child: _QuickActionCard(
                  icon: Icons.handshake_rounded,
                  title: 'Public\nServices',
                  subtitle: 'Report an Issue',
                ),
              ),
              SizedBox(width: 8.5),
              Expanded(
                child: _QuickActionCard(
                  icon: Icons.badge_rounded,
                  title: 'Membership',
                  subtitle: 'Join / Renew',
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
              Text(
                'CPI(M)',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 18.5,
                  fontWeight: FontWeight.w700,
                  height: 1.05,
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

        // Notification Bell with Red Unread Dot
        Stack(
          clipBehavior: Clip.none,
          children: [
            IconButton(
              onPressed: () {},
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
              icon: const Icon(
                Icons.notifications_none_rounded,
                color: Colors.white,
                size: 23,
              ),
            ),
            Positioned(
              right: 2,
              top: 0,
              child: Container(
                width: 6.5,
                height: 6.5,
                decoration: BoxDecoration(
                  color: const Color(0xFFFF2424),
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFF6B0000), width: 1),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(width: 10),

        // Malayalam Language Switcher Pill
        GestureDetector(
          onTap: () {
            setState(() {
              _selectedLanguage =
                  _selectedLanguage == 'മലയാളം' ? 'English' : 'മലയാളം';
            });
          },
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 6, sigmaY: 6),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(
                    color: Colors.white.withOpacity(0.75),
                    width: 1,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _selectedLanguage,
                      style: GoogleFonts.notoSansMalayalam(
                        color: Colors.white,
                        fontSize: 9,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(width: 2),
                    const Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: Colors.white,
                      size: 13,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildKnowMoreButton() {
    return InkWell(
      onTap: () {},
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
    return Column(
      children: [
        SizedBox(
          height: 91,
          child: PageView.builder(
            controller: _newsController,
            itemCount: _newsItems.length,
            onPageChanged: (index) => setState(() => _currentNewsPage = index),
            itemBuilder: (context, index) {
              final item = _newsItems[index];
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 17),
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
                          child: Image.asset(
                            item.imageAsset,
                            fit: BoxFit.cover,
                            alignment: Alignment.topCenter,
                            errorBuilder: (_, __, ___) => Container(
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
              );
            },
          ),
        ),
        const SizedBox(height: 11),
        // Pagination Dots
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(_newsItems.length, (i) {
            final isActive = i == _currentNewsPage;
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

  Widget _buildUpcomingEventCard() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.5),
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
                  const SizedBox(
                    width: 75,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          'AUG',
                          style: TextStyle(
                            color: _brandRed,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.3,
                          ),
                        ),
                        Text(
                          '02',
                          style: TextStyle(
                            color: _deepRed,
                            fontSize: 25,
                            fontWeight: FontWeight.w700,
                            height: 1.0,
                          ),
                        ),
                        Text(
                          'Sat',
                          style: TextStyle(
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
                  const Expanded(
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: 12),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              'State Committee Meeting',
                              maxLines: 1,
                              style: TextStyle(
                                color: _darkText,
                                fontSize: 10.2,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          SizedBox(height: 4),
                          Row(
                            children: [
                              Icon(
                                Icons.location_on_outlined,
                                size: 10.5,
                                color: Color(0xFF4A4040),
                              ),
                              SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  'Thiruvananthapuram',
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: Color(0xFF3A3232),
                                    fontSize: 8.2,
                                    fontWeight: FontWeight.w400,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          SizedBox(height: 3),
                          Row(
                            children: [
                              Icon(
                                Icons.access_time_rounded,
                                size: 10.5,
                                color: Color(0xFF4A4040),
                              ),
                              SizedBox(width: 4),
                              Text(
                                '9:30 AM',
                                style: TextStyle(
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
                      onTap: () {},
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
                              'Register',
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
    );
  }

  Widget _buildPhotoGallery() {
    return SizedBox(
      height: 64,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 16.5),
        scrollDirection: Axis.horizontal,
        itemCount: _galleryAssets.length,
        separatorBuilder: (_, __) => const SizedBox(width: 4),
        itemBuilder: (context, index) {
          return Container(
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
              child: Image.asset(
                _galleryAssets[index],
                fit: BoxFit.cover,
                cacheWidth: 360,
                errorBuilder: (_, __, ___) => Container(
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
          );
        },
      ),
    );
  }

  /// Organisation, Meetings and Tasks tabs.
  Widget _organisationTab(int index) => switch (index) {
        1 => const OrganisationHubScreen(),
        2 => const OrgMeetingsScreen(),
        _ => const OrgTasksScreen(),
      };

  Widget _buildFloatingBottomNav() {
    const items = [
      (icon: Icons.home_outlined, activeIcon: Icons.home_rounded, label: 'Home'),
      (
        icon: Icons.account_tree_outlined,
        activeIcon: Icons.account_tree_rounded,
        label: 'Party',
      ),
      (
        icon: Icons.event_note_outlined,
        activeIcon: Icons.event_note_rounded,
        label: 'Meetings',
      ),
      (
        icon: Icons.assignment_turned_in_outlined,
        activeIcon: Icons.assignment_turned_in_rounded,
        label: 'Tasks',
      ),
    ];

    return Container(
      height: 58,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.96),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: Colors.white, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF5A0000).withOpacity(0.13),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: List.generate(items.length, (index) {
          final isSelected = _selectedNavIndex == index;
          final item = items[index];
          return Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _selectedNavIndex = index),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 240),
                    curve: Curves.easeOutCubic,
                    width: isSelected ? 54 : 70,
                    height: 45,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(22.5),
                      // Selected: glowing red pill, as in the reference
                      gradient: isSelected
                          ? const RadialGradient(
                              center: Alignment(-0.25, -0.45),
                              radius: 1.05,
                              colors: [
                                Color(0xFFFF2B2B),
                                Color(0xFFD10C0C),
                                Color(0xFFA30505),
                              ],
                            )
                          : null,
                      boxShadow: isSelected
                          ? [
                              BoxShadow(
                                color: const Color(0xFFE01010).withOpacity(0.45),
                                blurRadius: 12,
                                spreadRadius: 0.5,
                                offset: const Offset(0, 4),
                              ),
                            ]
                          : null,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          isSelected ? item.activeIcon : item.icon,
                          color: isSelected ? Colors.white : const Color(0xFF565C66),
                          size: 21,
                        ),
                        const SizedBox(height: 1),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            item.label,
                            maxLines: 1,
                            style: TextStyle(
                              color: isSelected ? Colors.white : const Color(0xFF2B2D30),
                              fontSize: 9.5,
                              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 2),
                  // Short red underline under the selected tab
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 240),
                    width: isSelected ? 24 : 0,
                    height: 2,
                    decoration: BoxDecoration(
                      color: const Color(0xFFD60D0D),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ],
              ),
            ),
          );
        }),
      ),
    );
  }
}

/// Frosted Quick-Action Card (Updates, Events, Public Services, Membership)
class _QuickActionCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;

  const _QuickActionCard({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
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

/// Layered red ribbon + blush bottom curve separating Hero and Content
class _HeroWavePainter extends CustomPainter {
  final Color bottomFillColor;

  const _HeroWavePainter({required this.bottomFillColor});

  @override
  void paint(Canvas canvas, Size size) {
    // 1. Bright crimson accent ribbon wave behind the main curve
    final ribbonPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: [
          Color(0xFFB30808),
          Color(0xFFDC1414),
          Color(0xFF990404),
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));

    final ribbonPath = Path()
      ..moveTo(0, size.height * 0.40)
      ..cubicTo(
        size.width * 0.30,
        size.height * 0.28,
        size.width * 0.62,
        size.height * 0.62,
        size.width,
        size.height * 0.04,
      )
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();

    canvas.drawPath(ribbonPath, ribbonPaint);

    // 2. Main foreground blush-white sweep cutting up on the right
    final bgPaint = Paint()..color = bottomFillColor;

    final bgPath = Path()
      ..moveTo(0, size.height * 0.88)
      ..cubicTo(
        size.width * 0.34,
        size.height * 0.56,
        size.width * 0.70,
        size.height * 0.42,
        size.width,
        size.height * 0.16,
      )
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();

    canvas.drawPath(bgPath, bgPaint);
  }

  @override
  bool shouldRepaint(covariant _HeroWavePainter oldDelegate) =>
      oldDelegate.bottomFillColor != bottomFillColor;
}

class _NewsItem {
  final String tag;
  final String title;
  final String meta;
  final String imageAsset;

  const _NewsItem({
    required this.tag,
    required this.title,
    required this.meta,
    required this.imageAsset,
  });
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
