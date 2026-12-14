import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;
import 'package:flutter/services.dart';

import '../home/party_style.dart';
import '../home/videos/videos_screen.dart' show openVideosScreen;
import '../l10n/l10n.dart';
import '../organisation/data/org_session.dart';
import '../organisation/widgets/skeleton.dart';
import 'study_admins_screen.dart';
import 'study_assistant_screen.dart';
import 'study_form_screen.dart';
import 'study_item_screen.dart';
import 'study_models.dart';
import 'study_news_screen.dart';
import 'study_reader_screen.dart';
import 'study_review_screen.dart';
import 'study_search_screen.dart';
import 'study_section_screen.dart';
import 'study_store.dart';
import 'study_widgets.dart';

void openStudyCentre(BuildContext context) => openAsPage(context, const StudyHomeScreen());

/// Side margin of the Study tab.
const double _g = 18;

/// The Study tab, as in the "Study" reference design: the study centre
/// illustration behind the title, one search, the four parts of the
/// library as tiles, the AI assistant, featured reading, quick links, and
/// below them the shelves of what you are reading.
class StudyHomeScreen extends StatefulWidget {
  const StudyHomeScreen({super.key});

  @override
  State<StudyHomeScreen> createState() => _StudyHomeScreenState();
}

class _StudyHomeScreenState extends State<StudyHomeScreen> {
  final _store = StudyStore.instance;

  @override
  void initState() {
    super.initState();
    _store.load();
  }

  void _open(StudyItem i) => openStudyItem(context, i.id);

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Pal.ivory, Pal.ivoryDeep],
          ),
        ),
        child: Stack(
          children: [
            ListenableBuilder(
              listenable: Listenable.merge([_store, AppLanguage.instance]),
              builder: (context, _) {
                final today = _store.todaysReading;
                final going = _store.continueReading;
                final saved = [
                  for (final mk in _store.marks)
                    if (mk.isSave && _store.byId(mk.itemId) != null) _store.byId(mk.itemId)!,
                ];
                final reading = _store.library.where((i) => i.section != StudySection.news).toList();
                final recent = reading.where((i) => i.id != today?.id).take(8).toList();
                final featured = [if (today != null) today, ...recent.take(today == null ? 4 : 3)];
                final r = _store.rights;
                final staff = r.canAdd || r.reviewCount > 0 || r.isAdmin || OrgSession.instance.isSecretary;
                return RefreshIndicator(
                  color: Pal.red,
                  edgeOffset: MediaQuery.paddingOf(context).top,
                  onRefresh: _store.load,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.only(bottom: 120),
                    children: [
                      _StudyHero(onSearch: () => openStudySearch(context)),
                      const SizedBox(height: 18),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: _g),
                        child: _Categories(store: _store),
                      ),
                      const SizedBox(height: 12),
                      const Padding(padding: EdgeInsets.symmetric(horizontal: _g), child: _AiBanner()),
                      if (!_store.loaded && _store.loading)
                        const Padding(
                          padding: EdgeInsets.fromLTRB(_g, 28, _g, 0),
                          child: Column(children: [SkeletonBlock(height: 170), SizedBox(height: 18), SkeletonBlock(height: 90)]),
                        )
                      else ...[
                        if (featured.isNotEmpty) ...[
                          Padding(
                            padding: const EdgeInsets.fromLTRB(_g, 24, _g, 12),
                            child: StarTitle('Featured Resources',
                                action: tr('View all'),
                                onAction: () => openStudyList(context, title: 'Recently added', items: reading)),
                          ),
                          _Featured(items: featured, todayId: today?.id),
                        ],
                        const Padding(padding: EdgeInsets.fromLTRB(_g, 22, _g, 12), child: StarTitle('Quick Links')),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: _g - 6),
                          child: _QuickLinks(store: _store, saved: saved),
                        ),
                        if (going.isNotEmpty) ...[
                          const Padding(padding: EdgeInsets.fromLTRB(_g, 24, _g, 12), child: StarTitle('Continue reading')),
                          StudyShelf(
                            gutter: _g,
                            coverWidth: 82,
                            items: [for (final (i, _) in going.take(10)) i],
                            onTap: (i) => i.kind == StudyKind.pdf ? openStudyReader(context, i) : _open(i),
                            progress: (i) {
                              final p = going.firstWhere((e) => e.$1.id == i.id).$2;
                              return p.pages == null ? 0.04 : p.fraction;
                            },
                            caption: (i) {
                              final p = going.firstWhere((e) => e.$1.id == i.id).$2;
                              return p.pages == null ? tr('Page ${p.page}') : tr('Page ${p.page} / ${p.pages}');
                            },
                          ),
                        ],
                        if (recent.length > 3) ...[
                          Padding(
                            padding: const EdgeInsets.fromLTRB(_g, 24, _g, 12),
                            child: StarTitle('Recently added',
                                action: tr('See all'),
                                onAction: () => openStudyList(context, title: 'Recently added', items: reading)),
                          ),
                          StudyShelf(
                            gutter: _g,
                            coverWidth: 82,
                            items: recent,
                            onTap: _open,
                            caption: (i) {
                              final sub = i.section.subtypeLabel(i.subtype);
                              return sub.isEmpty ? tr(i.section.short) : tr(sub);
                            },
                          ),
                        ],
                        if (saved.isNotEmpty) ...[
                          Padding(
                            padding: const EdgeInsets.fromLTRB(_g, 24, _g, 12),
                            child: StarTitle('Saved',
                                action: saved.length > 6 ? tr('See all') : null,
                                onAction: () => openStudyList(context, title: 'Saved', items: saved)),
                          ),
                          StudyShelf(gutter: _g, coverWidth: 82, items: saved.take(12).toList(), onTap: _open, caption: (i) => i.author),
                        ],
                        if (staff)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(_g, 26, _g, 0),
                            child: _Work(store: _store),
                          ),
                        if (_store.loaded && _store.library.isEmpty)
                          StudyEmpty(
                            icon: Icons.local_library_outlined,
                            title: 'The library is being set up',
                            message: r.canAdd
                                ? 'Add the first books, class notes or history. Another secretary or a study admin approves each item before members see it.'
                                : 'Books, class notes and party history will appear here once they are added and approved.',
                          ),
                      ],
                    ],
                  ),
                );
              },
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
      ),
    );
  }
}

