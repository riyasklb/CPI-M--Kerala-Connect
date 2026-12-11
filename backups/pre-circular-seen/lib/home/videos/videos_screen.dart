import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;
import 'package:flutter/services.dart';

import '../../l10n/l10n.dart';
import '../../organisation/org_ui.dart';
import '../../organisation/utils/org_format.dart';
import '../visitor/visitor_widgets.dart' show openLink;
import 'party_videos.dart';

// Videos from the party's YouTube channels: a strip on Home and a full
// list. Tapping a video opens it in the YouTube app (or the browser).

void openVideosScreen(BuildContext context) {
  Navigator.of(context).push(MaterialPageRoute<void>(
    settings: const RouteSettings(name: 'videos'),
    builder: (_) => const VideosScreen(),
  ));
}

String _meta(YoutubeVideo v, {bool withChannel = true}) => [
      if (withChannel) v.channel.name,
      relativeDay(v.published),
      if (v.views != null) tr('${compactCount(v.views!)} views'),
    ].join(' · ');

class VideosScreen extends StatefulWidget {
  const VideosScreen({super.key});

  @override
  State<VideosScreen> createState() => _VideosScreenState();
}

class _VideosScreenState extends State<VideosScreen> {
  final _videos = PartyVideos.instance;

  /// Null shows every channel.
  String? _channelId;

