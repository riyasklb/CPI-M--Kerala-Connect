import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../backend/backend.dart';
import '../home/page_bar.dart';
import '../home/party_style.dart';
import '../home/visitor/visitor_widgets.dart' show openLink;
import '../l10n/l10n.dart';
import '../media/media_store.dart' show ShareChannel, mediaYoutubeId, reshape;
import '../organisation/org_ui.dart';
import '../organisation/utils/org_format.dart';
import '../organisation/widgets/member_manage.dart' show runMemberAction;
import '../organisation/widgets/top_toast.dart';
import 'mass_org_look.dart';
import 'mass_org_store.dart';

// DYFI / SFI Media, the same way as the party's Media Centre:
//
//  * The secretary or president of any committee, or a media admin they
//    name, posts a poster, a YouTube link or a notice.
//  * It goes to that committee and everything below it, in the same
//    organisation, and everyone there is told.
//  * Members share with one tap (WhatsApp, Status 9:16, Facebook /
//    Instagram 1:1, other apps). Opened and shared are counted.
//  * Office-bearers read Reach down the tree; names only for a unit, to its
//    own office-bearers and the committee just above (the members rule).
//  * The poster can undo for 5 minutes; a committee above can remove a post
//    with a reason.

const Color _whatsapp = Color(0xFF1FAF55);
const String _bucket = 'mass-org-media';

enum MoPostKind { poster, link, notice }

MoPostKind _kind(String? s) => switch (s) {
      'link' => MoPostKind.link,
      'notice' => MoPostKind.notice,
      _ => MoPostKind.poster,
    };

String _channel(ShareChannel c) => switch (c) {
      ShareChannel.whatsapp => 'whatsapp',
      ShareChannel.status => 'status',
      ShareChannel.social => 'facebook',
      ShareChannel.other => 'other',
    };

int _int(dynamic v) => (v as num?)?.toInt() ?? 0;

// ------------------------------------------------------------------ data

class MoPost {
  MoPost.fromRow(Map<String, dynamic> r)
      : id = '${r['id']}',
        orgId = '${r['org_id']}',
        unitId = '${r['unit_id']}',
        unitName = '${r['unit_name'] ?? ''}',
        levelKey = '${r['level_key'] ?? ''}',
        kind = _kind(r['kind'] as String?),
        caption = '${r['caption'] ?? ''}',
        imagePath = r['image_path'] as String?,
        videoUrl = r['video_url'] as String?,
        authorName = r['author_name'] as String?,
        createdAt = DateTime.tryParse('${r['created_at']}')?.toLocal() ?? DateTime.now(),
        isMine = r['is_mine'] == true,
        opened = r['opened'] == true,
        shared = r['shared'] == true,
        canManage = r['can_manage'] == true || r['is_mine'] == true,
        people = _int(r['people']),
        openedCount = r['opened'] is num ? _int(r['opened']) : 0,
        sharedCount = r['shared'] is num ? _int(r['shared']) : 0;

  final String id;
  final String orgId;
  final String unitId;
  final String unitName;
  final String levelKey;
  final MoPostKind kind;
  final String caption;
  final String? imagePath;
  final String? videoUrl;
  final String? authorName;
  final DateTime createdAt;
  final bool isMine;
  bool opened;
  bool shared;
  final bool canManage;

  /// Posts in my area: how many it went to, opened, shared.
  final int people;
  final int openedCount;
  final int sharedCount;

  String? get imageUrl => imagePath == null ? null : Backend.db.storage.from(_bucket).getPublicUrl(imagePath!);

  String? get pictureUrl {
    if (imageUrl != null) return imageUrl;
    final id = mediaYoutubeId(videoUrl);
    return id == null ? null : 'https://i.ytimg.com/vi/$id/hqdefault.jpg';
  }

  bool get isVideo => kind == MoPostKind.link;

  String get shareText => [
        if (caption.trim().isNotEmpty) caption.trim(),
        if (kind == MoPostKind.link && videoUrl != null) videoUrl!,
      ].join('\n\n');

  bool get canUndo => isMine && DateTime.now().difference(createdAt) < const Duration(minutes: 5);

  int get sharedPercent => people == 0 ? 0 : (sharedCount * 100 / people).round();

  String get levelLabel {
    final store = MassOrgStore.instance;
    if (store.hasUnit(unitId)) {
      final name = store.levelName(store.unit(unitId));
      if (name.isNotEmpty) return name;
    }
    return levelKey.isEmpty ? '' : levelKey[0].toUpperCase() + levelKey.substring(1);
  }
}

class MoPostUnit {
  MoPostUnit.fromRow(Map<String, dynamic> r)
      : id = '${r['unit_id']}',
        name = '${r['unit_name'] ?? ''}',
        levelKey = '${r['level_key'] ?? ''}',
        orgId = '${r['org_id']}',
        asAdmin = r['as_admin'] == true,
        people = _int(r['people']);

  final String id;
  final String name;
  final String levelKey;
  final String orgId;
  final bool asAdmin;
  final int people;
}

class MoReachRow {
  MoReachRow.fromRow(Map<String, dynamic> r)
      : unitId = '${r['unit_id']}',
        unitName = '${r['unit_name'] ?? ''}',
        levelKey = '${r['level_key'] ?? ''}',
        people = _int(r['people']),
        withApp = _int(r['with_app']),
        opened = _int(r['opened']),
        shared = _int(r['shared']),
        shares = _int(r['shares']),
        ownPosts = _int(r['own_posts']);

  final String unitId;
  final String unitName;
  final String levelKey;
  final int people;
  final int withApp;
  final int opened;
  final int shared;
  final int shares;
  final int ownPosts;

  int get sharedPercent => people == 0 ? 0 : (shared * 100 / people).round();
  int get openedPercent => people == 0 ? 0 : (opened * 100 / people).round();
}

class MoReachName {
  MoReachName.fromRow(Map<String, dynamic> r)
      : name = '${r['name'] ?? ''}',
        role = '${r['role'] ?? 'member'}',
        status = '${r['status'] ?? 'none'}',
        hasApp = r['has_app'] == true;

  final String name;
  final String role;
  final String status;
  final bool hasApp;
}

/// Reach of one post in one committee, or sharing in one committee over a
/// period (the Reports page).
class MoReach {
  MoReach.fromJson(Map<String, dynamic> j)
      : total = MoReachRow.fromRow(j),
        canGoUp = j['can_go_up'] == true,
        parentId = j['parent_id'] as String?,
        postsIn = _int(j['posts_in']),
        children = [for (final c in (j['children'] as List? ?? const [])) MoReachRow.fromRow(Map<String, dynamic>.from(c as Map))],
        names = j['names'] is List
            ? [for (final n in j['names'] as List) MoReachName.fromRow(Map<String, dynamic>.from(n as Map))]
            : null;

  final MoReachRow total;
  final bool canGoUp;
  final String? parentId;
  final int postsIn;
  final List<MoReachRow> children;
  final List<MoReachName>? names;
}

class MoMediaAdmin {
  MoMediaAdmin.fromRow(Map<String, dynamic> r)
      : id = '${r['id']}',
        personId = '${r['person_id']}',
        name = '${r['full_name'] ?? ''}',
        role = '${r['unit_role'] ?? 'member'}',
        givenAt = DateTime.tryParse('${r['given_at']}')?.toLocal(),
        givenBy = r['given_by_name'] as String?;

  final String id;
  final String personId;
  final String name;
  final String role;
  final DateTime? givenAt;
  final String? givenBy;
}

