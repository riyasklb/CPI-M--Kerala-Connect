import 'dart:async';

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../../organisation/org_ui.dart';
import '../../l10n/l10n.dart';

/// One "what we stand for" banner with a short readable summary (the
/// banner text is too small to read at phone width).
class Commitment {
  const Commitment({
    required this.image,
    required this.title,
    required this.icon,
    required this.summary,
  });

  final String image;
  final String title;
  final IconData icon;
  final String summary;
}

const List<Commitment> partyCommitments = [
  Commitment(
    image: 'assets/images/Banner-01.jpg',
    title: 'Our goal',
    icon: Icons.flag_rounded,
    summary: 'People’s Democracy and socialist transformation, through the '
        'unity of all patriotic and democratic forces with the '
        'worker–peasant alliance at its core.',
  ),
  Commitment(
    image: 'assets/images/Banners-02.jpg',
    title: 'Work, food & welfare',
    icon: Icons.health_and_safety_rounded,
    summary: 'Right to work and freedom from hunger; a comprehensive public '
        'distribution system; free, high-quality education and health; a '
        'living wage; workers’ right to bargain and strike; full civil '
        'liberties.',
  ),
  Commitment(
    image: 'assets/images/Banner-03.jpg',
    title: 'Land & economy',
    icon: Icons.agriculture_rounded,
    summary: 'Radical land reform and modern agriculture; public ownership of '
        'key sectors; ending corporate monopolies; foreign investment only in '
        'selected sectors for technology; highly progressive taxation.',
  ),
  Commitment(
    image: 'assets/images/Banner-04.jpg',
    title: 'Equality & dignity',
    icon: Icons.diversity_3_rounded,
    summary: 'Annihilation of caste; equality for women and for all religions, '
        'sexualities, languages and nationalities; dignity for the disabled; '
        'a secular state and an ecological civilisation.',
  ),
  Commitment(
    image: 'assets/images/Banner-5.jpg',
    title: 'Peace & solidarity',
    icon: Icons.public_rounded,
    summary: 'Struggle against US-led imperialism; proletarian '
        'internationalism; South–South cooperation; friendly relations with '
        'neighbours; universal nuclear disarmament.',
  ),
];

const double _bannerAspect = 1920 / 900;

/// Auto-advancing carousel of the party's commitments. Tap a banner to
/// read it full screen.
class CommitmentsCarousel extends StatefulWidget {
  const CommitmentsCarousel({super.key, this.items = partyCommitments});

  final List<Commitment> items;

  @override
  State<CommitmentsCarousel> createState() => _CommitmentsCarouselState();
}

class _CommitmentsCarouselState extends State<CommitmentsCarousel> {
  final PageController _controller = PageController(viewportFraction: 0.9);
  Timer? _timer;
  int _page = 0;

  @override
  void initState() {
    super.initState();
    _startAutoPlay();
  }

  void _startAutoPlay() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted || !_controller.hasClients) return;
      final next = (_page + 1) % widget.items.length;
      _controller.animateToPage(
        next,
        duration: const Duration(milliseconds: 550),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _open(int index) {
    _timer?.cancel();
    Navigator.of(context)
        .push(PageRouteBuilder<void>(
          opaque: false,
          transitionDuration: const Duration(milliseconds: 260),
          pageBuilder: (_, __, ___) =>
              CommitmentViewer(items: widget.items, initialIndex: index),
          transitionsBuilder: (_, a, __, child) =>
              FadeTransition(opacity: a, child: child),
        ))
        .then((_) => _startAutoPlay());
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width * 0.9 - 12;
    final current = widget.items[_page];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: width / _bannerAspect,
          child: NotificationListener<ScrollStartNotification>(
            onNotification: (n) {
              // Pause while the user swipes; resume afterwards.
              if (n.dragDetails != null) _startAutoPlay();
              return false;
            },
            child: PageView.builder(
              controller: _controller,
              itemCount: widget.items.length,
              onPageChanged: (i) => setState(() => _page = i),
              itemBuilder: (context, i) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: GestureDetector(
                  onTap: () => _open(i),
                  child: Hero(
                    tag: 'commitment-${widget.items[i].image}',
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(18),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF7A1010).withValues(alpha: 0.22),
                            blurRadius: 16,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Image.asset(
                            widget.items[i].image,
                            fit: BoxFit.cover,
                            cacheWidth: 1100,
                          ),
                          Positioned(
                            right: 8,
                            bottom: 8,
                            child: Container(
                              padding: const EdgeInsets.all(5),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.35),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.zoom_out_map_rounded,
                                  color: Colors.white, size: 14),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 260),
            child: Row(
              key: ValueKey(_page),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: OrgColors.header,
                  ),
                  child: Icon(current.icon, color: Colors.white, size: 18),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        current.title,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14.5,
                          color: OrgColors.text,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        current.summary,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: OrgColors.muted,
                          fontSize: 12.5,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < widget.items.length; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: i == _page ? 20 : 6,
                height: 6,
                decoration: BoxDecoration(
                  color: i == _page ? OrgColors.brandRed : OrgColors.line,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// Full-screen view: pinch to zoom the banner, with its text written out.
class CommitmentViewer extends StatefulWidget {
  const CommitmentViewer({super.key, required this.items, this.initialIndex = 0});

  final List<Commitment> items;
  final int initialIndex;

  @override
  State<CommitmentViewer> createState() => _CommitmentViewerState();
}

class _CommitmentViewerState extends State<CommitmentViewer> {
  late final PageController _controller =
      PageController(initialPage: widget.initialIndex);
  late int _page = widget.initialIndex;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.items[_page];
    final pad = MediaQuery.paddingOf(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: const Color(0xFA150202),
        body: Column(
          children: [
            SizedBox(height: pad.top + 4),
            Row(
              children: [
                const SizedBox(width: 20),
                Text(
                  'What we stand for · ${_page + 1}/${widget.items.length}',
                  style: const TextStyle(
                    color: Colors.white70,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
                const Spacer(),
                IconButton(
                  tooltip: tr('Close'),
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded, color: Colors.white),
                ),
                const SizedBox(width: 6),
              ],
            ),
            const Spacer(),
            AspectRatio(
              aspectRatio: _bannerAspect,
              child: PageView.builder(
                controller: _controller,
                itemCount: widget.items.length,
                onPageChanged: (i) => setState(() => _page = i),
                itemBuilder: (context, i) => InteractiveViewer(
                  maxScale: 4,
                  child: Hero(
                    tag: 'commitment-${widget.items[i].image}',
                    child: Image.asset(widget.items[i].image, fit: BoxFit.contain),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 22),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                child: Column(
                  key: ValueKey(_page),
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(item.icon, color: const Color(0xFFFFC21A), size: 20),
                        const SizedBox(width: 8),
                        Text(
                          item.title,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      item.summary,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.85),
                        fontSize: 14.5,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const Spacer(),
            Padding(
              padding: EdgeInsets.only(bottom: pad.bottom + 18),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < widget.items.length; i++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 250),
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      width: i == _page ? 20 : 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: i == _page ? Colors.white : Colors.white24,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
