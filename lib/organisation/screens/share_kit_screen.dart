import 'dart:async';

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:share_plus/share_plus.dart';

import '../../backend/backend.dart';
import '../../home/public_content.dart' show PickedPhoto, PublicImage;
import '../../home/public_post_forms.dart' show pickOnePhoto, confirmRemove;
import '../../home/visitor/visitor_widgets.dart' show openLink;
import '../../l10n/l10n.dart';
import '../data/org_repository.dart';
import '../data/org_session.dart';
import '../org_ui.dart';
import '../utils/org_format.dart';
import '../widgets/top_toast.dart';

// Posters & videos for members to share on WhatsApp, Facebook and
// Instagram. A secretary posts for the committee they run (table
// share_items); every signed-in member sees what is published and taps
// Share to send it through the phone's share sheet.

enum ShareKind { poster, video }

class ShareItem {
  const ShareItem({
    required this.id,
    required this.unitId,
    required this.kind,
    required this.title,
    this.caption = '',
    this.imagePath,
    this.videoUrl,
    this.isPublished = true,
    required this.createdAt,
  });

  final String id;
  final String unitId;
  final ShareKind kind;
  final String title;

  /// The text that goes with it when shared.
  final String caption;

  /// Poster, or a video's cover picture (path in the public bucket).
  final String? imagePath;
  final String? videoUrl;
  final bool isPublished;
  final DateTime createdAt;

  bool get isPoster => kind == ShareKind.poster;

  /// YouTube's own picture when the video is on YouTube and has no cover.
  String? get youtubeThumb {
    final id = youtubeId(videoUrl);
    return id == null ? null : 'https://i.ytimg.com/vi/$id/hqdefault.jpg';
  }

  /// What is sent along: the caption, and the link for a video.
  String get shareText => [
        if (caption.trim().isNotEmpty) caption.trim(),
        if (!isPoster && videoUrl != null) videoUrl!,
      ].join('\n\n');
}

final RegExp _ytId = RegExp(r'(?:youtu\.be/|[?&]v=|/shorts/|/live/|/embed/)([A-Za-z0-9_-]{11})');

String? youtubeId(String? url) => url == null ? null : _ytId.firstMatch(url)?.group(1);

class ShareKit extends ChangeNotifier {
  ShareKit._();

  static final ShareKit instance = ShareKit._();

  List<ShareItem> items = const [];
  bool loading = false;
  bool loaded = false;
  bool failed = false;

  /// Secretaries post for the committee they run.
  bool get canPost => OrgSession.instance.isSecretary;
  String get postingUnitId => OrgSession.instance.unitId;
  bool canEdit(ShareItem i) => canPost && i.unitId == postingUnitId;

  Future<void> load() async {
    if (loading) return;
    loading = true;
    notifyListeners();
    try {
      final rows = await Backend.db
          .from('share_items')
          .select('id, unit_id, kind, title, caption, image_path, video_url, is_published, created_at')
          .order('created_at', ascending: false)
          .limit(200);
      items = [
        for (final r in rows)
          ShareItem(
            id: '${r['id']}',
            unitId: '${r['unit_id']}',
            kind: r['kind'] == 'video' ? ShareKind.video : ShareKind.poster,
            title: '${r['title']}',
            caption: '${r['caption'] ?? ''}',
            imagePath: r['image_path'] as String?,
            videoUrl: r['video_url'] as String?,
            isPublished: r['is_published'] as bool? ?? true,
            createdAt: DateTime.tryParse('${r['created_at']}')?.toLocal() ?? DateTime.now(),
          ),
      ];
      failed = false;
      loaded = true;
    } catch (e) {
      debugPrint('share_items: $e');
      failed = !loaded;
    }
    loading = false;
    notifyListeners();
  }

  /// Saves a new or edited item; uploads [photo] first. Throws on failure.
  Future<void> save(ShareItem item, {PickedPhoto? photo}) async {
    var imagePath = item.imagePath;
    if (photo != null) imagePath = await Backend.uploadPublicPhoto(item.unitId, photo);
    final row = {
      'id': item.id,
      'unit_id': item.unitId,
      'kind': item.kind.name,
      'title': item.title,
      'caption': item.caption,
      'image_path': imagePath,
      'video_url': item.videoUrl,
      'is_published': item.isPublished,
    };
    await Backend.db.from('share_items').upsert(row);
    await load();
  }

