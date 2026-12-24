import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;
import 'package:image_picker/image_picker.dart';

import '../home/party_style.dart';
import '../l10n/l10n.dart';
import '../organisation/org_ui.dart' show orgInput, showOrgSheet, OrgSheet;
import '../organisation/utils/org_format.dart';
import '../organisation/widgets/top_toast.dart';
import 'media_skeletons.dart';
import 'media_store.dart';

const int _maxVideoBytes = 50 * 1024 * 1024;

void openMediaCompose(BuildContext context) {
  if (!MediaStore.instance.canPost) return;
  Navigator.of(context).push(MaterialPageRoute<void>(
    settings: const RouteSettings(name: 'media-compose'),
    builder: (_) => const MediaComposeScreen(),
  ));
}

/// What the secretary attached: a photo, a video, a YouTube link, or nothing
/// (then the post is a notice).
sealed class _Attachment {
  const _Attachment();
}

class _Photo extends _Attachment {
  const _Photo(this.bytes, this.ext);
  final Uint8List bytes;
  final String ext;
}

class _Video extends _Attachment {
  const _Video(this.bytes, this.ext, this.label);
  final Uint8List bytes;
  final String ext;
  final String label;
}

class _Link extends _Attachment {
  const _Link(this.url);
  final String url;
}

/// Flow 2: photo → caption → Send. Who gets it is decided by the committee
/// tree and shown, never chosen.
class MediaComposeScreen extends StatefulWidget {
  const MediaComposeScreen({super.key});

  @override
  State<MediaComposeScreen> createState() => _MediaComposeScreenState();
}

class _MediaComposeScreenState extends State<MediaComposeScreen> {
  final _store = MediaStore.instance;
  final _caption = TextEditingController();

  late MediaPostUnit _unit = _store.postUnits.first;
  _Attachment? _attachment;
  DateTime? _later;
  bool _sending = false;
  Future<MediaAudience>? _audience;

  @override
  void initState() {
    super.initState();
    _audience = _store.audience(_unit.id);
  }

  @override
  void dispose() {
    _caption.dispose();
    super.dispose();
  }

  MediaKind get _kind => switch (_attachment) {
        _Photo() => MediaKind.poster,
        _Video() => MediaKind.video,
        _Link() => MediaKind.link,
        null => MediaKind.notice,
      };

  bool get _ready => _attachment != null || _caption.text.trim().isNotEmpty;

  void _setUnit(MediaPostUnit u) => setState(() {
        _unit = u;
        _audience = _store.audience(u.id);
      });

  Future<void> _add() async {
    final choice = await showOrgSheet<String>(
      context,
      OrgSheet(
        title: 'Add photo or video',
        children: [
          _choice(Icons.photo_library_outlined, 'Photo from the gallery', 'gallery'),
          _choice(Icons.photo_camera_outlined, 'Take a photo', 'camera'),
          _choice(Icons.video_library_outlined, 'Video (up to 50 MB)', 'video'),
          _choice(Icons.smart_display_outlined, 'YouTube link', 'link'),
        ],
      ),
    );
    if (choice == null || !mounted) return;
    switch (choice) {
      case 'gallery' || 'camera':
        await _pickPhoto(choice == 'camera' ? ImageSource.camera : ImageSource.gallery);
      case 'video':
        await _pickVideo();
      case 'link':
        await _askLink();
    }
  }

