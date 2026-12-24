import 'package:flutter/foundation.dart';

import '../../backend/backend.dart';
import '../../home/public_content.dart' show pickLang;
import '../../l10n/l10n.dart';
import '../../organisation/utils/org_format.dart' show relativeDay;

// News & Media (Study): Malayalam news channels, their latest videos and
// headlines, and who is live now. The news-feed edge function fills the
// tables every 15 minutes; the app only reads them.

class NewsChannel {
  const NewsChannel({
    required this.id,
    required this.nameEn,
    required this.nameMl,
    required this.isParty,
    this.logoUrl,
    this.websiteUrl,
    this.youtubeChannelId,
    this.liveVideoId,
    this.liveTitle,
  });

  final String id;
  final String nameEn;
  final String nameMl;

  /// The party's own channels and paper (CPI(M) Keralam, Kairali News,
  /// Deshabhimani); the rest are the main Malayalam news channels.
  final bool isParty;
  final String? logoUrl;
  final String? websiteUrl;
  final String? youtubeChannelId;
  final String? liveVideoId;
  final String? liveTitle;

  String get name => pickLang(nameEn, nameMl);
  bool get isLive => liveVideoId != null && liveVideoId!.isNotEmpty;

  /// The live picture YouTube makes for a running stream.
  String? get liveThumbnail => isLive ? 'https://i.ytimg.com/vi/$liveVideoId/hqdefault_live.jpg' : null;

  String? get youtubeUrl => youtubeChannelId == null ? null : 'https://www.youtube.com/channel/$youtubeChannelId';

  factory NewsChannel.fromRow(Map<String, dynamic> r) => NewsChannel(
        id: '${r['id']}',
        nameEn: '${r['name']}',
        nameMl: '${r['name_ml'] ?? ''}',
        isParty: r['kind'] == 'party',
        logoUrl: r['logo_url'] as String?,
        websiteUrl: r['website_url'] as String?,
        youtubeChannelId: r['youtube_channel_id'] as String?,
        liveVideoId: r['live_video_id'] as String?,
        liveTitle: r['live_title'] as String?,
      );
}

class NewsItem {
  const NewsItem({
    required this.id,
    required this.channelId,
    required this.isVideo,
    required this.title,
    required this.url,
    required this.published,
    this.summary = '',
    this.imageUrl,
    this.videoId,
  });

  final int id;
  final String channelId;
  final bool isVideo;
  final String title;
  final String summary;
  final String url;
  final String? imageUrl;
  final String? videoId;
  final DateTime published;

  factory NewsItem.fromRow(Map<String, dynamic> r) => NewsItem(
        id: (r['id'] as num).toInt(),
        channelId: '${r['channel_id']}',
        isVideo: r['kind'] == 'video',
        title: '${r['title']}',
        summary: '${r['summary'] ?? ''}',
        url: '${r['url']}',
        imageUrl: r['image_url'] as String?,
        videoId: r['video_id'] as String?,
        published: DateTime.parse('${r['published_at']}').toLocal(),
      );
}

/// "Just now", "25 min ago", "3 h ago", then "Yesterday", "4 days ago".
String newsAgo(DateTime d) {
  final diff = DateTime.now().difference(d);
  if (diff.inMinutes < 2) return tr('Just now');
  if (diff.inMinutes < 60) return tr('${diff.inMinutes} min ago');
  if (diff.inHours < 24) return tr('${diff.inHours} h ago');
  return relativeDay(d);
}

class NewsFeed extends ChangeNotifier {
  NewsFeed._();

  static final NewsFeed instance = NewsFeed._();

  List<NewsChannel> channels = const [];
  List<NewsItem> items = const [];
  bool loading = false;
  bool failed = false;
  DateTime? _loadedAt;
  Future<void>? _running;

  bool get loaded => _loadedAt != null;

  NewsChannel? channel(String id) {
    for (final c in channels) {
      if (c.id == id) return c;
    }
    return null;
  }

  List<NewsChannel> get liveNow => [for (final c in channels) if (c.isLive) c];

  /// Channels with something to show (live, or at least one video or
  /// headline), in their set order: the party's own first.
  List<NewsChannel> get shown {
    final have = {for (final i in items) i.channelId};
    return [for (final c in channels) if (c.isLive || have.contains(c.id)) c];
  }

  List<NewsItem> videos([String? channelId]) =>
      [for (final i in items) if (i.isVideo && (channelId == null || i.channelId == channelId)) i];

  List<NewsItem> headlines([String? channelId]) =>
      [for (final i in items) if (!i.isVideo && (channelId == null || i.channelId == channelId)) i];

  /// Loads once; again when [force], or when it is more than five minutes old.
  Future<void> load({bool force = false}) {
    final fresh = _loadedAt != null && DateTime.now().difference(_loadedAt!) < const Duration(minutes: 5);
    if (!force && fresh) return Future.value();
    return _running ??= _load().whenComplete(() => _running = null);
  }

  Future<void> _load() async {
    loading = true;
    notifyListeners();
    try {
      final results = await Future.wait([
        Backend.db
            .from('news_channels')
            .select('id, name, name_ml, kind, logo_url, website_url, youtube_channel_id, live_video_id, live_title, sort_order')
            .order('sort_order', ascending: true),
        Backend.db
            .from('news_feed_items')
            .select('id, channel_id, kind, title, summary, url, image_url, video_id, published_at')
            .order('published_at', ascending: false)
            .limit(400),
      ]);
      channels = [for (final r in results[0]) NewsChannel.fromRow(r)];
      final known = {for (final c in channels) c.id};
      items = [for (final r in results[1]) if (known.contains(r['channel_id'])) NewsItem.fromRow(r)];
      _loadedAt = DateTime.now();
      failed = false;
    } catch (e) {
      debugPrint('news feed: $e');
      failed = channels.isEmpty;
    }
    loading = false;
    notifyListeners();
  }
}
