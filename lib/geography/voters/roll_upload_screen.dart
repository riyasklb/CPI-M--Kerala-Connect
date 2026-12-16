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
import 'voter_data.dart';
import 'voter_list_screen.dart';

/// Election Commission roll file names carry the constituency and booth:
/// 2027-EROLLGEN-S11-47-SSR-DraftRoll-Revision1-MAL-185-WI.pdf
/// Final rolls have FC after the year:
/// 2026-FC-EROLLGEN-S11-80-SIR-FinalRoll-Revision2-MAL-1-WI.pdf
final RegExp _rollName = RegExp(r'^\d{4}-(?:[A-Z]+-)?EROLLGEN-S11-(\d+)-.*-(\d+)-W[IO]\.pdf$', caseSensitive: false);

({int ac, int part})? rollFileBooth(String fileName) {
  final m = _rollName.firstMatch(fileName.trim());
  if (m == null) return null;
  return (ac: int.parse(m.group(1)!), part: int.parse(m.group(2)!));
}

/// True when an upload starts the importer by itself within a minute
/// (private.start_roll_import in the database). Otherwise the hourly run is used.
bool rollImportStartsItself = false;

Future<void> checkRollImportStart() async {
  try {
    rollImportStartsItself = await Backend.db.rpc('roll_import_starts_itself') == true;
  } catch (_) {
    // Keep the last answer; the hourly time is always safe to show.
  }
}

/// The hourly run of the importer, at :07 UTC
/// (tools/voter_import/import-rolls.yml), which is :37 in India.
/// Returns the next run in local time.
DateTime nextRollImportCheck([DateTime? now]) {
  final n = (now ?? DateTime.now()).toUtc();
  var next = DateTime.utc(n.year, n.month, n.day, n.hour, 7);
  if (!next.isAfter(n)) next = next.add(const Duration(hours: 1));
  return next.toLocal();
}

/// "11:37 AM"
String rollClock(DateTime t) {
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  return '$h:${t.minute.toString().padLeft(2, '0')} ${t.hour < 12 ? 'AM' : 'PM'}';
}

/// "11:37 AM" today, otherwise "7/12 11:37 AM".
String _when(DateTime t) {
  final now = DateTime.now();
  final today = t.year == now.year && t.month == now.month && t.day == now.day;
  return today ? rollClock(t) : '${t.day}/${t.month} ${rollClock(t)}';
}

/// A roll still waiting after this long means the hourly job did not run.
const Duration _late = Duration(hours: 2);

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
        revisionYear = (r['revision_year'] as num?)?.toInt(),
        rollType = r['roll_type'] as String?,
        publishedDate = DateTime.tryParse(r['published_date'] as String? ?? ''),
        createdAt = DateTime.tryParse(r['created_at'] as String? ?? '')?.toLocal() ?? DateTime.now(),
        finishedAt = DateTime.tryParse(r['finished_at'] as String? ?? '')?.toLocal();

  final String id;
  final int ac;
  final int part;
  final String fileName;
  final String status;
  final String message;
  final int? voters;
  final int? revisionYear;
  final String? rollType;

  /// Printed inside the roll, so known only once it is loaded.
  final DateTime? publishedDate;
  final DateTime createdAt;
  final DateTime? finishedAt;

  bool get waiting => status == 'queued' || status == 'processing';
  bool get done => status == 'done';
  bool get problem => !waiting && !done;

  /// Waiting much longer than an hour: the scheduled job is not running.
  bool get late => waiting && DateTime.now().difference(createdAt) > _late;

  (String, Color, IconData) get look => switch (status) {
        _ when late => ('Delayed', OrgColors.warning, Icons.hourglass_bottom_rounded),
        'queued' => ('Waiting', OrgColors.info, Icons.schedule_rounded),
        'processing' => ('Reading', OrgColors.info, Icons.autorenew_rounded),
        'done' => ('Loaded', OrgColors.success, Icons.check_circle_rounded),
        'needs_review' => ('Not loaded', OrgColors.warning, Icons.warning_amber_rounded),
        _ => ('Failed', OrgColors.brandRed, Icons.error_outline_rounded),
      };

  /// What is happening and whether the person needs to do anything.
  String get explanation {
    if (late) return 'This is taking longer than usual. Tell the State office.';
    return switch (status) {
      'queued' when rollImportStartsItself =>
        'Starts by itself in about a minute. The voters are usually added within 10 minutes. You can close the app.',
      'queued' => 'Waiting for the next automatic check at about ${rollClock(nextRollImportCheck())}. '
          'Nothing to do. You can close the app.',
      'processing' => 'Being read now. This takes a few minutes.',
      'done' => '',
      _ => 'Nothing was loaded from this file. You don\'t need to upload it again: press "Try again". '
          'If it still does not load, send this message to the State office.',
    };
  }
}

