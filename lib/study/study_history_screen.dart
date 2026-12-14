import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;

import '../home/party_style.dart';
import '../l10n/l10n.dart';
import 'study_item_screen.dart';
import 'study_models.dart';
import 'study_store.dart';
import 'study_widgets.dart';

void openStudyHistory(BuildContext context) => Navigator.of(context).push(MaterialPageRoute<void>(
      settings: const RouteSettings(name: 'study/history'),
      builder: (_) => const StudyHistoryScreen(),
    ));

enum _HistoryTab { timeline, biographies, photos, documents }

/// History & Archives (concept note, flow 5): the party's history year by
/// year, the lives of leaders and martyrs, old photos and documents, every
/// entry with its source.
class StudyHistoryScreen extends StatefulWidget {
  const StudyHistoryScreen({super.key});

  @override
  State<StudyHistoryScreen> createState() => _StudyHistoryScreenState();
}

class _StudyHistoryScreenState extends State<StudyHistoryScreen> {
  _HistoryTab _tab = _HistoryTab.timeline;
  int? _decade;

  @override
  Widget build(BuildContext context) {
    final store = StudyStore.instance;
    return Scaffold(
      backgroundColor: Pal.ivory,
      appBar: AppBar(
        backgroundColor: Pal.ivory,
        surfaceTintColor: Colors.transparent,
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('History & Archives', style: Pal.serif(size: 19, weight: FontWeight.w700)),
            Text(switch (_tab) {
              _HistoryTab.timeline => 'Timeline',
              _HistoryTab.biographies => 'Biographies',
              _HistoryTab.photos => 'Archive photos',
              _HistoryTab.documents => 'Archive documents',
            }, style: const TextStyle(color: Pal.muted, fontSize: 12)),
          ],
        ),
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge([store, AppLanguage.instance]),
        builder: (context, _) {
          final all = store.inSection(StudySection.history);
          final events = all.where((i) => i.kind == StudyKind.event || (i.subtype == 'event')).toList()
            ..sort((a, b) => (a.year ?? 0).compareTo(b.year ?? 0));
          final bios = all.where((i) => i.kind == StudyKind.biography || i.subtype == 'biography').toList()
            ..sort((a, b) => (a.born ?? a.year ?? 0).compareTo(b.born ?? b.year ?? 0));
          final photos = all.where((i) => i.subtype == 'photo' || i.kind == StudyKind.photo).toList();
          final docs = all.where((i) => !events.contains(i) && !bios.contains(i) && !photos.contains(i)).toList();
          final decades = {for (final e in events) if (e.year != null) e.year! ~/ 10 * 10}.toList()..sort();
          final shownEvents = _decade == null ? events : events.where((e) => (e.year ?? 0) ~/ 10 * 10 == _decade).toList();
          return RefreshIndicator(
            color: Pal.red,
            onRefresh: store.load,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.only(bottom: 40 + MediaQuery.paddingOf(context).bottom),
              children: [
                SizedBox(
                  height: 44,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    children: [
                      _chip('Timeline', _HistoryTab.timeline, events.length),
                      _chip('Biographies', _HistoryTab.biographies, bios.length),
                      _chip('Photos', _HistoryTab.photos, photos.length),
                      _chip('Documents', _HistoryTab.documents, docs.length),
                    ],
                  ),
                ),
                if (_tab == _HistoryTab.timeline) ...[
                  if (decades.length > 1)
                    SizedBox(
                      height: 42,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        children: [
                          _decadeTab(null, 'All'),
                          for (final d in decades) _decadeTab(d, '$d'),
                        ],
                      ),
                    ),
                  if (shownEvents.isEmpty)
                    const StudyEmpty(
                      icon: Icons.timeline_rounded,
                      title: 'No events yet',
                      message: 'Events are added with their year and source, and checked before members see them.',
                    )
                  else
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 10, 16, 0),
                      child: Column(
                        children: [
                          for (var k = 0; k < shownEvents.length; k++)
                            _TimelineEntry(item: shownEvents[k], last: k == shownEvents.length - 1),
                        ],
                      ),
                    ),
                ],
                if (_tab == _HistoryTab.biographies)
                  bios.isEmpty
                      ? const StudyEmpty(icon: Icons.person_outline_rounded, title: 'No biographies yet',
                          message: 'Lives of leaders and martyrs, with their sources.')
                      : Padding(
                          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                          child: Column(children: [
                            for (final b in bios)
                              Padding(padding: const EdgeInsets.only(bottom: 10), child: _BioCard(item: b)),
                          ]),
                        ),
                if (_tab == _HistoryTab.photos)
                  photos.isEmpty
                      ? const StudyEmpty(icon: Icons.photo_library_outlined, title: 'No archive photos yet')
                      : Padding(
                          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                          child: GridView.count(
                            crossAxisCount: 2,
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            mainAxisSpacing: 10,
                            crossAxisSpacing: 10,
                            childAspectRatio: 0.85,
                            children: [for (final p in photos) _PhotoTile(item: p)],
                          ),
                        ),
                if (_tab == _HistoryTab.documents)
                  docs.isEmpty
                      ? const StudyEmpty(icon: Icons.description_outlined, title: 'No archive documents yet')
                      : Padding(
                          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                          child: PaperCard(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                            child: Column(children: [
                              for (final d in docs) StudyRow(item: d, onTap: () => openStudyItem(context, d.id)),
                            ]),
                          ),
                        ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _chip(String label, _HistoryTab tab, int count) {
    final selected = _tab == tab;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => setState(() => _tab = tab),
        selectedColor: Pal.red,
        backgroundColor: Pal.paper,
        shape: const StadiumBorder(),
        labelStyle: TextStyle(color: selected ? Colors.white : Pal.ink, fontWeight: FontWeight.w700, fontSize: 13),
        side: BorderSide(color: selected ? Pal.red : Pal.line),
        showCheckmark: false,
      ),
    );
  }

  Widget _decadeTab(int? d, String label) {
    final selected = _decade == d;
    return InkWell(
      onTap: () => setState(() => _decade = d),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: selected ? Pal.gold : Pal.line, width: selected ? 2.4 : 1)),
        ),
        child: Text(label,
            style: TextStyle(
              color: selected ? Pal.gold : Pal.muted,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
              fontSize: 13,
            )),
      ),
    );
  }
}