class MoMedia extends ChangeNotifier {
  MoMedia._();
  static final MoMedia instance = MoMedia._();

  SupabaseClient get _db => Backend.db;

  List<MoPost> _posts = const [];
  List<MoPostUnit> _units = const [];
  bool loaded = false;
  bool loading = false;
  final Set<String> _openedSent = {};

  List<MoPost> feed(String orgId) => [for (final p in _posts) if (p.orgId == orgId) p];
  List<MoPost> toShare(String orgId) => [for (final p in feed(orgId)) if (!p.shared) p];
  List<MoPostUnit> postUnits(String orgId) => [for (final u in _units) if (u.orgId == orgId) u];
  bool canPost(String orgId) => postUnits(orgId).isNotEmpty;

  /// Secretary or president of [unitId] or the committee above: names
  /// media admins there.
  bool canNameAdmins(String unitId) {
    final store = MassOrgStore.instance;
    if (!store.hasUnit(unitId)) return false;
    final u = store.unit(unitId);
    return store.myRoles.any((r) =>
        (r.kind == MoRoleKind.secretary || r.kind == MoRoleKind.president) &&
        (r.unitId == u.id || r.unitId == u.parentId));
  }

  void clear() {
    _posts = const [];
    _units = const [];
    _openedSent.clear();
    loaded = false;
    notifyListeners();
  }

  Future<void> load() async {
    if (loading) return;
    loading = true;
    try {
      final r = await Future.wait([
        _db.rpc('mo_posts', params: {'p_days': 30}),
        _db.rpc('mo_my_post_units'),
      ]);
      _posts = [for (final x in r[0] as List) MoPost.fromRow(Map<String, dynamic>.from(x as Map))];
      _units = [for (final x in r[1] as List) MoPostUnit.fromRow(Map<String, dynamic>.from(x as Map))];
      loaded = true;
    } catch (e) {
      debugPrint('DYFI / SFI media: $e');
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<T> _guard<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on PostgrestException catch (e) {
      throw MemberActionError(e.code == 'P0001' ? e.message : 'Could not save. Please try again.');
    } on MemberActionError {
      rethrow;
    } catch (e) {
      debugPrint('DYFI / SFI media: $e');
      throw const MemberActionError('Check the internet connection and try again.');
    }
  }

  /// The Media tab was shown: the posts on it count as opened.
  Future<void> markOpened(String orgId) async {
    final ids = [for (final p in feed(orgId)) if (!p.opened && _openedSent.add(p.id)) p.id];
    if (ids.isEmpty) return;
    for (final p in feed(orgId)) {
      if (ids.contains(p.id)) p.opened = true;
    }
    try {
      await _db.rpc('mo_post_record', params: {'p_ids': ids, 'p_kind': 'opened'});
    } catch (e) {
      debugPrint('media opened: $e');
    }
  }

  Future<String> create({required String unitId, required String caption, Uint8List? image, String? link}) =>
      _guard(() async {
        String? path;
        if (image != null) {
          path = '$unitId/${const Uuid().v4()}.jpg';
          await _db.storage.from(_bucket).uploadBinary(path, image,
              fileOptions: const FileOptions(contentType: 'image/jpeg', upsert: false));
        }
        final id = await _db.rpc('mo_post_create', params: {
          'p_unit': unitId,
          'p_kind': image != null ? 'poster' : (link != null ? 'link' : 'notice'),
          'p_caption': caption,
          'p_image_path': path,
          'p_video_url': link,
        });
        await load();
        return '$id';
      });

  Future<void> undo(MoPost p) => _guard(() async {
        final path = await _db.rpc('mo_post_undo', params: {'p_id': p.id});
        if (path is String && path.isNotEmpty) {
          try {
            await _db.storage.from(_bucket).remove([path]);
          } catch (_) {}
        }
        await load();
      });

  Future<void> remove(MoPost p, String? reason) => _guard(() async {
        await _db.rpc('mo_post_remove', params: {'p_id': p.id, 'p_reason': reason});
        await load();
      });

  Future<List<MoPost>> areaPosts(String orgId) => _guard(() async {
        final r = await _db.rpc('mo_area_posts', params: {'p_days': 60});
        return [
          for (final x in r as List)
            if ((x as Map)['org_id'] == orgId) MoPost.fromRow(Map<String, dynamic>.from(x)),
        ];
      });

  Future<MoReach> reach(String postId, {String? unitId}) => _guard(() async {
        final r = await _db.rpc('mo_post_reach', params: {'p_post': postId, 'p_unit': unitId});
        return MoReach.fromJson(Map<String, dynamic>.from(r as Map));
      });

  Future<MoReach> tree(String unitId, int days) => _guard(() async {
        final r = await _db.rpc('mo_media_tree', params: {'p_unit': unitId, 'p_days': days});
        return MoReach.fromJson(Map<String, dynamic>.from(r as Map));
      });

  Future<List<MoMediaAdmin>> admins(String unitId) => _guard(() async {
        final r = await _db.rpc('mo_media_admins', params: {'p_unit': unitId});
        return [for (final x in r as List) MoMediaAdmin.fromRow(Map<String, dynamic>.from(x as Map))];
      });

  Future<void> nameAdmin(String unitId, String personId) => _guard(() async {
        await _db.rpc('mo_set_media_admin', params: {'p_unit': unitId, 'p_person': personId});
      });

  Future<void> endAdmin(String id) => _guard(() async {
        await _db.rpc('mo_end_media_admin', params: {'p_id': id});
        await load();
      });

  // ----------------------------------------------------------------- share

  final Map<String, Uint8List> _bytes = {};

  Future<Uint8List> _download(String url) async {
    final hit = _bytes[url];
    if (hit != null) return hit;
    final res = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 60));
    if (res.statusCode != 200) throw StateError('HTTP ${res.statusCode}');
    if (_bytes.length > 12) _bytes.clear();
    return _bytes[url] = res.bodyBytes;
  }

  /// Through the phone's share sheet, in the right size for [channel], with
  /// the caption copied for pasting.
  Future<void> share(BuildContext context, MoPost post, ShareChannel channel) async {
    final box = context.findRenderObject() as RenderBox?;
    final origin = box == null ? null : box.localToGlobal(Offset.zero) & box.size;
    final text = post.shareText;
    if (text.isNotEmpty) await Clipboard.setData(ClipboardData(text: text));
    try {
      final files = <XFile>[];
      if (post.kind == MoPostKind.poster && post.imageUrl != null) {
        final raw = await _download(post.imageUrl!);
        final bytes = switch (channel) {
          ShareChannel.status => await reshape(raw, 1080, 1920),
          ShareChannel.social => await reshape(raw, 1080, 1080),
          _ => raw,
        };
        final png = !identical(bytes, raw) || post.imagePath!.toLowerCase().endsWith('.png');
        files.add(XFile.fromData(bytes,
            mimeType: png ? 'image/png' : 'image/jpeg', name: png ? '${post.orgId}-poster.png' : '${post.orgId}-poster.jpg'));
      }
      final result = await SharePlus.instance.share(ShareParams(
        files: files.isEmpty ? null : files,
        text: text.isEmpty ? null : text,
        sharePositionOrigin: origin,
      ));
      if (result.status != ShareResultStatus.dismissed) {
        post
          ..shared = true
          ..opened = true;
        notifyListeners();
        unawaited(_db
            .rpc('mo_post_record', params: {'p_ids': [post.id], 'p_kind': 'shared', 'p_channel': _channel(channel)})
            .catchError((Object e) => debugPrint('media shared: $e')));
      }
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

// --------------------------------------------------------------- the tab

/// On the Media tab: + New post, the posts to share, then those shared.
/// [after] (programme and campaign posts) goes between the two.
class MoPostsSection extends StatefulWidget {
  const MoPostsSection({super.key, required this.unit, this.after = const []});

  final MoUnit unit;
  final List<Widget> after;

  @override
  State<MoPostsSection> createState() => _MoPostsSectionState();
}

class _MoPostsSectionState extends State<MoPostsSection> {
  @override
  void initState() {
    super.initState();
    final media = MoMedia.instance;
    if (!media.loaded) {
      unawaited(media.load().then((_) => media.markOpened(widget.unit.orgId)));
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) => media.markOpened(widget.unit.orgId));
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: MoMedia.instance,
        builder: (context, _) {
          final media = MoMedia.instance;
          final store = MassOrgStore.instance;
          final org = widget.unit.orgId;
          final look = MoLook.of(org);
          final posts = media.feed(org);
          final fresh = [for (final p in posts) if (!p.shared) p];
          final shared = [for (final p in posts) if (p.shared) p];
          final office = store.seesBelow(widget.unit.id);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (media.canPost(org)) ...[
                FilledButton.icon(
                  onPressed: () => openMoCompose(context, org),
                  style: FilledButton.styleFrom(
                    backgroundColor: look.accent,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(52),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    textStyle: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600),
                  ),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('New post'),
                ),
                const SizedBox(height: 16),
              ],
              if (!media.loaded && media.loading)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator(color: Pal.red)),
                ),
              for (final p in fresh) Padding(padding: const EdgeInsets.only(bottom: 14), child: MoPostCard(post: p)),
              if (media.loaded && posts.isEmpty)
                PaperCard(
                  radius: 18,
                  child: Text(
                    media.canPost(org)
                        ? 'No posts in the last 30 days. Tap New post to send a poster, a YouTube link or a notice to your committee and everything below it.'
                        : 'No posts in the last 30 days. Posters and notices from your committees appear here to share.',
                    style: const TextStyle(color: Pal.muted, height: 1.4),
                  ),
                ),
              if (office) ...[
                const SizedBox(height: 4),
                _AreaCard(unit: widget.unit),
                const SizedBox(height: 18),
              ],
              ...widget.after,
              if (shared.isNotEmpty) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(2, 8, 0, 10),
                  child: Row(children: [
                    const Icon(Icons.check_circle_rounded, color: _whatsapp, size: 18),
                    const SizedBox(width: 6),
                    Text('Shared', style: Pal.serif(size: 17)),
                  ]),
                ),
                for (final p in shared) Padding(padding: const EdgeInsets.only(bottom: 14), child: MoPostCard(post: p)),
              ],
            ],
          );
        },
      );
}

