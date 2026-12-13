import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../l10n/l10n.dart';
import '../organisation/data/org_session.dart';
import '../organisation/screens/share_kit_screen.dart' show openShareKit;
import 'home_pages.dart' show openNewsPost;
import 'party_style.dart';
import 'public_content.dart';
import 'public_updates_screen.dart';
import 'videos/videos_screen.dart';
import 'visitor/commitments_carousel.dart';

/// The Media tab: everything the party publishes and everything members
/// share. News, programmes, videos, photos, posters and videos to share on
/// social media, and what the party stands for. Secretaries post from News.
class MediaHubScreen extends StatelessWidget {
  const MediaHubScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final content = PublicContent.instance;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: ColoredBox(
        color: Pal.ivory,
        child: ListenableBuilder(
          listenable: Listenable.merge([content, AppLanguage.instance]),
          builder: (context, _) {
            final news = content.publishedPosts.take(6).toList();
            final upcoming = content.upcomingEvents.where((e) => e.isPublished).length;
            final secretary = OrgSession.instance.isSecretary;
            return RefreshIndicator(
              color: Pal.red,
              onRefresh: content.load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.only(bottom: 120),
                children: [
                  LightHeader(
                    title: tr('Media'),
                    subtitle: tr('News, programmes and posters to share'),
                    icon: Icons.campaign_rounded,
                    color: Pal.media,
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _ShareBanner(onTap: () => openShareKit(context)),
                        const SizedBox(height: 14),
                        TileGrid(children: [
                          ModuleTile(
                            icon: Icons.newspaper_rounded,
                            color: Pal.red,
                            title: 'News',
                            subtitle: secretary ? 'Read, and post for your area' : 'From the party',
                            onTap: () => openPublicUpdates(context),
                          ),
                          ModuleTile(
                            icon: Icons.event_rounded,
                            color: Pal.voters,
                            title: 'Programmes',
                            subtitle: upcoming == 0 ? 'Public events' : '$upcoming ${tr('coming up')}',
                            onTap: () => openPublicUpdates(context, UpdatesTab.programmes),
                          ),
                          ModuleTile(
                            icon: Icons.play_circle_fill_rounded,
                            color: Pal.media,
                            title: 'Videos',
                            subtitle: 'Speeches and party channels',
                            onTap: () => openVideosScreen(context),
                          ),
                          ModuleTile(
                            icon: Icons.photo_library_rounded,
                            color: Pal.gold,
                            title: 'Photos',
                            subtitle: 'Gallery of programmes',
                            onTap: () => openPublicUpdates(context, UpdatesTab.photos),
                          ),
                        ]),
                        if (news.isNotEmpty) ...[
                          const SizedBox(height: 22),
                          StarTitle('Latest news', action: tr('See all'), onAction: () => openPublicUpdates(context)),
                          const SizedBox(height: 8),
                          for (final n in news)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: PaperCard(
                                padding: EdgeInsets.zero,
                                onTap: () => openNewsPost(context, n),
                                child: Row(
                                  children: [
                                    SizedBox(
                                      width: 108,
                                      height: 92,
                                      child: PublicImage(
                                        n.imagePath,
                                        cacheWidth: 330,
                                        fallback: Container(
                                          color: Pal.redSoft,
                                          alignment: Alignment.center,
                                          child: const PartyEmblem(size: 34),
                                        ),
                                      ),
                                    ),
                                    Expanded(
                                      child: Padding(
                                        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(n.title,
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                    color: Pal.ink, fontWeight: FontWeight.w800, fontSize: 14, height: 1.3)),
                                            const SizedBox(height: 4),
                                            Text(n.meta,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(color: Pal.muted, fontSize: 11.5)),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                        const SizedBox(height: 14),
                        StarTitle('Videos', action: tr('See all'), onAction: () => openVideosScreen(context)),
                        const SizedBox(height: 8),
                      ],
                    ),
                  ),
                  const HomeVideosStrip(),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 22, 16, 8),
                    child: StarTitle(
                      'What we stand for',
                      action: tr('Read'),
                      onAction: () => Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) => const CommitmentViewer(items: partyCommitments),
                      )),
                    ),
                  ),
                  const CommitmentsCarousel(),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Posters and videos ready to share: the main thing members do here.
class _ShareBanner extends StatelessWidget {
  const _ShareBanner({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PaperCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(16, 16, 12, 16),
      child: Row(
        children: [
          const ModuleBadge(icon: Icons.ios_share_rounded, color: Pal.media, size: 48),
          const SizedBox(width: 14),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Posters & videos to share',
                    style: TextStyle(color: Pal.ink, fontSize: 16, fontWeight: FontWeight.w800)),
                SizedBox(height: 2),
                Text('Ready for WhatsApp, Facebook and Instagram',
                    style: TextStyle(color: Pal.muted, fontSize: 12.5)),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(color: Pal.media, borderRadius: BorderRadius.circular(20)),
            child: const Text('View', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12.5)),
          ),
        ],
      ),
    );
  }
}
