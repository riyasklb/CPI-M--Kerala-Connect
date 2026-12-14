import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../backend/backend.dart';
import '../l10n/l10n.dart';
import '../organisation/widgets/top_toast.dart';

// Media Centre (concept note, Phase 1). The database decides who sees what:
// a post reaches the posting committee and every unit below it.
//
// Flow 1  Today's posts: open and share with one tap.
// Flow 2  + Post: photo → caption → Send, 5 minutes to undo.
// Flow 3  Notifications (sent by the database: State posts at once, the
//         rest in the 8 am and 6 pm digests, nothing 10 pm – 7 am).
// Flow 4  Posts in my area: remove with a reason; the State team shares a
//         good post to all Kerala.
// Flow 5  Reach: opened and shared, unit by unit; names only for a branch
//         secretary's own branch.
// Flow 6  Older posts (after 30 days, Manglish search) and the party's
//         official accounts.

enum MediaKind { poster, video, link, notice }

MediaKind _kind(String? s) => switch (s) {
      'video' => MediaKind.video,
      'link' => MediaKind.link,
      'notice' => MediaKind.notice,
      _ => MediaKind.poster,
    };

/// Where a member chose to share. `social` is Facebook or Instagram (square).
enum ShareChannel { whatsapp, status, social, other }

String _channelName(ShareChannel c) => switch (c) {
      ShareChannel.whatsapp => 'whatsapp',
      ShareChannel.status => 'status',
      ShareChannel.social => 'facebook',
      ShareChannel.other => 'other',
    };

class MediaPost {
  const MediaPost({
    required this.id,
    required this.unitId,
    required this.unitName,
    required this.unitLevel,
    required this.kind,
    required this.caption,
    this.imageBucket = 'media-posts',
    this.imagePath,
    this.videoPath,
    this.videoUrl,
    this.authorName,
    required this.publishAt,
    this.isPending = false,
    this.isMine = false,
    this.allKerala = false,
    this.opened = false,
    this.shared = false,
    this.canManage = false,
    this.members = 0,
    this.openedCount = 0,
    this.sharedCount = 0,
  });

  factory MediaPost.fromRow(Map<String, dynamic> r) => MediaPost(
        id: '${r['id']}',
        unitId: '${r['unit_id']}',
        unitName: '${r['unit_name'] ?? ''}',
        unitLevel: '${r['unit_level'] ?? 'state'}',
        kind: _kind(r['kind'] as String?),
        caption: '${r['caption'] ?? ''}',
        imageBucket: '${r['image_bucket'] ?? 'media-posts'}',
        imagePath: r['image_path'] as String?,
        videoPath: r['video_path'] as String?,
        videoUrl: r['video_url'] as String?,
        authorName: r['author_name'] as String?,
        publishAt: DateTime.tryParse('${r['publish_at']}')?.toLocal() ?? DateTime.now(),
        isPending: r['is_pending'] == true,
        isMine: r['is_mine'] == true,
        allKerala: r['all_kerala'] == true,
        opened: r['opened'] == true,
        shared: r['shared'] == true,
        canManage: r['can_manage'] == true,
        members: (r['members'] as num?)?.toInt() ?? 0,
        openedCount: (r['opened'] is num) ? (r['opened'] as num).toInt() : 0,
        sharedCount: (r['shared'] is num) ? (r['shared'] as num).toInt() : 0,
      );

  final String id;
  final String unitId;
  final String unitName;
  final String unitLevel;
  final MediaKind kind;
  final String caption;
  final String imageBucket;
  final String? imagePath;
  final String? videoPath;
  final String? videoUrl;
  final String? authorName;
  final DateTime publishAt;
  final bool isPending;
  final bool isMine;
  final bool allKerala;

  /// This member opened / shared it.
  final bool opened;
  final bool shared;

  /// In the viewer's own tree: they may remove it.
  final bool canManage;

  /// Posts in my area: how many it went to, opened it, shared it.
  final int members;
  final int openedCount;
  final int sharedCount;