// ------------------------------------------------------------------ shared

/// The small round arrow of the Home screen: pink disc, red chevron.
class _Chevron extends StatelessWidget {
  const _Chevron({this.icon = Icons.chevron_right_rounded, this.size = 30});

  final IconData icon;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(shape: BoxShape.circle, color: Pal.redSoft.withValues(alpha: 0.7)),
      child: Icon(icon, color: Pal.red, size: size * 0.6),
    );
  }
}

/// A red icon on a soft pink rounded square, as on Home.
class _IconBox extends StatelessWidget {
  const _IconBox({this.icon, this.child, this.size = 44});

  final IconData? icon;
  final Widget? child;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: Pal.redSoft, borderRadius: BorderRadius.circular(size * 0.3)),
      child: child ?? Icon(icon, color: Pal.red, size: size * 0.54),
    );
  }
}

// ------------------------------------------------------------------ hero

/// The emblem and "CPI(M) KERALA", "Study" in serif with a short red rule
/// and a line in italics, over the study centre illustration; the search
/// field across the bottom.
class _StudyHero extends StatelessWidget {
  const _StudyHero({required this.onSearch});

  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final width = MediaQuery.sizeOf(context).width;
    final canPop = Navigator.of(context).canPop();
    return SizedBox(
      height: top + 206,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // The flag over the study centre; its left and lower edges are
          // already faded into the page colour.
          Positioned(
            right: -width * 0.04,
            top: top + 4,
            width: width * 0.60,
            child: IgnorePointer(
              child: Opacity(
                opacity: 0.92,
                child: Image.asset('assets/images/study/study_hero.webp', fit: BoxFit.contain, cacheWidth: 800),
              ),
            ),
          ),
          Positioned(
            left: canPop ? 10 : _g + 2,
            top: top + 12,
            right: width * 0.40,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (canPop) ...[
                      HairlineButton(icon: Icons.arrow_back_rounded, size: 34, onTap: () => Navigator.of(context).maybePop()),
                      const SizedBox(width: 10),
                    ],
                    const PartyEmblem(size: 28),
                    const SizedBox(width: 10),
                    Container(width: 1.2, height: 24, color: Pal.red.withValues(alpha: 0.8)),
                    const SizedBox(width: 10),
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text('CPI(M) KERALA', maxLines: 1, style: Pal.eyebrow(color: Pal.inkSoft, size: 10)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text('Study', maxLines: 1, style: Pal.serif(size: 32, height: 1.05)),
                ),
                const SizedBox(height: 10),
                Container(width: 30, height: 2, color: Pal.red),
                const SizedBox(height: 10),
                Text('Learn · Understand · Organise',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Pal.serif(size: 12.5, color: Pal.inkSoft, weight: FontWeight.w400)
                        .copyWith(fontStyle: FontStyle.italic, letterSpacing: 0)),
              ],
            ),
          ),
          Positioned(left: _g, right: _g, bottom: 0, child: _SearchBar(onTap: onSearch)),
        ],
      ),
    );
  }
}

