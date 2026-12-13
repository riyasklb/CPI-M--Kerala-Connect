import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FileOptions;

import '../../backend/backend.dart';
import '../../home/public_content.dart' show PublicContent;
import '../../home/public_post_forms.dart' show confirmRemove;
import '../../home/visitor/leadership_screen.dart' show DocumentTile;
import '../../home/visitor/visitor_widgets.dart' show openLink;
import '../../l10n/l10n.dart';
import '../data/org_models.dart';
import '../data/org_repository.dart';
import '../data/org_session.dart';
import '../org_ui.dart';
import '../../home/party_style.dart';
import '../utils/org_format.dart';
import '../widgets/top_toast.dart';

// Party study library for members (table study_items): party class notes,
// documents, books and periodicals, as PDFs (private bucket study-files)
// or links. The State and District committees add them; every signed-in
// member reads them. The public party documents on cpimkerala.org are
// listed here too.

enum StudySection {
  classNotes('class', 'Party classes', Icons.school_rounded),
  document('document', 'Documents', Icons.description_rounded),
  book('book', 'Books', Icons.menu_book_rounded),
  periodical('periodical', 'Periodicals', Icons.newspaper_rounded);

  const StudySection(this.db, this.label, this.icon);

  final String db;
  final String label;
  final IconData icon;

  static StudySection fromDb(String v) => values.where((s) => s.db == v).firstOrNull ?? document;
}

class StudyItem {
  const StudyItem({
    required this.id,
    required this.unitId,
    required this.section,
    required this.title,
    this.author = '',
    this.description = '',
    this.filePath,
    this.fileName,
    this.fileSize,
    this.linkUrl,
    this.isPublished = true,
    required this.createdAt,
  });

  final String id;
  final String unitId;
  final StudySection section;
  final String title;
  final String author;
  final String description;
  final String? filePath;
  final String? fileName;
  final int? fileSize;
  final String? linkUrl;
  final bool isPublished;
  final DateTime createdAt;

  bool get isPdf => filePath != null;
}

const String _bucket = 'study-files';

class StudyLibrary extends ChangeNotifier {
  StudyLibrary._();

  static final StudyLibrary instance = StudyLibrary._();

  List<StudyItem> items = const [];
  bool loading = false;
  bool loaded = false;
  bool failed = false;

  /// State and District secretaries add to the library.
  bool get canPost {
    final s = OrgSession.instance;
    return s.isSecretary && (s.unit.level == OrgLevel.state || s.unit.level == OrgLevel.district);
  }

  String get postingUnitId => OrgSession.instance.unitId;
  bool canEdit(StudyItem i) => canPost && i.unitId == postingUnitId;

  Future<void> load() async {
    if (loading) return;
    loading = true;
    notifyListeners();
    try {
      final rows = await Backend.db
          .from('study_items')
          .select('id, unit_id, section, title, author, description, file_path, file_name, file_size, '
              'link_url, is_published, created_at')
          .order('created_at', ascending: false)
          .limit(500);
      items = [
        for (final r in rows)
          StudyItem(
            id: '${r['id']}',
            unitId: '${r['unit_id']}',
            section: StudySection.fromDb('${r['section']}'),
            title: '${r['title']}',
            author: '${r['author'] ?? ''}',
            description: '${r['description'] ?? ''}',
            filePath: r['file_path'] as String?,
            fileName: r['file_name'] as String?,
            fileSize: (r['file_size'] as num?)?.toInt(),
            linkUrl: r['link_url'] as String?,
            isPublished: r['is_published'] as bool? ?? true,
            createdAt: DateTime.tryParse('${r['created_at']}')?.toLocal() ?? DateTime.now(),
          ),
      ];
      failed = false;
      loaded = true;
    } catch (e) {
      debugPrint('study_items: $e');
      failed = !loaded;
    }
    loading = false;
    notifyListeners();
  }