  MediaPost copyWith({bool? opened, bool? shared}) => MediaPost(
        id: id,
        unitId: unitId,
        unitName: unitName,
        unitLevel: unitLevel,
        kind: kind,
        caption: caption,
        imageBucket: imageBucket,
        imagePath: imagePath,
        videoPath: videoPath,
        videoUrl: videoUrl,
        authorName: authorName,
        publishAt: publishAt,
        isPending: isPending,
        isMine: isMine,
        allKerala: allKerala,
        opened: opened ?? this.opened,
        shared: shared ?? this.shared,
        canManage: canManage,
        members: members,
        openedCount: openedCount,
        sharedCount: sharedCount,
      );

  bool get isLive => !isPending;
  bool get isVideo => kind == MediaKind.video || kind == MediaKind.link;

  String? get imageUrl => imagePath == null ? null : Backend.db.storage.from(imageBucket).getPublicUrl(imagePath!);
  String? get videoFileUrl => videoPath == null ? null : Backend.db.storage.from('media-posts').getPublicUrl(videoPath!);

  /// A picture for the card: the poster, the video's cover, or YouTube's own.
  String? get pictureUrl {
    if (imageUrl != null) return imageUrl;
    final id = mediaYoutubeId(videoUrl);
    return id == null ? null : 'https://i.ytimg.com/vi/$id/hqdefault.jpg';
  }

  /// What plays when the picture is tapped.
  String? get watchUrl => videoUrl ?? videoFileUrl;

  /// Caption, plus the link for a YouTube or other video link.
  String get shareText => [
        if (caption.trim().isNotEmpty) caption.trim(),
        if (kind == MediaKind.link && videoUrl != null) videoUrl!,
      ].join('\n\n');

  bool get isToday {
    final now = DateTime.now();
    return publishAt.year == now.year && publishAt.month == now.month && publishAt.day == now.day;
  }

  int get sharedPercent => members == 0 ? 0 : (sharedCount * 100 / members).round();
}

final RegExp _ytId = RegExp(r'(?:youtu\.be/|[?&]v=|/shorts/|/live/|/embed/)([A-Za-z0-9_-]{11})');

String? mediaYoutubeId(String? url) => url == null ? null : _ytId.firstMatch(url)?.group(1);

/// A committee this member can post for.
class MediaPostUnit {
  const MediaPostUnit({required this.id, required this.name, required this.level, this.asAdmin = false});

  final String id;
  final String name;
  final String level;

  /// Posting as a media admin rather than as the secretary.
  final bool asAdmin;
}

/// Who a post from a committee reaches.
class MediaAudience {
  const MediaAudience({
    required this.unitName,
    required this.level,
    this.districts = 0,
    this.areas = 0,
    this.locals = 0,
    this.branches = 0,
    this.members = 0,
  });

  factory MediaAudience.fromJson(Map<String, dynamic> j) => MediaAudience(
        unitName: '${j['unit_name'] ?? ''}',
        level: '${j['level'] ?? ''}',
        districts: (j['districts'] as num?)?.toInt() ?? 0,
        areas: (j['areas'] as num?)?.toInt() ?? 0,
        locals: (j['locals'] as num?)?.toInt() ?? 0,
        branches: (j['branches'] as num?)?.toInt() ?? 0,
        members: (j['members'] as num?)?.toInt() ?? 0,
      );

  final String unitName;
  final String level;
  final int districts;
  final int areas;
  final int locals;
  final int branches;
  final int members;

  bool get isState => level == 'state';
}

/// One row of Reach: a unit and how its members responded.
class ReachRow {
  const ReachRow({
    required this.unitId,
    required this.unitName,
    required this.level,
    required this.members,
    required this.opened,
    required this.shared,
  });

  factory ReachRow.fromJson(Map<String, dynamic> j) => ReachRow(
        unitId: '${j['unit_id']}',
        unitName: '${j['unit_name'] ?? ''}',
        level: '${j['level'] ?? ''}',
        members: (j['members'] as num?)?.toInt() ?? 0,
        opened: (j['opened'] as num?)?.toInt() ?? 0,
        shared: (j['shared'] as num?)?.toInt() ?? 0,
      );

  final String unitId;
  final String unitName;
  final String level;
  final int members;
  final int opened;
  final int shared;

