import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FunctionException, PostgrestException;

import '../backend/backend.dart';
import '../home/party_style.dart';
import '../home/visitor/visitor_widgets.dart' show openLink;
import '../l10n/l10n.dart';
import '../organisation/data/org_session.dart';
import '../organisation/utils/org_format.dart' show formatDate;
import '../organisation/widgets/top_toast.dart';
import 'study_item_screen.dart';
import 'study_reader_screen.dart';
import 'study_section_screen.dart' show studyAppBar, StudyTab;
import 'study_store.dart';
import 'study_widgets.dart';

void openStudyAssistant(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const StudyAssistantScreen()));

void openStudyRequests(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const StudyRequestsScreen()));

const _green = Color(0xFF1F7A4D);
const _amber = Color(0xFF9A5B00);
const _slate = Color(0xFF4A5578);
const _langPref = 'study_answer_language';

/// The languages an answer can come in.
const _languages = [
  ('auto', 'Same as my question'),
  ('ml', 'മലയാളം'),
  ('en', 'English'),
];

/// One question and what the assistant said.
class StudyAnswer {
  StudyAnswer({
    required this.question,
    this.id,
    this.mode = 'pending',
    this.answer = '',
    this.sources = const [],
    this.queries = const [],
    this.feedback,
  });

  final String question;
  String? id;
  String mode; // pending, library, web, ai, not_found, error
  String answer;
  List<Map<String, dynamic>> sources;
  List<String> queries;
  int? feedback;
  bool requested = false;

  /// Just arrived: shown word by word once.
  bool fresh = false;

  bool get answered => mode == 'library' || mode == 'web' || mode == 'ai';

  factory StudyAnswer.fromRow(Map<String, dynamic> r) => StudyAnswer(
        id: r['id'] as String?,
        question: '${r['question'] ?? ''}',
        mode: '${r['mode'] ?? 'not_found'}',
        answer: '${r['answer'] ?? ''}',
        sources: [for (final s in (r['sources'] as List? ?? const [])) Map<String, dynamic>.from(s as Map)],
        queries: [for (final q in (r['search_queries'] as List? ?? const [])) '$q'],
        feedback: (r['feedback'] as num?)?.toInt(),
      );
}

/// One conversation with the assistant.
class StudyChat {
  StudyChat({required this.id, required this.title, required this.updatedAt});

  final String id;
  String title;
  DateTime updatedAt;

  factory StudyChat.fromRow(Map<String, dynamic> r) => StudyChat(
        id: '${r['id']}',
        title: '${r['title'] ?? ''}',
        updatedAt: DateTime.tryParse('${r['updated_at']}')?.toLocal() ?? DateTime.now(),
      );
}

/// The study assistant (concept note flow 8, with the 14 Dec change), as a
/// chat: it answers from the party library first, with the document and page;
/// when the library has nothing it researches the web, shown separately and
/// clearly marked as not party-approved. Chats are kept, can be renamed and
/// deleted, and follow-up questions are read with the chat so far.
class StudyAssistantScreen extends StatefulWidget {
  const StudyAssistantScreen({super.key});

  @override
  State<StudyAssistantScreen> createState() => _StudyAssistantScreenState();
}

