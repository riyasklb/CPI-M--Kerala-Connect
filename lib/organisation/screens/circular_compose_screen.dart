import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../../backend/backend.dart';
import '../../home/public_post_forms.dart' show pickOnePhoto;
import '../data/org_models.dart';
import '../data/org_repository.dart';
import '../data/party_strength.dart';
import '../org_ui.dart';
import '../widgets/circular_audience.dart';
import '../utils/org_format.dart';
import '../widgets/circular_card.dart';
import '../widgets/circular_extras.dart';
import '../widgets/form_widgets.dart';
import '../widgets/luxe.dart';
import '../widgets/member_manage.dart' show runMemberAction;
import 'circular_detail_screen.dart';
import '../../l10n/l10n.dart';

/// Write a new State circular, carry on with [draft], or edit [editing]
/// (every earlier version is kept on the server).
Future<void> openCircularCompose(BuildContext context, {Circular? editing, CircularDraft? draft}) {
  return Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => CircularComposeScreen(editing: editing, draft: draft)),
  );
}

class CircularComposeScreen extends StatefulWidget {
  const CircularComposeScreen({super.key, this.editing, this.draft});

  final Circular? editing;

  /// A saved draft to carry on with (new circulars only).
  final CircularDraft? draft;

  @override
  State<CircularComposeScreen> createState() => _CircularComposeScreenState();
}

const List<OrgLevel> _receivingLevels = [OrgLevel.district, OrgLevel.area, OrgLevel.local, OrgLevel.branch];

const int _maxFiles = 5;
const int _maxFileBytes = 10 * 1024 * 1024;

class _CircularComposeScreenState extends State<CircularComposeScreen> {
  late final _title = TextEditingController(text: widget.editing?.title ?? widget.draft?.title ?? '');
  late final _body = TextEditingController(text: widget.editing?.body ?? widget.draft?.body ?? '');
  final _change = TextEditingController();
  late CircularCategory _category =
      widget.editing?.category ?? widget.draft?.category ?? CircularCategory.directive;
  late bool _urgent = widget.editing?.isUrgent ?? widget.draft?.urgent ?? false;
  late DateTime _due = widget.editing?.dueBy ?? _draftDue();
  late final Set<OrgLevel> _levels = {
    ...(widget.draft != null ? widget.draft!.levels : _receivingLevels),
  };
  late final List<CircularAttachment> _files = [
    ...(widget.editing?.attachments ?? widget.draft?.attachments ?? const <CircularAttachment>[]),
  ];
  final List<String> _uploading = [];

  /// A chosen group other than the usual "all committee secretaries"
  /// (null: secretaries of the levels ticked below).
  CircularAudience? _audience;
  List<CircularAudience> _savedGroups = const [];

  Future<void> _loadGroups() async {
    final list = await AudienceApi.presets();
    if (mounted) setState(() => _savedGroups = list);
  }

  Future<void> _custom() async {
    final a = await showCustomAudienceSheet(context, start: _audience);
    if (a == null || !mounted) return;
    setState(() {
      _audience = a;
      _errors.remove('levels');
    });
    _loadGroups();
  }
  final Map<String, String> _errors = {};

  /// Empty until the draft is first saved.
  late String _draftId = widget.draft?.id ?? '';

  /// What the form held when last saved or opened; anything else is unsaved.
  late String _saved;
  bool _savingDraft = false;

  DateTime _draftDue() {
    final today = dateOnly(DateTime.now());
    final d = widget.draft?.dueBy;
    return d == null || d.isBefore(today) ? today.add(const Duration(days: 7)) : d;
  }

  String get _signature => [
        _title.text.trim(),
        _body.text.trim(),
        _change.text.trim(),
        _category.name,
        _urgent,
        _due.toIso8601String(),
        [for (final l in _receivingLevels) if (_levels.contains(l)) l.name].join(','),
        [for (final f in _files) f.path].join(','),
      ].join('|');

  bool get _dirty => _signature != _saved;

  bool get _hasContent => _title.text.trim().isNotEmpty || _body.text.trim().isNotEmpty || _files.isNotEmpty;

  bool get _editing => widget.editing != null;

  /// Committees at the chosen levels, by the party's official count.
  int get _recipients => _levels.fold<int>(0, (s, l) => s + PartyStrength.committeesAt(l));

  /// How many of those are set up in the app so far: they receive it now.
  int get _inApp {
    final repo = OrgRepository.instance;
    return _levels.fold<int>(0, (s, l) => s + repo.countAt(l));
  }

  @override
  void initState() {
    super.initState();
    _saved = _signature;
    if (widget.editing == null) _loadGroups();
    for (final c in [_title, _body, _change]) {
      c.addListener(() => setState(() {
            // A highlighted field stops being red once it is filled in.
            if (_title.text.trim().length >= 5) _errors.remove('title');
            if (_body.text.trim().length >= 20) _errors.remove('body');
            if (_change.text.trim().length >= 3) _errors.remove('change');
          }));
    }
  }

