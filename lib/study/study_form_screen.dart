import 'dart:convert' show latin1;
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;
import 'package:image_picker/image_picker.dart';

import '../backend/backend.dart';
import '../home/party_style.dart';
import '../l10n/l10n.dart';
import '../organisation/data/org_repository.dart';
import '../organisation/org_ui.dart' show orgInput, orgFilledButton;
import '../organisation/widgets/top_toast.dart';
import 'study_models.dart';
import 'study_store.dart';

Future<void> openStudyForm(BuildContext context, {StudyItem? existing, StudySection? section}) =>
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => StudyFormScreen(existing: existing, section: section),
    ));

enum _Format { pdf, link, video, photo, text }

/// Add to the library (concept note, flow 7): section, title, author and
/// source, language, year, topics, and the material itself. It goes to
/// another secretary or a study admin for approval.
class StudyFormScreen extends StatefulWidget {
  const StudyFormScreen({super.key, this.existing, this.section});

  final StudyItem? existing;
  final StudySection? section;

  @override
  State<StudyFormScreen> createState() => _StudyFormScreenState();
}

class _StudyFormScreenState extends State<StudyFormScreen> {
  static const int _maxPdf = 40 * 1024 * 1024;

  final _store = StudyStore.instance;
  late final StudyItem? _old = widget.existing;

  late StudySection _section = _old?.section ?? widget.section ?? StudySection.learning;
  late String? _subtype = _old?.subtype;
  late String _unitId = _old?.unitId ?? (_store.rights.postUnitIds.isEmpty ? '' : _store.rights.postUnitIds.first);
  late String _language = _old?.language ?? 'ml';
  late final List<String> _topics = [...?_old?.topics];
  late _Format _format = switch (_old?.kind) {
    StudyKind.link => _Format.link,
    StudyKind.video => _Format.video,
    StudyKind.photo => _Format.photo,
    StudyKind.text => _Format.text,
    _ => _Format.pdf,
  };

  late final _title = TextEditingController(text: _old?.title ?? '');
  late final _author = TextEditingController(text: _old?.author ?? '');
  late final _source = TextEditingController(text: _old?.source ?? '');
  late final _description = TextEditingController(text: _old?.description ?? '');
  late final _body = TextEditingController(text: _old?.body ?? '');
  late final _link = TextEditingController(text: _old?.linkUrl ?? '');
  late final _year = TextEditingController(text: _old?.year?.toString() ?? '');
  late final _minutes = TextEditingController(text: _old?.readMinutes?.toString() ?? '');
  late final _place = TextEditingController(text: _old?.place ?? '');
  late final _born = TextEditingController(text: _old?.born?.toString() ?? '');
  late final _died = TextEditingController(text: _old?.died?.toString() ?? '');
  late final _roles = TextEditingController(text: _old?.roles.join('\n') ?? '');
  late final _milestones = TextEditingController(
      text: _old?.milestones.map((m) => '${m.$1} ${m.$2}').join('\n') ?? '');
  final _topic = TextEditingController();
  late DateTime? _eventDate = _old?.eventDate;

  Uint8List? _pdf;
  String? _pdfName;
  int? _pdfPages;
  Uint8List? _photo;
  bool _saving = false;
  final Map<String, String> _errors = {};

  bool get _isEvent => _section == StudySection.history && _subtype == 'event';
  bool get _isBiography => _section == StudySection.history && _subtype == 'biography';

