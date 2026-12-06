import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../backend/backend.dart';
import '../organisation/data/org_models.dart';
import '../organisation/data/org_repository.dart';
import '../organisation/data/org_session.dart';

/// A committee/branch group or a one-to-one chat, as shown in the chat list.
class ChatSummary {
  ChatSummary({
    required this.threadId,
    required this.unitId,
    required this.otherMemberId,
    required this.otherName,
    required this.lastBody,
    required this.lastHasImage,
    required this.lastDeleted,
    required this.lastSenderId,
    required this.lastAt,
    required this.unread,
  });

  final String threadId;

  /// Set for a committee or branch group.
  final String? unitId;

  /// Set for a one-to-one chat.
  final String? otherMemberId;
  final String? otherName;

  String? lastBody;
  bool lastHasImage;
  bool lastDeleted;
  String? lastSenderId;
  DateTime? lastAt;
  int unread;

  bool get isGroup => unitId != null;

  String get title {
    final unit = unitId;
    if (unit != null) {
      final repo = OrgRepository.instance;
      return repo.hasUnit(unit) ? repo.unit(unit).name : 'Group';
    }
    return otherName ?? 'Party member';
  }

  factory ChatSummary.fromRow(Map<String, dynamic> r) => ChatSummary(
        threadId: r['thread_id'] as String,
        unitId: r['unit_id'] as String?,
        otherMemberId: r['other_member_id'] as String?,
        otherName: r['other_name'] as String?,
        lastBody: r['last_body'] as String?,
        lastHasImage: r['last_has_image'] == true,
        lastDeleted: r['last_deleted'] == true,
        lastSenderId: r['last_sender_id'] as String?,
        lastAt: r['last_at'] == null ? null : DateTime.parse(r['last_at'] as String).toLocal(),
        unread: (r['unread'] as num?)?.toInt() ?? 0,
      );
}

enum MessageState { sending, sent, failed }

class ChatMessage {
  ChatMessage({
    required this.id,
    required this.threadId,
    required this.senderId,
    required this.body,
    required this.createdAt,
    this.imagePath,
    this.replyTo,
    this.deletedAt,
    this.state = MessageState.sent,
    this.localImage,
  });

  final String id;
  final String threadId;
  final String senderId;
  String body;
  String? imagePath;
  final String? replyTo;
  final DateTime createdAt;
  DateTime? deletedAt;
  MessageState state;

  /// The photo's bytes while it is still uploading, so it shows at once.
  Uint8List? localImage;

  bool get isDeleted => deletedAt != null;
  bool get hasImage => imagePath != null || localImage != null;

  factory ChatMessage.fromRow(Map<String, dynamic> r) => ChatMessage(
        id: r['id'] as String,
        threadId: r['thread_id'] as String,
        senderId: r['sender_id'] as String,
        body: r['body'] as String? ?? '',
        imagePath: r['image_path'] as String?,
        replyTo: r['reply_to'] as String?,
        createdAt: DateTime.parse(r['created_at'] as String).toLocal(),
        deletedAt:
            r['deleted_at'] == null ? null : DateTime.parse(r['deleted_at'] as String).toLocal(),
      );
}

/// The chat list, unread counts and live updates for the logged-in member.
/// [Backend] starts it after login and stops it on sign out.
class ChatService extends ChangeNotifier {
  ChatService._();

  static final ChatService instance = ChatService._();

  static const String photoBucket = 'chat-images';

  SupabaseClient get _db => Backend.db;

  List<ChatSummary> _chats = [];
  bool _loading = false;
  bool _loaded = false;
  RealtimeChannel? _channel;

  /// Open conversations listening for their own messages.
  final Map<String, ChatController> _open = {};

  List<ChatSummary> get chats => _chats;
  bool get loading => _loading;
  bool get loaded => _loaded;
  int get totalUnread => _chats.fold(0, (sum, c) => sum + c.unread);

  String? get _me => OrgSession.instance.memberId;

  void _changed() => notifyListeners();

  ChatSummary? summary(String threadId) =>
      _chats.where((c) => c.threadId == threadId).firstOrNull;

