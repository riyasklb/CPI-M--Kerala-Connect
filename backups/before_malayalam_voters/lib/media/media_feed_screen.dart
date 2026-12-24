import 'dart:async';

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;

import '../home/party_style.dart';
import '../home/visitor/visitor_widgets.dart' show openLink;
import '../l10n/l10n.dart';
import '../organisation/org_ui.dart' show orgInput, showOrgSheet, OrgSheet;
import '../organisation/utils/org_format.dart';
import '../organisation/widgets/top_toast.dart';
import 'package:skeletonizer/skeletonizer.dart' show Skeleton, Skeletonizer;
import 'media_accounts_screen.dart' show openMediaAccounts;
import 'media_archive_screen.dart' show openMediaArchive;
import 'media_compose_screen.dart';
import 'media_reach_screen.dart' show openMediaReach;
import 'media_skeletons.dart';
import 'media_store.dart';

const Color whatsappGreen = Color(0xFF1FAF55);

void openMediaFeed(BuildContext context) {
  Navigator.of(context).push(MaterialPageRoute<void>(
    settings: const RouteSettings(name: 'media-feed'),
    builder: (_) => const MediaFeedScreen(),
  ));
}

/// One post on its own page (from Older posts).
void openMediaPost(BuildContext context, MediaPost post) {
  Navigator.of(context).push(MaterialPageRoute<void>(
    builder: (_) => Scaffold(
      backgroundColor: Pal.page,
      appBar: AppBar(backgroundColor: Pal.page, surfaceTintColor: Colors.transparent),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
        children: [MediaPostCard(post: post)],
      ),
    ),
  ));
}

String _counts(MediaStore s) => tr('{#0} new to share · {#1} shared')
    .replaceFirst('{#0}', '${s.toShare}')
    .replaceFirst('{#1}', '${s.sharedCount}');

/// Flow 1: all of the last 30 days. To share first, then what you shared.
class MediaFeedScreen extends StatefulWidget {
  const MediaFeedScreen({super.key});

  @override
  State<MediaFeedScreen> createState() => _MediaFeedScreenState();
}

class _MediaFeedScreenState extends State<MediaFeedScreen> {
  final _store = MediaStore.instance;

