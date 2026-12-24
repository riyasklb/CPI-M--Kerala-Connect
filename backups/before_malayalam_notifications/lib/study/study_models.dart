import 'package:flutter/material.dart';

/// Set while a DYFI / SFI library is on screen (null: the party's). Labels
/// that name the party read differently there.
String? studyScopeOrg;

/// The sections of the Study Centre (concept note, page 3). "Research &
/// Articles" was merged into Books & Documents on 14 Dec 2026; old rows with
/// section 'research' read as books.
enum StudySection {
  books('books', 'Books & Documents', 'Books & documents', Icons.menu_book_rounded, Color(0xFFB3121B),
      'Party books, official documents, committee reports, studies and articles'),
  news('news', 'News & Media', 'News, media', Icons.newspaper_rounded, Color(0xFF2563A8),
      'From the party\'s own daily, weeklies, website and channel'),
  learning('learning', 'Party Learning Documents', 'Learning docs', Icons.school_rounded, Color(0xFF9E2F6E),
      'Class notes, study aids and training material'),
  history('history', 'History & Archives', 'History', Icons.inventory_2_outlined, Color(0xFF8A6526),
      'Timeline, biographies, archive photos and documents');

  const StudySection(this.db, this._label, this.short, this.icon, this.color, this._blurb);

  final String db;
  final String _label;
  final String short;
  final IconData icon;
  final Color color;
  final String _blurb;

  String get label => studyScopeOrg != null && this == StudySection.learning ? 'Learning Documents' : _label;

  String get blurb => studyScopeOrg == null
      ? _blurb
      : switch (this) {
          StudySection.books => 'Books, documents, committee reports, studies and articles',
          StudySection.news => 'From our magazine, website and channel',
          StudySection.learning => 'Class notes, study aids and training material',
          StudySection.history => 'Timeline, lives, archive photos and documents',
        };

  static StudySection fromDb(String? v) => values.where((s) => s.db == v).firstOrNull ?? books; // 'research' → books

  /// The kinds of material within a section, for adding and filtering.
  List<(String, String)> get subtypes => switch (this) {
        StudySection.books => [
            if (studyScopeOrg == null) ('party_publication', 'Party publication') else ('publication', 'Our publication'),
            ('official_document', 'Official document'),
            ('report', 'Committee report'),
            ('study', 'Study'),
            ('article', 'Article'),
            ('history_publication', 'History publication'),
            ('classic', 'Classic in Malayalam'),
            ('public_data', 'Public data'),
          ],
        StudySection.news => const [
            ('daily', 'Daily'),
            ('weekly', 'Weekly'),
            ('website', 'Website'),
            ('youtube', 'YouTube'),
          ],
        StudySection.learning => const [
            ('class_notes', 'Class notes'),
            ('study_aid', 'Study aid'),
            ('training', 'Training material'),
          ],
        StudySection.history => const [
            ('event', 'Timeline event'),
            ('biography', 'Biography'),
            ('photo', 'Archive photo'),
            ('document', 'Archive document'),
          ],
      };

  String subtypeLabel(String? v) => subtypes.where((s) => s.$1 == v).firstOrNull?.$2 ?? '';
}

enum StudyStatus {
  pending('pending', 'Waiting for review'),
  approved('approved', 'Approved'),
  returned('returned', 'Returned');

  const StudyStatus(this.db, this.label);

  final String db;
  final String label;

  static StudyStatus fromDb(String? v) => values.where((s) => s.db == v).firstOrNull ?? pending;
}

/// How the material is held: a PDF, a web link, a video, a photo, text
/// written in the app, or (History) a timeline event or a biography.
enum StudyKind {
  pdf('pdf', 'PDF', Icons.picture_as_pdf_rounded),
  link('link', 'Web link', Icons.link_rounded),
  video('video', 'Video', Icons.play_circle_fill_rounded),
  photo('photo', 'Photo', Icons.photo_rounded),
  text('text', 'Written here', Icons.notes_rounded),
  event('event', 'Event', Icons.flag_rounded),
  biography('biography', 'Biography', Icons.person_rounded);

  const StudyKind(this.db, this.label, this.icon);

  final String db;
  final String label;
  final IconData icon;

  static StudyKind fromDb(String? v) => values.where((s) => s.db == v).firstOrNull ?? pdf;
}

class StudyItem {
  StudyItem({
    required this.id,
    required this.unitId,
    required this.section,
    required this.kind,
    required this.title,
    this.subtype,
    this.author = '',
    this.description = '',
    this.body = '',
    this.source = '',
    this.language = 'ml',
    this.year,
    this.topics = const [],
    this.filePath,
    this.fileName,
    this.fileSize,
    this.linkUrl,
    this.photoPath,
    this.pageCount,
    this.readMinutes,
    this.eventDate,
    this.place = '',
    this.meta = const {},
    this.status = StudyStatus.pending,
    this.isPublished = true,
    this.submittedBy,
    this.reviewedBy,
    this.reviewedAt,
    this.reviewNote = '',
    this.featuredOn,
    required this.publishedAt,
    required this.createdAt,
  });

  final String id;
  final String unitId;
  final StudySection section;
  final StudyKind kind;
  final String title;
  final String? subtype;
  final String author;
  final String description;
  final String body;
  final String source;
  final String language;
  final int? year;
  final List<String> topics;
  final String? filePath;
  final String? fileName;
  final int? fileSize;
  final String? linkUrl;
  final String? photoPath;
  final int? pageCount;
  final int? readMinutes;
  final DateTime? eventDate;
  final String place;
  final Map<String, dynamic> meta;
  final StudyStatus status;
  final bool isPublished;
  final String? submittedBy;
  final String? reviewedBy;
  final DateTime? reviewedAt;
  final String reviewNote;
  final DateTime? featuredOn;
  final DateTime publishedAt;
  final DateTime createdAt;