/// "23-03-2026"
String _day(DateTime d) => '${d.day.toString().padLeft(2, '0')}-${d.month.toString().padLeft(2, '0')}-${d.year}';

/// The latest import of one booth, or null.
Future<RollImportJob?> latestRollImport(int ac, int part) async {
  final rows = await Backend.db
      .from('roll_import_jobs')
      .select()
      .eq('ac_number', ac)
      .eq('part_number', part)
      .order('created_at', ascending: false)
      .limit(1);
  return rows.isEmpty ? null : RollImportJob.fromRow(rows.first);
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
  bool _retrying = false;
  Timer? _poll;

  Set<int> get _allowedAcs => {
        for (final a in GeoRepository.instance.constituenciesInScope) a.number,
        ...GeoRepository.instance.voterAccess.uploadAcs,
      };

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
      await checkRollImportStart();
      final rows = await Backend.db
          .from('roll_import_jobs')
          .select()
          .order('created_at', ascending: false)
          .limit(100);
      if (!mounted) return;
      final before = {for (final j in _jobs ?? const <RollImportJob>[]) j.id: j.status};
      final jobs = [for (final r in rows) RollImportJob.fromRow(r)];
      setState(() => _jobs = jobs);
      _poll?.cancel();
      // Check again while something is waiting; the worker runs on a schedule.
      if (jobs.any((j) => j.waiting)) _poll = Timer(const Duration(seconds: 30), _loadJobs);
      // Something finished while this screen was open: refresh the booths.
      final finished = jobs.where((j) => j.done && before[j.id] != null && before[j.id] != 'done');
      if ((before.isEmpty && jobs.any((j) => j.done)) || finished.isNotEmpty) {
        unawaited(GeoRepository.instance.load());
      }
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
          p.problem = 'This file was renamed or is not an Election Commission roll. '
              'Use the PDF with its original name.';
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
    if (ok > 0) {
      final at = rollClock(nextRollImportCheck());
      showOrgSnack(
        context,
        rollImportStartsItself
            ? 'Uploaded. The voters are usually added within 10 minutes. You can close the app.'
            : ok == 1
            ? 'Uploaded. The voters will be added by about $at. You can close the app.'
            : '$ok rolls uploaded. The voters will be added by about $at. You can close the app.',
      );
    }
    _loadJobs();
  }

  Future<void> _retry(RollImportJob j) async {
    try {
      await Backend.db.rpc('roll_import_retry', params: {'p_job_id': j.id});
      if (!mounted) return;
      showOrgSnack(
        context,
        rollImportStartsItself
            ? 'Added back to the queue. It will be read again in a few minutes.'
            : 'Added back to the queue. It will be read again at the next check.',
      );
      _loadJobs();
    } catch (e) {
      if (mounted) showOrgSnack(context, geoErrorText(e));
    }
  }

  /// Uploads that did not load, leaving out booths loaded since.
  List<RollImportJob> _unloaded(List<RollImportJob> jobs) => [
        for (final j in jobs)
          if (j.problem &&
              !jobs.any((x) => x.ac == j.ac && x.part == j.part && x.createdAt.isAfter(j.createdAt)))
            j,
      ]..sort((a, b) => a.ac != b.ac ? a.ac.compareTo(b.ac) : a.part.compareTo(b.part));

  Future<void> _retryAll(List<RollImportJob> jobs) async {
    if (_retrying) return;
    setState(() => _retrying = true);
    var sent = 0;
    Object? problem;
    for (final j in jobs) {
      try {
        await Backend.db.rpc('roll_import_retry', params: {'p_job_id': j.id});
        sent++;
      } catch (e) {
        problem = e;
      }
    }
    if (!mounted) return;
    setState(() => _retrying = false);
    showOrgSnack(
      context,
      sent == 0 && problem != null
          ? geoErrorText(problem)
          : sent == 1
              ? '1 roll will be read again. You can close the app.'
              : '$sent rolls will be read again. You can close the app.',
    );
    _loadJobs();
  }

  void _openBooth(RollImportJob j) {
    final repo = GeoRepository.instance;
    final ac = repo.allConstituencies.where((a) => a.number == j.ac).firstOrNull;
    final booth = ac == null ? null : repo.boothsIn(ac.id).where((b) => b.partNumber == j.part).firstOrNull;
    if (booth == null) {
      showOrgSnack(context, 'Open Booths & wards to see this booth.');
      return;
    }
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => VoterListScreen(scope: VoterScope.booth(booth.id), title: 'Booth ${j.part} voters'),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final ready = _picks.where((p) => p.problem == null && p.state == 'ready').length;
    final jobs = _jobs;
    final waiting = jobs?.where((j) => j.waiting).length ?? 0;
    final next = rollClock(nextRollImportCheck());
    return GeoPage(
      title: 'Upload roll PDFs',
      children: [
        OrgCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('How it works',
                  style: TextStyle(color: OrgColors.text, fontSize: 15.5, fontWeight: FontWeight.w800)),
              const SizedBox(height: 10),
              const _Step(
                n: 1,
                title: 'Choose the roll PDFs',
                body: 'As downloaded from the Election Commission. Do not rename them: '
                    'the booth number is read from the file name. You can choose many at once.',
              ),
              const _Step(
                n: 2,
                title: 'Upload',
                body: 'After this you can close the app. Nothing else to do.',
              ),
              _Step(
                n: 3,
                title: 'Voters are added automatically',
                body: rollImportStartsItself
                    ? 'Reading starts in about a minute and usually finishes within 10 minutes. '
                        'Each roll is checked against the totals on its first page before it is added.'
                    : 'The app checks for new rolls once an hour. Next check: about $next. '
                        'Each roll is checked against the totals on its first page before it is added.',
                last: true,
              ),
              const SizedBox(height: 4),
              const GeoNote('The list below shows each upload and updates by itself.',
                  icon: Icons.autorenew_rounded),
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
                            p.problem ?? (p.state == 'uploading' ? 'Uploading…' : 'Ready to upload'),
                            maxLines: 3,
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
          'Your uploads',
          trailing: IconButton(
            onPressed: _loadJobs,
            tooltip: tr('Refresh'),
            icon: const Icon(Icons.refresh_rounded, color: OrgColors.muted),
          ),
        ),
        const SizedBox(height: 8),
        if (waiting > 0) ...[
          _Banner(
            icon: Icons.schedule_rounded,
            color: OrgColors.info,
            text: rollImportStartsItself
                ? (waiting == 1
                    ? '1 roll is being added. Nothing to do.'
                    : '$waiting rolls are being added. Nothing to do.')
                : waiting == 1
                ? '1 roll waiting. Next automatic check: about $next.'
                : '$waiting rolls waiting. Next automatic check: about $next.',
          ),
          const SizedBox(height: 8),
        ],
        if (jobs != null && _unloaded(jobs).length > 1) ...[
          OrgCard(
            borderColor: OrgColors.warning.withValues(alpha: 0.6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('${_unloaded(jobs).length} rolls were not loaded',
                    style: const TextStyle(color: OrgColors.text, fontSize: 15, fontWeight: FontWeight.w800)),
                const SizedBox(height: 2),
                Text('Booths ${_unloaded(jobs).map((j) => j.part).join(', ')}',
                    style: const TextStyle(color: OrgColors.muted, fontSize: 12.5, height: 1.35)),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: _retrying ? null : () => _retryAll(_unloaded(jobs)),
                  style: orgOutlinedButton,
                  icon: const Icon(Icons.refresh_rounded),
                  label: Text(_retrying ? 'Sending…' : 'Try all again'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],
        if (jobs == null)
          const Padding(
            padding: EdgeInsets.all(24),
            child: SkeletonList(),
          )
        else if (jobs.isEmpty)
          const EmptyHint(icon: Icons.inbox_outlined, message: 'Nothing uploaded yet.')
        else
          for (final j in jobs)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _JobCard(
                job: j,
                onOpen: j.done ? () => _openBooth(j) : null,
                onRetry: j.problem ? () => _retry(j) : null,
              ),
            ),
      ],
    );
  }
}