/// For office-bearers: Posts in my area (with reach) and Media admins.
class _AreaCard extends StatelessWidget {
  const _AreaCard({required this.unit});

  final MoUnit unit;

  @override
  Widget build(BuildContext context) {
    final media = MoMedia.instance;
    final look = MoLook.of(unit.orgId);
    Widget row(IconData icon, String title, String sub, VoidCallback onTap) => InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
            child: Row(children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: look.accent.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12)),
                child: Icon(icon, color: look.accent, size: 21),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                  const SizedBox(height: 2),
                  Text(sub, style: const TextStyle(color: Pal.muted, fontSize: 12.5)),
                ]),
              ),
              const Icon(Icons.chevron_right_rounded, color: Pal.muted),
            ]),
          ),
        );
    final admins = media.canNameAdmins(unit.id);
    return PaperCard(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(children: [
        row(Icons.insights_rounded, 'Posts in my area', 'Who opened and shared, committee by committee',
            () => openMoAreaPosts(context, unit.orgId)),
        if (admins) ...[
          const Divider(height: 1, indent: 66, color: Pal.line),
          row(Icons.manage_accounts_rounded, 'Media admins', tr('People who can post for {0}').replaceFirst('{0}', unit.label),
              () => openMoMediaAdmins(context, unit.id)),
        ],
      ]),
    );
  }
}

// ---------------------------------------------------------------- the card

class MoPostCard extends StatelessWidget {
  const MoPostCard({super.key, required this.post});

  final MoPost post;

  @override
  Widget build(BuildContext context) {
    final look = MoLook.of(post.orgId);
    final accent = look.accent;
    final media = MoMedia.instance;
    final office = MassOrgStore.instance.myRoles.any((r) => r.kind.isOffice);
    return Container(
      decoration: BoxDecoration(
        color: Pal.paper,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Pal.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(14, 12, office || post.canManage ? 2 : 14, 10),
            child: Row(
              children: [
                Container(width: 4, height: 32, decoration: BoxDecoration(color: accent, borderRadius: BorderRadius.circular(2))),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(post.unitName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: accent, fontWeight: FontWeight.w600, fontSize: 13)),
                      m.Text(
                        [
                          if (post.levelLabel.isNotEmpty) tr(post.levelLabel),
                          _when(post.createdAt),
                        ].join(' · '),
                        style: const TextStyle(color: Pal.muted, fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
                if (post.shared) const _SharedTick(),
                if (office || post.canManage)
                  IconButton(
                    tooltip: tr('Options'),
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _options(context, post),
                    icon: const Icon(Icons.more_vert_rounded, color: Pal.muted, size: 20),
                  ),
              ],
            ),
          ),
          if (post.canUndo) _UndoBar(post: post),
          _Visual(post: post),
          if (post.caption.trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
              child: _Caption(text: post.caption.trim(), big: post.kind == MoPostKind.notice),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            child: Row(
              children: [
                Expanded(
                  child: Builder(
                    builder: (button) => FilledButton.icon(
                      onPressed: () => media.share(button, post, ShareChannel.whatsapp),
                      style: FilledButton.styleFrom(
                        backgroundColor: _whatsapp,
                        foregroundColor: Colors.white,
                        minimumSize: const Size.fromHeight(50),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                      ),
                      icon: const Icon(Icons.chat_rounded, size: 20),
                      label: const Text('Share on WhatsApp'),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Builder(
                  builder: (button) => SizedBox(
                    width: 50,
                    height: 50,
                    child: OutlinedButton(
                      onPressed: () => _whereToShare(button, post),
                      style: OutlinedButton.styleFrom(
                        padding: EdgeInsets.zero,
                        foregroundColor: Pal.ink,
                        side: const BorderSide(color: Pal.line),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      child: Icon(Icons.ios_share_rounded, size: 21, semanticLabel: tr('Other ways to share')),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

String _when(DateTime at) {
  final now = DateTime.now();
  final today = at.year == now.year && at.month == now.month && at.day == now.day;
  return today ? '${tr('Today')} ${formatTime(at)}' : relativeDay(at);
}

class _SharedTick extends StatelessWidget {
  const _SharedTick();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(color: _whatsapp.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
      child: const Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.check_rounded, size: 15, color: _whatsapp),
        SizedBox(width: 3),
        Text('Shared', style: TextStyle(color: _whatsapp, fontWeight: FontWeight.w600, fontSize: 11.5)),
      ]),
    );
  }
}

/// Five minutes after posting: take it back.
class _UndoBar extends StatelessWidget {
  const _UndoBar({required this.post});

  final MoPost post;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFFFFF4DC),
      padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
      child: Row(children: [
        const Icon(Icons.schedule_rounded, size: 17, color: Color(0xFF8A5A00)),
        const SizedBox(width: 8),
        const Expanded(
          child: Text('Just posted. You can undo it for 5 minutes.',
              style: TextStyle(color: Color(0xFF8A5A00), fontSize: 12.5, fontWeight: FontWeight.w600)),
        ),
        TextButton(
          onPressed: () => runMemberAction(context, () => MoMedia.instance.undo(post), done: 'Post taken back'),
          child: const Text('Undo'),
        ),
      ]),
    );
  }
}

class _Caption extends StatefulWidget {
  const _Caption({required this.text, required this.big});

  final String text;
  final bool big;

  @override
  State<_Caption> createState() => _CaptionState();
}

class _CaptionState extends State<_Caption> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      color: Pal.ink,
      fontSize: widget.big ? 16 : 14,
      fontWeight: widget.big ? FontWeight.w600 : FontWeight.w400,
      height: 1.45,
    );
    final long = widget.text.length > 160 || '\n'.allMatches(widget.text).length > 2;
    return GestureDetector(
      onTap: long ? () => setState(() => _open = !_open) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          m.Text(widget.text, maxLines: _open || !long ? null : 3, overflow: _open ? null : TextOverflow.ellipsis, style: style),
          if (long)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(_open ? 'Show less' : 'Read more',
                  style: const TextStyle(color: Pal.red, fontWeight: FontWeight.w600, fontSize: 12.5)),
            ),
        ],
      ),
    );
  }
}

/// The poster, or a video's picture (tap to play). A notice has none.
class _Visual extends StatelessWidget {
  const _Visual({required this.post});

