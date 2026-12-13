import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' hide Text;

import '../backend/backend.dart';
import '../l10n/l10n.dart';
import '../organisation/widgets/skeleton.dart' show Shimmer;
import '../organisation/data/org_repository.dart';
import '../organisation/data/org_session.dart';
import '../organisation/utils/org_format.dart';

// News, public programmes and gallery photos: what visitors see. Read from
// Supabase for everyone; the secretary of a committee posts and edits their
// committee's items.

/// Malayalam text when Malayalam is on and there is one, else English.
String pickLang(String en, String ml) =>
    AppLanguage.instance.isMalayalam && ml.trim().isNotEmpty ? ml : en;

enum NewsCategory {
  kerala('Kerala', 'kerala'),
  pressRelease('Press releases', 'press_release'),
  secretary('Secretary’s page', 'secretary'),
  national('National', 'national'),
  statement('Statements', 'statement');

  const NewsCategory(this.label, this.db);

  /// Filter chip on the News tab.
  final String label;

  /// Value in the database (news_category).
  final String db;

  static NewsCategory fromDb(String value) =>
      values.where((c) => c.db == value).firstOrNull ?? kerala;
}

class NewsPost {
  const NewsPost({
    required this.id,
    required this.unitId,
    required this.category,
    required this.tag,
    required this.titleEn,
    this.titleMl = '',
    this.bodyEn = '',
    this.bodyMl = '',
    this.imagePath,
    this.linkUrl,
    required this.publishedAt,
    this.isPublished = true,
    this.isDemo = false,
  });

  final String id;

  /// Committee that posted it; null for links to national updates.
  final String? unitId;
  final NewsCategory category;
  final String tag;
  final String titleEn;
  final String titleMl;
  final String bodyEn;
  final String bodyMl;

  /// Photo: bundled asset ('assets/...') or a path in the public bucket.
  final String? imagePath;

  /// Set when the story lives on another site (opens in the browser).
  final String? linkUrl;
  final DateTime publishedAt;
  final bool isPublished;
  final bool isDemo;

  String get title => pickLang(titleEn, titleMl);
  String get body => pickLang(bodyEn, bodyMl);

  /// Only a link: tapping opens the website instead of an article page.
  bool get isWeb => linkUrl != null && bodyEn.trim().isEmpty;

  String get source {
    final url = linkUrl;
    if (url == null) return '';
    return Uri.tryParse(url)?.host.replaceFirst('www.', '') ?? url;
  }

  /// "5 Dec 2026 · 2 min read", or the website for links.
  String get meta {
    if (isWeb) return '${formatDate(publishedAt)} · $source';
    final words = bodyEn.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
    final minutes = (words / 200).ceil().clamp(1, 60);
    return '${formatDate(publishedAt)} · $minutes min read';
  }

  NewsPost copyWith({bool? isPublished}) => NewsPost(
        id: id,
        unitId: unitId,
        category: category,
        tag: tag,
        titleEn: titleEn,
        titleMl: titleMl,
        bodyEn: bodyEn,
        bodyMl: bodyMl,
        imagePath: imagePath,
        linkUrl: linkUrl,
        publishedAt: publishedAt,
        isPublished: isPublished ?? this.isPublished,
        isDemo: isDemo,
      );
}

/// A programme open to the public (unlike committee meetings).
class PublicEvent {
  const PublicEvent({
    required this.id,
    required this.unitId,
    required this.titleEn,
    this.titleMl = '',
    this.aboutEn = '',
    this.aboutMl = '',
    this.venueEn = '',
    this.venueMl = '',
    required this.startsAt,
    this.imagePath,
    this.isPublished = true,
    this.isDemo = false,
  });

  final String id;
  final String unitId;
  final String titleEn;
  final String titleMl;
  final String aboutEn;
  final String aboutMl;
  final String venueEn;
  final String venueMl;
  final DateTime startsAt;
  final String? imagePath;
  final bool isPublished;
  final bool isDemo;

  String get title => pickLang(titleEn, titleMl);
  String get about => pickLang(aboutEn, aboutMl);
  String get venue => pickLang(venueEn, venueMl);

  /// Name of the committee holding it.
  String get organiser {
    final repo = OrgRepository.instance;
    return repo.hasUnit(unitId) ? repo.unit(unitId).name : '';
  }

  bool get isPast => startsAt.isBefore(dateOnly(DateTime.now()));
}

class GalleryPhoto {
  const GalleryPhoto({
    required this.id,
    required this.unitId,
    required this.imagePath,
    this.captionEn = '',
    this.captionMl = '',
    required this.publishedAt,
    this.isPublished = true,
    this.isDemo = false,
  });