  Future<void> setPublished(ShareItem item, bool published) async {
    await Backend.db.from('share_items').update({'is_published': published}).eq('id', item.id);
    await load();
  }

  Future<void> remove(ShareItem item) async {
    final rows = await Backend.db.from('share_items').delete().eq('id', item.id).select('id');
    if (rows.isEmpty) throw StateError('not allowed');
    final path = item.imagePath;
    if (path != null && path.isNotEmpty) {
      try {
        await Backend.db.storage.from(Backend.publicPhotoBucket).remove([path]);
      } catch (_) {
        // The item is gone; a left-over picture does no harm.
      }
    }
    await load();
  }
}

void openShareKit(BuildContext context) {
  Navigator.of(context).push(MaterialPageRoute<void>(
    settings: const RouteSettings(name: 'share-kit'),
    builder: (_) => const ShareKitScreen(),
  ));
}

// ------------------------------------------------------------------ share

Rect? _origin(BuildContext context) {
  final box = context.findRenderObject() as RenderBox?;
  return box == null ? null : box.localToGlobal(Offset.zero) & box.size;
}

Future<void> shareItem(BuildContext context, ShareItem item) async {
  final origin = _origin(context);
  final text = item.shareText;
  // Instagram and Facebook drop text that comes with a picture, so the
  // caption is also put on the clipboard to paste into the post.
  if (text.isNotEmpty) await Clipboard.setData(ClipboardData(text: text));
  try {
    if (item.isPoster) {
      final path = item.imagePath!;
      final res = await http
          .get(Uri.parse(Backend.publicPhotoUrl(path)))
          .timeout(const Duration(seconds: 20));
      if (res.statusCode != 200) throw StateError('HTTP ${res.statusCode}');
      final png = path.toLowerCase().endsWith('.png');
      final file = XFile.fromData(
        res.bodyBytes,
        mimeType: png ? 'image/png' : 'image/jpeg',
        name: png ? 'cpim-poster.png' : 'cpim-poster.jpg',
      );
      await SharePlus.instance.share(ShareParams(
        files: [file],
        text: text.isEmpty ? null : text,
        sharePositionOrigin: origin,
      ));
    } else {
      await SharePlus.instance.share(ShareParams(text: text, sharePositionOrigin: origin));
    }
    if (text.isNotEmpty) {
      showTopToast('Paste it into your post if it does not appear.',
          title: 'Text copied', kind: ToastKind.info, icon: Icons.copy_rounded);
    }
  } catch (e) {
    debugPrint('Share failed: $e');
    showTopToast('Check the internet connection and try again.',
        title: 'Could not share', kind: ToastKind.error);
  }
}

// ----------------------------------------------------------------- screen

enum _Filter { all, posters, videos }

class ShareKitScreen extends StatefulWidget {
  const ShareKitScreen({super.key});

  @override
  State<ShareKitScreen> createState() => _ShareKitScreenState();
}

class _ShareKitScreenState extends State<ShareKitScreen> {
  final _kit = ShareKit.instance;
  _Filter _filter = _Filter.all;

