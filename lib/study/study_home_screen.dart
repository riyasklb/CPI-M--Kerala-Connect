import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;
import 'package:flutter/services.dart';

import '../home/party_style.dart';
import '../l10n/l10n.dart';
import '../organisation/data/org_session.dart';
import '../organisation/widgets/skeleton.dart';
import 'study_admins_screen.dart';
import 'study_assistant_screen.dart';
import 'study_form_screen.dart';
import 'study_item_screen.dart';
import 'study_models.dart';
import 'study_reader_screen.dart';
import 'study_review_screen.dart';
import 'study_search_screen.dart';
import 'study_section_screen.dart';
import 'study_store.dart';
import 'study_widgets.dart';

void openStudyCentre(BuildContext context) => openAsPage(context, const StudyHomeScreen());

/// The Study tab: the party's digital study library (concept note, flow 1).
/// A quiet reading room: one search, today's reading, the assistant, the
/// library as a contents page, and shelves of what you are reading.
class StudyHomeScreen extends StatefulWidget {
  const StudyHomeScreen({super.key});

  @override
  State<StudyHomeScreen> createState() => _StudyHomeScreenState();
}

class _StudyHomeScreenState extends State<StudyHomeScreen> {
  final _store = StudyStore.instance;

  @override
  void initState() {
    super.initState();
    _store.load();
  }

  void _open(StudyItem i) => openStudyItem(context, i.id);

