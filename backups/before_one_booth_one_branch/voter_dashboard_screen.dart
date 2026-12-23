import 'dart:async';

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;

import '../../app_features.dart';
import '../../home/page_bar.dart';
import '../../home/party_style.dart';
import '../../l10n/l10n.dart';
import '../../organisation/org_ui.dart';
import '../../organisation/utils/org_format.dart' show formatIndian;
import '../geo_repository.dart';
import 'booth_pick_screens.dart' show BoothPicks, BoothSplit, BoothSplitScreen;
import 'polling_day_screen.dart';
import 'voter_atlas.dart';
import 'voter_data.dart';
import 'voter_demo.dart' show voterRpc;
import 'voter_home.dart';
import 'voter_list_screen.dart';
import 'voter_report_screen.dart';
import 'voter_who.dart';
import 'voter_widgets.dart' show voterNum, voterPct;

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
  int _loads = 0;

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
      if (AppFeatures.pollingDay) {
        unawaited(BoothPoll.loadCounts(part).then((p) {
          if (mounted) setState(() => _poll = p);
        }).catchError((Object e) {
          debugPrint('booth_poll: $e');
        }));
      }
    }
    try {
      final d = await VoterDashboard.load(widget.scope);
      if (mounted) {
        setState(() {
          _d = d;
          _loads++;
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

  Widget _report() => VoterReportCard(
      onTap: () => _go(VoterReportScreen(scope: widget.scope, title: widget.title)));

  /// One bar, then each side as a small tile with its list.
  Widget _sides(VoterDashboard d) {
    final none = d.side['none'] ?? 0;
    return VoterSection(
      title: 'Which side',
      line: d.sideNoted == 0
          ? tr('No sides noted yet. They come from house visits.')
          : '${voterNum(d.sideNoted)} ${tr('of')} ${voterNum(d.voters)} ${tr('voters noted')}',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (d.sideNoted > 0) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(11),
            child: SizedBox(
              height: 22,
              child: Row(children: [
                for (final s in VoterSide.values)
                  if ((d.side[s.db] ?? 0) > 0)
                    Expanded(
                      flex: d.side[s.db]!,
                      child: Container(margin: const EdgeInsets.only(right: 2), color: s.color),
                    ),
              ]),
            ),
          ),
          const SizedBox(height: 14),
          LayoutBuilder(builder: (context, box) {
            final half = (box.maxWidth - 10) / 2;
            return Wrap(spacing: 10, runSpacing: 10, children: [
              for (final s in VoterSide.values)
                SizedBox(
                  width: half,
                  child: _SideTile(
                    side: s,
                    count: d.side[s.db] ?? 0,
                    share: d.sideNoted >= _enough ? _pct(d.side[s.db] ?? 0, d.sideNoted) : null,
                    onTap: () => _list(s.label, VoterFilter(side: s.db)),
                  ),
                ),
            ]);
          }),
          const SizedBox(height: 6),
        ],
        _Row(
          dot: const Color(0xFFD8CEC8),
          label: 'Not noted yet',
          count: none,
          muted: true,
          onTap: () => _list('Side not noted', const VoterFilter(side: 'none')),
        ),
      ]),
    );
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
          padding: EdgeInsets.fromLTRB(20, 6, 20, 40 + MediaQuery.paddingOf(context).bottom),
          children: d == null
              ? _waiting()
              : _content(d),
        ),
      ),
    );
  }

  List<Widget> _waiting() => [
        if (_failed)
          PaperCard(
            onTap: _load,
            child: const EmptyHint(icon: Icons.cloud_off_rounded, message: 'Could not load. Tap to try again.'),
          )
        else
          const Padding(
            padding: EdgeInsets.only(top: 80, bottom: 80),
            child: Center(child: CircularProgressIndicator(color: Pal.red)),
          ),
      ];

  List<Widget> _byBooth(VoterDashboard d, Widget gap) => [
      if (d.booths.length > 1) ...[
        gap,
        VoterSection(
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
      ];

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
    const gap = SizedBox(height: 38);
    final polling = [
      ('Will vote', d.polling['will_vote'] ?? 0, null),
      ('Need transport', d.polling['transport'] ?? 0, const VoterFilter(need: 'transport')),
      ('Home voting', d.polling['home_vote'] ?? 0, const VoterFilter(need: 'home_vote')),
      ('Away, coming to vote', d.polling['abroad_coming'] ?? 0, const VoterFilter(status: 'not_here')),
      ('Visit again', d.polling['visit_again'] ?? 0, const VoterFilter(need: 'follow_up')),
      ('Died, still on roll', d.polling['died'] ?? 0, const VoterFilter(status: 'died')),
    ].where((x) => x.$2 > 0).toList();
    return [
      if (_names) ...[
        // The same page as its own secretary has; only looking, without a walk.
        VoterHome(scope: widget.scope, name: widget.title, line: _split?.station ?? '', reload: _loads, onChanged: _load),
        if (widget.scope.partId != null) ..._boothCards(),
        ..._byBooth(d, gap),
        const SizedBox(height: 40),
      ] else ...[
      _Top(d: d, enough: _enough),
      const SizedBox(height: 24),
      _report(),
      gap,
      _sides(d),
      gap,
      VoterSection(title: 'Who the voters are', child: VotersWho(d: d)),
      if (widget.scope.partId != null) ..._boothCards(),
      if (AppFeatures.pollingDay && polling.isNotEmpty) ...[
        gap,
        VoterSection(
          title: 'For polling day',
          child: Column(children: [
            for (final (label, n, filter) in polling)
              _Row(label: label, count: n, onTap: filter == null ? null : () => _list(label, filter)),
          ]),
        ),
      ],
      ..._byBooth(d, gap),
      ],
      const SizedBox(height: 20),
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

/// How far the visits are, large, with the share that is with us beside it.
class _Top extends StatelessWidget {
  const _Top({required this.d, required this.enough});

  final VoterDashboard d;
  final int enough;

  @override
  Widget build(BuildContext context) {
    // Ours and can win together: what "with us" counts on the map and the booth wall.
    final withUs = (d.side['ours'] ?? 0) + (d.side['can_win'] ?? 0);
    final share = d.voters == 0 ? 0.0 : d.visited / d.voters;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 6),
      Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            m.Text('${voterPct(d.visited, d.voters)}%',
                style: const TextStyle(
                    color: atlasGreen, fontSize: 60, fontWeight: FontWeight.w700, height: 1, letterSpacing: -2.4)),
            const SizedBox(height: 4),
            m.Text('${voterNum(d.visited)} ${tr('of')} ${voterNum(d.voters)} ${tr('voters visited')}',
                style: const TextStyle(color: Pal.inkSoft, fontSize: 13.5, fontWeight: FontWeight.w500)),
          ]),
        ),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          m.Text(d.sideNoted >= enough ? '${voterPct(withUs, d.sideNoted)}%' : voterNum(withUs),
              style: const TextStyle(
                  color: Pal.red, fontSize: 32, fontWeight: FontWeight.w700, height: 1, letterSpacing: -1)),
          const SizedBox(height: 4),
          m.Text('${tr('with us')}, ${voterNum(d.houses)} ${tr('houses')}',
              style: const TextStyle(color: Pal.inkSoft, fontSize: 13.5, fontWeight: FontWeight.w500)),
        ]),
      ]),
      const SizedBox(height: 14),
      TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: share),
        duration: const Duration(milliseconds: 700),
        curve: Curves.easeOutCubic,
        builder: (context, v, _) => ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
              value: v, minHeight: 8, color: atlasGreen, backgroundColor: const Color(0xFFE4F0E9)),
        ),
      ),
    ]);
  }
}