  Widget _choice(IconData icon, String label, String value) => ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 4),
        leading: Icon(icon, color: Pal.red),
        title: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
        onTap: () => Navigator.of(context).pop(value),
      );

  Future<void> _pickPhoto(ImageSource source) async {
    try {
      final file = await ImagePicker().pickImage(source: source, maxWidth: 2000, imageQuality: 88);
      if (file == null) return;
      final bytes = await file.readAsBytes();
      final ext = file.name.toLowerCase().endsWith('.png') ? 'png' : 'jpg';
      setState(() => _attachment = _Photo(bytes, ext));
    } catch (e) {
      debugPrint('photo pick: $e');
      showTopToast('Could not open the photos. Allow access in Settings.', kind: ToastKind.error);
    }
  }

  Future<void> _pickVideo() async {
    try {
      final file = await ImagePicker().pickVideo(source: ImageSource.gallery);
      if (file == null) return;
      final size = await file.length();
      if (size > _maxVideoBytes) {
        showTopToast('Videos can be up to 50 MB. Share longer videos as a YouTube link.',
            title: 'Video too big', kind: ToastKind.error);
        return;
      }
      final bytes = await file.readAsBytes();
      final ext = file.name.toLowerCase().endsWith('.mov') ? 'mov' : 'mp4';
      setState(() => _attachment = _Video(bytes, ext, '${file.name} · ${(size / (1024 * 1024)).toStringAsFixed(1)} MB'));
    } catch (e) {
      debugPrint('video pick: $e');
      showTopToast('Could not open the videos. Allow access in Settings.', kind: ToastKind.error);
    }
  }

  Future<void> _askLink() async {
    final c = TextEditingController(text: _attachment is _Link ? (_attachment as _Link).url : '');
    final url = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('YouTube link'),
        content: TextField(
          controller: c,
          autofocus: true,
          keyboardType: TextInputType.url,
          decoration: orgInput('Link', hint: 'https://youtu.be/…', icon: Icons.link_rounded),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(d, c.text.trim()),
            style: FilledButton.styleFrom(backgroundColor: Pal.red),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    c.dispose();
    if (url == null || url.isEmpty) return;
    if (!url.startsWith('https://')) {
      showTopToast('Paste the full link, starting with https://', kind: ToastKind.error);
      return;
    }
    setState(() => _attachment = _Link(url));
  }

  Future<void> _pickLater() async {
    final now = DateTime.now();
    final day = await showDatePicker(
      context: context,
      initialDate: _later ?? now,
      firstDate: now,
      lastDate: now.add(const Duration(days: 60)),
    );
    if (day == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_later ?? now.add(const Duration(hours: 1))),
    );
    if (time == null) return;
    final at = DateTime(day.year, day.month, day.day, time.hour, time.minute);
    if (at.isBefore(now.add(const Duration(minutes: 5)))) {
      showTopToast('Choose a time at least 5 minutes from now, or just tap Send.', kind: ToastKind.info);
      return;
    }
    setState(() => _later = at);
  }

  Future<void> _send() async {
    if (!_ready || _sending) return;
    setState(() => _sending = true);
    final a = _attachment;
    try {
      final id = await _store.create(
        unitId: _unit.id,
        kind: _kind,
        caption: _caption.text,
        imageBytes: a is _Photo ? a.bytes : null,
        imageExt: a is _Photo ? a.ext : null,
        videoBytes: a is _Video ? a.bytes : null,
        videoExt: a is _Video ? a.ext : null,
        videoUrl: a is _Link ? a.url : null,
        publishAt: _later,
      );
      if (!mounted) return;
      MediaAudience audience;
      try {
        audience = await _audience!;
      } catch (_) {
        audience = MediaAudience(unitName: _unit.name, level: _unit.level);
      }
      if (!mounted) return;
      final undone = await Navigator.of(context).push<bool>(MaterialPageRoute(
        builder: (_) => _PostedScreen(
          postId: id,
          goesLive: _later ?? DateTime.now().add(const Duration(minutes: 5)),
          audience: audience,
          scheduled: _later != null,
        ),
      ));
      if (!mounted) return;
      if (undone == true) {
        setState(() => _sending = false); // back to the form, content kept
      } else {
        Navigator.of(context).pop();
      }
    } on MediaError catch (e) {
      showTopToast(e.message, title: 'Not posted', kind: ToastKind.error);
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Scaffold(
      backgroundColor: Pal.page,
      appBar: AppBar(
        backgroundColor: Pal.page,
        surfaceTintColor: Colors.transparent,
        title: Text('New post', style: Pal.serif(size: 21, weight: FontWeight.w600)),
      ),
      bottomNavigationBar: SafeArea(
        minimum: EdgeInsets.fromLTRB(16, 8, 16, bottom > 0 ? 0 : 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FilledButton.icon(
              onPressed: _ready && !_sending ? _send : null,
              style: FilledButton.styleFrom(
                backgroundColor: Pal.red,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(54),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
              icon: _sending
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : Icon(_later == null ? Icons.send_rounded : Icons.schedule_send_rounded, size: 20),
              label: _later == null
                  ? Text(_sending ? 'Posting…' : 'Send')
                  : m.Text(tr('Send {0}').replaceFirst('{0}', '${relativeDay(_later!)} ${formatTime(_later!)}')),
            ),
            TextButton(
              onPressed: _sending ? null : (_later == null ? _pickLater : () => setState(() => _later = null)),
              style: TextButton.styleFrom(foregroundColor: Pal.inkSoft),
              child: Text(_later == null ? 'Send later' : 'Send now instead'),
            ),
          ],
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          if (_store.postUnits.length > 1) ...[
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final u in _store.postUnits)
                  ChoiceChip(
                    label: Text(u.name),
                    selected: u.id == _unit.id,
                    onSelected: (_) => _setUnit(u),
                    selectedColor: Pal.red,
                    backgroundColor: Pal.paper,
                    labelStyle: TextStyle(color: u.id == _unit.id ? Colors.white : Pal.ink, fontWeight: FontWeight.w600),
                    side: BorderSide(color: u.id == _unit.id ? Pal.red : Pal.line),
                    showCheckmark: false,
                  ),
              ],
            ),
            const SizedBox(height: 14),
          ],
          _AttachmentBox(attachment: _attachment, onAdd: _add, onRemove: () => setState(() => _attachment = null)),
          const SizedBox(height: 14),
          TextField(
            controller: _caption,
            minLines: 4,
            maxLines: 10,
            maxLength: 2000,
            onChanged: (_) => setState(() {}),
            decoration: orgInput(
              _attachment == null ? 'Write a notice, or add a photo' : 'Caption that goes with it on WhatsApp',
              hint: 'ഈ ശനിയും ഞായറും എല്ലാ ബ്രാഞ്ചുകളിലും ഭവന സന്ദർശനം…',
            ),
          ),
          FutureBuilder<MediaAudience>(
            future: _audience,
            builder: (context, snap) => snap.hasData || snap.hasError
                ? _AudienceLine(audience: snap.data, failed: snap.hasError)
                : MediaSkeleton(child: _AudienceLine(audience: fakeAudience)),
          ),
        ],
      ),
    );
  }
}