  /// Uploads a PDF under the committee's folder; returns its path.
  Future<String> uploadPdf(String unitId, Uint8List bytes, String name) async {
    final safe = name.replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '_').replaceAll(RegExp(r'_+'), '_');
    final path = '$unitId/${Backend.newId()}/${safe.isEmpty ? 'file.pdf' : safe}';
    await Backend.db.storage.from(_bucket).uploadBinary(
          path,
          bytes,
          fileOptions: const FileOptions(contentType: 'application/pdf', upsert: false),
        );
    return path;
  }

  Future<void> save(StudyItem i) async {
    await Backend.db.from('study_items').upsert({
      'id': i.id,
      'unit_id': i.unitId,
      'section': i.section.db,
      'title': i.title,
      'author': i.author,
      'description': i.description,
      'file_path': i.filePath,
      'file_name': i.fileName,
      'file_size': i.fileSize,
      'link_url': i.linkUrl,
      'is_published': i.isPublished,
    });
    await load();
  }

  Future<void> setPublished(StudyItem i, bool published) async {
    await Backend.db.from('study_items').update({'is_published': published}).eq('id', i.id);
    await load();
  }

  Future<void> remove(StudyItem i) async {
    final rows = await Backend.db.from('study_items').delete().eq('id', i.id).select('id');
    if (rows.isEmpty) throw StateError('not allowed');
    final p = i.filePath;
    if (p != null) {
      try {
        await Backend.db.storage.from(_bucket).remove([p]);
      } catch (_) {
        // The entry is gone; a left-over file does no harm.
      }
    }
    await load();
  }

  /// Opens a PDF (a private link valid for an hour) or the web link.
  Future<void> open(BuildContext context, StudyItem i) async {
    String? url = i.linkUrl;
    if (i.filePath != null) {
      try {
        url = await Backend.db.storage.from(_bucket).createSignedUrl(i.filePath!, 60 * 60);
      } catch (e) {
        debugPrint('study file: $e');
        url = null;
      }
    }
    if (url == null) {
      showTopToast('Check the internet connection and try again.',
          title: 'Could not open', kind: ToastKind.error);
      return;
    }
    if (context.mounted) await openLink(context, url);
  }
}

void openStudyLibrary(BuildContext context) {
  Navigator.of(context).push(MaterialPageRoute<void>(
    settings: const RouteSettings(name: 'study'),
    builder: (_) => const StudyLibraryScreen(),
  ));
}

String _size(int? bytes) {
  if (bytes == null || bytes <= 0) return '';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).round()} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

// ----------------------------------------------------------------- screen

class StudyLibraryScreen extends StatefulWidget {
  const StudyLibraryScreen({super.key});

  @override
  State<StudyLibraryScreen> createState() => _StudyLibraryScreenState();
}