  int get openedPercent => members == 0 ? 0 : (opened * 100 / members).round();
  int get sharedPercent => members == 0 ? 0 : (shared * 100 / members).round();
}

class ReachName {
  const ReachName({required this.name, required this.status, required this.hasApp});
  final String name;

  /// 'shared', 'opened' or 'none'.
  final String status;
  final bool hasApp;
}

class Reach {
  const Reach({required this.total, required this.withApp, required this.children, this.names});

  factory Reach.fromJson(Map<String, dynamic> j) => Reach(
        total: ReachRow.fromJson(j),
        withApp: (j['with_app'] as num?)?.toInt() ?? 0,
        children: [for (final c in (j['children'] as List? ?? const [])) ReachRow.fromJson(Map<String, dynamic>.from(c as Map))],
        names: j['names'] == null
            ? null
            : [
                for (final n in j['names'] as List)
                  ReachName(
                    name: '${(n as Map)['name']}',
                    status: '${n['status']}',
                    hasApp: n['has_app'] == true,
                  ),
              ],
      );

  final ReachRow total;
  final int withApp;
  final List<ReachRow> children;

  /// Only for a branch secretary looking at their own branch.
  final List<ReachName>? names;
}

class MediaAdmin {
  const MediaAdmin({required this.id, required this.memberId, required this.unitId, required this.since});

  final String id;
  final String memberId;
  final String unitId;
  final DateTime since;
}

/// An official account of the party (a link, never a password).
class MediaAccount {
  const MediaAccount({required this.id, required this.unitId, required this.platform, required this.url, this.label = ''});

  final String id;
  final String unitId;
  final String platform;
  final String url;
  final String label;
}

/// A message from the database the member should see as it is.
class MediaError implements Exception {
  const MediaError(this.message);
  final String message;
  @override
  String toString() => message;
}

class MediaStore extends ChangeNotifier {
  MediaStore._();

  static final MediaStore instance = MediaStore._();

  List<MediaPost> posts = const [];
  List<MediaPostUnit> postUnits = const [];
  bool loading = false;
  bool loaded = false;
  bool failed = false;

  /// Secretaries (any level) and media admins.
  bool get canPost => postUnits.isNotEmpty;

  /// The State secretary or a State media admin.
  bool get isStateTeam => postUnits.any((u) => u.level == 'state');

  /// State and district teams keep the official accounts.
  List<MediaPostUnit> get accountUnits => [for (final u in postUnits) if (u.level == 'state' || u.level == 'district') u];

  /// On logout: nothing of this member's stays on the phone.
  void clear() {
    posts = const [];
    postUnits = const [];
    loaded = false;
    failed = false;
    _bytes.clear();
    notifyListeners();
  }

  List<MediaPost> get live => [for (final p in posts) if (p.isLive) p];
  List<MediaPost> get pending => [for (final p in posts) if (p.isPending) p];
  int get toShare => live.where((p) => !p.shared).length;
  int get sharedCount => live.where((p) => p.shared).length;

