import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;
import 'package:flutter/services.dart';

import '../../backend/backend.dart';
import '../../l10n/l10n.dart';
import '../data/org_models.dart';
import '../data/org_repository.dart';
import '../data/org_session.dart';
import '../org_ui.dart';
import '../utils/org_format.dart';
import '../widgets/luxe.dart';
import '../widgets/page_header.dart';
import '../widgets/top_toast.dart';
import '../../home/party_style.dart' show Pal;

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
        eligible = (r['eligible'] as num?)?.toInt(),
        committee = r['audience'] == 'committee',
        openVote = r['open_vote'] == true,
        createdBy = r['created_by_name'] as String?,
        remindedAt = r['reminded_at'] == null ? null : DateTime.parse('${r['reminded_at']}').toLocal(),
        voters = r['voters'] == null
            ? null
            : [
                for (final v in (r['voters'] as List).cast<Map<String, dynamic>>())
                  (name: '${v['name']}', choice: (v['choice'] as num).toInt()),
              ];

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

  /// Only the committee's own members vote (not everyone below).
  final bool committee;

  /// Open vote: committee members see who voted for what.
  final bool openVote;

  /// Who voted for what, in an open vote once results are shown.
  final List<({String name, int choice})>? voters;

  final String? createdBy;

  /// When the last reminder went out (only for the secretaries running it).
  final DateTime? remindedAt;

  bool get canRemindNow => remindedAt == null || DateTime.now().difference(remindedAt!).inHours >= 6;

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

  /// Polls of one committee, open first.
  List<Poll> ofUnit(String unitId) => items.where((p) => p.unitId == unitId).toList();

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

  Future<void> start({
    required String question,
    required List<String> options,
    required Duration openFor,
    String? unitId,
    bool committee = false,
    bool openVote = false,
  }) async {
    await Backend.db.from('polls').insert({
      'unit_id': unitId ?? OrgSession.instance.unitId,
      'question': question,
      'options': options,
      'closes_at': DateTime.now().add(openFor).toUtc().toIso8601String(),
      'audience': committee ? 'committee' : 'everyone',
      'open_vote': committee && openVote,
    });
    await load();
  }

  /// Committee members who haven't voted yet.
  Future<List<String>> pending(Poll p) async {
    final rows = await Backend.db.rpc('poll_pending', params: {'p_poll': p.id}) as List<dynamic>;
    return [for (final r in rows) '${(r as Map)['full_name']}'];
  }

  /// Reminds those who haven't voted; returns how many were reminded.
  Future<int> remind(Poll p) async {
    final n = await Backend.db.rpc('remind_poll', params: {'p_poll': p.id});
    await load();
    return (n as num?)?.toInt() ?? 0;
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
                  MaterialPageRoute<void>(builder: (_) => const NewPollForm(committee: true)),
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
            final waitingList = _polls.items.where((p) => p.waitingForMe).toList();
            final open = _polls.items.where((p) => p.isOpen).toList();
            final otherOpen = open.where((p) => !p.waitingForMe).toList();
            final closed = _polls.items.where((p) => !p.isOpen).toList();
            return RefreshIndicator(
              color: OrgColors.brandRed,
              onRefresh: _polls.load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.only(bottom: 100 + bottom),
                children: [
                  OrgPageHeader(
                    title: 'Quick polls',
                    subtitle: 'From your committees',
                    icon: Icons.how_to_vote_rounded,
                    bottom: _Summary(open: open.length, waiting: _polls.waiting),
                  ),
                  const SizedBox(height: 18),
                  if (!_polls.loaded && _polls.loading)
                    const Padding(
                      padding: EdgeInsets.only(top: 60),
                      child: SkeletonList(),
                    )
                  else if (_polls.failed)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(28, 30, 28, 0),
                      child: Column(
                        children: [
                          const Text('Could not load.', style: TextStyle(fontFamily: Pal.serifFont, fontFamilyFallback: Pal.serifFallback, letterSpacing: -0.3, fontSize: 16, fontWeight: FontWeight.w600)),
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
                              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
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
                    if (waitingList.isNotEmpty) ...[
                      const Padding(
                        padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
                        child: OrgSectionTitle('Waiting for your vote'),
                      ),
                      for (final p in waitingList)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                          child: PollCard(poll: p),
                        ),
                    ],
                    if (otherOpen.isNotEmpty) ...[
                      Padding(
                        padding: EdgeInsets.fromLTRB(16, waitingList.isEmpty ? 0 : 8, 16, 8),
                        child: const OrgSectionTitle('Open'),
                      ),
                      for (final p in otherOpen)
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

class PollCard extends StatefulWidget {
  const PollCard({super.key, required this.poll});

  final Poll poll;

  @override
  State<PollCard> createState() => _PollCardState();
}

class _PollCardState extends State<PollCard> {
  int? _voting;

  Future<void> _vote(int i) async {
    HapticFeedback.selectionClick();
    setState(() => _voting = i);
    try {
      await Polls.instance.vote(widget.poll, i);
      showTopToast('Your vote is counted.', title: 'Voted');
    } catch (e) {
      debugPrint('vote_poll: $e');
      showTopToast('Check the internet connection and try again.', title: 'Could not vote', kind: ToastKind.error);
    }
    if (mounted) setState(() => _voting = null);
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
    final showResults = counts != null;
    final canTap = p.canVote && _voting == null;
    final top = counts == null || total == 0 ? -1 : counts.reduce((a, b) => a > b ? a : b);
    final waiting = p.waitingForMe;

    return Container(
      decoration: BoxDecoration(
        color: OrgColors.card,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: waiting ? OrgColors.brandRed.withValues(alpha: 0.45) : Colors.white,
          width: waiting ? 1.4 : 1.2,
        ),
        boxShadow: [
          BoxShadow(color: const Color(0xFF7A3A2A).withValues(alpha: 0.07), blurRadius: 20, offset: const Offset(0, 8)),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Who is asking, when, and whether it is still open.
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: p.committee ? const Color(0xFFF7E3DF) : const Color(0xFFF6E8D3),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  p.committee ? Icons.groups_rounded : Icons.diversity_3_rounded,
                  size: 19,
                  color: p.committee ? OrgColors.brandRed : const Color(0xFFB07A2A),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    m.Text(from.isEmpty ? tr('Poll') : from,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: OrgColors.text, fontSize: 13, fontWeight: FontWeight.w600)),
                    m.Text(
                      [
                        relativeDay(p.createdAt),
                        if (p.createdBy != null) p.createdBy!,
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: OrgColors.muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _StatusPill(poll: p),
            ],
          ),
          const SizedBox(height: 12),
          m.Text(p.question, style: Lux.serif(size: 19, weight: FontWeight.w600, height: 1.3)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _Tag(
                icon: p.committee ? Icons.groups_rounded : Icons.public_rounded,
                text: p.committee ? 'Committee members' : 'All members',
                color: OrgColors.muted,
              ),
              _Tag(
                icon: p.openVote ? Icons.visibility_rounded : Icons.lock_rounded,
                text: p.openVote ? 'Open vote' : 'Secret vote',
                color: p.openVote ? OrgColors.warning : OrgColors.muted,
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (!p.isOpen && counts != null) _ResultBanner(poll: p),
          if (waiting)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  const Icon(Icons.touch_app_rounded, size: 16, color: OrgColors.brandRed),
                  const SizedBox(width: 6),
                  Text(
                    showResults ? 'Tap an answer to cast your vote' : 'Tap an answer to vote',
                    style: const TextStyle(color: OrgColors.brandRed, fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          for (final (i, o) in p.options.indexed)
            AnimatedSize(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: showResults
                  ? _ResultBar(
                      label: o,
                      count: counts[i],
                      total: total,
                      mine: p.myChoice == i,
                      leading: !p.isOpen && counts[i] == top && top > 0,
                      busy: _voting == i,
                      names: [
                        for (final v in p.voters ?? const <({String name, int choice})>[])
                          if (v.choice == i) v.name,
                      ],
                      onTap: canTap && p.myChoice != i ? () => _vote(i) : null,
                    )
                  : _VoteOption(
                      label: o,
                      busy: _voting == i,
                      onTap: canTap ? () => _vote(i) : null,
                    ),
              ),
            ),
          if (p.eligible != null && p.eligible! > 0 && counts != null) ...[
            const SizedBox(height: 4),
            _Turnout(voted: total, of: p.eligible!),
          ],
          if (p.canManage && p.isOpen && p.committee && p.eligible != null && total < p.eligible!)
            _ChaseVotes(poll: p),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: m.Text(
                  [
                    if (p.myChoice != null && p.myChoice! < p.options.length)
                      '${tr('Your vote')}: ${p.options[p.myChoice!]}',
                    if (counts != null && (p.eligible == null || p.eligible == 0))
                      total == 1 ? tr('1 vote') : tr('$total votes'),
                    if (counts == null && p.canVote) tr('Vote to see the result'),
                    if (p.myChoice != null && p.isOpen) tr('Tap another answer to change it'),
                  ].join(' · '),
                  style: const TextStyle(color: OrgColors.muted, fontSize: 12, height: 1.35),
                ),
              ),
              if (p.canManage && p.isOpen)
                TextButton.icon(
                  onPressed: _close,
                  style: TextButton.styleFrom(
                    foregroundColor: OrgColors.brandRed,
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  icon: const Icon(Icons.lock_outline_rounded, size: 16),
                  label: const Text('Close poll', style: TextStyle(fontWeight: FontWeight.w600)),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.poll});

  final Poll poll;

  @override
  Widget build(BuildContext context) {
    final open = poll.isOpen;
    final color = open ? OrgColors.success : OrgColors.muted;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(open ? Icons.schedule_rounded : Icons.lock_rounded, size: 13, color: color),
          const SizedBox(width: 4),
          m.Text(_closesText(poll), style: TextStyle(color: color, fontSize: 11.5, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.icon, required this.text, required this.color});

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: OrgColors.line),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 4),
          Text(text, style: TextStyle(color: color, fontSize: 11.5, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

/// An answer before results are shown: a row with a round tick box.
class _VoteOption extends StatelessWidget {
  const _VoteOption({required this.label, required this.busy, this.onTap});

  final String label;
  final bool busy;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: busy ? const Color(0xFFFDF1EF) : Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          constraints: const BoxConstraints(minHeight: 52),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: busy ? OrgColors.brandRed.withValues(alpha: 0.55) : OrgColors.line,
              width: busy ? 1.5 : 1.3,
            ),
          ),
          child: Row(
            children: [
              busy
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2.2, color: OrgColors.brandRed),
                    )
                  : Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: onTap == null ? OrgColors.line : OrgColors.muted, width: 2),
                      ),
                    ),
              const SizedBox(width: 12),
              Expanded(
                child: m.Text(label,
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: OrgColors.text)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// An answer with its share of the votes: the answer and its percentage on
/// one line, a slim rounded bar under it. Your answer is red with a tick;
/// the winner of a closed poll is green. In an open vote, the names follow.
class _ResultBar extends StatelessWidget {
  const _ResultBar({
    required this.label,
    required this.count,
    required this.total,
    required this.mine,
    required this.leading,
    required this.busy,
    required this.names,
    this.onTap,
  });

  final String label;
  final int count;
  final int total;
  final bool mine;
  final bool leading;
  final bool busy;
  final List<String> names;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final share = total == 0 ? 0.0 : count / total;
    final accent = mine ? OrgColors.brandRed : (leading ? OrgColors.success : const Color(0xFF9C8C83));
    final tint = mine ? const Color(0xFFFDF1EF) : (leading ? const Color(0xFFF1F8F3) : Colors.white);
    final edge = mine
        ? OrgColors.brandRed.withValues(alpha: 0.55)
        : (leading ? OrgColors.success.withValues(alpha: 0.5) : OrgColors.line);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
      decoration: BoxDecoration(
        color: tint,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: edge, width: mine || leading ? 1.5 : 1.2),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    // Your answer gets a filled tick; the others an empty ring
                    // you can tap to move your vote.
                    SizedBox(
                      width: 20,
                      height: 20,
                      child: busy
                          ? const CircularProgressIndicator(strokeWidth: 2.2, color: OrgColors.brandRed)
                          : mine
                              ? const Icon(Icons.check_circle_rounded, size: 20, color: OrgColors.brandRed)
                              : leading
                                  ? const Icon(Icons.emoji_events_rounded, size: 19, color: OrgColors.success)
                                  : Container(
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: onTap == null ? OrgColors.line : const Color(0xFFBFB1A8),
                                          width: 2,
                                        ),
                                      ),
                                    ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: m.Text(
                        label,
                        style: TextStyle(
                          fontSize: 15,
                          color: OrgColors.text,
                          fontWeight: mine || leading ? FontWeight.w700 : FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    m.Text('${(share * 100).round()}%',
                        style: TextStyle(color: accent, fontSize: 15, fontWeight: FontWeight.w600)),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: m.Text('$count',
                          style: TextStyle(color: accent, fontSize: 12, fontWeight: FontWeight.w600)),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: SizedBox(
                    height: 6,
                    child: Stack(
                      children: [
                        const Positioned.fill(child: ColoredBox(color: Color(0xFFF0EBE8))),
                        TweenAnimationBuilder<double>(
                          tween: Tween(begin: 0, end: share.clamp(0.0, 1.0)),
                          duration: const Duration(milliseconds: 650),
                          curve: Curves.easeOutCubic,
                          builder: (context, v, _) => FractionallySizedBox(
                            widthFactor: v,
                            heightFactor: 1,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: accent,
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (names.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 1),
                        child: Icon(Icons.person_rounded, size: 14, color: OrgColors.muted),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: m.Text(names.join(', '),
                            style: const TextStyle(color: OrgColors.muted, fontSize: 12.5, height: 1.35)),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "5 of 12 voted", with a thin bar.
class _Turnout extends StatelessWidget {
  const _Turnout({required this.voted, required this.of});

  final int voted;
  final int of;

  @override
  Widget build(BuildContext context) {
    final share = of == 0 ? 0.0 : (voted / of).clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          m.Text(tr('$voted of $of voted'),
              style: const TextStyle(color: OrgColors.text, fontSize: 12.5, fontWeight: FontWeight.w600)),
          const SizedBox(width: 10),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: share,
                minHeight: 5,
                backgroundColor: const Color(0xFFEDE3DB),
                color: OrgColors.brandRed,
              ),
            ),
          ),
          const SizedBox(width: 8),
          m.Text('${(share * 100).round()}%', style: const TextStyle(color: OrgColors.muted, fontSize: 12)),
        ],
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
                            style: const TextStyle(color: OrgColors.warning, fontSize: 12, fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 2),
                          m.Text(p.question,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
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
  const NewPollForm({super.key, this.unitId, this.committee = false});

  /// The committee asking; the secretary's own by default.
  final String? unitId;

  /// Start with "committee members only" picked.
  final bool committee;

  @override
  State<NewPollForm> createState() => _NewPollFormState();
}

class _NewPollFormState extends State<NewPollForm> {
  static const _presets = <(String, List<String>)>[
    ('Yes / No', ['Yes', 'No']),
    ('Yes / No / Not sure', ['Yes', 'No', 'Not sure']),
    ('Agree / Disagree', ['Agree', 'Disagree']),
  ];
  static const _durations = <(String, Duration)>[
    ('1 day', Duration(days: 1)),
    ('3 days', Duration(days: 3)),
    ('1 week', Duration(days: 7)),
  ];

  final _question = TextEditingController();
  final List<TextEditingController> _options = [TextEditingController(), TextEditingController()];
  Duration? _openFor = const Duration(days: 3);
  DateTime? _closesOn;
  late bool _committee = widget.committee && _unit.level != OrgLevel.branch;
  bool _openVote = false;
  bool _saving = false;
  String? _questionError;
  String? _optionsError;

  @override
  void initState() {
    super.initState();
    _question.addListener(_refresh);
    for (final c in _options) {
      c.addListener(_refresh);
    }
  }

  void _refresh() => setState(() {});

  @override
  void dispose() {
    _question.dispose();
    for (final c in _options) {
      c.dispose();
    }
    super.dispose();
  }

  OrgUnit get _unit => widget.unitId == null ? OrgSession.instance.unit : OrgRepository.instance.unit(widget.unitId!);

  DateTime get _closesAt => _closesOn ?? DateTime.now().add(_openFor ?? const Duration(days: 3));

  List<String> get _answers => [for (final c in _options) if (c.text.trim().isNotEmpty) c.text.trim()];

  void _usePreset(List<String> answers) {
    HapticFeedback.selectionClick();
    for (final c in _options) {
      c.dispose();
    }
    _options
      ..clear()
      ..addAll([
        for (final a in answers) TextEditingController(text: tr(a))..addListener(_refresh),
      ]);
    setState(() => _optionsError = null);
  }

  void _addOption() {
    setState(() => _options.add(TextEditingController()..addListener(_refresh)));
  }

  void _removeOption(int i) {
    setState(() => _options.removeAt(i).dispose());
  }

  Future<void> _pickClose() async {
    final now = DateTime.now();
    final day = await showDatePicker(
      context: context,
      initialDate: _closesAt,
      firstDate: now,
      lastDate: now.add(const Duration(days: 60)),
    );
    if (day == null || !mounted) return;
    final time = await showTimePicker(context: context, initialTime: const TimeOfDay(hour: 21, minute: 0));
    if (time == null) return;
    final at = DateTime(day.year, day.month, day.day, time.hour, time.minute);
    if (at.isBefore(now.add(const Duration(minutes: 30)))) {
      if (mounted) showOrgSnack(context, 'Pick a time at least half an hour from now.');
      return;
    }
    setState(() {
      _closesOn = at;
      _openFor = null;
    });
  }

  Future<void> _save() async {
    final q = _question.text.trim();
    final opts = _answers;
    setState(() {
      _questionError = q.length < 3 ? 'Write the question.' : null;
      _optionsError = opts.length < 2
          ? 'Give at least two answers.'
          : opts.toSet().length != opts.length
              ? 'Two answers are the same.'
              : null;
    });
    if (_questionError != null || _optionsError != null) return;
    setState(() => _saving = true);
    try {
      await Polls.instance.start(
        question: q,
        options: opts,
        openFor: _closesAt.difference(DateTime.now()),
        unitId: _unit.id,
        committee: _committee,
        openVote: _openVote,
      );
    } catch (e) {
      debugPrint('start poll: $e');
      if (mounted) {
        setState(() => _saving = false);
        showOrgSnack(context, 'Could not save. Check your connection and try again.');
      }
      return;
    }
    if (!mounted) return;
    HapticFeedback.mediumImpact();
    showTopToast(
      _committee ? 'Committee members have been told and can vote now.' : 'Members can vote now.',
      title: 'Poll started',
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final unit = _unit;
    final seats = {for (final s in unit.seats) s.memberId}.length;
    final branch = unit.level == OrgLevel.branch;
    final answers = _answers;
    final bottom = MediaQuery.paddingOf(context).bottom;
    final who = _committee
        ? tr('$seats committee members can vote and will be notified')
        : tr('Every member in ${unit.name} and below can vote');

    return Scaffold(
      backgroundColor: OrgColors.background,
      appBar: AppBar(
        backgroundColor: OrgColors.background,
        surfaceTintColor: Colors.transparent,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('New poll', style: Lux.serif(size: 19, weight: FontWeight.w600)),
            Text(unit.name, style: const TextStyle(fontFamily: Pal.sansFont, fontFamilyFallback: Pal.sansFallback, color: OrgColors.muted, fontSize: 12.5, fontWeight: FontWeight.w400)),
          ],
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          // 1. The question.
          const _StepTitle(n: 1, title: 'Ask a question'),
          TextField(
            controller: _question,
            minLines: 2,
            maxLines: 4,
            maxLength: 300,
            textCapitalization: TextCapitalization.sentences,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            decoration: orgInput('Question', hint: 'e.g. Shall we hold the protest march on Friday?').copyWith(
              errorText: trn(_questionError),
              alignLabelWithHint: true,
            ),
          ),

          // 2. The answers.
          const SizedBox(height: 10),
          const _StepTitle(n: 2, title: 'Answers'),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final (label, list) in _presets) ...[
                  ActionChip(
                    avatar: const Icon(Icons.bolt_rounded, size: 16, color: OrgColors.brandRed),
                    label: Text(label),
                    onPressed: () => _usePreset(list),
                    backgroundColor: Colors.white,
                    side: const BorderSide(color: OrgColors.line),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    labelStyle: const TextStyle(color: OrgColors.text, fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
          const SizedBox(height: 10),
          for (final (i, c) in _options.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(color: Color(0xFFF7E3DF), shape: BoxShape.circle),
                    child: m.Text('${i + 1}',
                        style: const TextStyle(color: OrgColors.brandRed, fontWeight: FontWeight.w600, fontSize: 13)),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: c,
                      maxLength: 80,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: orgInput(tr('Answer ${i + 1}')).copyWith(counterText: '', isDense: true),
                    ),
                  ),
                  if (_options.length > 2)
                    IconButton(
                      tooltip: tr('Remove'),
                      onPressed: () => _removeOption(i),
                      icon: const Icon(Icons.close_rounded, color: OrgColors.muted),
                    ),
                ],
              ),
            ),
          if (_optionsError != null)
            Padding(
              padding: const EdgeInsets.only(left: 38, bottom: 4),
              child: Text(_optionsError!, style: const TextStyle(color: OrgColors.brandRed, fontSize: 12.5)),
            ),
          if (_options.length < 6)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _addOption,
                style: TextButton.styleFrom(foregroundColor: OrgColors.brandRed),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Add an answer'),
              ),
            ),

          // 3. Who votes.
          if (!branch) ...[
            const SizedBox(height: 10),
            const _StepTitle(n: 3, title: 'Who votes?'),
            _AudienceChoice(
              icon: Icons.groups_rounded,
              title: 'Committee members only',
              detail: tr('$seats people on ${unit.name}'),
              selected: _committee,
              onTap: () => setState(() => _committee = true),
            ),
            const SizedBox(height: 8),
            _AudienceChoice(
              icon: Icons.diversity_3_rounded,
              title: 'All members below',
              detail: tr('Every member in ${unit.name} and the committees and branches under it'),
              selected: !_committee,
              onTap: () => setState(() {
                _committee = false;
                _openVote = false;
              }),
            ),
            if (_committee) ...[
              const SizedBox(height: 8),
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: _openVote ? OrgColors.warning : OrgColors.line),
                ),
                child: SwitchListTile(
                  value: _openVote,
                  onChanged: (v) => setState(() => _openVote = v),
                  activeThumbColor: Colors.white,
                  activeTrackColor: OrgColors.brandRed,
                  secondary: Icon(_openVote ? Icons.visibility_rounded : Icons.lock_rounded,
                      color: _openVote ? OrgColors.warning : OrgColors.muted),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  title: const Text('Open vote', style: TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: const Text('Committee members see who voted for what, like a show of hands.',
                      style: TextStyle(fontSize: 12.5, color: OrgColors.muted)),
                ),
              ),
            ],
          ],

          // 4. When it closes.
          const SizedBox(height: 18),
          _StepTitle(n: branch ? 3 : 4, title: 'Closes'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (label, d) in _durations)
                _choice(label, _closesOn == null && _openFor == d, () => setState(() {
                      _openFor = d;
                      _closesOn = null;
                    })),
              _choice(
                _closesOn == null ? 'Pick a date' : '${formatDayMonth(_closesOn!)}, ${formatTime(_closesOn!)}',
                _closesOn != null,
                _pickClose,
                icon: Icons.event_rounded,
              ),
            ],
          ),
          const SizedBox(height: 6),
          m.Text(
            '${tr('Voting closes')} ${formatDate(_closesAt)}, ${formatTime(_closesAt)}',
            style: const TextStyle(color: OrgColors.muted, fontSize: 12.5),
          ),

          // How it will look.
          const SizedBox(height: 22),
          Row(
            children: [
              const Icon(Icons.visibility_outlined, size: 16, color: OrgColors.muted),
              const SizedBox(width: 6),
              Text('How members will see it',
                  style: Lux.serif(size: 15, weight: FontWeight.w600, color: OrgColors.muted)),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: OrgColors.card,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: OrgColors.line, style: BorderStyle.solid),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                m.Text(
                  _question.text.trim().isEmpty ? tr('Your question') : _question.text.trim(),
                  style: Lux.serif(
                    size: 17,
                    weight: FontWeight.w600,
                    color: _question.text.trim().isEmpty ? OrgColors.muted : OrgColors.text,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _Tag(
                      icon: _committee ? Icons.groups_rounded : Icons.public_rounded,
                      text: _committee ? 'Committee members' : 'All members',
                      color: OrgColors.muted,
                    ),
                    _Tag(
                      icon: _openVote ? Icons.visibility_rounded : Icons.lock_rounded,
                      text: _openVote ? 'Open vote' : 'Secret vote',
                      color: _openVote ? OrgColors.warning : OrgColors.muted,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                for (final a in (answers.isEmpty ? [tr('Answer 1'), tr('Answer 2')] : answers))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: _VoteOption(label: a, busy: false),
                  ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: Container(
        padding: EdgeInsets.fromLTRB(16, 10, 16, 10 + bottom),
        decoration: BoxDecoration(
          color: Colors.white,
          boxShadow: [
            BoxShadow(color: const Color(0xFF7A3A2A).withValues(alpha: 0.08), blurRadius: 16, offset: const Offset(0, -4)),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Icon(_committee ? Icons.notifications_active_rounded : Icons.people_alt_rounded,
                    size: 16, color: OrgColors.muted),
                const SizedBox(width: 6),
                Expanded(
                  child: m.Text(who, style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _saving ? null : _save,
                style: orgFilledButton,
                icon: _saving
                    ? const SizedBox(
                        width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white))
                    : const Icon(Icons.how_to_vote_rounded),
                label: const Text('Start the poll'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _choice(String label, bool selected, VoidCallback onTap, {IconData? icon}) => ChoiceChip(
        avatar: icon == null ? null : Icon(icon, size: 16, color: selected ? Colors.white : OrgColors.muted),
        label: Text(label),
        selected: selected,
        onSelected: (_) => onTap(),
        selectedColor: OrgColors.brandRed,
        backgroundColor: Colors.white,
        labelStyle: TextStyle(color: selected ? Colors.white : OrgColors.text, fontWeight: FontWeight.w600),
        side: BorderSide(color: selected ? OrgColors.brandRed : OrgColors.line),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        showCheckmark: false,
      );
}

/// "① Ask a question" over each part of the form.
class _StepTitle extends StatelessWidget {
  const _StepTitle({required this.n, required this.title});

  final int n;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 10),
      child: Row(
        children: [
          Container(
            width: 24,
            height: 24,
            alignment: Alignment.center,
            decoration: const BoxDecoration(color: OrgColors.brandRed, shape: BoxShape.circle),
            child: m.Text('$n', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 12.5)),
          ),
          const SizedBox(width: 10),
          Text(title, style: Lux.serif(size: 18, weight: FontWeight.w600)),
        ],
      ),
    );
  }
}

class _AudienceChoice extends StatelessWidget {
  const _AudienceChoice({
    required this.icon,
    required this.title,
    required this.detail,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String detail;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? const Color(0xFFFDF1EF) : Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: selected ? OrgColors.brandRed : OrgColors.line, width: selected ? 1.6 : 1),
          ),
          child: Row(
            children: [
              Icon(icon, color: selected ? OrgColors.brandRed : OrgColors.muted),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                    const SizedBox(height: 2),
                    m.Text(detail, style: const TextStyle(color: OrgColors.muted, fontSize: 12.5, height: 1.3)),
                  ],
                ),
              ),
              Icon(selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                  color: selected ? OrgColors.brandRed : OrgColors.muted),
            ],
          ),
        ),
      ),
    );
  }
}

/// Under the header: how many polls are open and how many wait for you.
class _Summary extends StatelessWidget {
  const _Summary({required this.open, required this.waiting});

  final int open;
  final int waiting;

  @override
  Widget build(BuildContext context) {
    Widget chip(IconData icon, String text, {bool strong = false}) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: strong ? Colors.white : Colors.white.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: strong ? OrgColors.brandRed : Colors.white),
              const SizedBox(width: 6),
              m.Text(text,
                  style: TextStyle(
                    color: strong ? OrgColors.brandRed : Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  )),
            ],
          ),
        );
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        chip(Icons.how_to_vote_rounded, tr('$open open')),
        if (waiting > 0) chip(Icons.touch_app_rounded, tr('$waiting waiting for your vote'), strong: true)
        else chip(Icons.lock_rounded, tr('Votes are secret unless marked open')),
      ],
    );
  }
}

/// On a closed poll: what was decided.
class _ResultBanner extends StatelessWidget {
  const _ResultBanner({required this.poll});

  final Poll poll;

  @override
  Widget build(BuildContext context) {
    final counts = poll.counts ?? const <int>[];
    final total = poll.total ?? 0;
    final top = counts.isEmpty ? 0 : counts.reduce((a, b) => a > b ? a : b);
    final winners = [for (final (i, c) in counts.indexed) if (c == top) i];
    final String text;
    final Color color;
    if (total == 0) {
      text = tr('No one voted');
      color = OrgColors.muted;
    } else if (winners.length > 1) {
      text = tr('Tie between ${[for (final i in winners) poll.options[i]].join(' and ')}');
      color = OrgColors.warning;
    } else {
      text = tr('Decided: ${poll.options[winners.first]} ($top of $total votes)');
      color = OrgColors.success;
    }
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(14)),
      child: Row(
        children: [
          Icon(total == 0 ? Icons.remove_circle_outline_rounded : Icons.emoji_events_rounded, color: color, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: m.Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w600, fontSize: 13)),
          ),
        ],
      ),
    );
  }
}

