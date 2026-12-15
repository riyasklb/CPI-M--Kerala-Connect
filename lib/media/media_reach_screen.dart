import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;
import 'package:skeletonizer/skeletonizer.dart' show Skeleton;

import '../home/party_style.dart';
import '../l10n/l10n.dart';
import '../organisation/utils/org_format.dart';
import 'media_skeletons.dart';
import 'media_store.dart';

void openMediaReach(BuildContext context, MediaPost post, {String? unitId}) {
  Navigator.of(context).push(MaterialPageRoute<void>(
    builder: (_) => MediaReachScreen(post: post, unitId: unitId),
  ));
}

/// Flow 5: how one post did in one unit, and in each unit below it.
/// Totals only; a branch secretary also sees names for their own branch.
class MediaReachScreen extends StatefulWidget {
  const MediaReachScreen({super.key, required this.post, this.unitId});

  final MediaPost post;
  final String? unitId;

  @override
  State<MediaReachScreen> createState() => _MediaReachScreenState();
}

class _MediaReachScreenState extends State<MediaReachScreen> {
  late Future<Reach> _load = MediaStore.instance.reach(widget.post.id, unitId: widget.unitId);

  Future<void> _reload() async {
    setState(() => _load = MediaStore.instance.reach(widget.post.id, unitId: widget.unitId));
    try {
      await _load;
    } catch (_) {
      // Shown by the FutureBuilder.
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Pal.ivory,
      appBar: AppBar(
        backgroundColor: Pal.ivory,
        surfaceTintColor: Colors.transparent,
        title: Text('Reach', style: Pal.serif(size: 20, weight: FontWeight.w700)),
      ),
      body: FutureBuilder<Reach>(
        future: _load,
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: m.Text(snap.error is MediaError ? tr((snap.error as MediaError).message) : tr('Could not load.'),
                    textAlign: TextAlign.center, style: const TextStyle(color: Pal.muted)),
              ),
            );
          }
          if (!snap.hasData) {
            return MediaSkeleton(
              child: ListView(
                physics: const NeverScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
                children: _body(context, _fakeReach),
              ),
            );
          }
          return RefreshIndicator(
            color: Pal.red,
            onRefresh: _reload,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
              children: _body(context, snap.data!),
            ),
          );
        },
      ),
    );
  }

  /// The page, for real data or (while loading) placeholder data.
  List<Widget> _body(BuildContext context, Reach r) {
    final low = r.children.isEmpty ? 0 : (r.children.map((c) => c.sharedPercent).reduce((a, b) => a + b) / r.children.length);
    return [
      _PostStrip(post: widget.post),
      const SizedBox(height: 14),
      m.Text(tr(r.total.unitName), style: Pal.serif(size: 19, weight: FontWeight.w700)),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(child: _BigNumber(label: 'Opened', percent: r.total.openedPercent, count: r.total.opened, color: Pal.media)),
        const SizedBox(width: 10),
        Expanded(child: _BigNumber(label: 'Shared', percent: r.total.sharedPercent, count: r.total.shared, color: const Color(0xFF1FAF55))),
      ]),
      const SizedBox(height: 8),
      m.Text(
        tr('{#0} members · {#1} use the app')
            .replaceFirst('{#0}', formatIndian(r.total.members))
            .replaceFirst('{#1}', formatIndian(r.withApp)),
        style: const TextStyle(color: Pal.muted, fontSize: 12.5),
      ),
      if (r.children.isNotEmpty) ...[
        const SizedBox(height: 20),
        Text('Unit by unit · shared', style: Pal.serif(size: 16, weight: FontWeight.w700)),
        const SizedBox(height: 8),
        PaperCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(children: [
            for (var i = 0; i < r.children.length; i++) ...[
              if (i > 0) const Divider(height: 1, indent: 14, endIndent: 14, color: Pal.line),
              _UnitRow(
                row: r.children[i],
                weak: r.children[i].sharedPercent < low * 0.6,
                onTap: () => openMediaReach(context, widget.post, unitId: r.children[i].unitId),
              ),
            ],
          ]),
        ),
        const SizedBox(height: 6),
        const Text('Red: well below the others. Tap a unit to look inside it.',
            style: TextStyle(color: Pal.muted, fontSize: 12)),
      ],
      if (r.names != null) ...[
        const SizedBox(height: 20),
        Text('Members', style: Pal.serif(size: 16, weight: FontWeight.w700)),
        const SizedBox(height: 8),
        PaperCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(children: [
            for (var i = 0; i < r.names!.length; i++) ...[
              if (i > 0) const Divider(height: 1, indent: 56, color: Pal.line),
              _NameRow(name: r.names![i]),
            ],
          ]),
        ),
        const SizedBox(height: 6),
        const Text('Only you see names, for your own branch. Committees above see totals.',
            style: TextStyle(color: Pal.muted, fontSize: 12)),
      ],
    ];
  }

  static final Reach _fakeReach = Reach(
    total: ReachRow(unitId: '', unitName: fakeText(3), level: 'district', members: 100, opened: 60, shared: 40),
    withApp: 50,
    children: [
      for (var i = 0; i < 4; i++)
        ReachRow(unitId: '$i', unitName: fakeText(2), level: 'area', members: 25, opened: 15, shared: 10),
    ],
  );
}

