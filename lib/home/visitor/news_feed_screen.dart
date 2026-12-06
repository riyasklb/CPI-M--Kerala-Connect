import 'package:flutter/material.dart' hide Text;

import '../../organisation/org_ui.dart';
import '../../organisation/utils/org_format.dart';
import '../home_pages.dart';
import '../public_content.dart';
import '../public_updates_screen.dart';
import 'visitor_widgets.dart';
import '../../l10n/l10n.dart';

const String cpimUpdatesUrl = 'https://cpim.org/updates/';
const String cpimKeralaUrl = 'https://www.cpimkerala.org';
const String cpimKeralaPress = 'https://www.cpimkerala.org/index.php/press_releases';
const String cpimKeralaSecretary = 'https://www.cpimkerala.org/index.php/secrataries-page-listing';
const String cpimKeralaPhotos = 'https://www.cpimkerala.org/index.php/image-galleries';
const String cpimKeralaVideos = 'https://www.cpimkerala.org/index.php/video-gallery';

/// CPI(M) Kerala on social media (from cpimkerala.org/contact).
const List<({IconData icon, String label, String url, Color color})> keralaSocial = [
  (icon: Icons.facebook_rounded, label: 'Facebook', url: 'https://www.facebook.com/cpimkerala', color: Color(0xFF1877F2)),
  (icon: Icons.camera_alt_rounded, label: 'Instagram', url: 'https://www.instagram.com/cpimkerala', color: Color(0xFFD62976)),
  (icon: Icons.smart_display_rounded, label: 'YouTube', url: 'https://www.youtube.com/cpimkeralam', color: Color(0xFFFF0000)),
  (icon: Icons.alternate_email_rounded, label: 'X', url: 'https://www.twitter.com/cpimkerala', color: Color(0xFF141414)),
  (icon: Icons.telegram, label: 'Telegram', url: 'https://t.me/cpimkerala', color: Color(0xFF229ED9)),
];

/// Party papers and journals (from cpimkerala.org).
/// A party paper or journal for the "Read the party press" strip.
class PartyPublication {
  const PartyPublication(this.name, this.about, this.url, {this.logo, this.logoOnRed = false, this.masthead});

  final String name;
  final String about;
  final String url;

  /// Square logo (asset). Without one the card shows the name's first letter.
  final String? logo;

  /// The logo is white on transparent: put it on the party red.
  final bool logoOnRed;

  /// A wide masthead (asset) shown across the card instead of a square logo.
  final String? masthead;
}

const List<PartyPublication> partyPublications = [
  PartyPublication('Deshabhimani', 'Daily newspaper', 'https://www.deshabhimani.com/',
      logo: 'assets/images/dheshambimani.jpg'),
  PartyPublication('Chintha', 'Weekly', 'https://www.chintha.in/', logo: 'assets/images/chintha.jpeg'),
  PartyPublication('Marxist Samvadam', 'Theoretical journal', 'https://marxistsamvadam.com/',
      logo: 'assets/images/marxistsamvadham.jpeg'),
  PartyPublication('People’s Democracy', 'English weekly', 'https://peoplesdemocracy.in/',
      masthead: 'assets/images/pepledemocrasy.png'),
  PartyPublication('The Marxist', 'Quarterly', 'https://cpim.org/the-marxist',
      logo: 'assets/images/cpim_emblem.png', logoOnRed: true),
];

/// News tab for visitors: top story, the State Committee's press releases,
/// the State Secretary's page, the latest news, programmes, galleries,
/// social media and the party's publications.
class NewsFeedScreen extends StatefulWidget {
  const NewsFeedScreen({super.key});

  @override
  State<NewsFeedScreen> createState() => _NewsFeedScreenState();
}

class _NewsFeedScreenState extends State<NewsFeedScreen> {
  /// null = everything.
  NewsCategory? _filter;

