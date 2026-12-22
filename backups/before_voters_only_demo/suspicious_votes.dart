import 'dart:typed_data';

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FileOptions;

import '../../backend/backend.dart';
import '../../home/party_style.dart';
import '../../l10n/l10n.dart';
import '../../organisation/org_ui.dart';
import '../../organisation/widgets/top_toast.dart';
import '../geo_ui.dart';
import 'family_screens.dart' show familyErrorText;
import 'voter_data.dart';
import 'voter_widgets.dart';
import 'voter_demo.dart';
import 'voter_demo_bar.dart';

// Suspicious votes: someone reports an entry with a reason and what they saw
// (a photo for anything about the house). It is then checked on the ground,
// Form 7 is filed with the electoral officer, and the entry goes from the
// roll; or it turns out to be a genuine vote. The app deletes nothing, and
// leaning is never shown here.

enum FlagReason {
  duplicate('duplicate', 'Same person listed twice', Icons.copy_all_rounded),
  emptyHouse('empty_house', 'Old or empty house', Icons.house_siding_rounded),
  notAHome('not_a_home', 'A shop or office, not a home', Icons.storefront_rounded),
  noSuchHouse('no_such_house', 'This house number does not exist', Icons.location_off_rounded),
  notSeen('not_seen', 'Not seen here for years', Icons.person_off_rounded),
  tooMany('too_many', 'Too many voters in one house', Icons.groups_rounded),
  other('other', 'Another reason', Icons.help_outline_rounded);

  const FlagReason(this.db, this.label, this.icon);

  final String db;
  final String label;
  final IconData icon;

  /// About the place itself: a photo is needed before it counts as checked.
  bool get needsPhoto => this == emptyHouse || this == notAHome || this == noSuchHouse;

  static FlagReason parse(Object? v) => values.where((r) => r.db == v).firstOrNull ?? other;
}

enum FlagStage {
  suspected('suspected', 'To check', OrgColors.warning),
  checked('checked', 'Checked', OrgColors.info),
  filed('filed', 'Form 7 filed', Color(0xFF6A4BB5)),
  removed('removed', 'Removed from the roll', OrgColors.success),
  cleared('cleared', 'Genuine vote', OrgColors.muted);

  const FlagStage(this.db, this.label, this.color);

  final String db;
  final String label;
  final Color color;

  static FlagStage parse(Object? v) => values.where((r) => r.db == v).firstOrNull ?? suspected;
}

class FlagStep {
  FlagStep.fromJson(Map<String, dynamic> r)
      : stage = FlagStage.parse(r['stage']),
        note = r['note'] as String? ?? '',
        photo = r['photo'] as String?,
        by = r['by'] as String?,
        at = DateTime.parse(r['at'] as String).toLocal();

  final FlagStage stage;
  final String note;
  final String? photo;
  final String? by;
  final DateTime at;
}

class VoteFlag {
  VoteFlag.fromJson(Map<String, dynamic> r)
      : id = r['id'] as String,
        reason = FlagReason.parse(r['reason']),
        stage = FlagStage.parse(r['stage']),
        partId = r['part_id'] as String,
        partNumber = (r['part_number'] as num?)?.toInt() ?? 0,
        epic = r['epic'] as String? ?? '',
        serial = (r['serial'] as num?)?.toInt() ?? 0,
        name = r['name'] as String? ?? '',
        age = (r['age'] as num?)?.toInt(),
        house = r['house'] as String?,
        relationName = r['relation_name'] as String?,
        onRoll = r['on_roll'] as bool? ?? false,
        branchName = r['branch_name'] as String?,
        steps = [
          for (final s in (r['steps'] as List? ?? const [])) FlagStep.fromJson((s as Map).cast<String, dynamic>()),
        ];

  final String id;
  final FlagReason reason;
  final FlagStage stage;
  final String partId;
  final int partNumber;
  final String epic;
  final int serial;
  final String name;
  final int? age;
  final String? house;
  final String? relationName;
  final bool onRoll;
  final String? branchName;
  final List<FlagStep> steps;

  static const String bucket = 'voter-evidence';

  static Future<List<VoteFlag>> load({String? localBodyId}) async {
    final rows = await voterRpc('voter_flag_list', params: {'p_local_body_id': localBodyId}) as List;
    return [for (final r in rows) VoteFlag.fromJson((r as Map).cast<String, dynamic>())];
  }

