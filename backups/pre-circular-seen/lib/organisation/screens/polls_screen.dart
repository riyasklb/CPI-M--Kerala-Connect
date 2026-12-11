import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;
import 'package:flutter/services.dart';

import '../../backend/backend.dart';
import '../../l10n/l10n.dart';
import '../data/org_repository.dart';
import '../data/org_session.dart';
import '../org_ui.dart';
import '../utils/org_format.dart';
import '../widgets/top_toast.dart';

// Quick polls (tables polls, poll_votes; rpc my_polls, vote_poll). A
// secretary asks a question; every member of that committee and the units
// below it can vote once, and change it while the poll is open. Votes are
// secret: only totals come back, after you vote, when it closes, or to the
// secretaries running that committee.

class Poll {
  Poll.fromRow(Map<String, dynamic> r)
      : id = '${r['id']}',
        unitId = '${r['unit_id']}',
        question = '${r['question']}',
        options = [for (final o in (r['options'] as List?) ?? const []) '$o'],
        closesAt = DateTime.parse('${r['closes_at']}').toLocal(),
        isOpen = r['is_open'] == true,
        createdAt = DateTime.parse('${r['created_at']}').toLocal(),
        canVote = r['can_vote'] == true,
        canManage = r['can_manage'] == true,
        myChoice = (r['my_choice'] as num?)?.toInt(),
        total = (r['total'] as num?)?.toInt(),
        counts = r['counts'] == null ? null : [for (final c in r['counts'] as List) (c as num).toInt()],
        eligible = (r['eligible'] as num?)?.toInt();

  final String id;
  final String unitId;
  final String question;
  final List<String> options;
  final DateTime closesAt;
  final bool isOpen;
  final DateTime createdAt;
  final bool canVote;
  final bool canManage;
  final int? myChoice;

  /// Null while the results are hidden from this person.
  final int? total;
  final List<int>? counts;

  /// Members who can vote; only for the secretaries running it.
  final int? eligible;

  bool get waitingForMe => isOpen && canVote && myChoice == null;
}

class Polls extends ChangeNotifier {
  Polls._();

  static final Polls instance = Polls._();

  List<Poll> items = const [];
  bool loaded = false;
  bool loading = false;
  bool failed = false;
  String? _for;

  int get waiting => items.where((p) => p.waitingForMe).length;

  /// Secretaries start polls for the committee they run.
  bool get canStart => OrgSession.instance.isSecretary;

  void forgetIfOtherUser() {
    final me = OrgSession.instance.me.id;
    if (_for != null && _for != me) {
      items = const [];
      loaded = false;
      _for = null;
    }
  }

  Future<void> load() async {
    forgetIfOtherUser();
    if (loading) return;
    loading = true;
    notifyListeners();
    try {
      final rows = await Backend.db.rpc('my_polls') as List<dynamic>;
      items = [for (final r in rows) Poll.fromRow(Map<String, dynamic>.from(r as Map))];
      loaded = true;
      failed = false;
      _for = OrgSession.instance.me.id;
    } catch (e) {
      debugPrint('my_polls: $e');
      failed = !loaded;
    }
    loading = false;
    notifyListeners();
  }

  Future<void> vote(Poll p, int choice) async {
    await Backend.db.rpc('vote_poll', params: {'p_poll_id': p.id, 'p_choice': choice});
    await load();
  }

  Future<void> start({required String question, required List<String> options, required Duration openFor}) async {
    await Backend.db.from('polls').insert({
      'unit_id': OrgSession.instance.unitId,
      'question': question,
      'options': options,
      'closes_at': DateTime.now().add(openFor).toUtc().toIso8601String(),
    });
    await load();
  }

  Future<void> close(Poll p) async {
    final rows = await Backend.db.from('polls').update({'closed': true}).eq('id', p.id).select('id');
    if (rows.isEmpty) throw StateError('not allowed');
    await load();
  }
}

void openPolls(BuildContext context) {
  Navigator.of(context).push(MaterialPageRoute<void>(
    settings: const RouteSettings(name: 'polls'),
    builder: (_) => const PollsScreen(),
  ));
}

String _closesText(Poll p) {
  if (!p.isOpen) return tr('Closed');
  final left = p.closesAt.difference(DateTime.now());
  if (left.inHours < 1) return tr('Closes in ${left.inMinutes.clamp(1, 59)} min');
  if (left.inHours < 24) return tr('Closes in ${left.inHours} h');
  return tr('Closes in ${(left.inHours / 24).ceil()} days');
}

