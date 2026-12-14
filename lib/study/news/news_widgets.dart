import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;

import '../../home/party_style.dart';
import '../../l10n/l10n.dart';
import 'news_feed.dart';

/// A network picture that falls back to a soft panel instead of an error box.
class NewsImage extends StatelessWidget {
  const NewsImage(this.url, {super.key, this.fallback, this.cacheWidth = 480, this.fit = BoxFit.cover});

  final String? url;
  final Widget? fallback;
  final int cacheWidth;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    final empty = fallback ?? const ColoredBox(color: Pal.cream, child: Center(child: PartyEmblem(size: 26, color: Pal.line)));
    if (url == null || url!.isEmpty) return empty;
    return Image.network(
      url!,
      fit: fit,
      cacheWidth: cacheWidth,
      errorBuilder: (_, __, ___) => empty,
      frameBuilder: (context, child, frame, sync) =>
          sync || frame != null ? child : const ColoredBox(color: Pal.cream, child: SizedBox.expand()),
    );
  }
}

/// The channel's round picture; a small red star marks the party's own.
class ChannelLogo extends StatelessWidget {
  const ChannelLogo({super.key, required this.channel, this.size = 22, this.showParty = false});

  final NewsChannel? channel;
  final double size;
  final bool showParty;

  @override
  Widget build(BuildContext context) {
    final c = channel;
    final initial = c == null || c.nameEn.isEmpty ? '' : c.nameEn.characters.first;
    final logo = ClipOval(
      child: SizedBox(
        width: size,
        height: size,
        child: NewsImage(
          c?.logoUrl,
          cacheWidth: (size * 3).round(),
          fallback: Container(
            color: c?.isParty == true ? Pal.red : Pal.inkSoft,
            alignment: Alignment.center,
            child: m.Text(initial,
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: size * 0.42, height: 1)),
          ),
        ),
      ),
    );
    if (!showParty || c?.isParty != true) return logo;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        logo,
        Positioned(
          right: -2,
          bottom: -2,
          child: Container(
            width: size * 0.36,
            height: size * 0.36,
            decoration: BoxDecoration(color: Pal.red, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 1.5)),
            child: Center(child: PartyStar(size: size * 0.18, color: Colors.white)),
          ),
        ),
      ],
    );
  }
}

/// A small red LIVE pill with a white dot.
class LiveBadge extends StatelessWidget {
  const LiveBadge({super.key, this.small = false});

  final bool small;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: small ? 5 : 7, vertical: small ? 1.5 : 3),
      decoration: BoxDecoration(color: const Color(0xFFE0161E), borderRadius: BorderRadius.circular(5)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: small ? 4 : 5, height: small ? 4 : 5, decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle)),
          SizedBox(width: small ? 3 : 4),
          m.Text(tr('LIVE'),
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: small ? 8.5 : 10.5, letterSpacing: 0.6, height: 1.1)),
        ],
      ),
    );
  }
}

/// A section label in News & Media: a red bar (a pulsing dot for Live) and the words.
class NewsSectionTitle extends StatelessWidget {
  const NewsSectionTitle(this.title, {super.key, this.live = false, this.trailing});

  final String title;
  final bool live;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        if (live) const _Pulse() else Container(width: 3.5, height: 18, decoration: BoxDecoration(color: Pal.red, borderRadius: BorderRadius.circular(2))),
        const SizedBox(width: 10),
        Expanded(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: Pal.serif(size: 18.5))),
        if (trailing != null) trailing!,
      ],
    );
  }
}

class _Pulse extends StatefulWidget {
  const _Pulse();

  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 14,
      height: 14,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) => Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: 6 + 8 * _c.value,
              height: 6 + 8 * _c.value,
              decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0xFFE0161E).withValues(alpha: 0.35 * (1 - _c.value))),
            ),
            Container(width: 7, height: 7, decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFFE0161E))),
          ],
        ),
      ),
    );
  }
}

/// A channel that is live now: its live picture with LIVE, the logo and name.
class LiveCard extends StatelessWidget {
  const LiveCard({super.key, required this.channel, required this.onTap, this.width = 236});

