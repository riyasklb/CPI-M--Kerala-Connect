import 'dart:async';

import 'package:flutter/foundation.dart';

import '../backend/backend.dart';
import '../organisation/data/org_session.dart';

/// One notification kept for the signed-in person (the last 30 days).
class AppNotification {
  AppNotification({
    required this.id,
    required this.kind,
    required this.title,
    required this.body,
    required this.data,
    required this.at,
    required this.read,
  });

  factory AppNotification.fromRow(Map<String, dynamic> r) => AppNotification(
        id: (r['id'] as num).toInt(),
        kind: '${r['kind'] ?? 'notice'}',
        title: '${r['title'] ?? ''}',
        body: '${r['body'] ?? ''}',
        data: r['data'] is Map ? Map<String, dynamic>.from(r['data'] as Map) : <String, dynamic>{},
        at: DateTime.parse('${r['created_at']}').toLocal(),
        read: r['is_read'] == true,
      );

  final int id;

  /// What it is about: meeting, task, circular, poll, media, study…
  final String kind;
  final String title;
  final String body;

  /// What tapping it opens (the same data as the phone notification).
  final Map<String, dynamic> data;
  final DateTime at;
  bool read;
}

/// The Notifications page and the bell's count: a copy of every phone
/// notification sent to this person, except chats.
class Notifications extends ChangeNotifier {
  Notifications._();

  static final Notifications instance = Notifications._();

  List<AppNotification> items = const [];
  bool loading = false;
  bool loaded = false;
  bool failed = false;

  int get unread => items.where((n) => !n.read).length;

  Future<void> load() async {
    if (loading || !Backend.hasSession || OrgSession.instance.isGuest) return;
    loading = true;
    notifyListeners();
    try {
      final rows = await Backend.db.rpc('my_notifications') as List;
      items = [for (final r in rows) AppNotification.fromRow(Map<String, dynamic>.from(r as Map))];
      loaded = true;
      failed = false;
    } catch (e) {
      debugPrint('notifications: $e');
      failed = !loaded;
    }
    loading = false;
    notifyListeners();
  }

  /// Read on this phone at once; the server follows.
  Future<void> markRead(AppNotification n) async {
    if (n.read) return;
    n.read = true;
    notifyListeners();
    await _mark({'p_ids': [n.id]});
  }

  Future<void> markAllRead() async {
    if (unread == 0) return;
    for (final n in items) {
      n.read = true;
    }
    notifyListeners();
    await _mark(const {});
  }

  /// A phone notification was tapped: the copies about the same thing are read.
  Future<void> markReadFor(Map<String, dynamic> data) async {
    final match = <String, dynamic>{
      for (final e in data.entries)
        if (e.key == 'type' || e.key.endsWith('_id')) e.key: e.value,
    };
    if (!match.containsKey('type') || match.length < 2) return;
    var changed = false;
    for (final n in items) {
      if (!n.read && match.entries.every((e) => '${n.data[e.key]}' == '${e.value}')) {
        n.read = true;
        changed = true;
      }
    }
    if (changed) notifyListeners();
    await _mark({'p_match': match});
  }

  Future<void> _mark(Map<String, dynamic> params) async {
    try {
      await Backend.db.rpc('mark_notifications_read', params: params);
    } catch (e) {
      debugPrint('notifications read: $e');
    }
  }

  void clear() {
    items = const [];
    loaded = false;
    failed = false;
    notifyListeners();
  }
}
