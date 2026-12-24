import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../organisation/data/org_repository.dart';
import '../organisation/org_ui.dart';
import '../l10n/l10n.dart';
import 'public_content.dart';
import 'public_post_forms.dart';
import 'visitor/visitor_widgets.dart';
import 'party_style.dart' show Pal;

/// Opens a news post: the article page, or the website for link-only posts.
void openNewsPost(BuildContext context, NewsPost post) {
  if (post.isWeb) {
    openLink(context, post.linkUrl!);
    return;
  }
  Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => NewsArticleScreen(postId: post.id)),
  );
}

/// A news article: photo, headline and the full story.
class NewsArticleScreen extends StatelessWidget {
  const NewsArticleScreen({super.key, required this.postId});

  final String postId;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return ListenableBuilder(
      listenable: PublicContent.instance,
      builder: (context, _) {
        final post = PublicContent.instance.posts.where((p) => p.id == postId).firstOrNull;
        if (post == null) {
          return Scaffold(
            backgroundColor: OrgColors.background,
            appBar: AppBar(backgroundColor: OrgColors.background),
            body: const EmptyHint(
              icon: Icons.article_outlined,
              message: 'This story has been removed.',
            ),
          );
        }
        final repo = OrgRepository.instance;
        final from = post.unitId != null && repo.hasUnit(post.unitId!)
            ? repo.unit(post.unitId!).name
            : '';
        final paragraphs = post.body
            .split(RegExp(r'\n\s*\n'))
            .map((p) => p.trim())
            .where((p) => p.isNotEmpty)
            .toList();
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle.light,
          child: Scaffold(
            backgroundColor: OrgColors.background,
            body: ListView(
              padding: EdgeInsets.only(bottom: 32 + MediaQuery.paddingOf(context).bottom),
              children: [
                Stack(
                  children: [
                    AspectRatio(
                      aspectRatio: 1.35,
                      child: PublicImage(post.imagePath, cacheWidth: 1200),
                    ),
                    Positioned(
                      top: top + 4,
                      left: 8,
                      right: 8,
                      child: Row(
                        children: [
                          _RoundButton(
                            icon: Icons.arrow_back_rounded,
                            tooltip: 'Back',
                            onTap: () => Navigator.of(context).maybePop(),
                          ),
                          const Spacer(),
                          if (PublicContent.instance.canEdit(post.unitId))
                            _RoundButton(
                              icon: Icons.more_horiz_rounded,
                              tooltip: 'More',
                              onTap: () => showNewsActions(context, post),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          TextPill(text: post.tag, color: OrgColors.brandRed),
                          if (!post.isPublished) ...[
                            const SizedBox(width: 6),
                            const TextPill(text: 'Hidden', color: OrgColors.warning),
                          ],
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        post.title,
                        style: const TextStyle(fontFamily: Pal.serifFont, fontFamilyFallback: Pal.serifFallback, letterSpacing: -0.3, 
                          color: OrgColors.text,
                          fontSize: 22,
                          fontWeight: FontWeight.w600,
                          height: 1.25,
                        ),
                      ),
                      const SizedBox(height: 8),
                      MetaText(icon: Icons.access_time_rounded, text: post.meta),
                      if (from.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        MetaText(icon: Icons.account_balance_rounded, text: from),
                      ],
                      const SizedBox(height: 16),
                      for (final p in paragraphs)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: Text(
                            p,
                            style: const TextStyle(
                              color: OrgColors.text,
                              fontSize: 15,
                              height: 1.6,
                            ),
                          ),
                        ),
                      if (post.linkUrl != null) ...[
                        const SizedBox(height: 6),
                        OutlinedButton.icon(
                          onPressed: () => openLink(context, post.linkUrl!),
                          style: orgOutlinedButton,
                          icon: const Icon(Icons.open_in_new_rounded),
                          label: Text('Read more on ${post.source}'),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({required this.icon, required this.tooltip, required this.onTap});

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return CircleAvatar(
      backgroundColor: Colors.black.withValues(alpha: 0.35),
      child: IconButton(
        tooltip: tr(tooltip),
        onPressed: onTap,
        icon: Icon(icon, color: Colors.white),
      ),
    );
  }
}

/// Full-screen photo viewer: swipe between photos, pinch to zoom.
class GalleryViewer extends StatefulWidget {
  const GalleryViewer({super.key, required this.photos, this.initialIndex = 0});

  final List<GalleryPhoto> photos;
  final int initialIndex;

  @override
  State<GalleryViewer> createState() => _GalleryViewerState();
}

class _GalleryViewerState extends State<GalleryViewer> {
  late final PageController _controller = PageController(initialPage: widget.initialIndex);
  late int _index = widget.initialIndex;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final photos = widget.photos;
    final current = photos.isEmpty ? null : photos[_index.clamp(0, photos.length - 1)];
    final caption = current?.caption ?? '';
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          children: [
            PageView.builder(
              controller: _controller,
              itemCount: photos.length,
              onPageChanged: (i) => setState(() => _index = i),
              itemBuilder: (context, i) => InteractiveViewer(
                minScale: 1,
                maxScale: 4,
                child: Center(
                  child: PublicImage(
                    photos[i].imagePath,
                    fit: BoxFit.contain,
                    fallback: const Icon(Icons.broken_image_outlined, color: Colors.white38, size: 48),
                  ),
                ),
              ),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: tr('Close'),
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const Icon(Icons.close_rounded, color: Colors.white),
                    ),
                    const Spacer(),
                    if (current != null && PublicContent.instance.canEdit(current.unitId))
                      IconButton(
                        tooltip: tr('Remove photo'),
                        onPressed: () => _remove(current),
                        icon: const Icon(Icons.delete_outline_rounded, color: Colors.white),
                      ),
                    Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: Text(
                        '${_index + 1} / ${photos.length}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (caption.isNotEmpty)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  padding: EdgeInsets.fromLTRB(
                      20, 28, 20, 20 + MediaQuery.paddingOf(context).bottom),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.transparent, Colors.black.withValues(alpha: 0.75)],
                    ),
                  ),
                  child: Text(
                    caption,
                    style: const TextStyle(color: Colors.white, fontSize: 14, height: 1.4),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _remove(GalleryPhoto photo) async {
    final ok = await confirmRemove(context, 'Remove this photo from the gallery?');
    if (!ok || !mounted) return;
    PublicContent.instance.removePhoto(photo);
    Navigator.of(context).maybePop();
  }
}
