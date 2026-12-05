import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../organisation/org_ui.dart';
import '../l10n/l10n.dart';

/// A news item opened from the Home screen. The article text will come from
/// the party's news feed once it is connected; until then a note says so.
class NewsDetailScreen extends StatelessWidget {
  const NewsDetailScreen({
    super.key,
    required this.tag,
    required this.title,
    required this.meta,
    required this.imageAsset,
  });

  final String tag;
  final String title;
  final String meta;
  final String imageAsset;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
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
                  child: Image.asset(imageAsset, fit: BoxFit.cover),
                ),
                Positioned(
                  top: top + 4,
                  left: 8,
                  child: CircleAvatar(
                    backgroundColor: Colors.black.withValues(alpha: 0.35),
                    child: IconButton(
                      tooltip: tr('Back'),
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
                    ),
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextPill(text: tag, color: OrgColors.brandRed),
                  const SizedBox(height: 10),
                  Text(
                    title,
                    style: const TextStyle(
                      color: OrgColors.text,
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 8),
                  MetaText(icon: Icons.access_time_rounded, text: meta),
                  const SizedBox(height: 18),
                  const EmptyHint(
                    icon: Icons.article_outlined,
                    message: 'The full story will appear here once the app is '
                        'connected to the party news feed.',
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

/// Full-screen photo viewer: swipe between photos, pinch to zoom.
class GalleryViewer extends StatefulWidget {
  const GalleryViewer({super.key, required this.assets, this.initialIndex = 0});

  final List<String> assets;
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
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          children: [
            PageView.builder(
              controller: _controller,
              itemCount: widget.assets.length,
              onPageChanged: (i) => setState(() => _index = i),
              itemBuilder: (context, i) => InteractiveViewer(
                minScale: 1,
                maxScale: 4,
                child: Center(
                  child: Image.asset(widget.assets[i], fit: BoxFit.contain),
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
                    Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: Text(
                        '${_index + 1} / ${widget.assets.length}',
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
          ],
        ),
      ),
    );
  }
}