  final MoPost post;

  @override
  Widget build(BuildContext context) {
    if (post.kind == MoPostKind.notice) return const SizedBox.shrink();
    final url = post.pictureUrl;
    final look = MoLook.of(post.orgId);
    Widget placeholder(IconData icon) => Container(
          height: 190,
          color: look.accent.withValues(alpha: 0.08),
          alignment: Alignment.center,
          child: Icon(icon, size: 48, color: look.accent),
        );
    final picture = url == null
        ? placeholder(post.isVideo ? Icons.smart_display_rounded : Icons.image_outlined)
        : ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 480, minHeight: 170),
            child: Image.network(
              url,
              fit: post.isVideo ? BoxFit.cover : BoxFit.contain,
              width: double.infinity,
              cacheWidth: 1080,
              loadingBuilder: (c, child, p) => p == null ? child : Container(height: 260, color: Pal.cream),
              errorBuilder: (c, e, s) => placeholder(Icons.image_not_supported_outlined),
            ),
          );
    return GestureDetector(
      onTap: post.isVideo && post.videoUrl != null ? () => openLink(context, post.videoUrl!) : null,
      child: ColoredBox(
        color: const Color(0xFFF0EBE8),
        child: Stack(
          alignment: Alignment.center,
          children: [
            picture,
            if (post.isVideo)
              Container(
                width: 58,
                height: 58,
                decoration: const BoxDecoration(color: Color(0xCC000000), shape: BoxShape.circle),
                child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 36),
              ),
          ],
        ),
      ),
    );
  }
}

Future<void> _whereToShare(BuildContext anchor, MoPost post) async {
  final poster = post.kind == MoPostKind.poster;
  final choice = await showOrgSheet<ShareChannel>(
    anchor,
    OrgSheet(
      title: 'Where to share?',
      subtitle: tr('The caption is copied, so you can paste it.'),
      children: [
        _SheetOption(
          icon: Icons.donut_large_rounded,
          color: _whatsapp,
          title: 'WhatsApp Status',
          subtitle: poster ? 'Status size (9:16) made for you' : 'Post it on your status',
          onTap: (c) => Navigator.of(c).pop(ShareChannel.status),
        ),
        _SheetOption(
          icon: Icons.public_rounded,
          color: const Color(0xFF1877F2),
          title: 'Facebook or Instagram',
          subtitle: poster ? 'Square size (1:1) made for you' : 'Paste the caption into the post',
          onTap: (c) => Navigator.of(c).pop(ShareChannel.social),
        ),
        _SheetOption(
          icon: Icons.more_horiz_rounded,
          color: Pal.muted,
          title: 'Save or other apps',
          subtitle: 'Save to the phone, Telegram, X and more',
          onTap: (c) => Navigator.of(c).pop(ShareChannel.other),
        ),
      ],
    ),
  );
  if (choice == null || !anchor.mounted) return;
  await MoMedia.instance.share(anchor, post, choice);
}

class _SheetOption extends StatelessWidget {
  const _SheetOption({required this.icon, required this.color, required this.title, required this.subtitle, required this.onTap});

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final void Function(BuildContext) onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      leading: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
        child: Icon(icon, color: color),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(subtitle, style: const TextStyle(color: Pal.muted, fontSize: 12.5)),
      onTap: () => onTap(context),
    );
  }
}

/// ⋮ on a card: Reach (office-bearers), Remove (the committee or above).
Future<void> _options(BuildContext context, MoPost post) async {
  final office = MassOrgStore.instance.myRoles.any((r) => r.kind.isOffice);
  final choice = await showOrgSheet<String>(
    context,
    OrgSheet(
      title: post.unitName,
      children: [
        if (office)
          _SheetOption(
            icon: Icons.insights_rounded,
            color: MoLook.of(post.orgId).accent,
            title: 'Reach',
            subtitle: 'Who opened and shared it, committee by committee',
            onTap: (c) => Navigator.of(c).pop('reach'),
          ),
        if (post.canManage)
          _SheetOption(
            icon: Icons.delete_outline_rounded,
            color: Pal.red,
            title: 'Remove this post',
            subtitle: post.isMine ? 'It goes from everyone\'s Media' : 'The person who posted it is told why',
            onTap: (c) => Navigator.of(c).pop('remove'),
          ),
      ],
    ),
  );
  if (choice == null || !context.mounted) return;
  if (choice == 'reach') openMoReach(context, post);
  if (choice == 'remove') await _remove(context, post);
}

Future<bool> _remove(BuildContext context, MoPost post) async {
  final reason = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => AlertDialog(
      title: const Text('Remove this post?'),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(post.isMine
            ? 'It goes from everyone\'s Media. Shares already made stay where they were shared.'
            : 'It goes from everyone\'s Media, and the person who posted it is told why.'),
        if (!post.isMine) ...[
          const SizedBox(height: 12),
          TextField(controller: reason, decoration: orgInput('Reason', hint: 'Wrong date; a newer poster is coming')),
        ],
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: Pal.red),
          onPressed: () => Navigator.pop(d, true),
          child: const Text('Remove'),
        ),
      ],
    ),
  );
  final why = reason.text.trim();
  reason.dispose();
  if (ok != true || !context.mounted) return false;
  var done = false;
  await runMemberAction(context, () async {
    await MoMedia.instance.remove(post, why.isEmpty ? null : why);
    done = true;
  }, done: 'Post removed');
  return done;
}

// ------------------------------------------------------------- new post

void openMoCompose(BuildContext context, String orgId) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => MoComposeScreen(orgId: orgId)));

class MoComposeScreen extends StatefulWidget {
  const MoComposeScreen({super.key, required this.orgId});

  final String orgId;

  @override
  State<MoComposeScreen> createState() => _MoComposeScreenState();
}

class _MoComposeScreenState extends State<MoComposeScreen> {
  final _caption = TextEditingController();
  late final List<MoPostUnit> _units = MoMedia.instance.postUnits(widget.orgId);
  late MoPostUnit _unit = _units.first;
  Uint8List? _photo;
  String? _link;
  bool _sending = false;

