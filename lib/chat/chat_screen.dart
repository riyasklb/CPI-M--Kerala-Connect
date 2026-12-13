
import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../l10n/l10n.dart';
import '../organisation/data/org_repository.dart';
import '../organisation/org_ui.dart';
import '../organisation/utils/org_format.dart';
import 'chat_list_screen.dart';
import 'chat_service.dart';
import '../backend/push_service.dart';

const Color _wallpaper = Color(0xFFF1E6E2);
const Color _myBubble = Color(0xFFFFE3DE);
const Color _readBlue = Color(0xFF1E88E5);

/// One chat, WhatsApp style: bubbles, date dividers, replies, photos,
/// read ticks and live updates.
class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.threadId});

  final String threadId;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  late final ChatController _chat = ChatService.instance.open(widget.threadId);
  final _input = TextEditingController();
  final _scroll = ScrollController();
  ChatMessage? _replyingTo;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    // No push banners for this chat while it is open.
    PushService.openChatThreadId = widget.threadId;
    _chat.load();
    _input.addListener(() {
      final has = _input.text.trim().isNotEmpty;
      if (has != _hasText) setState(() => _hasText = has);
    });
    _scroll.addListener(() {
      // The list is reversed: the top (older messages) is the far end.
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 300) {
        _chat.loadOlder();
      }
    });
  }

  @override
  void dispose() {
    if (PushService.openChatThreadId == widget.threadId) PushService.openChatThreadId = null;
    _chat.close();
    _chat.dispose();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _send() {
    final text = _input.text;
    if (text.trim().isEmpty) return;
    _chat.sendText(text, replyTo: _replyingTo?.id);
    _input.clear();
    setState(() => _replyingTo = null);
    _toBottom();
  }

  void _toBottom() {
    if (_scroll.hasClients) {
      _scroll.animateTo(0, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    }
  }

  Future<void> _pickPhoto() async {
    final source = await showOrgSheet<ImageSource>(
      context,
      OrgSheet(
        title: 'Send a photo',
        children: [
          ListTile(
            leading: const Icon(Icons.photo_library_rounded, color: OrgColors.brandRed),
            title: const Text('Photo library'),
            onTap: () => Navigator.of(context).pop(ImageSource.gallery),
          ),
          ListTile(
            leading: const Icon(Icons.photo_camera_rounded, color: OrgColors.brandRed),
            title: const Text('Camera'),
            onTap: () => Navigator.of(context).pop(ImageSource.camera),
          ),
        ],
      ),
    );
    if (source == null) return;
    XFile? file;
    try {
      // Resized and compressed on the phone: quicker to send, lighter to store.
      file = await ImagePicker().pickImage(source: source, maxWidth: 1600, imageQuality: 75);
    } catch (error) {
      debugPrint('Chat: photo picker failed: $error');
      if (mounted) showOrgSnack(context, 'Could not open the photos. Allow access in Settings.');
      return;
    }
    if (file == null || !mounted) return;
    final bytes = await file.readAsBytes();
    if (!mounted) return;
    final caption = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => _PhotoPreview(bytes: bytes)),
    );
    if (caption == null) return;
    _chat.sendPhoto(bytes, file.name, caption: caption, replyTo: _replyingTo?.id);
    setState(() => _replyingTo = null);
    _toBottom();
  }

  Future<void> _actions(ChatMessage m) async {
    if (m.isDeleted) return;
    final mine = m.senderId == _chat.me;
    final choice = await showOrgSheet<String>(
      context,
      OrgSheet(
        title: 'Message',
        children: [
          if (m.state == MessageState.failed)
            ListTile(
              leading: const Icon(Icons.refresh_rounded, color: OrgColors.brandRed),
              title: const Text('Try sending again'),
              onTap: () => Navigator.of(context).pop('retry'),
            ),
          if (m.state == MessageState.sent)
            ListTile(
              leading: const Icon(Icons.reply_rounded, color: OrgColors.brandRed),
              title: const Text('Reply'),
              onTap: () => Navigator.of(context).pop('reply'),
            ),
          if (m.body.isNotEmpty)
            ListTile(
              leading: const Icon(Icons.copy_rounded, color: OrgColors.brandRed),
              title: const Text('Copy text'),
              onTap: () => Navigator.of(context).pop('copy'),
            ),
          if (mine && m.state == MessageState.sent)
            ListTile(
              leading: const Icon(Icons.delete_outline_rounded, color: OrgColors.brandRed),
              title: const Text('Delete for everyone'),
              onTap: () => Navigator.of(context).pop('delete'),
            ),
        ],
      ),
    );
    if (!mounted) return;
    switch (choice) {
      case 'retry':
        _chat.retry(m);
      case 'reply':
        setState(() => _replyingTo = m);
      case 'copy':
        await Clipboard.setData(ClipboardData(text: m.body));
        if (mounted) showOrgSnack(context, 'Copied.');
      case 'delete':
        try {
          await _chat.delete(m);
        } catch (_) {
          if (mounted) showOrgSnack(context, 'Could not delete. Check your connection.');
        }
    }
  }

  void _showMembers() {
    final chat = _chat.summary;
    final unitId = chat?.unitId;
    final repo = OrgRepository.instance;
    if (unitId == null || !repo.hasUnit(unitId)) return;
    final unit = repo.unit(unitId);
    showOrgSheet<void>(
      context,
      OrgSheet(
        title: unit.name,
        subtitle: '${unit.seats.length} members',
        children: [
          for (final seat in unit.seats)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: InitialsAvatar(member: repo.member(seat.memberId), size: 38),
              title: Text(repo.member(seat.memberId).name),
              subtitle: Text(
                seat.role.labelAt(unit.level),
                style: const TextStyle(color: OrgColors.muted, fontSize: 12.5),
              ),
            ),
        ],
      ),
    );
  }

  String _subtitle(ChatSummary chat) {
    final repo = OrgRepository.instance;
    final unitId = chat.unitId;
    if (unitId != null) {
      return repo.hasUnit(unitId) ? '${repo.unit(unitId).seats.length} members' : '';
    }
    final other = chat.otherMemberId;
    if (other == null) return '';
    final seats = repo.seatsOf(other);
    if (seats.isEmpty) return 'Party member';
    final top = seats.first;
    return '${top.role.labelAt(top.unit.level)} · ${top.unit.name}';
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([_chat, ChatService.instance]),
      builder: (context, _) {
        final chat = _chat.summary;
        return Scaffold(
          backgroundColor: _wallpaper,
          appBar: AppBar(
            backgroundColor: OrgColors.deepRed,
            foregroundColor: Colors.white,
            surfaceTintColor: Colors.transparent,
            systemOverlayStyle: SystemUiOverlayStyle.light,
            titleSpacing: 0,
            // Container (not DecoratedBox) so the gradient fills the whole bar.
            flexibleSpace: Container(
              decoration: const BoxDecoration(gradient: OrgColors.header),
            ),
            title: chat == null
                ? const SizedBox.shrink()
                : InkWell(
                    onTap: chat.isGroup ? _showMembers : null,
                    child: Row(
                      children: [
                        ChatAvatar(chat: chat, size: 38),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                chat.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700),
                              ),
                              Text(
                                _subtitle(chat),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.white.withValues(alpha: 0.8),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
          body: Column(
            children: [
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    const RepaintBoundary(child: CustomPaint(painter: _WallpaperPainter())),
                    _messages(),
                  ],
                ),
              ),
              _composer(),
            ],
          ),
        );
      },
    );
  }

  Widget _messages() {
    if (_chat.loading && _chat.messages.isEmpty) {
      return const Center(child: CircularProgressIndicator(color: OrgColors.brandRed));
    }
    if (_chat.messages.isEmpty) {
      final group = _chat.summary?.isGroup ?? false;
      return Center(
        child: Container(
          margin: const EdgeInsets.all(32),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFFFFF6D9),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            group
                ? 'No messages yet. Say hello to the committee.'
                : 'No messages yet. Say hello.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xFF6B5B2E), fontSize: 13.5),
          ),
        ),
      );
    }

    // Oldest first with a date chip before each new day, then reversed so
    // the list starts at the newest message.
    final items = <Object>[];
    DateTime? day;
    for (final m in _chat.messages) {
      final d = dateOnly(m.createdAt);
      if (day == null || d != day) {
        items.add(d);
        day = d;
      }
      items.add(m);
    }
    final reversed = items.reversed.toList();
    final isGroup = _chat.summary?.isGroup ?? false;

    return ListView.builder(
      controller: _scroll,
      reverse: true,
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
      itemCount: reversed.length,
      itemBuilder: (context, i) {
        final item = reversed[i];
        if (item is DateTime) return _DateChip(day: item);
        final m = item as ChatMessage;
        // In groups, show the sender's name on the first of a run.
        final olderIndex = i + 1;
        final older = olderIndex < reversed.length ? reversed[olderIndex] : null;
        final firstOfRun = older is! ChatMessage || older.senderId != m.senderId;
        return _Bubble(
          key: ValueKey(m.id),
          message: m,
          chat: _chat,
          showSender: isGroup && firstOfRun && m.senderId != _chat.me,
          onLongPress: () => _actions(m),
          onSwipeReply: m.isDeleted || m.state != MessageState.sent
              ? null
              : () => setState(() => _replyingTo = m),
        );
      },
    );
  }

  Widget _composer() {
    final reply = _replyingTo;
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Container(
      color: _wallpaper,
      padding: EdgeInsets.fromLTRB(8, 6, 8, 8 + bottom),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 6, offset: const Offset(0, 2)),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (reply != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                      child: _ReplyQuote(
                        message: reply,
                        chat: _chat,
                        onClose: () => setState(() => _replyingTo = null),
                      ),
                    ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      IconButton(
                        tooltip: tr('Send a photo'),
                        onPressed: _pickPhoto,
                        icon: const Icon(Icons.photo_camera_outlined, color: OrgColors.muted),
                      ),
                      Expanded(
                        child: TextField(
                          controller: _input,
                          minLines: 1,
                          maxLines: 5,
                          maxLength: 4000,
                          textCapitalization: TextCapitalization.sentences,
                          keyboardType: TextInputType.multiline,
                          decoration: InputDecoration(
                            hintText: tr('Message'),
                            counterText: '',
                            border: InputBorder.none,
                            contentPadding: const EdgeInsets.symmetric(vertical: 13),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 6),
          SizedBox(
            width: 48,
            height: 48,
            child: FloatingActionButton(
              heroTag: null,
              elevation: 1,
              tooltip: tr('Send'),
              onPressed: _hasText ? _send : null,
              backgroundColor: _hasText ? OrgColors.brandRed : const Color(0xFFD9C9C6),
              foregroundColor: Colors.white,
              shape: const CircleBorder(),
              child: const Icon(Icons.send_rounded, size: 22),
            ),
          ),
        ],
      ),
    );
  }
}

