import 'dart:async';

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;
import 'package:pdfrx/pdfrx.dart';
import 'package:share_plus/share_plus.dart';

import '../backend/backend.dart';
import '../home/party_style.dart';
import '../l10n/l10n.dart';
import '../organisation/org_ui.dart' show orgInput, showOrgSheet, OrgSheet, orgFilledButton;
import '../organisation/widgets/top_toast.dart';
import 'study_models.dart';
import 'study_store.dart';

/// Opens a PDF in the app's reader, at [page] or where the member stopped.
Future<void> openStudyReader(BuildContext context, StudyItem item, {int? page}) async {
  final store = StudyStore.instance;
  final url = item.filePath == null ? null : await store.fileUrl(item.filePath!);
  if (url == null) {
    showTopToast('Check the internet connection and try again.', title: 'Could not open', kind: ToastKind.error);
    return;
  }
  final saved = store.progress.where((p) => p.itemId == item.id).firstOrNull?.page;
  if (!context.mounted) return;
  await Navigator.of(context).push(MaterialPageRoute<void>(
    settings: RouteSettings(name: 'study/read/${item.id}'),
    builder: (_) => StudyReaderScreen(item: item, url: url, startPage: page ?? saved ?? 1),
  ));
}

/// The reader (concept note, flow 3): the book page by page; it remembers
/// where the member stopped, and keeps their bookmarks and notes.
class StudyReaderScreen extends StatefulWidget {
  const StudyReaderScreen({super.key, required this.item, required this.url, this.startPage = 1});

  final StudyItem item;
  final String url;
  final int startPage;

  @override
  State<StudyReaderScreen> createState() => _StudyReaderScreenState();
}

class _StudyReaderScreenState extends State<StudyReaderScreen> {
  final _controller = PdfViewerController();
  late int _page = widget.startPage;
  int? _pages;
  Timer? _save;

  StudyStore get _store => StudyStore.instance;

  @override
  void dispose() {
    _save?.cancel();
    _saveNow();
    super.dispose();
  }

  void _saveNow() {
    if (_pages == null) return;
    unawaited(_store.setProgress(widget.item, _page, pages: _pages, finished: _page >= _pages!));
  }

  void _pageChanged(int? page) {
    if (page == null || page == _page) return;
    setState(() => _page = page);
    _save?.cancel();
    _save = Timer(const Duration(seconds: 2), _saveNow);
  }

  bool get _bookmarked => _store.marks.any((mk) => mk.itemId == widget.item.id && mk.page == _page && mk.note.isEmpty && mk.quote.isEmpty);

  Future<void> _toggleBookmark() async {
    final existing = _store.marks.where((mk) => mk.itemId == widget.item.id && mk.page == _page && mk.note.isEmpty && mk.quote.isEmpty).firstOrNull;
    try {
      if (existing != null) {
        await Backend.db.from('study_marks').delete().eq('id', existing.id);
        showTopToast('Bookmark removed.', kind: ToastKind.success);
      } else {
        await Backend.db.from('study_marks').insert({'member_id': _store.me, 'item_id': widget.item.id, 'page': _page});
        showTopToast('Page $_page bookmarked.', kind: ToastKind.success);
      }
      await _store.load();
      if (mounted) setState(() {});
    } catch (_) {
      showTopToast('Check the internet connection and try again.', title: 'Not saved', kind: ToastKind.error);
    }
  }

  Future<void> _addNote() async {
    final saved = await showOrgSheet<bool>(context, _NoteSheet(item: widget.item, page: _page));
    if (saved == true) {
      await _store.load();
      if (mounted) setState(() {});
    }
  }

  Future<void> _showMarks() async {
    final page = await showOrgSheet<int>(context, _MarksSheet(item: widget.item));
    if (page != null) await _controller.goToPage(pageNumber: page);
  }

  void _share() {
    final i = widget.item;
    final who = i.author.isEmpty ? '' : ' — ${i.author}';
    SharePlus.instance.share(ShareParams(
      text: '${i.title}$who\n${tr('Page')} $_page · ${tr('Study Centre')}, CPI(M) Kerala Connect',
    ));
  }

  @override
  Widget build(BuildContext context) {
    final i = widget.item;
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Scaffold(
      backgroundColor: const Color(0xFFEDE6DF),
      appBar: AppBar(
        backgroundColor: Pal.ivory,
        surfaceTintColor: Colors.transparent,
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            m.Text(i.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Pal.ink, fontWeight: FontWeight.w800, fontSize: 15.5)),
            Text(_pages == null ? 'Opening…' : 'Page $_page / $_pages',
                style: const TextStyle(color: Pal.muted, fontSize: 12)),
          ],
        ),
        actions: [
          IconButton(
            tooltip: tr('Bookmarks and notes'),
            onPressed: _showMarks,
            icon: const Icon(Icons.list_alt_rounded),
          ),
        ],
      ),
      body: PdfViewer.uri(
        Uri.parse(widget.url),
        controller: _controller,
        initialPageNumber: widget.startPage,
        params: PdfViewerParams(
          backgroundColor: const Color(0xFFEDE6DF),
          margin: 10,
          onViewerReady: (document, controller) {
            setState(() => _pages = document.pages.length);
            if (i.pageCount != document.pages.length) _saveNow();
          },
          onPageChanged: _pageChanged,
          loadingBannerBuilder: (context, downloaded, total) => Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(
                  color: Pal.red,
                  value: total == null || total == 0 ? null : downloaded / total,
                ),
                const SizedBox(height: 12),
                const Text('Opening the book…', style: TextStyle(color: Pal.muted)),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: Container(
        padding: EdgeInsets.fromLTRB(8, 6, 8, 6 + bottom),
        decoration: const BoxDecoration(color: Pal.ivory, border: Border(top: BorderSide(color: Pal.line))),
        child: Row(
          children: [
            _BarButton(
              icon: _bookmarked ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
              label: 'Bookmark',
              active: _bookmarked,
              onTap: _toggleBookmark,
            ),
            _BarButton(icon: Icons.edit_note_rounded, label: 'Note', onTap: _addNote),
            _BarButton(icon: Icons.ios_share_rounded, label: 'Share', onTap: _share),
            _BarButton(
              icon: Icons.headphones_rounded,
              label: 'Listen',
              onTap: () => showTopToast('Listening in Malayalam comes in the next phase.', kind: ToastKind.info),
              dim: true,
            ),
          ],
        ),
      ),
    );
  }
}