class _StudyAssistantScreenState extends State<StudyAssistantScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _scaffold = GlobalKey<ScaffoldState>();
  final _answers = <StudyAnswer>[];
  List<StudyChat> _chats = [];
  bool _chatsLoaded = false;
  String? _chatId;
  String _title = '';
  String _lang = 'auto';
  bool _busy = false;
  bool _opening = false;

  static const _examples = [
    'Who was P. Krishna Pillai?',
    '1957-ലെ സർക്കാർ കൊണ്ടുവന്ന പ്രധാന നിയമങ്ങൾ ഏതൊക്കെ?',
    'പിണറായി സമ്മേളനം എന്തായിരുന്നു?',
    'What does the 24th Congress say about strengthening branches?',
  ];

  @override
  void initState() {
    super.initState();
    _input.addListener(() => setState(() {}));
    _loadChats();
    _loadLanguage();
    if (!StudyStore.instance.loaded) StudyStore.instance.load();
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------- data

  Future<void> _loadLanguage() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_langPref);
      if (saved != null && _languages.any((l) => l.$1 == saved) && mounted) setState(() => _lang = saved);
    } catch (_) {}
  }

  Future<void> _setLanguage(String lang) async {
    setState(() => _lang = lang);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_langPref, lang);
    } catch (_) {}
  }

  Future<void> _loadChats() async {
    try {
      final rows = await Backend.db
          .from('study_chats')
          .select('id, title, updated_at')
          .order('updated_at', ascending: false)
          .limit(100);
      _chats = [for (final r in rows as List) StudyChat.fromRow(Map<String, dynamic>.from(r as Map))];
    } catch (_) {}
    if (mounted) setState(() => _chatsLoaded = true);
  }

  Future<void> _openChat(StudyChat c) async {
    setState(() {
      _chatId = c.id;
      _title = c.title;
      _answers.clear();
      _opening = true;
    });
    try {
      final rows = await Backend.db
          .from('study_questions')
          .select('id, question, mode, answer, sources, search_queries, feedback, created_at')
          .eq('chat_id', c.id)
          .order('created_at')
          .limit(200);
      if (_chatId != c.id) return;
      _answers
        ..clear()
        ..addAll([for (final r in rows as List) StudyAnswer.fromRow(Map<String, dynamic>.from(r as Map))]);
    } catch (_) {
      showTopToast('Check the internet connection and try again.', title: 'Could not open the chat', kind: ToastKind.error);
    }
    if (!mounted) return;
    setState(() => _opening = false);
    _toEnd(jump: true);
  }

  void _newChat() {
    setState(() {
      _chatId = null;
      _title = '';
      _answers.clear();
      _opening = false;
    });
  }

  /// Keeps the newest words in view while an answer appears, unless the
  /// member has scrolled up to read something else.
  void _follow() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      final p = _scroll.position;
      if (p.maxScrollExtent - p.pixels < 160) p.jumpTo(p.maxScrollExtent);
    });
  }

  void _toEnd({bool jump = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      final end = _scroll.position.maxScrollExtent;
      jump
          ? _scroll.jumpTo(end)
          : _scroll.animateTo(end, duration: const Duration(milliseconds: 280), curve: Curves.easeOut);
    });
  }

  Future<void> _ask([String? text]) async {
    final q = (text ?? _input.text).trim();
    if (q.length < 2 || _busy) return;
    FocusScope.of(context).unfocus();
    final a = StudyAnswer(question: q);
    final chatAtStart = _chatId;
    setState(() {
      _busy = true;
      _answers.add(a);
      _input.clear();
    });
    _toEnd();
    try {
      final res = await Backend.db.functions.invoke('study-ask', body: {
        'question': q,
        'language': _lang,
        if (chatAtStart != null) 'chat_id': chatAtStart,
      });
      final data = Map<String, dynamic>.from(res.data as Map);
      final done = StudyAnswer.fromRow({...data, 'question': q});
      a
        ..id = done.id
        ..mode = done.mode
        ..answer = done.answer
        ..sources = done.sources
        ..queries = done.queries
        ..fresh = done.answered;
      final chatId = data['chat_id'] as String?;
      if (chatId != null) {
        final now = DateTime.now();
        final existing = _chats.where((c) => c.id == chatId).firstOrNull;
        final chat = existing ?? StudyChat(id: chatId, title: '${data['chat_title'] ?? q}', updatedAt: now);
        chat.updatedAt = now;
        _chats
          ..remove(chat)
          ..insert(0, chat);
        // Still on the chat this question was asked in (a new chat gets its id and name now).
        if (_answers.contains(a) && _chatId == chatAtStart) {
          _chatId = chatId;
          _title = chat.title;
        }
      }
    } on FunctionException catch (e) {
      final d = e.details;
      a
        ..mode = 'error'
        ..answer = d is Map && d['error'] != null ? '${d['error']}' : tr('Something went wrong. Please try again.');
    } catch (_) {
      a
        ..mode = 'error'
        ..answer = tr('Check the internet connection and try again.');
    }
    if (!mounted) return;
    setState(() => _busy = false);
    _toEnd();
  }

  Future<void> _feedback(StudyAnswer a, int value) async {
    if (a.id == null) return;
    final next = a.feedback == value ? null : value;
    setState(() => a.feedback = next);
    try {
      await Backend.db.rpc('study_question_feedback', params: {'p_id': a.id, 'p_value': next});
    } catch (_) {}
  }

  Future<void> _request(StudyAnswer a) async {
    try {
      await Backend.db.rpc('request_study_material', params: {'p_topic': a.question, 'p_question': a.id});
      setState(() => a.requested = true);
      showTopToast('Your committee secretary will see this request.', title: 'Request sent', kind: ToastKind.success);
    } on PostgrestException catch (e) {
      showTopToast(e.message, title: 'Not sent', kind: ToastKind.error);
    } catch (_) {
      showTopToast('Check the internet connection and try again.', title: 'Not sent', kind: ToastKind.error);
    }
  }

  Future<void> _copy(StudyAnswer a) async {
    final text = a.answer
        .replaceAll(RegExp(r'\s?\[\d+\]'), '')
        .replaceAll('**', '')
        .replaceAll(RegExp(r'^#{1,6}\s+', multiLine: true), '')
        .trim();
    await Clipboard.setData(ClipboardData(text: text));
    showTopToast('Copied.', kind: ToastKind.success);
  }

  Future<void> _openSource(Map<String, dynamic> s) async {
    if (s['type'] == 'web') {
      final url = '${s['url'] ?? ''}';
      if (url.isNotEmpty) await openLink(context, url);
      return;
    }
    final store = StudyStore.instance;
    final id = '${s['item_id']}';
    final item = store.byId(id);
    final page = (s['page'] as num?)?.toInt();
    if (item != null && item.hasFile && page != null && page > 0) {
      await openStudyReader(context, item, page: page);
    } else {
      openStudyItem(context, id);
    }
  }

  Future<void> _rename(StudyChat c) async {
    final ctrl = TextEditingController(text: c.title);
    final title = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Pal.paper,
        title: Text('Rename chat', style: Pal.serif(size: 20, weight: FontWeight.w500)),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLength: 120,
          textInputAction: TextInputAction.done,
          onSubmitted: (v) => Navigator.pop(ctx, v),
          decoration: const InputDecoration(counterText: ''),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), style: TextButton.styleFrom(foregroundColor: Pal.muted), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            style: TextButton.styleFrom(foregroundColor: StudyTone.oxblood),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    final t = title?.trim() ?? '';
    if (t.isEmpty || t == c.title) return;
    try {
      await Backend.db.rpc('rename_study_chat', params: {'p_id': c.id, 'p_title': t});
      setState(() {
        c.title = t;
        if (_chatId == c.id) _title = t;
      });
    } on PostgrestException catch (e) {
      showTopToast(e.message, title: 'Not renamed', kind: ToastKind.error);
    } catch (_) {
      showTopToast('Check the internet connection and try again.', title: 'Not renamed', kind: ToastKind.error);
    }
  }

  Future<bool> _confirmDelete({required bool all}) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Pal.paper,
        title: Text(all ? 'Delete all chats?' : 'Delete this chat?', style: Pal.serif(size: 20, weight: FontWeight.w500)),
        content: const Text(
          'It is removed from your chats. The State study team keeps the questions in its question log.',
          style: TextStyle(color: Pal.inkSoft, fontSize: 14, height: 1.45),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), style: TextButton.styleFrom(foregroundColor: Pal.muted), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: StudyTone.oxbloodSoft),
            child: Text(all ? 'Delete all' : 'Delete'),
          ),
        ],
      ),
    );
    return ok ?? false;
  }

  Future<void> _delete(StudyChat c) async {
    if (!await _confirmDelete(all: false)) return;
    try {
      await Backend.db.rpc('delete_study_chat', params: {'p_id': c.id});
      setState(() => _chats.remove(c));
      if (_chatId == c.id) _newChat();
      showTopToast('Chat deleted.', kind: ToastKind.success);
    } on PostgrestException catch (e) {
      showTopToast(e.message, title: 'Not deleted', kind: ToastKind.error);
    } catch (_) {
      showTopToast('Check the internet connection and try again.', title: 'Not deleted', kind: ToastKind.error);
    }
  }

  Future<void> _deleteAll() async {
    if (!await _confirmDelete(all: true)) return;
    try {
      await Backend.db.rpc('delete_all_study_chats');
      setState(() => _chats = []);
      _newChat();
      if (mounted) Navigator.of(context).maybePop(); // closes the chats panel
      showTopToast('All chats deleted.', kind: ToastKind.success);
    } on PostgrestException catch (e) {
      showTopToast(e.message, title: 'Not deleted', kind: ToastKind.error);
    } catch (_) {
      showTopToast('Check the internet connection and try again.', title: 'Not deleted', kind: ToastKind.error);
    }
  }

  Future<void> _pickLanguage() async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Pal.paper,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 18, 8, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: Text('Answer in', style: Pal.serif(size: 20, weight: FontWeight.w500)),
              ),
              for (final (code, label) in _languages)
                ListTile(
                  onTap: () => Navigator.pop(ctx, code),
                  title: code == 'auto'
                      ? Text(label, style: const TextStyle(fontSize: 15.5, color: Pal.ink))
                      : m.Text(label, style: const TextStyle(fontSize: 15.5, color: Pal.ink)),
                  subtitle: code == 'auto'
                      ? const Text('A Malayalam or Manglish question gets a Malayalam answer',
                          style: TextStyle(fontSize: 12.5, color: Pal.muted))
                      : null,
                  trailing: _lang == code ? const Icon(Icons.check_rounded, color: StudyTone.oxblood) : null,
                ),
            ],
          ),
        ),
      ),
    );
    if (picked != null) _setLanguage(picked);
  }

  // ---------------------------------------------------------------- view

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: _scaffold,
      backgroundColor: Pal.page,
      endDrawer: _ChatsPanel(
        chats: _chats,
        loaded: _chatsLoaded,
        currentId: _chatId,
        onNew: () {
          Navigator.of(context).pop();
          _newChat();
        },
        onOpen: (c) {
          Navigator.of(context).pop();
          if (c.id != _chatId) _openChat(c);
        },
        onRename: _rename,
        onDelete: _delete,
        onDeleteAll: _deleteAll,
      ),
      appBar: studyAppBar(
        context,
        title: GestureDetector(
          onTap: _chatId == null ? null : () => _rename(_chats.firstWhere((c) => c.id == _chatId, orElse: () => StudyChat(id: _chatId!, title: _title, updatedAt: DateTime.now()))),
          child: _title.isEmpty
              ? Text('Study assistant', style: Pal.serif(size: 18, weight: FontWeight.w500))
              : m.Text(_title, maxLines: 1, overflow: TextOverflow.ellipsis, style: Pal.serif(size: 17, weight: FontWeight.w500)),
        ),
        actions: [
          IconButton(
            tooltip: tr('New chat'),
            onPressed: _answers.isEmpty && _chatId == null ? null : _newChat,
            icon: const Icon(Icons.edit_square, size: 21),
          ),
          IconButton(
            tooltip: tr('Chats'),
            onPressed: () => _scaffold.currentState?.openEndDrawer(),
            icon: const Icon(Icons.forum_outlined, size: 22),
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: AppLanguage.instance,
        builder: (context, _) => Column(
          children: [
            const SizedBox(height: 1, width: double.infinity, child: ColoredBox(color: StudyTone.rule)),
            Expanded(
              child: _opening
                  ? const Center(child: CircularProgressIndicator(color: StudyTone.oxblood, strokeWidth: 2))
                  : _answers.isEmpty
                      ? _Welcome(examples: _examples, onAsk: _ask)
                      : ListView.builder(
                          controller: _scroll,
                          padding: const EdgeInsets.fromLTRB(16, 18, 16, 20),
                          itemCount: _answers.length,
                          itemBuilder: (context, k) {
                            final a = _answers[k];
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 26),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _UserBubble(text: a.question),
                                  const SizedBox(height: 14),
                                  _AssistantMessage(
                                    answer: a,
                                    onSource: _openSource,
                                    onFeedback: (v) => _feedback(a, v),
                                    onRequest: () => _request(a),
                                    onCopy: () => _copy(a),
                                    onGrow: _follow,
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
            ),
            _Composer(
              controller: _input,
              busy: _busy,
              language: _languages.firstWhere((l) => l.$1 == _lang),
              onLanguage: _pickLanguage,
              onSend: () => _ask(),
            ),
          ],
        ),
      ),
    );
  }
}

/// The party emblem in gold on oxblood: the assistant's face.
class StudyAssistantAvatar extends StatelessWidget {
  const StudyAssistantAvatar({super.key, this.size = 30, this.ring = false});

  final double size;
  final bool ring;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: StudyTone.oxblood,
        shape: BoxShape.circle,
        border: ring ? Border.all(color: StudyTone.foil, width: 1.2) : null,
        boxShadow: ring
            ? [BoxShadow(color: StudyTone.oxblood.withValues(alpha: 0.25), blurRadius: 18, offset: const Offset(0, 8))]
            : null,
      ),
      child: PartyEmblem(size: size * 0.54, color: StudyTone.foilLight),
    );
  }
}