  @override
  void dispose() {
    _caption.dispose();
    super.dispose();
  }

  bool get _ready => _photo != null || _link != null || _caption.text.trim().isNotEmpty;

  Future<void> _add() async {
    final look = MoLook.of(widget.orgId);
    final choice = await showOrgSheet<String>(
      context,
      OrgSheet(
        title: 'Add a poster or a video link',
        children: [
          for (final (icon, label, value) in [
            (Icons.photo_library_outlined, 'Poster or photo from the gallery', 'gallery'),
            (Icons.photo_camera_outlined, 'Take a photo', 'camera'),
            (Icons.smart_display_outlined, 'YouTube link', 'link'),
          ])
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              leading: Icon(icon, color: look.accent),
              title: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
              onTap: () => Navigator.of(context).pop(value),
            ),
        ],
      ),
    );
    if (choice == null || !mounted) return;
    if (choice == 'link') return _askLink();
    try {
      final file = await ImagePicker().pickImage(
        source: choice == 'camera' ? ImageSource.camera : ImageSource.gallery,
        maxWidth: 2000,
        imageQuality: 86,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      setState(() {
        _photo = bytes;
        _link = null;
      });
    } catch (e) {
      debugPrint('photo pick: $e');
      showTopToast('Could not open the photos. Allow access in Settings.', kind: ToastKind.error);
    }
  }

  Future<void> _askLink() async {
    final c = TextEditingController(text: _link ?? '');
    final url = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('YouTube link'),
        content: TextField(
          controller: c,
          autofocus: true,
          keyboardType: TextInputType.url,
          decoration: orgInput('Link', hint: 'https://youtu.be/…', icon: Icons.link_rounded),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(d, c.text.trim()),
            style: FilledButton.styleFrom(backgroundColor: MoLook.of(widget.orgId).accent),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    c.dispose();
    if (url == null || url.isEmpty) return;
    if (!url.startsWith('https://')) {
      showTopToast('Paste the full link, starting with https://', kind: ToastKind.error);
      return;
    }
    setState(() {
      _link = url;
      _photo = null;
    });
  }

  Future<void> _send() async {
    if (!_ready || _sending) return;
    setState(() => _sending = true);
    try {
      await MoMedia.instance.create(unitId: _unit.id, caption: _caption.text, image: _photo, link: _link);
      if (!mounted) return;
      showTopToast('It is on everyone\'s Media now. You can undo it for 5 minutes.',
          title: 'Posted', kind: ToastKind.success, icon: Icons.check_circle_rounded);
      Navigator.of(context).pop();
    } on MemberActionError catch (e) {
      showTopToast(e.message, title: 'Not posted', kind: ToastKind.error);
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final look = MoLook.of(widget.orgId);
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Scaffold(
      backgroundColor: Pal.page,
      appBar: palAppBar(tr('New post'), subtitle: MassOrgStore.instance.orgShort(widget.orgId)),
      bottomNavigationBar: SafeArea(
        minimum: EdgeInsets.fromLTRB(16, 8, 16, bottom > 0 ? 0 : 12),
        child: FilledButton.icon(
          onPressed: _ready && !_sending ? _send : null,
          style: FilledButton.styleFrom(
            backgroundColor: look.accent,
            foregroundColor: Colors.white,
            minimumSize: const Size.fromHeight(54),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
          icon: _sending
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : const Icon(Icons.send_rounded, size: 20),
          label: Text(_sending ? 'Posting…' : 'Send'),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          if (_units.length > 1) ...[
            const Text('Post for', style: TextStyle(color: Pal.muted, fontWeight: FontWeight.w600, fontSize: 12.5)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final u in _units)
                  ChoiceChip(
                    label: m.Text(u.name),
                    selected: u.id == _unit.id,
                    onSelected: (_) => setState(() => _unit = u),
                    selectedColor: look.accent,
                    backgroundColor: Pal.paper,
                    labelStyle: TextStyle(color: u.id == _unit.id ? Colors.white : Pal.ink, fontWeight: FontWeight.w600),
                    side: BorderSide(color: u.id == _unit.id ? look.accent : Pal.line),
                    showCheckmark: false,
                  ),
              ],
            ),
            const SizedBox(height: 14),
          ],
          _attachment(look),
          const SizedBox(height: 14),
          TextField(
            controller: _caption,
            minLines: 4,
            maxLines: 10,
            maxLength: 2000,
            onChanged: (_) => setState(() {}),
            decoration: orgInput(
              _photo == null && _link == null ? 'Write a notice, or add a poster' : 'Caption that goes with it on WhatsApp',
              hint: widget.orgId == 'sfi' ? 'ഫീസ് വർദ്ധനവിനെതിരെ എല്ലാ ക്യാമ്പസുകളിലും…' : 'ഈ ഞായറാഴ്ച എല്ലാ യൂണിറ്റുകളിലും രക്തദാന ക്യാമ്പ്…',
            ),
          ),
          PaperCard(
            color: Pal.cream,
            padding: const EdgeInsets.all(14),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.account_tree_outlined, size: 20, color: look.accent),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  m.Text(
                    tr('Goes to {0} and everything below it').replaceFirst('{0}', _unit.name),
                    style: const TextStyle(fontWeight: FontWeight.w600, color: Pal.ink, height: 1.35),
                  ),
                  const SizedBox(height: 4),
                  m.Text(
                    '${tr('{#0} people').replaceFirst('{#0}', formatIndian(_unit.people))} · ${tr('Everyone is told now')}',
                    style: const TextStyle(color: Pal.muted, fontSize: 12.5),
                  ),
                ]),
              ),
            ]),
          ),
          const SizedBox(height: 10),
          const Text(
            'Do not post photos of children at school programmes, or anything about a named person that is not proven.',
            style: TextStyle(color: Pal.muted, fontSize: 12, height: 1.35),
          ),
        ],
      ),
    );
  }

  Widget _attachment(MoLook look) {
    final photo = _photo;
    final link = _link;
    if (photo == null && link == null) {
      return InkWell(
        onTap: _add,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          height: 150,
          decoration: BoxDecoration(
            color: Pal.paper,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Pal.line, width: 1.4),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.add_photo_alternate_outlined, color: look.accent, size: 36),
              const SizedBox(height: 8),
              const Text('Add a poster or photo', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15, color: Pal.ink)),
              const SizedBox(height: 2),
              const Text('Or a YouTube link. Nothing added: a notice.', style: TextStyle(color: Pal.muted, fontSize: 12.5)),
            ],
          ),
        ),
      );
    }
    final body = photo != null
        ? ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Image.memory(photo, fit: BoxFit.contain, height: 300, width: double.infinity),
          )
        : PaperCard(
            padding: const EdgeInsets.fromLTRB(14, 16, 50, 16),
            child: Row(children: [
              Icon(Icons.smart_display_outlined, color: look.accent, size: 30),
              const SizedBox(width: 12),
              Expanded(
                child: m.Text(link!, maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600, color: Pal.ink)),
              ),
            ]),
          );
    return Stack(children: [
      GestureDetector(onTap: _add, child: body),
      Positioned(
        top: 8,
        right: 8,
        child: Material(
          color: const Color(0xCC000000),
          shape: const CircleBorder(),
          child: IconButton(
            tooltip: tr('Remove'),
            visualDensity: VisualDensity.compact,
            onPressed: () => setState(() {
              _photo = null;
              _link = null;
            }),
            icon: const Icon(Icons.close_rounded, color: Colors.white, size: 18),
          ),
        ),
      ),
    ]);
  }
}

