import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;
import 'package:flutter/services.dart';

import '../home/party_style.dart';
import '../l10n/l10n.dart';
import '../organisation/data/org_session.dart';
import '../organisation/widgets/skeleton.dart';
import 'study_admins_screen.dart';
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
/// One search box over everything, today's short reading, the five
/// sections (and learning paths, coming next), and where you left off.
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

  @override
  Widget build(BuildContext context) {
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
            final recent = _store.library.where((i) => i.section != StudySection.news).take(4).toList();
            final r = _store.rights;
            return RefreshIndicator(
              color: Pal.red,
              onRefresh: _store.load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.only(bottom: 120),
                children: [
                  _Header(onSearch: () => openStudySearch(context)),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (!_store.loaded && _store.loading) ...[
                          const SkeletonBlock(height: 120),
                          const SizedBox(height: 14),
                          const SkeletonBlock(height: 170),
                        ] else ...[
                          if (today != null) ...[
                            _TodayCard(item: today),
                            const SizedBox(height: 16),
                          ],
                          _SectionGrid(store: _store),
                          if (r.canAdd || r.reviewCount > 0 || r.isAdmin || OrgSession.instance.isSecretary) ...[
                            const SizedBox(height: 16),
                            _WorkCard(store: _store),
                          ],
                          if (going.isNotEmpty) ...[
                            const SizedBox(height: 22),
                            const StarTitle('Continue reading'),
                            const SizedBox(height: 8),
                            for (final (item, p) in going.take(3))
                              Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: _ContinueCard(item: item, progress: p),
                              ),
                          ],
                          if (saved.isNotEmpty) ...[
                            const SizedBox(height: 14),
                            StarTitle('Saved', action: saved.length > 3 ? tr('See all') : null, onAction: () => openStudyList(context, title: 'Saved', items: saved)),
                            const SizedBox(height: 4),
                            PaperCard(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                              child: Column(children: [
                                for (final i in saved.take(3)) StudyRow(item: i, showSection: true, onTap: () => openStudyItem(context, i.id)),
                              ]),
                            ),
                          ],
                          if (recent.isNotEmpty) ...[
                            const SizedBox(height: 22),
                            const StarTitle('Recently added'),
                            const SizedBox(height: 4),
                            PaperCard(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                              child: Column(children: [
                                for (final i in recent) StudyRow(item: i, showSection: true, onTap: () => openStudyItem(context, i.id)),
                              ]),
                            ),
                          ],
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

class _Header extends StatelessWidget {
  const _Header({required this.onSearch});

  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final canPop = Navigator.of(context).canPop();
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF5E0509), Color(0xFF8E0B12), Color(0xFFB3141C)],
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(30)),
        border: Border(bottom: BorderSide(color: Pal.goldLight, width: 2)),
      ),
      padding: EdgeInsets.fromLTRB(20, top + 12, 20, 22),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            right: -30,
            top: -6,
            child: Icon(Icons.auto_stories_rounded, size: 150, color: Colors.white.withValues(alpha: 0.06)),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (canPop) ...[
                    InkWell(
                      onTap: () => Navigator.of(context).maybePop(),
                      customBorder: const CircleBorder(),
                      child: const Padding(
                        padding: EdgeInsets.all(4),
                        child: Icon(Icons.arrow_back_rounded, color: Colors.white),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  const PartyEmblem(size: 22, color: Colors.white),
                  const SizedBox(width: 8),
                  Text('CPI(M) KERALA CONNECT', style: Pal.eyebrow(color: Pal.goldLight, size: 10)),
                ],
              ),
              const SizedBox(height: 16),
              Text('Study Centre', style: Pal.serif(size: 34, color: Colors.white, weight: FontWeight.w700, height: 1.1)),
              const SizedBox(height: 4),
              Text('Read · Search · Learn',
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 13.5)),
              const SizedBox(height: 16),
              Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  onTap: onSearch,
                  borderRadius: BorderRadius.circular(16),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                    child: Row(
                      children: [
                        const Icon(Icons.search_rounded, color: Pal.muted),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text('Book, topic, person…',
                              style: TextStyle(color: Pal.muted, fontSize: 14.5)),
                        ),
                        Text('ML · EN · Manglish', style: Pal.eyebrow(color: Pal.red, size: 9)),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TodayCard extends StatelessWidget {
  const _TodayCard({required this.item});

  final StudyItem item;

  @override
  Widget build(BuildContext context) {
    final minutes = item.readMinutes;
    return Material(
      color: const Color(0xFFFBF3E4),
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => openStudyItem(context, item.id),
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Pal.goldLight.withValues(alpha: 0.8), width: 1.2),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.schedule_rounded, size: 16, color: Pal.gold),
                  const SizedBox(width: 6),
                  Text("Today's reading", style: TextStyle(color: Pal.gold.withValues(alpha: 1), fontWeight: FontWeight.w800, fontSize: 12.5)),
                  const Spacer(),
                  SectionPill(section: item.section),
                ],
              ),
              const SizedBox(height: 8),
              m.Text(item.title, maxLines: 3, overflow: TextOverflow.ellipsis, style: Pal.serif(size: 19, height: 1.25)),
              if (item.description.isNotEmpty) ...[
                const SizedBox(height: 4),
                m.Text(item.description,
                    maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Pal.inkSoft, fontSize: 12.5, height: 1.35)),
              ],
              const SizedBox(height: 10),
              Row(
                children: [
                  Text(minutes == null ? item.kind.label : '$minutes min read',
                      style: const TextStyle(color: Pal.muted, fontSize: 12.5)),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(color: const Color(0xFF2A0A0B), borderRadius: BorderRadius.circular(20)),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.menu_book_rounded, color: Colors.white, size: 15),
                        SizedBox(width: 6),
                        Text('Read', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12.5)),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The five sections and learning paths, three rows of two.
