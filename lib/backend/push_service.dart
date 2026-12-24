import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:flutter/material.dart' show MaterialPageRoute, Navigator;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../chat/chat_screen.dart';
import '../geography/geo_repository.dart';
import '../geography/voters/life_events_screen.dart' show openLifeEvents;
import '../l10n/l10n.dart' show AppLanguage;
import '../media/media_area_screen.dart' show openMediaArea;
import '../media/media_feed_screen.dart' show openMediaFeed;
import '../mass_org/mass_org_campaigns.dart' show openCampaign;
import '../mass_org/mass_org_media.dart' show MoMedia, openMoAreaPosts, openMoMediaFeed;
import '../mass_org/mass_org_programmes.dart' show openProgramme;
import '../mass_org/mass_org_store.dart' show MassOrgStore;
import '../media/media_store.dart' show MediaStore;
import '../notifications/notifications_store.dart' show Notifications;
import '../organisation/widgets/member_sheet.dart';
import '../organisation/data/org_session.dart';
import '../organisation/data/org_repository.dart';
import '../organisation/org_routes.dart';
import '../organisation/screens/complaints_screen.dart' show openComplaints;
import '../organisation/screens/polls_screen.dart' show Polls, openPolls;
import '../organisation/widgets/task_sheet.dart' show showTaskSheet;
import '../organisation/widgets/top_toast.dart' show appNavigatorKey;
import '../study/study_assistant_screen.dart' show openStudyRequests;
import '../study/study_item_screen.dart' show openStudyItem;
import '../study/study_review_screen.dart' show openStudyReview;
import '../study/study_store.dart' show StudyStore;
import 'backend.dart';

/// Push notifications (Firebase Cloud Messaging).
///
/// How it fits together:
/// 1. After login, [register] asks Android for permission, gets this phone's
///    FCM token (its "address") and saves it in Supabase (`device_tokens`).
/// 2. When a circular is sent or a chat message arrives, the database calls
///    the `send-push` Edge Function, which works out who should hear about
///    it and asks FCM to deliver to their tokens.
/// 3. App closed or in the background: Android shows the notification itself.
///    App open: Android stays quiet, so [_onForeground] shows it.
/// 4. Tapping a notification opens the circular or chat it is about.
///
/// Android only for now. iOS also needs an APNs key and
/// GoogleService-Info.plist before it can be switched on.
class PushService {
  PushService._();
  static final PushService instance = PushService._();

  /// Must match `default_notification_channel_id` in AndroidManifest.xml.
  static const String channelId = 'cpim_updates';

  static const AndroidNotificationChannel _channel = AndroidNotificationChannel(
    channelId,
    'Party updates',
    description: 'Circulars, chat messages and posts to share',
    importance: Importance.high,
  );

  /// The chat thread on screen right now; its messages need no banner.
  static String? openChatThreadId;

  final FlutterLocalNotificationsPlugin _local = FlutterLocalNotificationsPlugin();

  bool _started = false;
  bool _homeReady = false;
  Map<String, dynamic>? _pendingOpen;
  String? _token;
  StreamSubscription<String>? _refreshSub;

  bool get _supported => !kIsWeb && Platform.isAndroid;

  /// Called once from main(), before runApp.
  Future<void> init() async {
    if (!_supported || _started) return;
    try {
      await Firebase.initializeApp();
      await _local.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_stat_cpim'),
        ),
        onDidReceiveNotificationResponse: (response) {
          final payload = response.payload;
          if (payload != null && payload.isNotEmpty) {
            _open(Map<String, dynamic>.from(jsonDecode(payload) as Map));
          }
        },
      );
      await _local
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(_channel);

