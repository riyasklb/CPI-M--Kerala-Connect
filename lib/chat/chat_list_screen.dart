import 'package:flutter/material.dart' hide Text;

import '../l10n/l10n.dart';
import '../organisation/data/org_models.dart';
import '../organisation/data/org_repository.dart';
import '../organisation/data/org_session.dart';
import '../organisation/org_ui.dart';
import '../organisation/utils/org_format.dart';
import '../organisation/widgets/page_header.dart';
import 'chat_screen.dart';
import 'chat_service.dart';

/// "12:40 PM" today, "Yesterday", "Mon" this week, otherwise "5 Dec".
String chatTime(DateTime d) {
  final days = daysFromToday(d);
  if (days == 0) return formatTime(d);
  if (days == -1) return relativeDay(d);
  if (days > -7) return weekdayShort(d);
  return formatDayMonth(d);
}

/// Chats tab: the member's committee and branch groups and their one-to-one
/// chats, newest first, with unread counts.
class ChatListScreen extends StatefulWidget {
  const ChatListScreen({super.key});

  @override
  State<ChatListScreen> createState() => _ChatListScreenState();
}

class _ChatListScreenState extends State<ChatListScreen> {
  String _query = '';

  @override
  void initState() {
    super.initState();
    final chats = ChatService.instance;
    if (!chats.loaded && !chats.loading) chats.refresh();
  }