  @override
  void initState() {
    super.initState();
    _videos.load();
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: OrgColors.background,
        body: ListenableBuilder(
          listenable: Listenable.merge([_videos, AppLanguage.instance]),
          builder: (context, _) {
            final channels = _videos.channels;
            final selected = channels.where((c) => c.channelId == _channelId).firstOrNull;
            final shown = selected == null ? _videos.videos : _videos.of(selected);
            return RefreshIndicator(
              color: OrgColors.brandRed,
              onRefresh: () => _videos.load(force: true),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.only(bottom: 30 + bottom),
                children: [
                  _Header(count: _videos.videos.length),
                  const SizedBox(height: 14),
                  if (channels.length > 1)
                    SizedBox(
                      height: 40,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        children: [
                          _ChannelChip(
                            label: 'All',
                            selected: selected == null,
                            onTap: () => setState(() => _channelId = null),
                          ),
                          for (final c in channels)
                            _ChannelChip(
                              label: c.name,
                              selected: selected == c,
                              onTap: () => setState(() => _channelId = c.channelId),
                            ),
                        ],
                      ),
                    ),
                  for (final c in selected == null ? channels : [selected])
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                      child: _ChannelCard(channel: c, count: _videos.of(c).length),
                    ),
                  const SizedBox(height: 14),
                  if (_videos.state == VideosState.loading && _videos.videos.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(top: 60),
                      child: Center(child: CircularProgressIndicator(color: OrgColors.brandRed)),
                    )
                  else if (_videos.state == VideosState.failed)
                    _LoadFailed(
                      onRetry: () => _videos.load(force: true),
                      channel: channels.isEmpty ? null : channels.first,
                    )
                  else if (shown.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(top: 40),
                      child: Center(
                        child: Text('No videos yet.', style: TextStyle(color: OrgColors.muted)),
                      ),
                    )
                  else
                    for (final v in shown)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                        child: VideoCard(video: v, showChannel: channels.length > 1),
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

class _Header extends StatelessWidget {
  const _Header({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Container(
      decoration: const BoxDecoration(
        gradient: OrgColors.header,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(8, top + 4, 20, 22),
      child: Stack(
        children: [
          Positioned(
            right: -14,
            bottom: -26,
            child: Icon(Icons.smart_display_rounded, size: 150, color: Colors.white.withValues(alpha: 0.08)),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IconButton(
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
              ),
              Padding(
                padding: const EdgeInsets.only(left: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Videos',
                      style: TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w800, height: 1.2),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Latest videos from the party’s YouTube channels.',
                      style: TextStyle(color: Colors.white.withValues(alpha: 0.86), fontSize: 14, height: 1.4),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ChannelChip extends StatelessWidget {
  const _ChannelChip({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => onTap(),
        selectedColor: OrgColors.brandRed,
        backgroundColor: Colors.white,
        labelStyle: TextStyle(
          color: selected ? Colors.white : OrgColors.text,
          fontWeight: FontWeight.w600,
        ),
        side: BorderSide(color: selected ? OrgColors.brandRed : OrgColors.line),
        showCheckmark: false,
      ),
    );
  }
}

class _ChannelCard extends StatelessWidget {
  const _ChannelCard({required this.channel, required this.count});

  final YoutubeChannel channel;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      decoration: BoxDecoration(
        color: OrgColors.cardTop,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: OrgColors.line),
      ),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: const Color(0xFFFF0000),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 30),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                m.Text(
                  channel.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: OrgColors.text),
                ),
                const SizedBox(height: 2),
                m.Text(
                  channel.handle.isEmpty ? 'YouTube' : '@${channel.handle}',
                  style: const TextStyle(fontSize: 12.5, color: OrgColors.muted),
                ),
              ],
            ),
          ),
          FilledButton.tonal(
            onPressed: () => openLink(context, channel.url),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFFBE5E5),
              foregroundColor: OrgColors.brandRed,
              padding: const EdgeInsets.symmetric(horizontal: 14),
            ),
            child: const Text('Open channel', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }
}

class _LoadFailed extends StatelessWidget {
  const _LoadFailed({required this.onRetry, this.channel});

  final VoidCallback onRetry;
  final YoutubeChannel? channel;

  @override
  Widget build(BuildContext context) {
    final c = channel;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 40, 24, 0),
      child: Column(
        children: [
          const Icon(Icons.wifi_off_rounded, size: 42, color: OrgColors.muted),
          const SizedBox(height: 12),
          const Text(
            'Could not load the videos.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          const Text(
            'Check the internet connection and try again.',
            textAlign: TextAlign.center,
            style: TextStyle(color: OrgColors.muted),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            alignment: WrapAlignment.center,
            children: [
              FilledButton(
                onPressed: onRetry,
                style: FilledButton.styleFrom(backgroundColor: OrgColors.brandRed),
                child: const Text('Try again'),
              ),
              if (c != null)
                OutlinedButton(
                  onPressed: () => openLink(context, c.url),
                  child: const Text('Open YouTube'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// A video with its thumbnail; tapping opens it on YouTube.
class VideoCard extends StatelessWidget {
  const VideoCard({super.key, required this.video, this.showChannel = true, this.compact = false});

  final YoutubeVideo video;
  final bool showChannel;

  /// Smaller text for the Home strip.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: OrgColors.cardTop,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => openLink(context, video.url),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 16 / 9,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image.network(
                    video.thumbnail,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const ColoredBox(
                      color: Color(0xFF2B0303),
                      child: Icon(Icons.smart_display_rounded, color: Colors.white38, size: 40),
                    ),
                  ),
                  Center(
                    child: Container(
                      width: compact ? 42 : 54,
                      height: compact ? 30 : 38,
                      decoration: BoxDecoration(
                        color: const Color(0xE6FF0000),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(Icons.play_arrow_rounded, color: Colors.white, size: compact ? 24 : 30),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(12, compact ? 8 : 10, 12, compact ? 10 : 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // The title as YouTube has it; not run through translation.
                  m.Text(
                    video.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: compact ? 13 : 15,
                      fontWeight: FontWeight.w700,
                      height: 1.35,
                      color: OrgColors.text,
                    ),
                  ),
                  const SizedBox(height: 4),
                  m.Text(
                    _meta(video, withChannel: showChannel),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: compact ? 11 : 12.5, color: OrgColors.muted),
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

/// Latest videos in a sideways strip, for the Home tab.
class HomeVideosStrip extends StatefulWidget {
  const HomeVideosStrip({super.key});

  @override
  State<HomeVideosStrip> createState() => _HomeVideosStripState();
}

class _HomeVideosStripState extends State<HomeVideosStrip> {
  final _videos = PartyVideos.instance;

  @override
  void initState() {
    super.initState();
    _videos.load();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _videos,
      builder: (context, _) {
        final list = _videos.videos.take(8).toList();
        if (list.isEmpty) {
          final text = switch (_videos.state) {
            VideosState.failed => 'Could not load the videos.',
            VideosState.ready => 'No videos yet.',
            _ => '',
          };
          return SizedBox(
            height: 64,
            child: Center(
              child: Text(text, style: const TextStyle(color: Color(0xFF6E6565), fontSize: 12.5)),
            ),
          );
        }
        final showChannel = _videos.channels.length > 1;
        return SizedBox(
          height: 206,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 16.5),
            scrollDirection: Axis.horizontal,
            itemCount: list.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (context, i) => SizedBox(
              width: 230,
              child: VideoCard(video: list[i], showChannel: showChannel, compact: true),
            ),
          ),
        );
      },
    );
  }
}
