import 'dart:async';

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;

import '../../home/page_bar.dart';
import '../../home/party_style.dart';
import '../../l10n/l10n.dart';
import '../../organisation/org_ui.dart';
import '../../organisation/utils/org_format.dart' show formatIndian;
import '../geo_repository.dart';
import 'booth_pick_screens.dart' show BoothPicks, BoothSplit, BoothSplitScreen;
import 'polling_day_screen.dart';
import 'voter_data.dart';
import 'voter_demo.dart' show voterRpc;
import 'voter_list_screen.dart';

// The branch dashboard (voters plan, step 3): one page that tells a branch,
// or a booth, where it stands. Every bar opens the list of those voters.
// Numbers only: names are behind the lists, for those who may see them.

/// Counts for a branch or a booth, from `voter_dashboard`.
class VoterDashboard {
  VoterDashboard.fromJson(Map<String, dynamic> j)
      : voters = _n(j['voters']),
        houses = _n(j['houses']),
        visited = _n(j['visited']),
        side = _map(j['side']),
        gender = _map(j['gender']),
        age = _map(j['age']),
        community = _map(j['community']),
        job = _map(j['job']),
        polling = _map(j['polling']),
        booths = [
          for (final b in (j['booths'] as List? ?? const []))
            DashBooth(
              (b as Map)['part_id'] as String,
              _n(b['part_number']),
              _n(b['ac_number']),
              _n(b['voters']),
              _n(b['visited']),
              _n(b['ours']),
              _n(b['noted']),
            ),
        ];

  static int _n(Object? v) => v == null ? 0 : (v as num).toInt();
  static Map<String, int> _map(Object? v) => {
        for (final e in ((v as Map?) ?? const {}).entries) '${e.key}': _n(e.value),
      };

  final int voters;
  final int houses;
  final int visited;
  final Map<String, int> side;
  final Map<String, int> gender;
  final Map<String, int> age;
  final Map<String, int> community;
  final Map<String, int> job;
  final Map<String, int> polling;
  final List<DashBooth> booths;

  /// Voters whose side is noted.
  int get sideNoted => voters - (side['none'] ?? 0);

  static Future<VoterDashboard> load(VoterScope scope) async {
    final r = await voterRpc('voter_dashboard', params: {
      'p_branch_id': scope.branchId,
      'p_part_id': scope.partId,
    });
    return VoterDashboard.fromJson(Map<String, dynamic>.from(r as Map));
  }
}

class DashBooth {
  const DashBooth(this.partId, this.partNumber, this.acNumber, this.voters, this.visited, this.ours, this.noted);

  final String partId;
  final int partNumber;
  final int acNumber;
  final int voters;
  final int visited;
  final int ours;
  final int noted;
}

/// Opens the dashboard of a branch ([VoterScope.branch]) or a booth ([VoterScope.booth]).
Future<void> openVoterDashboard(BuildContext context, VoterScope scope, String title) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => VoterDashboardScreen(scope: scope, title: title)));

class VoterDashboardScreen extends StatefulWidget {
  const VoterDashboardScreen({super.key, required this.scope, required this.title});

  final VoterScope scope;
  final String title;

  @override
  State<VoterDashboardScreen> createState() => _VoterDashboardScreenState();
}

class _VoterDashboardScreenState extends State<VoterDashboardScreen> {
  VoterDashboard? _d;
  bool _failed = false;

  // A booth's page also shows its branches, booth secretary and polling day.
  BoothSplit? _split;
  BoothPoll? _poll;