/// One box: tap to add a photo, video or YouTube link; shows what was added.
class _AttachmentBox extends StatelessWidget {
  const _AttachmentBox({required this.attachment, required this.onAdd, required this.onRemove});

  final _Attachment? attachment;
  final VoidCallback onAdd;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final a = attachment;
    if (a == null) {
      return InkWell(
        onTap: onAdd,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          height: 150,
          decoration: BoxDecoration(
            color: Pal.paper,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Pal.line, width: 1.4),
          ),
          child: const Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.add_photo_alternate_outlined, color: Pal.red, size: 36),
              SizedBox(height: 8),
              Text('Add photo or video', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15, color: Pal.ink)),
              SizedBox(height: 2),
              Text('Poster, video or YouTube link', style: TextStyle(color: Pal.muted, fontSize: 12.5)),
            ],
          ),
        ),
      );
    }
    final Widget body = switch (a) {
      _Photo() => ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Image.memory(a.bytes, fit: BoxFit.contain, height: 300, width: double.infinity),
        ),
      _Video() => _FileRow(icon: Icons.movie_outlined, text: a.label),
      _Link() => _FileRow(icon: Icons.smart_display_outlined, text: a.url),
    };
    return Stack(
      children: [
        GestureDetector(onTap: onAdd, child: body),
        Positioned(
          top: 8,
          right: 8,
          child: Material(
            color: const Color(0xCC000000),
            shape: const CircleBorder(),
            child: IconButton(
              tooltip: tr('Remove'),
              visualDensity: VisualDensity.compact,
              onPressed: onRemove,
              icon: const Icon(Icons.close_rounded, color: Colors.white, size: 18),
            ),
          ),
        ),
      ],
    );
  }
}

class _FileRow extends StatelessWidget {
  const _FileRow({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return PaperCard(
      padding: const EdgeInsets.fromLTRB(14, 16, 50, 16),
      child: Row(children: [
        ModuleBadge(icon: icon, color: Pal.media, size: 44),
        const SizedBox(width: 12),
        Expanded(
          child: m.Text(text, maxLines: 2, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600, color: Pal.ink)),
        ),
      ]),
    );
  }
}

/// "Goes to: Fort Kochi Local Committee and below · 42 members".
class _AudienceLine extends StatelessWidget {
  const _AudienceLine({required this.audience, this.failed = false});

  final MediaAudience? audience;
  final bool failed;