  Future<void> start() async {
    await refresh();
    _listen();
  }

  Future<void> stop() async {
    final channel = _channel;
    _channel = null;
    if (channel != null) await _db.removeChannel(channel);
    _chats = [];
    _loaded = false;
    _open.clear();
    _photoUrls.clear();
    notifyListeners();
  }

  Future<void> refresh() async {
    if (_me == null) return;
    _loading = true;
    notifyListeners();
    try {
      final rows = await _db.rpc('my_chats') as List<dynamic>;
      _chats = [for (final r in rows) ChatSummary.fromRow(Map<String, dynamic>.from(r as Map))];
      _sort();
      _loaded = true;
    } catch (error) {
      debugPrint('Chat: could not load chats: $error');
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  void _sort() {
    _chats.sort((a, b) {
      final at = a.lastAt, bt = b.lastAt;
      if (at == null && bt == null) {
        // Groups without messages: higher committees first.
        return _levelOf(a).compareTo(_levelOf(b));
      }
      if (at == null) return 1;
      if (bt == null) return -1;
      return bt.compareTo(at);
    });
  }

  int _levelOf(ChatSummary c) {
    final unit = c.unitId;
    final repo = OrgRepository.instance;
    if (unit == null || !repo.hasUnit(unit)) return 99;
    return repo.unit(unit).level.index;
  }

  /// One channel for everything: the database only sends rows of chats this
  /// member is in (the same rules as reading them).
  void _listen() {
    if (_channel != null || _me == null) return;
    _channel = _db
        .channel('chat-${_me!}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'chat_messages',
          callback: _onMessageChange,
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'chat_reads',
          callback: (payload) {
            final row = payload.newRecord;
            final thread = row['thread_id'] as String?;
            if (thread != null) _open[thread]?._onRead(row);
          },
        )
        .subscribe();
  }

  void _onMessageChange(PostgresChangePayload payload) {
    final row = payload.newRecord;
    if (row.isEmpty) return;
    final message = ChatMessage.fromRow(row);
    final open = _open[message.threadId];
    open?._onServerMessage(message);

    final chat = summary(message.threadId);
    if (chat == null) {
      // Someone started a new one-to-one chat with me.
      refresh();
      return;
    }
    if (payload.eventType == PostgresChangeEvent.insert) {
      chat
        ..lastBody = message.body
        ..lastHasImage = message.imagePath != null
        ..lastDeleted = false
        ..lastSenderId = message.senderId
        ..lastAt = message.createdAt;
      if (message.senderId != _me && open == null) chat.unread++;
      _sort();
    } else if (payload.eventType == PostgresChangeEvent.update && message.isDeleted) {
      if (chat.lastAt == message.createdAt) chat.lastDeleted = true;
    }
    notifyListeners();
  }

  /// Opens (or creates) the one-to-one chat with [memberId].
  Future<String> startDirectChat(String memberId) async {
    final id = await _db.rpc('start_direct_chat', params: {'other_member': memberId}) as String;
    if (summary(id) == null) await refresh();
    return id;
  }

  ChatController open(String threadId) =>
      _open.putIfAbsent(threadId, () => ChatController._(this, threadId));

  void _closed(ChatController controller) {
    if (identical(_open[controller.threadId], controller)) _open.remove(controller.threadId);
  }

  // ------------------------------------------------------------------ photos

  final Map<String, ({String url, DateTime expires})> _photoUrls = {};

  /// A short-lived link to a chat photo (the bucket is private).
  Future<String> photoUrl(String path) async {
    final cached = _photoUrls[path];
    if (cached != null && cached.expires.isAfter(DateTime.now())) return cached.url;
    final url = await _db.storage.from(photoBucket).createSignedUrl(path, 60 * 60);
    _photoUrls[path] = (url: url, expires: DateTime.now().add(const Duration(minutes: 55)));
    return url;
  }
}

/// One open conversation: its messages, sending, deleting and read status.
class ChatController extends ChangeNotifier {
  ChatController._(this._service, this.threadId);

  final ChatService _service;
  final String threadId;

  static const int _page = 40;

  /// Oldest first.
  final List<ChatMessage> messages = [];
  bool loading = true;
  bool hasOlder = true;
  bool _loadingOlder = false;

  /// Last time each member read this chat.
  final Map<String, DateTime> readUpTo = {};

  SupabaseClient get _db => Backend.db;
  String get me => OrgSession.instance.memberId ?? '';

  ChatSummary? get summary => _service.summary(threadId);

  /// Everyone in the chat apart from me (group: the unit's seat holders).
  List<String> get others {
    final chat = summary;
    if (chat == null) return const [];
    final unit = chat.unitId;
    if (unit != null) {
      final repo = OrgRepository.instance;
      if (!repo.hasUnit(unit)) return const [];
      return {for (final s in repo.unit(unit).seats) s.memberId}.where((id) => id != me).toList();
    }
    final other = chat.otherMemberId;
    return other == null ? const [] : [other];
  }

  ChatMessage? byId(String? id) =>
      id == null ? null : messages.where((m) => m.id == id).firstOrNull;

  Future<void> load() async {
    loading = true;
    notifyListeners();
    try {
      final rows = await _db
          .from('chat_messages')
          .select()
          .eq('thread_id', threadId)
          .order('created_at', ascending: false)
          .limit(_page);
      messages
        ..clear()
        ..addAll(rows.reversed.map(ChatMessage.fromRow));
      hasOlder = rows.length == _page;
      final reads = await _db
          .from('chat_reads')
          .select('member_id, last_read_at')
          .eq('thread_id', threadId);
      for (final r in reads) {
        _onRead(r, notify: false);
      }
    } catch (error) {
      debugPrint('Chat: could not load messages: $error');
    } finally {
      loading = false;
      notifyListeners();
    }
    markRead();
  }

  Future<void> loadOlder() async {
    if (_loadingOlder || !hasOlder || messages.isEmpty) return;
    _loadingOlder = true;
    try {
      final rows = await _db
          .from('chat_messages')
          .select()
          .eq('thread_id', threadId)
          .lt('created_at', messages.first.createdAt.toUtc().toIso8601String())
          .order('created_at', ascending: false)
          .limit(_page);
      messages.insertAll(0, rows.reversed.map(ChatMessage.fromRow));
      hasOlder = rows.length == _page;
      notifyListeners();
    } catch (error) {
      debugPrint('Chat: could not load older messages: $error');
    } finally {
      _loadingOlder = false;
    }
  }

  void _onServerMessage(ChatMessage incoming) {
    final i = messages.indexWhere((m) => m.id == incoming.id);
    if (i >= 0) {
      // My own message coming back, or someone deleting one.
      final existing = messages[i];
      existing
        ..body = incoming.body
        ..imagePath = incoming.imagePath ?? existing.imagePath
        ..deletedAt = incoming.deletedAt
        ..state = MessageState.sent;
      if (existing.imagePath != null) existing.localImage = null;
    } else {
      messages.add(incoming);
      messages.sort((a, b) => a.createdAt.compareTo(b.createdAt));
      if (incoming.senderId != me) markRead();
    }
    notifyListeners();
  }

  void _onRead(Map<String, dynamic> row, {bool notify = true}) {
    final member = row['member_id'] as String?;
    final at = row['last_read_at'] as String?;
    if (member == null || at == null) return;
    readUpTo[member] = DateTime.parse(at).toLocal();
    if (notify) notifyListeners();
  }

  Timer? _readTimer;

  /// Records that I have read up to now (at most once a second).
  void markRead() {
    final chat = summary;
    if (chat != null && chat.unread > 0) {
      chat.unread = 0;
      _service._changed();
    }
    _readTimer?.cancel();
    _readTimer = Timer(const Duration(milliseconds: 600), () async {
      if (me.isEmpty) return;
      try {
        await _db.from('chat_reads').upsert(
          {
            'thread_id': threadId,
            'member_id': me,
            'last_read_at': DateTime.now().toUtc().toIso8601String(),
          },
          onConflict: 'thread_id,member_id',
        );
      } catch (error) {
        debugPrint('Chat: could not mark as read: $error');
      }
    });
  }

  /// How many of the others have read [m] (for the ticks on my messages).
  ({int read, int total}) readCount(ChatMessage m) {
    final people = others;
    var read = 0;
    for (final id in people) {
      final at = readUpTo[id];
      if (at != null && !at.isBefore(m.createdAt)) read++;
    }
    return (read: read, total: people.length);
  }

  Future<void> sendText(String text, {String? replyTo}) async {
    final body = text.trim();
    if (body.isEmpty) return;
    await _send(ChatMessage(
      id: Backend.newId(),
      threadId: threadId,
      senderId: me,
      body: body,
      replyTo: replyTo,
      createdAt: DateTime.now(),
      state: MessageState.sending,
    ));
  }

  Future<void> sendPhoto(Uint8List bytes, String fileName, {String caption = '', String? replyTo}) async {
    final ext = fileName.toLowerCase().endsWith('.png') ? 'png' : 'jpg';
    final message = ChatMessage(
      id: Backend.newId(),
      threadId: threadId,
      senderId: me,
      body: caption.trim(),
      replyTo: replyTo,
      createdAt: DateTime.now(),
      state: MessageState.sending,
      localImage: bytes,
    );
    await _send(message, upload: (path: '$threadId/${message.id}.$ext', ext: ext));
  }

  Future<void> retry(ChatMessage m) async {
    if (m.state != MessageState.failed) return;
    m.state = MessageState.sending;
    notifyListeners();
    final bytes = m.localImage;
    await _send(
      m,
      add: false,
      upload: bytes == null || m.imagePath != null
          ? null
          : (path: '$threadId/${m.id}.jpg', ext: 'jpg'),
    );
  }

  Future<void> _send(
    ChatMessage m, {
    ({String path, String ext})? upload,
    bool add = true,
  }) async {
    if (add) {
      messages.add(m);
      notifyListeners();
    }
    try {
      if (upload != null) {
        await _db.storage.from(ChatService.photoBucket).uploadBinary(
              upload.path,
              m.localImage!,
              fileOptions: FileOptions(
                contentType: upload.ext == 'png' ? 'image/png' : 'image/jpeg',
                upsert: false,
              ),
            );
        m.imagePath = upload.path;
      }
      await _db.from('chat_messages').insert({
        'id': m.id,
        'thread_id': threadId,
        'sender_id': me,
        'body': m.body,
        'image_path': m.imagePath,
        'reply_to': m.replyTo,
      });
      m.state = MessageState.sent;
    } catch (error) {
      debugPrint('Chat: could not send: $error');
      m.state = MessageState.failed;
    }
    notifyListeners();
  }

  /// Deletes my message for everyone ("This message was deleted").
  Future<void> delete(ChatMessage m) async {
    if (m.senderId != me || m.isDeleted) return;
    final before = (body: m.body, image: m.imagePath);
    m
      ..deletedAt = DateTime.now()
      ..body = ''
      ..imagePath = null;
    notifyListeners();
    try {
      await _db.from('chat_messages').update({
        'deleted_at': DateTime.now().toUtc().toIso8601String(),
        'body': '',
        'image_path': null,
      }).eq('id', m.id);
    } catch (error) {
      debugPrint('Chat: could not delete: $error');
      m
        ..deletedAt = null
        ..body = before.body
        ..imagePath = before.image;
      notifyListeners();
      rethrow;
    }
  }

  void close() {
    _readTimer?.cancel();
    _service._closed(this);
  }

  /// Name to show for a sender.
  String nameOf(String memberId) {
    if (memberId == me) return 'You';
    final chat = summary;
    if (chat != null && chat.otherMemberId == memberId && chat.otherName != null) {
      return chat.otherName!;
    }
    return OrgRepository.instance.member(memberId).name;
  }

  Member memberOf(String memberId) {
    final chat = summary;
    if (chat != null && chat.otherMemberId == memberId && chat.otherName != null) {
      return Member(
        id: memberId,
        name: chat.otherName!,
        occupation: '',
        memberSince: 0,
        phoneSuffix: '••',
      );
    }
    return OrgRepository.instance.member(memberId);
  }
}