  Future<T> _guard<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on PostgrestException catch (e) {
      debugPrint('media: ${e.code} ${e.message}');
      throw MediaError(e.code == 'P0001' ? e.message : 'Check the internet connection and try again.');
    } on StorageException catch (e) {
      debugPrint('media storage: ${e.statusCode} ${e.message}');
      throw MediaError(e.message.contains('size')
          ? 'The file is too big. Videos can be up to 50 MB; share longer ones as a YouTube link.'
          : 'The file could not be uploaded. Check the internet connection and try again.');
    }
  }

  Future<void> load() async {
    if (loading || !Backend.hasSession) return;
    loading = true;
    notifyListeners();
    try {
      final results = await Future.wait([
        Backend.db.rpc('media_feed'),
        Backend.db.rpc('my_media_post_units'),
      ]);
      posts = [for (final r in results[0] as List) MediaPost.fromRow(Map<String, dynamic>.from(r as Map))];
      postUnits = [
        for (final r in results[1] as List)
          MediaPostUnit(
            id: '${r['unit_id']}',
            name: '${r['unit_name']}',
            level: '${r['unit_level']}',
            asAdmin: r['as_admin'] == true,
          ),
      ];
      failed = false;
      loaded = true;
    } catch (e) {
      debugPrint('media feed: $e');
      failed = !loaded;
    }
    loading = false;
    notifyListeners();
    unawaited(_markOpened());
  }

  /// The member has seen these posts in the feed.
  Future<void> _markOpened() async {
    final ids = [for (final p in live) if (!p.opened) p.id];
    if (ids.isEmpty) return;
    posts = [for (final p in posts) ids.contains(p.id) ? p.copyWith(opened: true) : p];
    try {
      await Backend.db.rpc('media_record', params: {'p_ids': ids, 'p_kind': 'opened'});
    } catch (e) {
      debugPrint('media opened: $e');
    }
  }

  Future<void> _markShared(MediaPost post, ShareChannel channel) async {
    posts = [for (final p in posts) p.id == post.id ? p.copyWith(shared: true, opened: true) : p];
    notifyListeners();
    try {
      await Backend.db.rpc('media_record', params: {
        'p_ids': [post.id],
        'p_kind': 'shared',
        'p_channel': _channelName(channel),
      });
    } catch (e) {
      debugPrint('media shared: $e');
    }
  }

  // ------------------------------------------------------------ posting

  Future<MediaAudience> audience(String unitId) => _guard(() async {
        final j = await Backend.db.rpc('media_audience', params: {'p_unit': unitId});
        return MediaAudience.fromJson(Map<String, dynamic>.from(j as Map));
      });

  /// Uploads the file (if any) and creates the post. It goes live 5 minutes
  /// later, or at [publishAt]. Returns the new post's id.
  Future<String> create({
    required String unitId,
    required MediaKind kind,
    required String caption,
    Uint8List? imageBytes,
    String? imageExt,
    Uint8List? videoBytes,
    String? videoExt,
    String? videoUrl,
    DateTime? publishAt,
  }) =>
      _guard(() async {
        final bucket = Backend.db.storage.from('media-posts');
        String? imagePath;
        String? videoPath;
        if (imageBytes != null) {
          final ext = imageExt ?? 'jpg';
          imagePath = '$unitId/${const Uuid().v4()}.$ext';
          await bucket.uploadBinary(imagePath, imageBytes,
              fileOptions: FileOptions(contentType: ext == 'png' ? 'image/png' : 'image/jpeg', upsert: false));
        }
        if (videoBytes != null) {
          final ext = (videoExt ?? 'mp4').toLowerCase();
          videoPath = '$unitId/${const Uuid().v4()}.$ext';
          await bucket.uploadBinary(videoPath, videoBytes,
              fileOptions: FileOptions(contentType: ext == 'mov' ? 'video/quicktime' : 'video/mp4', upsert: false));
        }
        final id = await Backend.db.rpc('create_media_post', params: {
          'p_unit': unitId,
          'p_kind': kind.name,
          'p_caption': caption,
          'p_image_path': imagePath,
          'p_video_path': videoPath,
          'p_video_url': videoUrl,
          'p_publish_at': publishAt?.toUtc().toIso8601String(),
        });
        unawaited(load());
        return '$id';
      });

  /// Undo before the post goes live.
  Future<void> cancel(String id) => _guard(() async {
        await Backend.db.rpc('cancel_media_post', params: {'p_id': id});
        posts = [for (final p in posts) if (p.id != id) p];
        notifyListeners();
        unawaited(load());
      });

  // ---------------------------------------------------- flow 4 and flow 5

  Future<List<MediaPost>> areaPosts() => _guard(() async {
        final rows = await Backend.db.rpc('media_area_posts') as List;
        // Every post here is in the viewer's tree, so they may remove it.
        return [for (final r in rows) MediaPost.fromRow({...Map<String, dynamic>.from(r as Map), 'can_manage': true})];
      });

  Future<void> remove(String id, String reason) => _guard(() async {
        await Backend.db.rpc('remove_media_post', params: {'p_id': id, 'p_reason': reason});
        posts = [for (final p in posts) if (p.id != id) p];
        notifyListeners();
      });

  Future<void> shareToAllKerala(String id) => _guard(() async {
        await Backend.db.rpc('share_media_all_kerala', params: {'p_id': id});
        unawaited(load());
      });

  Future<Reach> reach(String postId, {String? unitId}) => _guard(() async {
        final j = await Backend.db.rpc('media_reach', params: {'p_post': postId, 'p_unit': unitId});
        return Reach.fromJson(Map<String, dynamic>.from(j as Map));
      });

  // ---------------------------------------------------------------- flow 6

  Future<List<MediaPost>> archive({String? query, String? kind}) => _guard(() async {
        final rows = await Backend.db.rpc('media_archive', params: {
          'p_query': (query ?? '').trim().isEmpty ? null : query!.trim(),
          'p_kind': kind,
        }) as List;
        return [for (final r in rows) MediaPost.fromRow(Map<String, dynamic>.from(r as Map))];
      });

  Future<List<MediaAccount>> accounts() => _guard(() async {
        final rows = await Backend.db
            .from('media_accounts')
            .select('id, unit_id, platform, url, label')
            .order('created_at');
        return [
          for (final r in rows)
            MediaAccount(
              id: '${r['id']}',
              unitId: '${r['unit_id']}',
              platform: '${r['platform']}',
              url: '${r['url']}',
              label: '${r['label'] ?? ''}',
            ),
        ];
      });

  Future<void> addAccount(String unitId, String platform, String url, String label) => _guard(() async {
        await Backend.db.rpc('add_media_account',
            params: {'p_unit': unitId, 'p_platform': platform, 'p_url': url, 'p_label': label});
      });

  Future<void> removeAccount(String id) => _guard(() async {
        await Backend.db.rpc('remove_media_account', params: {'p_id': id});
      });

  // ------------------------------------------------------------ admins

  Future<List<MediaAdmin>> admins() => _guard(() async {
        final rows = await Backend.db
            .from('media_admins')
            .select('id, member_id, unit_id, created_at')
            .isFilter('revoked_at', null)
            .order('created_at', ascending: false);
        return [
          for (final r in rows)
            MediaAdmin(
              id: '${r['id']}',
              memberId: '${r['member_id']}',
              unitId: '${r['unit_id']}',
              since: DateTime.tryParse('${r['created_at']}')?.toLocal() ?? DateTime.now(),
            ),
        ];
      });

  Future<void> appointAdmin(String memberId, String unitId) => _guard(() async {
        await Backend.db.rpc('appoint_media_admin', params: {'p_member': memberId, 'p_unit': unitId});
      });

  Future<void> removeAdmin(String id) => _guard(() async {
        await Backend.db.rpc('remove_media_admin', params: {'p_id': id});
      });

  // ---------------------------------------------------------------- share

  final Map<String, Uint8List> _bytes = {};

  Future<Uint8List> _download(String url) async {
    final hit = _bytes[url];
    if (hit != null) return hit;
    final res = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 60));
    if (res.statusCode != 200) throw StateError('HTTP ${res.statusCode}');
    if (_bytes.length > 12) _bytes.clear();
    return _bytes[url] = res.bodyBytes;
  }

  /// Shares [post] through the phone's share sheet in the right size for
  /// [channel], with the caption copied for pasting. Counts as shared unless
  /// the member closes the sheet without choosing an app.
  Future<void> share(BuildContext context, MediaPost post, ShareChannel channel) async {
    final box = context.findRenderObject() as RenderBox?;
    final origin = box == null ? null : box.localToGlobal(Offset.zero) & box.size;
    final text = post.shareText;
    if (text.isNotEmpty) await Clipboard.setData(ClipboardData(text: text));
    try {
      final files = <XFile>[];
      if (post.kind == MediaKind.poster && post.imageUrl != null) {
        final raw = await _download(post.imageUrl!);
        final bytes = switch (channel) {
          ShareChannel.status => await reshape(raw, 1080, 1920),
          ShareChannel.social => await reshape(raw, 1080, 1080),
          _ => raw,
        };
        final png = !identical(bytes, raw) || post.imagePath!.toLowerCase().endsWith('.png');
        files.add(XFile.fromData(bytes,
            mimeType: png ? 'image/png' : 'image/jpeg', name: png ? 'cpim-poster.png' : 'cpim-poster.jpg'));
      } else if (post.kind == MediaKind.video && post.videoFileUrl != null) {
        showTopToast('Getting the video ready…', kind: ToastKind.info, icon: Icons.downloading_rounded);
        final bytes = await _download(post.videoFileUrl!);
        final mov = post.videoPath!.toLowerCase().endsWith('.mov');
        files.add(XFile.fromData(bytes,
            mimeType: mov ? 'video/quicktime' : 'video/mp4', name: mov ? 'cpim-video.mov' : 'cpim-video.mp4'));
      }
      final result = await SharePlus.instance.share(ShareParams(
        files: files.isEmpty ? null : files,
        text: text.isEmpty ? null : text,
        sharePositionOrigin: origin,
      ));
      if (result.status != ShareResultStatus.dismissed) await _markShared(post, channel);
      if (text.isNotEmpty) {
        showTopToast('If the caption does not appear, just paste it.',
            title: 'Caption copied', kind: ToastKind.info, icon: Icons.copy_rounded);
      }
    } catch (e) {
      debugPrint('media share: $e');
      showTopToast('Check the internet connection and try again.', title: 'Could not share', kind: ToastKind.error);
    }
  }
}