// ---------------------------------------------------------------- reach

void openMoReach(BuildContext context, MoPost post, {String? unitId}) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => MoReachScreen(post: post, unitId: unitId)));

/// How one post did in one committee, and in each committee below it.
class MoReachScreen extends StatefulWidget {
  const MoReachScreen({super.key, required this.post, this.unitId});

  final MoPost post;
  final String? unitId;

  @override
  State<MoReachScreen> createState() => _MoReachScreenState();
}

class _MoReachScreenState extends State<MoReachScreen> {
  late final List<String?> _path = [widget.unitId];
  late Future<MoReach> _load = MoMedia.instance.reach(widget.post.id, unitId: widget.unitId);

  void _go(String? unitId, {bool up = false}) {
    HapticFeedback.selectionClick();
    setState(() {
      if (up) {
        _path.removeLast();
      } else {
        _path.add(unitId);
      }
      _load = MoMedia.instance.reach(widget.post.id, unitId: _path.last);
    });
  }

  @override
  Widget build(BuildContext context) {
    final look = MoLook.of(widget.post.orgId);
    return PopScope(
      canPop: _path.length == 1,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _go(null, up: true);
      },
      child: Scaffold(
        backgroundColor: Pal.page,
        appBar: palAppBar(tr('Reach')),
        body: FutureBuilder<MoReach>(
          future: _load,
          builder: (context, snap) {
            if (snap.hasError) return _Error(error: snap.error);
            if (!snap.hasData) return const Center(child: CircularProgressIndicator(color: Pal.red));
            final r = snap.data!;
            return ListView(
              padding: EdgeInsets.fromLTRB(16, 4, 16, 40 + MediaQuery.paddingOf(context).bottom),
              children: [
                _PostStrip(post: widget.post),
                const SizedBox(height: 14),
                MoShareSummary(reach: r, look: look),
                if (r.children.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  Text('Committee by committee · shared', style: Pal.serif(size: 16, weight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  MoShareRows(rows: r.children, onTap: (row) => _go(row.unitId)),
                  const SizedBox(height: 6),
                  const Text('Red: well below the others. Tap one to look inside it.',
                      style: TextStyle(color: Pal.muted, fontSize: 12)),
                ],
                if (r.names != null) ...[
                  const SizedBox(height: 20),
                  Text('People', style: Pal.serif(size: 16, weight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  PaperCard(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(children: [
                      for (var i = 0; i < r.names!.length; i++) ...[
                        if (i > 0) const Divider(height: 1, indent: 56, color: Pal.line),
                        _NameRow(name: r.names![i], look: look),
                      ],
                    ]),
                  ),
                  const SizedBox(height: 6),
                  const Text('Names show only for a unit, to its own office-bearers and the committee just above. Others see totals.',
                      style: TextStyle(color: Pal.muted, fontSize: 12)),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Error extends StatelessWidget {
  const _Error({required this.error});

  final Object? error;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: m.Text(
            error is MemberActionError ? tr((error as MemberActionError).message) : tr('Could not load.'),
            textAlign: TextAlign.center,
            style: const TextStyle(color: Pal.muted),
          ),
        ),
      );
}

/// The committee's name, and two big numbers: opened and shared.
class MoShareSummary extends StatelessWidget {
  const MoShareSummary({super.key, required this.reach, required this.look, this.period = false});

  final MoReach reach;
  final MoLook look;

  /// Over a period (Reports) rather than for one post.
  final bool period;

  @override
  Widget build(BuildContext context) {
    final t = reach.total;
    Widget big(String label, int pct, int n, Color color) => Expanded(
          child: PaperCard(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              m.Text('$pct%', style: Pal.number(size: 30, color: color)),
              const SizedBox(height: 2),
              m.Text('${tr(label)} · ${formatIndian(n)}', style: const TextStyle(color: Pal.inkSoft, fontWeight: FontWeight.w600)),
            ]),
          ),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      m.Text(t.unitName, style: Pal.serif(size: 19, weight: FontWeight.w600)),
      const SizedBox(height: 10),
      Row(children: [
        big(period ? 'Opened a post' : 'Opened', t.openedPercent, t.opened, look.accent),
        const SizedBox(width: 10),
        big(period ? 'Shared a post' : 'Shared', t.sharedPercent, t.shared, _whatsapp),
      ]),
      const SizedBox(height: 8),
      m.Text(
        [
          tr('{#0} people').replaceFirst('{#0}', formatIndian(t.people)),
          tr('{#0} use the app').replaceFirst('{#0}', formatIndian(t.withApp)),
          if (period) tr('{#0} shares').replaceFirst('{#0}', formatIndian(t.shares)),
        ].join(' · '),
        style: const TextStyle(color: Pal.muted, fontSize: 12.5),
      ),
    ]);
  }
}

/// One row per committee below, with its shared bar; weakest in red.
class MoShareRows extends StatelessWidget {
  const MoShareRows({super.key, required this.rows, required this.onTap, this.period = false});

  final List<MoReachRow> rows;
  final void Function(MoReachRow) onTap;
  final bool period;

  @override
  Widget build(BuildContext context) {
    final real = [for (final r in rows) if (r.people > 0) r];
    final avg = real.isEmpty ? 0 : real.map((r) => r.sharedPercent).reduce((a, b) => a + b) / real.length;
    return PaperCard(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(children: [
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0) const Divider(height: 1, indent: 14, endIndent: 14, color: Pal.line),
          _ShareRow(
            row: rows[i],
            weak: rows[i].people > 0 && rows[i].sharedPercent < avg * 0.6,
            period: period,
            onTap: rows[i].people == 0 ? null : () => onTap(rows[i]),
          ),
        ],
      ]),
    );
  }
}

class _ShareRow extends StatelessWidget {
  const _ShareRow({required this.row, required this.weak, required this.period, this.onTap});

  final MoReachRow row;
  final bool weak;
  final bool period;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final color = weak ? Pal.red : _whatsapp;
    final empty = row.people == 0;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              m.Text(row.unitName, style: TextStyle(fontWeight: FontWeight.w600, color: empty ? Pal.muted : Pal.ink)),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: row.sharedPercent / 100,
                  minHeight: 6,
                  color: color,
                  backgroundColor: Pal.line,
                ),
              ),
              const SizedBox(height: 4),
              m.Text(
                empty
                    ? tr('Not set up yet')
                    : [
                        tr('{#0} of {#1} shared').replaceFirst('{#0}', '${row.shared}').replaceFirst('{#1}', '${row.people}'),
                        tr('{#0} opened').replaceFirst('{#0}', '${row.opened}'),
                        if (period && row.ownPosts > 0) tr('{#0} own posts').replaceFirst('{#0}', '${row.ownPosts}'),
                      ].join(' · '),
                style: const TextStyle(color: Pal.muted, fontSize: 12),
              ),
            ]),
          ),
          const SizedBox(width: 10),
          if (!empty) m.Text('${row.sharedPercent}%', style: TextStyle(color: color, fontWeight: FontWeight.w600, fontSize: 16)),
          Icon(Icons.chevron_right_rounded, color: empty ? Colors.transparent : Pal.muted),
        ]),
      ),
    );
  }
}

class _NameRow extends StatelessWidget {
  const _NameRow({required this.name, required this.look});