  @override
  void dispose() {
    for (final c in [_title, _body, _change]) {
      c.dispose();
    }
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _saveDraft() async {
    if (_savingDraft) return;
    setState(() => _savingDraft = true);
    try {
      _draftId = await Backend.saveCircularDraft(CircularDraft(
        id: _draftId,
        title: _title.text.trim(),
        body: _body.text.trim(),
        category: _category,
        urgent: _urgent,
        dueBy: _due,
        levels: [for (final l in _receivingLevels) if (_levels.contains(l)) l],
        attachments: _files,
      ));
      _saved = _signature;
      if (mounted) showOrgSnack(context, 'Draft saved. Find it under Drafts on the Circulars screen.');
    } on MemberActionError catch (e) {
      if (mounted) showOrgSnack(context, e.message);
    } finally {
      if (mounted) setState(() => _savingDraft = false);
    }
  }

  /// Leaving with unsaved work: offer to keep it.
  Future<void> _confirmLeave() async {
    final navigator = Navigator.of(context);
    if (_editing) {
      final leave = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: OrgColors.background,
          title: const Text('Discard your changes?'),
          content: const Text('The circular stays as it was.'),
          actions: [
            TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Keep editing')),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              style: FilledButton.styleFrom(backgroundColor: OrgColors.brandRed),
              child: const Text('Discard'),
            ),
          ],
        ),
      );
      if (leave == true) navigator.pop();
      return;
    }
    final choice = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: OrgColors.background,
        title: const Text('Save as a draft?'),
        content: const Text('You can finish and send it later from the Circulars screen.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop('discard'), child: const Text('Discard')),
          TextButton(onPressed: () => Navigator.of(context).pop('stay'), child: const Text('Keep writing')),
          FilledButton(
            onPressed: () => Navigator.of(context).pop('save'),
            style: FilledButton.styleFrom(backgroundColor: OrgColors.brandRed),
            child: const Text('Save draft'),
          ),
        ],
      ),
    );
    if (choice == 'discard') navigator.pop();
    if (choice == 'save') {
      await _saveDraft();
      if (!_dirty && mounted) navigator.pop();
    }
  }

  // ----------------------------------------------------------- attachments

  Future<void> _addPdf() async {
    if (_files.length + _uploading.length >= _maxFiles) {
      showOrgSnack(context, 'Attach at most 5 files.');
      return;
    }
    PlatformFile? file;
    try {
      file = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: const ['pdf']);
    } catch (error) {
      debugPrint('File picker failed: $error');
    }
    if (file == null || !mounted) return;
    final bytes = await file.readAsBytes();
    if (bytes.length > _maxFileBytes) {
      if (mounted) showOrgSnack(context, 'That file is larger than 10 MB.');
      return;
    }
    final name = file.name.toLowerCase().endsWith('.pdf') ? file.name : '${file.name}.pdf';
    await _upload(bytes, name, 'application/pdf');
  }

  Future<void> _addPhoto() async {
    if (_files.length + _uploading.length >= _maxFiles) {
      showOrgSnack(context, 'Attach at most 5 files.');
      return;
    }
    final photo = await pickOnePhoto(context);
    if (photo == null || !mounted) return;
    final n = _files.where((f) => f.isImage).length + 1;
    await _upload(photo.bytes, 'Photo $n.${photo.ext}', photo.ext == 'png' ? 'image/png' : 'image/jpeg');
  }

  Future<void> _upload(Uint8List bytes, String name, String mime) async {
    setState(() => _uploading.add(name));
    try {
      final file = await Backend.uploadCircularFile(bytes, name, mime);
      if (mounted) setState(() => _files.add(file));
    } on MemberActionError catch (e) {
      if (mounted) showOrgSnack(context, e.message);
    } finally {
      if (mounted) setState(() => _uploading.remove(name));
    }
  }

  /// What is still missing, in the order the form asks for it.
  List<String> get _missing => [
        if (_editing && _change.text.trim().length < 3) 'what changed',
        if (!_editing && _audience == null && _levels.isEmpty) 'who receives it',
        if (_title.text.trim().length < 5) 'a subject',
        if (_body.text.trim().length < 20) 'the text',
      ];

  /// "District, Area and Local committees and branches".
  String get _addressees {
    final a = _audience;
    if (a != null) return a.name;
    final names = [for (final l in _receivingLevels) if (_levels.contains(l) && l != OrgLevel.branch) l.short];
    final committees = switch (names.length) {
      0 => '',
      1 => '${names.first} committees',
      _ => '${names.sublist(0, names.length - 1).join(', ')} and ${names.last} committees',
    };
    return [if (committees.isNotEmpty) committees, if (_levels.contains(OrgLevel.branch)) 'branches'].join(' and ');
  }

  Future<void> _pickDate() async {
    final today = dateOnly(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: _due.isBefore(today) ? today : _due,
      firstDate: _editing && _due.isBefore(today) ? _due : today,
      lastDate: today.add(const Duration(days: 365)),
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: Theme.of(context).colorScheme.copyWith(primary: OrgColors.brandRed),
        ),
        child: child!,
      ),
    );
    if (picked != null) setState(() => _due = picked);
  }

  Future<void> _submit() async {
    final errors = <String, String>{};
    if (_title.text.trim().length < 5) errors['title'] = 'Give the circular a subject';
    if (_body.text.trim().length < 20) errors['body'] = 'Write the circular (at least a sentence or two)';
    if (!_editing && _audience == null && _levels.isEmpty) errors['levels'] = 'Choose who receives it';
    if (_editing && _change.text.trim().length < 3) errors['change'] = 'Say briefly what you changed';
    setState(() {
      _errors
        ..clear()
        ..addAll(errors);
    });
    if (errors.isNotEmpty) {
      // Back to the step where the problem is.
      if (errors.keys.any((k) => k != 'levels')) setState(() => _page = 0);
      showOrgSnack(context, 'Please complete the highlighted fields.');
      return;
    }
    if (_uploading.isNotEmpty) {
      showOrgSnack(context, 'Wait for the files to finish uploading.');
      return;
    }
    final navigator = Navigator.of(context);
    // Look it over before it goes out.
    final people = _audience == null ? null : (await AudienceApi.count(_audience!))?.people;
    if (!mounted) return;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: OrgColors.background,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
      builder: (_) => _ReviewSheet(
        editing: widget.editing,
        category: _category,
        urgent: _urgent,
        title: _title.text.trim(),
        body: _body.text.trim(),
        due: _due,
        addressees: _addressees,
        recipients: _recipients,
        inApp: _inApp,
        people: people,
        changeNote: _change.text.trim(),
        files: _files,
      ),
    );
    if (ok != true || !mounted) return;
    String? newId;
    final done = await runMemberAction(
      context,
      () async {
        if (_editing) {
          await Backend.editCircular(
            circularId: widget.editing!.id,
            title: _title.text.trim(),
            body: _body.text.trim(),
            category: _category,
            urgent: _urgent,
            dueBy: _due,
            changeNote: _change.text.trim(),
            attachments: _files,
          );
        } else if (_audience case final a?) {
          newId = await Backend.issueCircularTo(
            title: _title.text.trim(),
            body: _body.text.trim(),
            category: _category,
            urgent: _urgent,
            dueBy: _due,
            audience: a.toJson(),
            districts: a.districts,
            attachments: _files,
            draftId: _draftId,
          );
        } else {
          newId = await Backend.issueCircular(
            title: _title.text.trim(),
            body: _body.text.trim(),
            category: _category,
            urgent: _urgent,
            dueBy: _due,
            levels: [for (final l in _receivingLevels) if (_levels.contains(l)) l],
            attachments: _files,
            draftId: _draftId,
          );
        }
      },
      done: _editing ? 'Saved as version ${widget.editing!.version + 1}.' : 'Circular sent.',
    );
    if (!done || !mounted) return;
    _saved = _signature;
    if (newId != null) {
      navigator.pushReplacement(MaterialPageRoute<void>(
        builder: (_) => CircularDetailScreen(circularId: newId!),
      ));
    } else {
      navigator.pop();
    }
  }

  // ---------------------------------------------------------------- steps

  /// Which step of the form is showing: Write, Deadline, Send to.
  int _page = 0;
  final _scroll = ScrollController();

  List<String> get _pageNames => _editing ? const ['Write', 'Deadline'] : const ['Write', 'Deadline', 'Send to'];

  /// The Write step must be filled in before moving on.
  bool _checkWrite() {
    final errors = <String, String>{};
    if (_editing && _change.text.trim().length < 3) errors['change'] = 'Say briefly what you changed';
    if (_title.text.trim().length < 5) errors['title'] = 'Give the circular a subject';
    if (_body.text.trim().length < 20) errors['body'] = 'Write the circular (at least a sentence or two)';
    setState(() {
      _errors
        ..remove('change')
        ..remove('title')
        ..remove('body')
        ..addAll(errors);
    });
    if (errors.isNotEmpty) showOrgSnack(context, 'Please complete the highlighted fields.');
    return errors.isEmpty;
  }

  /// Next checks the Write step first; tapping a step in the bar moves
  /// freely (Review checks everything before sending).
  void _goTo(int page, {bool check = true}) {
    if (check && page > _page && _page == 0 && !_checkWrite()) return;
    FocusScope.of(context).unfocus();
    HapticFeedback.selectionClick();
    setState(() => _page = page);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.jumpTo(0);
    });
  }

  @override
  Widget build(BuildContext context) {
    final today = dateOnly(DateTime.now());
    final quick = [(3, '3 days'), (7, '1 week'), (14, '2 weeks'), (30, '1 month')];
    final days = _due.difference(today).inDays;
    final missing = _missing;
    final names = _pageNames;
    final last = _page == names.length - 1;

    // ----- Step 1: write it.
    Widget writePage() => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FormIntroBand(
              title: _editing ? 'Editing ${widget.editing!.refNo}' : 'From the State Committee',
              text: _editing
                  ? 'Committees see the new text as soon as you save. The earlier version stays in the history.'
                  : 'It goes one way to the committee secretaries you choose: nobody replies, and nothing '
                      'records who has opened it.',
            ),
            if (_editing)
              _Step(
                icon: Icons.history_edu_rounded,
                title: 'What changed?',
                subtitle: 'Committees see this note with the new version',
                children: [
                  TextField(
                    controller: _change,
                    autofocus: true,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: orgInput('Change note',
                            hint: 'e.g. Extended the due date by a week', icon: Icons.edit_note_rounded)
                        .copyWith(errorText: trn(_errors['change'])),
                  ),
                  const SizedBox(height: 10),
                  FormNote(
                    icon: Icons.groups_rounded,
                    text: 'Already sent to ${widget.editing!.targetIds.length} committees. '
                        'Who receives it cannot be changed.',
                  ),
                ],
              ),
            _Step(
              icon: Icons.category_rounded,
              title: 'Kind of circular',
              children: [
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  padding: EdgeInsets.zero,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  childAspectRatio: 2.15,
                  children: [
                    for (final c in CircularCategory.values)
                      SelectTile(
                        compact: true,
                        icon: circularCategoryIcon(c),
                        label: c.label,
                        subtitle: c.about,
                        selected: _category == c,
                        onTap: () => setState(() => _category = c),
                      ),
                  ],
                ),
              ],
            ),
            _Step(
              icon: Icons.edit_note_rounded,
              title: 'Write it',
              children: [
                TextField(
                  controller: _title,
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.next,
                  maxLength: 140,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  decoration: orgInput('Subject', hint: 'e.g. Membership renewal drive 2027')
                      .copyWith(errorText: trn(_errors['title'])),
                ),
                const SizedBox(height: 4),
                TextField(
                  controller: _body,
                  minLines: 8,
                  maxLines: 20,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: orgInput(
                    'Text of the circular',
                    hint: 'What each committee must do, by when, and anything they should know.',
                  ).copyWith(errorText: trn(_errors['body']), alignLabelWithHint: true),
                ),
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    '${_body.text.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length} words',
                    style: const TextStyle(color: OrgColors.muted, fontSize: 11.5),
                  ),
                ),
                const SizedBox(height: 6),
                const Divider(height: 1, color: OrgColors.line),
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Icon(Icons.attach_file_rounded, size: 18, color: OrgColors.brandRed),
                    const SizedBox(width: 6),
                    const Expanded(
                      child: Text(
                        'Attachments (optional)',
                        style: TextStyle(color: OrgColors.text, fontSize: 13.5, fontWeight: FontWeight.w700),
                      ),
                    ),
                    Text(
                      '${_files.length + _uploading.length}/$_maxFiles',
                      style: const TextStyle(color: OrgColors.muted, fontSize: 11.5),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                const Text(
                  'PDF or photo, up to 10 MB each. Secretaries open them from the circular.',
                  style: TextStyle(color: OrgColors.muted, fontSize: 12),
                ),
                const SizedBox(height: 10),
                for (final f in _files)
                  AttachmentTile(
                    attachment: f,
                    onTap: () => openCircularAttachment(context, f),
                    onRemove: () => setState(() => _files.remove(f)),
                  ),
                for (final name in _uploading)
                  AttachmentTile(
                    attachment: CircularAttachment(
                        path: '', name: name, mime: name.endsWith('.pdf') ? 'application/pdf' : 'image/jpeg'),
                    uploading: true,
                  ),
                if (_files.length + _uploading.length < _maxFiles)
                  Row(
                    children: [
                      Expanded(
                        child: _AddFileButton(icon: Icons.picture_as_pdf_rounded, label: 'Add PDF', onTap: _addPdf),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _AddFileButton(
                            icon: Icons.add_photo_alternate_rounded, label: 'Add photo', onTap: _addPhoto),
                      ),
                    ],
                  ),
              ],
            ),
          ],
        );

    // ----- Step 2: by when, and how urgent.
    Widget deadlinePage() => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Step(
              icon: Icons.event_rounded,
              title: 'Complete by',
              subtitle: 'When committees should have carried it out',
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final (n, label) in quick)
                      _DateChip(
                        label: label,
                        selected: days == n,
                        onTap: () => setState(() => _due = today.add(Duration(days: n))),
                      ),
                    _DateChip(
                      label: quick.any((q) => q.$1 == days) ? 'Pick a date' : formatDayMonth(_due),
                      icon: Icons.calendar_month_rounded,
                      selected: !quick.any((q) => q.$1 == days),
                      onTap: _pickDate,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  decoration: BoxDecoration(
                    color: OrgColors.brandRed.withValues(alpha: 0.05),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.event_available_rounded, size: 18, color: OrgColors.brandRed),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${weekdayShort(_due)}, ${formatDate(_due)} · ${relativeDay(_due)}',
                          style: const TextStyle(color: OrgColors.text, fontSize: 13.5, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            _Step(
              icon: Icons.bolt_rounded,
              title: 'Priority',
              subtitle: 'Urgent circulars are shown first, in red, and the notification says so',
              children: [
                _UrgentSwitch(value: _urgent, onChanged: (v) => setState(() => _urgent = v)),
              ],
            ),
          ],
        );

    // ----- Step 3: who receives it (new circulars only).
    Widget sendToPage() => _Step(
          icon: Icons.groups_rounded,
          title: 'Who receives it',
          subtitle: 'Choose a group. Before sending you see how many it reaches.',
          children: [
            for (final (i, a) in builtInAudiences(_levels.isEmpty ? _receivingLevels.toSet() : _levels).indexed)
              AudienceOption(
                audience: a,
                isDefault: i == 0,
                selected: i == 0 ? _audience == null : _audience?.name == a.name && _audience?.presetId == null,
                onTap: () => setState(() {
                  _audience = i == 0 ? null : a;
                  _errors.remove('levels');
                }),
              ),
            for (final a in _savedGroups)
              AudienceOption(
                audience: a,
                selected: _audience?.presetId == a.presetId,
                onTap: () => setState(() {
                  _audience = a;
                  _errors.remove('levels');
                }),
                onDelete: () async {
                  await AudienceApi.delete(a.presetId!);
                  if (_audience?.presetId == a.presetId) setState(() => _audience = null);
                  _loadGroups();
                },
              ),
            OutlinedButton.icon(
              onPressed: _custom,
              style: orgOutlinedButton,
              icon: const Icon(Icons.tune_rounded, size: 18),
              label: Text(_audience != null &&
                      _audience!.presetId == null &&
                      !builtInAudiences(const {}).any((b) => b.name == _audience!.name)
                  ? '${tr('Custom')}: ${_audience!.name}'
                  : 'Custom group…'),
            ),
            if (_audience == null) ...[
              const SizedBox(height: 16),
              const Text('Which levels',
                  style: TextStyle(fontWeight: FontWeight.w800, color: OrgColors.text, fontSize: 13.5)),
              const SizedBox(height: 2),
              const Text('Secretaries of these committees receive it.',
                  style: TextStyle(color: OrgColors.muted, fontSize: 12)),
              const SizedBox(height: 8),
              _AllToggle(
                all: _levels.length == _receivingLevels.length,
                onTap: () => setState(() {
                  _levels.length == _receivingLevels.length ? _levels.clear() : _levels.addAll(_receivingLevels);
                  _errors.remove('levels');
                }),
              ),
              const SizedBox(height: 8),
              for (final l in _receivingLevels)
                _LevelRow(
                  level: l,
                  count: PartyStrength.committeesAt(l),
                  selected: _levels.contains(l),
                  onTap: () => setState(() {
                    _levels.contains(l) ? _levels.remove(l) : _levels.add(l);
                    _errors.remove('levels');
                  }),
                ),
              const SizedBox(height: 6),
              _ReachPanel(recipients: _recipients, inApp: _inApp, error: _errors['levels']),
            ],
          ],
        );

    final pages = <Widget Function()>[writePage, deadlinePage, if (!_editing) sendToPage];

    return PopScope(
      canPop: !_dirty || (!_editing && !_hasContent),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmLeave();
      },
      child: Scaffold(
        backgroundColor: OrgColors.background,
        appBar: AppBar(
          backgroundColor: OrgColors.background,
          surfaceTintColor: Colors.transparent,
          title: Text(
            _editing ? 'Edit circular' : (_draftId.isEmpty ? 'New circular' : 'Draft'),
            style: Lux.serif(size: 20, weight: FontWeight.w700),
          ),
          actions: [
            if (!_editing)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: _savingDraft
                    ? const Padding(
                        padding: EdgeInsets.all(14),
                        child: SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: OrgColors.brandRed),
                        ),
                      )
                    : TextButton.icon(
                        onPressed: _hasContent && _dirty ? _saveDraft : null,
                        style: TextButton.styleFrom(foregroundColor: OrgColors.brandRed),
                        icon: Icon(
                          _hasContent && !_dirty ? Icons.cloud_done_rounded : Icons.save_outlined,
                          size: 18,
                        ),
                        label: Text(
                          _hasContent && !_dirty ? 'Saved' : 'Save draft',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
              ),
          ],
        ),
        body: Column(
          children: [
            _ProgressSteps(
              names: names,
              current: _page,
              warn: {
                if (_title.text.trim().length < 5 ||
                    _body.text.trim().length < 20 ||
                    (_editing && _change.text.trim().length < 3))
                  0,
              },
              onTap: (i) => _goTo(i, check: false),
            ),
            Expanded(
              child: GestureDetector(
                onTap: () => FocusScope.of(context).unfocus(),
                child: ListView(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  children: [
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 240),
                      switchInCurve: Curves.easeOutCubic,
                      transitionBuilder: (child, a) => FadeTransition(
                        opacity: a,
                        child: SlideTransition(
                          position: Tween(begin: const Offset(0.04, 0), end: Offset.zero).animate(a),
                          child: child,
                        ),
                      ),
                      child: KeyedSubtree(key: ValueKey(_page), child: pages[_page]()),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        bottomNavigationBar: Container(
          padding: EdgeInsets.fromLTRB(16, 10, 16, 10 + MediaQuery.paddingOf(context).bottom),
          decoration: BoxDecoration(
            color: Colors.white,
            boxShadow: [
              BoxShadow(color: OrgColors.deepRed.withValues(alpha: 0.07), blurRadius: 16, offset: const Offset(0, -4)),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (last && missing.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.edit_note_rounded, size: 16, color: OrgColors.muted),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          'Still needed: ${missing.join(', ')}',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: OrgColors.muted, fontSize: 12.5, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ),
              Row(
                children: [
                  if (_page > 0) ...[
                    Expanded(
                      flex: 2,
                      child: OutlinedButton.icon(
                        onPressed: () => _goTo(_page - 1),
                        style: orgOutlinedButton,
                        icon: const Icon(Icons.arrow_back_rounded, size: 18),
                        label: const Text('Back'),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    flex: 3,
                    child: last
                        ? SendButton(
                            label: _editing ? 'Review changes' : 'Review and send',
                            icon: Icons.visibility_rounded,
                            ready: missing.isEmpty,
                            onPressed: _submit,
                          )
                        : FilledButton.icon(
                            onPressed: () => _goTo(_page + 1),
                            style: orgFilledButton,
                            icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                            label: Text('${tr('Next')}: ${tr(names[_page + 1])}'),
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

/// Write → Deadline → Send to, with the done steps ticked. Tap a done step
/// to go back to it.
class _ProgressSteps extends StatelessWidget {
  const _ProgressSteps({required this.names, required this.current, required this.onTap, this.warn = const {}});

  final List<String> names;
  final int current;

  /// Steps left unfinished behind the current one.
  final Set<int> warn;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 6),
      child: Row(
        children: [
          for (var i = 0; i < names.length; i++) ...[
            if (i > 0)
              Expanded(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  height: 2.5,
                  margin: const EdgeInsets.symmetric(horizontal: 6),
                  decoration: BoxDecoration(
                    color: i <= current ? OrgColors.brandRed : OrgColors.line,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            InkWell(
              onTap: () => onTap(i),
              borderRadius: BorderRadius.circular(20),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 250),
                      width: 24,
                      height: 24,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: i < current && warn.contains(i)
                            ? OrgColors.warning
                            : i <= current
                                ? OrgColors.brandRed
                                : Colors.white,
                        border: Border.all(
                          color: i < current && warn.contains(i)
                              ? OrgColors.warning
                              : i <= current
                                  ? OrgColors.brandRed
                                  : OrgColors.line,
                          width: 1.5,
                        ),
                      ),
                      child: i < current && warn.contains(i)
                          ? const Icon(Icons.priority_high_rounded, size: 15, color: Colors.white)
                          : i < current
                          ? const Icon(Icons.check_rounded, size: 15, color: Colors.white)
                          : Text('${i + 1}',
                              style: TextStyle(
                                color: i == current ? Colors.white : OrgColors.muted,
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                              )),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      names[i],
                      style: TextStyle(
                        color: i == current ? OrgColors.text : OrgColors.muted,
                        fontSize: 12.5,
                        fontWeight: i == current ? FontWeight.w800 : FontWeight.w600,
                      ),
                    ),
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

// ------------------------------------------------------------------- pieces

class _AddFileButton extends StatelessWidget {
  const _AddFileButton({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      style: OutlinedButton.styleFrom(
        foregroundColor: OrgColors.brandRed,
        side: BorderSide(color: OrgColors.brandRed.withValues(alpha: 0.35)),
        padding: const EdgeInsets.symmetric(vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      icon: Icon(icon, size: 18),
      label: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
    );
  }
}

/// A numbered section of the form.
class _Step extends StatelessWidget {
  const _Step({this.number = 0, this.icon, required this.title, this.subtitle, required this.children});

  final int number;
  final IconData? icon;
  final String title;
  final String? subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: OrgColors.line.withValues(alpha: 0.8)),
        boxShadow: [
          BoxShadow(color: OrgColors.deepRed.withValues(alpha: 0.05), blurRadius: 16, offset: const Offset(0, 6)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(colors: [Color(0xFFC21A22), Color(0xFF7E0A0F)]),
                ),
                child: icon != null
                    ? Icon(icon, size: 16, color: Colors.white)
                    : Text(
                        '$number',
                        style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w800),
                      ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(color: OrgColors.text, fontSize: 15.5, fontWeight: FontWeight.w800)),
                    if (subtitle != null)
                      Text(subtitle!, style: const TextStyle(color: OrgColors.muted, fontSize: 12, height: 1.3)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    );
  }
}

/// "Every committee" on or off.
class _AllToggle extends StatelessWidget {
  const _AllToggle({required this.all, required this.onTap});

  final bool all;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        onPressed: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        style: TextButton.styleFrom(
          foregroundColor: OrgColors.brandRed,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          visualDensity: VisualDensity.compact,
        ),
        icon: Icon(all ? Icons.remove_done_rounded : Icons.done_all_rounded, size: 18),
        label: Text(
          all ? 'Clear all' : 'Select every level',
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
        ),
      ),
    );
  }
}

/// One level, with the party's count of committees at it.
class _LevelRow extends StatelessWidget {
  const _LevelRow({required this.level, required this.count, required this.selected, required this.onTap});

  final OrgLevel level;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: selected ? OrgColors.brandRed.withValues(alpha: 0.05) : const Color(0xFFFCF8F8),
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: selected ? OrgColors.brandRed.withValues(alpha: 0.55) : OrgColors.line,
                width: selected ? 1.4 : 1,
              ),
            ),
            child: Row(
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: selected ? OrgColors.brandRed : OrgColors.brandRed.withValues(alpha: 0.08),
                  ),
                  child: Icon(level.icon, size: 18, color: selected ? Colors.white : OrgColors.brandRed),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    level.plural,
                    style: TextStyle(
                      color: selected ? OrgColors.text : OrgColors.muted,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  compactCount(count),
                  style: TextStyle(
                    color: selected ? OrgColors.brandRed : OrgColors.muted,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(width: 10),
                Icon(
                  selected ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                  size: 22,
                  color: selected ? OrgColors.brandRed : OrgColors.line,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// How many secretaries it reaches, where the numbers come from, and (until
/// every committee is in the app) how many receive it today.
class _ReachPanel extends StatelessWidget {
  const _ReachPanel({required this.recipients, required this.inApp, this.error});

  final int recipients;
  final int inApp;
  final String? error;

  @override
  Widget build(BuildContext context) {
    if (recipients == 0) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: OrgColors.brandRed.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: OrgColors.brandRed.withValues(alpha: error == null ? 0.15 : 0.6)),
        ),
        child: Row(
          children: [
            const Icon(Icons.touch_app_rounded, color: OrgColors.brandRed, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                error ?? 'Choose at least one level.',
                style: const TextStyle(color: OrgColors.brandRed, fontSize: 13, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF6E070C), Color(0xFF7E0A0F), Color(0xFFB3121B)],
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    compactCount(recipients),
                    style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800, height: 1),
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(bottom: 2),
                      child: Text(
                        'committee secretaries',
                        style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Party count, ${PartyStrength.source} (${PartyStrength.asOf})',
                style: TextStyle(color: Colors.white.withValues(alpha: 0.72), fontSize: 11.5),
              ),
            ],
          ),
        ),
        if (inApp < recipients) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF6E5),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFF1D9A6)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.info_rounded, size: 18, color: Color(0xFFB7832F)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Only ${formatIndian(inApp)} of these committees are set up in the app yet, so only '
                    'they receive it now. The others get it once their secretary is added.',
                    style: const TextStyle(color: Color(0xFF6B4A12), fontSize: 12.5, height: 1.4),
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

/// Urgent on or off, with what it does.
class _UrgentSwitch extends StatelessWidget {
  const _UrgentSwitch({required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: value ? OrgColors.brandRed.withValues(alpha: 0.06) : const Color(0xFFFCF8F8),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => onChanged(!value),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
          child: Row(
            children: [
              Icon(Icons.bolt_rounded, color: value ? OrgColors.brandRed : OrgColors.muted),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Urgent', style: TextStyle(color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w700)),
                    Text(
                      'Shown first and in red to every secretary',
                      style: TextStyle(color: OrgColors.muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              Switch.adaptive(
                value: value,
                activeTrackColor: OrgColors.brandRed,
                onChanged: onChanged,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DateChip extends StatelessWidget {
  const _DateChip({required this.label, required this.selected, required this.onTap, this.icon});

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: selected ? OrgColors.brandRed : const Color(0xFFFCF8F8),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: selected ? OrgColors.brandRed : OrgColors.line),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 15, color: selected ? Colors.white : OrgColors.brandRed),
              const SizedBox(width: 5),
            ],
            Text(
              label,
              style: TextStyle(
                color: selected ? Colors.white : OrgColors.text,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------- review

/// The circular as secretaries will see it, with the reach, before sending.
class _ReviewSheet extends StatelessWidget {
  const _ReviewSheet({
    required this.editing,
    required this.category,
    required this.urgent,
    required this.title,
    required this.body,
    required this.due,
    required this.addressees,
    required this.recipients,
    required this.inApp,
    this.people,
    required this.changeNote,
    this.files = const [],
  });

  final List<CircularAttachment> files;
  final Circular? editing;
  final CircularCategory category;
  final bool urgent;
  final String title;
  final String body;
  final DateTime due;
  final String addressees;
  final int recipients;
  final int inApp;

  /// People in a chosen group (instead of committee secretaries).
  final int? people;
  final String changeNote;

  @override
  Widget build(BuildContext context) {
    final isEdit = editing != null;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.86;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 10),
            const SheetHandle(),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
              child: Text(
                isEdit ? 'Save these changes?' : 'Check before sending',
                style: const TextStyle(color: OrgColors.text, fontSize: 19, fontWeight: FontWeight.w800),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
              child: Text(
                isEdit
                    ? 'Committees see the new version straight away.'
                    : 'This is how secretaries will see it.',
                style: const TextStyle(color: OrgColors.muted, fontSize: 13),
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                children: [
                  // Where it goes.
                  if (!isEdit && people != null)
                    _ReviewFact(
                      icon: Icons.groups_rounded,
                      title: '${formatIndian(people!)} people',
                      text: addressees,
                    )
                  else if (!isEdit)
                    _ReviewFact(
                      icon: Icons.groups_rounded,
                      title: '${formatIndian(recipients)} committee secretaries',
                      text: inApp < recipients
                          ? 'All $addressees · ${formatIndian(inApp)} in the app receive it now'
                          : 'All $addressees',
                    )
                  else
                    _ReviewFact(
                      icon: Icons.history_edu_rounded,
                      title: 'Version ${editing!.version + 1}',
                      text: changeNote,
                    ),
                  _ReviewFact(
                    icon: Icons.event_available_rounded,
                    title: 'Complete by ${formatDate(due)}',
                    text: relativeDay(due),
                  ),
                  if (files.isNotEmpty)
                    _ReviewFact(
                      icon: Icons.attach_file_rounded,
                      title: files.length == 1 ? '1 attachment' : '${files.length} attachments',
                      text: [for (final f in files) f.name].join(', '),
                    ),
                  const SizedBox(height: 6),
                  // The circular itself.
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: OrgColors.line),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            CircularCategoryChip(category: category),
                            if (urgent) const UrgentPill(),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          title,
                          style: const TextStyle(color: OrgColors.text, fontSize: 16.5, fontWeight: FontWeight.w800, height: 1.3),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          body,
                          style: const TextStyle(color: OrgColors.text, fontSize: 13.5, height: 1.55),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(false),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: OrgColors.text,
                        side: const BorderSide(color: OrgColors.line),
                        padding: const EdgeInsets.symmetric(vertical: 15),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
                      ),
                      child: const Text('Keep editing', style: TextStyle(fontWeight: FontWeight.w700)),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: FilledButton.icon(
                      onPressed: () {
                        HapticFeedback.mediumImpact();
                        Navigator.of(context).pop(true);
                      },
                      style: FilledButton.styleFrom(
                        backgroundColor: OrgColors.brandRed,
                        padding: const EdgeInsets.symmetric(vertical: 15),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
                      ),
                      icon: Icon(isEdit ? Icons.check_rounded : Icons.send_rounded, size: 18),
                      label: Text(
                        isEdit ? 'Save version ${editing!.version + 1}' : 'Send now',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReviewFact extends StatelessWidget {
  const _ReviewFact({required this.icon, required this.title, required this.text});

  final IconData icon;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: OrgColors.brandRed.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: OrgColors.brandRed),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w700)),
                if (text.isNotEmpty)
                  Text(text, style: const TextStyle(color: OrgColors.muted, fontSize: 12.5, height: 1.35)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