  Future<void> _newChat() async {
    final threadId = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const NewChatScreen()),
    );
    if (threadId != null && mounted) openChat(context, threadId);
  }

  @override
  Widget build(BuildContext context) {
    final service = ChatService.instance;
    return Scaffold(
      backgroundColor: OrgColors.background,
      floatingActionButton: Padding(
        padding: const EdgeInsets.only(bottom: 70),
        child: FloatingActionButton(
          heroTag: 'new-chat',
          tooltip: tr('New chat'),
          onPressed: _newChat,
          backgroundColor: OrgColors.brandRed,
          foregroundColor: Colors.white,
          child: const Icon(Icons.add_comment_rounded),
        ),
      ),
      body: ListenableBuilder(
        listenable: service,
        builder: (context, _) {
          final q = _query.trim().toLowerCase();
          final chats = service.chats
              .where((c) => q.isEmpty || tr(c.title).toLowerCase().contains(q) || c.title.toLowerCase().contains(q))
              .toList();
          final unread = service.totalUnread;
          return RefreshIndicator(
            color: OrgColors.brandRed,
            onRefresh: service.refresh,
            child: ListView(
              padding: const EdgeInsets.only(bottom: 130),
              children: [
                OrgPageHeader(
                  title: 'Chats',
                  subtitle: unread == 0
                      ? 'Your committee groups and messages'
                      : '$unread unread',
                  icon: Icons.forum_rounded,
                  bottom: TextField(
                    autocorrect: false,
                    enableSuggestions: false,
                    onChanged: (v) => setState(() => _query = v),
                    style: const TextStyle(color: Colors.white, fontSize: 14),
                    cursorColor: Colors.white,
                    decoration: InputDecoration(
                      hintText: tr('Search chats'),
                      hintStyle: TextStyle(color: Colors.white.withValues(alpha: 0.7)),
                      prefixIcon: Icon(Icons.search_rounded, color: Colors.white.withValues(alpha: 0.85)),
                      filled: true,
                      fillColor: Colors.white.withValues(alpha: 0.14),
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(vertical: 12),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
                if (!service.loaded && service.loading)
                  const Padding(
                    padding: EdgeInsets.only(top: 80),
                    child: SkeletonList(),
                  )
                else if (chats.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 40),
                    child: EmptyHint(
                      icon: Icons.forum_outlined,
                      message: q.isEmpty
                          ? 'No chats yet. Tap + to message someone.'
                          : 'No chats match your search.',
                    ),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                    child: Column(
                      children: [
                        for (final c in chats) _ChatRow(chat: c),
                      ],
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

void openChat(BuildContext context, String threadId) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => ChatScreen(threadId: threadId)),
  );
}

/// Avatar for a chat: the committee's level icon, or the person's initials.
class ChatAvatar extends StatelessWidget {
  const ChatAvatar({super.key, required this.chat, this.size = 50});

  final ChatSummary chat;
  final double size;

  @override
  Widget build(BuildContext context) {
    final unitId = chat.unitId;
    final repo = OrgRepository.instance;
    if (unitId != null && repo.hasUnit(unitId)) {
      final level = repo.unit(unitId).level;
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [level.color, Color.lerp(level.color, Colors.black, 0.35)!],
          ),
        ),
        child: Icon(level.icon, color: Colors.white, size: size * 0.46),
      );
    }
    return InitialsAvatar(
      member: Member(
        id: chat.otherMemberId ?? '',
        name: chat.otherName ?? 'Party member',
        occupation: '',
        memberSince: 0,
        phoneSuffix: '',
      ),
      size: size,
    );
  }
}

class _ChatRow extends StatelessWidget {
  const _ChatRow({required this.chat});

  final ChatSummary chat;

  String _preview() {
    final me = OrgSession.instance.memberId;
    final sender = chat.lastSenderId;
    if (chat.lastAt == null) {
      return chat.isGroup ? tr('No messages yet') : tr('Say hello');
    }
    String text;
    if (chat.lastDeleted) {
      text = tr('This message was deleted');
    } else if (chat.lastHasImage) {
      final caption = (chat.lastBody ?? '').trim();
      text = '📷 ${caption.isEmpty ? tr('Photo') : caption}';
    } else {
      text = chat.lastBody ?? '';
    }
    if (sender == me) return '${tr('You')}: $text';
    if (chat.isGroup && sender != null) {
      final name = tr(OrgRepository.instance.member(sender).name);
      return '$name: $text';
    }
    return text;
  }

  @override
  Widget build(BuildContext context) {
    final unread = chat.unread;
    final at = chat.lastAt;
    final repo = OrgRepository.instance;
    final unitId = chat.unitId;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => openChat(context, chat.threadId),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          child: Row(
            children: [
              ChatAvatar(chat: chat),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            chat.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: OrgColors.text,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (at != null)
                          Text(
                            chatTime(at),
                            style: TextStyle(
                              color: unread > 0 ? OrgColors.brandRed : OrgColors.muted,
                              fontSize: 11.5,
                              fontWeight: unread > 0 ? FontWeight.w700 : FontWeight.w500,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        if (unitId != null && repo.hasUnit(unitId)) ...[
                          Icon(Icons.groups_rounded, size: 14, color: OrgColors.muted.withValues(alpha: 0.8)),
                          const SizedBox(width: 4),
                        ],
                        Expanded(
                          // Text.rich: what people wrote is never run through
                          // the Malayalam translator.
                          child: Text.rich(
                            TextSpan(text: _preview()),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: unread > 0 ? OrgColors.text : OrgColors.muted,
                              fontSize: 13,
                              fontStyle: chat.lastDeleted ? FontStyle.italic : FontStyle.normal,
                              fontWeight: unread > 0 ? FontWeight.w600 : FontWeight.w400,
                            ),
                          ),
                        ),
                        if (unread > 0) ...[
                          const SizedBox(width: 8),
                          Container(
                            constraints: const BoxConstraints(minWidth: 22),
                            height: 22,
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: OrgColors.brandRed,
                              borderRadius: BorderRadius.circular(11),
                            ),
                            child: Text(
                              unread > 99 ? '99+' : '$unread',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Pick someone to message: everyone the member can see in the
/// organisation (their committee and the units below it, or their branch).
class NewChatScreen extends StatefulWidget {
  const NewChatScreen({super.key});

  @override
  State<NewChatScreen> createState() => _NewChatScreenState();
}

class _NewChatScreenState extends State<NewChatScreen> {
  String _query = '';
  String? _opening;

  Future<void> _start(Member m) async {
    if (_opening != null) return;
    setState(() => _opening = m.id);
    try {
      final id = await ChatService.instance.startDirectChat(m.id);
      if (mounted) Navigator.of(context).pop(id);
    } catch (error) {
      debugPrint('Chat: could not start chat: $error');
      if (mounted) {
        setState(() => _opening = null);
        showOrgSnack(context, 'Could not open the chat. Check your connection and try again.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final session = OrgSession.instance;
    final q = _query.trim().toLowerCase();
    final people = repo
        .membersWithin(session.unitId)
        .where((p) => p.member.id != session.memberId)
        .where((p) => q.isEmpty || p.member.name.toLowerCase().contains(q) || p.unit.name.toLowerCase().contains(q))
        .toList();
    return Scaffold(
      backgroundColor: OrgColors.background,
      appBar: AppBar(
        backgroundColor: OrgColors.background,
        surfaceTintColor: Colors.transparent,
        title: const Text('New chat', style: TextStyle(fontWeight: FontWeight.w600)),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              autofocus: false,
              onChanged: (v) => setState(() => _query = v),
              autocorrect: false,
              enableSuggestions: false,
              decoration: orgInput('Search by name or committee', icon: Icons.search_rounded),
            ),
          ),
          Expanded(
            child: people.isEmpty
                ? const EmptyHint(icon: Icons.person_search_rounded, message: 'No one matches your search.')
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(8, 0, 8, 24),
                    itemCount: people.length,
                    itemBuilder: (context, i) {
                      final p = people[i];
                      return ListTile(
                        onTap: () => _start(p.member),
                        leading: InitialsAvatar(member: p.member, size: 42),
                        title: Text(p.member.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text(
                          '${p.role.labelAt(p.unit.level)} · ${p.unit.name}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: OrgColors.muted, fontSize: 12.5),
                        ),
                        trailing: _opening == p.member.id
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(strokeWidth: 2, color: OrgColors.brandRed),
                              )
                            : const Icon(Icons.chat_bubble_outline_rounded, color: OrgColors.brandRed, size: 20),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