  @override
  Widget build(BuildContext context) {
    final a = audience;
    return PaperCard(
      color: Pal.cream,
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.account_tree_outlined, size: 20, color: Pal.media),
          const SizedBox(width: 10),
          Expanded(
            child: a == null
                ? Text(failed ? 'Could not load. Check the internet connection.' : 'Working it out…',
                    style: const TextStyle(color: Pal.muted))
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      m.Text(
                        tr('Goes to {0} and everything below it').replaceFirst('{0}', tr(a.unitName)),
                        style: const TextStyle(fontWeight: FontWeight.w600, color: Pal.ink, height: 1.35),
                      ),
                      const SizedBox(height: 4),
                      m.Text(
                        [
                          tr('{#0} members').replaceFirst('{#0}', formatIndian(a.members)),
                          tr(a.isState ? 'Notified as soon as it goes live' : 'Notified in the 8 am or 6 pm digest'),
                        ].join(' · '),
                        style: const TextStyle(color: Pal.muted, fontSize: 12.5),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

/// "Post ready": 5 minutes to undo, then it reaches members' feeds.
class _PostedScreen extends StatefulWidget {
  const _PostedScreen({required this.postId, required this.goesLive, required this.audience, required this.scheduled});

  final String postId;
  final DateTime goesLive;
  final MediaAudience audience;
  final bool scheduled;

  @override
  State<_PostedScreen> createState() => _PostedScreenState();
}

class _PostedScreenState extends State<_PostedScreen> {
  Timer? _tick;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _undo() async {
    setState(() => _busy = true);
    try {
      await MediaStore.instance.cancel(widget.postId);
      showTopToast('Nothing was sent. Fix it and send again.', title: 'Post undone', kind: ToastKind.success);
      if (mounted) Navigator.of(context).pop(true);
    } on MediaError catch (e) {
      showTopToast(e.message, title: 'Not undone', kind: ToastKind.error);
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final left = widget.goesLive.difference(DateTime.now());
    final live = left.isNegative;
    final clock = '${left.inMinutes.clamp(0, 99)}:${twoDigits(left.inSeconds.remainder(60).clamp(0, 59))}';
    final a = widget.audience;
    final double? progress = live
        ? 1
        : widget.scheduled
            ? null
            : (1 - left.inSeconds / 300).clamp(0.0, 1.0);
    return Scaffold(
      backgroundColor: Pal.page,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 30, 24, 20),
          child: Column(
            children: [
              const Spacer(),
              SizedBox(
                width: 150,
                height: 150,
                child: Stack(alignment: Alignment.center, children: [
                  SizedBox.expand(
                    child: CircularProgressIndicator(
                      value: progress,
                      strokeWidth: 6,
                      color: live ? const Color(0xFF1FAF55) : Pal.gold,
                      backgroundColor: Pal.line,
                    ),
                  ),
                  if (live)
                    const Icon(Icons.check_rounded, size: 64, color: Color(0xFF1FAF55))
                  else if (widget.scheduled)
                    const Icon(Icons.schedule_send_rounded, size: 52, color: Pal.gold)
                  else
                    m.Text(clock, style: Pal.serif(size: 34, weight: FontWeight.w600)),
                ]),
              ),
              const SizedBox(height: 26),
              Text(live ? 'Posted' : 'Post ready', style: Pal.serif(size: 26, weight: FontWeight.w600)),
              const SizedBox(height: 8),
              m.Text(
                live
                    ? tr('It is now in the feed of {#0} members.').replaceFirst('{#0}', formatIndian(a.members))
                    : widget.scheduled
                        ? tr("It goes out {0}. You can cancel it from Today's posts until then.")
                            .replaceFirst('{0}', '${relativeDay(widget.goesLive)} ${formatTime(widget.goesLive)}')
                        : tr('It reaches {#0} members in 5 minutes. If something is wrong, undo now.')
                            .replaceFirst('{#0}', formatIndian(a.members)),
                textAlign: TextAlign.center,
                style: const TextStyle(color: Pal.inkSoft, fontSize: 15, height: 1.45),
              ),
              const Spacer(),
              if (!live)
                OutlinedButton.icon(
                  onPressed: _busy ? null : _undo,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Pal.red,
                    side: const BorderSide(color: Pal.red, width: 1.4),
                    minimumSize: const Size.fromHeight(52),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                  ),
                  icon: const Icon(Icons.undo_rounded),
                  label: Text(widget.scheduled ? 'Cancel' : 'Undo'),
                ),
              const SizedBox(height: 10),
              FilledButton(
                onPressed: _busy ? null : () => Navigator.of(context).pop(false),
                style: FilledButton.styleFrom(
                  backgroundColor: Pal.red,
                  minimumSize: const Size.fromHeight(52),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
                child: Text(trAs('Done', 'button')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