class _DateChip extends StatelessWidget {
  const _DateChip({required this.day});

  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final n = daysFromToday(day);
    final label = n == 0 || n == -1 ? relativeDay(day) : formatDate(day);
    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 10),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.85),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          label,
          style: const TextStyle(color: OrgColors.muted, fontSize: 12, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}

/// Colour for a sender's name in groups, stable per person.
Color _nameColor(String name) {
  const palette = [
    Color(0xFFB80A0A),
    Color(0xFFCF5215),
    Color(0xFF9E2F6E),
    Color(0xFF2D6A8F),
    Color(0xFF3F7D3A),
    Color(0xFF6B4FA0),
    Color(0xFF8A6D00),
  ];
  final seed = name.codeUnits.fold<int>(0, (s, c) => s + c);
  return palette[seed % palette.length];
}

class _Bubble extends StatefulWidget {
  const _Bubble({
    super.key,
    required this.message,
    required this.chat,
    required this.showSender,
    required this.onLongPress,
    this.onSwipeReply,
  });

  final ChatMessage message;
  final ChatController chat;
  final bool showSender;
  final VoidCallback onLongPress;
  final VoidCallback? onSwipeReply;

  @override
  State<_Bubble> createState() => _BubbleState();
}

class _BubbleState extends State<_Bubble> {
  double _drag = 0;