/// A new chat: the assistant's emblem, one line on how it answers, and a few
/// questions to start with.
class _Welcome extends StatelessWidget {
  const _Welcome({required this.examples, required this.onAsk});

  final List<String> examples;
  final void Function(String) onAsk;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 36, 24, 20),
      children: [
        const Center(child: StudyAssistantAvatar(size: 64, ring: true)),
        const SizedBox(height: 20),
        Text('What would you like to learn?',
            textAlign: TextAlign.center, style: Pal.serif(size: 25, weight: FontWeight.w500, height: 1.2)),
        const SizedBox(height: 10),
        const Text('Answers come from approved party documents first, with the document and page.',
            textAlign: TextAlign.center, style: TextStyle(color: Pal.inkSoft, fontSize: 13.5, height: 1.5)),
        const SizedBox(height: 6),
        const Text('If the library has nothing, the AI searches the internet. Not party-approved — check the sources.',
            textAlign: TextAlign.center, style: TextStyle(color: Pal.muted, fontSize: 12.5, height: 1.5)),
        const SizedBox(height: 28),
        for (final e in examples)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Material(
              color: Pal.paper,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: const BorderSide(color: StudyTone.rule),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => onAsk(e),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
                  child: Row(children: [
                    Expanded(child: m.Text(e, style: const TextStyle(color: Pal.ink, fontSize: 14, height: 1.35))),
                    const SizedBox(width: 8),
                    const Icon(Icons.north_east_rounded, size: 16, color: StudyTone.foil),
                  ]),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _UserBubble extends StatelessWidget {
  const _UserBubble({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerRight,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.78),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          decoration: const BoxDecoration(
            color: StudyTone.oxblood,
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(20),
              topRight: Radius.circular(20),
              bottomLeft: Radius.circular(20),
              bottomRight: Radius.circular(6),
            ),
          ),
          child: SelectableText(text, style: const TextStyle(color: Colors.white, fontSize: 15, height: 1.45)),
        ),
      ),
    );
  }
}

