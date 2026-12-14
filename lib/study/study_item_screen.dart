import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;

import '../home/party_style.dart';
import '../home/public_post_forms.dart' show confirmRemove;
import '../l10n/l10n.dart';
import '../organisation/org_ui.dart' show orgInput, showOrgSheet, OrgSheet, orgFilledButton;
import '../organisation/utils/org_format.dart';
import '../organisation/widgets/top_toast.dart';
import 'study_form_screen.dart';
import 'study_history_screen.dart' show StudyPortrait;
import 'study_models.dart';
import 'study_news_screen.dart' show StudyNewsDetail;
import 'study_reader_screen.dart';
import 'study_store.dart';
import 'study_widgets.dart';

void openStudyItem(BuildContext context, String id) => Navigator.of(context).push(MaterialPageRoute<void>(
      settings: RouteSettings(name: 'study/item/$id'),
      builder: (_) => StudyItemScreen(itemId: id),
    ));

/// One item: what it is, where it comes from, and the way in. The person
/// who added it sees its review status; a reviewer approves or returns it
/// here; study admins can edit it, hide it or make it today's reading.
class StudyItemScreen extends StatelessWidget {
  const StudyItemScreen({super.key, required this.itemId});

  final String itemId;

  @override
  Widget build(BuildContext context) {
    final store = StudyStore.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([store, AppLanguage.instance]),
      builder: (context, _) {
        final i = store.byId(itemId);
        if (i == null) {
          return Scaffold(
            backgroundColor: Pal.ivory,
            appBar: AppBar(backgroundColor: Pal.ivory),
            body: const StudyEmpty(icon: Icons.search_off_rounded, title: 'This is no longer in the library'),
          );
        }
        if (i.section == StudySection.news) return StudyNewsDetail(item: i);
        final s = i.section;
        final saved = store.isSaved(i.id);
        return Scaffold(
          backgroundColor: Pal.ivory,
          appBar: AppBar(
            backgroundColor: Pal.ivory,
            surfaceTintColor: Colors.transparent,
            actions: [
              if (i.isApproved)
                IconButton(
                  tooltip: tr(saved ? 'Saved' : 'Save'),
                  onPressed: () => store.toggleSave(i),
                  icon: Icon(saved ? Icons.bookmark_rounded : Icons.bookmark_border_rounded, color: saved ? Pal.red : Pal.ink),
                ),
              if (store.canEdit(i) || store.canRemove(i) || store.rights.isAdmin)
                IconButton(
                  tooltip: tr('More'),
                  onPressed: () => _more(context, i),
                  icon: const Icon(Icons.more_vert_rounded),
                ),
            ],
          ),
          bottomNavigationBar: _BottomBar(item: i),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(18, 4, 18, 30),
            children: [
              if (i.status != StudyStatus.approved || !i.isPublished) ...[
                _StatusBanner(item: i),
                const SizedBox(height: 14),
              ],
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (i.kind == StudyKind.biography)
                    StudyPortrait(item: i, size: 96)
                  else
                    StudyCover(item: i, width: 86, height: 116),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SectionPill(section: s, short: false),
                        const SizedBox(height: 8),
                        m.Text(i.title, style: Pal.serif(size: 22, weight: FontWeight.w700, height: 1.2)),
                        if (i.author.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          m.Text(i.author, style: const TextStyle(color: Pal.inkSoft, fontSize: 13.5, fontWeight: FontWeight.w600)),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _Fact(icon: i.kind.icon, text: tr(i.kind.label)),
                  if (i.subtype != null && s.subtypeLabel(i.subtype).isNotEmpty) _Fact(icon: Icons.label_outline_rounded, text: tr(s.subtypeLabel(i.subtype))),
                  _Fact(icon: Icons.translate_rounded, text: tr(studyLanguage(i.language))),
                  if (i.year != null) _Fact(icon: Icons.calendar_today_rounded, text: '${i.year}'),
                  if (i.pageCount != null) _Fact(icon: Icons.description_outlined, text: tr('${i.pageCount} pages')),
                  if (i.readMinutes != null) _Fact(icon: Icons.schedule_rounded, text: tr('${i.readMinutes} min read')),
                  if (i.fileSize != null) _Fact(icon: Icons.sd_storage_outlined, text: studySize(i.fileSize)),
                  if (i.place.isNotEmpty) _Fact(icon: Icons.place_outlined, text: i.place, raw: true),
                ],
              ),
              if (i.photoPath != null) ...[
                const SizedBox(height: 16),
                _Photo(path: i.photoPath!),
              ],
              if (i.kind == StudyKind.biography && (i.born != null || i.roles.isNotEmpty)) ...[
                const SizedBox(height: 18),
                _Biography(item: i),
              ],
              if (i.kind == StudyKind.biography && store.relatedTo(i).isNotEmpty) ...[
                const SizedBox(height: 18),
                const _Label('In the library'),
                PaperCard(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                  child: Column(children: [
                    for (final r in store.relatedTo(i).take(6))
                      StudyRow(item: r, showSection: true, onTap: () => openStudyItem(context, r.id)),
                  ]),
                ),
              ],
              if (i.description.isNotEmpty) ...[
                const SizedBox(height: 18),
                const _Label('About'),
                m.Text(i.description, style: const TextStyle(color: Pal.ink, fontSize: 14.5, height: 1.55)),
              ],
              if (i.body.isNotEmpty) ...[
                const SizedBox(height: 18),
                _Label(switch (i.kind) {
                  StudyKind.biography => 'Life story',
                  StudyKind.event => 'What happened',
                  _ => 'Read',
                }),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Pal.line),
                  ),
                  child: SelectableText(i.body, style: const TextStyle(color: Pal.ink, fontSize: 15.5, height: 1.65)),
                ),
              ],
              if (i.topics.isNotEmpty) ...[
                const SizedBox(height: 18),
                const _Label('Topics'),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final t in i.topics)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(color: Pal.cream, borderRadius: BorderRadius.circular(99)),
                        child: m.Text('#$t', style: const TextStyle(color: Pal.inkSoft, fontSize: 12.5, fontWeight: FontWeight.w600)),
                      ),
                  ],
                ),
              ],
              if (i.source.isNotEmpty) ...[
                const SizedBox(height: 18),
                const _Label('Source'),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(i.isApproved ? Icons.verified_rounded : Icons.source_outlined,
                        size: 18, color: i.isApproved ? const Color(0xFF1E8E4E) : Pal.muted),
                    const SizedBox(width: 8),
                    Expanded(child: m.Text(i.source, style: const TextStyle(color: Pal.ink, fontSize: 13.5, height: 1.4))),
                  ],
                ),
                if (i.isApproved && i.section == StudySection.history)
                  const Padding(
                    padding: EdgeInsets.only(left: 26, top: 2),
                    child: Text('Source checked', style: TextStyle(color: Color(0xFF1E8E4E), fontSize: 12, fontWeight: FontWeight.w700)),
                  ),
              ],
              const SizedBox(height: 22),
              m.Text(
                [tr('Added by'), studyFrom(i)].join(' '),
                style: const TextStyle(color: Pal.muted, fontSize: 12),
              ),
              if (i.isApproved && i.reviewedAt != null)
                m.Text('${tr('Approved')} · ${formatDate(i.reviewedAt!)}', style: const TextStyle(color: Pal.muted, fontSize: 12)),
            ],
          ),
        );
      },
    );
  }

  Future<void> _more(BuildContext context, StudyItem i) async {
    final store = StudyStore.instance;
    final choice = await showOrgSheet<String>(
      context,
      OrgSheet(
        title: i.title,
        children: [
          if (store.canEdit(i))
            ListTile(
              leading: const Icon(Icons.edit_rounded, color: Pal.red),
              title: const Text('Edit'),
              subtitle: i.status == StudyStatus.approved || store.rights.isAdmin ? null : const Text('It goes back for approval'),
              onTap: () => Navigator.of(context).pop('edit'),
            ),
          if (store.rights.isAdmin && i.isApproved && i.isPublished)
            ListTile(
              leading: const Icon(Icons.wb_sunny_outlined, color: Pal.gold),
              title: const Text("Make it today's reading"),
              onTap: () => Navigator.of(context).pop('feature'),
            ),
          if (store.rights.isAdmin && i.isApproved)
            ListTile(
              leading: Icon(i.isPublished ? Icons.visibility_off_rounded : Icons.visibility_rounded, color: Pal.red),
              title: Text(i.isPublished ? 'Hide from members' : 'Show to members'),
              onTap: () => Navigator.of(context).pop('toggle'),
            ),
          if (store.canRemove(i))
            ListTile(
              leading: const Icon(Icons.delete_outline_rounded, color: Pal.red),
              title: const Text('Remove'),
              onTap: () => Navigator.of(context).pop('remove'),
            ),
        ],
      ),
    );
    if (choice == null || !context.mounted) return;
    try {
      switch (choice) {
        case 'edit':
          await openStudyForm(context, existing: i);
        case 'feature':
          await store.feature(i);
          showTopToast("It is today's reading now.", kind: ToastKind.success);
        case 'toggle':
          await store.setPublished(i, !i.isPublished);
          showTopToast(i.isPublished ? 'Hidden from members.' : 'Now shown to members.', kind: ToastKind.success);
        case 'remove':
          if (await confirmRemove(context, 'Remove this from the library?')) {
            await store.remove(i);
            if (context.mounted) Navigator.of(context).maybePop();
            showTopToast('Removed.', kind: ToastKind.success);
          }
      }
    } on StudyError catch (e) {
      showTopToast(e.message, title: 'Not saved', kind: ToastKind.error);
    }
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(text.toUpperCase(), style: Pal.eyebrow(color: Pal.gold, size: 10.5)),
      );
}