class _PostStrip extends StatelessWidget {
  const _PostStrip({required this.post});

  final MediaPost post;

  @override
  Widget build(BuildContext context) {
    final pic = post.pictureUrl;
    return PaperCard(
      padding: const EdgeInsets.all(10),
      child: Row(children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: SizedBox(
            width: 56,
            height: 56,
            child: pic == null
                ? Container(color: Pal.redSoft, child: const Icon(Icons.notes_rounded, color: Pal.red))
                : Image.network(pic, fit: BoxFit.cover, cacheWidth: 170),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(post.unitName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: levelColor(post.unitLevel), fontWeight: FontWeight.w800, fontSize: 12.5)),
            m.Text(
              post.caption.trim().isEmpty ? relativeDay(post.publishAt) : post.caption.trim().split('\n').first,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Pal.ink, fontSize: 13.5, height: 1.3),
            ),
          ]),
        ),
      ]),
    );
  }
}

class _BigNumber extends StatelessWidget {
  const _BigNumber({required this.label, required this.percent, required this.count, required this.color});

  final String label;
  final int percent;
  final int count;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return PaperCard(
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        m.Text('$percent%', style: Pal.serif(size: 30, weight: FontWeight.w700, color: color)),
        const SizedBox(height: 2),
        m.Text('${tr(label)} · ${formatIndian(count)}', style: const TextStyle(color: Pal.inkSoft, fontWeight: FontWeight.w600)),
      ]),
    );
  }
}

class _UnitRow extends StatelessWidget {
  const _UnitRow({required this.row, required this.weak, required this.onTap});

  final ReachRow row;
  final bool weak;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = weak ? Pal.red : const Color(0xFF1FAF55);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(row.unitName, style: const TextStyle(fontWeight: FontWeight.w700, color: Pal.ink)),
              const SizedBox(height: 6),
              Skeleton.replace(
                height: 6,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: row.sharedPercent / 100,
                    minHeight: 6,
                    color: color,
                    backgroundColor: Pal.line,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              m.Text(
                tr('{#0} of {#1} shared · {#2} opened')
                    .replaceFirst('{#0}', '${row.shared}')
                    .replaceFirst('{#1}', '${row.members}')
                    .replaceFirst('{#2}', '${row.opened}'),
                style: const TextStyle(color: Pal.muted, fontSize: 12),
              ),
            ]),
          ),
          const SizedBox(width: 10),
          m.Text('${row.sharedPercent}%', style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 16)),
          const Icon(Icons.chevron_right_rounded, color: Pal.muted),
        ]),
      ),
    );
  }
}

class _NameRow extends StatelessWidget {
  const _NameRow({required this.name});

  final ReachName name;

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (name.status) {
      'shared' => ('Shared', const Color(0xFF1FAF55)),
      'opened' => ('Opened', Pal.gold),
      _ => (name.hasApp ? 'Not yet' : 'No app', Pal.muted),
    };
    return ListTile(
      dense: true,
      leading: CircleAvatar(
        radius: 16,
        backgroundColor: Pal.redSoft,
        foregroundColor: Pal.redDeep,
        child: m.Text(name.name.replaceAll(RegExp(r'^([A-Z]\.\s*)+'), '').characters.first,
            style: const TextStyle(fontWeight: FontWeight.w800)),
      ),
      title: m.Text(name.name, style: const TextStyle(fontWeight: FontWeight.w700)),
      trailing: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
        child: Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 11.5)),
      ),
    );
  }
}
