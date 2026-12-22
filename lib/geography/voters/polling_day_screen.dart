import 'dart:async';

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../backend/backend.dart';
import '../../home/page_bar.dart';
import '../../home/party_style.dart';
import '../../l10n/l10n.dart';
import '../../organisation/org_ui.dart';
import '../../organisation/utils/org_format.dart' show formatDate, formatIndian, formatTime;
import '../../organisation/widgets/top_toast.dart' show ToastKind;

// Polling day (voters plan, step 5): the booth team ticks who has voted, in
// roll order, and sees who among ours has not voted yet. A tick counts for
// today only, so the next election starts clean. Only those who update the
// booth's voters can tick; others see the counts and lists.

int _n(Object? v) => v == null ? 0 : (v as num).toInt();

class PollCounts {
  PollCounts(Map<String, dynamic>? c)
      : voters = _n(c?['voters']),
        voted = _n(c?['voted']),
        ours = _n(c?['ours']),
        oursVoted = _n(c?['ours_voted']),
        canWin = _n(c?['can_win']),
        canWinVoted = _n(c?['can_win_voted']);

  final int voters;
  final int voted;
  final int ours;
  final int oursVoted;
  final int canWin;
  final int canWinVoted;
}

class PollVoter {
  PollVoter(Map<String, dynamic> r)
      : id = r['id'] as String,
        serial = _n(r['serial_no']),
        name = r['name'] as String? ?? '',
        nameEn = r['name_en'] as String?,
        house = r['house'] as String? ?? '',
        age = (r['age'] as num?)?.toInt(),
        gender = r['gender'] as String?,
        side = r['side'] as String?,
        votedAt = r['voted_at'] == null ? null : DateTime.parse('${r['voted_at']}').toLocal(),
        canMark = r['can_mark'] as bool? ?? false;

  final String id;
  final int serial;
  final String name;
  final String? nameEn;
  final String house;
  final int? age;
  final String? gender;
  final String? side;
  DateTime? votedAt;
  final bool canMark;
}

class BoothPoll {
  BoothPoll(Map<String, dynamic> j)
      : canMark = j['can_mark'] as bool? ?? false,
        counts = PollCounts((j['counts'] as Map?)?.cast<String, dynamic>()),
        total = _n(j['total']),
        rows = [for (final r in (j['rows'] as List? ?? const [])) PollVoter((r as Map).cast<String, dynamic>())];

  final bool canMark;
  final PollCounts counts;
  final int total;
  final List<PollVoter> rows;

  static Future<BoothPoll> load(String partId,
          {String show = 'ours', bool? voted = false, String search = '', int limit = 200, int offset = 0}) async =>
      BoothPoll(((await Backend.db.rpc('booth_poll', params: {
        'p_part': partId,
        'p_show': show,
        'p_voted': voted,
        'p_search': search.trim().isEmpty ? null : search.trim(),
        'p_limit': limit,
        'p_offset': offset,
      })) as Map)
          .cast<String, dynamic>());

  /// Counts only, for the booth page.
  static Future<BoothPoll> loadCounts(String partId) => load(partId, show: 'all', voted: null, limit: 0);

  static Future<void> mark(String voterId, bool voted) =>
      Backend.db.rpc('voter_mark_voted', params: {'p_voter_id': voterId, 'p_voted': voted});
}

Future<void> openPollingDay(BuildContext context, String partId, int partNumber) => Navigator.of(context)
    .push(MaterialPageRoute<void>(builder: (_) => PollingDayScreen(partId: partId, partNumber: partNumber)));

class PollingDayScreen extends StatefulWidget {
  const PollingDayScreen({super.key, required this.partId, required this.partNumber});

  final String partId;
  final int partNumber;

  @override
  State<PollingDayScreen> createState() => _PollingDayScreenState();
}

class _PollingDayScreenState extends State<PollingDayScreen> {
  static const _page = 200;