  static Future<int> report(List<String> voterIds, FlagReason reason, String note, String? photo) async =>
      (await voterRpc('voter_flag_add', params: {
        'p_voter_ids': voterIds,
        'p_reason': reason.db,
        'p_note': note,
        'p_photo': photo,
      }) as num)
          .toInt();

  static Future<void> step(String id, FlagStage stage, String note, String? photo) =>
      voterRpc('voter_flag_step', params: {
        'p_flag_id': id,
        'p_stage': stage.db,
        'p_note': note,
        'p_photo': photo,
      });

  static Future<String> uploadPhoto(String partId, Uint8List bytes) async {
    await VoterDemo.instance.refuseChange();
    final path = '$partId/${Backend.newId()}.jpg';
    await Backend.db.storage.from(bucket).uploadBinary(
          path,
          bytes,
          fileOptions: const FileOptions(contentType: 'image/jpeg', upsert: false),
        );
    return path;
  }
}

const _form7Note = 'Form 7 is a legal paper, and a false one is an offence. File it only after someone has checked '
    'on the ground. The electoral officer decides, not the party.';

// ------------------------------------------------------------------ photo

/// Take or choose one photo of the place.
class _PhotoPicker extends StatelessWidget {
  const _PhotoPicker({required this.bytes, required this.onChanged, required this.needed});

  final Uint8List? bytes;
  final ValueChanged<Uint8List?> onChanged;
  final bool needed;

  Future<void> _pick(BuildContext context, ImageSource source) async {
    try {
      final x = await ImagePicker().pickImage(source: source, maxWidth: 1600, imageQuality: 75);
      if (x != null) onChanged(await x.readAsBytes());
    } catch (_) {
      if (context.mounted) {
        showOrgSnack(context, 'Could not open the camera or photos. Allow access in your phone settings.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final b = bytes;
    if (b != null) {
      return Stack(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Image.memory(b, height: 190, width: double.infinity, fit: BoxFit.cover),
          ),
          Positioned(
            right: 8,
            top: 8,
            child: IconButton.filled(
              tooltip: tr('Remove'),
              onPressed: () => onChanged(null),
              style: IconButton.styleFrom(backgroundColor: Colors.black54),
              icon: const Icon(Icons.close_rounded, color: Colors.white, size: 20),
            ),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _pick(context, ImageSource.camera),
                style: orgOutlinedButton,
                icon: const Icon(Icons.photo_camera_outlined, size: 19),
                label: const FittedBox(child: Text('Take a photo')),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _pick(context, ImageSource.gallery),
                style: orgOutlinedButton,
                icon: const Icon(Icons.photo_library_outlined, size: 19),
                label: const FittedBox(child: Text('Choose from gallery')),
              ),
            ),
          ],
        ),
        if (needed)
          const GeoNote('A photo of the place is needed before this can be marked as checked.',
              icon: Icons.photo_camera_outlined),
      ],
    );
  }
}

/// A saved photo, opened through a link that stops working after an hour.
class _Photo extends StatefulWidget {
  const _Photo(this.path);

  final String path;

  @override
  State<_Photo> createState() => _PhotoState();
}

class _PhotoState extends State<_Photo> {
  late final Future<String> _url =
      Backend.db.storage.from(VoteFlag.bucket).createSignedUrl(widget.path, 60 * 60);

  @override
  Widget build(BuildContext context) => FutureBuilder<String>(
        future: _url,
        builder: (context, s) {
          const none = SizedBox(
            height: 120,
            child: Center(child: Icon(Icons.broken_image_outlined, color: OrgColors.muted)),
          );
          if (s.hasError) return none;
          return ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: s.data == null
                ? Container(height: 180, color: OrgColors.line)
                : Image.network(s.data!,
                    height: 180, width: double.infinity, fit: BoxFit.cover, errorBuilder: (_, __, ___) => none),
          );
        },
      );
}

// ----------------------------------------------------------------- report

/// Report one voter, or everyone on the roll in the same house.
class ReportVoteScreen extends StatefulWidget {
  const ReportVoteScreen({super.key, required this.voter});

  final Voter voter;

  /// True when something was reported.
  static Future<bool> open(BuildContext context, Voter voter) async =>
      await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => ReportVoteScreen(voter: voter))) ?? false;

  @override
  State<ReportVoteScreen> createState() => _ReportVoteScreenState();
}