class _StudyLibraryScreenState extends State<StudyLibraryScreen> {
  final _lib = StudyLibrary.instance;
  StudySection? _section;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _lib.load();
  }

  bool _matches(String text) => _query.isEmpty || text.toLowerCase().contains(_query.toLowerCase());

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: Pal.ivory,
        floatingActionButton: _lib.canPost
            ? FloatingActionButton.extended(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const StudyItemForm()),
                ),
                backgroundColor: OrgColors.brandRed,
                foregroundColor: Colors.white,
                icon: const Icon(Icons.add_rounded),
                label: const Text('Add'),
              )
            : null,
        body: ListenableBuilder(
          listenable: Listenable.merge([_lib, PublicContent.instance, AppLanguage.instance]),
          builder: (context, _) {
            final items = [
              for (final i in _lib.items)
                if ((_section == null || i.section == _section) &&
                    (_matches(i.title) || _matches(i.author) || _matches(i.description)))
                  i,
            ];
            final docs = [
              if (_section == null || _section == StudySection.document)
                for (final d in PublicContent.instance.documents)
                  if (_matches(d.titleEn) || _matches(d.titleMl)) d,
            ];
            return RefreshIndicator(
              color: OrgColors.brandRed,
              onRefresh: _lib.load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.only(bottom: 100 + bottom),
                children: [
                  LightHeader(
                    title: tr('Party study'),
                    subtitle: tr('Classes, documents, books'),
                    icon: Icons.menu_book_rounded,
                    color: Pal.study,
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                    child: TextField(
                      onChanged: (v) => setState(() => _query = v.trim()),
                      decoration: orgInput('Search the library', icon: Icons.search_rounded),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 40,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      children: [
                        _chip('All', null),
                        for (final s in StudySection.values) _chip(s.label, s),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (!_lib.loaded && _lib.loading)
                    const Padding(
                      padding: EdgeInsets.only(top: 40),
                      child: Center(child: CircularProgressIndicator(color: OrgColors.brandRed)),
                    )
                  else if (_lib.failed)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(28, 30, 28, 0),
                      child: Column(
                        children: [
                          const Text('Could not load.',
                              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                          const SizedBox(height: 12),
                          FilledButton(
                            onPressed: _lib.load,
                            style: FilledButton.styleFrom(backgroundColor: OrgColors.brandRed),
                            child: const Text('Try again'),
                          ),
                        ],
                      ),
                    )
                  else ...[
                    if (items.isEmpty && docs.isEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(28, 30, 28, 0),
                        child: Column(
                          children: [
                            const Icon(Icons.local_library_outlined, size: 44, color: OrgColors.muted),
                            const SizedBox(height: 12),
                            Text(
                              _query.isNotEmpty ? 'Nothing matches the search.' : 'Nothing here yet.',
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
                            ),
                            if (_lib.canPost && _query.isEmpty) ...[
                              const SizedBox(height: 4),
                              const Text('Tap Add to put class notes, documents or books here.',
                                  textAlign: TextAlign.center, style: TextStyle(color: OrgColors.muted)),
                            ],
                          ],
                        ),
                      ),
                    for (final i in items)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                        child: _ItemTile(item: i),
                      ),
                    if (docs.isNotEmpty) ...[
                      const Padding(
                        padding: EdgeInsets.fromLTRB(16, 10, 16, 8),
                        child: OrgSectionTitle('Party documents on cpimkerala.org'),
                      ),
                      for (final d in docs)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: DocumentTile(doc: d),
                        ),
                    ],
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _chip(String label, StudySection? s) {
    final selected = _section == s;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        avatar: s == null ? null : Icon(s.icon, size: 16, color: selected ? const Color(0xFFF3E6CF) : Pal.muted),
        label: Text(label),
        selected: selected,
        onSelected: (_) => setState(() => _section = s),
        selectedColor: Pal.ink,
        backgroundColor: Pal.paper,
        shape: const StadiumBorder(),
        labelStyle: TextStyle(
            color: selected ? const Color(0xFFF3E6CF) : Pal.ink, fontWeight: FontWeight.w500, fontSize: 13),
        side: BorderSide(color: selected ? Pal.ink : Pal.line, width: 0.8),
        showCheckmark: false,
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Container(
      decoration: const BoxDecoration(
        gradient: OrgColors.header,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(8, top + 4, 20, 22),
      child: Stack(
        children: [
          Positioned(
            right: -14,
            bottom: -26,
            child: Icon(Icons.local_library_rounded, size: 150, color: Colors.white.withValues(alpha: 0.08)),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IconButton(
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
              ),
              Padding(
                padding: const EdgeInsets.only(left: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Party study',
                      style: TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800, height: 1.2),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Party class notes, documents and books for members.',
                      style: TextStyle(color: Colors.white.withValues(alpha: 0.86), fontSize: 14, height: 1.4),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ItemTile extends StatelessWidget {
  const _ItemTile({required this.item});

  final StudyItem item;

  @override
  Widget build(BuildContext context) {
    final lib = StudyLibrary.instance;
    final repo = OrgRepository.instance;
    final from = repo.hasUnit(item.unitId) ? repo.unit(item.unitId).name : '';
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => lib.open(context, item),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: OrgColors.line),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 56,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  color: Pal.study.withValues(alpha: 0.10),
                  border: Border.all(color: Pal.study.withValues(alpha: 0.22)),
                ),
                child: Icon(item.section.icon, color: Pal.study, size: 21),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          tr(item.section.label).toUpperCase(),
                          style: Pal.eyebrow(color: Pal.gold, size: 9.5),
                        ),
                        if (!item.isPublished) ...[
                          const SizedBox(width: 6),
                          const TextPill(text: 'Hidden', color: OrgColors.muted),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    m.Text(item.title,
                        style: const TextStyle(
                            color: OrgColors.text, fontSize: 14.5, fontWeight: FontWeight.w700, height: 1.3)),
                    if (item.author.isNotEmpty)
                      m.Text(item.author, style: const TextStyle(color: OrgColors.text, fontSize: 12.5)),
                    if (item.description.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      m.Text(item.description,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: OrgColors.muted, fontSize: 12.5, height: 1.35)),
                    ],
                    const SizedBox(height: 4),
                    m.Text(
                      [
                        if (item.isPdf) 'PDF${_size(item.fileSize).isEmpty ? '' : ' · ${_size(item.fileSize)}'}'
                        else tr('Web link'),
                        if (from.isNotEmpty) from,
                        relativeDay(item.createdAt),
                      ].join(' · '),
                      style: const TextStyle(color: OrgColors.muted, fontSize: 11.5),
                    ),
                  ],
                ),
              ),
              if (lib.canEdit(item))
                IconButton(
                  tooltip: tr('More'),
                  onPressed: () => _actions(context, item),
                  icon: const Icon(Icons.more_vert_rounded, color: OrgColors.muted),
                )
              else
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 16, 8, 0),
                  child: Icon(item.isPdf ? Icons.picture_as_pdf_rounded : Icons.arrow_outward_rounded,
                      size: 19, color: OrgColors.muted),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> _actions(BuildContext context, StudyItem item) async {
  final choice = await showOrgSheet<String>(
    context,
    OrgSheet(
      title: tr(item.section.label),
      subtitle: item.title,
      children: [
        ListTile(
          leading: const Icon(Icons.edit_rounded, color: OrgColors.brandRed),
          title: const Text('Edit'),
          onTap: () => Navigator.of(context).pop('edit'),
        ),
        ListTile(
          leading: Icon(item.isPublished ? Icons.visibility_off_rounded : Icons.visibility_rounded,
              color: OrgColors.brandRed),
          title: Text(item.isPublished ? 'Hide from members' : 'Show to members'),
          onTap: () => Navigator.of(context).pop('toggle'),
        ),
        ListTile(
          leading: const Icon(Icons.delete_outline_rounded, color: OrgColors.brandRed),
          title: const Text('Remove'),
          onTap: () => Navigator.of(context).pop('remove'),
        ),
      ],
    ),
  );
  if (choice == null || !context.mounted) return;
  final lib = StudyLibrary.instance;
  try {
    switch (choice) {
      case 'edit':
        await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => StudyItemForm(existing: item)));
      case 'toggle':
        await lib.setPublished(item, !item.isPublished);
        showTopToast(item.isPublished ? 'Hidden from members.' : 'Now shown to members.');
      case 'remove':
        if (await confirmRemove(context, 'Remove this from the library?')) {
          await lib.remove(item);
          showTopToast('Removed.');
        }
    }
  } catch (e) {
    debugPrint('study action: $e');
    showTopToast('Check the internet connection and try again.', title: 'Could not save', kind: ToastKind.error);
  }
}

// ------------------------------------------------------------------- form

class StudyItemForm extends StatefulWidget {
  const StudyItemForm({super.key, this.existing});

  final StudyItem? existing;

  @override
  State<StudyItemForm> createState() => _StudyItemFormState();
}

class _StudyItemFormState extends State<StudyItemForm> {
  static const int _maxBytes = 25 * 1024 * 1024;

  late final StudyItem? _old = widget.existing;
  late StudySection _section = _old?.section ?? StudySection.classNotes;
  late final _title = TextEditingController(text: _old?.title ?? '');
  late final _author = TextEditingController(text: _old?.author ?? '');
  late final _description = TextEditingController(text: _old?.description ?? '');
  late final _link = TextEditingController(text: _old?.linkUrl ?? '');
  late bool _published = _old?.isPublished ?? true;
  late bool _usePdf = _old == null || _old.isPdf;

  // A newly picked PDF, waiting to upload.
  Uint8List? _bytes;
  String? _pickedName;

  bool _saving = false;
  final Map<String, String> _errors = {};

  @override
  void dispose() {
    for (final c in [_title, _author, _description, _link]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickPdf() async {
    PlatformFile? file;
    try {
      file = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: const ['pdf']);
    } catch (e) {
      debugPrint('File picker failed: $e');
    }
    if (file == null || !mounted) return;
    final bytes = await file.readAsBytes();
    if (bytes.length > _maxBytes) {
      if (mounted) showOrgSnack(context, 'That file is larger than 25 MB.');
      return;
    }
    setState(() {
      _bytes = bytes;
      _pickedName = file!.name.toLowerCase().endsWith('.pdf') ? file.name : '${file.name}.pdf';
      _errors.remove('file');
    });
  }

  Future<void> _save() async {
    _errors.clear();
    final title = _title.text.trim();
    var link = _link.text.trim();
    if (title.isEmpty) _errors['title'] = 'Write a title.';
    final hasFile = _bytes != null || (_old?.filePath != null);
    if (_usePdf && !hasFile) _errors['file'] = 'Choose the PDF.';
    if (!_usePdf) {
      if (link.isNotEmpty && !link.startsWith('http')) link = 'https://$link';
      if (link.startsWith('http://')) link = link.replaceFirst('http://', 'https://');
      if (link.isEmpty) {
        _errors['link'] = 'Paste the link.';
      } else if (Uri.tryParse(link)?.host.contains('.') != true) {
        _errors['link'] = 'This does not look like a web address.';
      }
    }
    if (_errors.isNotEmpty) {
      setState(() {});
      return;
    }
    setState(() => _saving = true);
    final lib = StudyLibrary.instance;
    final unitId = _old?.unitId ?? lib.postingUnitId;
    try {
      var path = _usePdf ? _old?.filePath : null;
      var name = _usePdf ? _old?.fileName : null;
      var size = _usePdf ? _old?.fileSize : null;
      if (_usePdf && _bytes != null) {
        path = await lib.uploadPdf(unitId, _bytes!, _pickedName ?? 'file.pdf');
        name = _pickedName;
        size = _bytes!.length;
      }
      await lib.save(StudyItem(
        id: _old?.id ?? Backend.newId(),
        unitId: unitId,
        section: _section,
        title: title,
        author: _author.text.trim(),
        description: _description.text.trim(),
        filePath: path,
        fileName: name,
        fileSize: size,
        linkUrl: _usePdf ? null : link,
        isPublished: _published,
        createdAt: _old?.createdAt ?? DateTime.now(),
      ));
    } catch (e) {
      debugPrint('study save: $e');
      if (mounted) {
        setState(() => _saving = false);
        showOrgSnack(context, 'Could not save. Check your connection and try again.');
      }
      return;
    }
    if (!mounted) return;
    showTopToast(_old == null ? (_published ? 'Added to the library.' : 'Saved as hidden.') : 'Saved.');
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final unitId = _old?.unitId ?? StudyLibrary.instance.postingUnitId;
    final unitName = repo.hasUnit(unitId) ? repo.unit(unitId).name : '';
    final fileLabel = _pickedName ?? _old?.fileName;
    return Scaffold(
      backgroundColor: OrgColors.background,
      appBar: AppBar(
        backgroundColor: OrgColors.background,
        surfaceTintColor: Colors.transparent,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_old == null ? 'Add to the library' : 'Edit',
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
            if (unitName.isNotEmpty)
              m.Text(unitName, style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
          ],
        ),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 8, 16, 24 + MediaQuery.paddingOf(context).bottom),
        children: [
          const Text('Section', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final s in StudySection.values)
                ChoiceChip(
                  avatar: Icon(s.icon, size: 17, color: _section == s ? Colors.white : OrgColors.brandRed),
                  label: Text(s.label),
                  selected: _section == s,
                  onSelected: (_) => setState(() => _section = s),
                  selectedColor: OrgColors.brandRed,
                  backgroundColor: Colors.white,
                  labelStyle: TextStyle(
                      color: _section == s ? Colors.white : OrgColors.text, fontWeight: FontWeight.w600),
                  side: BorderSide(color: _section == s ? OrgColors.brandRed : OrgColors.line),
                  showCheckmark: false,
                ),
            ],
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _title,
            maxLines: 2,
            minLines: 1,
            textCapitalization: TextCapitalization.sentences,
            decoration: orgInput('Title', icon: Icons.title_rounded).copyWith(errorText: trn(_errors['title'])),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _author,
            textCapitalization: TextCapitalization.words,
            decoration: orgInput('Author or source (optional)', icon: Icons.person_outline_rounded),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _description,
            minLines: 2,
            maxLines: 6,
            maxLength: 2000,
            textCapitalization: TextCapitalization.sentences,
            decoration: orgInput('Short note (optional)', hint: 'What it covers, for which class')
                .copyWith(alignLabelWithHint: true),
          ),
          const SizedBox(height: 8),
          SegmentedButton<bool>(
            showSelectedIcon: false,
            style: SegmentedButton.styleFrom(
              selectedBackgroundColor: OrgColors.brandRed,
              selectedForegroundColor: Colors.white,
            ),
            segments: const [
              ButtonSegment(value: true, icon: Icon(Icons.picture_as_pdf_rounded), label: Text('PDF file')),
              ButtonSegment(value: false, icon: Icon(Icons.link_rounded), label: Text('Web link')),
            ],
            selected: {_usePdf},
            onSelectionChanged: (s) => setState(() {
              _usePdf = s.first;
              _errors.remove('file');
              _errors.remove('link');
            }),
          ),
          const SizedBox(height: 12),
          if (_usePdf) ...[
            OutlinedButton.icon(
              onPressed: _saving ? null : _pickPdf,
              style: orgOutlinedButton,
              icon: const Icon(Icons.upload_file_rounded),
              label: m.Text(fileLabel ?? tr('Choose the PDF (up to 25 MB)'),
                  maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
            if (_errors['file'] != null)
              Padding(
                padding: const EdgeInsets.only(top: 6, left: 12),
                child: Text(_errors['file']!, style: const TextStyle(color: OrgColors.brandRed, fontSize: 12)),
              ),
          ] else
            TextField(
              controller: _link,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: orgInput('Link', hint: 'https://…', icon: Icons.link_rounded)
                  .copyWith(errorText: trn(_errors['link'])),
            ),
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            activeThumbColor: OrgColors.brandRed,
            title: const Text('Show to members'),
            subtitle: const Text('Turn off to save it without publishing'),
            value: _published,
            onChanged: (v) => setState(() => _published = v),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _saving ? null : _save,
            style: orgFilledButton,
            child: _saving
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white),
                  )
                : Text(_old == null ? (_published ? 'Add to the library' : 'Save as hidden') : 'Save'),
          ),
        ],
      ),
    );
  }
}
