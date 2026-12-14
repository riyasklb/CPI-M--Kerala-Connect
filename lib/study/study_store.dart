import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FileOptions, PostgrestException;

import '../backend/backend.dart';
import '../home/visitor/visitor_widgets.dart' show openLink;
import '../organisation/data/org_repository.dart';
import '../organisation/data/org_session.dart';
import '../organisation/widgets/top_toast.dart';
import 'study_models.dart';

const String studyBucket = 'study-files';

/// A message from the server's rules, or a plain "check the connection".
class StudyError implements Exception {
  const StudyError(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Everything the Study Centre shows: the approved material (and, for those
/// who add or review, what is waiting), the member's own reading place and
/// bookmarks, and their rights.
class StudyStore extends ChangeNotifier {
  StudyStore._();

  static final StudyStore instance = StudyStore._();

  List<StudyItem> items = const [];
  StudyRights rights = const StudyRights();
  List<StudyProgress> progress = const [];
  List<StudyMark> marks = const [];
  bool loading = false;
  bool loaded = false;
  bool failed = false;

  String? get me => OrgSession.instance.memberId;

  Future<void> load() async {
    if (loading) return;
    loading = true;
    notifyListeners();
    try {
      final results = await Future.wait<dynamic>([
        Backend.db.from('study_items').select(StudyItem.columns).order('published_at', ascending: false).limit(2000),
        Backend.db.rpc('my_study_rights'),
        Backend.db.from('study_progress').select('item_id, page, pages, finished, updated_at').order('updated_at', ascending: false),
        Backend.db.from('study_marks').select('id, item_id, page, quote, note, created_at').order('created_at', ascending: false),
      ]);
      items = [for (final r in results[0] as List) StudyItem.fromRow(Map<String, dynamic>.from(r as Map))];
      rights = StudyRights.fromJson(Map<String, dynamic>.from((results[1] as Map?) ?? const {}));
      progress = [
        for (final r in results[2] as List)
          StudyProgress(
            itemId: '${r['item_id']}',
            page: (r['page'] as num?)?.toInt() ?? 1,
            pages: (r['pages'] as num?)?.toInt(),
            finished: r['finished'] as bool? ?? false,
            updatedAt: DateTime.tryParse('${r['updated_at']}')?.toLocal() ?? DateTime.now(),
          ),
      ];
      marks = [
        for (final r in results[3] as List)
          StudyMark(
            id: '${r['id']}',
            itemId: '${r['item_id']}',
            page: (r['page'] as num?)?.toInt(),
            quote: '${r['quote'] ?? ''}',
            note: '${r['note'] ?? ''}',
            createdAt: DateTime.tryParse('${r['created_at']}')?.toLocal() ?? DateTime.now(),
          ),
      ];
      failed = false;
      loaded = true;
    } catch (e) {
      debugPrint('study load: $e');
      failed = !loaded;
    }
    loading = false;
    notifyListeners();
  }

  // ----------------------------------------------------------------- views

  /// Approved material members see.
  List<StudyItem> get library => items.where((i) => i.isApproved && i.isPublished).toList();

  List<StudyItem> inSection(StudySection s) => library.where((i) => i.section == s).toList()
    ..sort((a, b) => s == StudySection.history
        ? (a.year ?? 9999).compareTo(b.year ?? 9999)
        : b.publishedAt.compareTo(a.publishedAt));

  StudyItem? byId(String id) => items.where((i) => i.id == id).firstOrNull;

  /// Waiting for someone (not the person who added it) to review.
  List<StudyItem> get waiting => items.where((i) => i.status == StudyStatus.pending && i.submittedBy != me).toList()
    ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

  List<StudyItem> get reviewedByMe => items.where((i) => i.reviewedBy != null && i.reviewedBy == me).toList()
    ..sort((a, b) => (b.reviewedAt ?? b.createdAt).compareTo(a.reviewedAt ?? a.createdAt));

  List<StudyItem> get mine => items.where((i) => i.submittedBy != null && i.submittedBy == me).toList()
    ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  /// "Today's reading": what a study admin chose for today (or most
  /// recently), otherwise the newest learning document.
  StudyItem? get todaysReading {
    final today = DateUtils.dateOnly(DateTime.now());
    final chosen = library.where((i) => i.featuredOn != null && !i.featuredOn!.isAfter(today)).toList()
      ..sort((a, b) => b.featuredOn!.compareTo(a.featuredOn!));
    if (chosen.isNotEmpty) return chosen.first;
    final learning = inSection(StudySection.learning);
    if (learning.isNotEmpty) return learning.first;
    final books = inSection(StudySection.books);
    return books.isEmpty ? null : books.first;
  }

  /// Things the member started and hasn't finished, latest first.
  List<(StudyItem, StudyProgress)> get continueReading => [
        for (final p in progress)
          if (!p.finished && byId(p.itemId) != null && byId(p.itemId)!.isApproved) (byId(p.itemId)!, p),
      ];

  /// Material about or by a person (for a biography): their name in the
  /// author, title or topics of other items.
  List<StudyItem> relatedTo(StudyItem bio) {
    final name = bio.title.toLowerCase().replaceAll(RegExp(r'\s*\(.*\)'), '').trim();
    if (name.length < 3) return const [];
    return [
      for (final i in library)
        if (i.id != bio.id &&
            ('${i.author} ${i.title} ${i.topics.join(' ')}').toLowerCase().contains(name))
          i,
    ];
  }

  /// Study material that goes deeper on a news item: shared topics, or
  /// long words of its headline in their title or topics.
  List<StudyItem> relatedToNews(StudyItem news) {
    final words = {
      for (final w in news.title.toLowerCase().split(RegExp(r'[\s,.:;!?"“”‘’()\-–—]+')))
        if (w.characters.length >= 5) w,
    };
    final topics = news.topics.map((t) => t.toLowerCase()).toSet();
    return [
      for (final i in library)
        if (i.section != StudySection.news &&
            (i.topics.any((t) => topics.contains(t.toLowerCase())) ||
                words.any((w) => ('${i.title} ${i.topics.join(' ')}').toLowerCase().contains(w))))
          i,
    ];
  }

  bool isSaved(String itemId) => marks.any((m) => m.itemId == itemId && m.isSave);

  bool canEdit(StudyItem i) =>
      (i.submittedBy == me && i.status != StudyStatus.approved) || rights.isAdmin && _adminCovers(i.unitId);

  bool canRemove(StudyItem i) => i.submittedBy == me || rights.isAdmin && _adminCovers(i.unitId);

  // Study admins cover their committee and everything below; the client
  // only uses this to show buttons (the server checks the same).
  bool _adminCovers(String unitId) {
    if (rights.stateOffice) return true;
    final repo = OrgRepository.instance;
    return rights.adminUnitIds.any((a) => unitId == a || (repo.hasUnit(unitId) && repo.isWithin(unitId, a)));
  }

  bool canReview(StudyItem i) => i.status == StudyStatus.pending && i.submittedBy != me;

  // ---------------------------------------------------------------- writes

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on PostgrestException catch (e) {
      debugPrint('study write: ${e.message}');
      final m = e.message;
      throw StudyError(e.code == 'P0001' ? m : 'Check the internet connection and try again.');
    } catch (e) {
      debugPrint('study write: $e');
      throw const StudyError('Check the internet connection and try again.');
    }
  }

  Future<String> upload(String unitId, Uint8List bytes, String name, String contentType) => _guard(() async {
        final safe = name.replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '_').replaceAll(RegExp(r'_+'), '_');
        final path = '$unitId/${Backend.newId()}/${safe.isEmpty ? 'file' : safe}';
        await Backend.db.storage
            .from(studyBucket)
            .uploadBinary(path, bytes, fileOptions: FileOptions(contentType: contentType, upsert: false));
        return path;
      });

  Future<void> save(Map<String, dynamic> row) => _guard(() async {
        await Backend.db.from('study_items').upsert(row);
        await load();
      });

  Future<void> review(StudyItem i, {required bool approve, String note = ''}) => _guard(() async {
        await Backend.db.rpc('review_study_item', params: {'p_item': i.id, 'p_approve': approve, 'p_note': note});
        await load();
      });

  Future<void> feature(StudyItem i) => _guard(() async {
        final d = DateUtils.dateOnly(DateTime.now());
        await Backend.db.rpc('feature_study_item', params: {
          'p_item': i.id,
          'p_day': '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}',
        });
        await load();
      });

  Future<void> setPublished(StudyItem i, bool shown) => _guard(() async {
        await Backend.db.from('study_items').update({'is_published': shown}).eq('id', i.id);
        await load();
      });

  Future<void> remove(StudyItem i) => _guard(() async {
        final rows = await Backend.db.from('study_items').delete().eq('id', i.id).select('id');
        if ((rows as List).isEmpty) throw const StudyError('You cannot remove this.');
        for (final p in [i.filePath, i.photoPath]) {
          if (p == null) continue;
          try {
            await Backend.db.storage.from(studyBucket).remove([p]);
          } catch (_) {}
        }
        await load();
      });

  Future<void> toggleSave(StudyItem i) async {
    final existing = marks.where((m) => m.itemId == i.id && m.isSave).firstOrNull;
    try {
      if (existing != null) {
        marks = marks.where((m) => m.id != existing.id).toList();
        notifyListeners();
        await Backend.db.from('study_marks').delete().eq('id', existing.id);
      } else {
        final id = Backend.newId();
        marks = [StudyMark(id: id, itemId: i.id, createdAt: DateTime.now()), ...marks];
        notifyListeners();
        await Backend.db.from('study_marks').insert({'id': id, 'member_id': me, 'item_id': i.id});
      }
    } catch (e) {
      debugPrint('study save: $e');
      await load();
    }
  }

  /// Remembers where the member is in a document.
  Future<void> setProgress(StudyItem i, int page, {int? pages, bool finished = false}) async {
    progress = [
      StudyProgress(itemId: i.id, page: page, pages: pages, finished: finished, updatedAt: DateTime.now()),
      ...progress.where((p) => p.itemId != i.id),
    ];
    // Often called while a reader closes: tell listeners after this frame.
    scheduleMicrotask(notifyListeners);
    try {
      await Backend.db.from('study_progress').upsert({
        'member_id': me,
        'item_id': i.id,
        'page': page,
        'pages': pages,
        'finished': finished,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });
    } catch (e) {
      debugPrint('study progress: $e');
    }
  }

  // ----------------------------------------------------------------- open

  /// A short-lived link to a stored file.
  Future<String?> fileUrl(String path) async {
    try {
      return await Backend.db.storage.from(studyBucket).createSignedUrl(path, 60 * 60);
    } catch (e) {
      debugPrint('study file: $e');
      return null;
    }
  }

  /// Opens the PDF (private link) or the web link / video.
  Future<void> open(BuildContext context, StudyItem i) async {
    String? url = i.linkUrl;
    if (i.filePath != null) url = await fileUrl(i.filePath!);
    if (url == null) {
      showTopToast('Check the internet connection and try again.', title: 'Could not open', kind: ToastKind.error);
      return;
    }
    if (i.hasFile && progress.every((p) => p.itemId != i.id)) {
      unawaited(setProgress(i, 1, pages: i.pageCount));
    }
    if (context.mounted) await openLink(context, url);
  }

  // ---------------------------------------------------------------- search

  Future<List<StudyHit>> search(String query, {StudySection? section}) async {
    final q = query.trim();
    if (q.length < 2) return const [];
    try {
      final rows = await Backend.db.rpc('study_search', params: {'p_query': q, 'p_section': section?.db});
      final hits = <StudyHit>[];
      for (final r in rows as List) {
        final item = byId('${r['item_id']}');
        if (item == null) continue;
        hits.add(StudyHit(
          item: item,
          inTitle: r['in_title'] as bool? ?? false,
          pageHits: (r['page_hits'] as num?)?.toInt() ?? 0,
          snippets: [
            for (final s in (r['snippets'] as List? ?? const []))
              ((s['page'] as num?)?.toInt() ?? 0, '${s['text'] ?? ''}'),
          ],
        ));
      }
      return hits;
    } catch (e) {
      debugPrint('study search: $e');
      // Offline: fall back to the titles already here.
      final low = q.toLowerCase();
      return [
        for (final i in library)
          if ((section == null || i.section == section) &&
              ('${i.title} ${i.author} ${i.description} ${i.topics.join(' ')}').toLowerCase().contains(low))
            StudyHit(item: i, inTitle: true, pageHits: 0, snippets: const []),
      ];
    }
  }

  // ---------------------------------------------------------------- admins

  Future<List<StudyAdmin>> admins() => _guard(() async {
        final rows = await Backend.db
            .from('study_admins')
            .select('id, member_id, unit_id, granted_by, created_at')
            .isFilter('revoked_at', null)
            .order('created_at', ascending: false);
        return [
          for (final r in rows)
            StudyAdmin(
              id: '${r['id']}',
              memberId: '${r['member_id']}',
              unitId: '${r['unit_id']}',
              grantedBy: r['granted_by'] as String?,
              since: DateTime.tryParse('${r['created_at']}')?.toLocal() ?? DateTime.now(),
            ),
        ];
      });

  Future<void> appointAdmin(String memberId, String unitId) => _guard(() async {
        await Backend.db.rpc('appoint_study_admin', params: {'p_member': memberId, 'p_unit': unitId});
        await load();
      });

  Future<void> removeAdmin(String id) => _guard(() async {
        await Backend.db.rpc('remove_study_admin', params: {'p_id': id});
        await load();
      });
}