class _ReportVoteScreenState extends State<ReportVoteScreen> {
  final _note = TextEditingController();
  FlagReason? _reason;
  Uint8List? _photo;
  List<String> _house = const [];
  bool _wholeHouse = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _loadHouse();
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _loadHouse() async {
    final id = widget.voter.householdId;
    if (id == null) return;
    try {
      final all = await VoterData.list(VoterScope.booth(widget.voter.partId), VoterFilter(householdId: id));
      if (mounted) setState(() => _house = [for (final v in all) v.id]);
    } catch (_) {
      // Only this voter can be reported then.
    }
  }

  Future<void> _save() async {
    final reason = _reason;
    if (reason == null) {
      showOrgSnack(context, 'Choose a reason.', kind: ToastKind.error);
      return;
    }
    if (_note.text.trim().length < 5) {
      showOrgSnack(context, 'Write what you saw or heard.', kind: ToastKind.error);
      return;
    }
    setState(() => _saving = true);
    try {
      final photo = _photo == null ? null : await VoteFlag.uploadPhoto(widget.voter.partId, _photo!);
      await VoteFlag.report(_wholeHouse ? _house : [widget.voter.id], reason, _note.text.trim(), photo);
      if (!mounted) return;
      showOrgSnack(context, 'Reported. It is now on the list to check.', kind: ToastKind.success);
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showOrgSnack(context, familyErrorText(e), kind: ToastKind.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.voter;
    return Scaffold(
      backgroundColor: OrgColors.background,
      appBar: AppBar(
        backgroundColor: OrgColors.background,
        surfaceTintColor: Colors.transparent,
        title: Text('Report a suspicious vote', style: Pal.serif(size: 21)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          OrgCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                m.Text(v.name, style: const TextStyle(fontFamily: Pal.serifFont, fontFamilyFallback: Pal.serifFallback, letterSpacing: -0.3, fontSize: 17, fontWeight: FontWeight.w600)),
                m.Text(
                  [tr('Booth ${v.partNumber} · Serial ${v.serial}'), if (v.house != null) v.house!].join(' · '),
                  style: const TextStyle(color: OrgColors.muted, fontSize: 12.5),
                ),
              ],
            ),
          ),
          const SmallHeading('What is wrong?'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final r in FlagReason.values)
                SoftChip(
                  label: r.label,
                  icon: r.icon,
                  selected: _reason == r,
                  onTap: () => setState(() => _reason = r),
                ),
            ],
          ),
          if (_house.length > 1)
            SwitchListTile(
              value: _wholeHouse,
              onChanged: (x) => setState(() => _wholeHouse = x),
              activeTrackColor: OrgColors.brandRed,
              contentPadding: const EdgeInsets.only(top: 8),
              title: Text('Everyone on the roll in this house (${_house.length})',
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            ),
          const SmallHeading('What did you see or hear?'),
          TextField(
            controller: _note,
            minLines: 3,
            maxLines: 5,
            maxLength: 500,
            textCapitalization: TextCapitalization.sentences,
            decoration: orgInput('Write what you saw or heard.', icon: Icons.notes_rounded),
          ),
          const SmallHeading('Photo of the place'),
          _PhotoPicker(
            bytes: _photo,
            needed: _reason?.needsPhoto ?? false,
            onChanged: (b) => setState(() => _photo = b),
          ),
          const SizedBox(height: 8),
          const GeoNote(
            'Report only what you know about the vote or the house. Never report someone for the side they support.',
            icon: Icons.privacy_tip_outlined,
          ),
        ],
      ),
      bottomNavigationBar: _SaveBar(label: 'Report', saving: _saving, onPressed: _save),
    );
  }
}

class _SaveBar extends StatelessWidget {
  const _SaveBar({required this.label, required this.saving, required this.onPressed});

  final String label;
  final bool saving;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.fromLTRB(16, 10, 16, 10 + MediaQuery.paddingOf(context).bottom),
        decoration: const BoxDecoration(
          color: OrgColors.fill,
          border: Border(top: BorderSide(color: OrgColors.line)),
        ),
        child: FilledButton(
          onPressed: saving ? null : onPressed,
          style: orgFilledButton,
          child: Text(saving ? 'Saving…' : label),
        ),
      );
}

// ------------------------------------------------------------------- list

class SuspiciousVotesScreen extends StatefulWidget {
  const SuspiciousVotesScreen({super.key, this.localBodyId, this.parts, required this.name});

  final String? localBodyId;

  /// Only these booths (a district or a constituency). Null: all.
  final Set<String>? parts;
  final String name;

  @override
  State<SuspiciousVotesScreen> createState() => _SuspiciousVotesScreenState();
}