/// One upload in the queue, with what it means in plain words.
class _JobCard extends StatelessWidget {
  const _JobCard({required this.job, this.onOpen, this.onRetry});

  final RollImportJob job;
  final VoidCallback? onOpen;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final j = job;
    final repo = GeoRepository.instance;
    final ac = repo.constituencyByNumber(j.ac);
    final (label, color, icon) = j.look;
    final times = j.finishedAt != null && j.done
        ? 'Uploaded ${_when(j.createdAt)} · added ${_when(j.finishedAt!)}'
        : 'Uploaded ${_when(j.createdAt)}';
    return OrgCard(
      onTap: onOpen,
      borderColor: j.problem || j.late ? color.withValues(alpha: 0.45) : null,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Constituency ${j.ac} · Booth ${j.part}',
                    style: const TextStyle(color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w700)),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      GeoFact('Revision year', j.revisionYear?.toString()),
                      GeoFact('Roll type', j.rollType),
                      GeoFact('District', repo.districtOf(ac)),
                      GeoFact('Constituency', ac == null ? '${j.ac}' : '${ac.number} · ${ac.name}'),
                      GeoFact('Part number', '${j.part}'),
                      GeoFact('Publication date', j.publishedDate == null ? null : _day(j.publishedDate!)),
                      GeoFact('Import date', j.done && j.finishedAt != null ? _day(j.finishedAt!) : null),
                    ],
                  ),
                ),
                if (j.done && j.message.isNotEmpty)
                  Text(j.message,
                      style: const TextStyle(color: OrgColors.text, fontSize: 13, fontWeight: FontWeight.w600)),
                if (j.explanation.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(j.explanation,
                        style: TextStyle(
                            color: j.problem || j.late ? color : OrgColors.muted, fontSize: 12.5, height: 1.35)),
                  ),
                if (j.problem && j.message.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(j.message, style: const TextStyle(color: OrgColors.muted, fontSize: 12)),
                  ),
                const SizedBox(height: 4),
                Text(times, style: const TextStyle(color: OrgColors.muted, fontSize: 11)),
                if (onRetry != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: InkWell(
                      onTap: onRetry,
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.refresh_rounded, size: 16, color: OrgColors.brandRed),
                          SizedBox(width: 4),
                          Text('Try again',
                              style: TextStyle(color: OrgColors.brandRed, fontSize: 13, fontWeight: FontWeight.w700)),
                        ],
                      ),
                    ),
                  ),
                if (onOpen != null)
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Text('Open voter list →',
                        style: TextStyle(color: OrgColors.brandRed, fontSize: 13, fontWeight: FontWeight.w700)),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          TextPill(text: label, color: color),
        ],
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.n, required this.title, required this.body, this.last = false});

  final int n;
  final String title;
  final String body;
  final bool last;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: last ? 4 : 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 12,
            backgroundColor: OrgColors.brandRed,
            child: Text('$n', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(body, style: const TextStyle(color: OrgColors.muted, fontSize: 12.5, height: 1.4)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.icon, required this.color, required this.text});

  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text, style: TextStyle(color: color, fontSize: 13, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }
}

