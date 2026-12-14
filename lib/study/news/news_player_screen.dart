import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

import '../../home/party_style.dart';
import '../../l10n/l10n.dart';
import 'news_feed.dart';
import 'news_widgets.dart';

/// Plays a news video or a channel's live stream inside the app.
void openNewsVideo(BuildContext context, NewsItem item) => Navigator.of(context).push(MaterialPageRoute<void>(
      settings: const RouteSettings(name: 'study/news/video'),
      builder: (_) => _NewsPlayerScreen(start: _Playing.video(item)),
    ));

void openNewsLive(BuildContext context, NewsChannel channel) => Navigator.of(context).push(MaterialPageRoute<void>(
      settings: const RouteSettings(name: 'study/news/live'),
      builder: (_) => _NewsPlayerScreen(start: _Playing.live(channel)),
    ));

/// What is on the screen: a video from the feed, or a channel's live stream.
class _Playing {
  _Playing.video(NewsItem this.item)
      : videoId = item.videoId!,
        title = item.title,
        channelId = item.channelId,
        live = false;

  _Playing.live(NewsChannel c)
      : item = null,
        videoId = c.liveVideoId!,
        title = (c.liveTitle ?? '').isNotEmpty ? c.liveTitle! : c.name,
        channelId = c.id,
        live = true;

  final NewsItem? item;
  final String videoId;
  final String title;
  final String channelId;
  final bool live;

  String get url => 'https://www.youtube.com/watch?v=$videoId';
}

class _NewsPlayerScreen extends StatefulWidget {
  const _NewsPlayerScreen({required this.start});

  final _Playing start;

  @override
  State<_NewsPlayerScreen> createState() => _NewsPlayerScreenState();
}

class _NewsPlayerScreenState extends State<_NewsPlayerScreen> {
  late _Playing _now = widget.start;
  late final YoutubePlayerController _player = YoutubePlayerController.fromVideoId(
    videoId: widget.start.videoId,
    autoPlay: true,
    params: const YoutubePlayerParams(
      showFullscreenButton: true,
      strictRelatedVideos: true,
      color: 'red',
    ),
  );

  @override
  void dispose() {
    _player.close();
    super.dispose();
  }

  void _play(_Playing p) {
    setState(() => _now = p);
    _player.loadVideoById(videoId: p.videoId);
  }

  Future<void> _openYoutube() async {
    try {
      await launchUrl(Uri.parse(_now.url), mode: LaunchMode.externalApplication);
    } catch (_) {/* nothing can open it */}
  }

  void _share(BuildContext context) {
    final box = context.findRenderObject() as RenderBox?;
    final channel = NewsFeed.instance.channel(_now.channelId);
    SharePlus.instance.share(ShareParams(
      text: '${_now.title}\n${channel?.name ?? ''}\n${_now.url}',
      sharePositionOrigin: box == null ? null : box.localToGlobal(Offset.zero) & box.size,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final feed = NewsFeed.instance;
    final channel = feed.channel(_now.channelId);
    final top = MediaQuery.paddingOf(context).top;
    // Up next: what else is live, then this channel's videos, then the rest.
    final otherLive = [for (final c in feed.liveNow) if (!(_now.live && c.id == _now.channelId)) c];
    final sameChannel = [for (final v in feed.videos(_now.channelId)) if (v.videoId != _now.videoId) v];
    final others = [for (final v in feed.videos()) if (v.channelId != _now.channelId) v];
    final upNext = [...sameChannel.take(8), ...others.take(20)];
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Pal.ivory,
        body: Column(
          children: [
            Container(
              color: Colors.black,
              padding: EdgeInsets.only(top: top),
              child: Stack(
                children: [
                  YoutubePlayer(controller: _player, aspectRatio: 16 / 9),
                  // The player cannot be shown when a channel does not allow
                  // other apps to play its video: say so and offer YouTube.
                  Positioned.fill(
                    child: YoutubeValueBuilder(
                      controller: _player,
                      builder: (context, value) => value.hasError ? _Blocked(onOpen: _openYoutube) : const SizedBox.shrink(),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: EdgeInsets.fromLTRB(16, 14, 16, 24 + MediaQuery.paddingOf(context).bottom),
                children: [
                  Row(
                    children: [
                      _RoundButton(
                        icon: Icons.arrow_back_rounded,
                        tooltip: tr('Back'),
                        onTap: () => Navigator.of(context).maybePop(),
                      ),
                      const Spacer(),
                      Builder(
                        builder: (context) => _RoundButton(
                          icon: Icons.ios_share_rounded,
                          tooltip: tr('Share'),
                          onTap: () => _share(context),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Material(
                        color: Pal.paper,
                        shape: const StadiumBorder(side: BorderSide(color: Pal.line)),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: _openYoutube,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.open_in_new_rounded, size: 16, color: Pal.inkSoft),
                                const SizedBox(width: 6),
                                Text('YouTube', style: const TextStyle(color: Pal.ink, fontWeight: FontWeight.w600, fontSize: 13)),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (_now.live) ...[
                    const Align(alignment: Alignment.centerLeft, child: LiveBadge()),
                    const SizedBox(height: 8),
                  ],
                  m.Text(_now.title, style: Pal.serif(size: 19, height: 1.3)),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      ChannelLogo(channel: channel, size: 30),
                      const SizedBox(width: 10),
                      Expanded(
                        child: m.Text(
                          [
                            channel?.name ?? '',
                            if (_now.live) tr('Live now') else if (_now.item != null) newsAgo(_now.item!.published),
                          ].where((s) => s.isNotEmpty).join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Pal.inkSoft, fontSize: 13, fontWeight: FontWeight.w500),
                        ),
                      ),
                    ],
                  ),
                  if (_now.item != null && _now.item!.summary.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    m.Text(_now.item!.summary,
                        maxLines: 4, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Pal.inkSoft, fontSize: 13.5, height: 1.45)),
                  ],
                  if (otherLive.isNotEmpty) ...[
                    const SizedBox(height: 22),
                    const NewsSectionTitle('Live now', live: true),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 132,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: otherLive.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 10),
                        itemBuilder: (context, k) => LiveCard(
                          channel: otherLive[k],
                          width: 180,
                          onTap: () => _play(_Playing.live(otherLive[k])),
                        ),
                      ),
                    ),
                  ],
                  if (upNext.isNotEmpty) ...[
                    const SizedBox(height: 22),
                    const NewsSectionTitle('Up next'),
                    const SizedBox(height: 4),
                    for (final v in upNext) VideoRow(item: v, onTap: () => _play(_Playing.video(v))),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Blocked extends StatelessWidget {
  const _Blocked({required this.onOpen});

  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Colors.black,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text("This video can't play inside the app",
                  textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 14.5, fontWeight: FontWeight.w600)),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: onOpen,
                style: FilledButton.styleFrom(backgroundColor: Pal.red, shape: const StadiumBorder()),
                icon: const Icon(Icons.play_arrow_rounded),
                label: Text('Watch on YouTube'),
              ),
            ],
          ),
        ),
      ),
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
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Pal.paper,
        shape: const CircleBorder(side: BorderSide(color: Pal.line)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(width: 38, height: 38, child: Icon(icon, size: 19, color: Pal.ink)),
        ),
      ),
    );
  }
}