  @override
  void initState() {
    super.initState();
    unawaited(_store.load());
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return ListenableBuilder(
      listenable: Listenable.merge([_store, AppLanguage.instance]),
      builder: (context, _) {
        final toShare = [for (final p in _store.live) if (!p.shared) p];
        final done = [for (final p in _store.live) if (p.shared) p];
        return Scaffold(
          backgroundColor: Pal.page,
          appBar: AppBar(
            backgroundColor: Pal.page,
            surfaceTintColor: Colors.transparent,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text("Today's posts", style: Pal.serif(size: 19, weight: FontWeight.w600)),
                m.Text(_counts(_store), style: const TextStyle(fontFamily: Pal.sansFont, fontFamilyFallback: Pal.sansFallback, color: Pal.muted, fontSize: 12, fontWeight: FontWeight.w400)),
              ],
            ),
          ),
          floatingActionButton: _store.canPost
              ? FloatingActionButton.extended(
                  onPressed: () => openMediaCompose(context),
                  backgroundColor: Pal.red,
                  foregroundColor: Colors.white,
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('New post'),
                )
              : null,
          body: RefreshIndicator(
            color: Pal.red,
            onRefresh: _store.load,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(16, 4, 16, 100 + bottom),
              children: [
                for (final p in _store.pending)
                  Padding(padding: const EdgeInsets.only(bottom: 12), child: PendingPostCard(post: p)),
                if (!_store.loaded && _store.loading)
                  MediaSkeleton(
                    child: Column(children: [
                      for (var i = 0; i < 3; i++)
                        Padding(padding: const EdgeInsets.only(bottom: 14), child: MediaPostCard(post: fakePost(i))),
                    ]),
                  )
                else if (_store.failed)
                  MediaEmpty(
                    icon: Icons.wifi_off_rounded,
                    title: 'Could not load.',
                    text: 'Check the internet connection and try again.',
                    action: FilledButton(
                      onPressed: _store.load,
                      style: FilledButton.styleFrom(backgroundColor: Pal.red),
                      child: const Text('Try again'),
                    ),
                  )
                else if (_store.live.isEmpty)
                  const MediaEmpty(
                    icon: Icons.campaign_outlined,
                    title: 'Nothing new to share.',
                    text: 'Posts from your committees will appear here.',
                  )
                else ...[
                  for (final p in toShare)
                    Padding(padding: const EdgeInsets.only(bottom: 14), child: MediaPostCard(post: p)),
                  if (done.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(2, 8, 0, 10),
                      child: Row(children: [
                        const Icon(Icons.check_circle_rounded, color: whatsappGreen, size: 18),
                        const SizedBox(width: 6),
                        Text('Shared', style: Pal.serif(size: 17, weight: FontWeight.w600)),
                      ]),
                    ),
                    for (final p in done)
                      Padding(padding: const EdgeInsets.only(bottom: 14), child: MediaPostCard(post: p)),
                  ],
                  Padding(
                    padding: const EdgeInsets.fromLTRB(6, 4, 6, 0),
                    child: m.Text(shareTrackingNote,
                        textAlign: TextAlign.center, style: const TextStyle(color: Pal.muted, fontSize: 12)),
                  ),
                ],
                const SizedBox(height: 8),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 4,
                  children: [
                    TextButton.icon(
                      onPressed: () => openMediaArchive(context),
                      style: TextButton.styleFrom(foregroundColor: Pal.inkSoft),
                      icon: const Icon(Icons.inventory_2_outlined, size: 18),
                      label: const Text('Older posts'),
                    ),
                    TextButton.icon(
                      onPressed: () => openMediaAccounts(context),
                      style: TextButton.styleFrom(foregroundColor: Pal.inkSoft),
                      icon: const Icon(Icons.verified_outlined, size: 18),
                      label: const Text('Official accounts'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// The top of the Media tab: the newest posts to share.
class TodayPostsSection extends StatefulWidget {
  const TodayPostsSection({super.key});

  @override
  State<TodayPostsSection> createState() => _TodayPostsSectionState();
}

class _TodayPostsSectionState extends State<TodayPostsSection> {
  final _store = MediaStore.instance;

  @override
  void initState() {
    super.initState();
    if (!_store.loaded) {
      unawaited(_store.load());
    } else {
      unawaited(_store.markSeen());
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([_store, AppLanguage.instance]),
      builder: (context, _) {
        final first = [for (final p in _store.live) if (!p.shared) p].take(2).toList();
        final more = _store.live.length - first.length;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Container(
                          width: 3.5,
                          height: 20,
                          decoration: BoxDecoration(color: Pal.red, borderRadius: BorderRadius.circular(2)),
                        ),
                        const SizedBox(width: 12),
                        Flexible(child: Text("Today's posts", style: Pal.serif(size: 20.5))),
                      ]),
                      const SizedBox(height: 2),
                      m.Text(_counts(_store), style: const TextStyle(color: Pal.muted, fontSize: 12.5)),
                    ],
                  ),
                ),
                if (_store.canPost)
                  FilledButton.icon(
                    onPressed: () => openMediaCompose(context),
                    style: FilledButton.styleFrom(
                      backgroundColor: Pal.red,
                      visualDensity: VisualDensity.compact,
                      shape: const StadiumBorder(),
                    ),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('New post'),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            for (final p in _store.pending)
              Padding(padding: const EdgeInsets.only(bottom: 12), child: PendingPostCard(post: p)),
            if (!_store.loaded && _store.loading)
              MediaSkeleton(child: MediaPostCard(post: fakePost(0)))
            else if (first.isEmpty)
              PaperCard(
                onTap: _store.live.isEmpty ? null : () => openMediaFeed(context),
                padding: const EdgeInsets.all(18),
                child: Row(children: [
                  const ModuleBadge(icon: Icons.check_rounded, color: whatsappGreen, size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      _store.live.isEmpty ? 'Posts from your committees will appear here.' : 'All shared. Well done, comrade.',
                      style: const TextStyle(color: Pal.inkSoft, fontSize: 13, height: 1.4),
                    ),
                  ),
                ]),
              )
            else
              for (final p in first)
                Padding(padding: const EdgeInsets.only(bottom: 12), child: MediaPostCard(post: p)),
            // Always here: older posts and the official accounts are inside.
            TextButton(
              onPressed: () => openMediaFeed(context),
              style: TextButton.styleFrom(foregroundColor: Pal.red),
              child: m.Text(
                  more > 0
                      ? tr('See all posts ({#0})').replaceFirst('{#0}', '${_store.live.length}')
                      : tr('See all posts'),
                  style: const TextStyle(fontWeight: FontWeight.w600)),
            ),
          ],
        );
      },
    );
  }
}