  PublicContent get _content => PublicContent.instance;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: _content,
        builder: (context, _) => _build(context),
      );

  Widget _build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    final all = _content.publishedPosts;
    final events = _content.upcomingEvents.where((e) => e.isPublished).toList();

    List<NewsPost> only(NewsCategory c) => all.where((p) => p.category == c).toList();
    final press = only(NewsCategory.pressRelease);
    final secretary = only(NewsCategory.secretary);

    final children = <Widget>[];
    final filtered = _filter == null ? all : only(_filter!);
    final state = publicLoadState(
      _filter == null ? 'No news yet.' : 'Nothing here yet.',
      isEmpty: filtered.isEmpty,
      icon: Icons.article_outlined,
    );

    if (state != null) {
      children.add(state);
    } else if (_filter == null) {
      // Everything: a top story with a photo, then each kind in its own style.
      final featured = all.where((p) => p.imagePath != null).firstOrNull ?? all.first;
      final shown = {featured.id, ...press.take(6).map((p) => p.id), ...secretary.take(3).map((p) => p.id)};
      final latest = all.where((p) => !shown.contains(p.id)).toList();
      children.addAll([
        const VisitorSectionTitle('Top story'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: _FeaturedCard(story: featured, onTap: () => openNewsPost(context, featured)),
        ),
        if (press.isNotEmpty) ...[
          VisitorSectionTitle(
            'Press releases',
            action: 'See all',
            onAction: () => setState(() => _filter = NewsCategory.pressRelease),
          ),
          SizedBox(
            height: 182,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: press.take(6).length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (context, i) => _PressCard(post: press[i], wide: false),
            ),
          ),
        ],
        if (secretary.isNotEmpty) ...[
          VisitorSectionTitle(
            'From the State Secretary',
            action: 'See all',
            onAction: () => setState(() => _filter = NewsCategory.secretary),
          ),
          for (final p in secretary.take(3))
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: _SecretaryCard(post: p),
            ),
        ],
        if (latest.isNotEmpty) ...[
          const VisitorSectionTitle('Latest'),
          for (final s in latest)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: _StoryRow(story: s, onTap: () => openNewsPost(context, s)),
            ),
        ],
      ]);
    } else {
      // One kind: a plain list in that kind's style.
      children.add(const SizedBox(height: 14));
      for (final p in filtered) {
        children.add(Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: switch (p.category) {
            NewsCategory.pressRelease => _PressCard(post: p, wide: true),
            NewsCategory.secretary => _SecretaryCard(post: p),
            _ => _StoryRow(story: p, onTap: () => openNewsPost(context, p)),
          },
        ));
      }
      final more = switch (_filter!) {
        NewsCategory.pressRelease => (label: 'All press releases on cpimkerala.org', url: cpimKeralaPress),
        NewsCategory.secretary => (label: 'The Secretary’s page on cpimkerala.org', url: cpimKeralaSecretary),
        NewsCategory.national || NewsCategory.statement => (label: 'More updates on cpim.org', url: cpimUpdatesUrl),
        NewsCategory.kerala => (label: 'More on cpimkerala.org', url: cpimKeralaUrl),
      };
      children.add(Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
        child: OutlinedButton.icon(
          onPressed: () => openLink(context, more.url),
          style: orgOutlinedButton,
          icon: const Icon(Icons.open_in_new_rounded, size: 18),
          label: Text(more.label),
        ),
      ));
    }

    return ColoredBox(
      color: OrgColors.background,
      child: RefreshIndicator(
        color: OrgColors.brandRed,
        onRefresh: _content.load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.only(bottom: 110 + bottom),
          children: [
            const VisitorHeader(
              image: 'assets/images/hero_rally_sunrise.jpg',
              eyebrow: 'News & updates',
              title: 'What’s happening',
              subtitle: 'From the State Committee, the State Secretary and the party across India.',
            ),
            const SizedBox(height: 14),
            _FilterBar(
              selected: _filter,
              onSelect: (c) => setState(() => _filter = c),
            ),
            ...children,
            if (_filter == null && events.isNotEmpty) ...[
              VisitorSectionTitle(
                'Programmes you can attend',
                action: 'See all',
                onAction: () => openPublicUpdates(context, UpdatesTab.programmes),
              ),
              SizedBox(
                height: 150,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: events.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 10),
                  itemBuilder: (context, i) => _EventChipCard(
                    event: events[i],
                    onTap: () => openPublicEvent(context, events[i]),
                  ),
                ),
              ),
            ],
            if (_filter == null) ...[
              const VisitorSectionTitle('Photos & videos'),
              const _GalleryLinks(),
              if (PublicContent.instance.albums.isNotEmpty) ...[
                const SizedBox(height: 14),
                _AlbumStrip(albums: PublicContent.instance.albums),
              ],
              const VisitorSectionTitle('Follow CPI(M) Kerala'),
              const SocialRow(),
              const VisitorSectionTitle('Read the party press'),
              const PublicationStrip(),
            ],
          ],
        ),
      ),
    );
  }
}

// ----------------------------------------------------------------- filters

class _FilterBar extends StatelessWidget {
  const _FilterBar({required this.selected, required this.onSelect});