/// [src] as a [w] x [h] PNG: the whole poster in the middle, the rest filled
/// with a blurred, darkened copy of it. A poster already that shape is
/// returned as it is. (A red band with the emblem is the other option the
/// concept note allows; it needs the party's logo and colours.)
Future<Uint8List> reshape(Uint8List src, int w, int h) async {
  final codec = await ui.instantiateImageCodec(src);
  final img = (await codec.getNextFrame()).image;
  final iw = img.width.toDouble();
  final ih = img.height.toDouble();
  if (((iw / ih) - (w / h)).abs() < 0.03) return src;

  final full = Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble());
  final whole = Rect.fromLTWH(0, 0, iw, ih);
  final rec = ui.PictureRecorder();
  final c = Canvas(rec, full);

  c.drawRect(full, Paint()..color = const Color(0xFF1C0F0D));
  final cover = math.max(w / iw, h / ih);
  c.saveLayer(full, Paint()..imageFilter = ui.ImageFilter.blur(sigmaX: 36, sigmaY: 36, tileMode: TileMode.mirror));
  c.drawImageRect(img, whole, Rect.fromCenter(center: full.center, width: iw * cover, height: ih * cover),
      Paint()..filterQuality = FilterQuality.low);
  c.restore();
  c.drawRect(full, Paint()..color = const Color(0x40000000));

  final margin = w * 0.04;
  final fit = math.min((w - 2 * margin) / iw, (h - 2 * margin) / ih);
  final fg = Rect.fromCenter(center: full.center, width: iw * fit, height: ih * fit);
  c.drawRRect(RRect.fromRectAndRadius(fg.shift(const Offset(0, 6)), const Radius.circular(10)),
      Paint()
        ..color = const Color(0x66000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18));
  c.save();
  c.clipRRect(RRect.fromRectAndRadius(fg, const Radius.circular(10)));
  c.drawImageRect(img, whole, fg, Paint()..filterQuality = FilterQuality.high);
  c.restore();

  final out = await rec.endRecording().toImage(w, h);
  final data = await out.toByteData(format: ui.ImageByteFormat.png);
  img.dispose();
  out.dispose();
  return data!.buffer.asUint8List();
}

String levelLabel(String level) => switch (level) {
      'state' => 'State',
      'district' => 'District',
      'area' => 'Area',
      'local' => 'Local',
      _ => 'Branch',
    };

Color levelColor(String level) => switch (level) {
      'state' => const Color(0xFFB3121B),
      'district' => const Color(0xFFA0661A),
      'area' => const Color(0xFF2F5F7E),
      'local' => const Color(0xFF2E7D5B),
      _ => const Color(0xFF6B3FA0),
    };

/// Members are told this once, as the concept note asks.
String get shareTrackingNote =>
    tr('Your branch secretary can see whether you shared. Others see totals only.');