  final MoReachName name;
  final MoLook look;

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (name.status) {
      'shared' => ('Shared', _whatsapp),
      'opened' => ('Opened', Pal.gold),
      _ => (name.hasApp ? 'Not yet' : 'No app', Pal.muted),
    };
    final initial = name.name.replaceAll(RegExp(r'^([A-Z]\.\s*)+'), '').trim();
    return ListTile(
      dense: true,
      leading: CircleAvatar(
        radius: 16,
        backgroundColor: look.accent.withValues(alpha: 0.1),
        foregroundColor: look.accent,
        child: m.Text(initial.isEmpty ? '?' : initial.characters.first, style: const TextStyle(fontWeight: FontWeight.w600)),
      ),
      title: m.Text(name.name, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: name.role == 'member' ? null : Text(name.role[0].toUpperCase() + name.role.substring(1)),
      trailing: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
        child: Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w600, fontSize: 11.5)),
      ),
    );
  }
}

class _PostStrip extends StatelessWidget {
  const _PostStrip({required this.post});

  final MoPost post;

  @override
  Widget build(BuildContext context) {
    final pic = post.pictureUrl;
    final look = MoLook.of(post.orgId);
    return PaperCard(
      padding: const EdgeInsets.all(10),
      child: Row(children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: SizedBox(
            width: 56,
            height: 56,
            child: pic == null
                ? Container(color: look.accent.withValues(alpha: 0.1), child: Icon(Icons.notes_rounded, color: look.accent))
                : Image.network(pic, fit: BoxFit.cover, cacheWidth: 170,
                    errorBuilder: (c, e, s) => Container(color: look.accent.withValues(alpha: 0.1), child: Icon(Icons.image_outlined, color: look.accent))),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            m.Text('${post.unitName} · ${_when(post.createdAt)}',
                maxLines: 1, overflow: TextOverflow.ellipsis,
                style: TextStyle(color: look.accent, fontWeight: FontWeight.w600, fontSize: 12.5)),
            m.Text(
              post.caption.trim().isEmpty ? '' : post.caption.trim().split('\n').first,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Pal.ink, fontSize: 13, height: 1.3),
            ),
          ]),
        ),
      ]),
    );
  }
}

// ------------------------------------------------------- posts in my area

void openMoAreaPosts(BuildContext context, String orgId) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => MoAreaPostsScreen(orgId: orgId)));

/// Every post by my committees and those below them, with how it did.
class MoAreaPostsScreen extends StatefulWidget {
  const MoAreaPostsScreen({super.key, required this.orgId});

  final String orgId;

  @override
  State<MoAreaPostsScreen> createState() => _MoAreaPostsScreenState();
}

class _MoAreaPostsScreenState extends State<MoAreaPostsScreen> {
  late Future<List<MoPost>> _load = MoMedia.instance.areaPosts(widget.orgId);

  Future<void> _reload() async {
    setState(() => _load = MoMedia.instance.areaPosts(widget.orgId));
    try {
      await _load;
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final look = MoLook.of(widget.orgId);
    return Scaffold(
      backgroundColor: Pal.page,
      appBar: palAppBar(tr('Posts in my area'), subtitle: tr('Last 60 days')),
      body: FutureBuilder<List<MoPost>>(
        future: _load,
        builder: (context, snap) {
          if (snap.hasError) return _Error(error: snap.error);
          if (!snap.hasData) return const Center(child: CircularProgressIndicator(color: Pal.red));
          final posts = snap.data!;
          final people = posts.fold<int>(0, (a, p) => a + p.people);
          final shared = posts.fold<int>(0, (a, p) => a + p.sharedCount);
          return RefreshIndicator(
            color: Pal.red,
            onRefresh: _reload,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(16, 6, 16, 40 + MediaQuery.paddingOf(context).bottom),
              children: [
                Row(children: [
                  _Stat(value: '${posts.length}', label: 'Posts', color: look.accent),
                  const SizedBox(width: 10),
                  _Stat(value: people == 0 ? '–' : '${(shared * 100 / people).round()}%', label: 'Shared, on average', color: _whatsapp),
                ]),
                const SizedBox(height: 16),
                if (posts.isEmpty)
                  const PaperCard(
                    child: Text('No posts in the last 60 days.', style: TextStyle(color: Pal.muted)),
                  ),
                for (final p in posts) ...[
                  _AreaRow(
                    post: p,
                    onTap: () => openMoReach(context, p),
                    onRemove: () async {
                      if (await _remove(context, p)) unawaited(_reload());
                    },
                  ),
                  const SizedBox(height: 10),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label, required this.color});

  final String value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Expanded(
        child: PaperCard(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            m.Text(value, style: Pal.number(size: 28, color: color)),
            Text(label, style: const TextStyle(color: Pal.inkSoft, fontWeight: FontWeight.w600)),
          ]),
        ),
      );
}

class _AreaRow extends StatelessWidget {
  const _AreaRow({required this.post, required this.onTap, required this.onRemove});

  final MoPost post;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final look = MoLook.of(post.orgId);
    final pic = post.pictureUrl;
    return PaperCard(
      padding: EdgeInsets.zero,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 10, 2, 10),
          child: Row(children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: SizedBox(
                width: 64,
                height: 80,
                child: pic == null
                    ? Container(color: look.accent.withValues(alpha: 0.1), child: Icon(Icons.notes_rounded, color: look.accent))
                    : Image.network(pic, fit: BoxFit.cover, cacheWidth: 200,
                        errorBuilder: (c, e, s) => Container(color: look.accent.withValues(alpha: 0.1), child: Icon(Icons.image_outlined, color: look.accent))),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                m.Text('${post.unitName} · ${_when(post.createdAt)}',
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: look.accent, fontWeight: FontWeight.w600, fontSize: 12.5)),
                const SizedBox(height: 2),
                m.Text(post.caption.trim().split('\n').first,
                    maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, height: 1.3)),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: post.sharedPercent / 100,
                    minHeight: 6,
                    color: _whatsapp,
                    backgroundColor: Pal.line,
                  ),
                ),
                const SizedBox(height: 4),
                m.Text(
                  '${tr('{#0} of {#1} shared').replaceFirst('{#0}', formatIndian(post.sharedCount)).replaceFirst('{#1}', formatIndian(post.people))}'
                  ' · ${tr('{#0} opened').replaceFirst('{#0}', formatIndian(post.openedCount))}',
                  style: const TextStyle(color: Pal.muted, fontSize: 12),
                ),
              ]),
            ),
            IconButton(
              tooltip: tr('Remove'),
              onPressed: onRemove,
              icon: const Icon(Icons.delete_outline_rounded, color: Pal.muted, size: 20),
            ),
          ]),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------- media admins

void openMoMediaAdmins(BuildContext context, String unitId) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => MoMediaAdminsScreen(unitId: unitId)));

/// The secretary or president names up to 3 people who can post for the
/// committee (as the party's media admins).
class MoMediaAdminsScreen extends StatefulWidget {
  const MoMediaAdminsScreen({super.key, required this.unitId});

  final String unitId;

  @override
  State<MoMediaAdminsScreen> createState() => _MoMediaAdminsScreenState();
}

class _MoMediaAdminsScreenState extends State<MoMediaAdminsScreen> {
  late Future<List<MoMediaAdmin>> _load = MoMedia.instance.admins(widget.unitId);

  void _reload() => setState(() => _load = MoMedia.instance.admins(widget.unitId));

