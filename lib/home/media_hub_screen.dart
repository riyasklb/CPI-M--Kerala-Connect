import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../l10n/l10n.dart';
import '../media/media_area_screen.dart' show openMediaArea;
import '../media/media_feed_screen.dart' show TodayPostsSection;
import '../media/media_store.dart' show MediaStore;
import '../organisation/data/org_session.dart';
import 'party_style.dart';
import 'public_content.dart';
import 'public_updates_screen.dart';

/// The Media tab, in the order members use it:
/// 1. Today's posts: share to WhatsApp (the main job).
/// 2. Secretaries and media admins: posts in their area, with Reach.
/// 3. News & programmes: one page with News, Programmes and Photos.
///
/// Older posts and the official accounts are at the end of "See all posts".
/// Videos are in Study, News & Media, where they play inside the app.
class MediaHubScreen extends StatelessWidget {
  const MediaHubScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final content = PublicContent.instance;
    final media = MediaStore.instance;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: ColoredBox(
        color: Pal.page,
        child: ListenableBuilder(
          listenable: Listenable.merge([content, media, AppLanguage.instance]),
          builder: (context, _) {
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
                        const SizedBox(height: 8),
                        PaperCard(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Column(children: [
                            if (media.canPost) ...[
                              _Row(
                                icon: Icons.insights_rounded,
                                color: Pal.media,
                                title: 'Posts in my area',
                                subtitle: 'How many shared, unit by unit',
                                onTap: () => openMediaArea(context),
                              ),
                              const Divider(height: 1, indent: 66, color: Pal.line),
                            ],
                            _Row(
                              icon: Icons.newspaper_rounded,
                              color: Pal.red,
                              title: 'News & programmes',
                              subtitle: secretary ? 'Read, and post for your area' : 'Party news, public events and photos',
                              onTap: () => openPublicUpdates(context),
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
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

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
    return InkWell(onTap: onTap, child: Padding(padding: const EdgeInsets.fromLTRB(14, 12, 10, 12), child: row));
  }
}