/// A side with its number and share, on a wash of its own colour.
class _SideTile extends StatelessWidget {
  const _SideTile({required this.side, required this.count, required this.share, required this.onTap});

  final VoterSide side;
  final int count;
  final String? share;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: side.color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: count == 0 || !_VoterDashboardScreenState._names ? null : onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 11, 12, 11),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Container(width: 9, height: 9, decoration: BoxDecoration(color: side.color, shape: BoxShape.circle)),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(side.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Pal.inkSoft, fontSize: 13, fontWeight: FontWeight.w500)),
                ),
                if (share != null) m.Text(share!, style: const TextStyle(color: Pal.muted, fontSize: 12.5)),
              ]),
              const SizedBox(height: 4),
              m.Text(voterNum(count),
                  style: const TextStyle(
                      color: Pal.ink, fontSize: 20, fontWeight: FontWeight.w700, height: 1.15, letterSpacing: -0.3)),
            ]),
          ),
        ),
      );
}

class _Row extends StatelessWidget {
  const _Row(
      {this.dot, required this.label, required this.count, this.onTap, this.muted = false, this.color});

  final Color? dot;

  /// Text colour for a row that needs attention (red for "to settle").
  final Color? color;
  final String label;
  final int count;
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
                  const SizedBox(height: 7),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(
                        value: visited / 100, minHeight: 5, color: atlasGreen, backgroundColor: const Color(0xFFE4F0E9)),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 18),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text('$visited% ${tr('visited')}',
                    style: const TextStyle(color: atlasGreen, fontSize: 13, fontWeight: FontWeight.w600)),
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