/// One post: who it is from, the picture, the caption, and Share.
class MediaPostCard extends StatelessWidget {
  const MediaPostCard({super.key, required this.post});

  final MediaPost post;

  @override
  Widget build(BuildContext context) {
    final color = levelColor(post.unitLevel);
    final store = MediaStore.instance;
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
            padding: EdgeInsets.fromLTRB(14, 12, store.canPost ? 2 : 14, 10),
            child: Row(
              children: [
                Container(width: 4, height: 32, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2))),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(post.unitName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: color, fontWeight: FontWeight.w600, fontSize: 13)),
                      m.Text(
                        [
                          if (post.allKerala && post.unitLevel != 'state') tr('Shared to all Kerala') else tr(levelLabel(post.unitLevel)),
                          if (post.isToday) '${tr('Today')} ${formatTime(post.publishAt)}' else relativeDay(post.publishAt),
                        ].join(' · '),
                        style: const TextStyle(color: Pal.muted, fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
                if (post.shared) const _SharedTick(),
                if (store.canPost)
                  IconButton(
                    tooltip: tr('Options'),
                    visualDensity: VisualDensity.compact,
                    onPressed: () => showPostOptions(context, post),
                    icon: const Icon(Icons.more_vert_rounded, color: Pal.muted, size: 20),
                  ),
              ],
            ),
          ),
          _Visual(post: post),
          if (post.caption.trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
              child: _Caption(text: post.caption.trim(), big: post.kind == MediaKind.notice),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            child: Row(
              children: [
                Expanded(
                  child: Skeleton.leaf(
                    child: Builder(
                    builder: (button) => FilledButton.icon(
                      onPressed: () => store.share(button, post, ShareChannel.whatsapp),
                      style: FilledButton.styleFrom(
                        backgroundColor: whatsappGreen,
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
                ),
                const SizedBox(width: 8),
                Skeleton.leaf(
                  child: Builder(
                  builder: (button) => SizedBox(
                    width: 50,
                    height: 50,
                    child: OutlinedButton(
                      onPressed: () => _showWhereToShare(button, post),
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
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SharedTick extends StatelessWidget {
  const _SharedTick();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(color: whatsappGreen.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
      child: const Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.check_rounded, size: 15, color: whatsappGreen),
        SizedBox(width: 3),
        Text('Shared', style: TextStyle(color: whatsappGreen, fontWeight: FontWeight.w600, fontSize: 11.5)),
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

/// The poster, or a video's picture: tap a video to play it.
class _Visual extends StatelessWidget {
  const _Visual({required this.post});

  final MediaPost post;

  @override
  Widget build(BuildContext context) {
    if (post.kind == MediaKind.notice) return const SizedBox.shrink();
    final url = post.pictureUrl;
    final picture = url == null
        ? Skeleton.leaf(
            child: Container(
              height: 190,
              color: Pal.redSoft,
              alignment: Alignment.center,
              child: Icon(post.isVideo ? Icons.smart_display_rounded : Icons.image_outlined, size: 48, color: Pal.red),
            ),
          )
        : ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 460, minHeight: 170),
            child: Image.network(
              url,
              fit: post.isVideo ? BoxFit.cover : BoxFit.contain,
              width: double.infinity,
              cacheWidth: 1080,
              loadingBuilder: (c, child, p) => p == null
                  ? child
                  : Skeletonizer(
                      effect: mediaShimmer,
                      child: Skeleton.leaf(child: Container(height: 230, color: Pal.cream)),
                    ),
              errorBuilder: (c, e, s) => Container(
                  height: 190, color: Pal.cream, alignment: Alignment.center, child: const Icon(Icons.broken_image_outlined, color: Pal.muted)),
            ),
          );
    return GestureDetector(
      onTap: post.isVideo && post.watchUrl != null ? () => openLink(context, post.watchUrl!) : null,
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

/// The share icon: Status, Facebook or Instagram, or anything else.
Future<void> _showWhereToShare(BuildContext anchor, MediaPost post) async {
  final poster = post.kind == MediaKind.poster;
  final choice = await showOrgSheet<ShareChannel>(
    anchor,
    OrgSheet(
      title: 'Where to share?',
      subtitle: tr('The caption is copied, so you can paste it.'),
      children: [
        _SheetOption(
          icon: Icons.donut_large_rounded,
          color: whatsappGreen,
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
  await MediaStore.instance.share(anchor, post, choice);
}

/// For secretaries and media admins: Reach, Share to all Kerala, Remove.
Future<void> showPostOptions(BuildContext context, MediaPost post, {VoidCallback? onChanged}) async {
  final store = MediaStore.instance;
  final canAllKerala = store.isStateTeam && post.unitLevel != 'state' && !post.allKerala && post.isLive;
  final action = await showOrgSheet<String>(
    context,
    OrgSheet(
      title: post.unitName,
      subtitle: post.caption.trim().isEmpty ? null : post.caption.trim().split('\n').first,
      children: [
        if (post.isLive)
          _SheetOption(
            icon: Icons.insights_rounded,
            color: Pal.media,
            title: 'Reach',
            subtitle: 'How many opened and shared it',
            onTap: (c) => Navigator.of(c).pop('reach'),
          ),
        if (canAllKerala)
          _SheetOption(
            icon: Icons.campaign_rounded,
            color: Pal.red,
            title: 'Share to all Kerala',
            subtitle: tr('Reaches members in every district, marked "from {0}"').replaceFirst('{0}', tr(post.unitName)),
            onTap: (c) => Navigator.of(c).pop('kerala'),
          ),
        if (post.canManage)
          _SheetOption(
            icon: Icons.delete_outline_rounded,
            color: Pal.redDeep,
            title: 'Remove post',
            subtitle: 'Taken out of every feed',
            onTap: (c) => Navigator.of(c).pop('remove'),
          ),
      ],
    ),
  );
  if (action == null || !context.mounted) return;
  switch (action) {
    case 'reach':
      openMediaReach(context, post);
    case 'kerala':
      final yes = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Share to all Kerala?'),
          content: m.Text(tr('Members in every district will get it, marked "from {0}". They are notified now.')
              .replaceFirst('{0}', tr(post.unitName))),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              style: FilledButton.styleFrom(backgroundColor: Pal.red),
              child: const Text('Share to all Kerala'),
            ),
          ],
        ),
      );
      if (yes != true) return;
      try {
        await store.shareToAllKerala(post.id);
        showTopToast('Every district gets it now.', title: 'Shared to all Kerala', kind: ToastKind.success);
        onChanged?.call();
      } on MediaError catch (e) {
        showTopToast(e.message, title: 'Not shared', kind: ToastKind.error);
      }
    case 'remove':
      if (!context.mounted) return;
      final done = await _confirmRemove(context, post);
      if (done) onChanged?.call();
  }
}

Future<bool> _confirmRemove(BuildContext context, MediaPost post) async {
  final reason = TextEditingController();
  final yes = await showDialog<bool>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, setState) {
        final ok = post.isMine || reason.text.trim().length >= 3;
        return AlertDialog(
          title: const Text('Remove this post?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text("It is taken out of every member's feed and can't be shared any more.",
                  style: TextStyle(color: Pal.inkSoft, height: 1.4)),
              if (!post.isMine) ...[
                const SizedBox(height: 14),
                TextField(
                  controller: reason,
                  autofocus: true,
                  minLines: 2,
                  maxLines: 4,
                  onChanged: (_) => setState(() {}),
                  decoration: orgInput('Reason', hint: 'The date is wrong; fix it and post again.'),
                ),
                const SizedBox(height: 6),
                const Text('The person who posted it is told, with this reason.',
                    style: TextStyle(color: Pal.muted, fontSize: 12)),
              ],
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
            FilledButton(
              onPressed: ok ? () => Navigator.pop(c, true) : null,
              style: FilledButton.styleFrom(backgroundColor: Pal.redDeep),
              child: const Text('Remove'),
            ),
          ],
        );
      },
    ),
  );
  final text = reason.text.trim();
  reason.dispose();
  if (yes != true) return false;
  try {
    await MediaStore.instance.remove(post.id, text);
    showTopToast(post.isMine ? 'Your post was removed.' : 'Removed. The person who posted it has been told.',
        kind: ToastKind.success);
    return true;
  } on MediaError catch (e) {
    showTopToast(e.message, title: 'Not removed', kind: ToastKind.error);
    return false;
  }
}

class _SheetOption extends StatelessWidget {
  const _SheetOption({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final void Function(BuildContext) onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Pal.paper,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => onTap(context),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: Pal.line)),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(color: color.withValues(alpha: 0.12), shape: BoxShape.circle),
                  child: Icon(icon, color: color, size: 21),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15, color: Pal.ink)),
                      m.Text(tr(subtitle), style: const TextStyle(color: Pal.muted, fontSize: 12.5)),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded, color: Pal.muted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// My own post in its 5-minute undo window, or scheduled for later.
class PendingPostCard extends StatefulWidget {
  const PendingPostCard({super.key, required this.post});

  final MediaPost post;

  @override
  State<PendingPostCard> createState() => _PendingPostCardState();
}

class _PendingPostCardState extends State<PendingPostCard> {
  Timer? _tick;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (DateTime.now().isAfter(widget.post.publishAt)) {
        _tick?.cancel();
        unawaited(MediaStore.instance.load());
      }
      setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _undo() async {
    setState(() => _busy = true);
    try {
      await MediaStore.instance.cancel(widget.post.id);
      showTopToast('Nothing was sent.', title: 'Post undone', kind: ToastKind.success);
    } on MediaError catch (e) {
      showTopToast(e.message, title: 'Not undone', kind: ToastKind.error);
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final left = widget.post.publishAt.difference(DateTime.now());
    final soon = left.inMinutes < 6;
    final clock = '${left.inMinutes.clamp(0, 99)}:${twoDigits(left.inSeconds.remainder(60).clamp(0, 59))}';
    return PaperCard(
      color: Pal.goldSoft,
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      child: Row(
        children: [
          Icon(soon ? Icons.timer_outlined : Icons.schedule_send_rounded, color: Pal.gold),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                m.Text(
                  soon
                      ? tr('Goes live in {0}').replaceFirst('{0}', clock)
                      : tr('Scheduled for {0}')
                          .replaceFirst('{0}', '${relativeDay(widget.post.publishAt)} ${formatTime(widget.post.publishAt)}'),
                  style: const TextStyle(fontWeight: FontWeight.w600, color: Pal.ink),
                ),
                m.Text(
                  widget.post.caption.trim().isEmpty ? tr(levelLabel(widget.post.unitLevel)) : widget.post.caption.trim(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Pal.muted, fontSize: 12.5),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: _busy ? null : _undo,
            style: TextButton.styleFrom(foregroundColor: Pal.red),
            child: Text(soon ? 'Undo' : 'Cancel', style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }
}

class MediaEmpty extends StatelessWidget {
  const MediaEmpty({super.key, required this.icon, required this.title, required this.text, this.action});

  final IconData icon;
  final String title;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 50, 28, 10),
      child: Column(
        children: [
          Icon(icon, size: 44, color: Pal.muted),
          const SizedBox(height: 12),
          Text(title, textAlign: TextAlign.center, style: const TextStyle(fontFamily: Pal.serifFont, fontFamilyFallback: Pal.serifFallback, letterSpacing: -0.3, fontSize: 16, fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text(text, textAlign: TextAlign.center, style: const TextStyle(color: Pal.muted)),
          if (action != null) ...[const SizedBox(height: 16), action!],
        ],
      ),
    );
  }
}
