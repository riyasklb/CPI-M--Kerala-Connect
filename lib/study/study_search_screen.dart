import 'dart:async';

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;

import '../home/party_style.dart';
import '../l10n/l10n.dart';
import 'study_item_screen.dart';
import 'study_models.dart';
import 'study_reader_screen.dart';
import 'study_store.dart';
import 'study_widgets.dart';

void openStudySearch(BuildContext context, {StudySection? section}) => Navigator.of(context).push(MaterialPageRoute<void>(
      settings: const RouteSettings(name: 'study/search'),
      builder: (_) => StudySearchScreen(section: section),
    ));

/// One search over all five sections (concept note, flow 2): titles,
/// authors, topics and sources, and the words inside PDFs, typed in
/// Malayalam, English or Manglish. Matches inside a book show the page.
class StudySearchScreen extends StatefulWidget {
  const StudySearchScreen({super.key, this.section});

  final StudySection? section;

  @override
  State<StudySearchScreen> createState() => _StudySearchScreenState();
}

class _StudySearchScreenState extends State<StudySearchScreen> {
  final _q = TextEditingController();
  Timer? _debounce;
  late StudySection? _section = widget.section;
  List<StudyHit> _hits = const [];
  bool _busy = false;
  String _last = '';

  @override
  void dispose() {
    _debounce?.cancel();
    _q.dispose();
    super.dispose();
  }

  void _changed(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), _run);
    setState(() {});
  }

  Future<void> _run() async {
    final q = _q.text.trim();
    if (q.length < 2) {
      setState(() {
        _hits = const [];
        _last = '';
      });
      return;
    }
    setState(() => _busy = true);
    final hits = await StudyStore.instance.search(q);
    if (!mounted || _q.text.trim() != q) return;
    setState(() {
      _hits = hits;
      _last = q;
      _busy = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final counts = <StudySection, int>{};
    for (final h in _hits) {
      counts[h.item.section] = (counts[h.item.section] ?? 0) + 1;
    }
    final shown = [for (final h in _hits) if (_section == null || h.item.section == _section) h];
    return Scaffold(
      backgroundColor: Pal.ivory,
      appBar: AppBar(
        backgroundColor: Pal.ivory,
        surfaceTintColor: Colors.transparent,
        titleSpacing: 0,
        title: Padding(
          padding: const EdgeInsets.only(right: 12),
          child: TextField(
            controller: _q,
            autofocus: true,
            onChanged: _changed,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _run(),
            style: const TextStyle(fontSize: 16),
            decoration: InputDecoration(
              hintText: tr('Book, topic, person…'),
              filled: true,
              fillColor: Colors.white,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Pal.line)),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Pal.line)),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Pal.red, width: 1.4)),
              suffixIcon: _q.text.isEmpty
                  ? null
                  : IconButton(
                      onPressed: () {
                        _q.clear();
                        _changed('');
                      },
                      icon: const Icon(Icons.close_rounded, size: 20),
                    ),
            ),
          ),
        ),
      ),
      body: ListenableBuilder(
        listenable: AppLanguage.instance,
        builder: (context, _) => ListView(
          padding: EdgeInsets.fromLTRB(16, 4, 16, 30 + MediaQuery.paddingOf(context).bottom),
          children: [
            Row(
              children: [
                const Icon(Icons.translate_rounded, size: 15, color: Pal.muted),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Type in Malayalam, English or Manglish — "bhooparishkaranam" finds ഭൂപരിഷ്കരണം.',
                    style: const TextStyle(color: Pal.muted, fontSize: 12),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (_hits.isNotEmpty)
              SizedBox(
                height: 40,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    _chip('All', _hits.length, _section == null, () => setState(() => _section = null)),
                    for (final s in StudySection.values)
                      if ((counts[s] ?? 0) > 0)
                        _chip(s.short, counts[s]!, _section == s, () => setState(() => _section = _section == s ? null : s),
                            color: s.color),
                  ],
                ),
              ),
            if (_busy && _hits.isEmpty)
              const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator(color: Pal.red))),
            if (!_busy && _last.isNotEmpty && _hits.isEmpty)
              StudyEmpty(
                icon: Icons.search_off_rounded,
                title: 'Nothing found',
                message: 'Try a shorter word, or the same word in Malayalam or English.',
              ),
            if (_last.isEmpty && !_busy)
              const StudyEmpty(
                icon: Icons.manage_search_rounded,
                title: 'Search the whole library',
                message: 'Books, news, research, class notes and history, and the words inside PDFs.',
              ),
            for (final h in shown)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: _HitCard(hit: h, query: _last),
              ),
          ],
        ),
      ),
    );
  }

  Widget _chip(String label, int count, bool selected, VoidCallback onTap, {Color color = Pal.red}) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text('$label $count'),
        selected: selected,
        onSelected: (_) => onTap(),
        selectedColor: Pal.red,
        backgroundColor: Pal.paper,
        shape: const StadiumBorder(),
        labelStyle: TextStyle(color: selected ? Colors.white : Pal.ink, fontWeight: FontWeight.w700, fontSize: 12.5),
        side: BorderSide(color: selected ? Pal.red : Pal.line),
        showCheckmark: false,
      ),
    );
  }
}

