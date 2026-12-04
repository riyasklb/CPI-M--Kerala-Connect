import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import 'organisation/org_ui.dart';
import 'organisation/screens/meetings_screen.dart';
import 'organisation/screens/organisation_hub_screen.dart';
import 'organisation/screens/profile_screen.dart';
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
        textTheme: GoogleFonts.plusJakartaSansTextTheme(),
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
      imageAsset: 'assets/images/608722-pinarayi-vijayan.jpg',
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
            bottom: 58,
            child: Opacity(
              opacity: 0.14,
              child: SizedBox(
                height: 64,
                child: Image.asset(
                  'assets/images/kerala_skyline.png',
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                ),
              ),
            ),
          ),

          // Scrollable body: Home here; the other tabs come from lib/organisation.
          if (_selectedNavIndex != 0)
            Positioned.fill(child: StatusBarScrim(child: _organisationTab(_selectedNavIndex)))
          else
          SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 115),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildHeroWithQuickActions(context),
                const SizedBox(height: 18),
                _buildSectionHeader(
                  title: 'Latest News',
                  actionLabel: 'View All',
                  onTap: () {},
                ),
                const SizedBox(height: 10),
                _buildLatestNewsCarousel(),
                const SizedBox(height: 18),
                _buildSectionHeader(
                  title: 'Upcoming Events',
                  actionLabel: 'View Calendar',
                  onTap: () {},
                ),
                const SizedBox(height: 10),
                _buildUpcomingEventCard(),
                const SizedBox(height: 18),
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
            left: 14,
            right: 14,
            bottom: MediaQuery.of(context).padding.bottom + 10,
            child: _buildFloatingBottomNav(),
          ),
        ],
      ),
    );
  }

  /// Hero banner + layered red wave + overlapping 4 quick-action cards
  Widget _buildHeroWithQuickActions(BuildContext context) {
    final topPadding = MediaQuery.of(context).padding.top;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        // Hero background container
        SizedBox(
          height: 365 + topPadding,
          width: double.infinity,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Rally & Red Flag background image
              Image.asset(
                'assets/images/Gemini_Generated_Image_vnrhwevnrhwevnrh.png',
                fit: BoxFit.cover,
                alignment: Alignment.centerRight,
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

              // Deep crimson vignette overlay for legibility on the left & top
              Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    stops: const [0.0, 0.45, 0.78, 1.0],
                    colors: [
                      const Color(0xFF6B0000).withOpacity(0.95),
                      const Color(0xFF7D0303).withOpacity(0.80),
                      const Color(0xFF8C0808).withOpacity(0.25),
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
                      const Color(0xFF520000).withOpacity(0.75),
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
                height: 115,
                child: CustomPaint(
                  painter: _HeroWavePainter(bottomFillColor: _bgBlush),
                ),
              ),

              // Header & Hero Copy
              Padding(
                padding: EdgeInsets.fromLTRB(16, topPadding + 10, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildTopBar(),
                    const SizedBox(height: 24),
                    const Text(
                      'Together\nfor a Democratic,\nSocialist Kerala',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        height: 1.14,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      width: 66,
                      height: 2.5,
                      decoration: BoxDecoration(
                        color: const Color(0xFFE61919),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'People • Progress • Equality',
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.92),
                        fontSize: 12.5,
                        fontStyle: FontStyle.italic,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                    const SizedBox(height: 14),
                    _buildKnowMoreButton(),
                  ],
                ),
              ),
            ],
          ),
        ),

        // Overlapping 4 Quick Action Cards
        Padding(
          padding: EdgeInsets.only(top: 300 + topPadding, left: 12, right: 12),
          child: Row(
            children: const [
              Expanded(
                child: _QuickActionCard(
                  icon: Icons.newspaper_rounded,
                  title: 'Updates',
                  subtitle: 'News & Media',
                ),
              ),
              SizedBox(width: 8),
              Expanded(
                child: _QuickActionCard(
                  icon: Icons.calendar_month_rounded,
                  title: 'Events',
                  subtitle: 'Programmes',
                ),
              ),
              SizedBox(width: 8),
              Expanded(
                child: _QuickActionCard(
                  icon: Icons.handshake_rounded,
                  title: 'Public\nServices',
                  subtitle: 'Report an Issue',
                ),
              ),
              SizedBox(width: 8),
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
          width: 40,
          height: 40,
          child: Image.asset(
            'assets/images/cpim_emblem.png',
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => const Icon(
              Icons.star_rounded,
              color: Colors.white,
              size: 36,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Container(
          width: 1,
          height: 36,
          color: Colors.white.withOpacity(0.45),
        ),
        const SizedBox(width: 10),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'CPI(M)',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  height: 1.05,
                ),
              ),
              SizedBox(height: 2),
              Text(
                'COMMUNIST PARTY OF INDIA\n(MARXIST)',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 8.5,
                  fontWeight: FontWeight.w500,
                  height: 1.15,
                  letterSpacing: 0.2,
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
                size: 26,
              ),
            ),
            Positioned(
              right: 2,
              top: 1,
              child: Container(
                width: 8,
                height: 8,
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
                    const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.28),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: Colors.white.withOpacity(0.45),
                    width: 0.9,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _selectedLanguage,
                      style: GoogleFonts.notoSansMalayalam(
                        color: Colors.white,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(width: 3),
                    const Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: Colors.white,
                      size: 16,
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
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
        decoration: BoxDecoration(
          color: Colors.black.withOpacity(0.26),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: Colors.white.withOpacity(0.65),
            width: 1,
          ),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Know More',
              style: TextStyle(
                color: Colors.white,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            SizedBox(width: 8),
            Icon(Icons.arrow_forward_rounded, color: Colors.white, size: 16),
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
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Container(
            width: 3.5,
            height: 18,
            decoration: BoxDecoration(
              color: _brandRed,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            title,
            style: const TextStyle(
              color: _darkText,
              fontSize: 17.5,
              fontWeight: FontWeight.w800,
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
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 4),
                const Icon(
                  Icons.arrow_forward_rounded,
                  color: _brandRed,
                  size: 16,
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
          height: 132,
          child: PageView.builder(
            controller: _newsController,
            itemCount: _newsItems.length,
            onPageChanged: (index) => setState(() => _currentNewsPage = index),
            itemBuilder: (context, index) {
              final item = _newsItems[index];
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFFFAF3F3),
                    borderRadius: BorderRadius.circular(18),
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
                          topLeft: Radius.circular(16),
                          bottomLeft: Radius.circular(16),
                        ),
                        child: SizedBox(
                          width: 126,
                          height: double.infinity,
                          child: Image.asset(
                            item.imageAsset,
                            fit: BoxFit.cover,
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
                          padding: const EdgeInsets.fromLTRB(12, 11, 10, 10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFA80808),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  item.tag,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Expanded(
                                child: Text(
                                  item.title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: _darkText,
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w800,
                                    height: 1.2,
                                  ),
                                ),
                              ),
                              Row(
                                children: [
                                  const Icon(
                                    Icons.access_time_rounded,
                                    size: 13,
                                    color: Color(0xFF6E6565),
                                  ),
                                  const SizedBox(width: 4),
                                  Expanded(
                                    child: Text(
                                      item.meta,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Color(0xFF6E6565),
                                        fontSize: 11,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                  Container(
                                    width: 24,
                                    height: 24,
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
                                      size: 14,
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
        const SizedBox(height: 10),
        // Pagination Dots
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(_newsItems.length, (i) {
            final isActive = i == _currentNewsPage;
            return AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              margin: const EdgeInsets.symmetric(horizontal: 3),
              width: isActive ? 16 : 6,
              height: 5.5,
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
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        height: 92,
        decoration: BoxDecoration(
          color: const Color(0xFFF9F1F1),
          borderRadius: BorderRadius.circular(18),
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
          borderRadius: BorderRadius.circular(16.5),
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
                    width: 72,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          'AUG',
                          style: TextStyle(
                            color: _brandRed,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.4,
                          ),
                        ),
                        Text(
                          '02',
                          style: TextStyle(
                            color: _deepRed,
                            fontSize: 27,
                            fontWeight: FontWeight.w900,
                            height: 1.05,
                          ),
                        ),
                        Text(
                          'Sat',
                          style: TextStyle(
                            color: Color(0xFF3E3535),
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Vertical divider
                  Container(
                    width: 1,
                    height: 62,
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
                          Text(
                            'State Committee Meeting',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: _darkText,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          SizedBox(height: 5),
                          Row(
                            children: [
                              Icon(
                                Icons.location_on_outlined,
                                size: 14,
                                color: Color(0xFF4A4040),
                              ),
                              SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  'Thiruvananthapuram',
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: Color(0xFF3A3232),
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w500,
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
                                size: 13.5,
                                color: Color(0xFF4A4040),
                              ),
                              SizedBox(width: 4),
                              Text(
                                '9:30 AM',
                                style: TextStyle(
                                  color: Color(0xFF3A3232),
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w500,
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
                          horizontal: 13,
                          vertical: 9,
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
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            SizedBox(width: 4),
                            Icon(
                              Icons.arrow_forward_rounded,
                              color: Colors.white,
                              size: 14,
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
      height: 86,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        scrollDirection: Axis.horizontal,
        itemCount: _galleryAssets.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          return Container(
            width: 114,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.1),
                  blurRadius: 8,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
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

  /// Organisation, Meetings, Tasks and Profile tabs.
  Widget _organisationTab(int index) => switch (index) {
        1 => const OrganisationHubScreen(),
        2 => const OrgMeetingsScreen(),
        3 => const OrgTasksScreen(),
        _ => const OrgProfileScreen(),
      };

  Widget _buildFloatingBottomNav() {
    const items = [
      (icon: Icons.home_rounded, label: 'Home'),
      (icon: Icons.account_tree_rounded, label: 'Organisation'),
      (icon: Icons.event_note_rounded, label: 'Meetings'),
      (icon: Icons.task_alt_rounded, label: 'Tasks'),
      (icon: Icons.person_rounded, label: 'Profile'),
    ];

    return Container(
      height: 68,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.93),
        borderRadius: BorderRadius.circular(36),
        border: Border.all(color: Colors.white, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF5A0000).withOpacity(0.14),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: List.generate(items.length, (index) {
          final isSelected = _selectedNavIndex == index;
          final item = items[index];

          return Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _selectedNavIndex = index),
              child: isSelected
                  ? Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 56,
                          height: 52,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: const RadialGradient(
                              center: Alignment(-0.2, -0.3),
                              radius: 0.9,
                              colors: [
                                Color(0xFFFF2424),
                                Color(0xFFCC0909),
                                Color(0xFFA00404),
                              ],
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFFD60D0D).withOpacity(0.42),
                                blurRadius: 10,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(item.icon, color: Colors.white, size: 22),
                              const SizedBox(height: 1),
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 3),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    item.label,
                                    maxLines: 1,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    )
                  : Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          item.icon,
                          color: const Color(0xFF565C66),
                          size: 22,
                        ),
                        const SizedBox(height: 3),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            item.label,
                            maxLines: 1,
                            style: const TextStyle(
                              color: Color(0xFF2B2D30),
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                            ),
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
      height: 112,
      padding: const EdgeInsets.fromLTRB(7, 12, 7, 8),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFFFEFAFA),
            Color(0xFFF3E2E2),
          ],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white, width: 1.6),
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
          Icon(icon, color: const Color(0xFFC20A0A), size: 27),
          const SizedBox(height: 6),
          Expanded(
            child: Center(
              child: Text(
                title,
                textAlign: TextAlign.center,
                maxLines: 2,
                style: const TextStyle(
                  color: Color(0xFF141414),
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  height: 1.12,
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF4A3F3F),
                    fontSize: 8.8,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(width: 3),
              Container(
                width: 15,
                height: 15,
                decoration: const BoxDecoration(
                  color: Color(0xFFE3CECE),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.arrow_forward_rounded,
                  size: 10,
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