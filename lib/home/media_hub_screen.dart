import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../l10n/l10n.dart';
import '../media/media_accounts_screen.dart' show openMediaAccounts;
import '../media/media_archive_screen.dart' show openMediaArchive;
import '../media/media_area_screen.dart' show openMediaArea;
import '../media/media_feed_screen.dart' show TodayPostsSection;
import '../media/media_store.dart' show MediaStore;
import '../organisation/data/org_session.dart';
import 'party_style.dart';
import 'public_content.dart';
import 'public_updates_screen.dart';
import 'videos/videos_screen.dart';

/// The Media tab, in the order members use it:
/// 1. Today's posts: share to WhatsApp (the main job).
/// 2. Secretaries and media admins: posts in their area, with Reach.
/// 3. News, programmes, videos and photos.
/// 4. Older posts and the party's official accounts.
class MediaHubScreen extends StatelessWidget {
  const MediaHubScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final content = PublicContent.instance;
    final media = MediaStore.instance;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: ColoredBox(
        color: Pal.ivory,
        child: ListenableBuilder(
          listenable: Listenable.merge([content, media, AppLanguage.instance]),
          builder: (context, _) {
            final upcoming = content.upcomingEvents.where((e) => e.isPublished).length;
            final secretary = OrgSession.instance.isSecretary;
            return RefreshIndicator(
              color: Pal.red,
              onRefresh: () => Future.wait([content.load(), media.load()]),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.only(bottom: 120),
                children: [
                  LightHeader(
                    title: tr('Media'),
                    subtitle: tr('Posts to share, news and programmes'),
                    icon: Icons.campaign_rounded,
                    color: Pal.media,
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const TodayPostsSection(),
                        if (media.canPost) ...[
                          const SizedBox(height: 6),
                          _Row(
                            icon: Icons.insights_rounded,
                            color: Pal.media,
                            title: 'Posts in my area',
                            subtitle: 'Who shared, unit by unit · remove a wrong post',
                            onTap: () => openMediaArea(context),
                          ),
                        ],
                        const SizedBox(height: 18),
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
                        const SizedBox(height: 14),
                        PaperCard(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Column(children: [
                            _Row(
                              icon: Icons.inventory_2_outlined,
                              color: Pal.inkSoft,
                              title: 'Older posts',
                              subtitle: 'Search and share again',
                              onTap: () => openMediaArchive(context),
                              flat: true,
                            ),
                            const Divider(height: 1, indent: 66, color: Pal.line),
                            _Row(
                              icon: Icons.verified_rounded,
                              color: Pal.inkSoft,
                              title: 'Official accounts',
                              subtitle: 'Follow the real party pages',
                              onTap: () => openMediaAccounts(context),
                              flat: true,
                            ),
                          ]),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.flat = false,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  /// Inside a card already: no card of its own.
  final bool flat;

  @override
  Widget build(BuildContext context) {
    final row = Row(children: [
      ModuleBadge(icon: icon, color: color, size: 40),
      const SizedBox(width: 12),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: const TextStyle(color: Pal.ink, fontSize: 15, fontWeight: FontWeight.w800)),
          const SizedBox(height: 1),
          Text(subtitle, style: const TextStyle(color: Pal.muted, fontSize: 12.5)),
        ]),
      ),
      const Icon(Icons.chevron_right_rounded, color: Pal.muted),
    ]);
    if (flat) {
      return InkWell(onTap: onTap, child: Padding(padding: const EdgeInsets.fromLTRB(14, 12, 10, 12), child: row));
    }
    return PaperCard(onTap: onTap, padding: const EdgeInsets.fromLTRB(14, 12, 10, 12), child: row);
  }
}
