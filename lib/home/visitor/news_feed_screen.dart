import 'package:flutter/material.dart' hide Text;

import '../../organisation/org_ui.dart';
import '../../organisation/utils/org_format.dart';
import '../home_pages.dart';
import '../public_pages.dart';
import 'visitor_widgets.dart';
import '../../l10n/l10n.dart';

/// One story in the visitor news feed: either the app's own news (with a
/// photo and an article page) or an update on cpim.org (opens the site).
class FeedStory {
  const FeedStory({
    required this.tag,
    required this.title,
    required this.meta,
    required this.categories,
    this.news,
    this.url,
  });

  final String tag;
  final String title;
  final String meta;
  final Set<String> categories;

  /// The app's own news item, when this story has one.
  final NewsItem? news;

  /// Link to the original update on the party website.
  final String? url;

  String? get imageAsset => news?.imageAsset;
  bool get isWeb => url != null;
}

const String cpimUpdatesUrl = 'https://cpim.org/updates/';

/// Headlines from cpim.org/updates. Only the headline and link are used;
/// the site's photos are not copied into the app.
const List<FeedStory> cpimOrgUpdates = [
  FeedStory(
    tag: 'Central Committee',
    title: 'Central Committee Meeting 16 – 18 Jan 2026',
    meta: 'cpim.org',
    categories: {'National', 'Statements'},
    url: 'https://cpim.org/central-committee-meeting-16-18-jan-2026/',
  ),
  FeedStory(
    tag: 'National',
    title: 'CPI(M) begins massive 50,000-strong march from Charoti to Palghar in Maharashtra',
    meta: 'cpim.org',
    categories: {'National'},
    url: 'https://cpim.org/cpim-begins-massive-50000-strong-march-from-charoti-to-palghar-in-maharashtra/',
  ),
  FeedStory(
    tag: 'Solidarity',
    title: 'Left parties observe June 17 as National Day of Solidarity with Palestine',
    meta: 'cpim.org',
    categories: {'National', 'Statements'},
    url: 'https://cpim.org/left-parties-observe-june-17-as-national-day-of-solidarity-with-palestine/',
  ),
  FeedStory(
    tag: 'Kollam',
    title: 'Thousands voice opposition to the implementation of the Citizenship Amendment Act in Kollam',
    meta: 'cpim.org',
    categories: {'Kerala'},
    url: 'https://cpim.org/thousands-voice-opposition-to-the-implementation-of-the-draconian-citizenship-amendment-act-in-kollam/',
  ),
];

List<FeedStory> buildFeed() => [
      for (final n in sampleNews)
        FeedStory(
          tag: n.tag,
          title: n.title,
          meta: n.meta,
          categories: {'Kerala', if (n.tag == 'Statement') 'Statements'},
          news: n,
        ),
      ...cpimOrgUpdates,
    ];

/// News tab for visitors: featured story, filters, list and programmes.
class NewsFeedScreen extends StatefulWidget {
  const NewsFeedScreen({super.key});

  @override
  State<NewsFeedScreen> createState() => _NewsFeedScreenState();
}

class _NewsFeedScreenState extends State<NewsFeedScreen> {
  static const List<String> _filters = ['All', 'Kerala', 'National', 'Statements'];
  String _filter = 'All';
  final List<FeedStory> _feed = buildFeed();
  final List<PublicEvent> _events = samplePublicEvents();

  void _open(FeedStory s) {
    final n = s.news;
    if (n != null) {
      Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => NewsDetailScreen(
          tag: n.tag,
          title: n.title,
          meta: n.meta,
          imageAsset: n.imageAsset,
        ),
      ));
    } else if (s.url != null) {
      openLink(context, s.url!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final stories = _filter == 'All'
        ? _feed
        : _feed.where((s) => s.categories.contains(_filter)).toList();
    final featured = stories.firstOrNull;
    final rest = stories.skip(1).toList();
    final bottom = MediaQuery.paddingOf(context).bottom;

    return ColoredBox(
      color: OrgColors.background,
      child: ListView(
        padding: EdgeInsets.only(bottom: 110 + bottom),
        children: [
          const VisitorHeader(
            image: 'assets/images/hero_rally_sunrise.jpg',
            eyebrow: 'News & updates',
            title: 'What’s happening',
            subtitle: 'Party news from Kerala and across India, in one place.',
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 38,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: _filters.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, i) {
                final f = _filters[i];
                final selected = f == _filter;
                return GestureDetector(
                  onTap: () => setState(() => _filter = f),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: selected ? OrgColors.brandRed : Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: selected ? OrgColors.brandRed : OrgColors.line,
                      ),
                      boxShadow: selected
                          ? [
                              BoxShadow(
                                color: OrgColors.brandRed.withValues(alpha: 0.3),
                                blurRadius: 10,
                                offset: const Offset(0, 4),
                              ),
                            ]
                          : null,
                    ),
                    child: Text(
                      f,
                      style: TextStyle(
                        color: selected ? Colors.white : OrgColors.text,
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          if (featured != null) ...[
            const VisitorSectionTitle('Top story'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: _FeaturedCard(story: featured, onTap: () => _open(featured)),
            ),
          ],
          if (rest.isNotEmpty) ...[
            const VisitorSectionTitle('Latest'),
            for (final s in rest)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: _StoryRow(story: s, onTap: () => _open(s)),
              ),
          ],
          VisitorSectionTitle(
            'Programmes you can attend',
            action: 'See all',
            onAction: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => PublicEventsScreen(events: _events),
            )),
          ),
          SizedBox(
            height: 150,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: _events.length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (context, i) => _EventChipCard(
                event: _events[i],
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => PublicEventDetailScreen(event: _events[i]),
                )),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
            child: OutlinedButton.icon(
              onPressed: () => openLink(context, cpimUpdatesUrl),
              style: orgOutlinedButton,
              icon: const Icon(Icons.public_rounded),
              label: const Text('More updates on cpim.org'),
            ),
          ),
        ],
      ),
    );
  }
}

class _FeaturedCard extends StatelessWidget {
  const _FeaturedCard({required this.story, required this.onTap});

  final FeedStory story;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final image = story.imageAsset;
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
            if (image != null)
              Image.asset(image, fit: BoxFit.cover)
            else
              const EmblemTile(),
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
                      Text(
                        story.meta,
                        style: const TextStyle(color: Colors.white70, fontSize: 12),
                      ),
                      const Spacer(),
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

class _StoryRow extends StatelessWidget {
  const _StoryRow({required this.story, required this.onTap});

  final FeedStory story;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final image = story.imageAsset;
    return OrgCard(
      padding: EdgeInsets.zero,
      onTap: onTap,
      child: SizedBox(
        height: 98,
        child: Row(
          children: [
            SizedBox(
              width: 110,
              height: 98,
              child: image != null
                  ? Image.asset(image, fit: BoxFit.cover)
                  : const EmblemTile(label: 'cpim.org'),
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
                            style: const TextStyle(color: OrgColors.muted, fontSize: 11.5),
                          ),
                        ),
                        if (story.isWeb)
                          const Icon(Icons.open_in_new_rounded,
                              size: 15, color: OrgColors.muted),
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
