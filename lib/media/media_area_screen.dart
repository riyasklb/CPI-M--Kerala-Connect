import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;
import 'package:skeletonizer/skeletonizer.dart' show Skeleton;

import '../home/page_bar.dart' show PageTitle;
import '../home/party_style.dart';
import '../l10n/l10n.dart';
import '../organisation/utils/org_format.dart';
import '../access/access_hub_screen.dart' show AccessJob, AccessService;
import 'media_feed_screen.dart' show MediaEmpty, showPostOptions;
import 'media_reach_screen.dart' show openMediaReach;
import 'media_skeletons.dart';
import 'media_store.dart';

void openMediaArea(BuildContext context) {
  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const MediaAreaScreen()));
}

/// Flow 4: every post in my committee and below, newest first, with how it
/// did. Tap for Reach; ⋮ to remove (with a reason) or, for the State team,
/// to share a good one to all Kerala. No approval queue.
class MediaAreaScreen extends StatefulWidget {
  const MediaAreaScreen({super.key});

  @override
  State<MediaAreaScreen> createState() => _MediaAreaScreenState();
}

class _MediaAreaScreenState extends State<MediaAreaScreen> {
  final _store = MediaStore.instance;
  late Future<List<MediaPost>> _load = _store.areaPosts();

  Future<void> _reload() async {
    setState(() => _load = _store.areaPosts());
    try {
      await _load;
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final units = _store.postUnits.map((u) => tr(u.name)).join(' · ');
    return Scaffold(
      backgroundColor: Pal.page,
      appBar: AppBar(
        backgroundColor: Pal.page,
        surfaceTintColor: Colors.transparent,
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const PageTitle('Posts in my area'),
          m.Text(units, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontFamily: Pal.sansFont, fontFamilyFallback: Pal.sansFallback, color: Pal.muted, fontSize: 12, fontWeight: FontWeight.w400)),
        ]),
        actions: [
          IconButton(
            tooltip: tr('Media admins'),
            onPressed: () => AccessService.open(context, job: AccessJob.media),
            icon: const Icon(Icons.manage_accounts_outlined),
          ),
        ],
      ),
      body: FutureBuilder<List<MediaPost>>(
        future: _load,
        builder: (context, snap) {
          if (snap.hasError) {
            return MediaEmpty(
              icon: Icons.wifi_off_rounded,
              title: 'Could not load.',
              text: 'Check the internet connection and try again.',
              action: FilledButton(
                onPressed: _reload,
                style: FilledButton.styleFrom(backgroundColor: Pal.red),
                child: const Text('Try again'),
              ),
            );
          }
          if (!snap.hasData) {
            return MediaSkeleton(
              child: ListView(
                physics: const NeverScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
                children: [
                  const PaperCard(
                    padding: EdgeInsets.all(14),
                    child: Row(children: [
                      Expanded(child: _Stat(value: '12', label: 'Posts in 30 days')),
                      Expanded(child: _Stat(value: '40%', label: 'Shared, on average')),
                    ]),
                  ),
                  const SizedBox(height: 14),
                  for (var i = 0; i < 6; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _AreaRow(post: fakePost(i), onChanged: () {}),
                    ),
                ],
              ),
            );
          }
          final list = snap.data!;
          final live = list.where((p) => p.isLive).toList();
          final members = live.fold<int>(0, (s, p) => s + p.members);
          final shared = live.fold<int>(0, (s, p) => s + p.sharedCount);
          return RefreshIndicator(
            color: Pal.red,
            onRefresh: _reload,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
              children: [
                PaperCard(
                  padding: const EdgeInsets.all(14),
                  child: Row(children: [
                    Expanded(
                      child: _Stat(value: '${live.length}', label: 'Posts in 30 days'),
                    ),
                    Container(width: 1, height: 36, color: Pal.line),
                    Expanded(
                      child: _Stat(
                        value: members == 0 ? '–' : '${(shared * 100 / members).round()}%',
                        label: 'Shared, on average',
                      ),
                    ),
                  ]),
                ),
                const SizedBox(height: 14),
                if (list.isEmpty)
                  const MediaEmpty(
                    icon: Icons.campaign_outlined,
                    title: 'No posts yet.',
                    text: 'Posts by you and the committees below you will appear here.',
                  )
                else
                  for (final p in list)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _AreaRow(post: p, onChanged: _reload),
                    ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      m.Text(value, style: Pal.number(size: 24)),
      Text(label, style: const TextStyle(color: Pal.muted, fontSize: 12)),
    ]);
  }
}

class _AreaRow extends StatelessWidget {
  const _AreaRow({required this.post, required this.onChanged});

  final MediaPost post;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final pic = post.pictureUrl;
    final color = levelColor(post.unitLevel);
    final pct = post.sharedPercent;
    return PaperCard(
      padding: EdgeInsets.zero,
      onTap: post.isLive ? () => openMediaReach(context, post) : null,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 10, 0, 10),
        child: Row(children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              width: 64,
              height: 64,
              child: pic == null
                  ? Skeleton.leaf(child: Container(color: Pal.redSoft, child: const Icon(Icons.notes_rounded, color: Pal.red)))
                  : Image.network(pic, fit: BoxFit.cover, cacheWidth: 200),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(post.unitName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: color, fontWeight: FontWeight.w600, fontSize: 12.5)),
              m.Text(
                post.caption.trim().isEmpty ? '—' : post.caption.trim().split('\n').first,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Pal.ink, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              if (post.isPending)
                m.Text(tr('Goes out {0}').replaceFirst('{0}', '${relativeDay(post.publishAt)} ${formatTime(post.publishAt)}'),
                    style: const TextStyle(color: Pal.gold, fontSize: 12, fontWeight: FontWeight.w600))
              else
                Row(children: [
                  Expanded(
                    child: Skeleton.replace(
                      height: 5,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: pct / 100,
                          minHeight: 5,
                          color: const Color(0xFF1FAF55),
                          backgroundColor: Pal.line,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  m.Text(
                    [
                      tr('{#0}% shared').replaceFirst('{#0}', '$pct'),
                      relativeDay(post.publishAt),
                      if (post.allKerala && post.unitLevel != 'state') tr('All Kerala'),
                    ].join(' · '),
                    style: const TextStyle(color: Pal.muted, fontSize: 11.5),
                  ),
                ]),
            ]),
          ),
          IconButton(
            tooltip: tr('Options'),
            onPressed: () => showPostOptions(context, post, onChanged: onChanged),
            icon: const Icon(Icons.more_vert_rounded, color: Pal.muted),
          ),
        ]),
      ),
    );
  }
}