/// The assistant's reply: its emblem, where the answer came from, the answer
/// with numbered sources, and copy, helpful / not helpful, and request.
class _AssistantMessage extends StatefulWidget {
  const _AssistantMessage({
    required this.answer,
    required this.onSource,
    required this.onFeedback,
    required this.onRequest,
    required this.onCopy,
    required this.onGrow,
  });

  final StudyAnswer answer;
  final void Function(Map<String, dynamic>) onSource;
  final void Function(int) onFeedback;
  final VoidCallback onRequest;
  final VoidCallback onCopy;
  final VoidCallback onGrow;

  @override
  State<_AssistantMessage> createState() => _AssistantMessageState();
}

class _AssistantMessageState extends State<_AssistantMessage> with SingleTickerProviderStateMixin {
  AnimationController? _reveal;

  @override
  void initState() {
    super.initState();
    _maybeReveal();
  }

  @override
  void didUpdateWidget(covariant _AssistantMessage old) {
    super.didUpdateWidget(old);
    _maybeReveal();
  }

  /// A new answer appears word by word, like a chat assistant writing it.
  void _maybeReveal() {
    final a = widget.answer;
    if (!a.fresh || _reveal != null) return;
    a.fresh = false;
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return;
    final ms = (a.answer.length * 9).clamp(500, 3200);
    _reveal = AnimationController(vsync: this, duration: Duration(milliseconds: ms))
      ..addListener(() {
        setState(() {});
        widget.onGrow();
      })
      ..forward();
  }

  @override
  void dispose() {
    _reveal?.dispose();
    super.dispose();
  }