  final NewsChannel channel;
  final VoidCallback onTap;
  final double width;

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(16);
    return SizedBox(
      width: width,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: r,
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    NewsImage(channel.liveThumbnail, cacheWidth: 600),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0x00000000), Color(0x00000000), Color(0x99000000)],
                          stops: [0, 0.5, 1],
                        ),
                      ),
                    ),
                    const Positioned(left: 8, top: 8, child: LiveBadge()),
                    const Center(child: _PlayDisc(size: 38)),
                    Positioned(
                      left: 8,
                      right: 8,
                      bottom: 7,
                      child: Row(
                        children: [
                          ChannelLogo(channel: channel, size: 20),
                          const SizedBox(width: 6),
                          Expanded(
                            child: m.Text(channel.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12.5)),
                          ),
                        ],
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

class _PlayDisc extends StatelessWidget {
  const _PlayDisc({this.size = 34});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.45), shape: BoxShape.circle),
      child: Icon(Icons.play_arrow_rounded, color: Colors.white, size: size * 0.66),
    );
  }
}

/// The newest video, large: the picture with the title written over it.
class HeroVideo extends StatelessWidget {
  const HeroVideo({super.key, required this.item, required this.onTap});

  final NewsItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final channel = NewsFeed.instance.channel(item.channelId);
    return GestureDetector(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: Stack(
            fit: StackFit.expand,
            children: [
              NewsImage(item.imageUrl, cacheWidth: 900),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x00000000), Color(0x22000000), Color(0xD9000000)],
                    stops: [0, 0.4, 1],
                  ),
                ),
              ),
              const Center(child: _PlayDisc(size: 52)),
              Positioned(
                left: 14,
                right: 14,
                bottom: 12,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    m.Text(item.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 16, height: 1.3)),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        ChannelLogo(channel: channel, size: 18),
                        const SizedBox(width: 6),
                        Expanded(
                          child: m.Text('${channel?.name ?? ''} · ${newsAgo(item.published)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 12)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One video in a list: the picture on the left, the title and where it is from.
class VideoRow extends StatelessWidget {
  const VideoRow({super.key, required this.item, required this.onTap});

  final NewsItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final channel = NewsFeed.instance.channel(item.channelId);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                width: 136,
                height: 77,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    NewsImage(item.imageUrl, cacheWidth: 400),
                    const Center(child: _PlayDisc(size: 28)),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  m.Text(item.title,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Pal.ink, fontWeight: FontWeight.w600, fontSize: 13.5, height: 1.3)),
                  const SizedBox(height: 5),
                  _Source(channel: channel, when: item.published),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One headline: the title and where it is from, with its picture on the right.
class HeadlineRow extends StatelessWidget {
  const HeadlineRow({
    super.key,
    required this.title,
    required this.when,
    required this.onTap,
    this.channel,
    this.sourceName,
    this.imageUrl,
  });

  final String title;
  final DateTime when;
  final VoidCallback onTap;
  final NewsChannel? channel;

  /// Used when the headline has no channel (a link added to the library by hand).
  final String? sourceName;
  final String? imageUrl;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  m.Text(title,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Pal.ink, fontWeight: FontWeight.w600, fontSize: 14.5, height: 1.35)),
                  const SizedBox(height: 6),
                  _Source(channel: channel, name: sourceName, when: when),
                ],
              ),
            ),
            if (imageUrl != null) ...[
              const SizedBox(width: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(width: 92, height: 70, child: NewsImage(imageUrl, cacheWidth: 300)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Source extends StatelessWidget {
  const _Source({this.channel, this.name, required this.when});

  final NewsChannel? channel;
  final String? name;
  final DateTime when;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        if (channel != null) ...[ChannelLogo(channel: channel, size: 16), const SizedBox(width: 6)],
        Expanded(
          child: m.Text('${channel?.name ?? name ?? ''} · ${newsAgo(when)}',
              maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Pal.muted, fontSize: 12)),
        ),
      ],
    );
  }
}