/// One year on the timeline: the year, a gold dot on the line, and the
/// event card with its place and checked source.
class _TimelineEntry extends StatelessWidget {
  const _TimelineEntry({required this.item, required this.last});

  final StudyItem item;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final i = item;
    final lead = i.description.isNotEmpty ? i.description : i.body;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 50,
            child: Padding(
              padding: const EdgeInsets.only(top: 12),
              child: m.Text(i.year == null ? '' : '${i.year}',
                  textAlign: TextAlign.right, style: Pal.serif(size: 16, color: Pal.gold, weight: FontWeight.w700)),
            ),
          ),
          SizedBox(
            width: 34,
            child: Column(
              children: [
                const SizedBox(height: 14),
                Container(
                  width: 16,
                  height: 16,
                  decoration: BoxDecoration(
                    color: Pal.ivory,
                    shape: BoxShape.circle,
                    border: Border.all(color: Pal.gold, width: 3),
                  ),
                ),
                Expanded(child: Container(width: 2, color: last ? Colors.transparent : Pal.goldLight.withValues(alpha: 0.6))),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: PaperCard(
                onTap: () => openStudyItem(context, i.id),
                radius: 16,
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    m.Text(i.title, style: const TextStyle(color: Pal.ink, fontWeight: FontWeight.w800, fontSize: 15, height: 1.3)),
                    if (lead.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      m.Text(lead, maxLines: 3, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Pal.inkSoft, fontSize: 13, height: 1.4)),
                    ],
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 10,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (i.place.isNotEmpty)
                          m.Text(i.place, style: const TextStyle(color: Pal.muted, fontSize: 12)),
                        const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.check_rounded, size: 14, color: Color(0xFF1E8E4E)),
                            SizedBox(width: 3),
                            Text('Source checked',
                                style: TextStyle(color: Color(0xFF1E8E4E), fontSize: 12, fontWeight: FontWeight.w700)),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A round portrait (the photo, or initials on party red).
class StudyPortrait extends StatelessWidget {
  const StudyPortrait({super.key, required this.item, this.size = 56});

  final StudyItem item;
  final double size;

  @override
  Widget build(BuildContext context) {
    final initials = item.title
        .split(RegExp(r'[\s.]+'))
        .where((w) => w.isNotEmpty)
        .take(2)
        .map((w) => w.characters.first)
        .join('.');
    final fallback = Container(
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(colors: [Color(0xFFC21A22), Color(0xFF6E070C)]),
      ),
      child: m.Text(initials, style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: size * 0.22)),
    );
    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(2.5),
      decoration: const BoxDecoration(shape: BoxShape.circle, color: Pal.goldLight),
      child: ClipOval(
        child: item.photoPath == null
            ? fallback
            : FutureBuilder<String?>(
                future: StudyStore.instance.fileUrl(item.photoPath!),
                builder: (context, snap) =>
                    snap.data == null ? fallback : Image.network(snap.data!, fit: BoxFit.cover, width: size, height: size),
              ),
      ),
    );
  }
}

class _BioCard extends StatelessWidget {
  const _BioCard({required this.item});

  final StudyItem item;

  @override
  Widget build(BuildContext context) {
    final years = [if (item.born != null) '${item.born}', if (item.died != null) '${item.died}'].join(' – ');
    return PaperCard(
      onTap: () => openStudyItem(context, item.id),
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          StudyPortrait(item: item, size: 58),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                m.Text(item.title, style: Pal.serif(size: 17, weight: FontWeight.w700, height: 1.2)),
                if (years.isNotEmpty) m.Text(years, style: const TextStyle(color: Pal.gold, fontWeight: FontWeight.w700, fontSize: 12.5)),
                if (item.roles.isNotEmpty)
                  m.Text(item.roles.first, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Pal.inkSoft, fontSize: 12.5)),
              ],
            ),
          ),
          const ChevronDot(size: 26),
        ],
      ),
    );
  }
}

class _PhotoTile extends StatelessWidget {
  const _PhotoTile({required this.item});

  final StudyItem item;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => openStudyItem(context, item.id),
      borderRadius: BorderRadius.circular(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: item.photoPath == null
                  ? Container(color: Pal.cream, child: const Center(child: Icon(Icons.photo_rounded, color: Pal.muted)))
                  : FutureBuilder<String?>(
                      future: StudyStore.instance.fileUrl(item.photoPath!),
                      builder: (context, snap) => snap.data == null
                          ? Container(color: Pal.cream)
                          : Image.network(snap.data!, fit: BoxFit.cover, width: double.infinity),
                    ),
            ),
          ),
          const SizedBox(height: 6),
          m.Text(item.title, maxLines: 2, overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Pal.ink, fontWeight: FontWeight.w700, fontSize: 12.5, height: 1.25)),
          if (item.year != null) m.Text('${item.year}', style: const TextStyle(color: Pal.gold, fontSize: 11.5, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}