  String _show = 'ours';
  bool _voted = false;
  final _search = TextEditingController();
  Timer? _debounce;
  int _request = 0;

  PollCounts? _counts;
  bool _canMark = false;
  final List<PollVoter> _rows = [];
  int _total = 0;
  bool _loading = true;
  bool _failed = false;
  final Set<String> _busy = {};

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    final req = ++_request;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final p = await BoothPoll.load(widget.partId, show: _show, voted: _voted, search: _search.text, limit: _page);
      if (!mounted || req != _request) return;
      setState(() {
        _counts = p.counts;
        _canMark = p.canMark;
        _rows
          ..clear()
          ..addAll(p.rows);
        _total = p.total;
        _loading = false;
      });
    } catch (e) {
      debugPrint('booth_poll: $e');
      if (mounted && req == _request) {
        setState(() {
          _loading = false;
          _failed = true;
        });
      }
    }
  }

  Future<void> _more() async {
    final req = _request;
    setState(() => _loading = true);
    try {
      final p = await BoothPoll.load(widget.partId,
          show: _show, voted: _voted, search: _search.text, limit: _page, offset: _rows.length);
      if (!mounted || req != _request) return;
      setState(() {
        _rows.addAll(p.rows);
        _total = p.total;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _searchChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), _reload);
  }

  /// Ticks (or unticks) one voter; the row leaves the list it no longer fits.
  Future<void> _mark(PollVoter v, bool voted) async {
    if (_busy.contains(v.id)) return;
    setState(() => _busy.add(v.id));
    try {
      await BoothPoll.mark(v.id, voted);
      if (!mounted) return;
      setState(() {
        _busy.remove(v.id);
        _rows.removeWhere((x) => x.id == v.id);
        _total = _total > 0 ? _total - 1 : 0;
        final c = _counts;
        if (c != null) {
          final d = voted ? 1 : -1;
          _counts = PollCounts({
            'voters': c.voters,
            'voted': c.voted + d,
            'ours': c.ours,
            'ours_voted': c.oursVoted + (v.side == 'ours' ? d : 0),
            'can_win': c.canWin,
            'can_win_voted': c.canWinVoted + (v.side == 'can_win' ? d : 0),
          });
        }
      });
      final messenger = ScaffoldMessenger.of(context);
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(SnackBar(
        duration: const Duration(seconds: 4),
        behavior: SnackBarBehavior.floating,
        content: m.Text('${tr('Roll no.')} ${v.serial} · ${tr(voted ? 'marked as voted' : 'tick removed')}'),
        action: SnackBarAction(
          label: tr('Undo'),
          textColor: Colors.white,
          onPressed: () async {
            try {
              await BoothPoll.mark(v.id, !voted);
            } catch (_) {}
            if (mounted) _reload();
          },
        ),
      ));
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy.remove(v.id));
      final msg = e is PostgrestException && e.message.isNotEmpty ? e.message : 'Please try again.';
      showOrgSnack(context, msg, kind: ToastKind.error, title: 'Not saved');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _counts;
    return Scaffold(
      backgroundColor: Pal.page,
      appBar: palAppBar('Polling day',
          subtitle: '${tr('Booth')} ${widget.partNumber} · ${formatDate(DateTime.now())}'),
      body: RefreshIndicator(
        color: Pal.red,
        onRefresh: _reload,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(16, 6, 16, 40 + MediaQuery.paddingOf(context).bottom),
          children: [
            if (c != null) _CountsCard(counts: c),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (key, label, count) in [
                  ('ours', 'Ours', c?.ours),
                  ('can_win', 'Can win', c?.canWin),
                  ('all', 'Everyone', c?.voters),
                ])
                  ChoiceChip(
                    selected: _show == key,
                    showCheckmark: false,
                    selectedColor: Pal.red,
                    backgroundColor: Colors.white,
                    side: BorderSide(color: _show == key ? Pal.red : Pal.line),
                    labelStyle: TextStyle(
                        color: _show == key ? Colors.white : Pal.ink, fontWeight: FontWeight.w600, fontSize: 13),
                    label: Text(count == null ? tr(label) : '${tr(label)} · ${formatIndian(count)}'),
                    onSelected: (_) {
                      setState(() => _show = key);
                      _reload();
                    },
                  ),
              ],
            ),
            const SizedBox(height: 10),
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('Not voted yet'), icon: Icon(Icons.schedule_rounded)),
                ButtonSegment(value: true, label: Text('Voted'), icon: Icon(Icons.how_to_vote_rounded)),
              ],
              selected: {_voted},
              showSelectedIcon: false,
              style: SegmentedButton.styleFrom(
                selectedBackgroundColor: Pal.redSoft,
                selectedForegroundColor: Pal.red,
                side: const BorderSide(color: Pal.line),
              ),
              onSelectionChanged: (s) {
                setState(() => _voted = s.first);
                _reload();
              },
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _search,
              onChanged: _searchChanged,
              autocorrect: false,
              keyboardType: TextInputType.text,
              decoration: InputDecoration(
                hintText: tr('Roll number or name'),
                prefixIcon: const Icon(Icons.search_rounded, color: Pal.muted),
                filled: true,
                fillColor: Colors.white,
                isDense: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Pal.line)),
                enabledBorder:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Pal.line)),
              ),
            ),
            const SizedBox(height: 12),
            if (_failed)
              PaperCard(
                onTap: _reload,
                child: const EmptyHint(icon: Icons.cloud_off_rounded, message: 'Could not load. Tap to try again.'),
              )
            else if (_rows.isEmpty && _loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 40),
                child: Center(child: CircularProgressIndicator(color: Pal.red, strokeWidth: 2.5)),
              )
            else if (_rows.isEmpty)
              PaperCard(
                child: EmptyHint(
                  icon: _voted ? Icons.how_to_vote_outlined : Icons.check_circle_outline_rounded,
                  message: _search.text.trim().isNotEmpty
                      ? 'No one found.'
                      : _voted
                          ? 'No one is marked as voted yet.'
                          : _show == 'all'
                              ? 'Everyone has voted.'
                              : (_show == 'ours' ? (c?.ours ?? 0) : (c?.canWin ?? 0)) == 0
                                  ? 'No one in this booth is noted on this side yet. Sides are noted on house visits.'
                                  : 'Everyone on this list has voted.',
                ),
              )
            else ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                child: Text(
                  '${formatIndian(_total)} ${tr(_voted ? 'voted' : 'not voted yet')} · ${tr('roll order')}',
                  style: const TextStyle(color: Pal.muted, fontSize: 12.5),
                ),
              ),
              PaperCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (var i = 0; i < _rows.length; i++) ...[
                      if (i > 0) const Divider(height: 1, indent: 64, endIndent: 12, color: Pal.line),
                      _VoterRow(
                        v: _rows[i],
                        busy: _busy.contains(_rows[i].id),
                        canMark: _canMark && _rows[i].canMark,
                        onMark: (voted) => _mark(_rows[i], voted),
                      ),
                    ],
                  ],
                ),
              ),
              if (_rows.length < _total)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: OutlinedButton(
                    onPressed: _loading ? null : _more,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Pal.red,
                      side: const BorderSide(color: Pal.line),
                      minimumSize: const Size.fromHeight(44),
                    ),
                    child: Text('${tr('Show more')} (${formatIndian(_total - _rows.length)})'),
                  ),
                ),
            ],
            const SizedBox(height: 14),
            if (!_canMark)
              const _Note(icon: Icons.visibility_outlined, text: 'You can see the lists. The booth secretary, the branch secretary and the voter admin tick who voted.'),
            const _Note(icon: Icons.today_rounded, text: 'Ticks count for today only. The next election starts clean.'),
            const _Note(icon: Icons.lock_outline_rounded, text: 'Keep what you see private. Every voter list opened is recorded.'),
          ],
        ),
      ),
    );
  }
}