/// For the secretary of an open committee poll: who hasn't voted, and a
/// reminder to them.
class _ChaseVotes extends StatefulWidget {
  const _ChaseVotes({required this.poll});

  final Poll poll;

  @override
  State<_ChaseVotes> createState() => _ChaseVotesState();
}

class _ChaseVotesState extends State<_ChaseVotes> {
  List<String>? _names;
  bool _open = false;
  bool _loading = false;
  bool _reminding = false;

  Future<void> _toggle() async {
    setState(() => _open = !_open);
    if (_open && _names == null) {
      setState(() => _loading = true);
      try {
        final n = await Polls.instance.pending(widget.poll);
        if (mounted) setState(() => _names = n);
      } catch (e) {
        debugPrint('poll_pending: $e');
      }
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _remind() async {
    setState(() => _reminding = true);
    try {
      final n = await Polls.instance.remind(widget.poll);
      showTopToast(n == 1 ? '1 member was reminded.' : '$n members were reminded.', title: 'Reminder sent');
    } catch (e) {
      debugPrint('remind_poll: $e');
      showTopToast('Check the internet connection and try again.', title: 'Could not send', kind: ToastKind.error);
    }
    if (mounted) setState(() => _reminding = false);
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.poll;
    final left = (p.eligible ?? 0) - (p.total ?? 0);
    final reminded = p.remindedAt;
    return Container(
      margin: const EdgeInsets.only(top: 4, bottom: 6),
      decoration: BoxDecoration(color: OrgColors.fill, borderRadius: BorderRadius.circular(14)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: _toggle,
                  borderRadius: BorderRadius.circular(14),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
                    child: Row(
                      children: [
                        const Icon(Icons.hourglass_bottom_rounded, size: 16, color: OrgColors.warning),
                        const SizedBox(width: 6),
                        Flexible(
                          child: m.Text(tr('$left not voted yet'),
                              style: const TextStyle(
                                  color: OrgColors.text, fontWeight: FontWeight.w600, fontSize: 13)),
                        ),
                        Icon(_open ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                            size: 20, color: OrgColors.muted),
                      ],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: p.canRemindNow
                    ? FilledButton.tonalIcon(
                        onPressed: _reminding ? null : _remind,
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFFF7E3DF),
                          foregroundColor: OrgColors.brandRed,
                          visualDensity: VisualDensity.compact,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        icon: _reminding
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(strokeWidth: 2, color: OrgColors.brandRed))
                            : const Icon(Icons.notifications_active_rounded, size: 16),
                        label: const Text('Remind', style: TextStyle(fontWeight: FontWeight.w600)),
                      )
                    : Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: m.Text(
                          tr('Reminded ${formatTime(reminded!)}'),
                          style: const TextStyle(color: OrgColors.muted, fontSize: 12),
                        ),
                      ),
              ),
            ],
          ),
          if (_open)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: _loading
                  ? const LinearProgressIndicator(minHeight: 2, color: OrgColors.brandRed)
                  : Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final n in _names ?? const <String>[])
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: OrgColors.line),
                            ),
                            child: m.Text(n, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                          ),
                      ],
                    ),
            ),
        ],
      ),
    );
  }
}
