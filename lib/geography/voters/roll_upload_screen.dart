import 'dart:async';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../backend/backend.dart';
import '../../l10n/l10n.dart';
import '../../organisation/org_ui.dart';
import '../geo_repository.dart';
import '../geo_ui.dart';

/// Election Commission roll file names carry the constituency and booth:
/// 2027-EROLLGEN-S11-47-SSR-DraftRoll-Revision1-MAL-185-WI.pdf
final RegExp _rollName = RegExp(r'^\d{4}-EROLLGEN-S11-(\d+)-.*-(\d+)-W[IO]\.pdf$', caseSensitive: false);

({int ac, int part})? rollFileBooth(String fileName) {
  final m = _rollName.firstMatch(fileName.trim());
  if (m == null) return null;
  return (ac: int.parse(m.group(1)!), part: int.parse(m.group(2)!));
}

/// Adds roll PDFs to the import queue. The PDF goes to the private
/// 'electoral-rolls' bucket; the worker reads it and loads the voters.
Future<void> queueRollImport({
  required int ac,
  required int part,
  required String fileName,
  required Uint8List bytes,
}) async {
  final safe = fileName.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
  final path = '$ac/$part/${DateTime.now().millisecondsSinceEpoch}_$safe';
  await Backend.db.storage.from(GeoRepository.rollBucket).uploadBinary(
        path,
        bytes,
        fileOptions: const FileOptions(contentType: 'application/pdf'),
      );
  await Backend.db.from('roll_import_jobs').insert({
    'ac_number': ac,
    'part_number': part,
    'file_name': fileName,
    'storage_path': path,
  });
}

class RollImportJob {
  RollImportJob.fromRow(Map<String, dynamic> r)
      : id = r['id'] as String,
        ac = (r['ac_number'] as num).toInt(),
        part = (r['part_number'] as num).toInt(),
        fileName = r['file_name'] as String,
        status = r['status'] as String,
        message = r['message'] as String? ?? '',
        voters = (r['voters_loaded'] as num?)?.toInt(),
        createdAt = DateTime.tryParse(r['created_at'] as String? ?? '')?.toLocal() ?? DateTime.now();

  final String id;
  final int ac;
  final int part;
  final String fileName;
  final String status;
  final String message;
  final int? voters;
  final DateTime createdAt;

  bool get waiting => status == 'queued' || status == 'processing';

  (String, Color, IconData) get look => switch (status) {
        'queued' => ('Waiting', OrgColors.info, Icons.schedule_rounded),
        'processing' => ('Reading', OrgColors.info, Icons.autorenew_rounded),
        'done' => ('Loaded', OrgColors.success, Icons.check_circle_rounded),
        'needs_review' => ('Needs attention', OrgColors.warning, Icons.warning_amber_rounded),
        _ => ('Failed', OrgColors.brandRed, Icons.error_outline_rounded),
      };
}

/// A picked file before upload: ready, or why it cannot be used.
class _Pick {
  _Pick(this.file);

  final PlatformFile file;
  ({int ac, int part})? booth;
  String? problem;
  String state = 'ready'; // ready, uploading, queued, error
}

class RollUploadScreen extends StatefulWidget {
  const RollUploadScreen({super.key});

  @override
  State<RollUploadScreen> createState() => _RollUploadScreenState();
}

class _RollUploadScreenState extends State<RollUploadScreen> {
  final List<_Pick> _picks = [];
  List<RollImportJob>? _jobs;
  bool _uploading = false;
  Timer? _poll;

  Set<int> get _allowedAcs => {for (final a in GeoRepository.instance.constituenciesInScope) a.number};

  @override
  void initState() {
    super.initState();
    _loadJobs();
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _loadJobs() async {
    try {
      final rows = await Backend.db
          .from('roll_import_jobs')
          .select()
          .order('created_at', ascending: false)
          .limit(100);
      if (!mounted) return;
      final jobs = [for (final r in rows) RollImportJob.fromRow(r)];
      setState(() => _jobs = jobs);
      _poll?.cancel();
      // Check again while something is waiting; the worker runs on a schedule.
      if (jobs.any((j) => j.waiting)) _poll = Timer(const Duration(seconds: 30), _loadJobs);
      if (jobs.any((j) => j.status == 'done')) unawaited(GeoRepository.instance.load());
    } catch (_) {
      if (mounted) setState(() => _jobs ??= const []);
    }
  }

  Future<void> _choose() async {
    List<PlatformFile> files = const [];
    try {
      files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: const ['pdf']);
    } catch (error) {
      debugPrint('File picker failed: $error');
    }
    if (files.isEmpty || !mounted) return;
    final allowed = _allowedAcs;
    setState(() {
      for (final f in files) {
        if (_picks.any((p) => p.file.name == f.name)) continue;
        final p = _Pick(f);
        p.booth = rollFileBooth(f.name);
        if (p.booth == null) {
          p.problem = 'Not an Election Commission roll file name.';
        } else if (!allowed.contains(p.booth!.ac)) {
          p.problem = 'Constituency ${p.booth!.ac} is not in your area.';
        }
        _picks.add(p);
      }
    });
  }