  final String id;
  final String? unitId;
  final String imagePath;
  final String captionEn;
  final String captionMl;
  final DateTime publishedAt;
  final bool isPublished;
  final bool isDemo;

  String get caption => pickLang(captionEn, captionMl);
}

/// A party leader shown on the public "Explore the party" page.
class PublicLeader {
  const PublicLeader({
    this.id = '',
    required this.name,
    this.nameMl = '',
    required this.role,
    this.roleMl = '',
    this.national = false,
    this.group = 'top',
    this.unitId,
    this.photoPath,
    this.facebook,
    this.twitter,
  });

  final String id;
  final String name;
  final String nameMl;
  final String role;
  final String roleMl;

  /// Central leadership (otherwise Kerala).
  final bool national;

  /// top (the Explore strip), public_office, pb, secretariat,
  /// control_commission or district.
  final String group;

  /// For district secretaries: their district committee.
  final String? unitId;

  /// Official photo uploaded by the party in the app (public-media bucket).
  final String? photoPath;

  /// Official pages, as linked on cpimkerala.org.
  final String? facebook;
  final String? twitter;

  PublicLeader withPhoto(String? path) => PublicLeader(
        id: id,
        name: name,
        nameMl: nameMl,
        role: role,
        roleMl: roleMl,
        national: national,
        group: group,
        unitId: unitId,
        photoPath: path,
        facebook: facebook,
        twitter: twitter,
      );

  String get displayName => pickLang(name, nameMl);
  String get displayRole => pickLang(role, roleMl);

  String get initials {
    // "M. A. Baby" -> "MB"; "Pinarayi Vijayan" -> "PV".
    final parts = name.replaceAll('.', ' ').split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return (parts.first[0] + parts.last[0]).toUpperCase();
  }
}

/// A party document on cpimkerala.org (manifesto, report, resolution).
class PublicDocument {
  const PublicDocument({
    required this.kind,
    required this.titleEn,
    this.titleMl = '',
    required this.url,
  });

  /// report, manifesto, resolution, vision or election.
  final String kind;
  final String titleEn;
  final String titleMl;
  final String url;

  String get title => pickLang(titleEn, titleMl);
}

/// A photo album on cpimkerala.org.
class PublicAlbum {
  const PublicAlbum({
    required this.titleEn,
    this.titleMl = '',
    required this.url,
    required this.takenOn,
  });

  final String titleEn;
  final String titleMl;
  final String url;
  final DateTime takenOn;

  String get title => pickLang(titleEn, titleMl);
}

/// A photo picked on the phone, waiting to be uploaded with a post.
class PickedPhoto {
  const PickedPhoto(this.bytes, this.ext);

  final Uint8List bytes;

  /// 'jpg' or 'png'.
  final String ext;
}

/// The public content on this phone. Screens listen to it.
class PublicContent extends ChangeNotifier {
  PublicContent._();

  static final PublicContent instance = PublicContent._();

  List<NewsPost> _posts = [];
  List<PublicEvent> _events = [];
  List<GalleryPhoto> _photos = [];
  List<PublicLeader> _leaders = [];
  List<PublicDocument> _documents = [];
  List<PublicAlbum> _albums = [];
  bool _loading = false;
  bool _loaded = false;
  bool _failed = false;
  Future<void>? _inFlight;

  /// Newest first. Includes the secretary's own hidden items.
  List<NewsPost> get posts => _posts;
  List<GalleryPhoto> get photos => _photos;

  /// Party leadership for "Explore the party", in display order.
  List<PublicLeader> get leaders => _leaders.where((l) => l.group == 'top').toList();

  /// Everyone in one body (pb, secretariat, ...), in display order.
  List<PublicLeader> leadersIn(String group) =>
      _leaders.where((l) => l.group == group).toList();

  /// The person's photo: one uploaded for any of their rows counts for all.
  String? photoOf(PublicLeader l) {
    if (l.photoPath case final p? when p.isNotEmpty) return p;
    for (final o in _leaders) {
      if (o.name == l.name && (o.photoPath?.isNotEmpty ?? false)) return o.photoPath;
    }
    return null;
  }

  /// The published photo of a party leader with exactly this name, if any.
  /// Lets member avatars inside the app show the same photo.
  String? photoForName(String name) {
    for (final l in _leaders) {
      if (l.name == name && (l.photoPath?.isNotEmpty ?? false)) return l.photoPath;
    }
    return null;
  }

