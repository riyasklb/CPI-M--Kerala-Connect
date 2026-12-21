import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;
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

void openStudySection(BuildContext context, StudySection s, {String? subtype}) => s == StudySection.history
    ? openStudyHistory(context)
    : s == StudySection.news && !StudyStore.instance.isMassOrg
        ? openStudyNews(context)
    : Navigator.of(context).push(MaterialPageRoute<void>(
        settings: RouteSettings(name: 'study/${s.db}'),
        builder: (_) => StudySectionScreen(section: s, initialSubtype: subtype),
      ));

/// A plain list of items (Saved, for example).
void openStudyList(BuildContext context, {required String title, required List<StudyItem> items}) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => _StudyListScreen(title: title, items: items)));

/// One section (concept note, flow 1 right): narrow by kind, language and
/// year; each item shows its cover, author, language and format.
class StudySectionScreen extends StatefulWidget {
  const StudySectionScreen({super.key, required this.section, this.initialSubtype});

  final StudySection section;

  /// Opens with this kind already chosen (Class notes, from Quick Links).
  final String? initialSubtype;

  @override
  State<StudySectionScreen> createState() => _StudySectionScreenState();
}

class _StudySectionScreenState extends State<StudySectionScreen> {
  late String? _subtype = widget.initialSubtype;
  String? _language;

  @override
  Widget build(BuildContext context) {
    final s = widget.section;
    final store = StudyStore.instance;
    const g = StudyTone.gutter;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: Pal.page,
        appBar: studyAppBar(context, actions: [
          IconButton(
            tooltip: tr('Search'),
            onPressed: () => openStudySearch(context, section: s),
            icon: const Icon(Icons.search_rounded),
          ),
        ]),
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
              color: StudyTone.oxblood,
              onRefresh: store.load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.only(bottom: 40 + MediaQuery.paddingOf(context).bottom),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(g, 4, g, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(s.label, style: Pal.serif(size: 30, weight: FontWeight.w500, height: 1.1)),
                        const SizedBox(height: 8),
                        Text(s.blurb, style: const TextStyle(color: Pal.muted, fontSize: 13.5, height: 1.45)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    height: 40,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: g - 2),
                      children: [
                        StudyTab(
                          label: tr('All'),
                          count: all.length,
                          selected: _subtype == null && _language == null,
                          onTap: () => setState(() {
                            _subtype = null;
                            _language = null;
                          }),
                        ),
                        for (final (db, label) in s.subtypes)
                          if (all.any((i) => i.subtype == db))
                            StudyTab(
                              label: tr(label),
                              count: all.where((i) => i.subtype == db).length,
                              selected: _subtype == db,
                              onTap: () => setState(() => _subtype = _subtype == db ? null : db),
                            ),
                        if (languages.length > 1)
                          for (final l in languages)
                            StudyTab(
                              label: tr(studyLanguage(l)),
                              selected: _language == l,
                              onTap: () => setState(() => _language = _language == l ? null : l),
                            ),
                      ],
                    ),
                  ),
                  const StudyRule(),
                  if (items.isEmpty)
                    StudyEmpty(
                      icon: s.icon,
                      title: all.isEmpty ? 'Nothing here yet' : 'Nothing matches',
                      message: all.isEmpty ? s.blurb : 'Try another filter.',
                    )
                  else
                    Padding(
                      padding: const EdgeInsets.fromLTRB(g, 4, g - 8, 0),
                      child: StudyRows(children: [
                        for (final i in items) StudyRow(item: i, onTap: () => openStudyItem(context, i.id)),
                      ]),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// A plain, light app bar for the Study screens: a back chevron and actions.
PreferredSizeWidget studyAppBar(BuildContext context, {List<Widget> actions = const [], Widget? title}) => AppBar(
      backgroundColor: Pal.page,
      surfaceTintColor: Colors.transparent,
      foregroundColor: Pal.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleSpacing: 0,
      title: title,
      leading: Navigator.of(context).canPop()
          ? IconButton(
              tooltip: tr('Back'),
              onPressed: () => Navigator.of(context).maybePop(),
              icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 19),
            )
          : null,
      actions: [...actions, const SizedBox(width: 6)],
    );

/// A text tab with a fine underline when chosen, and an optional count.
class StudyTab extends StatelessWidget {
  const StudyTab({super.key, required this.label, required this.selected, required this.onTap, this.count});

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int? count;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: selected ? StudyTone.oxblood : Colors.transparent, width: 2)),
        ),
        alignment: Alignment.center,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            m.Text(label,
                style: TextStyle(
                  color: selected ? Pal.ink : Pal.muted,
                  fontSize: 13.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                )),
            if (count != null) ...[
              const SizedBox(width: 5),
              m.Text('$count', style: TextStyle(color: selected ? StudyTone.oxbloodSoft : Pal.muted.withValues(alpha: 0.7), fontSize: 12)),
            ],
          ],
        ),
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
    const g = StudyTone.gutter;
    return Scaffold(
      backgroundColor: Pal.page,
      appBar: studyAppBar(context),
      body: ListenableBuilder(
        listenable: StudyStore.instance,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.fromLTRB(g, 4, g - 8, 40),
          children: [
            Text(title, style: Pal.serif(size: 30, weight: FontWeight.w500, height: 1.1)),
            const SizedBox(height: 14),
            const StudyRule(),
            StudyRows(children: [
              for (final i in items) StudyRow(item: i, showSection: true, onTap: () => openStudyItem(context, i.id)),
            ]),
          ],
        ),
      ),
    );
  }
}