class _BarButton extends StatelessWidget {
  const _BarButton({required this.icon, required this.label, required this.onTap, this.active = false, this.dim = false});

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;
  final bool dim;

  @override
  Widget build(BuildContext context) {
    final color = active ? Pal.red : (dim ? Pal.muted.withValues(alpha: 0.6) : Pal.redDeep);
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: color, size: 24),
              const SizedBox(height: 2),
              Text(label, style: TextStyle(color: color, fontSize: 11.5, fontWeight: FontWeight.w700)),
            ],
          ),
        ),
      ),
    );
  }
}

/// A note on a page (and the words it is about, if any).
class _NoteSheet extends StatefulWidget {
  const _NoteSheet({required this.item, required this.page});

  final StudyItem item;
  final int page;

  @override
  State<_NoteSheet> createState() => _NoteSheetState();
}

class _NoteSheetState extends State<_NoteSheet> {
  final _quote = TextEditingController();
  final _note = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _quote.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_note.text.trim().isEmpty && _quote.text.trim().isEmpty) return;
    setState(() => _saving = true);
    try {
      await Backend.db.from('study_marks').insert({
        'member_id': StudyStore.instance.me,
        'item_id': widget.item.id,
        'page': widget.page,
        'quote': _quote.text.trim(),
        'note': _note.text.trim(),
      });
      if (mounted) Navigator.of(context).pop(true);
      showTopToast('Note saved.', kind: ToastKind.success);
    } catch (_) {
      if (mounted) setState(() => _saving = false);
      showTopToast('Check the internet connection and try again.', title: 'Not saved', kind: ToastKind.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    return OrgSheet(
      title: 'Note on page ${widget.page}',
      subtitle: widget.item.title,
      children: [
        TextField(
          controller: _quote,
          minLines: 1,
          maxLines: 4,
          decoration: orgInput('The line it is about (optional)', icon: Icons.format_quote_rounded),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _note,
          autofocus: true,
          minLines: 3,
          maxLines: 8,
          textCapitalization: TextCapitalization.sentences,
          decoration: orgInput('My note', icon: Icons.edit_note_rounded).copyWith(alignLabelWithHint: true),
        ),
        const SizedBox(height: 14),
        FilledButton(onPressed: _saving ? null : _save, style: orgFilledButton, child: Text(_saving ? 'Saving…' : 'Save note')),
      ],
    );
  }
}

/// The member's bookmarks and notes in this book; tap to go to the page.
class _MarksSheet extends StatelessWidget {
  const _MarksSheet({required this.item});

  final StudyItem item;

  @override
  Widget build(BuildContext context) {
    final marks = StudyStore.instance.marks.where((mk) => mk.itemId == item.id && mk.page != null).toList()
      ..sort((a, b) => a.page!.compareTo(b.page!));
    return OrgSheet(
      title: 'Bookmarks and notes',
      subtitle: item.title,
      children: [
        if (marks.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Text('Bookmark a page or write a note, and it shows here.', style: TextStyle(color: Pal.muted)),
          ),
        for (final mk in marks)
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            leading: Container(
              width: 44,
              padding: const EdgeInsets.symmetric(vertical: 6),
              decoration: BoxDecoration(color: Pal.redSoft, borderRadius: BorderRadius.circular(10)),
              child: Column(
                children: [
                  const Text('Page', style: TextStyle(color: Pal.redDeep, fontSize: 9.5, fontWeight: FontWeight.w700)),
                  m.Text('${mk.page}', style: const TextStyle(color: Pal.redDeep, fontSize: 16, fontWeight: FontWeight.w800)),
                ],
              ),
            ),
            title: mk.note.isEmpty && mk.quote.isEmpty
                ? const Text('Bookmark', style: TextStyle(fontWeight: FontWeight.w700))
                : m.Text(mk.note.isNotEmpty ? mk.note : '“${mk.quote}”',
                    maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: mk.quote.isNotEmpty && mk.note.isNotEmpty
                ? m.Text('“${mk.quote}”', maxLines: 2, overflow: TextOverflow.ellipsis)
                : null,
            onTap: () => Navigator.of(context).pop(mk.page),
          ),
      ],
    );
  }
}
