import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;

import '../home/party_style.dart';
import '../l10n/l10n.dart';
import '../organisation/widgets/top_toast.dart';
import 'study_item_screen.dart';
import 'study_models.dart';
import 'study_store.dart';
import 'study_widgets.dart';

void openStudyReview(BuildContext context, {bool mine = false}) => Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => StudyReviewScreen(startOnMine: mine),
    ));

/// Waiting for review (concept note, flow 7 right): what others added that
/// the signed-in secretary or study admin may approve, what they decided,
/// and what they added themselves.
class StudyReviewScreen extends StatefulWidget {
  const StudyReviewScreen({super.key, this.startOnMine = false});

  final bool startOnMine;

  @override
  State<StudyReviewScreen> createState() => _StudyReviewScreenState();
}

class _StudyReviewScreenState extends State<StudyReviewScreen> {
  late int _tab = widget.startOnMine ? 3 : 0;

  @override
  void initState() {
    super.initState();
    StudyStore.instance.load();
  }

  @override
  Widget build(BuildContext context) {
    final store = StudyStore.instance;
    return Scaffold(
      backgroundColor: Pal.ivory,
      appBar: AppBar(
        backgroundColor: Pal.ivory,
        surfaceTintColor: Colors.transparent,
        titleSpacing: 0,
        title: ListenableBuilder(
          listenable: store,
          builder: (context, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Review', style: Pal.serif(size: 20, weight: FontWeight.w700)),
              Text('${store.waiting.length} waiting', style: const TextStyle(color: Pal.muted, fontSize: 12)),
            ],
          ),
        ),
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge([store, AppLanguage.instance]),
        builder: (context, _) {
          final waiting = store.waiting;
          final decided = store.reviewedByMe;
          final approved = decided.where((i) => i.status == StudyStatus.approved).toList();
          final returned = decided.where((i) => i.status == StudyStatus.returned).toList();
          final mine = store.mine;
          final lists = [waiting, approved, returned, mine];
          final shown = lists[_tab];
          return RefreshIndicator(
            color: StudyTone.oxblood,
            onRefresh: store.load,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(16, 4, 16, 30 + MediaQuery.paddingOf(context).bottom),
              children: [
                SizedBox(
                  height: 42,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      _tabChip(0, 'Waiting', waiting.length),
                      _tabChip(1, 'Approved', approved.length),
                      _tabChip(2, 'Returned', returned.length),
                      _tabChip(3, 'I added', mine.length),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                if (shown.isEmpty)
                  StudyEmpty(
                    icon: _tab == 0 ? Icons.task_alt_rounded : Icons.inventory_outlined,
                    title: switch (_tab) {
                      0 => 'Nothing waiting',
                      1 => 'You have not approved anything yet',
                      2 => 'You have not returned anything',
                      _ => 'You have not added anything yet',
                    },
                    message: _tab == 0 ? 'New material from the committees below you will appear here.' : null,
                  )
                else
                  for (final i in shown)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _ReviewCard(item: i, actions: _tab == 0),
                    ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _tabChip(int i, String label, int count) {
    final selected = _tab == i;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text('$label $count'),
        selected: selected,
        onSelected: (_) => setState(() => _tab = i),
        selectedColor: Pal.red,
        backgroundColor: Pal.paper,
        shape: const StadiumBorder(),
        labelStyle: TextStyle(color: selected ? Colors.white : Pal.ink, fontWeight: FontWeight.w700, fontSize: 13),
        side: BorderSide(color: selected ? Pal.red : Pal.line),
        showCheckmark: false,
      ),
    );
  }
}

class _ReviewCard extends StatelessWidget {
  const _ReviewCard({required this.item, required this.actions});

  final StudyItem item;
  final bool actions;

  @override
  Widget build(BuildContext context) {
    final i = item;
    final fileLine = [
      tr(i.kind.label),
      if (i.pageCount != null) tr('${i.pageCount} pages'),
      if (i.fileSize != null) studySize(i.fileSize),
      if (i.source.isNotEmpty) '${tr('Source')}: ${i.source}',
    ].join(' · ');
    return Container(
      decoration: BoxDecoration(
        color: Pal.paper,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: actions ? Pal.goldLight : Colors.white, width: actions ? 1.4 : 1.2),
        boxShadow: Pal.soft,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => openStudyItem(context, i.id),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    SectionPill(section: i.section),
                    const Spacer(),
                    StatusPill(status: i.status),
                  ],
                ),
                const SizedBox(height: 8),
                m.Text(i.title, style: const TextStyle(color: Pal.ink, fontWeight: FontWeight.w800, fontSize: 15.5, height: 1.3)),
                const SizedBox(height: 4),
                m.Text('${tr('Added by')} ${studyFrom(i)}', style: const TextStyle(color: Pal.muted, fontSize: 12)),
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(color: Pal.cream, borderRadius: BorderRadius.circular(10)),
                  child: Row(
                    children: [
                      Icon(i.kind.icon, size: 16, color: Pal.inkSoft),
                      const SizedBox(width: 6),
                      Expanded(
                        child: m.Text(fileLine, maxLines: 2, overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Pal.inkSoft, fontSize: 12)),
                      ),
                    ],
                  ),
                ),
                if (i.status == StudyStatus.returned && i.reviewNote.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  m.Text('“${i.reviewNote}”', style: const TextStyle(color: Pal.red, fontSize: 12.5, fontStyle: FontStyle.italic)),
                ],
                if (actions) ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () async {
                            try {
                              await StudyStore.instance.review(i, approve: true);
                              showTopToast('Approved. Members can see it now.', kind: ToastKind.success);
                            } on StudyError catch (e) {
                              showTopToast(e.message, title: 'Not saved', kind: ToastKind.error);
                            }
                          },
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF1E8E4E),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          icon: const Icon(Icons.check_rounded, size: 18),
                          label: const Text('Approve'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => showReturnSheet(context, i),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Pal.ink,
                            side: const BorderSide(color: Pal.line),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          icon: const Icon(Icons.undo_rounded, size: 18),
                          label: const Text('Return'),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