  /// The part of the answer shown so far, never cutting a [n] marker.
  String _shown(String text) {
    final r = _reveal;
    if (r == null || r.isCompleted) return text;
    var cut = (text.length * r.value).round().clamp(0, text.length);
    final open = text.lastIndexOf('[', cut == 0 ? 0 : cut - 1);
    if (open >= 0 && open < cut) {
      final close = text.indexOf(']', open);
      if (close == -1 || close >= cut) cut = open;
    }
    return text.substring(0, cut);
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.answer;
    final onSource = widget.onSource;
    final onFeedback = widget.onFeedback;
    final onRequest = widget.onRequest;
    final onCopy = widget.onCopy;
    final writing = _reveal != null && !_reveal!.isCompleted;
    final web = a.mode == 'web';
    final ai = a.mode == 'ai';
    final none = a.mode == 'not_found';
    final color = web ? _amber : (ai ? _slate : (none ? Pal.muted : _green));
    final Widget body;
    if (a.mode == 'pending') {
      body = const Padding(padding: EdgeInsets.only(top: 6), child: _Thinking());
    } else if (a.mode == 'error') {
      body = Padding(
        padding: const EdgeInsets.only(top: 4),
        child: m.Text(a.answer, style: const TextStyle(color: StudyTone.oxbloodSoft, fontSize: 14.5, height: 1.5)),
      );
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                  web
                      ? Icons.public_rounded
                      : ai
                          ? Icons.auto_awesome_outlined
                          : (none ? Icons.search_off_rounded : Icons.verified_rounded),
                  size: 15,
                  color: color),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  web
                      ? 'Not in the party library — found on the web'
                      : ai
                          ? 'From AI\'s general knowledge'
                          : (none ? 'Not found' : 'From the party library'),
                  style: TextStyle(color: color, fontWeight: FontWeight.w600, fontSize: 12.5),
                ),
              ),
            ],
          ),
          if (web)
            const Padding(
              padding: EdgeInsets.only(top: 2),
              child: Text('Not party-approved. AI can make mistakes — check the sources.',
                  style: TextStyle(color: _amber, fontSize: 11.5, height: 1.35)),
            ),
          if (ai)
            const Padding(
              padding: EdgeInsets.only(top: 2),
              child: Text('Not from the party library, and no sources. AI can make mistakes — check before you use it.',
                  style: TextStyle(color: _slate, fontSize: 11.5, height: 1.35)),
            ),
          const SizedBox(height: 10),
          none
              ? const Text(
                  'The library and the web did not give a reliable answer. The assistant does not guess. You can ask for material on this topic.',
                  style: TextStyle(color: Pal.inkSoft, fontSize: 15, height: 1.6))
              : _Markdown(text: _shown(a.answer), color: color),
          if (!writing && a.sources.isNotEmpty) ...[
            const SizedBox(height: 14),
            Container(
              decoration: BoxDecoration(
                color: Pal.paper,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: StudyTone.rule),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(14, 11, 14, 2),
                    child: Text('Sources', style: TextStyle(color: Pal.muted, fontSize: 12, fontWeight: FontWeight.w600)),
                  ),
                  for (final s in a.sources) _SourceTile(source: s, color: color, onTap: () => onSource(s)),
                  const SizedBox(height: 4),
                ],
              ),
            ),
          ],
          if (!writing && web && a.queries.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final q in a.queries.take(4))
                    ActionChip(
                      avatar: const Icon(Icons.search_rounded, size: 15, color: Pal.inkSoft),
                      label: m.Text(q, style: const TextStyle(fontSize: 12, color: Pal.ink)),
                      backgroundColor: Pal.paper,
                      side: const BorderSide(color: StudyTone.rule),
                      shape: const StadiumBorder(),
                      visualDensity: VisualDensity.compact,
                      onPressed: () => openLink(context, 'https://www.google.com/search?q=${Uri.encodeQueryComponent(q)}'),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 4),
          if (!writing)
          Row(
            children: [
              if (!none)
                _Act(icon: Icons.copy_rounded, tooltip: 'Copy', onTap: onCopy),
              _Act(
                icon: a.feedback == 1 ? Icons.thumb_up_alt_rounded : Icons.thumb_up_alt_outlined,
                tooltip: 'Helpful',
                color: a.feedback == 1 ? _green : null,
                onTap: a.id == null ? null : () => onFeedback(1),
              ),
              _Act(
                icon: a.feedback == -1 ? Icons.thumb_down_alt_rounded : Icons.thumb_down_alt_outlined,
                tooltip: 'Not helpful',
                color: a.feedback == -1 ? StudyTone.oxbloodSoft : null,
                onTap: a.id == null ? null : () => onFeedback(-1),
              ),
              const Spacer(),
              if (a.mode != 'library')
                TextButton.icon(
                  onPressed: a.requested ? null : onRequest,
                  icon: Icon(a.requested ? Icons.check_rounded : Icons.library_add_outlined, size: 17),
                  label: Text(a.requested ? 'Requested' : 'Request material'),
                  style: TextButton.styleFrom(
                    foregroundColor: StudyTone.oxbloodSoft,
                    textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                    visualDensity: VisualDensity.compact,
                  ),
                ),
            ],
          ),
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const StudyAssistantAvatar(),
        const SizedBox(width: 12),
        Expanded(child: body),
      ],
    );
  }
}

class _Act extends StatelessWidget {
  const _Act({required this.icon, required this.tooltip, required this.onTap, this.color});

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: tr(tooltip),
        onPressed: onTap,
        visualDensity: VisualDensity.compact,
        icon: Icon(icon, size: 18, color: color ?? Pal.muted),
      );
}

/// Three soft dots and what the assistant is doing.
class _Thinking extends StatefulWidget {
  const _Thinking();

  @override
  State<_Thinking> createState() => _ThinkingState();
}

class _ThinkingState extends State<_Thinking> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        AnimatedBuilder(
          animation: _c,
          builder: (context, _) => Row(
            children: [
              for (var k = 0; k < 3; k++)
                Container(
                  width: 7,
                  height: 7,
                  margin: const EdgeInsets.only(right: 5),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: StudyTone.foil.withValues(
                      alpha: 0.3 + 0.7 * (1 - ((_c.value * 3 - k) % 3).clamp(0.0, 1.0)),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: 6),
        const Flexible(child: Text('Looking in the party library…', style: TextStyle(color: Pal.muted, fontSize: 13.5))),
      ],
    );
  }
}