class _SuspiciousVotesScreenState extends State<SuspiciousVotesScreen> {
  List<VoteFlag>? _flags;
  bool _failed = false;
  FlagStage _stage = FlagStage.suspected;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final only = widget.parts;
      final f = [
        for (final x in await VoteFlag.load(localBodyId: widget.localBodyId))
          if (only == null || only.contains(x.partId)) x,
      ];
      if (mounted) {
        setState(() {
          _flags = f;
          _failed = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _open(VoteFlag f) async {
    final changed =
        await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => _FlagScreen(flag: f)));
    if (changed == true && mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final all = _flags;
    final shown = [for (final f in all ?? const <VoteFlag>[]) if (f.stage == _stage) f];
    return GeoPage(
      tag: const DemoTag(),
      title: 'Suspicious votes',
      children: [
        m.Text(widget.name, style: const TextStyle(color: OrgColors.muted, fontSize: 13)),
        const SizedBox(height: 6),
        const GeoNote(_form7Note, icon: Icons.gavel_rounded),
        const SizedBox(height: 8),
        if (all == null && !_failed)
          const SkeletonList(count: 4)
        else if (all == null)
          OrgCard(
            onTap: _load,
            child: const EmptyHint(icon: Icons.cloud_off_rounded, message: 'Could not load. Tap to try again.'),
          )
        else if (all.isEmpty)
          const OrgCard(
            child: EmptyHint(
              icon: Icons.verified_outlined,
              message: 'Nothing reported yet. Open a voter and tap "Report a suspicious vote".',
            ),
          )
        else ...[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final s in FlagStage.values)
                SoftChip(
                  label: '${tr(s.label)} (${all.where((f) => f.stage == s).length})',
                  color: s.color,
                  selected: _stage == s,
                  onTap: () => setState(() => _stage = s),
                ),
            ],
          ),
          const SizedBox(height: 14),
          if (shown.isEmpty) const EmptyHint(icon: Icons.inbox_outlined, message: 'Nothing here.'),
          for (final f in shown)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: OrgCard(
                onTap: () => _open(f),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 20,
                      backgroundColor: f.stage.color.withValues(alpha: 0.10),
                      child: Icon(f.reason.icon, color: f.stage.color, size: 21),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          m.Text(f.name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                          Text(f.reason.label,
                              style: TextStyle(color: f.stage.color, fontSize: 12.5, fontWeight: FontWeight.w600)),
                          m.Text(
                            [
                              tr('Booth ${f.partNumber} · Serial ${f.serial}'),
                              if (f.branchName != null) tr(f.branchName!),
                            ].join(' · '),
                            style: const TextStyle(color: OrgColors.muted, fontSize: 12.5),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
                  ],
                ),
              ),
            ),
        ],
      ],
    );
  }
}

// --------------------------------------------------------------- one report

class _FlagScreen extends StatelessWidget {
  const _FlagScreen({required this.flag});

  final VoteFlag flag;

  Future<void> _next(BuildContext context, FlagStage to) async {
    final done = await Navigator.of(context)
        .push<bool>(MaterialPageRoute(builder: (_) => _FlagStepScreen(flag: flag, to: to)));
    if (done == true && context.mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final f = flag;
    final (FlagStage?, String)? next = switch (f.stage) {
      FlagStage.suspected => (FlagStage.checked, 'I checked: the report is right'),
      FlagStage.checked => (FlagStage.filed, 'Form 7 is filed'),
      FlagStage.filed => (FlagStage.removed, 'Removed from the roll'),
      _ => null,
    };
    return GeoPage(
      tag: const DemoTag(),
      title: 'Suspicious vote',
      children: [
        OrgCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              m.Text('${f.name}${f.age == null ? '' : ' · ${f.age}'}',
                  style: const TextStyle(fontFamily: Pal.serifFont, fontFamilyFallback: Pal.serifFallback, letterSpacing: -0.3, fontSize: 18, fontWeight: FontWeight.w600)),
              if (f.relationName != null || f.house != null)
                m.Text([f.relationName, f.house].whereType<String>().join(' · '),
                    style: const TextStyle(color: OrgColors.muted, fontSize: 13)),
              m.Text([tr('Booth ${f.partNumber} · Serial ${f.serial}'), f.epic].join(' · '),
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
              if (!f.onRoll)
                const Text('Not on the roll now.', style: TextStyle(color: OrgColors.success, fontSize: 13)),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  IconPill(icon: f.reason.icon, text: f.reason.label, color: OrgColors.warning),
                  IconPill(icon: Icons.flag_rounded, text: f.stage.label, color: f.stage.color),
                ],
              ),
            ],
          ),
        ),
        const SmallHeading('What happened'),
        for (final s in f.steps)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: OrgCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(s.stage == FlagStage.suspected ? 'Reported' : s.stage.label,
                      style: TextStyle(color: s.stage.color, fontSize: 13, fontWeight: FontWeight.w600)),
                  if (s.note.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    m.Text(tr(s.note), style: const TextStyle(fontSize: 13, height: 1.4)),
                  ],
                  if (s.photo != null) ...[const SizedBox(height: 8), _Photo(s.photo!)],
                  const SizedBox(height: 4),
                  m.Text(
                    [if (s.by != null) s.by!, '${tr(voterDay(s.at))} ${voterClock(s.at)}'].join(' · '),
                    style: const TextStyle(color: OrgColors.muted, fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
        if (next != null) ...[
          const SizedBox(height: 6),
          if (f.stage == FlagStage.checked) const GeoNote(_form7Note, icon: Icons.gavel_rounded),
          const SizedBox(height: 6),
          FilledButton(
            onPressed: () => _next(context, next.$1!),
            style: orgFilledButton,
            child: Text(next.$2),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () => _next(context, FlagStage.cleared),
            style: orgOutlinedButton,
            child: const Text('It is a genuine vote'),
          ),
        ],
      ],
    );
  }
}