class _CountsCard extends StatelessWidget {
  const _CountsCard({required this.counts});

  final PollCounts counts;

  static String _pct(int a, int b) => b == 0 ? '0%' : '${(a * 100 / b).round()}%';

  @override
  Widget build(BuildContext context) {
    final c = counts;
    Widget stat(String value, String label) => Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(value, maxLines: 1, style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w700)),
              Text(label, style: TextStyle(color: Colors.white.withValues(alpha: 0.82), fontSize: 12)),
            ],
          ),
        );
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      decoration: BoxDecoration(gradient: Pal.hero, borderRadius: BorderRadius.circular(22)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              stat('${formatIndian(c.voted)} / ${formatIndian(c.voters)}', tr('Voted')),
              stat(c.ours == 0 ? '–' : '${formatIndian(c.oursVoted)} / ${formatIndian(c.ours)}', tr('Ours voted')),
              stat(c.canWin == 0 ? '–' : '${formatIndian(c.canWinVoted)} / ${formatIndian(c.canWin)}', tr('Can win voted')),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: c.voters == 0 ? 0 : c.voted / c.voters,
              minHeight: 7,
              color: Colors.white,
              backgroundColor: Colors.white.withValues(alpha: 0.22),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            c.ours == 0
                ? '${_pct(c.voted, c.voters)} ${tr('of the booth has voted')}'
                : '${formatIndian(c.ours - c.oursVoted)} ${tr('of ours still to vote')}',
            style: TextStyle(color: Colors.white.withValues(alpha: 0.9), fontSize: 12.5, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

class _VoterRow extends StatelessWidget {
  const _VoterRow({required this.v, required this.busy, required this.canMark, required this.onMark});

  final PollVoter v;
  final bool busy;
  final bool canMark;
  final ValueChanged<bool> onMark;

  @override
  Widget build(BuildContext context) {
    final voted = v.votedAt != null;
    final g = switch (v.gender) { 'male' => tr('M'), 'female' => tr('F'), _ => '' };
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: voted ? const Color(0xFFE6F4EC) : Pal.redSoft, shape: BoxShape.circle),
            child: m.Text('${v.serial}',
                style: TextStyle(
                    color: voted ? const Color(0xFF1E6B3E) : Pal.red, fontSize: 13.5, fontWeight: FontWeight.w800)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                m.Text(v.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Pal.ink, fontSize: 14.5, fontWeight: FontWeight.w700)),
                m.Text(
                  [
                    if (v.house.isNotEmpty) v.house,
                    if (v.age != null) '${v.age}${g.isEmpty ? '' : ' $g'}',
                    if (voted) '${tr('voted')} ${formatTime(v.votedAt!)}',
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Pal.muted, fontSize: 12.5),
                ),
              ],
            ),
          ),
          if (canMark) ...[
            const SizedBox(width: 6),
            if (busy)
              const SizedBox(
                width: 36,
                height: 36,
                child: Padding(
                  padding: EdgeInsets.all(8),
                  child: CircularProgressIndicator(strokeWidth: 2.2, color: Pal.red),
                ),
              )
            else if (voted)
              IconButton(
                tooltip: tr('Remove tick'),
                onPressed: () => onMark(false),
                icon: const Icon(Icons.undo_rounded, color: Pal.muted),
              )
            else
              FilledButton.icon(
                onPressed: () => onMark(true),
                style: FilledButton.styleFrom(
                  backgroundColor: Pal.red,
                  visualDensity: VisualDensity.compact,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(99)),
                ),
                icon: const Icon(Icons.check_rounded, size: 17),
                label: const Text('Voted'),
              ),
          ],
        ],
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8, left: 4, right: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 15, color: Pal.muted),
            const SizedBox(width: 8),
            Expanded(child: Text(text, style: const TextStyle(color: Pal.muted, fontSize: 12.5, height: 1.4))),
          ],
        ),
      );
}