  @override
  Widget build(BuildContext context) {
    final m = widget.message;
    final chat = widget.chat;
    final mine = m.senderId == chat.me;
    final reply = chat.byId(m.replyTo);
    final width = MediaQuery.sizeOf(context).width;

    Widget content;
    if (m.isDeleted) {
      content = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.block_rounded, size: 15, color: OrgColors.muted),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              mine ? 'You deleted this message' : 'This message was deleted',
              style: const TextStyle(color: OrgColors.muted, fontSize: 14, fontStyle: FontStyle.italic),
            ),
          ),
        ],
      );
    } else {
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (reply != null || m.replyTo != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: _ReplyQuote(message: reply, chat: chat, inBubble: true),
            ),
          if (m.hasImage)
            Padding(
              padding: EdgeInsets.only(bottom: m.body.isEmpty ? 0 : 6),
              child: _ChatPhoto(message: m),
            ),
          if (m.body.isNotEmpty)
            // Text.rich: never run what people wrote through the translator.
            Text.rich(
              TextSpan(text: m.body),
              style: const TextStyle(color: OrgColors.text, fontSize: 15, height: 1.35),
            ),
        ],
      );
    }

    final bubble = Container(
      constraints: BoxConstraints(maxWidth: width * 0.78),
      margin: EdgeInsets.only(
        top: widget.showSender ? 8 : 2,
        bottom: 2,
        left: mine ? 48 : 0,
        right: mine ? 0 : 48,
      ),
      padding: const EdgeInsets.fromLTRB(10, 7, 10, 6),
      decoration: BoxDecoration(
        color: mine ? _myBubble : Colors.white,
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(14),
          topRight: const Radius.circular(14),
          bottomLeft: Radius.circular(mine ? 14 : 4),
          bottomRight: Radius.circular(mine ? 4 : 14),
        ),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 3, offset: const Offset(0, 1)),
        ],
      ),
      // As wide as the widest line, so the time sits at the bottom right.
      child: IntrinsicWidth(
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.showSender)
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Text(
                chat.nameOf(m.senderId),
                style: TextStyle(
                  color: _nameColor(chat.nameOf(m.senderId)),
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          content,
          const SizedBox(height: 2),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Text(
                formatTime(m.createdAt),
                style: const TextStyle(color: OrgColors.muted, fontSize: 10.5),
              ),
              if (mine && !m.isDeleted) ...[
                const SizedBox(width: 4),
                _Ticks(message: m, chat: chat),
              ],
            ],
          ),
        ],
        ),
      ),
    );

    final row = Row(
      mainAxisAlignment: mine ? MainAxisAlignment.end : MainAxisAlignment.start,
      children: [Flexible(child: GestureDetector(onLongPress: widget.onLongPress, child: bubble))],
    );

    final swipe = widget.onSwipeReply;
    if (swipe == null) return row;
    // Swipe right to reply, as in WhatsApp.
    return GestureDetector(
      onHorizontalDragUpdate: (d) =>
          setState(() => _drag = (_drag + d.delta.dx).clamp(0.0, 70.0)),
      onHorizontalDragEnd: (_) {
        if (_drag > 50) {
          HapticFeedback.selectionClick();
          swipe();
        }
        setState(() => _drag = 0);
      },
      child: Stack(
        alignment: Alignment.centerLeft,
        children: [
          Opacity(
            opacity: (_drag / 50).clamp(0.0, 1.0),
            child: const Padding(
              padding: EdgeInsets.only(left: 4),
              child: Icon(Icons.reply_rounded, color: OrgColors.muted),
            ),
          ),
          Transform.translate(offset: Offset(_drag, 0), child: row),
        ],
      ),
    );
  }
}