// ----------------------------------------------------------------- screen

class PollsScreen extends StatefulWidget {
  const PollsScreen({super.key});

  @override
  State<PollsScreen> createState() => _PollsScreenState();
}

class _PollsScreenState extends State<PollsScreen> {
  final _polls = Polls.instance;

  @override
  void initState() {
    super.initState();
    _polls.load();
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: OrgColors.background,
        floatingActionButton: _polls.canStart
            ? FloatingActionButton.extended(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const NewPollForm()),
                ),
                backgroundColor: OrgColors.brandRed,
                foregroundColor: Colors.white,
                icon: const Icon(Icons.add_rounded),
                label: const Text('New poll'),
              )
            : null,
        body: ListenableBuilder(
          listenable: Listenable.merge([_polls, AppLanguage.instance]),
          builder: (context, _) {
            final open = _polls.items.where((p) => p.isOpen).toList();
            final closed = _polls.items.where((p) => !p.isOpen).toList();
            return RefreshIndicator(
              color: OrgColors.brandRed,
              onRefresh: _polls.load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.only(bottom: 100 + bottom),
                children: [
                  const _Header(),
                  const SizedBox(height: 14),
                  if (!_polls.loaded && _polls.loading)
                    const Padding(
                      padding: EdgeInsets.only(top: 60),
                      child: Center(child: CircularProgressIndicator(color: OrgColors.brandRed)),
                    )
                  else if (_polls.failed)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(28, 30, 28, 0),
                      child: Column(
                        children: [
                          const Text('Could not load.', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                          const SizedBox(height: 12),
                          FilledButton(
                            onPressed: _polls.load,
                            style: FilledButton.styleFrom(backgroundColor: OrgColors.brandRed),
                            child: const Text('Try again'),
                          ),
                        ],
                      ),
                    )
                  else if (_polls.items.isEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(28, 40, 28, 0),
                      child: Column(
                        children: [
                          const Icon(Icons.poll_outlined, size: 44, color: OrgColors.muted),
                          const SizedBox(height: 12),
                          const Text('No polls yet.',
                              style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700)),
                          const SizedBox(height: 4),
                          Text(
                            _polls.canStart
                                ? 'Tap New poll to ask the members of your committee a quick question.'
                                : 'When your committee asks a question, it appears here.',
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: OrgColors.muted),
                          ),
                        ],
                      ),
                    )
                  else ...[
                    if (open.isNotEmpty) ...[
                      const Padding(
                        padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
                        child: OrgSectionTitle('Open'),
                      ),
                      for (final p in open)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                          child: PollCard(poll: p),
                        ),
                    ],
                    if (closed.isNotEmpty) ...[
                      const Padding(
                        padding: EdgeInsets.fromLTRB(16, 8, 16, 8),
                        child: OrgSectionTitle('Closed'),
                      ),
                      for (final p in closed)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                          child: PollCard(poll: p),
                        ),
                    ],
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Container(
      decoration: const BoxDecoration(
        gradient: OrgColors.header,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(8, top + 4, 20, 22),
      child: Stack(
        children: [
          Positioned(
            right: -14,
            bottom: -26,
            child: Icon(Icons.poll_rounded, size: 150, color: Colors.white.withValues(alpha: 0.08)),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IconButton(
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
              ),
              Padding(
                padding: const EdgeInsets.only(left: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Quick polls',
                        style: TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800, height: 1.2)),
                    const SizedBox(height: 6),
                    Text(
                      'Questions from your committee. Your vote is secret; only the totals are shown.',
                      style: TextStyle(color: Colors.white.withValues(alpha: 0.86), fontSize: 14, height: 1.4),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class PollCard extends StatefulWidget {
  const PollCard({super.key, required this.poll});

  final Poll poll;

  @override
  State<PollCard> createState() => _PollCardState();
}

class _PollCardState extends State<PollCard> {
  bool _busy = false;

  Future<void> _vote(int i) async {
    setState(() => _busy = true);
    try {
      await Polls.instance.vote(widget.poll, i);
      showTopToast('Your vote is counted.', title: 'Voted');
    } catch (e) {
      debugPrint('vote_poll: $e');
      showTopToast('Check the internet connection and try again.', title: 'Could not vote', kind: ToastKind.error);
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _close() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Close this poll now?'),
        content: const Text('Members can no longer vote, and everyone sees the result.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(d).pop(false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.of(d).pop(true),
            style: TextButton.styleFrom(foregroundColor: OrgColors.brandRed),
            child: const Text('Close poll'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await Polls.instance.close(widget.poll);
      showTopToast('Poll closed.');
    } catch (e) {
      debugPrint('close poll: $e');
      showTopToast('Check the internet connection and try again.', title: 'Could not save', kind: ToastKind.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.poll;
    final repo = OrgRepository.instance;
    final from = repo.hasUnit(p.unitId) ? repo.unit(p.unitId).name : '';
    final counts = p.counts;
    final total = p.total ?? 0;
    final showResults = counts != null && (!p.canVote || p.myChoice != null || !p.isOpen);
    return OrgCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: m.Text([if (from.isNotEmpty) from, relativeDay(p.createdAt)].join(' · '),
                    style: const TextStyle(color: OrgColors.muted, fontSize: 12)),
              ),
              TextPill(text: _closesText(p), color: p.isOpen ? OrgColors.success : OrgColors.muted),
            ],
          ),
          const SizedBox(height: 8),
          m.Text(p.question, style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800, height: 1.35)),
          const SizedBox(height: 12),
          for (final (i, o) in p.options.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: showResults
                  ? _ResultBar(
                      label: o,
                      count: counts[i],
                      total: total,
                      mine: p.myChoice == i,
                      onTap: p.canVote && !_busy && p.myChoice != i ? () => _vote(i) : null,
                    )
                  : OutlinedButton(
                      onPressed: p.canVote && !_busy ? () => _vote(i) : null,
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(46),
                        alignment: Alignment.centerLeft,
                        side: const BorderSide(color: OrgColors.line, width: 1.4),
                        foregroundColor: OrgColors.text,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      child: m.Text(o, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
                    ),
            ),
          const SizedBox(height: 2),
          m.Text(
            [
              if (counts != null) total == 1 ? tr('1 vote') : tr('$total votes'),
              if (p.eligible != null && p.eligible! > 0)
                tr('${(total * 100 / p.eligible!).round()}% of ${p.eligible} members'),
              if (p.myChoice != null && p.isOpen) tr('Tap another answer to change your vote'),
              if (counts == null && p.canVote) tr('Vote to see the result'),
            ].join(' · '),
            style: const TextStyle(color: OrgColors.muted, fontSize: 12),
          ),
          if (p.canManage && p.isOpen) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: _close,
                style: TextButton.styleFrom(foregroundColor: OrgColors.brandRed),
                icon: const Icon(Icons.lock_outline_rounded, size: 18),
                label: const Text('Close poll'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ResultBar extends StatelessWidget {
  const _ResultBar({required this.label, required this.count, required this.total, required this.mine, this.onTap});

  final String label;
  final int count;
  final int total;
  final bool mine;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final share = total == 0 ? 0.0 : count / total;
    final color = mine ? OrgColors.brandRed : OrgColors.muted;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        height: 46,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: mine ? OrgColors.brandRed : OrgColors.line, width: mine ? 1.6 : 1.2),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            FractionallySizedBox(
              widthFactor: share.clamp(0.0, 1.0),
              heightFactor: 1,
              child: ColoredBox(color: color.withValues(alpha: mine ? 0.14 : 0.1)),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                children: [
                  if (mine) ...[
                    const Icon(Icons.check_circle_rounded, color: OrgColors.brandRed, size: 18),
                    const SizedBox(width: 6),
                  ],
                  Expanded(
                    child: m.Text(label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 14.5, fontWeight: mine ? FontWeight.w800 : FontWeight.w600)),
                  ),
                  m.Text('${(share * 100).round()}%  ($count)',
                      style: TextStyle(color: color, fontSize: 13, fontWeight: FontWeight.w800)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// On Home: a poll waiting for this member's vote.
class OpenPollBanner extends StatefulWidget {
  const OpenPollBanner({super.key, this.padding = EdgeInsets.zero});

  final EdgeInsets padding;

  @override
  State<OpenPollBanner> createState() => _OpenPollBannerState();
}

class _OpenPollBannerState extends State<OpenPollBanner> {
  @override
  void initState() {
    super.initState();
    Polls.instance.load();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Polls.instance,
      builder: (context, _) {
        final waiting = Polls.instance.items.where((p) => p.waitingForMe).toList();
        if (waiting.isEmpty) return const SizedBox.shrink();
        final p = waiting.first;
        return Padding(
          padding: widget.padding,
          child: Material(
            color: const Color(0xFFFFF5E6),
            borderRadius: BorderRadius.circular(18),
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () => openPolls(context),
              child: Container(
                padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: OrgColors.warning.withValues(alpha: 0.4)),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: OrgColors.warning.withValues(alpha: 0.15),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.how_to_vote_rounded, color: OrgColors.warning, size: 21),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            waiting.length == 1 ? 'A poll is waiting for your vote' : '${waiting.length} polls are waiting for your vote',
                            style: const TextStyle(color: OrgColors.warning, fontSize: 12, fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 2),
                          m.Text(p.question,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

// ------------------------------------------------------------------- form

class NewPollForm extends StatefulWidget {
  const NewPollForm({super.key});

  @override
  State<NewPollForm> createState() => _NewPollFormState();
}

class _NewPollFormState extends State<NewPollForm> {
  static const _durations = <(String, Duration)>[
    ('1 day', Duration(days: 1)),
    ('3 days', Duration(days: 3)),
    ('1 week', Duration(days: 7)),
  ];

  final _question = TextEditingController();
  final List<TextEditingController> _options = [TextEditingController(), TextEditingController()];
  Duration _openFor = const Duration(days: 3);
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _question.dispose();
    for (final c in _options) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final q = _question.text.trim();
    final opts = [for (final c in _options) if (c.text.trim().isNotEmpty) c.text.trim()];
    if (q.length < 3) {
      setState(() => _error = 'Write the question.');
      return;
    }
    if (opts.length < 2) {
      setState(() => _error = 'Give at least two answers.');
      return;
    }
    setState(() {
      _error = null;
      _saving = true;
    });
    try {
      await Polls.instance.start(question: q, options: opts, openFor: _openFor);
    } catch (e) {
      debugPrint('start poll: $e');
      if (mounted) {
        setState(() => _saving = false);
        showOrgSnack(context, 'Could not save. Check your connection and try again.');
      }
      return;
    }
    if (!mounted) return;
    showTopToast('Members can vote now.', title: 'Poll started');
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final unit = OrgSession.instance.unit;
    return Scaffold(
      backgroundColor: OrgColors.background,
      appBar: AppBar(
        backgroundColor: OrgColors.background,
        surfaceTintColor: Colors.transparent,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('New poll', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
            Text('For everyone in ${unit.name}', style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
          ],
        ),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 8, 16, 24 + MediaQuery.paddingOf(context).bottom),
        children: [
          TextField(
            controller: _question,
            minLines: 2,
            maxLines: 4,
            maxLength: 300,
            textCapitalization: TextCapitalization.sentences,
            decoration: orgInput('Question', icon: Icons.help_outline_rounded),
          ),
          const SizedBox(height: 6),
          const Text('Answers', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          for (final (i, c) in _options.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: c,
                      maxLength: 80,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: orgInput('Answer ${i + 1}').copyWith(counterText: ''),
                    ),
                  ),
                  if (_options.length > 2)
                    IconButton(
                      tooltip: tr('Remove'),
                      onPressed: () => setState(() => _options.removeAt(i).dispose()),
                      icon: const Icon(Icons.close_rounded, color: OrgColors.muted),
                    ),
                ],
              ),
            ),
          if (_options.length < 6)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => setState(() => _options.add(TextEditingController())),
                style: TextButton.styleFrom(foregroundColor: OrgColors.brandRed),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Add an answer'),
              ),
            ),
          const SizedBox(height: 10),
          const Text('Open for', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final (label, d) in _durations)
                ChoiceChip(
                  label: Text(label),
                  selected: _openFor == d,
                  onSelected: (_) => setState(() => _openFor = d),
                  selectedColor: OrgColors.brandRed,
                  backgroundColor: Colors.white,
                  labelStyle: TextStyle(color: _openFor == d ? Colors.white : OrgColors.text, fontWeight: FontWeight.w600),
                  side: BorderSide(color: _openFor == d ? OrgColors.brandRed : OrgColors.line),
                  showCheckmark: false,
                ),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(_error!, style: const TextStyle(color: OrgColors.brandRed)),
          ],
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: _saving ? null : _save,
            style: orgFilledButton,
            icon: _saving
                ? const SizedBox(
                    width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white))
                : const Icon(Icons.send_rounded),
            label: const Text('Start the poll'),
          ),
          const SizedBox(height: 8),
          const Text('Votes are secret. You will see only the totals.',
              textAlign: TextAlign.center, style: TextStyle(color: OrgColors.muted, fontSize: 12.5)),
        ],
      ),
    );
  }
}