/// On a booth page: says when a roll for this booth is still being added,
/// or could not be added. Shows nothing once it is loaded.
class RollImportStatusLine extends StatefulWidget {
  const RollImportStatusLine({super.key, required this.ac, required this.part});

  final int ac;
  final int part;

  @override
  State<RollImportStatusLine> createState() => _RollImportStatusLineState();
}

class _RollImportStatusLineState extends State<RollImportStatusLine> {
  RollImportJob? _job;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      await checkRollImportStart();
      final job = await latestRollImport(widget.ac, widget.part);
      if (!mounted) return;
      final wasWaiting = _job?.waiting ?? false;
      setState(() => _job = job);
      _poll?.cancel();
      if (job != null && job.waiting) _poll = Timer(const Duration(seconds: 30), _load);
      if (wasWaiting && job != null && job.done) unawaited(GeoRepository.instance.load());
    } catch (_) {
      // Leave the line hidden; the booth page works without it.
    }
  }

  @override
  Widget build(BuildContext context) {
    final j = _job;
    if (j == null || j.done) return const SizedBox.shrink();
    final (_, color, icon) = j.look;
    final text = j.waiting && !j.late
        ? rollImportStartsItself
            ? 'A roll for this booth was uploaded at ${_when(j.createdAt)}. '
                'Its voters are usually added within 10 minutes.'
            : 'A roll for this booth was uploaded at ${_when(j.createdAt)}. '
            'Its voters will be added at about ${rollClock(nextRollImportCheck())}.'
        : j.late
            ? 'A roll for this booth is taking longer than usual. Tell the State office.'
            : 'The last roll uploaded for this booth could not be added. See Upload roll PDFs.';
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: _Banner(icon: icon, color: color, text: text),
    );
  }
}