class _Ticks extends StatelessWidget {
  const _Ticks({required this.message, required this.chat});

  final ChatMessage message;
  final ChatController chat;

  @override
  Widget build(BuildContext context) {
    switch (message.state) {
      case MessageState.sending:
        return const Icon(Icons.schedule_rounded, size: 14, color: OrgColors.muted);
      case MessageState.failed:
        return const Icon(Icons.error_outline_rounded, size: 15, color: OrgColors.brandRed);
      case MessageState.sent:
        final count = chat.readCount(message);
        if (count.total == 0 || count.read == 0) {
          return const Icon(Icons.done_rounded, size: 15, color: OrgColors.muted);
        }
        // Blue once everyone has read it; grey double tick when some have.
        return Icon(
          Icons.done_all_rounded,
          size: 15,
          color: count.read >= count.total ? _readBlue : OrgColors.muted,
        );
    }
  }
}

/// The quoted message above a reply (in the bubble or above the input).
class _ReplyQuote extends StatelessWidget {
  const _ReplyQuote({
    required this.message,
    required this.chat,
    this.onClose,
    this.inBubble = false,
  });

  final ChatMessage? message;
  final ChatController chat;
  final VoidCallback? onClose;
  final bool inBubble;

  @override
  Widget build(BuildContext context) {
    final m = message;
    final name = m == null ? '' : chat.nameOf(m.senderId);
    final color = m == null ? OrgColors.muted : _nameColor(name);
    final text = m == null
        ? tr('Earlier message')
        : m.isDeleted
            ? tr('This message was deleted')
            : m.body.isNotEmpty
                ? (m.hasImage ? '📷 ${m.body}' : m.body)
                : '📷 ${tr('Photo')}';
    return Container(
      decoration: BoxDecoration(
        color: inBubble ? Colors.black.withValues(alpha: 0.05) : OrgColors.background,
        borderRadius: BorderRadius.circular(8),
        border: Border(left: BorderSide(color: color, width: 4)),
      ),
      padding: const EdgeInsets.fromLTRB(8, 6, 4, 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (m != null)
                  Text(
                    name,
                    style: TextStyle(color: color, fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                Text.rich(
                  TextSpan(text: text),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: OrgColors.muted, fontSize: 13),
                ),
              ],
            ),
          ),
          if (onClose != null)
            IconButton(
              tooltip: tr('Cancel reply'),
              visualDensity: VisualDensity.compact,
              onPressed: onClose,
              icon: const Icon(Icons.close_rounded, size: 18, color: OrgColors.muted),
            ),
        ],
      ),
    );
  }
}