  @override
  void initState() {
    super.initState();
    _kit.load();
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: OrgColors.background,
        floatingActionButton: _kit.canPost
            ? FloatingActionButton.extended(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const ShareItemForm()),
                ),
                backgroundColor: OrgColors.brandRed,
                foregroundColor: Colors.white,
                icon: const Icon(Icons.add_rounded),
                label: const Text('Add'),
              )
            : null,
        body: ListenableBuilder(
          listenable: Listenable.merge([_kit, AppLanguage.instance]),
          builder: (context, _) {
            final shown = [
              for (final i in _kit.items)
                if (_filter == _Filter.all ||
                    (_filter == _Filter.posters) == i.isPoster)
                  i,
            ];
            final posters = _kit.items.where((i) => i.isPoster).length;
            final videos = _kit.items.length - posters;
            return RefreshIndicator(
              color: OrgColors.brandRed,
              onRefresh: _kit.load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.only(bottom: 100 + bottom),
                children: [
                  const _Header(),
                  const SizedBox(height: 14),
                  SizedBox(
                    height: 40,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      children: [
                        _chip('All', _kit.items.length, _Filter.all),
                        _chip('Posters', posters, _Filter.posters),
                        _chip('Videos', videos, _Filter.videos),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (!_kit.loaded && _kit.loading)
                    const Padding(
                      padding: EdgeInsets.only(top: 60),
                      child: Center(child: CircularProgressIndicator(color: OrgColors.brandRed)),
                    )
                  else if (_kit.failed)
                    _Empty(
                      icon: Icons.wifi_off_rounded,
                      title: 'Could not load.',
                      text: 'Check the internet connection and try again.',
                      action: FilledButton(
                        onPressed: _kit.load,
                        style: FilledButton.styleFrom(backgroundColor: OrgColors.brandRed),
                        child: const Text('Try again'),
                      ),
                    )
                  else if (shown.isEmpty)
                    _Empty(
                      icon: Icons.campaign_rounded,
                      title: 'Nothing to share yet.',
                      text: _kit.canPost
                          ? 'Tap Add to post a poster or a video for members to share.'
                          : 'Posters and videos from the party will appear here.',
                    )
                  else
                    for (final i in shown)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                        child: _ItemCard(item: i),
                      ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _chip(String label, int count, _Filter f) {
    final selected = _filter == f;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text('${tr(label)} $count'),
        selected: selected,
        onSelected: (_) => setState(() => _filter = f),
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

class _Header extends StatelessWidget {
  const _Header();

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
            child: Icon(Icons.campaign_rounded, size: 150, color: Colors.white.withValues(alpha: 0.08)),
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
                      'Posters & videos',
                      style: TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800, height: 1.2),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Share the party’s posters and videos on WhatsApp, Facebook and Instagram.',
                      style: TextStyle(color: Colors.white.withValues(alpha: 0.86), fontSize: 14, height: 1.4),
                    ),
                    const SizedBox(height: 12),
                    const Row(
                      children: [
                        _AppDot(color: Color(0xFF25D366), icon: Icons.chat_rounded),
                        SizedBox(width: 6),
                        _AppDot(color: Color(0xFF1877F2), icon: Icons.facebook_rounded),
                        SizedBox(width: 6),
                        _AppDot(color: Color(0xFFE1306C), icon: Icons.camera_alt_rounded),
                      ],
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

class _AppDot extends StatelessWidget {
  const _AppDot({required this.color, required this.icon});

  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        child: Icon(icon, color: Colors.white, size: 17),
      );
}

class _Empty extends StatelessWidget {
  const _Empty({required this.icon, required this.title, required this.text, this.action});

  final IconData icon;
  final String title;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 40, 28, 0),
      child: Column(
        children: [
          Icon(icon, size: 44, color: OrgColors.muted),
          const SizedBox(height: 12),
          Text(title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(text, textAlign: TextAlign.center, style: const TextStyle(color: OrgColors.muted)),
          if (action != null) ...[const SizedBox(height: 16), action!],
        ],
      ),
    );
  }
}

class _ItemCard extends StatelessWidget {
  const _ItemCard({required this.item});

  final ShareItem item;

  @override
  Widget build(BuildContext context) {
    final kit = ShareKit.instance;
    final repo = OrgRepository.instance;
    final from = repo.hasUnit(item.unitId) ? repo.unit(item.unitId).name : '';
    return Container(
      decoration: BoxDecoration(
        color: OrgColors.cardTop,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: OrgColors.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Picture(item: item),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 8, 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          _KindPill(kind: item.kind),
                          if (!item.isPublished) ...[
                            const SizedBox(width: 6),
                            const _HiddenPill(),
                          ],
                        ],
                      ),
                      const SizedBox(height: 6),
                      m.Text(
                        item.title,
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, height: 1.35),
                      ),
                      if (item.caption.trim().isNotEmpty) ...[
                        const SizedBox(height: 4),
                        m.Text(
                          item.caption.trim(),
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: OrgColors.muted, fontSize: 13.5, height: 1.4),
                        ),
                      ],
                      const SizedBox(height: 6),
                      m.Text(
                        [if (from.isNotEmpty) from, relativeDay(item.createdAt)].join(' · '),
                        style: const TextStyle(color: OrgColors.muted, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                if (kit.canEdit(item))
                  IconButton(
                    tooltip: tr('More'),
                    onPressed: () => _showItemActions(context, item),
                    icon: const Icon(Icons.more_vert_rounded, color: OrgColors.muted),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
            child: Row(
              children: [
                Expanded(
                  child: Builder(
                    builder: (button) => FilledButton.icon(
                      onPressed: () => shareItem(button, item),
                      style: orgFilledButton,
                      icon: const Icon(Icons.share_rounded, size: 19),
                      label: const Text('Share'),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                if (!item.isPoster)
                  IconButton.outlined(
                    tooltip: tr('Watch'),
                    onPressed: () => openLink(context, item.videoUrl!),
                    icon: const Icon(Icons.play_arrow_rounded, color: OrgColors.brandRed),
                  ),
                if (item.shareText.isNotEmpty)
                  IconButton.outlined(
                    tooltip: tr('Copy text'),
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: item.shareText));
                      showTopToast('Text copied.', kind: ToastKind.info, icon: Icons.copy_rounded);
                    },
                    icon: const Icon(Icons.copy_rounded, color: OrgColors.brandRed),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Picture extends StatelessWidget {
  const _Picture({required this.item});

  final ShareItem item;

  @override
  Widget build(BuildContext context) {
    final path = item.imagePath;
    final Widget picture;
    if (path != null && path.isNotEmpty) {
      picture = item.isPoster
          ? ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 520),
              child: ColoredBox(
                color: const Color(0xFF1C0505),
                child: Image.network(
                  Backend.publicPhotoUrl(path),
                  fit: BoxFit.contain,
                  width: double.infinity,
                  cacheWidth: 1000,
                  loadingBuilder: (context, child, progress) => progress == null
                      ? child
                      : const AspectRatio(
                          aspectRatio: 4 / 5,
                          child: Center(child: CircularProgressIndicator(color: Colors.white54)),
                        ),
                  errorBuilder: (_, __, ___) => const AspectRatio(
                    aspectRatio: 4 / 5,
                    child: Icon(Icons.broken_image_rounded, color: Colors.white38, size: 40),
                  ),
                ),
              ),
            )
          : AspectRatio(aspectRatio: 16 / 9, child: PublicImage(path, cacheWidth: 1000));
    } else if (item.youtubeThumb != null) {
      picture = AspectRatio(
        aspectRatio: 16 / 9,
        child: Image.network(item.youtubeThumb!, fit: BoxFit.cover),
      );
    } else {
      picture = const AspectRatio(
        aspectRatio: 16 / 9,
        child: ColoredBox(
          color: Color(0xFF2B0303),
          child: Icon(Icons.smart_display_rounded, color: Colors.white38, size: 48),
        ),
      );
    }
    if (item.isPoster) return picture;
    return GestureDetector(
      onTap: () => openLink(context, item.videoUrl!),
      child: Stack(
        alignment: Alignment.center,
        children: [
          picture,
          Container(
            width: 58,
            height: 40,
            decoration: BoxDecoration(
              color: const Color(0xE6FF0000),
              borderRadius: BorderRadius.circular(11),
            ),
            child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 30),
          ),
        ],
      ),
    );
  }
}

class _KindPill extends StatelessWidget {
  const _KindPill({required this.kind});

  final ShareKind kind;

  @override
  Widget build(BuildContext context) {
    final poster = kind == ShareKind.poster;
    final color = poster ? OrgColors.brandRed : OrgColors.info;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(poster ? Icons.image_rounded : Icons.smart_display_rounded, size: 14, color: color),
          const SizedBox(width: 4),
          Text(poster ? 'Poster' : 'Video',
              style: TextStyle(color: color, fontSize: 11.5, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

class _HiddenPill extends StatelessWidget {
  const _HiddenPill();

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: OrgColors.muted.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(8),
        ),
        child: const Text('Hidden',
            style: TextStyle(color: OrgColors.muted, fontSize: 11.5, fontWeight: FontWeight.w700)),
      );
}

Future<void> _showItemActions(BuildContext context, ShareItem item) async {
  final choice = await showOrgSheet<String>(
    context,
    OrgSheet(
      title: item.isPoster ? 'Poster' : 'Video',
      subtitle: item.title,
      children: [
        ListTile(
          leading: const Icon(Icons.edit_rounded, color: OrgColors.brandRed),
          title: const Text('Edit'),
          onTap: () => Navigator.of(context).pop('edit'),
        ),
        ListTile(
          leading: Icon(
            item.isPublished ? Icons.visibility_off_rounded : Icons.visibility_rounded,
            color: OrgColors.brandRed,
          ),
          title: Text(item.isPublished ? 'Hide from members' : 'Show to members'),
          onTap: () => Navigator.of(context).pop('toggle'),
        ),
        ListTile(
          leading: const Icon(Icons.delete_outline_rounded, color: OrgColors.brandRed),
          title: const Text('Remove'),
          onTap: () => Navigator.of(context).pop('remove'),
        ),
      ],
    ),
  );
  if (choice == null || !context.mounted) return;
  final kit = ShareKit.instance;
  try {
    switch (choice) {
      case 'edit':
        await Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => ShareItemForm(existing: item)),
        );
      case 'toggle':
        await kit.setPublished(item, !item.isPublished);
        showTopToast(item.isPublished ? 'Hidden from members.' : 'Now shown to members.');
      case 'remove':
        if (await confirmRemove(context, item.isPoster ? 'Remove this poster?' : 'Remove this video?')) {
          await kit.remove(item);
          showTopToast('Removed.');
        }
    }
  } catch (e) {
    debugPrint('share item action: $e');
    showTopToast('Check the internet connection and try again.',
        title: 'Could not save', kind: ToastKind.error);
  }
}

// ------------------------------------------------------------------- form

class ShareItemForm extends StatefulWidget {
  const ShareItemForm({super.key, this.existing});

  final ShareItem? existing;

  @override
  State<ShareItemForm> createState() => _ShareItemFormState();
}

class _ShareItemFormState extends State<ShareItemForm> {
  late final ShareItem? _old = widget.existing;
  late ShareKind _kind = _old?.kind ?? ShareKind.poster;
  late final _title = TextEditingController(text: _old?.title ?? '');
  late final _caption = TextEditingController(text: _old?.caption ?? '');
  late final _link = TextEditingController(text: _old?.videoUrl ?? '');
  late bool _published = _old?.isPublished ?? true;
  late String? _savedPhoto = _old?.imagePath;
  PickedPhoto? _photo;
  bool _saving = false;
  final Map<String, String> _errors = {};

  @override
  void dispose() {
    _title.dispose();
    _caption.dispose();
    _link.dispose();
    super.dispose();
  }

  bool get _poster => _kind == ShareKind.poster;
  bool get _hasPhoto => _photo != null || (_savedPhoto?.isNotEmpty ?? false);

  Future<void> _pick() async {
    final p = await pickOnePhoto(context);
    if (p != null) setState(() => _photo = p);
  }

  Future<void> _save() async {
    _errors.clear();
    final title = _title.text.trim();
    var link = _link.text.trim();
    if (title.isEmpty) _errors['title'] = 'Write a title.';
    if (_poster && !_hasPhoto) _errors['photo'] = 'Choose the poster picture.';
    if (!_poster) {
      if (link.isNotEmpty && !link.startsWith('http')) link = 'https://$link';
      if (link.startsWith('http://')) link = link.replaceFirst('http://', 'https://');
      if (link.isEmpty) {
        _errors['link'] = 'Paste the video link.';
      } else if (Uri.tryParse(link)?.host.contains('.') != true) {
        _errors['link'] = 'This does not look like a web address.';
      }
    }
    if (_errors.isNotEmpty) {
      setState(() {});
      return;
    }
    setState(() => _saving = true);
    final kit = ShareKit.instance;
    final item = ShareItem(
      id: _old?.id ?? Backend.newId(),
      unitId: _old?.unitId ?? kit.postingUnitId,
      kind: _kind,
      title: title,
      caption: _caption.text.trim(),
      imagePath: _savedPhoto,
      videoUrl: _poster ? null : link,
      isPublished: _published,
      createdAt: _old?.createdAt ?? DateTime.now(),
    );
    try {
      await kit.save(item, photo: _photo);
    } catch (e) {
      debugPrint('Could not save share item: $e');
      if (mounted) {
        setState(() => _saving = false);
        showOrgSnack(context, 'Could not save. Check your connection and try again.');
      }
      return;
    }
    if (!mounted) return;
    showTopToast(_old == null ? (_published ? 'Posted for members.' : 'Saved as hidden.') : 'Saved.');
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final unitId = _old?.unitId ?? ShareKit.instance.postingUnitId;
    final unitName = repo.hasUnit(unitId) ? repo.unit(unitId).name : '';
    return Scaffold(
      backgroundColor: OrgColors.background,
      appBar: AppBar(
        backgroundColor: OrgColors.background,
        surfaceTintColor: Colors.transparent,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_old == null ? 'Add for sharing' : 'Edit',
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
            if (unitName.isNotEmpty)
              m.Text(unitName, style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
          ],
        ),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 8, 16, 24 + MediaQuery.paddingOf(context).bottom),
        children: [
          if (_old == null) ...[
            SegmentedButton<ShareKind>(
              showSelectedIcon: false,
              style: SegmentedButton.styleFrom(
                selectedBackgroundColor: OrgColors.brandRed,
                selectedForegroundColor: Colors.white,
              ),
              segments: const [
                ButtonSegment(value: ShareKind.poster, icon: Icon(Icons.image_rounded), label: Text('Poster')),
                ButtonSegment(value: ShareKind.video, icon: Icon(Icons.smart_display_rounded), label: Text('Video')),
              ],
              selected: {_kind},
              onSelectionChanged: (s) => setState(() {
                _kind = s.first;
                _errors.clear();
              }),
            ),
            const SizedBox(height: 14),
          ],
          _PhotoPicker(
            picked: _photo,
            savedPath: _savedPhoto,
            label: _poster ? 'Choose the poster' : 'Cover picture (optional)',
            hint: _poster ? null : 'Without one, the YouTube picture is used.',
            error: _errors['photo'],
            onPick: _pick,
            onClear: () => setState(() {
              _photo = null;
              _savedPhoto = null;
            }),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _title,
            maxLines: 2,
            minLines: 1,
            textCapitalization: TextCapitalization.sentences,
            decoration: orgInput('Title', icon: Icons.title_rounded)
                .copyWith(errorText: trn(_errors['title'])),
          ),
          if (!_poster) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _link,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: orgInput('Video link', hint: 'https://youtube.com/…', icon: Icons.link_rounded)
                  .copyWith(errorText: trn(_errors['link'])),
            ),
          ],
          const SizedBox(height: 12),
          TextField(
            controller: _caption,
            minLines: 4,
            maxLines: 10,
            textCapitalization: TextCapitalization.sentences,
            decoration: orgInput('Text to send with it (optional)',
                    hint: 'Message, hashtags…')
                .copyWith(alignLabelWithHint: true),
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            activeThumbColor: OrgColors.brandRed,
            title: const Text('Show to members'),
            subtitle: const Text('Turn off to save it without publishing'),
            value: _published,
            onChanged: (v) => setState(() => _published = v),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _saving ? null : _save,
            style: orgFilledButton,
            child: _saving
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white),
                  )
                : Text(_old == null ? (_published ? 'Post for members' : 'Save as hidden') : 'Save'),
          ),
        ],
      ),
    );
  }
}

class _PhotoPicker extends StatelessWidget {
  const _PhotoPicker({
    required this.picked,
    required this.savedPath,
    required this.label,
    required this.onPick,
    required this.onClear,
    this.hint,
    this.error,
  });

  final PickedPhoto? picked;
  final String? savedPath;
  final String label;
  final String? hint;
  final String? error;
  final VoidCallback onPick;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final has = picked != null || (savedPath?.isNotEmpty ?? false);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          onTap: onPick,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: has
                ? Stack(
                    children: [
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 360),
                        child: ColoredBox(
                          color: const Color(0xFF1C0505),
                          child: SizedBox(
                            width: double.infinity,
                            child: picked != null
                                ? Image.memory(picked!.bytes, fit: BoxFit.contain)
                                : Image.network(Backend.publicPhotoUrl(savedPath!), fit: BoxFit.contain),
                          ),
                        ),
                      ),
                      Positioned(
                        top: 8,
                        right: 8,
                        child: CircleAvatar(
                          radius: 17,
                          backgroundColor: Colors.black54,
                          child: IconButton(
                            padding: EdgeInsets.zero,
                            tooltip: tr('Remove photo'),
                            onPressed: onClear,
                            icon: const Icon(Icons.close_rounded, color: Colors.white, size: 18),
                          ),
                        ),
                      ),
                    ],
                  )
                : Container(
                    width: double.infinity,
                    height: 170,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      border: Border.all(color: error == null ? OrgColors.line : OrgColors.brandRed),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.add_photo_alternate_rounded, color: OrgColors.brandRed, size: 36),
                        const SizedBox(height: 6),
                        Text(label, style: const TextStyle(color: OrgColors.muted, fontWeight: FontWeight.w600)),
                        if (hint != null) ...[
                          const SizedBox(height: 2),
                          Text(hint!, style: const TextStyle(color: OrgColors.muted, fontSize: 12)),
                        ],
                      ],
                    ),
                  ),
          ),
        ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 12),
            child: Text(error!, style: const TextStyle(color: OrgColors.brandRed, fontSize: 12)),
          ),
      ],
    );
  }
}