  /// Every body this person belongs to, by group key, in display order.
  List<PublicLeader> rowsFor(String name) {
    const order = ['public_office', 'pb', 'central_committee', 'secretariat', 'control_commission', 'district', 'top'];
    return _leaders.where((l) => l.name == name).toList()
      ..sort((a, b) => order.indexOf(a.group).compareTo(order.indexOf(b.group)));
  }

  /// State Committee secretary: any leader. District secretary: their own
  /// district's row.
  bool canSetLeaderPhoto(PublicLeader l) =>
      canPost && (postingUnitId == 'state' || (l.unitId != null && l.unitId == postingUnitId));

  /// Uploads [photo] and sets it for every row of this person.
  Future<void> setLeaderPhoto(PublicLeader leader, PickedPhoto photo) async {
    final path = await Backend.uploadPublicPhoto(postingUnitId, photo);
    final ids = postingUnitId == 'state'
        ? _leaders.where((l) => l.name == leader.name).map((l) => l.id).toList()
        : [leader.id];
    await Backend.setLeaderPhoto(ids, path);
    _leaders = [for (final l in _leaders) ids.contains(l.id) ? l.withPhoto(path) : l];
    notifyListeners();
  }

  /// The district secretary of [unitId], if known.
  PublicLeader? secretaryOf(String unitId) =>
      _leaders.where((l) => l.group == 'district' && l.unitId == unitId).firstOrNull;

  List<PublicDocument> get documents => _documents;
  List<PublicAlbum> get albums => _albums;

  /// What the public sees (hidden items left out).
  List<NewsPost> get publishedPosts => _posts.where((p) => p.isPublished).toList();
  List<GalleryPhoto> get publishedPhotos => _photos.where((p) => p.isPublished).toList();

  /// Programmes from today on, soonest first.
  List<PublicEvent> get upcomingEvents =>
      _events.where((e) => !e.isPast).toList()..sort((a, b) => a.startsAt.compareTo(b.startsAt));

  /// Programmes already held, latest first.
  List<PublicEvent> get pastEvents =>
      _events.where((e) => e.isPast).toList()..sort((a, b) => b.startsAt.compareTo(a.startsAt));

  PublicEvent? get nextEvent => upcomingEvents.where((e) => e.isPublished).firstOrNull;

  bool get isLoading => _loading;
  bool get hasLoaded => _loaded;

  /// The last load failed (and nothing is on screen yet).
  bool get failed => _failed;

  // --------------------------------------------------------- who can post

  /// Secretaries post for the committee they run.
  bool get canPost => OrgSession.instance.isSecretary;
  String get postingUnitId => OrgSession.instance.unitId;

  /// True when the signed-in secretary may edit this committee's items.
  bool canEdit(String? unitId) => canPost && unitId != null && unitId == postingUnitId;

  // ------------------------------------------------------------- loading

  bool _again = false;

  /// Loads everything again. A call made while a load runs (say, right
  /// after logging in) loads once more when it ends, so the result always
  /// matches who is signed in now.
  Future<void> load() {
    final running = _inFlight;
    if (running != null) {
      _again = true;
      return running;
    }
    return _inFlight = _load().whenComplete(() {
      _inFlight = null;
      if (_again) {
        _again = false;
        unawaited(load());
      }
    });
  }