  @override
  void dispose() {
    for (final c in [_title, _author, _source, _description, _body, _link, _year, _minutes, _place, _born, _died, _roles, _milestones, _topic]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickPdf() async {
    PlatformFile? file;
    try {
      file = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: const ['pdf']);
    } catch (e) {
      debugPrint('pick pdf: $e');
    }
    if (file == null || !mounted) return;
    final bytes = await file.readAsBytes();
    if (bytes.length > _maxPdf) {
      showTopToast('That file is larger than 40 MB.', kind: ToastKind.error);
      return;
    }
    // A rough page count from the PDF itself; the server corrects it later.
    final pages = RegExp(r'/Type\s*/Page[^s]').allMatches(latin1.decode(bytes, allowInvalid: true)).length;
    setState(() {
      _pdf = bytes;
      _pdfName = file!.name.toLowerCase().endsWith('.pdf') ? file.name : '${file.name}.pdf';
      _pdfPages = pages > 0 ? pages : null;
      _errors.remove('file');
    });
  }

  Future<void> _pickPhoto() async {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 2000, imageQuality: 85);
    if (x == null || !mounted) return;
    final bytes = await x.readAsBytes();
    setState(() {
      _photo = bytes;
      _errors.remove('file');
    });
  }

  void _addTopic() {
    final t = _topic.text.trim().replaceAll('#', '');
    if (t.isEmpty || _topics.contains(t)) return;
    setState(() {
      _topics.add(t);
      _topic.clear();
    });
  }

  StudyKind get _kind {
    if (_isEvent) return StudyKind.event;
    if (_isBiography) return StudyKind.biography;
    return switch (_format) {
      _Format.pdf => StudyKind.pdf,
      _Format.link => StudyKind.link,
      _Format.video => StudyKind.video,
      _Format.photo => StudyKind.photo,
      _Format.text => StudyKind.text,
    };
  }