  Future<void> _upload() async {
    final ready = _picks.where((p) => p.problem == null && p.state == 'ready').toList();
    if (ready.isEmpty) return;
    setState(() => _uploading = true);
    var ok = 0;
    for (final p in ready) {
      setState(() => p.state = 'uploading');
      try {
        final bytes = await p.file.readAsBytes();
        if (bytes.length > 20 * 1024 * 1024) throw const FormatException('Over 20 MB.');
        await queueRollImport(ac: p.booth!.ac, part: p.booth!.part, fileName: p.file.name, bytes: bytes);
        ok++;
        if (mounted) setState(() => p.state = 'queued');
      } catch (e) {
        if (mounted) {
          setState(() {
            p.state = 'error';
            p.problem = e is FormatException ? e.message : geoErrorText(e);
          });
        }
      }
    }
    if (!mounted) return;
    setState(() {
      _uploading = false;
      _picks.removeWhere((p) => p.state == 'queued');
    });
    showOrgSnack(context, ok == 1 ? '1 roll added to the import queue.' : '$ok rolls added to the import queue.');
    _loadJobs();
  }

  @override
  Widget build(BuildContext context) {
    final ready = _picks.where((p) => p.problem == null && p.state == 'ready').length;
    final jobs = _jobs;
    return GeoPage(
      title: 'Upload roll PDFs',
      children: [
        const OrgCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Upload many booths at once',
                  style: TextStyle(color: OrgColors.text, fontSize: 15.5, fontWeight: FontWeight.w800)),
              SizedBox(height: 6),
              GeoNote('Choose the roll PDFs exactly as downloaded from the Election Commission portal. '
                  'The booth number is read from the file name.'),
              GeoNote('Each roll is read and checked against its own totals. Booth details, sections, '
                  'voters and families are loaded automatically, usually within an hour.',
                  icon: Icons.fact_check_outlined),
              GeoNote('A roll that does not add up is not loaded and shows "Needs attention".',
                  icon: Icons.warning_amber_rounded),
            ],
          ),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: _uploading ? null : _choose,
          icon: const Icon(Icons.picture_as_pdf_rounded),
          label: const Text('Choose roll PDFs'),
          style: orgOutlinedButton,
        ),
        if (_picks.isNotEmpty) ...[
          const SizedBox(height: 12),
          for (final p in _picks)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: OrgCard(
                padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
                child: Row(
                  children: [
                    Icon(
                      p.problem != null
                          ? Icons.error_outline_rounded
                          : p.state == 'uploading'
                              ? Icons.cloud_upload_outlined
                              : Icons.check_circle_outline_rounded,
                      color: p.problem != null ? OrgColors.brandRed : OrgColors.success,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            p.booth == null ? p.file.name : 'Constituency ${p.booth!.ac} · Booth ${p.booth!.part}',
                            style: const TextStyle(color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w700),
                          ),
                          Text(
                            p.problem ?? (p.state == 'uploading' ? 'Uploading…' : p.file.name),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: p.problem != null ? OrgColors.brandRed : OrgColors.muted,
                              fontSize: 11.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (!_uploading)
                      IconButton(
                        onPressed: () => setState(() => _picks.remove(p)),
                        icon: const Icon(Icons.close_rounded, size: 20, color: OrgColors.muted),
                      ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 4),
          FilledButton(
            onPressed: _uploading || ready == 0 ? null : _upload,
            style: orgFilledButton,
            child: Text(_uploading ? 'Uploading…' : (ready == 1 ? 'Upload 1 roll' : 'Upload $ready rolls')),
          ),
        ],
        const SizedBox(height: 24),
        OrgSectionTitle(
          'Import queue',
          trailing: IconButton(
            onPressed: _loadJobs,
            tooltip: tr('Refresh'),
            icon: const Icon(Icons.refresh_rounded, color: OrgColors.muted),
          ),
        ),
        const SizedBox(height: 8),
        if (jobs == null)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator(color: OrgColors.brandRed)),
          )
        else if (jobs.isEmpty)
          const EmptyHint(icon: Icons.inbox_outlined, message: 'Nothing uploaded yet.')
        else
          for (final j in jobs)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: OrgCard(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(j.look.$3, color: j.look.$2),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Constituency ${j.ac} · Booth ${j.part}',
                              style: const TextStyle(color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w700)),
                          if (j.message.isNotEmpty)
                            Text(j.message, style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
                          Text(j.fileName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: OrgColors.muted, fontSize: 11)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    TextPill(text: j.look.$1, color: j.look.$2),
                  ],
                ),
              ),
            ),
      ],
    );
  }
}