  Future<void> _load() async {
    _loading = true;
    _failed = false;
    notifyListeners();
    try {
      final leaders = Backend.loadLeaders().catchError((Object error) {
        debugPrint('Could not load the leadership: $error');
        return _leaders;
      });
      final library = Backend.loadLibrary().catchError((Object error) {
        debugPrint('Could not load documents and albums: $error');
        return (_documents, _albums);
      });
      final (posts, events, photos) = await Backend.loadPublicContent();
      _posts = posts;
      _events = events;
      _photos = photos;
      _leaders = await leaders;
      final (docs, albums) = await library;
      _documents = docs;
      _albums = albums;
      _loaded = true;
    } catch (error) {
      debugPrint('Could not load public content: $error');
      _failed = true;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  // ------------------------------------------------------------- changes
  // The screen updates at once; the save runs in the background and, if
  // the server refuses, the saved version is loaded again.

  Future<void> savePost(NewsPost post, {PickedPhoto? photo}) async {
    var p = post;
    if (photo != null) {
      p = NewsPost(
        id: post.id,
        unitId: post.unitId,
        category: post.category,
        tag: post.tag,
        titleEn: post.titleEn,
        titleMl: post.titleMl,
        bodyEn: post.bodyEn,
        bodyMl: post.bodyMl,
        imagePath: await Backend.uploadPublicPhoto(postingUnitId, photo),
        linkUrl: post.linkUrl,
        publishedAt: post.publishedAt,
        isPublished: post.isPublished,
      );
    }
    _posts = [p, ..._posts.where((x) => x.id != p.id)]
      ..sort((a, b) => b.publishedAt.compareTo(a.publishedAt));
    notifyListeners();
    Backend.savePost(p);
  }

  void setPostPublished(NewsPost post, bool published) {
    final p = post.copyWith(isPublished: published);
    _posts = [for (final x in _posts) x.id == p.id ? p : x];
    notifyListeners();
    Backend.setPublished('news_posts', p.id, published);
  }

  void removePost(NewsPost post) {
    _posts = _posts.where((x) => x.id != post.id).toList();
    notifyListeners();
    Backend.removePublic('news_posts', post.id, imagePath: post.imagePath);
  }

  Future<void> saveEvent(PublicEvent event, {PickedPhoto? photo}) async {
    var e = event;
    if (photo != null) {
      e = PublicEvent(
        id: event.id,
        unitId: event.unitId,
        titleEn: event.titleEn,
        titleMl: event.titleMl,
        aboutEn: event.aboutEn,
        aboutMl: event.aboutMl,
        venueEn: event.venueEn,
        venueMl: event.venueMl,
        startsAt: event.startsAt,
        imagePath: await Backend.uploadPublicPhoto(postingUnitId, photo),
        isPublished: event.isPublished,
      );
    }
    _events = [e, ..._events.where((x) => x.id != e.id)];
    notifyListeners();
    Backend.saveEvent(e);
  }

  void removeEvent(PublicEvent event) {
    _events = _events.where((x) => x.id != event.id).toList();
    notifyListeners();
    Backend.removePublic('public_events', event.id, imagePath: event.imagePath);
  }

  /// Uploads [photos] and adds them to the gallery with one caption.
  Future<void> addPhotos(List<PickedPhoto> photos, {String caption = '', String captionMl = ''}) async {
    final added = <GalleryPhoto>[];
    for (final photo in photos) {
      final path = await Backend.uploadPublicPhoto(postingUnitId, photo);
      added.add(GalleryPhoto(
        id: Backend.newId(),
        unitId: postingUnitId,
        imagePath: path,
        captionEn: caption,
        captionMl: captionMl,
        publishedAt: DateTime.now(),
      ));
    }
    _photos = [...added, ..._photos];
    notifyListeners();
    for (final p in added) {
      Backend.savePhoto(p);
    }
  }

  void removePhoto(GalleryPhoto photo) {
    _photos = _photos.where((x) => x.id != photo.id).toList();
    notifyListeners();
    Backend.removePublic('gallery_photos', photo.id, imagePath: photo.imagePath);
  }
}

/// A news, programme or gallery photo: bundled with the app or loaded from
/// the public bucket. Shows [fallback] (the red emblem tile by default)
/// when there is no photo or it cannot load.
class PublicImage extends StatelessWidget {
  const PublicImage(
    this.path, {
    super.key,
    this.fit = BoxFit.cover,
    this.alignment = Alignment.center,
    this.cacheWidth,
    this.fallback,
  });

  final String? path;
  final BoxFit fit;
  final Alignment alignment;
  final int? cacheWidth;
  final Widget? fallback;

  @override
  Widget build(BuildContext context) {
    final p = path;
    final empty = fallback ?? const _RedTile();
    if (p == null || p.isEmpty) return empty;
    if (p.startsWith('assets/')) {
      return Image.asset(
        p,
        fit: fit,
        alignment: alignment,
        cacheWidth: cacheWidth,
        errorBuilder: (_, __, ___) => empty,
      );
    }
    return Image.network(
      Backend.publicPhotoUrl(p),
      fit: fit,
      alignment: alignment,
      cacheWidth: cacheWidth,
      // A soft shimmer while it loads, then the photo fades in.
      frameBuilder: (context, child, frame, sync) => sync
          ? child
          : AnimatedOpacity(
              opacity: frame == null ? 0 : 1,
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOut,
              child: child,
            ),
      loadingBuilder: (context, child, progress) => progress == null
          ? child
          : const Shimmer(child: SizedBox.expand(child: ColoredBox(color: Color(0xFFF1E6DC)))),
      errorBuilder: (_, __, ___) => empty,
    );
  }
}

class _RedTile extends StatelessWidget {
  const _RedTile();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFD51616), Color(0xFF7A0404)],
        ),
      ),
      child: Center(
        child: Opacity(
          opacity: 0.22,
          child: Image.asset('assets/images/cpim_emblem.png', width: 56),
        ),
      ),
    );
  }
}