  bool get isApproved => status == StudyStatus.approved;
  bool get hasFile => filePath != null;

  /// Biography: born and died years, roles, and life milestones.
  int? get born => (meta['born'] as num?)?.toInt();
  int? get died => (meta['died'] as num?)?.toInt();
  List<String> get roles => [for (final r in (meta['roles'] as List? ?? const [])) '$r'];
  List<(int, String)> get milestones => [
        for (final m in (meta['milestones'] as List? ?? const []))
          if (m is Map && m['year'] != null) ((m['year'] as num).toInt(), '${m['label'] ?? ''}'),
      ];

  static StudyItem fromRow(Map<String, dynamic> r) => StudyItem(
        id: '${r['id']}',
        unitId: '${r['unit_id']}',
        section: StudySection.fromDb(r['section'] as String?),
        kind: StudyKind.fromDb(r['kind'] as String?),
        title: '${r['title'] ?? ''}',
        subtype: r['subtype'] as String?,
        author: '${r['author'] ?? ''}',
        description: '${r['description'] ?? ''}',
        body: '${r['body'] ?? ''}',
        source: '${r['source'] ?? ''}',
        language: '${r['language'] ?? 'ml'}',
        year: (r['year'] as num?)?.toInt(),
        topics: [for (final t in (r['topics'] as List? ?? const [])) '$t'],
        filePath: r['file_path'] as String?,
        fileName: r['file_name'] as String?,
        fileSize: (r['file_size'] as num?)?.toInt(),
        linkUrl: r['link_url'] as String?,
        photoPath: r['photo_path'] as String?,
        pageCount: (r['page_count'] as num?)?.toInt(),
        readMinutes: (r['read_minutes'] as num?)?.toInt(),
        eventDate: DateTime.tryParse('${r['event_date'] ?? ''}'),
        place: '${r['place'] ?? ''}',
        meta: (r['meta'] as Map?)?.cast<String, dynamic>() ?? const {},
        status: StudyStatus.fromDb(r['status'] as String?),
        isPublished: r['is_published'] as bool? ?? true,
        submittedBy: r['submitted_by'] as String?,
        reviewedBy: r['reviewed_by'] as String?,
        reviewedAt: DateTime.tryParse('${r['reviewed_at'] ?? ''}')?.toLocal(),
        reviewNote: '${r['review_note'] ?? ''}',
        featuredOn: DateTime.tryParse('${r['featured_on'] ?? ''}'),
        publishedAt: DateTime.tryParse('${r['published_at'] ?? ''}')?.toLocal() ?? DateTime.now(),
        createdAt: DateTime.tryParse('${r['created_at'] ?? ''}')?.toLocal() ?? DateTime.now(),
      );

  static const columns = 'id, unit_id, section, kind, subtype, title, author, description, body, source, language, '
      'year, topics, file_path, file_name, file_size, link_url, photo_path, page_count, read_minutes, event_date, '
      'place, meta, status, is_published, submitted_by, reviewed_by, reviewed_at, review_note, featured_on, '
      'published_at, created_at';
}

/// What the signed-in member may do in the Study Centre.
class StudyRights {
  const StudyRights({
    this.postUnitIds = const [],
    this.adminUnitIds = const [],
    this.stateOffice = false,
    this.reviewCount = 0,
  });

  /// Committees they may add material for (as secretary from local level
  /// up, or as a study admin).
  final List<String> postUnitIds;
  final List<String> adminUnitIds;
  final bool stateOffice;
  final int reviewCount;

  bool get canAdd => postUnitIds.isNotEmpty;
  bool get isAdmin => stateOffice || adminUnitIds.isNotEmpty;

  static StudyRights fromJson(Map<String, dynamic> j) => StudyRights(
        postUnitIds: [for (final u in (j['post_unit_ids'] as List? ?? const [])) '$u'],
        adminUnitIds: [for (final u in (j['admin_unit_ids'] as List? ?? const [])) '$u'],
        stateOffice: j['state_office'] as bool? ?? false,
        reviewCount: (j['review_count'] as num?)?.toInt() ?? 0,
      );
}

class StudyProgress {
  const StudyProgress({required this.itemId, required this.page, this.pages, required this.updatedAt, this.finished = false});

  final String itemId;
  final int page;
  final int? pages;
  final DateTime updatedAt;
  final bool finished;

  double get fraction => pages == null || pages == 0 ? 0 : (page / pages!).clamp(0, 1).toDouble();
}

class StudyMark {
  const StudyMark({required this.id, required this.itemId, this.page, this.quote = '', this.note = '', required this.createdAt});

  final String id;
  final String itemId;
  final int? page;
  final String quote;
  final String note;
  final DateTime createdAt;

  /// A plain "saved" bookmark (no page, quote or note).
  bool get isSave => page == null && quote.isEmpty && note.isEmpty;
}

/// One search result: the item, whether its title/details matched, and the
/// pages inside it that matched.
class StudyHit {
  const StudyHit({required this.item, required this.inTitle, required this.pageHits, required this.snippets});

  final StudyItem item;
  final bool inTitle;
  final int pageHits;
  final List<(int, String)> snippets;
}