  @override
  Widget build(BuildContext context) {
    const g = StudyTone.gutter;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: ColoredBox(
        color: Pal.ivory,
        child: ListenableBuilder(
          listenable: Listenable.merge([_store, AppLanguage.instance]),
          builder: (context, _) {
            final today = _store.todaysReading;
            final going = _store.continueReading;
            final saved = [for (final mk in _store.marks) if (mk.isSave && _store.byId(mk.itemId) != null) _store.byId(mk.itemId)!];
            final recent = _store.library.where((i) => i.section != StudySection.news && i.id != today?.id).take(8).toList();
            final r = _store.rights;
            final staff = r.canAdd || r.reviewCount > 0 || r.isAdmin || OrgSession.instance.isSecretary;
            return RefreshIndicator(
              color: StudyTone.oxblood,
              onRefresh: _store.load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.only(bottom: 120),
                children: [
                  _Masthead(onSearch: () => openStudySearch(context)),
                  if (!_store.loaded && _store.loading)
                    const Padding(
                      padding: EdgeInsets.fromLTRB(g, 28, g, 0),
                      child: Column(children: [SkeletonBlock(height: 140), SizedBox(height: 18), SkeletonBlock(height: 220)]),
                    )
                  else ...[
                    if (today != null) _Today(item: today),
                    const Padding(padding: EdgeInsets.fromLTRB(g, 26, g, 0), child: _Ask()),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(g, 38, g, 0),
                      child: _Contents(store: _store),
                    ),
                    if (going.isNotEmpty) ...[
                      const Padding(padding: EdgeInsets.fromLTRB(g, 40, g, 16), child: StudyHeading('Continue reading')),
                      StudyShelf(
                        items: [for (final (i, _) in going.take(10)) i],
                        onTap: (i) => i.kind == StudyKind.pdf ? openStudyReader(context, i) : _open(i),
                        progress: (i) {
                          final p = going.firstWhere((e) => e.$1.id == i.id).$2;
                          return p.pages == null ? 0.04 : p.fraction;
                        },
                        caption: (i) {
                          final p = going.firstWhere((e) => e.$1.id == i.id).$2;
                          return p.pages == null ? tr('Page ${p.page}') : tr('Page ${p.page} / ${p.pages}');
                        },
                      ),
                    ],
                    if (recent.isNotEmpty) ...[
                      const Padding(padding: EdgeInsets.fromLTRB(g, 34, g, 16), child: StudyHeading('Recently added')),
                      StudyShelf(
                        items: recent,
                        onTap: _open,
                        caption: (i) {
                          final sub = i.section.subtypeLabel(i.subtype);
                          return sub.isEmpty ? tr(i.section.short) : tr(sub);
                        },
                      ),
                    ],
                    if (saved.isNotEmpty) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(g, 34, g, 16),
                        child: StudyHeading('Saved',
                            action: saved.length > 6 ? tr('See all') : null,
                            onAction: () => openStudyList(context, title: 'Saved', items: saved)),
                      ),
                      StudyShelf(items: saved.take(12).toList(), onTap: _open, caption: (i) => i.author),
                    ],
                    if (staff)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(g, 40, g, 0),
                        child: _Work(store: _store),
                      ),
                    if (_store.loaded && _store.library.isEmpty)
                      StudyEmpty(
                        icon: Icons.local_library_outlined,
                        title: 'The library is being set up',
                        message: r.canAdd
                            ? 'Add the first books, class notes or history. Another secretary or a study admin approves each item before members see it.'
                            : 'Books, class notes and party history will appear here once they are added and approved.',
                      ),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Deep oxblood, the emblem, the name in serif, and the search field, closed
/// off by a fine gold line.
class _Masthead extends StatelessWidget {
  const _Masthead({required this.onSearch});

  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final canPop = Navigator.of(context).canPop();
    return Container(
      decoration: const BoxDecoration(
        color: StudyTone.oxblood,
        border: Border(bottom: BorderSide(color: StudyTone.foil, width: 1)),
      ),
      padding: EdgeInsets.fromLTRB(StudyTone.gutter, top + 10, StudyTone.gutter, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 36,
            child: Row(
              children: [
                if (canPop) ...[
                  IconButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    padding: EdgeInsets.zero,
                    visualDensity: VisualDensity.compact,
                    tooltip: tr('Back'),
                    icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 18),
                  ),
                  const SizedBox(width: 2),
                ],
                const PartyEmblem(size: 20, color: StudyTone.foilLight),
              ],
            ),
          ),
          const SizedBox(height: 22),
          Text('Study Centre', style: Pal.serif(size: 36, color: Colors.white, weight: FontWeight.w500, height: 1.05)),
          const SizedBox(height: 22),
          Material(
            color: Colors.white.withValues(alpha: 0.07),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: Colors.white.withValues(alpha: 0.16)),
            ),
            child: InkWell(
              onTap: onSearch,
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                child: Row(
                  children: [
                    const Icon(Icons.search_rounded, color: StudyTone.foilLight, size: 20),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text('Book, topic, person…',
                          maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: Colors.white.withValues(alpha: 0.72), fontSize: 14.5)),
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

/// Today's reading: a large cover beside its title, on the page itself.
class _Today extends StatelessWidget {
  const _Today({required this.item});

  final StudyItem item;

  @override
  Widget build(BuildContext context) {
    final minutes = item.readMinutes;
    return InkWell(
      onTap: () => openStudyItem(context, item.id),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(StudyTone.gutter, 30, StudyTone.gutter, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text("Today's reading", style: TextStyle(color: Pal.gold.withValues(alpha: 1), fontSize: 13, fontWeight: FontWeight.w600)),
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                StudyCover(item: item, width: 104, height: 144),
                const SizedBox(width: 20),
                Expanded(
                  child: SizedBox(
                    height: 144,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        m.Text(item.title, maxLines: 3, overflow: TextOverflow.ellipsis,
                            style: Pal.serif(size: 21, weight: FontWeight.w500, height: 1.22)),
                        const SizedBox(height: 6),
                        if (item.description.isNotEmpty)
                          Expanded(
                            child: m.Text(item.description,
                                maxLines: 3, overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Pal.inkSoft, fontSize: 13, height: 1.45)),
                          )
                        else
                          const Spacer(),
                        Row(
                          children: [
                            Expanded(
                              child: Text(minutes == null ? item.kind.label : '$minutes min read',
                                  maxLines: 1, style: const TextStyle(color: Pal.muted, fontSize: 12.5)),
                            ),
                            const Text('Read', style: TextStyle(color: StudyTone.oxbloodSoft, fontWeight: FontWeight.w700, fontSize: 14)),
                            const SizedBox(width: 4),
                            const Icon(Icons.chevron_right_rounded, color: StudyTone.oxbloodSoft, size: 18),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Opens the study assistant: ask a question, get an answer from the library
/// (or, failing that, the web) with its sources.
class _Ask extends StatelessWidget {
  const _Ask();

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Pal.paper,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: StudyTone.foil.withValues(alpha: 0.55)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => openStudyAssistant(context),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 12, 16),
          child: Row(
            children: [
              const StudyAssistantAvatar(size: 38),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Ask the study assistant', style: Pal.serif(size: 17, weight: FontWeight.w500)),
                    const SizedBox(height: 3),
                    const Text('Ask about a document, a date or a leader',
                        style: TextStyle(color: Pal.muted, fontSize: 12.5)),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: Pal.muted),
            ],
          ),
        ),
      ),
    );
  }
}

/// The library as a contents page: each section with its count.
class _Contents extends StatelessWidget {
  const _Contents({required this.store});

  final StudyStore store;

  @override
  Widget build(BuildContext context) {
    Widget row(Color cloth, String title, Widget trailing, VoidCallback? onTap) {
      return InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Row(
            children: [
              Container(width: 8, height: 22, decoration: BoxDecoration(color: cloth, borderRadius: BorderRadius.circular(1.5))),
              const SizedBox(width: 16),
              Expanded(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: Pal.serif(size: 18.5, weight: FontWeight.w500))),
              const SizedBox(width: 12),
              trailing,
            ],
          ),
        ),
      );
    }

    Widget count(int n) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            m.Text('$n', style: const TextStyle(color: Pal.muted, fontSize: 14, fontFeatures: [FontFeature.tabularFigures()])),
            const SizedBox(width: 6),
            const Icon(Icons.chevron_right_rounded, color: Pal.muted, size: 20),
          ],
        );

    final rows = <Widget>[
      for (final s in StudySection.values)
        row(StudyTone.cloth(s), s.label, count(store.inSection(s).length), () => openStudySection(context, s)),
      row(const Color(0xFF2F4A35), 'Learning paths',
          const Text('Next phase', style: TextStyle(color: Pal.gold, fontSize: 12.5, fontWeight: FontWeight.w600)), null),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const StudyHeading('The library'),
        const SizedBox(height: 6),
        for (var k = 0; k < rows.length; k++) ...[
          const StudyRule(),
          rows[k],
        ],
        const StudyRule(),
      ],
    );
  }
}