  /// "Ours" as a share only from this many noted voters, so a few visits
  /// don't mislead.
  static const _enough = 50;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final part = widget.scope.partId;
    if (part != null) {
      // Extras for the booth page; the page works without them.
      unawaited(BoothPicks.split(part).then((s) {
        if (mounted) setState(() => _split = s);
      }).catchError((Object e) {
        debugPrint('booth_split: $e');
      }));
      unawaited(BoothPoll.loadCounts(part).then((p) {
        if (mounted) setState(() => _poll = p);
      }).catchError((Object e) {
        debugPrint('booth_poll: $e');
      }));
    }
    try {
      final d = await VoterDashboard.load(widget.scope);
      if (mounted) {
        setState(() {
          _d = d;
          _failed = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _go(Widget page) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
    if (mounted) _load();
  }

  /// The booth page's own cards: who works the booth, and polling day.
  List<Widget> _boothCards() {
    final s = _split;
    final p = _poll;
    final part = widget.scope.partId!;
    final settle = s?.streets.where((x) => x.settle).toList() ?? const [];
    return [
      if (s != null) ...[
        const SizedBox(height: 14),
        PaperCard(
          onTap: () => _go(BoothSplitScreen(partId: part)),
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: Text(tr('Who works this booth'), style: Pal.serif(size: 16, weight: FontWeight.w600))),
                  const Icon(Icons.chevron_right_rounded, color: Pal.muted),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(s.secretary == null ? Icons.person_outline_rounded : Icons.person_rounded,
                      size: 17, color: s.secretary == null ? Pal.red : Pal.ink),
                  const SizedBox(width: 6),
                  Expanded(
                    child: s.secretary == null
                        ? Text(tr('No booth secretary yet'),
                            style: const TextStyle(color: Pal.red, fontSize: 13.5, fontWeight: FontWeight.w600))
                        : m.Text('${tr('Booth secretary')}: ${s.secretary}',
                            style: const TextStyle(color: Pal.ink, fontSize: 13.5, fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              for (final b in s.branches)
                _Row(
                  label: s.streets.length > 1 && b.sections != null
                      ? '${tr(b.name)} · ${b.sections!.length == 1 ? '${tr('Street')} ${b.sections!.first}' : '${tr('Streets')} ${b.sections!.join(', ')}'}'
                      : tr(b.name),
                  count: b.voters,
                ),
              for (final x in settle)
                _Row(label: '${tr('To settle')} · ${tr('Street')} ${x.number}', count: x.voters, color: Pal.red),
              if (s.noBranchVoters > 0) _Row(label: 'No branch yet', count: s.noBranchVoters, color: Pal.red),
              if (s.branches.isEmpty)
                const Text('No branch has picked this booth yet.', style: TextStyle(color: Pal.muted, fontSize: 13)),
            ],
          ),
        ),
      ],
      if (p != null) ...[
        const SizedBox(height: 14),
        PaperCard(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: Text(tr('Polling day'), style: Pal.serif(size: 16, weight: FontWeight.w600))),
                  Text(tr('today'), style: const TextStyle(color: Pal.muted, fontSize: 12)),
                ],
              ),
              const SizedBox(height: 8),
              _Row(label: 'Voted', count: p.counts.voted),
              _Row(
                label: 'Ours not voted yet',
                count: p.counts.ours - p.counts.oursVoted,
                color: Pal.red,
                onTap: _names ? () => _go(PollingDayScreen(partId: part, partNumber: _split?.partNumber ?? 0)) : null,
              ),
              if (_names) ...[
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: () => _go(PollingDayScreen(partId: part, partNumber: _split?.partNumber ?? 0)),
                style: FilledButton.styleFrom(
                  backgroundColor: Pal.red,
                  minimumSize: const Size.fromHeight(46),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                icon: Icon(p.canMark ? Icons.how_to_vote_rounded : Icons.list_alt_rounded, size: 18),
                label: Text(p.canMark ? 'Mark who voted' : 'See who voted'),
              ),
              ],
            ],
          ),
        ),
      ],
    ];
  }

  /// Names are behind the lists; above the local committee, numbers only.
  static bool _names = true;

  Future<void> _list(String label, VoterFilter filter) async {
    if (!_names) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => VoterListScreen(scope: widget.scope, title: '${tr(label)} · ${widget.title}', filter: filter),
    ));
    if (mounted) _load();
  }

  static String _pct(int part, int whole) => whole == 0 ? '0%' : '${(part * 100 / whole).round()}%';

  @override
  Widget build(BuildContext context) {
    _names = GeoRepository.instance.seesVoterNames;
    final d = _d;
    return Scaffold(
      backgroundColor: Pal.page,
      appBar: palAppBar(widget.title,
          subtitle: (_split?.station.isNotEmpty ?? false) ? _split!.station : tr('Voters at a glance')),
      body: RefreshIndicator(
        color: Pal.red,
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(16, 6, 16, 40 + MediaQuery.paddingOf(context).bottom),
          children: d == null
              ? [
                  if (_failed)
                    PaperCard(
                      onTap: _load,
                      child: const EmptyHint(icon: Icons.cloud_off_rounded, message: 'Could not load. Tap to try again.'),
                    )
                  else
                    const Padding(
                      padding: EdgeInsets.only(top: 80),
                      child: Center(child: CircularProgressIndicator(color: Pal.red)),
                    ),
                ]
              : _content(d),
        ),
      ),
    );
  }

  List<Widget> _content(VoterDashboard d) {
    if (d.voters == 0) {
      return const [
        PaperCard(
          child: EmptyHint(
            icon: Icons.how_to_vote_outlined,
            message: 'No voters here yet. They show once the roll is loaded and houses are linked.',
          ),
        ),
      ];
    }
    final ours = d.side['ours'] ?? 0;
    final oursText = d.sideNoted >= _enough ? _pct(ours, d.sideNoted) : formatIndian(ours);
    final gap = const SizedBox(height: 14);
    return [
      _Hero(
        stats: [
          (formatIndian(d.voters), 'Voters'),
          (formatIndian(d.houses), 'Houses'),
          (_pct(d.visited, d.voters), 'Visited'),
          (oursText, 'Ours'),
        ],
        note: d.sideNoted < _enough
            ? tr('"Ours" shows as a share once 50 voters are noted.')
            : '${formatIndian(d.sideNoted)} ${tr('voters noted so far')}',
      ),
      if (_names) ...[
      const SizedBox(height: 12),
      Row(
        children: [
          Expanded(
            child: FilledButton.icon(
              onPressed: () => _list('All voters', const VoterFilter()),
              style: FilledButton.styleFrom(
                backgroundColor: Pal.red,
                minimumSize: const Size.fromHeight(46),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              icon: const Icon(Icons.list_alt_rounded, size: 18),
              label: const Text('All voters'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => _list('Not visited', const VoterFilter(updated: false)),
              style: OutlinedButton.styleFrom(
                foregroundColor: Pal.red,
                side: const BorderSide(color: Pal.line),
                minimumSize: const Size.fromHeight(46),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              icon: const Icon(Icons.directions_walk_rounded, size: 18),
              label: Text('${tr('Not visited')} ${formatIndian(d.voters - d.visited)}'),
            ),
          ),
        ],
      ),
      ],
      if (widget.scope.partId != null) ..._boothCards(),
      gap,
      _Card(
        title: 'Which side',
        trailing: '${formatIndian(d.sideNoted)} ${tr('noted')}',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _StackBar(parts: [
              for (final s in VoterSide.values) (d.side[s.db] ?? 0, s.color),
              (d.side['none'] ?? 0, const Color(0xFFEDE6E2)),
            ]),
            const SizedBox(height: 8),
            for (final s in VoterSide.values)
              _Row(
                dot: s.color,
                label: s.label,
                count: d.side[s.db] ?? 0,
                share: d.sideNoted >= _enough ? _pct(d.side[s.db] ?? 0, d.sideNoted) : null,
                onTap: () => _list(s.label, VoterFilter(side: s.db)),
              ),
            _Row(
              dot: const Color(0xFFD8CEC8),
              label: 'Not noted yet',
              count: d.side['none'] ?? 0,
              muted: true,
              onTap: () => _list('Side not noted', const VoterFilter(side: 'none')),
            ),
          ],
        ),
      ),
      gap,
      _Card(
        title: 'Gender',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _StackBar(parts: [
              (d.gender['male'] ?? 0, const Color(0xFF534AB7)),
              (d.gender['female'] ?? 0, const Color(0xFFD4537E)),
              (d.gender['third_gender'] ?? 0, const Color(0xFF1D9E75)),
            ]),
            const SizedBox(height: 8),
            for (final (key, label, color) in const [
              ('male', 'Men', Color(0xFF534AB7)),
              ('female', 'Women', Color(0xFFD4537E)),
              ('third_gender', 'Third gender', Color(0xFF1D9E75)),
            ])
              if ((d.gender[key] ?? 0) > 0 || key != 'third_gender')
                _Row(
                  dot: color,
                  label: label,
                  count: d.gender[key] ?? 0,
                  share: _pct(d.gender[key] ?? 0, d.voters),
                  onTap: () => _list(label, VoterFilter(gender: key)),
                ),
          ],
        ),
      ),
      gap,
      _Card(
        title: 'Age',
        child: _AgeBars(
          groups: [
            for (final (key, min, max) in const [
              ('18-25', 18, 25),
              ('26-40', 26, 40),
              ('41-55', 41, 55),
              ('56-70', 56, 70),
              ('71+', 71, null),
            ])
              (key, d.age[key] ?? 0, () => _list('${tr('Age')} $key', VoterFilter(ageMin: min, ageMax: max))),
          ],
        ),
      ),
      gap,
      _Card(
        title: 'Community',
        trailing: tr('Only as told'),
        child: Column(
          children: [
            for (final c in VoterCommunity.values)
              _Row(
                dot: switch (c) {
                  VoterCommunity.hindu => const Color(0xFF7F77DD),
                  VoterCommunity.muslim => const Color(0xFF1D9E75),
                  VoterCommunity.christian => const Color(0xFF378ADD),
                  VoterCommunity.other => const Color(0xFF878787),
                  VoterCommunity.notTold => const Color(0xFFB3B3B3),
                },
                label: c.label,
                count: d.community[c.db] ?? 0,
                onTap: () => _list(c.label, VoterFilter(community: c.db)),
              ),
            _Row(
              dot: const Color(0xFFD8CEC8),
              label: 'Not noted yet',
              count: d.community['none'] ?? 0,
              muted: true,
              onTap: () => _list('Community not noted', const VoterFilter(community: 'none')),
            ),
          ],
        ),
      ),
      gap,
      _Card(
        title: 'Job',
        child: Column(
          children: [
            for (final j in [...VoterJob.values]..sort((a, b) => (d.job[b.db] ?? 0).compareTo(d.job[a.db] ?? 0)))
              if ((d.job[j.db] ?? 0) > 0)
                _Row(label: j.label, count: d.job[j.db] ?? 0, onTap: () => _list(j.label, VoterFilter(job: j.db))),
            if ((d.job['other'] ?? 0) > 0)
              _Row(label: 'Other', count: d.job['other'] ?? 0, onTap: () => _list('Other job', const VoterFilter(job: 'other'))),
            _Row(
              label: 'Not noted yet',
              count: d.job['none'] ?? 0,
              muted: true,
              onTap: () => _list('Job not noted', const VoterFilter(job: 'none')),
            ),
          ],
        ),
      ),
      gap,
      _Card(
        title: 'For polling day',
        child: Column(
          children: [
            _Row(label: 'Will vote', count: d.polling['will_vote'] ?? 0),
            _Row(
              label: 'Need transport',
              count: d.polling['transport'] ?? 0,
              onTap: () => _list('Need transport', const VoterFilter(need: 'transport')),
            ),
            _Row(
              label: 'Home voting',
              count: d.polling['home_vote'] ?? 0,
              onTap: () => _list('Home voting', const VoterFilter(need: 'home_vote')),
            ),
            _Row(
              label: 'Away, coming to vote',
              count: d.polling['abroad_coming'] ?? 0,
              onTap: () => _list('Abroad or away', const VoterFilter(status: 'not_here')),
            ),
            _Row(
              label: 'Visit again',
              count: d.polling['visit_again'] ?? 0,
              onTap: () => _list('Visit again', const VoterFilter(need: 'follow_up')),
            ),
            _Row(
              label: 'Died, still on roll',
              count: d.polling['died'] ?? 0,
              onTap: () => _list('Died', const VoterFilter(status: 'died')),
            ),
          ],
        ),
      ),
      if (d.booths.length > 1 || widget.scope.partId == null) ...[
        gap,
        _Card(
          title: 'By booth',
          child: Column(
            children: [
              for (final b in d.booths)
                _BoothRow(
                  booth: b,
                  enough: _enough,
                  onTap: () => openVoterDashboard(context, VoterScope.booth(b.partId), '${tr('Booth')} ${b.partNumber}'),
                ),
            ],
          ),
        ),
      ],
      const SizedBox(height: 14),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.lock_outline_rounded, size: 15, color: Pal.muted),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                  _names
                      ? 'Numbers only. Names are in the lists, for those who work on these voters.'
                      : 'Numbers only. Voter names are seen by the branch and local committees.',
                  style: const TextStyle(color: Pal.muted, fontSize: 12.5, height: 1.4)),
            ),
          ],
        ),
      ),
    ];
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.stats, required this.note});

  final List<(String, String)> stats;
  final String note;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      decoration: BoxDecoration(gradient: Pal.hero, borderRadius: BorderRadius.circular(22)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              for (final (value, label) in stats)
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(value,
                          maxLines: 1,
                          style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700)),
                      Text(label, style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 12)),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Container(height: 1, color: Colors.white.withValues(alpha: 0.18)),
          const SizedBox(height: 8),
          Text(note, style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 12)),
        ],
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.title, this.trailing, required this.child});

  final String title;
  final String? trailing;
  final Widget child;

  @override
  Widget build(BuildContext context) => PaperCard(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text(title, style: Pal.serif(size: 16, weight: FontWeight.w600))),
                if (trailing != null) Text(trailing!, style: const TextStyle(color: Pal.muted, fontSize: 12)),
              ],
            ),
            const SizedBox(height: 10),
            child,
          ],
        ),
      );
}

