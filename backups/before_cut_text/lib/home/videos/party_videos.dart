import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../backend/backend.dart';
import '../public_content.dart' show pickLang;

// The party's YouTube channels and their latest videos. The list of
// channels lives in Supabase (youtube_channels); each channel's videos come
// from YouTube's public feed, which needs no key and gives the latest 15.

class YoutubeChannel {
  const YoutubeChannel({
    required this.channelId,
    required this.nameEn,
    this.nameMl = '',
    this.handle = '',
  });

  final String channelId;
  final String nameEn;
  final String nameMl;

  /// Without the @.
  final String handle;

  String get name => pickLang(nameEn, nameMl);

  String get url => handle.isNotEmpty
      ? 'https://www.youtube.com/@$handle'
      : 'https://www.youtube.com/channel/$channelId';

  String get feedUrl =>
      'https://www.youtube.com/feeds/videos.xml?channel_id=$channelId';
}

class YoutubeVideo {
  const YoutubeVideo({
    required this.id,
    required this.title,
    required this.published,
    required this.channel,
    this.views,
  });

  final String id;
  final String title;
  final DateTime published;
  final YoutubeChannel channel;
  final int? views;

  String get url => 'https://www.youtube.com/watch?v=$id';
  String get thumbnail => 'https://i.ytimg.com/vi/$id/hqdefault.jpg';
}

enum VideosState { idle, loading, ready, failed }

class PartyVideos extends ChangeNotifier {
  PartyVideos._();

  static final PartyVideos instance = PartyVideos._();

  /// Used when the channel list cannot be read.
  static const List<YoutubeChannel> _fallback = [
    YoutubeChannel(
      channelId: 'UC0r6rOR7ZjSY8ATlwrnaETw',
      nameEn: 'CPIM Keralam',
      nameMl: 'സി.പി.ഐ(എം) കേരളം',
      handle: 'CPIMKeralam',
    ),
  ];

  List<YoutubeChannel> channels = const [];
  List<YoutubeVideo> videos = const [];
  VideosState state = VideosState.idle;
  DateTime? _loadedAt;
  Future<void>? _running;

  /// Videos of one channel, newest first.
  List<YoutubeVideo> of(YoutubeChannel c) =>
      [for (final v in videos) if (v.channel.channelId == c.channelId) v];

  /// Loads once; again only when [force] or after 30 minutes.
  Future<void> load({bool force = false}) {
    final fresh = _loadedAt != null &&
        DateTime.now().difference(_loadedAt!) < const Duration(minutes: 30);
    if (!force && fresh && state == VideosState.ready) return Future.value();
    return _running ??= _load().whenComplete(() => _running = null);
  }

  Future<void> _load() async {
    state = VideosState.loading;
    notifyListeners();
    channels = await _readChannels();
    final results = await Future.wait([for (final c in channels) _readFeed(c)]);
    final all = [for (final list in results) ...?list]
      ..sort((a, b) => b.published.compareTo(a.published));
    final anyLoaded = results.any((r) => r != null);
    if (anyLoaded) {
      videos = all;
      _loadedAt = DateTime.now();
      state = VideosState.ready;
    } else {
      // Keep what was shown before, if anything.
      state = videos.isEmpty ? VideosState.failed : VideosState.ready;
    }
    notifyListeners();
  }

  Future<List<YoutubeChannel>> _readChannels() async {
    try {
      final rows = await Backend.db
          .from('youtube_channels')
          .select('name, name_ml, channel_id, handle')
          .order('sort_order', ascending: true);
      final list = [
        for (final r in rows)
          YoutubeChannel(
            channelId: '${r['channel_id']}',
            nameEn: '${r['name']}',
            nameMl: '${r['name_ml'] ?? ''}',
            handle: '${r['handle'] ?? ''}',
          ),
      ];
      return list.isEmpty ? _fallback : list;
    } catch (e) {
      debugPrint('youtube_channels: $e');
      return _fallback;
    }
  }

  /// Null when the feed could not be read.
  Future<List<YoutubeVideo>?> _readFeed(YoutubeChannel c) async {
    try {
      final res = await http
          .get(Uri.parse(c.feedUrl))
          .timeout(const Duration(seconds: 12));
      if (res.statusCode != 200) {
        debugPrint('YouTube feed ${c.channelId}: HTTP ${res.statusCode}');
        return null;
      }
      return parseYoutubeFeed(res.body, c);
    } catch (e) {
      debugPrint('YouTube feed ${c.channelId}: $e');
      return null;
    }
  }
}

final RegExp _entryRe = RegExp(r'<entry>(.*?)</entry>', dotAll: true);
final RegExp _idRe = RegExp(r'<yt:videoId>([^<]+)</yt:videoId>');
final RegExp _titleRe = RegExp(r'<title>(.*?)</title>', dotAll: true);
final RegExp _publishedRe = RegExp(r'<published>([^<]+)</published>');
final RegExp _viewsRe = RegExp(r'<media:statistics[^>]*views="(\d+)"');

/// Reads the entries of a YouTube channel's Atom feed.
@visibleForTesting
List<YoutubeVideo> parseYoutubeFeed(String xml, YoutubeChannel channel) {
  final out = <YoutubeVideo>[];
  for (final m in _entryRe.allMatches(xml)) {
    final e = m.group(1)!;
    final id = _idRe.firstMatch(e)?.group(1)?.trim();
    final title = _titleRe.firstMatch(e)?.group(1);
    final published = DateTime.tryParse(_publishedRe.firstMatch(e)?.group(1) ?? '');
    if (id == null || title == null || published == null) continue;
    out.add(YoutubeVideo(
      id: id,
      title: _unescape(title.trim()),
      published: published.toLocal(),
      channel: channel,
      views: int.tryParse(_viewsRe.firstMatch(e)?.group(1) ?? ''),
    ));
  }
  return out;
}

String _unescape(String s) => s
    .replaceAll('&quot;', '"')
    .replaceAll('&#39;', "'")
    .replaceAll('&apos;', "'")
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAllMapped(RegExp(r'&#(\d+);'), (m) => String.fromCharCode(int.parse(m.group(1)!)))
    .replaceAll('&amp;', '&');