/// For secretaries and study admins: add material, what waits for review,
/// what they added, requests, and who the study admins are.
class _Work extends StatelessWidget {
  const _Work({required this.store});

  final StudyStore store;

  @override
  Widget build(BuildContext context) {
    final r = store.rights;
    final waiting = store.waiting.length;
    final mineOpen = store.mine.where((i) => i.status != StudyStatus.approved).length;
    Widget line(IconData icon, String title, String sub, VoidCallback onTap, {int badge = 0, bool alert = false}) {
      return InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Row(
            children: [
              SizedBox(width: 24, child: Icon(icon, color: alert ? StudyTone.oxbloodSoft : Pal.inkSoft, size: 21)),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(color: Pal.ink, fontWeight: FontWeight.w600, fontSize: 14.5)),
                    const SizedBox(height: 2),
                    Text(sub, style: TextStyle(color: alert ? StudyTone.oxbloodSoft : Pal.muted, fontSize: 12.5)),
                  ],
                ),
              ),
              if (badge > 0)
                Container(
                  constraints: const BoxConstraints(minWidth: 24),
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(color: StudyTone.oxblood, borderRadius: BorderRadius.circular(99)),
                  child: m.Text('$badge', textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12)),
                )
              else
                const Icon(Icons.chevron_right_rounded, color: Pal.muted, size: 20),
            ],
          ),
        ),
      );
    }

    final lines = <Widget>[
      if (r.canAdd)
        line(Icons.add_rounded, 'Add to the library', 'Books, class notes, reports, history', () => openStudyForm(context)),
      if (waiting > 0 || r.reviewCount > 0)
        line(Icons.fact_check_outlined, 'Waiting for your review', '$waiting waiting', () => openStudyReview(context),
            badge: waiting, alert: waiting > 0),
      if (r.canAdd || store.mine.isNotEmpty)
        line(Icons.inventory_2_outlined, 'What I added',
            mineOpen == 0 ? 'Approved and returned items' : '$mineOpen not approved yet',
            () => openStudyReview(context, mine: true)),
      if (r.isAdmin || OrgSession.instance.isSecretary)
        line(Icons.mark_email_unread_outlined, 'Material requests', 'Topics members asked the library for',
            () => openStudyRequests(context)),
      if (r.isAdmin || r.canAdd || OrgSession.instance.isSecretary)
        line(Icons.admin_panel_settings_outlined, 'Study admins', 'Who adds and approves material', () => openStudyAdmins(context)),
    ];
    if (lines.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const StudyHeading('For secretaries and study admins'),
        const SizedBox(height: 6),
        for (var k = 0; k < lines.length; k++) ...[
          const StudyRule(),
          lines[k],
        ],
        const StudyRule(),
      ],
    );
  }
}