class _HitCard extends StatelessWidget {
  const _HitCard({required this.hit, required this.query});

  final StudyHit hit;
  final String query;

  @override
  Widget build(BuildContext context) {
    final i = hit.item;
    return PaperCard(
      onTap: () => openStudyItem(context, i.id),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionPill(section: i.section),
          const SizedBox(height: 8),
          _Highlighted(text: i.title, query: query,
              style: const TextStyle(color: Pal.ink, fontWeight: FontWeight.w800, fontSize: 15, height: 1.3)),
          const SizedBox(height: 3),
          m.Text(
            [
              if (hit.inTitle) tr('In the title or details'),
              if (i.author.isNotEmpty) i.author,
              if (i.year != null) '${i.year}',
            ].join(' · '),
            style: const TextStyle(color: Pal.muted, fontSize: 12),
          ),
          if (hit.pageHits > 0) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(Icons.document_scanner_outlined, size: 15, color: Pal.red),
                const SizedBox(width: 6),
                Text('Inside the book in ${hit.pageHits} places',
                    style: const TextStyle(color: Pal.red, fontWeight: FontWeight.w800, fontSize: 12.5)),
              ],
            ),
            for (final (page, text) in hit.snippets.take(2))
              GestureDetector(
                onTap: i.kind == StudyKind.pdf ? () => openStudyReader(context, i, page: page) : null,
                child: Container(
                margin: const EdgeInsets.only(top: 6),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: Pal.cream, borderRadius: BorderRadius.circular(10)),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _Highlighted(
                        text: '“…${text.replaceAll(RegExp(r'\s+'), ' ').trim()}…”',
                        query: query,
                        style: const TextStyle(color: Pal.inkSoft, fontSize: 12.5, height: 1.4),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text('Page $page', style: const TextStyle(color: Pal.muted, fontSize: 11.5, fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
              ),
          ],
        ],
      ),
    );
  }
}

/// Text with the searched word marked in yellow (when it appears as typed).
class _Highlighted extends StatelessWidget {
  const _Highlighted({required this.text, required this.query, required this.style});

  final String text;
  final String query;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final q = query.trim().toLowerCase();
    final low = text.toLowerCase();
    final at = q.isEmpty ? -1 : low.indexOf(q);
    if (at < 0) return m.Text(text, style: style, maxLines: 4, overflow: TextOverflow.ellipsis);
    return RichText(
      maxLines: 4,
      overflow: TextOverflow.ellipsis,
      text: TextSpan(style: style, children: [
        TextSpan(text: text.substring(0, at)),
        TextSpan(
          text: text.substring(at, at + q.length),
          style: const TextStyle(backgroundColor: Color(0xFFFFE58A), fontWeight: FontWeight.w800),
        ),
        TextSpan(text: text.substring(at + q.length)),
      ]),
    );
  }
}