class _StackBar extends StatelessWidget {
  const _StackBar({required this.parts});

  final List<(int, Color)> parts;

  @override
  Widget build(BuildContext context) {
    final shown = [for (final p in parts) if (p.$1 > 0) p];
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: SizedBox(
        height: 12,
        child: shown.isEmpty
            ? Container(color: const Color(0xFFEDE6E2))
            : Row(children: [for (final (n, c) in shown) Expanded(flex: n, child: Container(color: c))]),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(
      {this.dot, required this.label, required this.count, this.share, this.onTap, this.muted = false, this.color});

  final Color? dot;

  /// Text colour for a row that needs attention (red for "to settle").
  final Color? color;
  final String label;
  final int count;
  final String? share;
  final VoidCallback? onTap;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: count == 0 || !_VoterDashboardScreenState._names ? null : onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            if (dot != null) ...[
              Container(width: 10, height: 10, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: Text(label,
                  style: TextStyle(color: color ?? (muted ? Pal.muted : Pal.ink), fontSize: 14, fontWeight: FontWeight.w500)),
            ),
            if (share != null) ...[
              Text(share!, style: const TextStyle(color: Pal.muted, fontSize: 12.5)),
              const SizedBox(width: 10),
            ],
            Text(formatIndian(count),
                style: TextStyle(color: color ?? (muted ? Pal.muted : Pal.ink), fontSize: 14, fontWeight: FontWeight.w700)),
            SizedBox(
              width: 20,
              child: count > 0 && onTap != null && _VoterDashboardScreenState._names
                  ? const Icon(Icons.chevron_right_rounded, size: 18, color: Pal.muted)
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}

class _AgeBars extends StatelessWidget {
  const _AgeBars({required this.groups});

  final List<(String, int, VoidCallback)> groups;

  @override
  Widget build(BuildContext context) {
    final top = groups.fold(0, (m, g) => g.$2 > m ? g.$2 : m);
    return SizedBox(
      height: 130,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final (label, n, tap) in groups)
            Expanded(
              child: InkWell(
                onTap: n == 0 ? null : tap,
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Text(formatIndian(n), style: const TextStyle(color: Pal.ink, fontSize: 12, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 4),
                      Container(
                        height: top == 0 ? 2 : 2 + 78 * n / top,
                        decoration: const BoxDecoration(
                          color: Color(0xFF1D9E75),
                          borderRadius: BorderRadius.vertical(top: Radius.circular(4)),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(label, style: const TextStyle(color: Pal.muted, fontSize: 11.5)),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _BoothRow extends StatelessWidget {
  const _BoothRow({required this.booth, required this.enough, required this.onTap});

  final DashBooth booth;
  final int enough;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final b = booth;
    final visited = b.voters == 0 ? 0 : (b.visited * 100 / b.voters).round();
    final ours = b.noted >= enough ? '${(b.ours * 100 / b.noted).round()}% ${tr('ours')}' : '${b.ours} ${tr('ours')}';
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${tr('Booth')} ${b.partNumber}',
                      style: const TextStyle(color: Pal.ink, fontSize: 14, fontWeight: FontWeight.w600)),
                  Text('${formatIndian(b.voters)} ${tr('voters')}',
                      style: const TextStyle(color: Pal.muted, fontSize: 12.5)),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text('$visited% ${tr('visited')}',
                    style: const TextStyle(color: Pal.ink, fontSize: 13, fontWeight: FontWeight.w600)),
                Text(ours, style: const TextStyle(color: Pal.red, fontSize: 12.5, fontWeight: FontWeight.w600)),
              ],
            ),
            const SizedBox(width: 4),
            const Icon(Icons.chevron_right_rounded, size: 18, color: Pal.muted),
          ],
        ),
      ),
    );
  }
}