class _SectionGrid extends StatelessWidget {
  const _SectionGrid({required this.store});

  final StudyStore store;

  @override
  Widget build(BuildContext context) {
    Widget tile(IconData icon, Color color, String title, int? count, VoidCallback? onTap, {String? soon}) {
      return PaperCard(
        onTap: onTap,
        radius: 18,
        padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(color: color.withValues(alpha: 0.11), borderRadius: BorderRadius.circular(11)),
              child: Icon(icon, color: color, size: 20),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(title, maxLines: 1,
                        style: const TextStyle(color: Pal.ink, fontWeight: FontWeight.w800, fontSize: 13.5, height: 1.2)),
                  ),
                  const SizedBox(height: 2),
                  Text(soon ?? (count == null || count == 0 ? 'Coming soon' : count == 1 ? '1 item' : '$count items'),
                      style: TextStyle(color: soon != null ? Pal.gold : Pal.muted, fontSize: 11.5)),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return TileGrid(gap: 10, children: [
      for (final s in StudySection.values)
        tile(s.icon, s.color, s.short, store.inSection(s).length, () => openStudySection(context, s)),
      tile(Icons.route_rounded, const Color(0xFF1E8E4E), 'Learning paths', null, null, soon: 'Next phase'),
    ]);
  }
}

class _ContinueCard extends StatelessWidget {
  const _ContinueCard({required this.item, required this.progress});

  final StudyItem item;
  final StudyProgress progress;

  @override
  Widget build(BuildContext context) {
    return PaperCard(
      onTap: () => item.kind == StudyKind.pdf ? openStudyReader(context, item) : openStudyItem(context, item.id),
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          StudyCover(item: item, width: 46, height: 62),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                m.Text(item.title, maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Pal.ink, fontWeight: FontWeight.w800, fontSize: 14.5, height: 1.25)),
                const SizedBox(height: 4),
                Text(progress.pages == null ? 'Page ${progress.page}' : 'Page ${progress.page} / ${progress.pages}',
                    style: const TextStyle(color: Pal.muted, fontSize: 12)),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: LinearProgressIndicator(
                    value: progress.pages == null ? 0.05 : progress.fraction,
                    minHeight: 5,
                    backgroundColor: Pal.cream,
                    color: Pal.red,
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

/// For secretaries and study admins: add material, what waits for review,
/// what they added, and who the study admins are.
class _WorkCard extends StatelessWidget {
  const _WorkCard({required this.store});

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
          padding: const EdgeInsets.symmetric(vertical: 11),
          child: Row(
            children: [
              ModuleBadge(icon: icon, color: alert ? Pal.red : Pal.study, size: 38),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(color: Pal.ink, fontWeight: FontWeight.w800, fontSize: 14)),
                    Text(sub, style: TextStyle(color: alert ? Pal.red : Pal.muted, fontSize: 12)),
                  ],
                ),
              ),
              if (badge > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: Pal.red, borderRadius: BorderRadius.circular(99)),
                  child: m.Text('$badge', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12)),
                )
              else
                const ChevronDot(size: 26),
            ],
          ),
        ),
      );
    }

    return PaperCard(
      padding: const EdgeInsets.fromLTRB(14, 6, 12, 6),
      child: Column(
        children: [
          if (r.canAdd)
            line(Icons.add_rounded, 'Add to the library', 'Books, class notes, research, history',
                () => openStudyForm(context)),
          if (waiting > 0 || r.reviewCount > 0)
            line(Icons.fact_check_outlined, 'Waiting for your review', '$waiting waiting',
                () => openStudyReview(context), badge: waiting, alert: true),
          if (r.canAdd || store.mine.isNotEmpty)
            line(Icons.inventory_outlined, 'What I added',
                mineOpen == 0 ? 'Approved and returned items' : '$mineOpen not approved yet',
                () => openStudyReview(context, mine: true)),
          if (r.isAdmin || r.canAdd || OrgSession.instance.isSecretary)
            line(Icons.admin_panel_settings_outlined, 'Study admins', 'Who adds and approves material',
                () => openStudyAdmins(context)),
        ],
      ),
    );
  }
}