/// A photo in a message: the local copy while uploading, then the stored one.
class _ChatPhoto extends StatelessWidget {
  const _ChatPhoto({required this.message});

  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final local = message.localImage;
    final path = message.imagePath;
    Widget image;
    if (local != null) {
      image = Image.memory(local, fit: BoxFit.cover);
    } else if (path != null) {
      image = FutureBuilder<String>(
        future: ChatService.instance.photoUrl(path),
        builder: (context, snap) {
          final url = snap.data;
          if (url == null) return const _PhotoPlaceholder();
          return Image.network(
            url,
            fit: BoxFit.cover,
            loadingBuilder: (context, child, progress) =>
                progress == null ? child : const _PhotoPlaceholder(),
            errorBuilder: (_, __, ___) => const _PhotoPlaceholder(broken: true),
          );
        },
      );
    } else {
      return const SizedBox.shrink();
    }
    return GestureDetector(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => _PhotoViewer(message: message)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 320, minWidth: 200, maxWidth: 260),
          child: Stack(
            children: [
              image,
              if (message.state == MessageState.sending)
                const Positioned.fill(
                  child: ColoredBox(
                    color: Color(0x33000000),
                    child: Center(
                      child: SizedBox(
                        width: 28,
                        height: 28,
                        child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PhotoPlaceholder extends StatelessWidget {
  const _PhotoPlaceholder({this.broken = false});

  final bool broken;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 240,
      height: 180,
      color: const Color(0xFFE9DCD8),
      alignment: Alignment.center,
      child: broken
          ? const Icon(Icons.broken_image_outlined, color: OrgColors.muted)
          : const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2, color: OrgColors.brandRed),
            ),
    );
  }
}

/// Full-screen photo with pinch to zoom.
class _PhotoViewer extends StatelessWidget {
  const _PhotoViewer({required this.message});

  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final local = message.localImage;
    final path = message.imagePath;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white),
      body: Center(
        child: InteractiveViewer(
          maxScale: 5,
          child: local != null
              ? Image.memory(local)
              : path == null
                  ? const SizedBox.shrink()
                  : FutureBuilder<String>(
                      future: ChatService.instance.photoUrl(path),
                      builder: (context, snap) => snap.data == null
                          ? const CircularProgressIndicator(color: Colors.white)
                          : Image.network(snap.data!),
                    ),
        ),
      ),
    );
  }
}