class _FlagStepScreen extends StatefulWidget {
  const _FlagStepScreen({required this.flag, required this.to});

  final VoteFlag flag;
  final FlagStage to;

  @override
  State<_FlagStepScreen> createState() => _FlagStepScreenState();
}

class _FlagStepScreenState extends State<_FlagStepScreen> {
  final _note = TextEditingController();
  Uint8List? _photo;
  bool _saving = false;

  bool get _needsPhoto =>
      widget.to == FlagStage.checked &&
      widget.flag.reason.needsPhoto &&
      !widget.flag.steps.any((s) => s.photo != null);

  bool get _needsNote => widget.to == FlagStage.checked || widget.to == FlagStage.cleared;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_needsNote && _note.text.trim().length < 5) {
      showOrgSnack(context, 'Write what you saw or heard.', kind: ToastKind.error);
      return;
    }
    if (_needsPhoto && _photo == null) {
      showOrgSnack(context, 'Add a photo of the place first.', kind: ToastKind.error);
      return;
    }
    setState(() => _saving = true);
    try {
      final photo = _photo == null ? null : await VoteFlag.uploadPhoto(widget.flag.partId, _photo!);
      await VoteFlag.step(widget.flag.id, widget.to, _note.text.trim(), photo);
      if (!mounted) return;
      showOrgSnack(context, 'Saved.', kind: ToastKind.success);
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showOrgSnack(context, familyErrorText(e), kind: ToastKind.error);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: OrgColors.background,
        appBar: AppBar(
          backgroundColor: OrgColors.background,
          surfaceTintColor: Colors.transparent,
          title: Text(widget.to.label, style: Pal.serif(size: 21)),
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            m.Text(widget.flag.name, style: const TextStyle(fontFamily: Pal.serifFont, fontFamilyFallback: Pal.serifFallback, letterSpacing: -0.3, fontSize: 17, fontWeight: FontWeight.w600)),
            Text(widget.flag.reason.label, style: const TextStyle(color: OrgColors.muted, fontSize: 13)),
            SmallHeading(_needsNote ? 'What did you find?' : 'Note (optional)'),
            TextField(
              controller: _note,
              minLines: 3,
              maxLines: 5,
              maxLength: 500,
              textCapitalization: TextCapitalization.sentences,
              decoration: orgInput(
                widget.to == FlagStage.filed ? 'Where and when was it given?' : 'Write what you saw or heard.',
                icon: Icons.notes_rounded,
              ),
            ),
            if (widget.to == FlagStage.checked || widget.to == FlagStage.filed) ...[
              SmallHeading(widget.to == FlagStage.filed ? 'Photo of the receipt (optional)' : 'Photo of the place'),
              _PhotoPicker(bytes: _photo, needed: _needsPhoto, onChanged: (b) => setState(() => _photo = b)),
            ],
            if (widget.to == FlagStage.filed) const GeoNote(_form7Note, icon: Icons.gavel_rounded),
          ],
        ),
        bottomNavigationBar: _SaveBar(label: 'Save', saving: _saving, onPressed: _save),
      );
}