  Future<void> _save() async {
    _errors.clear();
    final title = _title.text.trim();
    if (title.isEmpty) _errors['title'] = _isBiography ? 'Write the name.' : 'Write a title.';
    if (_unitId.isEmpty) _errors['title'] = 'You cannot add to the library.';
    if (_section == StudySection.history && _source.text.trim().isEmpty) {
      _errors['source'] = 'History needs a source (book, archive, newspaper, person).';
    }
    final year = int.tryParse(_year.text.trim());
    if (_year.text.trim().isNotEmpty && (year == null || year < 1800 || year > 2100)) _errors['year'] = 'Write a year like 1957.';
    if (_isEvent && year == null) _errors['year'] = 'An event needs its year.';
    var link = _link.text.trim();
    final needsFile = !_isEvent && !_isBiography;
    if (needsFile) {
      switch (_format) {
        case _Format.pdf:
          if (_pdf == null && _old?.filePath == null) _errors['file'] = 'Choose the PDF.';
        case _Format.photo:
          if (_photo == null && _old?.photoPath == null) _errors['file'] = 'Choose the photo.';
        case _Format.text:
          if (_body.text.trim().length < 20) _errors['body'] = 'Write the reading here.';
        case _Format.link:
        case _Format.video:
          if (link.isNotEmpty && !link.startsWith('http')) link = 'https://$link';
          if (link.startsWith('http://')) link = link.replaceFirst('http://', 'https://');
          if (Uri.tryParse(link)?.host.contains('.') != true) _errors['link'] = 'Paste the full web address.';
      }
    }
    if (_errors.isNotEmpty) {
      setState(() {});
      showTopToast('Some details need fixing.', kind: ToastKind.error);
      return;
    }

    setState(() => _saving = true);
    try {
      final folder = _store.rights.postUnitIds.contains(_unitId)
          ? _unitId
          : (_store.rights.postUnitIds.isEmpty ? _unitId : _store.rights.postUnitIds.first);
      String? filePath = _format == _Format.pdf && needsFile ? _old?.filePath : null;
      String? fileName = _format == _Format.pdf && needsFile ? _old?.fileName : null;
      int? fileSize = _format == _Format.pdf && needsFile ? _old?.fileSize : null;
      int? pages = _format == _Format.pdf && needsFile ? _old?.pageCount : null;
      if (_format == _Format.pdf && needsFile && _pdf != null) {
        filePath = await _store.upload(folder, _pdf!, _pdfName ?? 'file.pdf', 'application/pdf');
        fileName = _pdfName;
        fileSize = _pdf!.length;
        pages = _pdfPages;
      }
      String? photoPath = _old?.photoPath;
      if (_photo != null) photoPath = await _store.upload(folder, _photo!, 'photo.jpg', 'image/jpeg');

      final meta = <String, dynamic>{
        if (_isBiography) ...{
          'born': int.tryParse(_born.text.trim()),
          'died': int.tryParse(_died.text.trim()),
          'roles': [for (final r in _roles.text.split('\n')) if (r.trim().isNotEmpty) r.trim()],
          'milestones': [
            for (final line in _milestones.text.split('\n'))
              if (RegExp(r'^\s*(\d{4})\s*[-–:·]?\s*(.+)$').firstMatch(line) case final mm?)
                {'year': int.parse(mm.group(1)!), 'label': mm.group(2)!.trim()},
          ],
        },
      };

      await _store.save({
        'id': _old?.id ?? Backend.newId(),
        'unit_id': _old?.unitId ?? _unitId,
        'section': _section.db,
        'subtype': _subtype,
        'kind': _kind.db,
        'title': title,
        'author': _author.text.trim(),
        'source': _source.text.trim(),
        'description': _description.text.trim(),
        'body': _format == _Format.text || _isEvent || _isBiography ? _body.text.trim() : '',
        'language': _language,
        'year': year,
        'topics': _topics,
        'file_path': filePath,
        'file_name': fileName,
        'file_size': fileSize,
        'page_count': pages,
        'link_url': (_format == _Format.link || _format == _Format.video) && needsFile ? link : null,
        'photo_path': photoPath,
        'read_minutes': int.tryParse(_minutes.text.trim()),
        'event_date': _isEvent && _eventDate != null ? _eventDate!.toIso8601String().substring(0, 10) : null,
        'place': _place.text.trim(),
        'meta': meta,
      });
    } on StudyError catch (e) {
      if (mounted) setState(() => _saving = false);
      showTopToast(e.message, title: 'Not saved', kind: ToastKind.error);
      return;
    }
    if (!mounted) return;
    showTopToast(
      _old == null || _old.status != StudyStatus.approved
          ? 'Sent for review. You will be told when it is approved.'
          : 'Saved.',
      kind: ToastKind.success,
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final units = _store.rights.postUnitIds;
    return Scaffold(
      backgroundColor: Pal.ivory,
      appBar: AppBar(
        backgroundColor: Pal.ivory,
        surfaceTintColor: Colors.transparent,
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_old == null ? 'Add to the library' : 'Edit', style: Pal.serif(size: 19, weight: FontWeight.w700)),
            if (repo.hasUnit(_old?.unitId ?? _unitId))
              m.Text(repo.unit(_old?.unitId ?? _unitId).name, style: const TextStyle(color: Pal.muted, fontSize: 12)),
          ],
        ),
      ),
      bottomNavigationBar: Container(
        padding: EdgeInsets.fromLTRB(16, 10, 16, 10 + MediaQuery.paddingOf(context).bottom),
        decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: Pal.line))),
        child: FilledButton.icon(
          onPressed: _saving ? null : _save,
          style: FilledButton.styleFrom(
            backgroundColor: Pal.redDeep,
            padding: const EdgeInsets.symmetric(vertical: 15),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          icon: _saving
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white))
              : const Icon(Icons.send_rounded),
          label: Text(_old?.status == StudyStatus.approved ? 'Save' : 'Send for review',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 30),
        children: [
          if (_old == null && units.length > 1) ...[
            const _Label('For'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final u in units)
                  if (repo.hasUnit(u))
                    _choice(repo.unit(u).name, _unitId == u, () => setState(() => _unitId = u), raw: true),
              ],
            ),
            const SizedBox(height: 16),
          ],
          const _Label('Section'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final s in StudySection.values)
                _choice(s.short, _section == s, () => setState(() {
                      _section = s;
                      _subtype = null;
                    }), color: s.color, icon: s.icon),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (db, label) in _section.subtypes)
                _choice(label, _subtype == db, () => setState(() => _subtype = _subtype == db ? null : db),
                    color: _section.color, small: true),
            ],
          ),
          const SizedBox(height: 18),
          _Box(children: [
            TextField(
              controller: _title,
              minLines: 1,
              maxLines: 3,
              textCapitalization: TextCapitalization.sentences,
              decoration: orgInput(_isBiography ? 'Name' : 'Title', icon: Icons.title_rounded)
                  .copyWith(errorText: trn(_errors['title'])),
            ),
            if (!_isBiography && !_isEvent) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _author,
                textCapitalization: TextCapitalization.words,
                decoration: orgInput('Written by (optional)', icon: Icons.person_outline_rounded),
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              controller: _source,
              textCapitalization: TextCapitalization.sentences,
              decoration: orgInput(
                _section == StudySection.history ? 'Source (needed)' : 'Source (optional)',
                hint: 'e.g. Area study class, December 2026',
                icon: Icons.source_outlined,
              ).copyWith(errorText: trn(_errors['source'])),
            ),
            const SizedBox(height: 12),
            const _Label('Language'),
            Wrap(
              spacing: 8,
              children: [
                for (final (code, label) in const [('ml', 'Malayalam'), ('en', 'English'), ('other', 'Other')])
                  _choice(label, _language == code, () => setState(() => _language = code), small: true),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _year,
              keyboardType: TextInputType.number,
              decoration: orgInput(_isEvent ? 'Year (needed)' : 'Year', hint: 'e.g. 1957', icon: Icons.calendar_today_rounded)
                  .copyWith(errorText: trn(_errors['year'])),
            ),
          ]),
          if (_isEvent || _isBiography) ...[
            const SizedBox(height: 14),
            _Box(children: _historyFields()),
          ],
          const SizedBox(height: 14),
          _Box(children: [
            const _Label('Topics'),
            if (_topics.isNotEmpty) ...[
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final t in _topics)
                    InputChip(
                      label: m.Text(t),
                      onDeleted: () => setState(() => _topics.remove(t)),
                      backgroundColor: Pal.cream,
                      side: BorderSide.none,
                    ),
                ],
              ),
              const SizedBox(height: 8),
            ],
            TextField(
              controller: _topic,
              textCapitalization: TextCapitalization.sentences,
              onSubmitted: (_) => _addTopic(),
              decoration: orgInput('Add a topic', hint: 'e.g. Organisation, Land reform', icon: Icons.tag_rounded).copyWith(
                suffixIcon: IconButton(onPressed: _addTopic, icon: const Icon(Icons.add_circle_rounded, color: Pal.red)),
              ),
            ),
          ]),
          if (!_isEvent && !_isBiography) ...[
            const SizedBox(height: 14),
            _Box(children: _materialFields()),
          ] else ...[
            const SizedBox(height: 14),
            _Box(children: [
              const _Label('Photo (optional)'),
              _photoPicker(),
            ]),
          ],
          const SizedBox(height: 14),
          _Box(children: [
            TextField(
              controller: _description,
              minLines: 2,
              maxLines: 6,
              maxLength: 2000,
              textCapitalization: TextCapitalization.sentences,
              decoration: orgInput('Short note (optional)', hint: 'What it covers, for which class')
                  .copyWith(alignLabelWithHint: true),
            ),
            TextField(
              controller: _minutes,
              keyboardType: TextInputType.number,
              decoration: orgInput('Reading time in minutes (optional)', icon: Icons.schedule_rounded),
            ),
          ]),
          const SizedBox(height: 14),
          Row(
            children: [
              const Icon(Icons.verified_user_outlined, size: 18, color: Pal.muted),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _section == StudySection.history
                      ? 'Another secretary or a study admin checks the source and approves it before members see it.'
                      : 'Another secretary or a study admin approves it before members see it.',
                  style: const TextStyle(color: Pal.muted, fontSize: 12.5, height: 1.4),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  List<Widget> _historyFields() {
    if (_isEvent) {
      return [
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () async {
                  final y = int.tryParse(_year.text.trim()) ?? 1957;
                  final d = await showDatePicker(
                    context: context,
                    initialDate: _eventDate ?? DateTime(y),
                    firstDate: DateTime(1800),
                    lastDate: DateTime.now(),
                  );
                  if (d != null) setState(() => _eventDate = d);
                },
                style: OutlinedButton.styleFrom(foregroundColor: Pal.ink, side: const BorderSide(color: Pal.line)),
                icon: const Icon(Icons.event_rounded, size: 18),
                label: m.Text(_eventDate == null
                    ? tr('Exact date (optional)')
                    : '${_eventDate!.day}/${_eventDate!.month}/${_eventDate!.year}'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _place,
          textCapitalization: TextCapitalization.words,
          decoration: orgInput('Place', hint: 'e.g. Pinarayi, Kannur', icon: Icons.place_outlined),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _body,
          minLines: 3,
          maxLines: 10,
          textCapitalization: TextCapitalization.sentences,
          decoration: orgInput('What happened', icon: Icons.notes_rounded).copyWith(alignLabelWithHint: true),
        ),
      ];
    }
    return [
      Row(
        children: [
          Expanded(
            child: TextField(
              controller: _born,
              keyboardType: TextInputType.number,
              decoration: orgInput('Born (year)', icon: Icons.cake_outlined),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: _died,
              keyboardType: TextInputType.number,
              decoration: orgInput('Died (year)', icon: Icons.local_florist_outlined),
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _place,
        textCapitalization: TextCapitalization.words,
        decoration: orgInput('Place', hint: 'e.g. Elamkulam, Malappuram', icon: Icons.place_outlined),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _roles,
        minLines: 2,
        maxLines: 5,
        textCapitalization: TextCapitalization.sentences,
        decoration: orgInput('Positions, one per line', hint: 'First Chief Minister of Kerala (1957)')
            .copyWith(alignLabelWithHint: true),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _milestones,
        minLines: 2,
        maxLines: 8,
        decoration: orgInput('Life, one year per line', hint: '1957 Chief Minister\n1964 CPI(M) formed')
            .copyWith(alignLabelWithHint: true),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _body,
        minLines: 3,
        maxLines: 12,
        textCapitalization: TextCapitalization.sentences,
        decoration: orgInput('Life story', icon: Icons.notes_rounded).copyWith(alignLabelWithHint: true),
      ),
    ];
  }

  List<Widget> _materialFields() {
    return [
      const _Label('The material'),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          _choice('PDF', _format == _Format.pdf, () => setState(() => _format = _Format.pdf), icon: Icons.picture_as_pdf_rounded, small: true),
          _choice('Web link', _format == _Format.link, () => setState(() => _format = _Format.link), icon: Icons.link_rounded, small: true),
          _choice('Video', _format == _Format.video, () => setState(() => _format = _Format.video), icon: Icons.play_circle_fill_rounded, small: true),
          _choice('Photo', _format == _Format.photo, () => setState(() => _format = _Format.photo), icon: Icons.photo_rounded, small: true),
          _choice('Write here', _format == _Format.text, () => setState(() => _format = _Format.text), icon: Icons.notes_rounded, small: true),
        ],
      ),
      const SizedBox(height: 12),
      switch (_format) {
        _Format.pdf => _filePicker(),
        _Format.photo => _photoPicker(),
        _Format.text => TextField(
            controller: _body,
            minLines: 6,
            maxLines: 20,
            maxLength: 20000,
            textCapitalization: TextCapitalization.sentences,
            decoration: orgInput('The reading', hint: 'A short lesson members can read in 5–10 minutes')
                .copyWith(alignLabelWithHint: true, errorText: trn(_errors['body'])),
          ),
        _ => TextField(
            controller: _link,
            keyboardType: TextInputType.url,
            autocorrect: false,
            decoration: orgInput(_format == _Format.video ? 'Video link (YouTube)' : 'Link', hint: 'https://…', icon: Icons.link_rounded)
                .copyWith(errorText: trn(_errors['link'])),
          ),
      },
    ];
  }

  Widget _filePicker() {
    final name = _pdfName ?? _old?.fileName;
    final size = _pdf?.length ?? _old?.fileSize;
    final pages = _pdfPages ?? _old?.pageCount;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          onTap: _saving ? null : _pickPdf,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: name == null ? Pal.redSoft.withValues(alpha: 0.4) : Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _errors['file'] != null ? Pal.red : Pal.line, style: BorderStyle.solid),
            ),
            child: Row(
              children: [
                const Icon(Icons.picture_as_pdf_rounded, color: Pal.red, size: 30),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      name == null
                          ? const Text('Choose the PDF', style: TextStyle(fontWeight: FontWeight.w800, color: Pal.ink))
                          : m.Text(name, maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w800, color: Pal.ink)),
                      const SizedBox(height: 2),
                      m.Text(
                        name == null
                            ? tr('Up to 40 MB')
                            : [
                                if (size != null) '${(size / (1024 * 1024)).toStringAsFixed(1)} MB',
                                if (pages != null) tr('$pages pages'),
                              ].join(' · '),
                        style: const TextStyle(color: Pal.muted, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                Icon(name == null ? Icons.upload_rounded : Icons.check_circle_rounded,
                    color: name == null ? Pal.muted : const Color(0xFF1E8E4E)),
              ],
            ),
          ),
        ),
        if (_errors['file'] != null)
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 12),
            child: Text(_errors['file']!, style: const TextStyle(color: Pal.red, fontSize: 12)),
          ),
        const SizedBox(height: 8),
        const Text(
          'Text inside the PDF becomes searchable. Scanned books will be readable once OCR is switched on.',
          style: TextStyle(color: Pal.muted, fontSize: 11.5, height: 1.4),
        ),
      ],
    );
  }

  Widget _photoPicker() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_photo != null)
          ClipRRect(borderRadius: BorderRadius.circular(14), child: Image.memory(_photo!, height: 180, fit: BoxFit.cover))
        else if (_old?.photoPath != null)
          const Text('A photo is attached. Choose another to replace it.', style: TextStyle(color: Pal.muted, fontSize: 12.5)),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _saving ? null : _pickPhoto,
          style: OutlinedButton.styleFrom(foregroundColor: Pal.red, side: const BorderSide(color: Pal.line)),
          icon: const Icon(Icons.add_photo_alternate_outlined),
          label: Text(_photo == null && _old?.photoPath == null ? 'Choose a photo' : 'Change the photo'),
        ),
        if (_errors['file'] != null)
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 12),
            child: Text(_errors['file']!, style: const TextStyle(color: Pal.red, fontSize: 12)),
          ),
      ],
    );
  }

  Widget _choice(String label, bool selected, VoidCallback onTap,
      {Color color = Pal.red, IconData? icon, bool small = false, bool raw = false}) {
    return ChoiceChip(
      avatar: icon == null ? null : Icon(icon, size: 16, color: selected ? Colors.white : color),
      label: raw ? m.Text(label) : Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
      selectedColor: color,
      backgroundColor: Colors.white,
      labelStyle: TextStyle(
        color: selected ? Colors.white : Pal.ink,
        fontWeight: FontWeight.w700,
        fontSize: small ? 12.5 : 13.5,
      ),
      side: BorderSide(color: selected ? color : Pal.line),
      showCheckmark: false,
      visualDensity: small ? VisualDensity.compact : null,
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(text, style: const TextStyle(color: Pal.inkSoft, fontWeight: FontWeight.w800, fontSize: 13)),
      );
}

class _Box extends StatelessWidget {
  const _Box({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Pal.paper,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white, width: 1.2),
        boxShadow: Pal.soft,
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    );
  }
}