  Future<void> _add(List<MoMediaAdmin> current) async {
    final store = MassOrgStore.instance;
    final taken = {for (final a in current) a.personId};
    final people = [for (final p in store.peopleUnder(widget.unitId)) if (!taken.contains(p.id)) p];
    final search = ValueNotifier<String>('');
    final picked = await showOrgSheet<MoPerson>(
      context,
      OrgSheet(
        title: 'Name a media admin',
        subtitle: tr('Someone in this committee or a unit below it. They can post for the committee.'),
        children: [
          TextField(
            decoration: orgInput('Search', icon: Icons.search_rounded),
            onChanged: (v) => search.value = v.trim().toLowerCase(),
          ),
          const SizedBox(height: 8),
          ValueListenableBuilder<String>(
            valueListenable: search,
            builder: (c, q, _) => Column(children: [
              for (final p in people.where((p) => q.isEmpty || p.name.toLowerCase().contains(q)).take(40))
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                  leading: const Icon(Icons.person_outline_rounded),
                  title: m.Text(p.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                  onTap: () => Navigator.of(c).pop(p),
                ),
            ]),
          ),
        ],
      ),
    );
    search.dispose();
    if (picked == null || !mounted) return;
    await runMemberAction(context, () => MoMedia.instance.nameAdmin(widget.unitId, picked.id), done: 'Media admin named');
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    final store = MassOrgStore.instance;
    final unit = store.unit(widget.unitId);
    final look = MoLook.of(unit.orgId);
    return Scaffold(
      backgroundColor: Pal.page,
      appBar: palAppBar(tr('Media admins'), subtitle: unit.label),
      body: FutureBuilder<List<MoMediaAdmin>>(
        future: _load,
        builder: (context, snap) {
          if (snap.hasError) return _Error(error: snap.error);
          if (!snap.hasData) return const Center(child: CircularProgressIndicator(color: Pal.red));
          final admins = snap.data!;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
            children: [
              const Text(
                'The secretary and president always post for the committee. Media admins can post too, and see Posts in my area. At most 3.',
                style: TextStyle(color: Pal.muted, height: 1.4),
              ),
              const SizedBox(height: 14),
              if (admins.isNotEmpty)
                PaperCard(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(children: [
                    for (var i = 0; i < admins.length; i++) ...[
                      if (i > 0) const Divider(height: 1, indent: 56, color: Pal.line),
                      ListTile(
                        leading: CircleAvatar(
                          backgroundColor: look.accent.withValues(alpha: 0.1),
                          foregroundColor: look.accent,
                          child: const Icon(Icons.campaign_rounded, size: 20),
                        ),
                        title: m.Text(admins[i].name, style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: m.Text([
                          if (admins[i].givenAt != null) '${tr('Since')} ${relativeDay(admins[i].givenAt!)}',
                          if (admins[i].givenBy != null) '${tr('by')} ${admins[i].givenBy}',
                        ].join(' ')),
                        trailing: IconButton(
                          tooltip: tr('Remove'),
                          icon: const Icon(Icons.close_rounded, color: Pal.muted),
                          onPressed: () async {
                            await runMemberAction(context, () => MoMedia.instance.endAdmin(admins[i].id), done: 'Removed');
                            _reload();
                          },
                        ),
                      ),
                    ],
                  ]),
                ),
              const SizedBox(height: 14),
              if (admins.length < 3)
                OutlinedButton.icon(
                  onPressed: () => _add(admins),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: look.accent,
                    side: BorderSide(color: look.accent.withValues(alpha: 0.5)),
                    minimumSize: const Size.fromHeight(50),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  icon: const Icon(Icons.person_add_alt_rounded),
                  label: const Text('Name a media admin'),
                ),
            ],
          );
        },
      ),
    );
  }
}

// --------------------------------------------------- Reports: Media tab

/// On the Reports page: sharing down the tree over the period.
class MoMediaReport extends StatefulWidget {
  const MoMediaReport({super.key, required this.unitId, required this.days, required this.onOpen});

  final String unitId;
  final int days;
  final void Function(String unitId) onOpen;

  @override
  State<MoMediaReport> createState() => _MoMediaReportState();
}

class _MoMediaReportState extends State<MoMediaReport> {
  late Future<MoReach> _load = MoMedia.instance.tree(widget.unitId, widget.days);
  bool _lowFirst = true;

  @override
  void didUpdateWidget(MoMediaReport old) {
    super.didUpdateWidget(old);
    if (old.unitId != widget.unitId || old.days != widget.days) {
      _load = MoMedia.instance.tree(widget.unitId, widget.days);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = MassOrgStore.instance;
    final look = MoLook.of(store.unit(widget.unitId).orgId);
    return FutureBuilder<MoReach>(
      future: _load,
      builder: (context, snap) {
        if (snap.hasError) return _Error(error: snap.error);
        if (!snap.hasData) {
          return const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator(color: Pal.red)));
        }
        final r = snap.data!;
        final rows = [...r.children]..sort((a, b) {
            if ((a.people == 0) != (b.people == 0)) return a.people == 0 ? 1 : -1;
            final c = a.sharedPercent.compareTo(b.sharedPercent);
            return _lowFirst ? c : -c;
          });
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            MoShareSummary(reach: r, look: look, period: true),
            const SizedBox(height: 12),
            Row(children: [
              _Stat(value: '${r.postsIn}', label: 'Posts that reached here', color: look.accent),
              const SizedBox(width: 10),
              _Stat(value: '${r.total.ownPosts}', label: 'Posted here and below', color: Pal.inkSoft),
            ]),
            if (rows.isNotEmpty) ...[
              const SizedBox(height: 20),
              Row(children: [
                Expanded(child: Text('Committee by committee · shared', style: Pal.serif(size: 16, weight: FontWeight.w600))),
                TextButton.icon(
                  onPressed: () => setState(() => _lowFirst = !_lowFirst),
                  style: TextButton.styleFrom(foregroundColor: Pal.inkSoft, visualDensity: VisualDensity.compact),
                  icon: Icon(_lowFirst ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded, size: 16),
                  label: Text(_lowFirst ? 'Lowest first' : 'Highest first'),
                ),
              ]),
              const SizedBox(height: 6),
              MoShareRows(rows: rows, period: true, onTap: (row) => widget.onOpen(row.unitId)),
              const SizedBox(height: 6),
              const Text('Shared: people who shared at least one post in the period. Red: well below the others.',
                  style: TextStyle(color: Pal.muted, fontSize: 12)),
            ],
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: () => openMoAreaPosts(context, store.unit(widget.unitId).orgId),
              style: OutlinedButton.styleFrom(
                foregroundColor: look.accent,
                side: BorderSide(color: look.accent.withValues(alpha: 0.5)),
                minimumSize: const Size.fromHeight(48),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              icon: const Icon(Icons.insights_rounded, size: 19),
              label: const Text('Each post: Posts in my area'),
            ),
          ],
        );
      },
    );
  }
}

/// From a notice: the organisation's posts on a page of their own.
void openMoMediaFeed(BuildContext context, String? orgId) {
  final store = MassOrgStore.instance;
  final units = [for (final u in store.myUnits) if (orgId == null || u.orgId == orgId) u];
  if (units.isEmpty) return;
  final unit = units.first;
  Navigator.of(context).push(MaterialPageRoute<void>(
    builder: (_) => Scaffold(
      backgroundColor: Pal.page,
      appBar: palAppBar(tr('Media'), subtitle: store.orgShort(unit.orgId)),
      body: RefreshIndicator(
        color: Pal.red,
        onRefresh: MoMedia.instance.load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(18, 8, 18, 30 + MediaQuery.paddingOf(context).bottom),
          children: [MoPostsSection(unit: unit)],
        ),
      ),
    ),
  ));
}