class _Fact extends StatelessWidget {
  const _Fact({required this.icon, required this.text, this.raw = false});

  final IconData icon;
  final String text;
  final bool raw;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: Pal.line),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: Pal.muted),
          const SizedBox(width: 5),
          raw
              ? m.Text(text, style: const TextStyle(color: Pal.inkSoft, fontSize: 12, fontWeight: FontWeight.w600))
              : Text(text, style: const TextStyle(color: Pal.inkSoft, fontSize: 12, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

class _Photo extends StatelessWidget {
  const _Photo({required this.path});

  final String path;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: FutureBuilder<String?>(
        future: StudyStore.instance.fileUrl(path),
        builder: (context, snap) {
          final url = snap.data;
          if (url == null) {
            return Container(height: 200, color: Pal.cream, alignment: Alignment.center,
                child: const Icon(Icons.photo_rounded, color: Pal.muted, size: 36));
          }
          return Image.network(url, fit: BoxFit.cover, width: double.infinity);
        },
      ),
    );
  }
}

class _Biography extends StatelessWidget {
  const _Biography({required this.item});

  final StudyItem item;

  @override
  Widget build(BuildContext context) {
    final years = [
      if (item.born != null) (item.born!, 'Born'),
      ...item.milestones,
      if (item.died != null) (item.died!, 'Died'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final r in item.roles)
          Container(
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: Pal.line)),
            child: m.Text(r, style: const TextStyle(color: Pal.ink, fontSize: 13.5, fontWeight: FontWeight.w600)),
          ),
        if (years.isNotEmpty) ...[
          const SizedBox(height: 10),
          const _Label('Life'),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final (y, label) in years)
                  Container(
                    width: 96,
                    margin: const EdgeInsets.only(right: 8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: Pal.line)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        m.Text('$y', style: Pal.serif(size: 18, color: Pal.gold, weight: FontWeight.w700)),
                        Text(label, maxLines: 2, style: const TextStyle(color: Pal.inkSoft, fontSize: 11.5)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({required this.item});

  final StudyItem item;

  @override
  Widget build(BuildContext context) {
    final (color, icon, title, text) = !item.isPublished && item.isApproved
        ? (Pal.muted, Icons.visibility_off_rounded, 'Hidden from members', 'A study admin has hidden it.')
        : switch (item.status) {
            StudyStatus.pending => (
                Pal.gold,
                Icons.schedule_rounded,
                'Waiting for review',
                'Members see it once another secretary or a study admin approves it.'
              ),
            StudyStatus.returned => (Pal.red, Icons.undo_rounded, 'Returned with a note', item.reviewNote),
            StudyStatus.approved => (const Color(0xFF1E8E4E), Icons.verified_rounded, 'Approved', ''),
          };
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 14)),
                if (text.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  item.status == StudyStatus.returned
                      ? m.Text(text, style: const TextStyle(color: Pal.ink, fontSize: 13, height: 1.4))
                      : Text(text, style: const TextStyle(color: Pal.inkSoft, fontSize: 12.5, height: 1.4)),
                ],
                if (item.status == StudyStatus.returned && StudyStore.instance.canEdit(item)) ...[
                  const SizedBox(height: 8),
                  TextButton.icon(
                    onPressed: () => openStudyForm(context, existing: item),
                    style: TextButton.styleFrom(foregroundColor: Pal.red, padding: EdgeInsets.zero, visualDensity: VisualDensity.compact),
                    icon: const Icon(Icons.edit_rounded, size: 17),
                    label: const Text('Fix and send again'),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The way in (Read / Open / Watch), or Approve / Return for a reviewer.
class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.item});

  final StudyItem item;

  @override
  Widget build(BuildContext context) {
    final store = StudyStore.instance;
    final bottom = MediaQuery.paddingOf(context).bottom;
    final review = store.canReview(item);
    final hasOpen = item.filePath != null || item.linkUrl != null;
    if (!review && !hasOpen) return const SizedBox.shrink();
    final (openLabel, openIcon) = switch (item.kind) {
      StudyKind.pdf => ('Read', Icons.menu_book_rounded),
      StudyKind.video => ('Watch', Icons.play_arrow_rounded),
      _ => ('Open', Icons.open_in_new_rounded),
    };
    return Container(
      padding: EdgeInsets.fromLTRB(16, 10, 16, 10 + bottom),
      decoration: BoxDecoration(
        color: Colors.white,
        border: const Border(top: BorderSide(color: Pal.line)),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 12, offset: const Offset(0, -4))],
      ),
      child: review
          ? Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (hasOpen)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => (item.kind == StudyKind.pdf ? openStudyReader(context, item) : store.open(context, item)),
                      style: TextButton.styleFrom(foregroundColor: Pal.inkSoft, visualDensity: VisualDensity.compact),
                      icon: Icon(openIcon, size: 18),
                      label: Text('$openLabel it before deciding'),
                    ),
                  ),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () => _approve(context),
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF1E8E4E),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        icon: const Icon(Icons.check_rounded),
                        label: const Text('Approve'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => showReturnSheet(context, item),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Pal.ink,
                          side: const BorderSide(color: Pal.line),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        icon: const Icon(Icons.undo_rounded),
                        label: const Text('Return'),
                      ),
                    ),
                  ],
                ),
              ],
            )
          : FilledButton.icon(
              onPressed: () => (item.kind == StudyKind.pdf ? openStudyReader(context, item) : store.open(context, item)),
              style: FilledButton.styleFrom(
                backgroundColor: Pal.red,
                padding: const EdgeInsets.symmetric(vertical: 15),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              icon: Icon(openIcon),
              label: Text(openLabel, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
            ),
    );
  }

  Future<void> _approve(BuildContext context) async {
    try {
      await StudyStore.instance.review(item, approve: true);
      showTopToast('Approved. Members can see it now.', kind: ToastKind.success);
    } on StudyError catch (e) {
      showTopToast(e.message, title: 'Not saved', kind: ToastKind.error);
    }
  }
}