/// Where the member writes: the question, the answer language, and send.
class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.busy,
    required this.language,
    required this.onLanguage,
    required this.onSend,
  });

  final TextEditingController controller;
  final bool busy;
  final (String, String) language;
  final VoidCallback onLanguage;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    final canSend = !busy && controller.text.trim().length >= 2;
    final (code, label) = language;
    return Container(
      color: Pal.page,
      padding: EdgeInsets.fromLTRB(12, 6, 12, 6 + bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            decoration: BoxDecoration(
              color: Pal.paper,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: StudyTone.rule),
              boxShadow: [BoxShadow(color: const Color(0xFF2A1208).withValues(alpha: 0.06), blurRadius: 18, offset: const Offset(0, 6))],
            ),
            padding: const EdgeInsets.fromLTRB(16, 4, 8, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: controller,
                  minLines: 1,
                  maxLines: 5,
                  maxLength: 1000,
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.newline,
                  style: const TextStyle(fontSize: 15.5, height: 1.4),
                  decoration: InputDecoration(
                    counterText: '',
                    hintText: tr('Ask in Malayalam or English…'),
                    hintStyle: const TextStyle(color: Pal.muted),
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
                Row(
                  children: [
                    Material(
                      color: Colors.transparent,
                      shape: const StadiumBorder(side: BorderSide(color: StudyTone.rule)),
                      child: InkWell(
                        customBorder: const StadiumBorder(),
                        onTap: onLanguage,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(10, 6, 6, 6),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.translate_rounded, size: 15, color: StudyTone.foil),
                              const SizedBox(width: 6),
                              code == 'auto'
                                  ? const Text('Answer: same language',
                                      style: TextStyle(color: Pal.inkSoft, fontSize: 12.5, fontWeight: FontWeight.w600))
                                  : m.Text(label,
                                      style: const TextStyle(color: Pal.inkSoft, fontSize: 12.5, fontWeight: FontWeight.w600)),
                              const Icon(Icons.arrow_drop_down_rounded, size: 20, color: Pal.muted),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const Spacer(),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: canSend || busy ? StudyTone.oxblood : StudyTone.rule,
                      ),
                      child: IconButton(
                        tooltip: tr('Send'),
                        padding: EdgeInsets.zero,
                        onPressed: canSend ? onSend : null,
                        icon: busy
                            ? const SizedBox(
                                width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : Icon(Icons.arrow_upward_rounded, size: 20, color: canSend ? Colors.white : Pal.muted),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          const Text('AI can make mistakes. Check important facts in the sources.',
              textAlign: TextAlign.center, style: TextStyle(color: Pal.muted, fontSize: 11)),
        ],
      ),
    );
  }
}

/// The chats panel: new chat, chats grouped by when they were last used,
/// and rename / delete on each.
class _ChatsPanel extends StatelessWidget {
  const _ChatsPanel({
    required this.chats,
    required this.loaded,
    required this.currentId,
    required this.onNew,
    required this.onOpen,
    required this.onRename,
    required this.onDelete,
    required this.onDeleteAll,
  });

  final List<StudyChat> chats;
  final bool loaded;
  final String? currentId;
  final VoidCallback onNew;
  final void Function(StudyChat) onOpen;
  final void Function(StudyChat) onRename;
  final void Function(StudyChat) onDelete;
  final VoidCallback onDeleteAll;

  String _group(DateTime d) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(d.year, d.month, d.day);
    final diff = today.difference(day).inDays;
    if (diff <= 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    if (diff < 7) return 'Previous 7 days';
    if (diff < 30) return 'Previous 30 days';
    return 'Older';
  }

  @override
  Widget build(BuildContext context) {
    final groups = <String, List<StudyChat>>{};
    for (final c in chats) {
      groups.putIfAbsent(_group(c.updatedAt), () => []).add(c);
    }
    return Drawer(
      backgroundColor: Pal.page,
      width: MediaQuery.sizeOf(context).width * 0.84,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.horizontal(left: Radius.circular(22))),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 8, 6),
              child: Row(
                children: [
                  const StudyAssistantAvatar(size: 28),
                  const SizedBox(width: 12),
                  Expanded(child: Text('Chats', style: Pal.serif(size: 22, weight: FontWeight.w500))),
                  IconButton(
                    tooltip: tr('Close'),
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, color: Pal.muted),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
              child: Material(
                color: StudyTone.oxblood,
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: onNew,
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                    child: Row(
                      children: [
                        Icon(Icons.edit_square, size: 19, color: StudyTone.foilLight),
                        SizedBox(width: 12),
                        Text('New chat', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 14.5)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              child: !loaded
                  ? const Center(child: CircularProgressIndicator(color: StudyTone.oxblood, strokeWidth: 2))
                  : chats.isEmpty
                      ? const Padding(
                          padding: EdgeInsets.all(28),
                          child: Text('Your chats will appear here.',
                              textAlign: TextAlign.center, style: TextStyle(color: Pal.muted, fontSize: 13.5)),
                        )
                      : ListView(
                          padding: const EdgeInsets.fromLTRB(8, 4, 8, 12),
                          children: [
                            for (final g in groups.entries) ...[
                              Padding(
                                padding: const EdgeInsets.fromLTRB(12, 14, 12, 6),
                                child: Text(g.key, style: const TextStyle(color: Pal.muted, fontSize: 12, fontWeight: FontWeight.w600)),
                              ),
                              for (final c in g.value) _ChatTile(
                                chat: c,
                                selected: c.id == currentId,
                                onTap: () => onOpen(c),
                                onRename: () => onRename(c),
                                onDelete: () => onDelete(c),
                              ),
                            ],
                          ],
                        ),
            ),
            if (chats.isNotEmpty) ...[
              const StudyRule(),
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
                child: TextButton.icon(
                  onPressed: onDeleteAll,
                  style: TextButton.styleFrom(
                    foregroundColor: Pal.muted,
                    alignment: Alignment.centerLeft,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  ),
                  icon: const Icon(Icons.delete_sweep_outlined, size: 20),
                  label: const Text('Delete all chats'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ChatTile extends StatelessWidget {
  const _ChatTile({required this.chat, required this.selected, required this.onTap, required this.onRename, required this.onDelete});

  final StudyChat chat;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onRename;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? StudyTone.rule.withValues(alpha: 0.7) : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        onLongPress: onRename,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 2, 0, 2),
          child: Row(
            children: [
              Expanded(
                child: m.Text(
                  chat.title.isEmpty ? '…' : chat.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: Pal.ink, fontSize: 14.5, fontWeight: selected ? FontWeight.w600 : FontWeight.w400),
                ),
              ),
              PopupMenuButton<String>(
                tooltip: tr('More'),
                color: Pal.paper,
                icon: const Icon(Icons.more_horiz_rounded, size: 20, color: Pal.muted),
                onSelected: (v) => v == 'rename' ? onRename() : onDelete(),
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'rename',
                    child: Row(children: [
                      const Icon(Icons.drive_file_rename_outline_rounded, size: 19, color: Pal.inkSoft),
                      const SizedBox(width: 12),
                      Text('Rename', style: const TextStyle(color: Pal.ink)),
                    ]),
                  ),
                  PopupMenuItem(
                    value: 'delete',
                    child: Row(children: [
                      const Icon(Icons.delete_outline_rounded, size: 19, color: StudyTone.oxbloodSoft),
                      const SizedBox(width: 12),
                      Text('Delete', style: const TextStyle(color: StudyTone.oxbloodSoft)),
                    ]),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The answer, written like a chat assistant's: paragraphs, bullet points,
/// numbered steps, short headings and **bold**, with [n] shown as small
/// source markers.
class _Markdown extends StatelessWidget {
  const _Markdown({required this.text, required this.color});

  final String text;
  final Color color;

  static const _base = TextStyle(color: Pal.ink, fontSize: 15, height: 1.62);
  static final _heading = RegExp(r'^#{1,6}\s+(.*)$');
  static final _bullet = RegExp(r'^[-*•]\s+(.*)$');
  static final _numbered = RegExp(r'^(\d+)[.)]\s+(.*)$');
  static final _inline = RegExp(r'\*\*(.+?)\*\*|\[(\d+)\]');

  List<InlineSpan> _spans(String s) {
    final out = <InlineSpan>[];
    var last = 0;
    for (final mt in _inline.allMatches(s)) {
      if (mt.start > last) out.add(TextSpan(text: s.substring(last, mt.start)));
      if (mt.group(1) != null) {
        out.add(TextSpan(text: mt.group(1), style: const TextStyle(fontWeight: FontWeight.w700)));
      } else {
        out.add(WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 1.5),
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
            decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(6)),
            child: m.Text(mt.group(2)!, style: TextStyle(color: color, fontSize: 10.5, fontWeight: FontWeight.w700)),
          ),
        ));
      }
      last = mt.end;
    }
    if (last < s.length) out.add(TextSpan(text: s.substring(last)));
    return out;
  }

  Widget _rich(String s, {TextStyle style = _base}) => m.Text.rich(TextSpan(children: _spans(s), style: style));

  @override
  Widget build(BuildContext context) {
    final blocks = <Widget>[];
    final para = <String>[];
    void flush() {
      if (para.isEmpty) return;
      blocks.add(_rich(para.join(' ')));
      para.clear();
    }

    for (final raw in text.split('\n')) {
      final indent = raw.length - raw.trimLeft().length;
      final line = raw.trim();
      if (line.isEmpty) {
        flush();
        continue;
      }
      final h = _heading.firstMatch(line);
      final b = _bullet.firstMatch(line);
      final n = _numbered.firstMatch(line);
      if (h != null) {
        flush();
        blocks.add(Padding(
          padding: const EdgeInsets.only(top: 6),
          child: _rich(h.group(1)!.replaceAll('**', ''), style: Pal.serif(size: 17, weight: FontWeight.w600, height: 1.35)),
        ));
      } else if (b != null || n != null) {
        flush();
        blocks.add(Padding(
          padding: EdgeInsets.only(left: indent >= 2 ? 18 : 0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 22,
                child: b != null
                    ? Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Align(
                          alignment: Alignment.topLeft,
                          child: Container(width: 5, height: 5, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
                        ),
                      )
                    : m.Text('${n!.group(1)}.', style: _base.copyWith(fontWeight: FontWeight.w600, color: color)),
              ),
              Expanded(child: _rich(b != null ? b.group(1)! : n!.group(2)!)),
            ],
          ),
        ));
      } else {
        para.add(line);
      }
    }
    flush();
    return SelectionArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var k = 0; k < blocks.length; k++) ...[
            if (k > 0) const SizedBox(height: 8),
            blocks[k],
          ],
        ],
      ),
    );
  }
}

class _SourceTile extends StatelessWidget {
  const _SourceTile({required this.source, required this.color, required this.onTap});

  final Map<String, dynamic> source;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final web = source['type'] == 'web';
    final page = (source['page'] as num?)?.toInt();
    final title = '${source['title'] ?? ''}';
    final store = StudyStore.instance;
    final item = web ? null : store.byId('${source['item_id']}');
    final sub = web
        ? tr('Opens the web page')
        : [
            if (item != null) tr(item.section.label),
            if (page != null) tr('Page $page') else tr('Details'),
          ].join(', ');
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Row(
          children: [
            Container(
              width: 22,
              height: 22,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(6)),
              child: m.Text('${source['n']}', style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  m.Text(title.isEmpty ? '…' : title,
                      maxLines: 2, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Pal.ink, fontWeight: FontWeight.w600, fontSize: 13.5, height: 1.3)),
                  const SizedBox(height: 1),
                  m.Text(sub, style: const TextStyle(color: Pal.muted, fontSize: 11.5)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(web ? Icons.open_in_new_rounded : Icons.menu_book_outlined, size: 17, color: Pal.muted),
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------------- requests

/// Material members asked for (from the study assistant), for their committee
/// secretaries and study admins; members see their own.
class StudyRequestsScreen extends StatefulWidget {
  const StudyRequestsScreen({super.key});

  @override
  State<StudyRequestsScreen> createState() => _StudyRequestsScreenState();
}

class _StudyRequestsScreenState extends State<StudyRequestsScreen> {
  List<Map<String, dynamic>> _rows = const [];
  bool _loading = true;
  bool _open = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final rows = await Backend.db
          .from('study_requests')
          .select('id, topic, status, note, created_at, unit_id, member_id, members!study_requests_member_id_fkey(full_name), units(name)')
          .order('created_at', ascending: false)
          .limit(200);
      _rows = [for (final r in rows as List) Map<String, dynamic>.from(r as Map)];
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _close(Map<String, dynamic> r, bool done) async {
    final note = TextEditingController();
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Pal.paper,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(18, 18, 18, 18 + MediaQuery.viewInsetsOf(ctx).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(done ? 'Mark as answered' : 'Close the request', style: Pal.serif(size: 19, weight: FontWeight.w700)),
            const SizedBox(height: 10),
            TextField(
              controller: note,
              maxLines: 3,
              decoration: InputDecoration(
                hintText: tr(done ? 'e.g. Added the class notes on land reform' : 'Why it is closed (optional)'),
                filled: true,
                fillColor: Pal.cream,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: FilledButton.styleFrom(backgroundColor: Pal.red, padding: const EdgeInsets.symmetric(vertical: 14)),
              child: Text(done ? 'Mark as answered' : 'Close the request'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    try {
      await Backend.db.rpc('close_study_request', params: {'p_id': r['id'], 'p_done': done, 'p_note': note.text});
      showTopToast('The member has been told.', title: done ? 'Answered' : trAs('Closed', 'one'), kind: ToastKind.success);
      await _load();
    } on PostgrestException catch (e) {
      showTopToast(e.message, title: 'Not saved', kind: ToastKind.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = OrgSession.instance.memberId;
    final shown = _rows.where((r) => (r['status'] == 'open') == _open).toList();
    return Scaffold(
      backgroundColor: Pal.page,
      appBar: studyAppBar(context, title: Text('Material requests', style: Pal.serif(size: 19, weight: FontWeight.w500))),
      body: RefreshIndicator(
        color: StudyTone.oxblood,
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 30),
          children: [
            Row(children: [
              for (final open in [true, false])
                SizedBox(
                  height: 40,
                  child: StudyTab(label: open ? trAs('Open', 'requests') : tr('Closed'), selected: _open == open, onTap: () => setState(() => _open = open)),
                ),
            ]),
            const SizedBox(height: 10),
            if (_loading)
              const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator(color: Pal.red)))
            else if (shown.isEmpty)
              StudyEmpty(
                icon: Icons.library_add_check_outlined,
                title: _open ? 'No open requests' : 'Nothing closed yet',
                message: _open ? 'When members ask for material the library does not have, it appears here.' : null,
              )
            else
              for (final r in shown)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: PaperCard(
                    radius: 16,
                    padding: const EdgeInsets.fromLTRB(14, 12, 10, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        m.Text('${r['topic']}', style: const TextStyle(color: Pal.ink, fontWeight: FontWeight.w700, fontSize: 14, height: 1.35)),
                        const SizedBox(height: 4),
                        m.Text(
                          [
                            '${(r['members'] as Map?)?['full_name'] ?? ''}',
                            '${(r['units'] as Map?)?['name'] ?? ''}',
                            DateTime.tryParse('${r['created_at']}') == null ? '' : formatDate(DateTime.parse('${r['created_at']}').toLocal()),
                          ].where((s) => s.isNotEmpty).join(', '),
                          style: const TextStyle(color: Pal.muted, fontSize: 12),
                        ),
                        if ((r['note'] ?? '').toString().isNotEmpty) ...[
                          const SizedBox(height: 4),
                          m.Text('${r['note']}', style: const TextStyle(color: Pal.inkSoft, fontSize: 12.5)),
                        ],
                        if (r['status'] == 'open' && r['member_id'] != me)
                          Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              TextButton(onPressed: () => _close(r, false), child: const Text('Close')),
                              TextButton(
                                onPressed: () => _close(r, true),
                                style: TextButton.styleFrom(foregroundColor: Pal.red),
                                child: const Text('Mark as answered'),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}
