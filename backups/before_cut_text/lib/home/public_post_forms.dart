import 'dart:typed_data';

import 'package:flutter/material.dart' hide Text;
import 'package:image_picker/image_picker.dart';

import '../backend/backend.dart';
import '../organisation/data/org_repository.dart';
import '../organisation/org_ui.dart';
import '../organisation/utils/org_format.dart';
import '../l10n/l10n.dart';
import 'public_content.dart';
import 'party_style.dart' show Pal;

// Forms a secretary uses to post what the public sees: news, programmes
// and gallery photos. Each item belongs to the secretary's committee.

/// "Remove?" with Cancel / Remove. True when confirmed.
Future<bool> confirmRemove(BuildContext context, String question) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(question),
      content: const Text('This cannot be undone.'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          style: TextButton.styleFrom(foregroundColor: OrgColors.brandRed),
          child: const Text('Remove'),
        ),
      ],
    ),
  );
  return ok ?? false;
}

/// Edit / hide / remove for a news post the secretary owns.
Future<void> showNewsActions(BuildContext context, NewsPost post) async {
  final choice = await showOrgSheet<String>(
    context,
    OrgSheet(
      title: 'News post',
      subtitle: post.title,
      children: [
        ListTile(
          leading: const Icon(Icons.edit_rounded, color: OrgColors.brandRed),
          title: const Text('Edit'),
          onTap: () => Navigator.of(context).pop('edit'),
        ),
        ListTile(
          leading: Icon(
            post.isPublished ? Icons.visibility_off_rounded : Icons.visibility_rounded,
            color: OrgColors.brandRed,
          ),
          title: Text(post.isPublished ? 'Hide from the public' : 'Show to the public'),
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
  final content = PublicContent.instance;
  switch (choice) {
    case 'edit':
      await Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => NewsPostForm(existing: post)),
      );
    case 'toggle':
      content.setPostPublished(post, !post.isPublished);
      showOrgSnack(context, post.isPublished ? 'Hidden from the public.' : 'Now shown to the public.');
    case 'remove':
      if (await confirmRemove(context, 'Remove this news post?')) {
        content.removePost(post);
        if (context.mounted) Navigator.of(context).popUntil((r) => r.isFirst || r.settings.name == 'updates');
      }
  }
}

/// Edit / remove for a programme the secretary owns.
Future<void> showEventActions(BuildContext context, PublicEvent event) async {
  final choice = await showOrgSheet<String>(
    context,
    OrgSheet(
      title: 'Programme',
      subtitle: event.title,
      children: [
        ListTile(
          leading: const Icon(Icons.edit_rounded, color: OrgColors.brandRed),
          title: const Text('Edit'),
          onTap: () => Navigator.of(context).pop('edit'),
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
  switch (choice) {
    case 'edit':
      await Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => PublicEventForm(existing: event)),
      );
    case 'remove':
      if (await confirmRemove(context, 'Remove this programme?')) {
        PublicContent.instance.removeEvent(event);
        if (context.mounted) Navigator.of(context).popUntil((r) => r.isFirst || r.settings.name == 'updates');
      }
  }
}

// ------------------------------------------------------------------ photos

String _ext(XFile f) => f.name.toLowerCase().endsWith('.png') ? 'png' : 'jpg';

/// Gallery or camera, resized on the phone. Null if cancelled.
Future<PickedPhoto?> pickOnePhoto(BuildContext context) async {
  final source = await showOrgSheet<ImageSource>(
    context,
    OrgSheet(
      title: 'Add a photo',
      children: [
        ListTile(
          leading: const Icon(Icons.photo_library_rounded, color: OrgColors.brandRed),
          title: const Text('Photo library'),
          onTap: () => Navigator.of(context).pop(ImageSource.gallery),
        ),
        ListTile(
          leading: const Icon(Icons.photo_camera_rounded, color: OrgColors.brandRed),
          title: const Text('Camera'),
          onTap: () => Navigator.of(context).pop(ImageSource.camera),
        ),
      ],
    ),
  );
  if (source == null) return null;
  try {
    final file = await ImagePicker().pickImage(source: source, maxWidth: 1600, imageQuality: 80);
    if (file == null) return null;
    return PickedPhoto(await file.readAsBytes(), _ext(file));
  } catch (error) {
    debugPrint('Photo picker failed: $error');
    if (context.mounted) showOrgSnack(context, 'Could not open the photos. Allow access in Settings.');
    return null;
  }
}

/// Several photos from the library. Empty if cancelled.
Future<List<PickedPhoto>> pickManyPhotos(BuildContext context) async {
  try {
    final files = await ImagePicker().pickMultiImage(maxWidth: 1600, imageQuality: 80, limit: 10);
    return [for (final f in files) PickedPhoto(await f.readAsBytes(), _ext(f))];
  } catch (error) {
    debugPrint('Photo picker failed: $error');
    if (context.mounted) showOrgSnack(context, 'Could not open the photos. Allow access in Settings.');
    return const [];
  }
}

/// Photo box on a form: the chosen photo (new or saved) or "Add a photo".
class _PhotoField extends StatelessWidget {
  const _PhotoField({
    required this.picked,
    required this.savedPath,
    required this.onPick,
    required this.onClear,
  });

  final PickedPhoto? picked;
  final String? savedPath;
  final VoidCallback onPick;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final has = picked != null || (savedPath != null && savedPath!.isNotEmpty);
    return GestureDetector(
      onTap: onPick,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: AspectRatio(
          aspectRatio: 2,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (picked != null)
                Image.memory(picked!.bytes, fit: BoxFit.cover)
              else if (has)
                PublicImage(savedPath, cacheWidth: 900)
              else
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: Border.all(color: OrgColors.line),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.add_photo_alternate_rounded, color: OrgColors.brandRed, size: 34),
                      SizedBox(height: 6),
                      Text('Add a photo (optional)',
                          style: TextStyle(color: OrgColors.muted, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
              if (has)
                Positioned(
                  top: 8,
                  right: 8,
                  child: CircleAvatar(
                    radius: 17,
                    backgroundColor: Colors.black54,
                    child: IconButton(
                      padding: EdgeInsets.zero,
                      tooltip: tr('Remove photo'),
                      onPressed: onClear,
                      icon: const Icon(Icons.close_rounded, color: Colors.white, size: 18),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "English | മലയാളം" switch above the text fields of a form.
class _LangTabs extends StatelessWidget {
  const _LangTabs({required this.malayalam, required this.onChanged});

  final bool malayalam;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return SegmentedButton<bool>(
      showSelectedIcon: false,
      style: SegmentedButton.styleFrom(
        selectedBackgroundColor: OrgColors.brandRed,
        selectedForegroundColor: Colors.white,
      ),
      segments: const [
        ButtonSegment(value: false, label: Text('English')),
        ButtonSegment(value: true, label: Text('മലയാളം')),
      ],
      selected: {malayalam},
      onSelectionChanged: (s) => onChanged(s.first),
    );
  }
}

Widget _formScaffold({
  required BuildContext context,
  required String title,
  required String subtitle,
  required List<Widget> children,
  required bool saving,
  required String saveLabel,
  required VoidCallback onSave,
}) {
  return Scaffold(
    backgroundColor: OrgColors.background,
    appBar: AppBar(
      backgroundColor: OrgColors.background,
      surfaceTintColor: Colors.transparent,
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontFamily: Pal.serifFont, fontFamilyFallback: Pal.serifFallback, letterSpacing: -0.3, fontWeight: FontWeight.w600, fontSize: 19)),
          Text(subtitle, style: const TextStyle(fontFamily: Pal.sansFont, fontFamilyFallback: Pal.sansFallback, color: OrgColors.muted, fontSize: 12.5, fontWeight: FontWeight.w400)),
        ],
      ),
    ),
    body: ListView(
      padding: EdgeInsets.fromLTRB(16, 8, 16, 24 + MediaQuery.paddingOf(context).bottom),
      children: [
        ...children,
        const SizedBox(height: 20),
        FilledButton(
          onPressed: saving ? null : onSave,
          style: orgFilledButton,
          child: saving
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white),
                )
              : Text(saveLabel),
        ),
      ],
    ),
  );
}

String _unitName(String id) {
  final repo = OrgRepository.instance;
  return repo.hasUnit(id) ? repo.unit(id).name : '';
}

// -------------------------------------------------------------------- news

/// Post (or edit) a news story for the public.
class NewsPostForm extends StatefulWidget {
  const NewsPostForm({super.key, this.existing});

  final NewsPost? existing;

  @override
  State<NewsPostForm> createState() => _NewsPostFormState();
}

class _NewsPostFormState extends State<NewsPostForm> {
  static const List<String> _tags = ['Party News', 'Statement', 'Campaign', 'Announcement', 'Local News'];

  late final NewsPost? _old = widget.existing;
  late final _title = TextEditingController(text: _old?.titleEn ?? '');
  late final _titleMl = TextEditingController(text: _old?.titleMl ?? '');
  late final _body = TextEditingController(text: _old?.bodyEn ?? '');
  late final _bodyMl = TextEditingController(text: _old?.bodyMl ?? '');
  late final _link = TextEditingController(text: _old?.linkUrl ?? '');
  late NewsCategory _category = _old?.category ?? NewsCategory.kerala;
  late String _tag = _old?.tag ?? 'Party News';
  late bool _published = _old?.isPublished ?? true;
  late String? _savedPhoto = _old?.imagePath;
  PickedPhoto? _photo;
  bool _malayalam = false;
  bool _saving = false;
  final Map<String, String> _errors = {};

  @override
  void dispose() {
    for (final c in [_title, _titleMl, _body, _bodyMl, _link]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pick() async {
    final p = await pickOnePhoto(context);
    if (p != null) setState(() => _photo = p);
  }

  Future<void> _save() async {
    _errors.clear();
    final title = _title.text.trim();
    final body = _body.text.trim();
    var link = _link.text.trim();
    if (title.isEmpty) _errors['title'] = 'Write a headline in English.';
    if (link.isNotEmpty && !link.startsWith('http')) link = 'https://$link';
    if (link.startsWith('http://')) link = link.replaceFirst('http://', 'https://');
    if (link.isNotEmpty && Uri.tryParse(link)?.host.contains('.') != true) {
      _errors['link'] = 'This does not look like a web address.';
    }
    if (body.isEmpty && link.isEmpty) _errors['body'] = 'Write the story, or add a link to it.';
    if (_errors.isNotEmpty) {
      if (_errors.containsKey('title') || _errors.containsKey('body')) _malayalam = false;
      setState(() {});
      return;
    }
    setState(() => _saving = true);
    final content = PublicContent.instance;
    final post = NewsPost(
      id: _old?.id ?? Backend.newId(),
      unitId: _old?.unitId ?? content.postingUnitId,
      category: _category,
      tag: _tag,
      titleEn: title,
      titleMl: _titleMl.text.trim(),
      bodyEn: body,
      bodyMl: _bodyMl.text.trim(),
      imagePath: _savedPhoto,
      linkUrl: link.isEmpty ? null : link,
      publishedAt: _old?.publishedAt ?? DateTime.now(),
      isPublished: _published,
    );
    try {
      await content.savePost(post, photo: _photo);
    } catch (error) {
      debugPrint('Could not upload the photo: $error');
      if (mounted) {
        setState(() => _saving = false);
        showOrgSnack(context, 'Could not upload the photo. Check your connection and try again.');
      }
      return;
    }
    if (!mounted) return;
    showOrgSnack(context, _old == null ? (_published ? 'Posted.' : 'Saved as hidden.') : 'Saved.');
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final unitId = _old?.unitId ?? PublicContent.instance.postingUnitId;
    return _formScaffold(
      context: context,
      title: _old == null ? 'Post news' : 'Edit news',
      subtitle: _unitName(unitId),
      saving: _saving,
      saveLabel: _old == null ? (_published ? 'Post' : 'Save as hidden') : 'Save',
      onSave: _save,
      children: [
        _PhotoField(
          picked: _photo,
          savedPath: _savedPhoto,
          onPick: _pick,
          onClear: () => setState(() {
            _photo = null;
            _savedPhoto = null;
          }),
        ),
        const SizedBox(height: 14),
        const _Label('Section'),
        Wrap(
          spacing: 8,
          children: [
            for (final c in NewsCategory.values)
              ChoiceChip(
                label: Text(c.label),
                selected: _category == c,
                selectedColor: OrgColors.brandRed.withValues(alpha: 0.15),
                onSelected: (_) => setState(() => _category = c),
              ),
          ],
        ),
        const SizedBox(height: 10),
        const _Label('Label'),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final t in {..._tags, _tag})
              ChoiceChip(
                label: Text(t),
                selected: _tag == t,
                selectedColor: OrgColors.brandRed.withValues(alpha: 0.15),
                onSelected: (_) => setState(() => _tag = t),
              ),
          ],
        ),
        const SizedBox(height: 16),
        _LangTabs(malayalam: _malayalam, onChanged: (v) => setState(() => _malayalam = v)),
        const SizedBox(height: 12),
        if (!_malayalam) ...[
          TextField(
            controller: _title,
            maxLines: 2,
            minLines: 1,
            textCapitalization: TextCapitalization.sentences,
            decoration: orgInput('Headline', icon: Icons.title_rounded)
                .copyWith(errorText: trn(_errors['title'])),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _body,
            minLines: 6,
            maxLines: 14,
            textCapitalization: TextCapitalization.sentences,
            decoration: orgInput('Story', hint: 'Leave a blank line between paragraphs')
                .copyWith(errorText: trn(_errors['body']), alignLabelWithHint: true),
          ),
        ] else ...[
          TextField(
            controller: _titleMl,
            maxLines: 2,
            minLines: 1,
            decoration: orgInput('Headline in Malayalam (optional)', icon: Icons.title_rounded),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _bodyMl,
            minLines: 6,
            maxLines: 14,
            decoration: orgInput('Story in Malayalam (optional)',
                    hint: 'If left empty, the English story is shown')
                .copyWith(alignLabelWithHint: true),
          ),
        ],
        const SizedBox(height: 12),
        TextField(
          controller: _link,
          keyboardType: TextInputType.url,
          autocorrect: false,
          decoration: orgInput('Link (optional)', hint: 'https://…', icon: Icons.link_rounded)
              .copyWith(errorText: trn(_errors['link'])),
        ),
        const SizedBox(height: 8),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          activeThumbColor: OrgColors.brandRed,
          title: const Text('Show to the public'),
          subtitle: const Text('Turn off to save it without publishing'),
          value: _published,
          onChanged: (v) => setState(() => _published = v),
        ),
      ],
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Text(
          text,
          style: const TextStyle(color: OrgColors.muted, fontSize: 12.5, fontWeight: FontWeight.w600),
        ),
      );
}

// --------------------------------------------------------------- programmes

/// Add (or edit) a programme open to the public.
class PublicEventForm extends StatefulWidget {
  const PublicEventForm({super.key, this.existing});

  final PublicEvent? existing;

  @override
  State<PublicEventForm> createState() => _PublicEventFormState();
}

class _PublicEventFormState extends State<PublicEventForm> {
  late final PublicEvent? _old = widget.existing;
  late final _title = TextEditingController(text: _old?.titleEn ?? '');
  late final _titleMl = TextEditingController(text: _old?.titleMl ?? '');
  late final _about = TextEditingController(text: _old?.aboutEn ?? '');
  late final _aboutMl = TextEditingController(text: _old?.aboutMl ?? '');
  late final _venue = TextEditingController(text: _old?.venueEn ?? '');
  late final _venueMl = TextEditingController(text: _old?.venueMl ?? '');
  late DateTime _date = dateOnly(_old?.startsAt ?? DateTime.now().add(const Duration(days: 3)));
  late TimeOfDay _time = _old == null
      ? const TimeOfDay(hour: 17, minute: 0)
      : TimeOfDay.fromDateTime(_old.startsAt);
  late bool _published = _old?.isPublished ?? true;
  late String? _savedPhoto = _old?.imagePath;
  PickedPhoto? _photo;
  bool _malayalam = false;
  bool _saving = false;
  final Map<String, String> _errors = {};

  @override
  void dispose() {
    for (final c in [_title, _titleMl, _about, _aboutMl, _venue, _venueMl]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickDate() async {
    final today = dateOnly(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: _date.isBefore(today) ? today : _date,
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(context: context, initialTime: _time);
    if (picked != null) setState(() => _time = picked);
  }

  Future<void> _pick() async {
    final p = await pickOnePhoto(context);
    if (p != null) setState(() => _photo = p);
  }

  Future<void> _save() async {
    _errors.clear();
    final title = _title.text.trim();
    final venue = _venue.text.trim();
    if (title.isEmpty) _errors['title'] = 'Give the programme a name in English.';
    if (venue.isEmpty) _errors['venue'] = 'Where will it be held?';
    if (_errors.isNotEmpty) {
      setState(() => _malayalam = false);
      return;
    }
    setState(() => _saving = true);
    final content = PublicContent.instance;
    final event = PublicEvent(
      id: _old?.id ?? Backend.newId(),
      unitId: _old?.unitId ?? content.postingUnitId,
      titleEn: title,
      titleMl: _titleMl.text.trim(),
      aboutEn: _about.text.trim(),
      aboutMl: _aboutMl.text.trim(),
      venueEn: venue,
      venueMl: _venueMl.text.trim(),
      startsAt: DateTime(_date.year, _date.month, _date.day, _time.hour, _time.minute),
      imagePath: _savedPhoto,
      isPublished: _published,
    );
    try {
      await content.saveEvent(event, photo: _photo);
    } catch (error) {
      debugPrint('Could not upload the photo: $error');
      if (mounted) {
        setState(() => _saving = false);
        showOrgSnack(context, 'Could not upload the photo. Check your connection and try again.');
      }
      return;
    }
    if (!mounted) return;
    showOrgSnack(context, _old == null ? 'Programme added.' : 'Saved.');
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final unitId = _old?.unitId ?? PublicContent.instance.postingUnitId;
    return _formScaffold(
      context: context,
      title: _old == null ? 'Add a programme' : 'Edit programme',
      subtitle: _unitName(unitId),
      saving: _saving,
      saveLabel: _old == null ? 'Add programme' : 'Save',
      onSave: _save,
      children: [
        _PhotoField(
          picked: _photo,
          savedPath: _savedPhoto,
          onPick: _pick,
          onClear: () => setState(() {
            _photo = null;
            _savedPhoto = null;
          }),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: PickerField(
                icon: Icons.calendar_today_rounded,
                label: 'Date',
                value: formatDate(_date),
                onTap: _pickDate,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: PickerField(
                icon: Icons.schedule_rounded,
                label: 'Time',
                value: _time.format(context),
                onTap: _pickTime,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        _LangTabs(malayalam: _malayalam, onChanged: (v) => setState(() => _malayalam = v)),
        const SizedBox(height: 12),
        if (!_malayalam) ...[
          TextField(
            controller: _title,
            textCapitalization: TextCapitalization.sentences,
            decoration: orgInput('Name of the programme', icon: Icons.title_rounded)
                .copyWith(errorText: trn(_errors['title'])),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _venue,
            textCapitalization: TextCapitalization.words,
            decoration: orgInput('Venue', icon: Icons.place_outlined)
                .copyWith(errorText: trn(_errors['venue'])),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _about,
            minLines: 3,
            maxLines: 8,
            textCapitalization: TextCapitalization.sentences,
            decoration: orgInput('About', hint: 'Who it is for, what will happen')
                .copyWith(alignLabelWithHint: true),
          ),
        ] else ...[
          TextField(
            controller: _titleMl,
            decoration: orgInput('Name in Malayalam (optional)', icon: Icons.title_rounded),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _venueMl,
            decoration: orgInput('Venue in Malayalam (optional)', icon: Icons.place_outlined),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _aboutMl,
            minLines: 3,
            maxLines: 8,
            decoration: orgInput('About, in Malayalam (optional)')
                .copyWith(alignLabelWithHint: true),
          ),
        ],
        const SizedBox(height: 8),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          activeThumbColor: OrgColors.brandRed,
          title: const Text('Show to the public'),
          subtitle: const Text('Turn off to save it without publishing'),
          value: _published,
          onChanged: (v) => setState(() => _published = v),
        ),
      ],
    );
  }
}

// ------------------------------------------------------------------ gallery

/// Pick photos, add one caption, add them to the gallery.
class AddPhotosScreen extends StatefulWidget {
  const AddPhotosScreen({super.key, required this.photos});

  final List<PickedPhoto> photos;

  @override
  State<AddPhotosScreen> createState() => _AddPhotosScreenState();
}

class _AddPhotosScreenState extends State<AddPhotosScreen> {
  late final List<PickedPhoto> _photos = [...widget.photos];
  final _caption = TextEditingController();
  final _captionMl = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _caption.dispose();
    _captionMl.dispose();
    super.dispose();
  }

  Future<void> _more() async {
    final more = await pickManyPhotos(context);
    if (more.isNotEmpty) setState(() => _photos.addAll(more));
  }

  Future<void> _save() async {
    if (_photos.isEmpty) return;
    setState(() => _saving = true);
    try {
      await PublicContent.instance.addPhotos(
        _photos,
        caption: _caption.text.trim(),
        captionMl: _captionMl.text.trim(),
      );
    } catch (error) {
      debugPrint('Could not upload photos: $error');
      if (mounted) {
        setState(() => _saving = false);
        showOrgSnack(context, 'Could not upload the photos. Check your connection and try again.');
      }
      return;
    }
    if (!mounted) return;
    showOrgSnack(context, 'Added to the gallery.');
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return _formScaffold(
      context: context,
      title: 'Add photos',
      subtitle: _unitName(PublicContent.instance.postingUnitId),
      saving: _saving,
      saveLabel: _photos.length == 1 ? 'Add 1 photo' : 'Add ${_photos.length} photos',
      onSave: _save,
      children: [
        GridView.count(
          crossAxisCount: 3,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 6,
          crossAxisSpacing: 6,
          children: [
            for (var i = 0; i < _photos.length; i++)
              _Thumb(
                bytes: _photos[i].bytes,
                onRemove: () => setState(() => _photos.removeAt(i)),
              ),
            GestureDetector(
              onTap: _more,
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: OrgColors.line),
                ),
                child: const Icon(Icons.add_photo_alternate_rounded,
                    color: OrgColors.brandRed, size: 30),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _caption,
          textCapitalization: TextCapitalization.sentences,
          decoration: orgInput('Caption (optional)', icon: Icons.short_text_rounded),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _captionMl,
          decoration: orgInput('Caption in Malayalam (optional)', icon: Icons.short_text_rounded),
        ),
      ],
    );
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({required this.bytes, required this.onRemove});

  final Uint8List bytes;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.memory(bytes, fit: BoxFit.cover, cacheWidth: 300),
          Positioned(
            top: 4,
            right: 4,
            child: GestureDetector(
              onTap: onRemove,
              child: const CircleAvatar(
                radius: 12,
                backgroundColor: Colors.black54,
                child: Icon(Icons.close_rounded, color: Colors.white, size: 15),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