/// Return an item to the person who added it, with what to fix.
Future<void> showReturnSheet(BuildContext context, StudyItem item) =>
    showOrgSheet<void>(context, _ReturnSheet(item: item));

class _ReturnSheet extends StatefulWidget {
  const _ReturnSheet({required this.item});

  final StudyItem item;

  @override
  State<_ReturnSheet> createState() => _ReturnSheetState();
}

class _ReturnSheetState extends State<_ReturnSheet> {
  final _note = TextEditingController();
  bool _saving = false;
  String? _error;

  static const _quick = ['Add the source', 'Wrong section', 'Check the title', 'File does not open'];

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_note.text.trim().isEmpty) {
      setState(() => _error = 'Write what needs fixing.');
      return;
    }
    setState(() => _saving = true);
    try {
      await StudyStore.instance.review(widget.item, approve: false, note: _note.text.trim());
      if (mounted) Navigator.of(context).pop();
      showTopToast('Returned with your note.', kind: ToastKind.success);
    } on StudyError catch (e) {
      if (mounted) setState(() => _saving = false);
      showTopToast(e.message, title: 'Not saved', kind: ToastKind.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    return OrgSheet(
      title: 'Return with a note',
      subtitle: widget.item.title,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final q in _quick)
              ActionChip(
                label: Text(q),
                onPressed: () => setState(() {
                  _note.text = tr(q);
                  _error = null;
                }),
                backgroundColor: Colors.white,
                side: const BorderSide(color: Pal.line),
              ),
          ],
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _note,
          minLines: 2,
          maxLines: 5,
          textCapitalization: TextCapitalization.sentences,
          decoration: orgInput('What needs fixing', icon: Icons.edit_note_rounded).copyWith(errorText: trn(_error)),
        ),
        const SizedBox(height: 14),
        FilledButton(
          onPressed: _saving ? null : _send,
          style: orgFilledButton,
          child: Text(_saving ? 'Sending…' : 'Return'),
        ),
      ],
    );
  }
}
