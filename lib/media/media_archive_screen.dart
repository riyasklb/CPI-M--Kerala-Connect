import 'dart:async';

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;
import 'package:skeletonizer/skeletonizer.dart' show Skeleton;

import '../home/party_style.dart';
import '../l10n/l10n.dart';
import '../organisation/org_ui.dart' show orgInput;
import '../organisation/utils/org_format.dart';
import 'media_feed_screen.dart' show MediaEmpty, openMediaPost;
import 'media_skeletons.dart';
import 'media_store.dart';

void openMediaArchive(BuildContext context) {
  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const MediaArchiveScreen()));
}

/// Flow 6: posts move here 30 days after they go out. Search in Malayalam
/// or Manglish ("sammelanam" finds സമ്മേളനം); any old poster can be
/// shared again.
class MediaArchiveScreen extends StatefulWidget {
  const MediaArchiveScreen({super.key});

  @override
  State<MediaArchiveScreen> createState() => _MediaArchiveScreenState();
}

class _MediaArchiveScreenState extends State<MediaArchiveScreen> {
  final _search = TextEditingController();
  String? _kind;
  Timer? _debounce;
  late Future<List<MediaPost>> _load = MediaStore.instance.archive();

  void _run() => setState(() => _load = MediaStore.instance.archive(query: _search.text, kind: _kind));

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Pal.ivory,
      appBar: AppBar(
        backgroundColor: Pal.ivory,
        surfaceTintColor: Colors.transparent,
        title: Text('Older posts', style: Pal.serif(size: 20, weight: FontWeight.w700)),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: TextField(
            controller: _search,
            textInputAction: TextInputAction.search,
            onChanged: (_) {
              _debounce?.cancel();
              _debounce = Timer(const Duration(milliseconds: 400), _run);
            },
            onSubmitted: (_) => _run(),
            decoration: orgInput('Search old posts', hint: 'sammelanam / സമ്മേളനം', icon: Icons.search_rounded),
          ),
        ),
        SizedBox(
          height: 38,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              _chip('All', null),
              _chip('Posters', 'poster'),
              _chip('Videos', 'video'),
              _chip('Notices', 'notice'),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: FutureBuilder<List<MediaPost>>(
            future: _load,
            builder: (context, snap) {
              if (snap.hasError) {
                return const MediaEmpty(
                    icon: Icons.wifi_off_rounded, title: 'Could not load.', text: 'Check the internet connection and try again.');
              }
              if (!snap.hasData) {
                return MediaSkeleton(
                  child: GridView.count(
                    crossAxisCount: 2,
                    physics: const NeverScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 40, 16, 40),
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 0.78,
                    children: [for (var i = 0; i < 6; i++) _Tile(post: fakePost(i))],
                  ),
                );
              }
              final list = snap.data!;
              if (list.isEmpty) {
                return MediaEmpty(
                  icon: Icons.inventory_2_outlined,
                  title: _search.text.trim().isEmpty ? 'Nothing here yet.' : 'Nothing found.',
                  text: 'Posts move here 30 days after they go out.',
                );
              }
              // Grouped by month, two to a row.
              final groups = <String, List<MediaPost>>{};
              for (final p in list) {
                groups.putIfAbsent('${monthShort(p.publishAt)} ${p.publishAt.year}', () => []).add(p);
              }
              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
                children: [
                  if (_search.text.trim().isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: m.Text(
                        tr('"{0}" — {#1} old posts').replaceFirst('{0}', _search.text.trim()).replaceFirst('{#1}', '${list.length}'),
                        style: const TextStyle(color: Pal.muted, fontSize: 12.5),
                      ),
                    ),
                  for (final g in groups.entries) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(2, 6, 0, 8),
                      child: m.Text(g.key, style: Pal.serif(size: 16, weight: FontWeight.w700)),
                    ),
                    GridView.count(
                      crossAxisCount: 2,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 10,
                      childAspectRatio: 0.78,
                      children: [for (final p in g.value) _Tile(post: p)],
                    ),
                    const SizedBox(height: 8),
                  ],
                ],
              );
            },
          ),
        ),
      ]),
    );
  }

  Widget _chip(String label, String? kind) {
    final on = _kind == kind;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: on,
        onSelected: (_) {
          _kind = kind;
          _run();
        },
        selectedColor: Pal.red,
        backgroundColor: Pal.paper,
        labelStyle: TextStyle(color: on ? Colors.white : Pal.ink, fontWeight: FontWeight.w600),
        side: BorderSide(color: on ? Pal.red : Pal.line),
        showCheckmark: false,
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.post});

  final MediaPost post;

  @override
  Widget build(BuildContext context) {
    final pic = post.pictureUrl;
    return PaperCard(
      padding: EdgeInsets.zero,
      onTap: () => openMediaPost(context, post),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(
          child: ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
            child: pic == null
                ? Skeleton.leaf(
                    child: Container(
                      color: Pal.redSoft,
                      padding: const EdgeInsets.all(12),
                      child: m.Text(post.caption.trim(),
                          maxLines: 6, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Pal.inkSoft, fontSize: 12.5)),
                    ),
                  )
                : Stack(fit: StackFit.expand, children: [
                    Image.network(pic, fit: BoxFit.cover, cacheWidth: 400),
                    if (post.isVideo)
                      const Center(child: Icon(Icons.play_circle_fill_rounded, color: Colors.white, size: 40)),
                  ]),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(post.unitName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: levelColor(post.unitLevel), fontWeight: FontWeight.w800, fontSize: 11.5)),
            m.Text(formatDayMonth(post.publishAt), style: const TextStyle(color: Pal.muted, fontSize: 11)),
          ]),
        ),
      ]),
    );
  }
}