/// Shows the chosen photo with a caption box before sending.
class _PhotoPreview extends StatefulWidget {
  const _PhotoPreview({required this.bytes});

  final Uint8List bytes;

  @override
  State<_PhotoPreview> createState() => _PhotoPreviewState();
}

class _PhotoPreviewState extends State<_PhotoPreview> {
  final _caption = TextEditingController();

  @override
  void dispose() {
    _caption.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white),
      body: Column(
        children: [
          Expanded(child: Center(child: Image.memory(widget.bytes))),
          Padding(
            padding: EdgeInsets.fromLTRB(10, 8, 10, 10 + bottom),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _caption,
                    style: const TextStyle(color: Colors.white),
                    maxLength: 1000,
                    decoration: InputDecoration(
                      hintText: tr('Add a caption'),
                      hintStyle: TextStyle(color: Colors.white.withValues(alpha: 0.6)),
                      counterText: '',
                      filled: true,
                      fillColor: Colors.white.withValues(alpha: 0.12),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide.none,
                      ),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FloatingActionButton(
                  heroTag: null,
                  tooltip: tr('Send'),
                  onPressed: () => Navigator.of(context).pop(_caption.text),
                  backgroundColor: OrgColors.brandRed,
                  foregroundColor: Colors.white,
                  shape: const CircleBorder(),
                  child: const Icon(Icons.send_rounded),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}


/// Faint repeating doodles behind the messages, like a chat wallpaper.
class _WallpaperPainter extends CustomPainter {
  const _WallpaperPainter();

  static const List<IconData> _icons = [
    Icons.star_rounded,
    Icons.flag_rounded,
    Icons.forum_rounded,
    Icons.campaign_rounded,
    Icons.groups_rounded,
    Icons.handshake_rounded,
    Icons.local_florist_rounded,
    Icons.menu_book_rounded,
  ];

  @override
  void paint(Canvas canvas, Size size) {
    const step = 62.0;
    var n = 0;
    for (var y = 18.0; y < size.height + step; y += step) {
      final shift = (y ~/ step).isOdd ? step / 2 : 0.0;
      for (var x = 14.0 + shift; x < size.width + step; x += step) {
        final icon = _icons[n++ % _icons.length];
        final painter = TextPainter(
          text: TextSpan(
            text: String.fromCharCode(icon.codePoint),
            style: TextStyle(
              fontFamily: icon.fontFamily,
              package: icon.fontPackage,
              fontSize: 22,
              color: OrgColors.deepRed.withValues(alpha: 0.055),
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        canvas.save();
        canvas.translate(x, y);
        canvas.rotate((n.isEven ? -1 : 1) * 0.22);
        painter.paint(canvas, Offset(-painter.width / 2, -painter.height / 2));
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(_WallpaperPainter oldDelegate) => false;
}