  final NewsCategory? selected;
  final ValueChanged<NewsCategory?> onSelect;

  @override
  Widget build(BuildContext context) {
    final options = <(NewsCategory?, String, IconData)>[
      (null, 'All', Icons.dashboard_rounded),
      (NewsCategory.pressRelease, 'Press releases', Icons.campaign_rounded),
      (NewsCategory.secretary, 'Secretary’s page', Icons.edit_note_rounded),
      (NewsCategory.kerala, 'Kerala', Icons.location_on_rounded),
      (NewsCategory.national, 'National', Icons.public_rounded),
      (NewsCategory.statement, 'Statements', Icons.record_voice_over_rounded),
    ];
    return SizedBox(
      height: 40,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: options.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final (cat, label, icon) = options[i];
          final on = cat == selected;
          return GestureDetector(
            onTap: () => onSelect(cat),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: on ? OrgColors.brandRed : Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: on ? OrgColors.brandRed : OrgColors.line),
                boxShadow: on
                    ? [
                        BoxShadow(
                          color: OrgColors.brandRed.withValues(alpha: 0.3),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ]
                    : null,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 16, color: on ? Colors.white : OrgColors.brandRed),
                  const SizedBox(width: 6),
                  Text(
                    label,
                    style: TextStyle(
                      color: on ? Colors.white : OrgColors.text,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

// ------------------------------------------------------------------- cards

/// A State Committee press release: red card with the date, the headline
/// and where it is published. Opens the release on the website.
class _PressCard extends StatelessWidget {
  const _PressCard({required this.post, required this.wide});

  final NewsPost post;

  /// Full width in a list (otherwise a fixed-width card in a carousel).
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final d = post.publishedAt;
    return GestureDetector(
      onTap: () => openNewsPost(context, post),
      child: Container(
        width: wide ? null : 250,
        constraints: wide ? const BoxConstraints(minHeight: 150) : null,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFC81212), Color(0xFF6E0303)],
          ),
          boxShadow: [
            BoxShadow(
              color: OrgColors.deepRed.withValues(alpha: 0.22),
              blurRadius: 14,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Stack(
          children: [
            Positioned(
              right: -24,
              bottom: -28,
              child: Opacity(
                opacity: 0.12,
                child: Image.asset('assets/images/cpim_emblem.png', width: 130),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.campaign_rounded, color: Colors.white, size: 13),
                            SizedBox(width: 4),
                            Text(
                              'Press release',
                              style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
                            ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      Text(
                        formatDayMonth(d),
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.85),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    post.title,
                    maxLines: wide ? 4 : 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      height: 1.3,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (wide) const SizedBox(height: 14) else const Spacer(),
                  Row(
                    children: [
                      Text(
                        post.source.isEmpty ? 'CPI(M) State Committee' : post.source,
                        style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 11.5),
                      ),
                      const Spacer(),
                      const Text(
                        'Read',
                        style: TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(width: 4),
                      const Icon(Icons.arrow_outward_rounded, color: Colors.white, size: 16),
                    ],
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

/// A post from the State Secretary's page: quote-style white card.
class _SecretaryCard extends StatelessWidget {
  const _SecretaryCard({required this.post});

  final NewsPost post;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => openNewsPost(context, post),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: OrgColors.line),
          ),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  width: 5,
                  decoration: const BoxDecoration(
                    color: OrgColors.brandRed,
                    borderRadius: BorderRadius.horizontal(left: Radius.circular(18)),
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.format_quote_rounded, color: OrgColors.brandRed, size: 22),
                            const SizedBox(width: 4),
                            const Expanded(
                              child: Text(
                                'State Secretary',
                                style: TextStyle(
                                  color: OrgColors.brandRed,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.3,
                                ),
                              ),
                            ),
                            Text(
                              formatDayMonth(post.publishedAt),
                              style: const TextStyle(color: OrgColors.muted, fontSize: 11.5),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          post.title,
                          style: const TextStyle(
                            color: OrgColors.text,
                            fontSize: 15,
                            height: 1.35,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Text(
                              post.source.isEmpty ? 'CPI(M) Kerala' : post.source,
                              style: const TextStyle(color: OrgColors.muted, fontSize: 11.5),
                            ),
                            const Spacer(),
                            const Icon(Icons.arrow_outward_rounded, color: OrgColors.muted, size: 16),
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
      ),
    );
  }
}

class _FeaturedCard extends StatelessWidget {
  const _FeaturedCard({required this.story, required this.onTap});

  final NewsPost story;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final image = story.imagePath;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 230,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF7A1010).withValues(alpha: 0.22),
              blurRadius: 20,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (image != null) PublicImage(image, cacheWidth: 1000) else const EmblemTile(),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0.3, 1],
                  colors: [Colors.transparent, Colors.black.withValues(alpha: 0.82)],
                ),
              ),
            ),
            Positioned(
              left: 14,
              top: 14,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  story.tag,
                  style: const TextStyle(
                    color: OrgColors.brandRed,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            Positioned(
              left: 16,
              right: 16,
              bottom: 16,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    story.title,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 19,
                      height: 1.25,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Icon(
                        story.isWeb ? Icons.public_rounded : Icons.schedule_rounded,
                        size: 14,
                        color: Colors.white70,
                      ),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          story.meta,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white70, fontSize: 12),
                        ),
                      ),
                      Text(
                        story.isWeb ? 'Visit' : 'Read',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        story.isWeb ? Icons.open_in_new_rounded : Icons.arrow_forward_rounded,
                        size: 16,
                        color: Colors.white,
                      ),
                    ],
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

/// A story in the Latest list. Stories without a photo get a dated red
/// tile instead, so the list never shows an empty picture.
class _StoryRow extends StatelessWidget {
  const _StoryRow({required this.story, required this.onTap});

  final NewsPost story;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final image = story.imagePath;
    final d = story.publishedAt;
    return OrgCard(
      padding: EdgeInsets.zero,
      onTap: onTap,
      child: SizedBox(
        height: 98,
        child: Row(
          children: [
            SizedBox(
              width: 104,
              height: 98,
              child: image != null
                  ? PublicImage(image, cacheWidth: 330)
                  : DecoratedBox(
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Color(0xFFD01414), Color(0xFF6E0303)],
                        ),
                      ),
                      child: Stack(
                        children: [
                          Positioned(
                            right: -16,
                            bottom: -16,
                            child: Opacity(
                              opacity: 0.16,
                              child: Image.asset('assets/images/cpim_emblem.png', width: 80),
                            ),
                          ),
                          Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '${d.day}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 28,
                                    fontWeight: FontWeight.w800,
                                    height: 1,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  monthShort(d).toUpperCase(),
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 1,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr(story.tag).toUpperCase(),
                      style: const TextStyle(
                        color: OrgColors.brandRed,
                        fontSize: 10.5,
                        letterSpacing: 0.8,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Expanded(
                      child: Text(
                        story.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: OrgColors.text,
                          fontSize: 14,
                          height: 1.3,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            story.meta,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: OrgColors.muted, fontSize: 11.5),
                          ),
                        ),
                        if (story.isWeb)
                          const Icon(Icons.open_in_new_rounded, size: 15, color: OrgColors.muted),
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
  }
}

class _EventChipCard extends StatelessWidget {
  const _EventChipCard({required this.event, required this.onTap});

  final PublicEvent event;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final d = event.startsAt;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 236,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: OrgColors.line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 46,
                  height: 50,
                  decoration: BoxDecoration(
                    gradient: OrgColors.header,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        monthShort(d).toUpperCase(),
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        '${d.day}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '${weekdayShort(d)} · ${formatTime(d)}\n${relativeDay(d)}',
                    style: const TextStyle(
                      color: OrgColors.muted,
                      fontSize: 12,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
            const Spacer(),
            Text(
              event.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: OrgColors.text,
                fontWeight: FontWeight.w700,
                fontSize: 14,
                height: 1.25,
              ),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                const Icon(Icons.place_outlined, size: 14, color: OrgColors.brandRed),
                const SizedBox(width: 3),
                Expanded(
                  child: Text(
                    event.venue,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: OrgColors.muted, fontSize: 12),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------- galleries, social, press

class _GalleryLinks extends StatelessWidget {
  const _GalleryLinks();

  @override
  Widget build(BuildContext context) {
    Widget tile(String image, IconData icon, String title, String sub, String url) => Expanded(
          child: GestureDetector(
            onTap: () => openLink(context, url),
            child: Container(
              height: 118,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(18)),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image.asset(image, fit: BoxFit.cover, cacheWidth: 500),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          const Color(0xFF6E0303).withValues(alpha: 0.25),
                          const Color(0xFF3A0101).withValues(alpha: 0.88),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.white.withValues(alpha: 0.2),
                            border: Border.all(color: Colors.white.withValues(alpha: 0.5)),
                          ),
                          child: Icon(icon, color: Colors.white, size: 18),
                        ),
                        const Spacer(),
                        Text(
                          title,
                          style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w800),
                        ),
                        Text(sub, style: const TextStyle(color: Colors.white70, fontSize: 11.5)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          tile('assets/images/leaders_rally.jpg', Icons.photo_library_rounded, 'Photo gallery',
              'Albums on cpimkerala.org', cpimKeralaPhotos),
          const SizedBox(width: 10),
          tile('assets/images/hero_rally_sunrise.jpg', Icons.play_circle_fill_rounded, 'Video gallery',
              'Speeches and press meets', cpimKeralaVideos),
        ],
      ),
    );
  }
}

/// Recent photo albums from cpimkerala.org: a date tile and the album's
/// title; tapping opens the album on the site.
class _AlbumStrip extends StatelessWidget {
  const _AlbumStrip({required this.albums});

  final List<PublicAlbum> albums;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Text(
            'Recent albums',
            style: TextStyle(color: OrgColors.muted, fontSize: 12.5, fontWeight: FontWeight.w700),
          ),
        ),
        SizedBox(
          height: 132,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: albums.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (context, i) {
              final a = albums[i];
              return GestureDetector(
                onTap: () => openLink(context, a.url),
                child: Container(
                  width: 210,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: OrgColors.line),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 44,
                            padding: const EdgeInsets.symmetric(vertical: 5),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(10),
                              gradient: const LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [Color(0xFFD01414), Color(0xFF8E0606)],
                              ),
                            ),
                            child: Column(
                              children: [
                                Text(
                                  '${a.takenOn.day}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                    height: 1.1,
                                  ),
                                ),
                                Text(
                                  monthShort(a.takenOn).toUpperCase(),
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Spacer(),
                          const Icon(Icons.photo_library_outlined, color: OrgColors.brandRed, size: 20),
                        ],
                      ),
                      const Spacer(),
                      Text(
                        a.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: OrgColors.text,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          height: 1.3,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// Round buttons for CPI(M) Kerala's social media accounts.
class SocialRow extends StatelessWidget {
  const SocialRow({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: OrgColors.line),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            for (final s in keralaSocial)
              GestureDetector(
                onTap: () => openLink(context, s.url),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: s.color.withValues(alpha: 0.10),
                      ),
                      child: Icon(s.icon, color: s.color, size: 23),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      s.label,
                      style: const TextStyle(color: OrgColors.text, fontSize: 11.5, fontWeight: FontWeight.w600),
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

/// Horizontal list of the party's papers and journals.
class PublicationStrip extends StatelessWidget {
  const PublicationStrip({super.key});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 86,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: partyPublications.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (context, i) {
          final p = partyPublications[i];
          return GestureDetector(
            onTap: () => openLink(context, p.url),
            child: Container(
              width: 168,
              padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: OrgColors.line),
              ),
              child: p.masthead != null
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        // The paper's own banner, across the card.
                        Container(
                          height: 30,
                          width: double.infinity,
                          clipBehavior: Clip.antiAlias,
                          decoration: BoxDecoration(
                            color: const Color(0xFFE6E3DC),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Image.asset(p.masthead!, fit: BoxFit.contain, cacheWidth: 500),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          p.about,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: OrgColors.muted, fontSize: 11.5),
                        ),
                      ],
                    )
                  : Row(
                children: [
                  if (p.logo case final logo?)
                    Container(
                      width: 50,
                      height: 50,
                      padding: p.logoOnRed ? const EdgeInsets.all(9) : EdgeInsets.zero,
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        gradient: p.logoOnRed
                            ? const LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [Color(0xFFD01414), Color(0xFF8E0606)],
                              )
                            : null,
                        borderRadius: BorderRadius.circular(10),
                        border: p.logoOnRed ? null : Border.all(color: OrgColors.line),
                      ),
                      child: Image.asset(
                        logo,
                        fit: p.logoOnRed || logo.contains('dheshambimani') ? BoxFit.contain : BoxFit.cover,
                        cacheWidth: 160,
                      ),
                    )
                  else
                    Container(
                      width: 38,
                      height: 46,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(6),
                        gradient: const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0xFFD01414), Color(0xFF8E0606)],
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        p.name.characters.first,
                        style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800),
                      ),
                    ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Shrink long names to one line instead of
                        // breaking them mid-word.
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            p.name,
                            maxLines: 1,
                            style: const TextStyle(
                              color: OrgColors.text,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              height: 1.2,
                            ),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          p.about,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: OrgColors.muted, fontSize: 11.5, height: 1.25),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