/// A white pill: the magnifier, the hint, and the filters button.
class _SearchBar extends StatelessWidget {
  const _SearchBar({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(borderRadius: BorderRadius.all(Radius.circular(26))).copyWith(boxShadow: Pal.soft),
      child: Material(
        color: Pal.paper,
        shape: const StadiumBorder(side: BorderSide(color: Colors.white, width: 1.2)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: 50,
            child: Row(
              children: [
                const SizedBox(width: 18),
                const Icon(Icons.search_rounded, color: Pal.inkSoft, size: 21),
                const SizedBox(width: 12),
                Expanded(
                  child: Text('Search books, articles, resources…',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Pal.muted, fontSize: 14)),
                ),
                Container(width: 1, height: 24, color: Pal.line),
                SizedBox(
                  width: 50,
                  child: Tooltip(
                    message: tr('Filters'),
                    child: const Icon(Icons.tune_rounded, color: Pal.inkSoft, size: 20),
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

// ------------------------------------------------------------------ tiles

/// Books, News, Media and Learning Docs, two by two.
class _Categories extends StatelessWidget {
  const _Categories({required this.store});

  final StudyStore store;

  @override
  Widget build(BuildContext context) {
    int n(StudySection s) => store.inSection(s).length;
    return TileGrid(
      gap: 12,
      children: [
        _CategoryTile(
          icon: Icons.menu_book_rounded,
          sketch: 'assets/images/study/study_tile_books.webp',
          title: 'Books',
          subtitle: 'Read and learn',
          count: n(StudySection.books),
          onTap: () => openStudySection(context, StudySection.books),
        ),
        _CategoryTile(
          icon: Icons.newspaper_rounded,
          sketch: 'assets/images/study/study_tile_news.webp',
          title: 'News',
          subtitle: 'Stay updated',
          count: n(StudySection.news),
          onTap: () => openStudyNews(context),
        ),
        _CategoryTile(
          icon: Icons.play_arrow_rounded,
          iconSize: 36,
          sketch: 'assets/images/study/study_tile_media.webp',
          title: 'Media',
          subtitle: 'Videos & podcasts',
          onTap: () => _openVideos(context, store),
        ),
        _CategoryTile(
          icon: Icons.description_rounded,
          sketch: 'assets/images/study/study_tile_learning.webp',
          title: 'Learning Docs',
          subtitle: 'Articles & documents',
          count: n(StudySection.learning),
          onTap: () => openStudySection(context, StudySection.learning),
        ),
      ],
    );
  }
}

/// Videos in the library when there are any, otherwise the party channels.
void _openVideos(BuildContext context, StudyStore store) {
  final videos = store.library.where((i) => i.kind == StudyKind.video || i.subtype == 'youtube').toList();
  if (videos.isEmpty) {
    openVideosScreen(context);
  } else {
    openStudyList(context, title: 'Educational Videos', items: videos);
  }
}

/// A white tile as in the Study design: a red icon, a round arrow, the
/// name in serif and one line under it, with a soft drawing of what is
/// inside tucked into the lower right corner.
class _CategoryTile extends StatelessWidget {
  const _CategoryTile({
    required this.icon,
    required this.sketch,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.iconSize = 30,
    this.count = 0,
  });

  final IconData icon;
  final String sketch;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final double iconSize;

  /// Not shown on the tile; kept so the caller can pass it.
  final int count;

  @override
  Widget build(BuildContext context) {
    return PaperCard(
      onTap: onTap,
      padding: EdgeInsets.zero,
      radius: 20,
      child: Stack(
        children: [
          Positioned(
            right: -10,
            bottom: -12,
            width: 92,
            height: 74,
            child: IgnorePointer(
              child: Opacity(
                opacity: 0.62,
                child: Image.asset(sketch, fit: BoxFit.contain, alignment: Alignment.bottomRight, cacheWidth: 280),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 12, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      height: 34,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        widthFactor: 1,
                        child: Icon(icon, color: Pal.red, size: iconSize),
                      ),
                    ),
                    const Spacer(),
                    const _Chevron(),
                  ],
                ),
                const SizedBox(height: 14),
                Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: Pal.serif(size: 18)),
                const SizedBox(height: 2),
                Text(subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Pal.inkSoft, fontSize: 12.5, height: 1.3)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ assistant

/// The study assistant as one slim card, softly tinted, with a Start pill.
class _AiBanner extends StatelessWidget {
  const _AiBanner();

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(20);
    return DecoratedBox(
      decoration: BoxDecoration(borderRadius: r, boxShadow: Pal.soft),
      child: Material(
        borderRadius: r,
        clipBehavior: Clip.antiAlias,
        color: Colors.transparent,
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: r,
            gradient: const LinearGradient(colors: [Pal.paper, Color(0xFFFBE7E3)]),
            border: Border.all(color: Colors.white, width: 1.2),
          ),
          child: InkWell(
            onTap: () => openStudyAssistant(context),
            child: Stack(
              children: [
                const Positioned.fill(child: CustomPaint(painter: _NodesPainter())),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
                  child: Row(
                    children: [
                      const _IconBox(
                        size: 44,
                        child: SizedBox(width: 28, height: 28, child: CustomPaint(painter: _ChipPins(), child: _AiMark())),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text('AI Assisted Learning', maxLines: 1, style: Pal.serif(size: 17)),
                            ),
                            const SizedBox(height: 1),
                            Text('Ask, learn and explore with AI',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Pal.muted, fontSize: 12.5)),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Material(
                        color: Pal.redDeep,
                        shape: const StadiumBorder(),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () => openStudyAssistant(context),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(14, 8, 10, 8),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text('Start',
                                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13)),
                                const SizedBox(width: 4),
                                const Icon(Icons.arrow_forward_rounded, color: Colors.white, size: 16),
                              ],
                            ),
                          ),
                        ),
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

/// "AI" on a small red chip.
class _AiMark extends StatelessWidget {
  const _AiMark();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 20,
        height: 20,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: Pal.red, borderRadius: BorderRadius.circular(4.5)),
        child: m.Text('AI', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 10, height: 1)),
      ),
    );
  }
}

class _ChipPins extends CustomPainter {
  const _ChipPins();

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = Pal.red
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    final w = size.width;
    final h = size.height;
    for (final f in [0.36, 0.64]) {
      canvas.drawLine(Offset(w * f, 0), Offset(w * f, 3), p);
      canvas.drawLine(Offset(w * f, h - 3), Offset(w * f, h), p);
      canvas.drawLine(Offset(0, h * f), Offset(3, h * f), p);
      canvas.drawLine(Offset(w - 3, h * f), Offset(w, h * f), p);
    }
  }

  @override
  bool shouldRepaint(_ChipPins oldDelegate) => false;
}

/// Faint dots joined by lines across the right of the card.
class _NodesPainter extends CustomPainter {
  const _NodesPainter();

  static const _points = [
    Offset(0.52, 0.28), Offset(0.58, 0.70), Offset(0.64, 0.20), Offset(0.68, 0.50), Offset(0.74, 0.84),
  ];
  static const _links = [(0, 1), (0, 2), (1, 3), (2, 3), (3, 4)];

  @override
  void paint(Canvas canvas, Size size) {
    Offset at(int k) => Offset(_points[k].dx * size.width, _points[k].dy * size.height);
    final line = Paint()
      ..color = Pal.red.withValues(alpha: 0.07)
      ..strokeWidth = 1;
    final dot = Paint()..color = Pal.red.withValues(alpha: 0.10);
    for (final (a, b) in _links) {
      canvas.drawLine(at(a), at(b), line);
    }
    for (var k = 0; k < _points.length; k++) {
      canvas.drawCircle(at(k), k.isEven ? 2.6 : 1.8, dot);
    }
  }

  @override
  bool shouldRepaint(_NodesPainter oldDelegate) => false;
}

// ------------------------------------------------------------------ featured

/// Today's reading and the newest material, one card at a time.
class _Featured extends StatefulWidget {
  const _Featured({required this.items, this.todayId});

  final List<StudyItem> items;
  final String? todayId;

  @override
  State<_Featured> createState() => _FeaturedState();
}

class _FeaturedState extends State<_Featured> {
  final _pages = PageController();
  int _page = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    return Column(
      children: [
        SizedBox(
          height: 124,
          child: PageView.builder(
            controller: _pages,
            itemCount: items.length,
            onPageChanged: (k) => setState(() => _page = k),
            itemBuilder: (context, k) => Padding(
              padding: const EdgeInsets.fromLTRB(_g, 2, _g, 14),
              child: _FeaturedCard(item: items[k], today: items[k].id == widget.todayId),
            ),
          ),
        ),
        if (items.length > 1)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var k = 0; k < items.length; k++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  margin: const EdgeInsets.symmetric(horizontal: 2.5),
                  width: k == _page ? 14 : 5,
                  height: 5,
                  decoration: BoxDecoration(
                    color: k == _page ? Pal.red : Pal.red.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

/// Like the news cards on Home: the picture on the left, then a small tag,
/// the title and one line.
class _FeaturedCard extends StatelessWidget {
  const _FeaturedCard({required this.item, required this.today});

  final StudyItem item;
  final bool today;

  @override
  Widget build(BuildContext context) {
    final sub = item.section.subtypeLabel(item.subtype);
    final tag = today ? "Today's reading" : (sub.isNotEmpty ? sub : item.section.short);
    final line = item.description.isNotEmpty ? item.description : item.author;
    return PaperCard(
      onTap: () => openStudyItem(context, item.id),
      padding: EdgeInsets.zero,
      radius: 20,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 108,
            child: Image.asset(
              'assets/images/study/study_featured.webp',
              fit: BoxFit.cover,
              alignment: const Alignment(0.45, -0.2),
              cacheWidth: 400,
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
                        Text(tag,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Pal.red, fontSize: 11.5, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 3),
                        m.Text(item.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Pal.serif(size: 15, height: 1.22)),
                        if (line.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          m.Text(line,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Pal.inkSoft, fontSize: 12.5)),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  const _Chevron(),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ quick links

/// Round shortcuts: class notes, party documents, history, videos, saved.
class _QuickLinks extends StatelessWidget {
  const _QuickLinks({required this.store, required this.saved});

  final StudyStore store;
  final List<StudyItem> saved;

  String? _has(StudySection s, String subtype) =>
      store.inSection(s).any((i) => i.subtype == subtype) ? subtype : null;

  @override
  Widget build(BuildContext context) {
    final links = <(Widget, String, VoidCallback)>[
      (
        const Icon(Icons.menu_book_outlined, color: Pal.red, size: 21),
        'Class Notes',
        () => openStudySection(context, StudySection.learning, subtype: _has(StudySection.learning, 'class_notes')),
      ),
      (
        const PartyEmblem(size: 22),
        'Party Documents',
        () => openStudySection(context, StudySection.books,
            subtype: _has(StudySection.books, 'official_document') ?? _has(StudySection.books, 'party_publication')),
      ),
      (
        const Icon(Icons.history_edu_outlined, color: Pal.red, size: 22),
        'History',
        () => openStudySection(context, StudySection.history),
      ),
      (
        const Icon(Icons.play_circle_outline_rounded, color: Pal.red, size: 22),
        'Educational Videos',
        () => _openVideos(context, store),
      ),
      (
        const Icon(Icons.bookmark_outline_rounded, color: Pal.red, size: 22),
        'Saved',
        () => openStudyList(context, title: 'Saved', items: saved),
      ),
    ];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (icon, label, onTap) in links)
          Expanded(
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(14),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Pal.paper,
                        border: Border.all(color: Colors.white, width: 1.2),
                        boxShadow: Pal.soft,
                      ),
                      child: icon,
                    ),
                    const SizedBox(height: 7),
                    Text(label,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Pal.inkSoft, fontSize: 11.5, height: 1.25)),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

// ------------------------------------------------------------------ staff

/// For secretaries and study admins: add material, what waits for review,
/// what they added, requests, and who the study admins are.
class _Work extends StatelessWidget {
  const _Work({required this.store});

  final StudyStore store;

  @override
  Widget build(BuildContext context) {
    final r = store.rights;
    final waiting = store.waiting.length;
    final mineOpen = store.mine.where((i) => i.status != StudyStatus.approved).length;
    Widget line(IconData icon, String title, String sub, VoidCallback onTap, {int badge = 0, bool alert = false}) {
      return InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
          child: Row(
            children: [
              _IconBox(icon: icon, size: 38),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(color: Pal.ink, fontWeight: FontWeight.w600, fontSize: 14)),
                    const SizedBox(height: 1),
                    Text(sub, style: TextStyle(color: alert ? Pal.red : Pal.muted, fontSize: 12.5)),
                  ],
                ),
              ),
              if (badge > 0)
                Container(
                  constraints: const BoxConstraints(minWidth: 22),
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(color: Pal.red, borderRadius: BorderRadius.circular(99)),
                  child: m.Text('$badge',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 11.5)),
                )
              else
                const _Chevron(size: 28),
            ],
          ),
        ),
      );
    }

    final lines = <Widget>[
      if (r.canAdd)
        line(Icons.add_rounded, 'Add to the library', 'Books, class notes, reports, history', () => openStudyForm(context)),
      if (waiting > 0 || r.reviewCount > 0)
        line(Icons.fact_check_outlined, 'Waiting for your review', '$waiting waiting', () => openStudyReview(context),
            badge: waiting, alert: waiting > 0),
      if (r.canAdd || store.mine.isNotEmpty)
        line(Icons.inventory_2_outlined, 'What I added',
            mineOpen == 0 ? 'Approved and returned items' : '$mineOpen not approved yet',
            () => openStudyReview(context, mine: true)),
      if (r.isAdmin || OrgSession.instance.isSecretary)
        line(Icons.mark_email_unread_outlined, 'Material requests', 'Topics members asked the library for',
            () => openStudyRequests(context)),
      if (r.isAdmin || r.canAdd || OrgSession.instance.isSecretary)
        line(Icons.admin_panel_settings_outlined, 'Study admins', 'Who adds and approves material', () => openStudyAdmins(context)),
    ];
    if (lines.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const StarTitle('For secretaries and study admins'),
        const SizedBox(height: 12),
        PaperCard(
          padding: EdgeInsets.zero,
          radius: 20,
          child: Column(
            children: [
              for (var k = 0; k < lines.length; k++) ...[
                if (k > 0) const StudyRule(indent: 64),
                lines[k],
              ],
            ],
          ),
        ),
      ],
    );
  }
}
