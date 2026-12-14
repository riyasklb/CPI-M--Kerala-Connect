import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../home/party_style.dart';
import '../l10n/l10n.dart';
import 'study_history_screen.dart';
import 'study_item_screen.dart';
import 'study_news_screen.dart';
import 'study_models.dart';
import 'study_search_screen.dart';
import 'study_store.dart';
import 'study_widgets.dart';

void openStudySection(BuildContext context, StudySection s) => s == StudySection.history
    ? openStudyHistory(context)
    : s == StudySection.news
        ? openStudyNews(context)
    : Navigator.of(context).push(MaterialPageRoute<void>(
        settings: RouteSettings(name: 'study/${s.db}'),
        builder: (_) => StudySectionScreen(section: s),
      ));

/// A plain list of items (Saved, for example).
void openStudyList(BuildContext context, {required String title, required List<StudyItem> items}) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => _StudyListScreen(title: title, items: items)));

/// One section (concept note, flow 1 right): narrow by kind, language and
/// year; each item shows its cover, author, language and format.
class StudySectionScreen extends StatefulWidget {
  const StudySectionScreen({super.key, required this.section});

  final StudySection section;

  @override
  State<StudySectionScreen> createState() => _StudySectionScreenState();
}

class _StudySectionScreenState extends State<StudySectionScreen> {
  String? _subtype;
  String? _language;

  @override
  Widget build(BuildContext context) {
    final s = widget.section;
    final store = StudyStore.instance;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: Pal.ivory,
        appBar: AppBar(
          backgroundColor: Pal.ivory,
          surfaceTintColor: Colors.transparent,
          titleSpacing: 0,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(s.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: Pal.serif(size: 19, weight: FontWeight.w700)),
              Text(s.blurb, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Pal.muted, fontSize: 12)),
            ],
          ),
          actions: [
            IconButton(
              tooltip: tr('Search'),
              onPressed: () => openStudySearch(context, section: s),
              icon: const Icon(Icons.search_rounded),
            ),
          ],
        ),
        body: ListenableBuilder(
          listenable: Listenable.merge([store, AppLanguage.instance]),
          builder: (context, _) {
            final all = store.inSection(s);
            final items = [
              for (final i in all)
                if ((_subtype == null || i.subtype == _subtype) && (_language == null || i.language == _language)) i,
            ];
            final languages = {for (final i in all) i.language}.toList()..sort();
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
                        _chip('All', _subtype == null && _language == null, s.color, () => setState(() {
                              _subtype = null;
                              _language = null;
                            })),
                        for (final (db, label) in s.subtypes)
                          if (all.any((i) => i.subtype == db))
                            _chip(label, _subtype == db, s.color, () => setState(() => _subtype = _subtype == db ? null : db)),
                        if (languages.length > 1)
                          for (final l in languages)
                            _chip(studyLanguage(l), _language == l, s.color,
                                () => setState(() => _language = _language == l ? null : l)),
                      ],
                    ),
                  ),
                  if (items.isEmpty)
                    StudyEmpty(
                      icon: s.icon,
                      title: all.isEmpty ? 'Nothing here yet' : 'Nothing matches',
                      message: all.isEmpty ? s.blurb : 'Try another filter.',
                    )
                  else
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
                      child: PaperCard(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                        child: Column(
                          children: [
                            for (var k = 0; k < items.length; k++) ...[
                              if (k > 0) const Divider(height: 1, color: Pal.line),
                              StudyRow(item: items[k], onTap: () => openStudyItem(context, items[k].id)),
                            ],
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _chip(String label, bool selected, Color color, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => onTap(),
        selectedColor: Pal.red,
        backgroundColor: Pal.paper,
        shape: const StadiumBorder(),
        labelStyle: TextStyle(color: selected ? Colors.white : Pal.ink, fontWeight: FontWeight.w600, fontSize: 13),
        side: BorderSide(color: selected ? Pal.red : Pal.line),
        showCheckmark: false,
      ),
    );
  }
}

class _StudyListScreen extends StatelessWidget {
  const _StudyListScreen({required this.title, required this.items});

  final String title;
  final List<StudyItem> items;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Pal.ivory,
      appBar: AppBar(
        backgroundColor: Pal.ivory,
        surfaceTintColor: Colors.transparent,
        title: Text(title, style: Pal.serif(size: 20, weight: FontWeight.w700)),
      ),
      body: ListenableBuilder(
        listenable: StudyStore.instance,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 40),
          children: [
            PaperCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              child: Column(children: [
                for (final i in items) StudyRow(item: i, showSection: true, onTap: () => openStudyItem(context, i.id)),
              ]),
            ),
          ],
        ),
      ),
    );
  }
}