      FirebaseMessaging.onMessage.listen(_onForeground);
      // Tapped while the app was in the background.
      FirebaseMessaging.onMessageOpenedApp.listen((m) => _open(m.data));
      // Tapped while the app was fully closed: it opened the app.
      final initial = await FirebaseMessaging.instance.getInitialMessage();
      if (initial != null) _open(initial.data);
      AppLanguage.instance.addListener(_languageChanged);
      // Tapped a banner we showed ourselves while the app was open, then closed.
      final launch = await _local.getNotificationAppLaunchDetails();
      final launchPayload = launch?.notificationResponse?.payload;
      if ((launch?.didNotificationLaunchApp ?? false) &&
          launchPayload != null &&
          launchPayload.isNotEmpty) {
        _open(Map<String, dynamic>.from(jsonDecode(launchPayload) as Map));
      }
      _started = true;
    } catch (error) {
      // The app works without pushes; never block opening it.
      debugPrint('Push notifications could not start: $error');
    }
  }

  /// After login: permission, token, save it for this member.
  Future<void> register() async {
    if (!_started) return;
    try {
      final settings = await FirebaseMessaging.instance.requestPermission();
      if (settings.authorizationStatus == AuthorizationStatus.denied) return;
      // getToken/onTokenRefresh are marked deprecated in firebase_messaging 17
      // in favour of the new register()/onRegistered ("direct send") API.
      // We keep classic FCM tokens: they work with the FCM HTTP v1 API that
      // send-push uses. Revisit when moving to direct send.
      // ignore: deprecated_member_use
      final token = await FirebaseMessaging.instance.getToken();
      if (token == null) return;
      await _save(token);
      await _refreshSub?.cancel();
      // ignore: deprecated_member_use
      _refreshSub = FirebaseMessaging.instance.onTokenRefresh.listen(_save);
      // Tapped a notification before logging in: open it now.
      if (_homeReady && _pendingOpen != null) homeReady(true);
    } catch (error) {
      debugPrint('Could not register for push: $error');
    }
  }

  Future<void> _save(String token) async {
    _token = token;
    final params = {'p_token': token, 'p_platform': 'android'};
    try {
      // The server words this phone's notifications in the app's language.
      await Backend.db.rpc('register_push_token', params: {
        ...params,
        'p_lang': AppLanguage.instance.lang.name,
      });
    } on PostgrestException catch (e) {
      // A database that does not know languages yet: English notifications.
      if (e.code != 'PGRST202') rethrow;
      await Backend.db.rpc('register_push_token', params: params);
    }
  }

  /// The member switched the app's language.
  void _languageChanged() {
    final token = _token;
    if (token == null) return;
    unawaited(_save(token).catchError((Object e) => debugPrint('Push language not saved: $e')));
  }

  /// Before logout: this phone should stop getting this member's pushes.
  Future<void> unregister() async {
    await _refreshSub?.cancel();
    _refreshSub = null;
    final token = _token;
    _token = null;
    if (!_started || token == null) return;
    try {
      await Backend.db.rpc('unregister_push_token', params: {'p_token': token});
    } catch (_) {
      // Offline: the server drops the token later, or the next login on
      // this phone takes it over.
    }
  }

  /// The member's home screen is showing: a tapped notification can open now.
  void homeReady(bool ready) {
    _homeReady = ready;
    if (ready && _pendingOpen != null) {
      final data = _pendingOpen!;
      _pendingOpen = null;
      // Let the splash-to-home fade finish first.
      Future<void>.delayed(const Duration(milliseconds: 700), () => _open(data));
    }
  }

  Future<void> _onForeground(RemoteMessage message) async {
    final data = message.data;
    final type = data['type'];
    // The bell's count and the Notifications page (chats are not kept there).
    if (type != 'chat') unawaited(Notifications.instance.load());
    // Circulars already get the in-app "new circular" toast.
    if (type == 'circular') return;
    if (type == 'chat' && data['thread_id'] == openChatThreadId) return;
    // A meeting called, moved or cancelled, or a member transferred in:
    // bring the calendar and lists up to date.
    if (type == 'meeting' || type == 'notice' || type == 'member' || type == 'task') {
      unawaited(Backend.refresh().catchError((_) {}));
    }
    if (type == 'poll') unawaited(Polls.instance.load());
    if (type == 'mo_programme' || type == 'mo_note' || type == 'mo_campaign' || type == 'mass_org') unawaited(MassOrgStore.instance.load());
    if (type == 'mo_post' || type == 'mo_post_removed') unawaited(MoMedia.instance.load());
    if (type == 'media' || type == 'media_admin' || type == 'media_removed') unawaited(MediaStore.instance.load(seen: false));
    // A secretary chose me for some branches: the Voters tab appears at once.
    if (type == 'voter_admin') unawaited(GeoRepository.instance.load().catchError((_) {}));
    if (type == 'study' || type == 'study_review' || type == 'study_admin') unawaited(StudyStore.party.load());
    if ((type == 'mo_study' || type == 'mo_study_review') && data['org_id'] is String) {
      unawaited(StudyStore.forOrg(data['org_id'] as String).load());
    }
    final n = message.notification;
    if (n == null) return;
    await _local.show(
      id: message.hashCode,
      title: n.title,
      body: n.body,
      payload: jsonEncode(data),
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          _channel.id,
          _channel.name,
          channelDescription: _channel.description,
          importance: Importance.high,
          priority: Priority.high,
          icon: 'ic_stat_cpim',
          // Chat messages from one thread stack in one place.
          tag: type == 'chat' ? data['thread_id'] as String? : null,
        ),
      ),
    );
  }

  /// Opens what a notification is about, from the Notifications page.
  void open(Map<String, dynamic> data) => _open(data);

  void _open(Map<String, dynamic> data) {
    final context = appNavigatorKey.currentContext;
    if (!_homeReady || context == null || OrgSession.instance.isGuest) {
      _pendingOpen = data; // opened when the home screen appears
      return;
    }
    if (data['type'] != 'chat') unawaited(Notifications.instance.markReadFor(data));
    switch (data['type']) {
      case 'mo_programme':
        final id = data['programme_id'] as String?;
        unawaited(MassOrgStore.instance.load().then((_) {
          final ctx = appNavigatorKey.currentContext;
          if (id != null && ctx != null && ctx.mounted) openProgramme(ctx, id);
        }));
      case 'mo_campaign':
        final id = data['campaign_id'] as String?;
        unawaited(MassOrgStore.instance.load().then((_) {
          final ctx = appNavigatorKey.currentContext;
          if (id != null && ctx != null && ctx.mounted) openCampaign(ctx, id);
        }));
      case 'mo_note':
        final id = data['programme_id'] as String?;
        unawaited(MassOrgStore.instance.load().then((_) {
          final ctx = appNavigatorKey.currentContext;
          if (id != null && ctx != null && ctx.mounted) openProgramme(ctx, id);
        }));
      case 'mass_org':
        unawaited(MassOrgStore.instance.load());
      case 'mo_post':
        final org = data['org_id'] as String?;
        unawaited(MoMedia.instance.load().then((_) {
          final ctx = appNavigatorKey.currentContext;
          if (ctx != null && ctx.mounted) openMoMediaFeed(ctx, org);
        }));
      case 'mo_post_removed':
        final org = data['org_id'] as String?;
        final ctx = appNavigatorKey.currentContext;
        if (org != null && ctx != null && ctx.mounted) openMoAreaPosts(ctx, org);
      case 'circular':
        final id = data['circular_id'] as String?;
        if (id != null) openCircular(context, id);
      case 'chat':
        final threadId = data['thread_id'] as String?;
        if (threadId != null && threadId != openChatThreadId) {
          Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => ChatScreen(threadId: threadId)),
          );
        }
      case 'meeting':
        final id = data['meeting_id'] as String?;
        if (id != null) unawaited(_openMeeting(id));
      case 'complaint':
        openComplaints(context);
      case 'task':
        final id = data['task_id'] as String?;
        if (id != null) unawaited(_openTask(id));
      case 'member':
        final id = data['member_id'] as String?;
        if (id != null) unawaited(_openMember(id));
      case 'notice':
        unawaited(Backend.refresh().catchError((_) {}));
      case 'poll':
        openPolls(context);
      case 'study':
      case 'study_review':
      case 'mo_study':
      case 'mo_study_review':
        final id = data['item_id'] as String?;
        final org = data['org_id'] as String?;
        final mo = (data['type'] as String).startsWith('mo_');
        if (mo && org == null) return;
        final store = mo ? StudyStore.forOrg(org!) : StudyStore.party;
        StudyStore.use(store);
        unawaited(store.load().then((_) {
          final ctx = appNavigatorKey.currentContext;
          if (ctx == null || !ctx.mounted) return;
          if (data['type'] == 'study_review' || data['type'] == 'mo_study_review') {
            openStudyReview(ctx);
          } else if (id != null) {
            openStudyItem(ctx, id);
          }
        }));
      case 'study_admin':
        unawaited(StudyStore.party.load());
      case 'study_request':
        StudyStore.use(StudyStore.party);
        openStudyRequests(context);
      case 'media':
        // A State post or a digest: straight to Today's posts, ready to share.
        unawaited(MediaStore.instance.load());
        openMediaFeed(context);
      case 'media_admin':
        unawaited(MediaStore.instance.load());
      case 'voter_events':
        openLifeEvents(context);
      case 'voter_admin':
        unawaited(GeoRepository.instance.load().catchError((_) {}));
      case 'media_removed':
        // A committee above removed your post: see your area's posts.
        unawaited(MediaStore.instance.load().then((_) {
          final ctx = appNavigatorKey.currentContext;
          if (ctx != null && ctx.mounted && MediaStore.instance.canPost) openMediaArea(ctx);
        }));
    }
  }

  /// A member transferred into the secretary's branch.
  Future<void> _openMember(String id) async {
    try {
      await Backend.refresh();
    } catch (_) {}
    final context = appNavigatorKey.currentContext;
    if (context != null && context.mounted && OrgRepository.instance.hasMember(id)) {
      unawaited(showMemberSheet(context, id));
    }
  }

  /// A reminder may be for a meeting called after the app last loaded.
  Future<void> _openMeeting(String id) async {
    final repo = OrgRepository.instance;
    if (!repo.hasMeeting(id)) {
      try {
        await Backend.refresh();
      } catch (_) {}
    }
    final context = appNavigatorKey.currentContext;
    if (context != null && context.mounted && repo.hasMeeting(id)) openMeeting(context, id);
  }

  Future<void> _openTask(String id) async {
    final repo = OrgRepository.instance;
    if (!repo.actionsAll.any((a) => a.id == id)) {
      try {
        await Backend.refresh();
      } catch (_) {}
    }
    final context = appNavigatorKey.currentContext;
    if (context != null && context.mounted && repo.actionsAll.any((a) => a.id == id)) {
      await showTaskSheet(context, id);
    }
  }
}
