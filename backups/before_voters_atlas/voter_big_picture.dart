import 'dart:math' as math;

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;

import '../../home/party_style.dart';
import '../../l10n/l10n.dart';
import '../../organisation/org_ui.dart';
import '../../organisation/utils/org_format.dart' show formatDayMonth, formatIndian;
import 'voter_data.dart';
import 'voter_demo.dart' show voterRpc;

// Kerala at a glance, for the State Committee (voters plan, after step 6):
// everything the branches and booths now note, added up, as charts. Numbers
// only: no names. Every share of "which side" is among voters noted so far,
// and compared only from 50 noted, so a place that has just started is not
// shown as weak.

int _n(Object? v) => v == null ? 0 : (v as num).toInt();
Map<String, int> _map(Object? v) => {for (final e in ((v as Map?) ?? const {}).entries) '${e.key}': _n(e.value)};

/// 2.49 Cr, 1.92 L, or the number itself.
String bigNum(int n) {
  String one(double v) => v >= 100 ? v.round().toString() : v.toStringAsFixed(v >= 10 ? 1 : 2);
  if (n >= 10000000) return '${one(n / 10000000)} Cr';
  if (n >= 100000) return '${one(n / 100000)} L';
  return formatIndian(n);
}

String _pct(int part, int whole) => whole == 0 ? '0%' : '${(part * 100 / whole).round()}%';

class BigPicture {
  BigPicture(Map<String, dynamic> j)
      : voters = _n(j['voters']),
        houses = _n(j['houses']),
        visited = _n(j['visited']),
        side = _map(j['side']),
        gender = _map(j['gender']),
        age = _map(j['age']),
        community = _map(j['community']),
        job = _map(j['job']),
        polling = _map(j['polling']),
        booths = _map(j['booths']),
        branches = _map(j['branches']),
        weeks = [
          for (final w in (j['weeks'] as List? ?? const []))
            (start: DateTime.tryParse('${(w as Map)['start']}') ?? DateTime.now(), visits: _n(w['visits'])),
        ],
        districts = [
          for (final d in (j['districts'] as List? ?? const []))
            BigDistrict((d as Map).cast<String, dynamic>()),
        ];

  final int voters;
  final int houses;
  final int visited;
  final Map<String, int> side;
  final Map<String, int> gender;
  final Map<String, int> age;
  final Map<String, int> community;
  final Map<String, int> job;
  final Map<String, int> polling;
  final Map<String, int> booths;
  final Map<String, int> branches;
  final List<({DateTime start, int visits})> weeks;
  final List<BigDistrict> districts;

  int get noted => VoterSide.values.fold(0, (a, s) => a + (side[s.db] ?? 0));

  static Future<BigPicture> load() async =>
      BigPicture(((await voterRpc('voter_big_picture')) as Map).cast<String, dynamic>());
}

class BigDistrict {
  BigDistrict(Map<String, dynamic> r)
      : id = r['id'] as String?,
        name = r['name'] as String? ?? '',
        voters = _n(r['voters']),
        visited = _n(r['visited']),
        ours = _n(r['ours']),
        canWin = _n(r['can_win']),
        noted = _n(r['noted']),
        booths = _n(r['booths']);

  final String? id;
  final String name;
  final int voters;
  final int visited;
  final int ours;
  final int canWin;
  final int noted;
  final int booths;

  double get visitedRate => voters == 0 ? 0 : visited / voters;

  /// Only from 50 noted.
  double? get oursRate => noted < 50 ? null : ours / noted;
}

/// One constituency, as house visits show it: points ahead (+) or behind (-)
/// among voters noted, only from 50 noted.
class AcLean {
  const AcLean({required this.id, required this.name, required this.district, required this.noted, this.margin});

  final String id;
  final String name;
  final String district;
  final int noted;
  final int? margin;

  _Lean get lean => switch (margin) {
        null => _Lean.unknown,
        final m when m >= 10 => _Lean.ours,
        final m when m >= 3 => _Lean.leanOurs,
        final m when m > -3 => _Lean.close,
        final m when m > -10 => _Lean.leanAway,
        _ => _Lean.away,
      };
}

enum _Lean {
  ours('Ahead by 10 or more', Color(0xFFE0242C)),
  leanOurs('Ahead by 3 to 10', Color(0xFFF08A78)),
  close('Close, within 3', Color(0xFFA9A29D)),
  leanAway('Behind by 3 to 10', Color(0xFF86AACB)),
  away('Behind by 10 or more', Color(0xFF2D6A8F)),
  unknown('Not enough visits yet', Color(0xFF5A5154));

  const _Lean(this.label, this.color);
  final String label;
  final Color color;
}

enum _DistrictOrder {
  help('Needs help first'),
  weak('Weakest first'),
  strong('Strongest first');

  const _DistrictOrder(this.label);
  final String label;
}

/// The Overview tab of the State Committee's Voters page.
class BigPictureView extends StatefulWidget {
  const BigPictureView({
    super.key,
    required this.onDistrict,
    required this.onTree,
    this.constituencies = const [],
    this.onConstituency,
    this.map,
  });

  /// Every constituency with its lean, for the seats chart.
  final List<AcLean> constituencies;

  /// Opens one constituency (by its id).
  final ValueChanged<String>? onConstituency;

  /// The Kerala map, made by the page (it keeps the map's own choices).
  final Widget? map;

  /// Opens one district (by its name).
  final ValueChanged<String> onDistrict;

  /// Shows the committee tree.
  final VoidCallback onTree;

  @override
  State<BigPictureView> createState() => _BigPictureViewState();
}

class _BigPictureViewState extends State<BigPictureView> {
  BigPicture? _p;
  bool _failed = false;
  int? _side;
  int? _faith;
  _DistrictOrder _order = _DistrictOrder.help;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final p = await BigPicture.load();
      if (mounted) {
        setState(() {
          _p = p;
          _failed = false;
        });
      }
    } catch (e) {
      debugPrint('voter_big_picture: $e');
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _p;
    if (p == null) {
      return _failed
          ? PaperCard(
              onTap: _load,
              child: const EmptyHint(icon: Icons.cloud_off_rounded, message: 'Could not load. Tap to try again.'),
            )
          : const Padding(
              padding: EdgeInsets.symmetric(vertical: 40),
              child: Center(child: CircularProgressIndicator(color: Pal.red, strokeWidth: 2.5)),
            );
    }
    const gap = SizedBox(height: 14);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _attentionCard(p),
        gap,
        if (widget.constituencies.isNotEmpty) ...[_seatsCard(), gap],
        _funnelCard(p),
        gap,
        _sideCard(p),
        gap,
        _visitsCard(p),
        if (widget.map != null) ...[gap, widget.map!],
        gap,
        _organisationCard(p),
        gap,
        _peopleCard(p),
        gap,
        _communityCard(p),
        gap,
        _jobsCard(p),
        gap,
        _pollingCard(p),
        gap,
        _districtsCard(p),
        gap,
        _treeCard(p),
      ],
    );
  }

  // ------------------------------------------------------- needs attention

  /// What the State office should act on now, most urgent first; each line
  /// opens the place to act.
  Widget _attentionCard(BigPicture p) {
    final items = <(IconData, Color, String, String, VoidCallback?)>[];
    final acs = widget.constituencies;
    if (p.districts.isNotEmpty) {
      final d = p.districts.reduce((a, b) => a.visitedRate <= b.visitedRate ? a : b);
      items.add((
        Icons.directions_walk_rounded,
        Pal.red,
        '${tr(d.name)}: ${_pct(d.visited, d.voters)} ${tr('visited')}',
        tr('Fewest house visits of all districts. Call the district secretary.'),
        () => widget.onDistrict(d.name),
      ));
    }
    final w = p.weeks;
    if (w.length >= 2 && w[w.length - 2].visits > 0 && w.last.visits < w[w.length - 2].visits) {
      final drop = ((w[w.length - 2].visits - w.last.visits) * 100 / w[w.length - 2].visits).round();
      items.add((
        Icons.trending_down_rounded,
        Pal.red,
        '${tr('Visits fell')} $drop% ${tr('this week')}',
        '${bigNum(w.last.visits)} ${tr('against')} ${bigNum(w[w.length - 2].visits)} ${tr('last week')}',
        widget.onTree,
      ));
    }
    final close = acs.where((a) => a.lean == _Lean.close).length;
    if (close > 0) {
      items.add((
        Icons.balance_rounded,
        const Color(0xFF8A5A00),
        '$close ${tr(close == 1 ? 'close fight' : 'close fights')}',
        tr('Constituencies within 3 points among voters noted'),
        () => _openLean(_Lean.close, acs),
      ));
    }
    final behind = acs.where((a) => a.lean == _Lean.away || a.lean == _Lean.leanAway).length;
    if (behind > 0) {
      items.add((
        Icons.south_east_rounded,
        const Color(0xFF2D6A8F),
        '${tr('Behind in')} $behind ${tr('constituencies')}',
        tr('Where UDF and BJP are ahead among voters noted'),
        () => _openLean(acs.any((a) => a.lean == _Lean.away) ? _Lean.away : _Lean.leanAway, acs),
      ));
    }
    final b = p.booths;
    final noBranch = (b['total'] ?? 0) - (b['picked'] ?? 0);
    if (noBranch > 0) {
      items.add((
        Icons.how_to_vote_rounded,
        const Color(0xFF8A5A00),
        '${formatIndian(noBranch)} ${tr('booths have no branch')}',
        '${bigNum(b['no_branch_voters'] ?? 0)} ${tr('voters nobody is visiting yet')}',
        widget.onTree,
      ));
    }
    if ((b['to_settle'] ?? 0) > 0) {
      items.add((
        Icons.call_split_rounded,
        const Color(0xFF8A5A00),
        '${formatIndian(b['to_settle'] ?? 0)} ${tr('streets to settle')}',
        tr('Two branches asked for the same street; the booth secretary decides'),
        null,
      ));
    }
    final noSec = (b['total'] ?? 0) - (b['with_secretary'] ?? 0);
    if (noSec > 0) {
      items.add((
        Icons.person_off_rounded,
        const Color(0xFF5E5E5E),
        '${formatIndian(noSec)} ${tr('booths without a booth secretary')}',
        tr('Local secretaries choose them'),
        widget.onTree,
      ));
    }
    final shown = items.take(5).toList();
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF7F5),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFF6D9D3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(color: Pal.red, borderRadius: BorderRadius.circular(8)),
                child: const Icon(Icons.priority_high_rounded, size: 16, color: Colors.white),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(tr('Needs attention').toUpperCase(),
                    style: const TextStyle(color: Pal.red, fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: 1.1)),
              ),
              m.Text('${items.length}', style: const TextStyle(color: Pal.muted, fontSize: 12, fontWeight: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: 6),
          if (shown.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text('Nothing needs attention now.', style: TextStyle(color: Pal.muted, fontSize: 13)),
            )
          else
            for (final (i, (icon, color, title, sub, onTap)) in shown.indexed) ...[
              if (i > 0) const Divider(height: 1, color: Color(0xFFF3E3DF)),
              InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
                        child: Icon(icon, size: 20, color: color),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            m.Text(title,
                                style: const TextStyle(color: Pal.ink, fontSize: 14.5, fontWeight: FontWeight.w700, height: 1.25)),
                            const SizedBox(height: 2),
                            m.Text(sub, style: const TextStyle(color: Pal.muted, fontSize: 12.5, height: 1.3)),
                          ],
                        ),
                      ),
                      if (onTap != null) const Icon(Icons.chevron_right_rounded, color: Pal.muted),
                    ],
                  ),
                ),
              ),
            ],
        ],
      ),
    );
  }

  // ----------------------------------------------------------------- seats

  _Lean? _seatPick;

  Widget _seatsCard() {
    final acs = widget.constituencies;
    final count = {for (final l in _Lean.values) l: acs.where((a) => a.lean == l).length};
    final ahead = (count[_Lean.ours] ?? 0) + (count[_Lean.leanOurs] ?? 0);
    final behind = (count[_Lean.away] ?? 0) + (count[_Lean.leanAway] ?? 0);
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF141012), Color(0xFF221A1C), Color(0xFF34191C)],
        ),
        borderRadius: BorderRadius.circular(22),
        boxShadow: [BoxShadow(color: const Color(0xFF141012).withValues(alpha: 0.3), blurRadius: 18, offset: const Offset(0, 8))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('${acs.length} ${tr('constituencies')}'.toUpperCase(),
                    style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.6), fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: 1.1)),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(tr('From house visits'),
                    style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 11, fontWeight: FontWeight.w600)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          m.Text('${tr('Ahead in')} $ahead ${tr('of')} ${acs.length}',
              style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800, height: 1.2)),
          const SizedBox(height: 4),
          Text(tr('Each dot is a constituency: are we ahead or behind among voters noted?'),
              style: TextStyle(color: Colors.white.withValues(alpha: 0.72), fontSize: 12.5, height: 1.35)),
          const SizedBox(height: 8),
          AspectRatio(
            aspectRatio: 2,
            child: _SeatChart(
              colors: [for (final a in _sortedSeats(acs)) a.lean.color],
              dim: _seatPick == null ? null : [for (final a in _sortedSeats(acs)) a.lean != _seatPick],
              center: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  m.Text('$ahead', style: const TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.w800, height: 1)),
                  const SizedBox(height: 2),
                  Text(tr('ahead'), style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 12)),
                  m.Text('$behind ${tr('behind')} · ${count[_Lean.close]} ${tr('close')}',
                      style: TextStyle(color: Colors.white.withValues(alpha: 0.65), fontSize: 11.5)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final l in _Lean.values)
                if ((count[l] ?? 0) > 0)
                  InkWell(
                    borderRadius: BorderRadius.circular(99),
                    onTap: () => _openLean(l, acs),
                    onLongPress: () => setState(() => _seatPick = _seatPick == l ? null : l),
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(8, 5, 10, 5),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: _seatPick == l ? 0.22 : 0.1),
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(width: 9, height: 9, decoration: BoxDecoration(color: l.color, shape: BoxShape.circle)),
                          const SizedBox(width: 6),
                          m.Text('${count[l]}',
                              style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
                          const SizedBox(width: 4),
                          Text(l.label, style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 11.5)),
                        ],
                      ),
                    ),
                  ),
            ],
          ),
          const SizedBox(height: 10),
          Text(tr('Not a forecast. Only what workers saw or heard on visits; tap a colour for its constituencies.'),
              style: TextStyle(color: Colors.white.withValues(alpha: 0.6), fontSize: 11.5, height: 1.35)),
        ],
      ),
    );
  }

  /// Strongest for us on the left, weakest on the right; not enough visits last.
  static List<AcLean> _sortedSeats(List<AcLean> acs) => [...acs]..sort((a, b) {
      if ((a.margin == null) != (b.margin == null)) return a.margin == null ? 1 : -1;
      return (b.margin ?? 0).compareTo(a.margin ?? 0);
    });

  Future<void> _openLean(_Lean l, List<AcLean> acs) async {
    final list = acs.where((a) => a.lean == l).toList()
      ..sort((a, b) => (b.margin ?? 0).compareTo(a.margin ?? 0));
    final id = await showOrgSheet<String>(
      context,
      OrgSheet(
        title: l.label,
        subtitle: '${list.length} ${tr('constituencies')}',
        children: [
          for (final a in list)
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: Container(width: 12, height: 12, decoration: BoxDecoration(color: l.color, shape: BoxShape.circle)),
              title: m.Text(a.name, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: m.Text(a.district),
              trailing: m.Text(
                a.margin == null ? '${bigNum(a.noted)} ${tr('noted')}' : '${a.margin! >= 0 ? '+' : ''}${a.margin}',
                style: TextStyle(
                  color: a.margin == null ? Pal.muted : (a.margin! >= 0 ? Pal.red : const Color(0xFF2D6A8F)),
                  fontWeight: FontWeight.w800,
                ),
              ),
              onTap: widget.onConstituency == null ? null : () => Navigator.of(context).pop(a.id),
            ),
        ],
      ),
    );
    if (id != null) widget.onConstituency?.call(id);
  }

  // ---------------------------------------------------------------- funnel

  Widget _funnelCard(BigPicture p) {
    final withUs = (p.side['ours'] ?? 0) + (p.side['can_win'] ?? 0);
    final steps = [
      ('All voters', p.voters),
      ('Visited', p.visited),
      ('Side noted', p.noted),
      ('With us (ours + can win)', withUs),
      ('Will vote, said so', p.polling['will_vote'] ?? 0),
    ];
    int per100(int n) => p.voters == 0 ? 0 : (n * 100 / p.voters).round();
    return _Panel(
      title: 'From voter to vote',
      icon: Icons.filter_alt_rounded,
      insight: '${tr('Of every 100 voters')}: ${per100(p.visited)} ${tr('visited')}, ${per100(withUs)} ${tr('with us')}',
      child: _Funnel(steps: steps),
    );
  }

  // ------------------------------------------------------------------ side

  Widget _sideCard(BigPicture p) {
    final noted = p.noted;
    final parts = [for (final s in VoterSide.values) (p.side[s.db] ?? 0, s.color)];
    final sel = _side;
    final ours = p.side['ours'] ?? 0;
    final canWin = p.side['can_win'] ?? 0;
    final against = (p.side['udf'] ?? 0) + (p.side['bjp'] ?? 0);
    final fair = noted >= 50;
    final String big;
    final String small;
    if (sel != null) {
      final s = VoterSide.values[sel];
      big = fair ? _pct(p.side[s.db] ?? 0, noted) : formatIndian(p.side[s.db] ?? 0);
      small = tr(s.label);
    } else {
      big = fair ? _pct(ours, noted) : formatIndian(ours);
      small = tr('Ours');
    }
    final top = VoterSide.values.reduce((a, b) => (p.side[a.db] ?? 0) >= (p.side[b.db] ?? 0) ? a : b);
    return _Panel(
      title: 'Which side',
      icon: Icons.donut_large_rounded,
      insight: noted == 0
          ? tr('No sides noted yet')
          : '${tr(top.label)} ${tr('is the largest group')}${fair ? ': ${_pct(p.side[top.db] ?? 0, noted)}' : ''}',
      trailing: '${bigNum(noted)} ${tr('noted')}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (noted == 0)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Text('No sides noted yet. They come from house visits.',
                  style: TextStyle(color: Pal.muted, fontSize: 13)),
            )
          else ...[
            Row(
              children: [
                SizedBox(
                  width: 150,
                  height: 150,
                  child: _DonutChart(
                    parts: parts,
                    selected: sel,
                    onSelect: (i) => setState(() => _side = _side == i ? null : i),
                    center: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        m.Text(big, style: const TextStyle(color: Pal.ink, fontSize: 26, fontWeight: FontWeight.w800)),
                        m.Text(small, style: const TextStyle(color: Pal.muted, fontSize: 12.5)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    children: [
                      for (final (i, s) in VoterSide.values.indexed)
                        _LegendRow(
                          color: s.color,
                          label: s.label,
                          value: p.side[s.db] ?? 0,
                          share: fair ? _pct(p.side[s.db] ?? 0, noted) : null,
                          dim: sel != null && sel != i,
                          onTap: () => setState(() => _side = _side == i ? null : i),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            // With us against UDF + BJP, side by side.
            _SplitLine(
              left: ours + canWin,
              right: against,
              leftLabel: 'Ours + can win',
              rightLabel: 'UDF + BJP',
              leftColor: VoterSide.ours.color,
              rightColor: VoterSide.udf.color,
            ),
          ],
          const SizedBox(height: 10),
          Text(
            fair
                ? '${tr('Shares are among voters noted so far')} (${_pct(noted, p.voters)} ${tr('of all voters')}).'
                : tr('Shares show once 50 voters are noted.'),
            style: const TextStyle(color: Pal.muted, fontSize: 12, height: 1.35),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------- visits

  Widget _visitsCard(BigPicture p) {
    final w = p.weeks;
    final last = w.isEmpty ? 0 : w.last.visits;
    final before = w.length < 2 ? 0 : w[w.length - 2].visits;
    final change = before == 0 ? null : ((last - before) * 100 / before).round();
    return _Panel(
      title: 'House visits',
      icon: Icons.directions_walk_rounded,
      insight: '${bigNum(last)} ${tr('visited this week')}${change == null ? '' : ', ${change >= 0 ? '+' : ''}$change%'}',
      trailing: '${_pct(p.visited, p.voters)} ${tr('visited')}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 150,
            child: _AreaChart(
              values: [for (final x in w) x.visits],
              labels: [for (final x in w) formatDayMonth(x.start)],
            ),
          ),
          const SizedBox(height: 12),
          _Progress(
            value: p.voters == 0 ? 0 : p.visited / p.voters,
            label: '${bigNum(p.visited)} ${tr('of')} ${bigNum(p.voters)} ${tr('voters visited')}',
          ),
          const SizedBox(height: 8),
          Text(tr('Each week counts voters whose latest note was made that week.'),
              style: const TextStyle(color: Pal.muted, fontSize: 12, height: 1.35)),
        ],
      ),
    );
  }

  // ---------------------------------------------------------- organisation

  Widget _organisationCard(BigPicture p) {
    final b = p.booths;
    final total = b['total'] ?? 0;
    final picked = b['picked'] ?? 0;
    final withSec = b['with_secretary'] ?? 0;
    final started = p.branches['started'] ?? 0;
    final active = p.branches['active_week'] ?? 0;
    return _Panel(
      title: 'Booths and branches',
      icon: Icons.how_to_vote_rounded,
      insight: '${_pct(picked, total)} ${tr('of booths have a branch')}',
      trailing: '${formatIndian(total)} ${tr('booths')}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _RingStat(
                value: total == 0 ? 0 : picked / total,
                color: Pal.red,
                big: _pct(picked, total),
                label: 'Booths with a branch',
              ),
              _RingStat(
                value: total == 0 ? 0 : withSec / total,
                color: const Color(0xFFE0603A),
                big: _pct(withSec, total),
                label: 'Have a booth secretary',
              ),
              _RingStat(
                value: started == 0 ? 0 : active / started,
                color: const Color(0xFF1E6B3E),
                big: _pct(active, started),
                label: 'Branches at work this week',
              ),
            ],
          ),
          const SizedBox(height: 14),
          _FactGrid(facts: [
            ('Branches working on voters', formatIndian(started), Pal.ink),
            ('Voter admins chosen', formatIndian(p.branches['voter_admins'] ?? 0), Pal.ink),
            ('Shared booths', formatIndian(b['shared'] ?? 0), Pal.ink),
            ('Streets to settle', formatIndian(b['to_settle'] ?? 0), (b['to_settle'] ?? 0) > 0 ? Pal.red : Pal.ink),
            ('Booths with no branch', formatIndian(total - picked), total - picked > 0 ? Pal.red : Pal.ink),
            ('Voters with no branch', bigNum(b['no_branch_voters'] ?? 0), Pal.ink),
          ]),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------- people

  Widget _peopleCard(BigPicture p) {
    final men = p.gender['male'] ?? 0;
    final women = p.gender['female'] ?? 0;
    const ages = ['18-25', '26-40', '41-55', '56-70', '71+'];
    final topAge = ages.reduce((a, b) => (p.age[a] ?? 0) >= (p.age[b] ?? 0) ? a : b);
    return _Panel(
      title: 'Who the voters are',
      icon: Icons.groups_rounded,
      insight: '${tr('Women')} ${_pct(women, men + women)} · ${tr('largest age group')} $topAge',
      trailing: '${bigNum(p.houses)} ${tr('houses')}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SplitLine(
            left: men,
            right: women,
            leftLabel: 'Men',
            rightLabel: 'Women',
            leftColor: const Color(0xFF3D5A98),
            rightColor: const Color(0xFFC2557A),
          ),
          const SizedBox(height: 16),
          Text(tr('Age'), style: const TextStyle(color: Pal.ink, fontSize: 13.5, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          SizedBox(
            height: 130,
            child: _Columns(
              values: [for (final a in ages) p.age[a] ?? 0],
              labels: ages,
              color: const Color(0xFF2F7D5B),
              showAll: true,
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------- community

  Widget _communityCard(BigPicture p) {
    const keys = [
      ('hindu', 'Hindu', Color(0xFFE08A1E)),
      ('muslim', 'Muslim', Color(0xFF2F7D5B)),
      ('christian', 'Christian', Color(0xFF3D5A98)),
      ('other', 'Other', Color(0xFF8C6BB1)),
      ('not_told', 'Not told', Color(0xFFB8AEA8)),
    ];
    final told = keys.fold(0, (a, k) => a + (p.community[k.$1] ?? 0));
    final sel = _faith;
    final topC = keys.take(4).reduce((a, b) => (p.community[a.$1] ?? 0) >= (p.community[b.$1] ?? 0) ? a : b);
    return _Panel(
      title: 'Community',
      icon: Icons.diversity_3_rounded,
      insight: told == 0 ? null : '${tr(topC.$2)} ${_pct(p.community[topC.$1] ?? 0, told)} ${tr('of those who told')}',
      trailing: tr('Only as told'),
      child: told == 0
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: Text('Nothing noted yet.', style: TextStyle(color: Pal.muted, fontSize: 13)),
            )
          : Row(
              children: [
                SizedBox(
                  width: 120,
                  height: 120,
                  child: _DonutChart(
                    parts: [for (final k in keys) (p.community[k.$1] ?? 0, k.$3)],
                    selected: sel,
                    thickness: 16,
                    onSelect: (i) => setState(() => _faith = _faith == i ? null : i),
                    center: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        m.Text(bigNum(sel == null ? told : p.community[keys[sel].$1] ?? 0),
                            style: const TextStyle(color: Pal.ink, fontSize: 17, fontWeight: FontWeight.w800)),
                        m.Text(sel == null ? tr('told') : tr(keys[sel].$2),
                            style: const TextStyle(color: Pal.muted, fontSize: 11.5)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    children: [
                      for (final (i, k) in keys.indexed)
                        _LegendRow(
                          color: k.$3,
                          label: k.$2,
                          value: p.community[k.$1] ?? 0,
                          share: told >= 50 ? _pct(p.community[k.$1] ?? 0, told) : null,
                          dim: sel != null && sel != i,
                          onTap: () => setState(() => _faith = _faith == i ? null : i),
                        ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  // ------------------------------------------------------------------ jobs

  Widget _jobsCard(BigPicture p) {
    final rows = [
      for (final j in VoterJob.values) (j.label, p.job[j.db] ?? 0),
      ('Other', p.job['other'] ?? 0),
    ]..sort((a, b) => b.$2.compareTo(a.$2));
    final noted = rows.fold(0, (a, r) => a + r.$2);
    final top = rows.where((r) => r.$2 > 0).take(8).toList();
    return _Panel(
      title: 'Jobs',
      icon: Icons.work_rounded,
      insight: top.isEmpty ? null : '${tr(top.first.$1)} ${tr('is the largest group')}: ${_pct(top.first.$2, noted)}',
      trailing: '${bigNum(noted)} ${tr('noted')}',
      child: top.isEmpty
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: Text('Nothing noted yet.', style: TextStyle(color: Pal.muted, fontSize: 13)),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: 190,
                  child: _Treemap(
                    items: [for (final (label, n) in top) (label, n, _pct(n, noted))],
                  ),
                ),
                const SizedBox(height: 8),
                Text(tr('Bigger tile, more voters.'), style: const TextStyle(color: Pal.muted, fontSize: 12)),
              ],
            ),
    );
  }

  // --------------------------------------------------------------- polling

  Widget _pollingCard(BigPicture p) {
    final q = p.polling;
    return _Panel(
      title: 'For polling day',
      icon: Icons.event_available_rounded,
      insight: '${bigNum(q['transport'] ?? 0)} ${tr('need transport')}, ${bigNum(q['home_vote'] ?? 0)} ${tr('home voting')}',
      child: _IconGrid(tiles: [
        (Icons.how_to_vote_rounded, 'Will vote', bigNum(q['will_vote'] ?? 0), const Color(0xFF1E6B3E)),
        (Icons.directions_car_rounded, 'Need transport', bigNum(q['transport'] ?? 0), const Color(0xFF3D5A98)),
        (Icons.home_rounded, 'Home voting', bigNum(q['home_vote'] ?? 0), const Color(0xFF8C6BB1)),
        (Icons.flight_land_rounded, 'Away, coming to vote', bigNum(q['abroad_coming'] ?? 0), const Color(0xFF2F7D5B)),
        (Icons.replay_rounded, 'Visit again', bigNum(q['visit_again'] ?? 0), Pal.red),
        (Icons.person_off_rounded, 'Died, still on roll', bigNum(q['died'] ?? 0), const Color(0xFF5E5E5E)),
      ]),
    );
  }

  // ------------------------------------------------------------- districts

  Widget _districtsCard(BigPicture p) {
    final list = [...p.districts];
    switch (_order) {
      case _DistrictOrder.help:
        list.sort((a, b) => a.visitedRate.compareTo(b.visitedRate));
      case _DistrictOrder.weak:
        list.sort((a, b) => (a.oursRate ?? 2).compareTo(b.oursRate ?? 2));
      case _DistrictOrder.strong:
        list.sort((a, b) => (b.oursRate ?? -1).compareTo(a.oursRate ?? -1));
    }
    final help = p.districts.isEmpty
        ? null
        : p.districts.reduce((a, b) => a.visitedRate <= b.visitedRate ? a : b);
    return _Panel(
      title: 'Districts',
      icon: Icons.map_rounded,
      insight: help == null ? null : '${tr(help.name)} ${tr('needs the most help')}: ${_pct(help.visited, help.voters)} ${tr('visited')}',
      trailing: '${list.length}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final o in _DistrictOrder.values)
                ChoiceChip(
                  selected: _order == o,
                  showCheckmark: false,
                  selectedColor: Pal.red,
                  backgroundColor: Colors.white,
                  side: BorderSide(color: _order == o ? Pal.red : Pal.line),
                  labelStyle: TextStyle(
                      color: _order == o ? Colors.white : Pal.ink, fontWeight: FontWeight.w600, fontSize: 12.5),
                  label: Text(o.label),
                  onSelected: (_) => setState(() => _order = o),
                ),
            ],
          ),
          const SizedBox(height: 12),
          AspectRatio(
            aspectRatio: 1.1,
            child: _DistrictBubbles(districts: p.districts, onTap: (d) => widget.onDistrict(d.name)),
          ),
          const SizedBox(height: 12),
          const Row(
            children: [
              _Key(color: Pal.red, label: 'Visited'),
              SizedBox(width: 14),
              _Key(color: Color(0xFF6E0A10), label: 'Ours, among noted'),
            ],
          ),
          const SizedBox(height: 4),
          for (final (i, d) in list.indexed) _DistrictLine(rank: i + 1, d: d, onTap: () => widget.onDistrict(d.name)),
          const SizedBox(height: 6),
          Text(tr('"Ours" is compared only where 50 or more voters are noted.'),
              style: const TextStyle(color: Pal.muted, fontSize: 12, height: 1.35)),
        ],
      ),
    );
  }

  Widget _treeCard(BigPicture p) => PaperCard(
        onTap: widget.onTree,
        padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
        child: Row(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(color: Pal.redSoft, borderRadius: BorderRadius.circular(14)),
              child: const Icon(Icons.account_tree_rounded, color: Pal.red),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Committee tree', style: TextStyle(color: Pal.ink, fontSize: 15.5, fontWeight: FontWeight.w700)),
                  Text('State › district › area › local › branch, the one that needs help first',
                      style: TextStyle(color: Pal.muted, fontSize: 12.5, height: 1.35)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: Pal.muted),
          ],
        ),
      );
}

// ======================================================================
// Parts

/// A card: a small label for what the chart is, then the takeaway in one
/// plain sentence, then the chart.
class _Panel extends StatelessWidget {
  const _Panel({required this.title, this.insight, this.trailing, this.icon, required this.child});

  final String title;
  final String? insight;
  final String? trailing;
  final IconData? icon;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: const Color(0xFFEFE7E3)),
          boxShadow: const [BoxShadow(color: Color(0x082A1A14), blurRadius: 12, offset: Offset(0, 4))],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                if (icon != null) ...[
                  Container(
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(color: Pal.redSoft, borderRadius: BorderRadius.circular(8)),
                    child: Icon(icon, size: 15, color: Pal.red),
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Text(tr(title).toUpperCase(),
                      style: const TextStyle(color: Pal.muted, fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: 1.1)),
                ),
                if (trailing != null) m.Text(trailing!, style: const TextStyle(color: Pal.muted, fontSize: 12)),
              ],
            ),
            if (insight != null) ...[
              const SizedBox(height: 8),
              m.Text(insight!, style: const TextStyle(color: Pal.ink, fontSize: 17.5, fontWeight: FontWeight.w800, height: 1.25)),
            ],
            const SizedBox(height: 14),
            child,
          ],
        ),
      );
}

class _LegendRow extends StatelessWidget {
  const _LegendRow({
    required this.color,
    required this.label,
    required this.value,
    required this.share,
    required this.dim,
    required this.onTap,
  });

  final Color color;
  final String label;
  final int value;
  final String? share;
  final bool dim;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Opacity(
          opacity: dim ? 0.4 : 1,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Pal.ink, fontSize: 13, fontWeight: FontWeight.w500)),
                ),
                if (share != null) ...[
                  m.Text(share!, style: const TextStyle(color: Pal.muted, fontSize: 12)),
                  const SizedBox(width: 6),
                ],
                m.Text(bigNum(value), style: const TextStyle(color: Pal.ink, fontSize: 13, fontWeight: FontWeight.w700)),
              ],
            ),
          ),
        ),
      );
}

class _Key extends StatelessWidget {
  const _Key({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 14, height: 4, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2))),
          const SizedBox(width: 6),
          Text(label, style: const TextStyle(color: Pal.muted, fontSize: 11.5)),
        ],
      );
}

/// Two amounts on one bar, with a 2px gap, named at both ends.
class _SplitLine extends StatelessWidget {
  const _SplitLine({
    required this.left,
    required this.right,
    required this.leftLabel,
    required this.rightLabel,
    required this.leftColor,
    required this.rightColor,
  });

  final int left;
  final int right;
  final String leftLabel;
  final String rightLabel;
  final Color leftColor;
  final Color rightColor;

  @override
  Widget build(BuildContext context) {
    final total = left + right;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(leftLabel, style: const TextStyle(color: Pal.ink, fontSize: 12.5, fontWeight: FontWeight.w600)),
            const SizedBox(width: 6),
            m.Text('${bigNum(left)} · ${_pct(left, total)}', style: const TextStyle(color: Pal.muted, fontSize: 12)),
            const Spacer(),
            m.Text('${_pct(right, total)} · ${bigNum(right)}', style: const TextStyle(color: Pal.muted, fontSize: 12)),
            const SizedBox(width: 6),
            Text(rightLabel, style: const TextStyle(color: Pal.ink, fontSize: 12.5, fontWeight: FontWeight.w600)),
          ],
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: 12,
          child: total == 0
              ? Container(decoration: BoxDecoration(color: Pal.line, borderRadius: BorderRadius.circular(6)))
              : Row(
                  children: [
                    if (left > 0)
                      Expanded(
                        flex: math.max(1, left * 1000 ~/ total),
                        child: Container(
                          decoration: BoxDecoration(
                            color: leftColor,
                            borderRadius: const BorderRadius.horizontal(left: Radius.circular(6)),
                          ),
                        ),
                      ),
                    if (left > 0 && right > 0) const SizedBox(width: 2),
                    if (right > 0)
                      Expanded(
                        flex: math.max(1, right * 1000 ~/ total),
                        child: Container(
                          decoration: BoxDecoration(
                            color: rightColor,
                            borderRadius: const BorderRadius.horizontal(right: Radius.circular(6)),
                          ),
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _Progress extends StatelessWidget {
  const _Progress({required this.value, required this.label});

  final double value;
  final String label;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(value: value.clamp(0, 1), minHeight: 8, color: Pal.red, backgroundColor: Pal.line),
          ),
          const SizedBox(height: 6),
          m.Text(label, style: const TextStyle(color: Pal.ink, fontSize: 12.5, fontWeight: FontWeight.w600)),
        ],
      );
}

class _FactGrid extends StatelessWidget {
  const _FactGrid({required this.facts});

  final List<(String, String, Color)> facts;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) {
          final w = (box.maxWidth - 10) / 2;
          return Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final (label, value, color) in facts)
                Container(
                  width: w,
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                  decoration: BoxDecoration(color: Pal.cream, borderRadius: BorderRadius.circular(14)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      m.Text(value, style: TextStyle(color: color, fontSize: 19, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 2),
                      Text(label, style: const TextStyle(color: Pal.muted, fontSize: 12, height: 1.25)),
                    ],
                  ),
                ),
            ],
          );
        },
      );
}

// ======================================================================
// Charts, drawn here (no chart package).

/// A ring of parts with 2px gaps; tap a part (or its legend row) to pick it.
class _DonutChart extends StatelessWidget {
  const _DonutChart({
    required this.parts,
    required this.center,
    required this.onSelect,
    this.selected,
    this.thickness = 20,
  });

  final List<(int, Color)> parts;
  final Widget center;
  final int? selected;
  final double thickness;
  final ValueChanged<int> onSelect;

  int? _hit(Offset at, Size size) {
    final c = size.center(Offset.zero);
    final d = at - c;
    final r = d.distance;
    final outer = size.shortestSide / 2;
    if (r < outer - thickness - 8 || r > outer + 4) return null;
    var a = math.atan2(d.dy, d.dx) + math.pi / 2;
    if (a < 0) a += 2 * math.pi;
    final total = parts.fold(0, (s, p) => s + p.$1);
    if (total == 0) return null;
    var start = 0.0;
    for (final (i, p) in parts.indexed) {
      final sweep = p.$1 / total * 2 * math.pi;
      if (a >= start && a < start + sweep) return i;
      start += sweep;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (t) {
            final i = _hit(t.localPosition, box.biggest);
            if (i != null) onSelect(i);
          },
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 700),
            curve: Curves.easeOutCubic,
            builder: (context, t, _) => CustomPaint(
              painter: _DonutPainter(parts: parts, selected: selected, thickness: thickness, progress: t),
              child: Center(child: center),
            ),
          ),
        ),
      );
}

class _DonutPainter extends CustomPainter {
  _DonutPainter({required this.parts, required this.selected, required this.thickness, required this.progress});

  final List<(int, Color)> parts;
  final int? selected;
  final double thickness;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final total = parts.fold(0, (s, p) => s + p.$1);
    final c = size.center(Offset.zero);
    final radius = size.shortestSide / 2 - thickness / 2 - 4;
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = thickness
      ..color = const Color(0xFFF1ECE8);
    canvas.drawCircle(c, radius, track);
    if (total == 0) return;
    const gap = 0.035;
    var start = -math.pi / 2;
    final shown = parts.where((p) => p.$1 > 0).length;
    for (final (i, p) in parts.indexed) {
      if (p.$1 == 0) continue;
      final sweep = p.$1 / total * 2 * math.pi * progress;
      final on = selected == null || selected == i;
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = selected == i ? thickness + 6 : thickness
        ..color = on ? p.$2 : p.$2.withValues(alpha: 0.25);
      final g = shown > 1 ? math.min(gap, sweep / 3) : 0.0;
      canvas.drawArc(Rect.fromCircle(center: c, radius: radius), start + g / 2, math.max(0, sweep - g), false, paint);
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_DonutPainter old) =>
      old.parts != parts || old.selected != selected || old.progress != progress || old.thickness != thickness;
}

/// A ring that fills to [value], a number inside and a label under it.
class _RingStat extends StatelessWidget {
  const _RingStat({required this.value, required this.color, required this.big, required this.label});

  final double value;
  final Color color;
  final String big;
  final String label;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 96,
        child: Column(
          children: [
            SizedBox(
              width: 78,
              height: 78,
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: value.clamp(0, 1)),
                duration: const Duration(milliseconds: 800),
                curve: Curves.easeOutCubic,
                builder: (context, v, _) => CustomPaint(
                  painter: _RingPainter(value: v, color: color),
                  child: Center(
                    child: m.Text(big, style: const TextStyle(color: Pal.ink, fontSize: 17, fontWeight: FontWeight.w800)),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(label,
                textAlign: TextAlign.center,
                maxLines: 3,
                style: const TextStyle(color: Pal.muted, fontSize: 11.5, height: 1.25)),
          ],
        ),
      );
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.value, required this.color});

  final double value;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2 - 5;
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 9
      ..color = const Color(0xFFF1ECE8);
    canvas.drawCircle(c, r, base);
    if (value <= 0) return;
    final fill = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 9
      ..strokeCap = StrokeCap.round
      ..color = color;
    canvas.drawArc(Rect.fromCircle(center: c, radius: r), -math.pi / 2, 2 * math.pi * value, false, fill);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.value != value || old.color != color;
}

/// Columns with rounded tops on one baseline; labels under each.
class _Columns extends StatelessWidget {
  const _Columns({
    required this.values,
    required this.labels,
    this.color = Pal.red,
    this.highlightLast = false,
    this.showAll = false,
  });

  final List<int> values;
  final List<String> labels;
  final Color color;

  /// The latest column in full colour, the others lighter.
  final bool highlightLast;

  /// A number over every column (few columns); otherwise over the last and
  /// the highest only.
  final bool showAll;

  @override
  Widget build(BuildContext context) {
    final max = values.fold(0, math.max);
    final top = max == 0 ? -1 : values.indexOf(max);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 700),
      curve: Curves.easeOutCubic,
      builder: (context, t, _) => Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final (i, v) in values.indexed)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (showAll || i == values.length - 1 || i == top)
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: m.Text(bigNum(v),
                            style: const TextStyle(color: Pal.ink, fontSize: 11, fontWeight: FontWeight.w700)),
                      ),
                    const SizedBox(height: 3),
                    LayoutBuilder(
                      builder: (context, box) => Container(
                        height: math.max(2, 82 * (max == 0 ? 0 : v / max) * t),
                        decoration: BoxDecoration(
                          color: !highlightLast || i == values.length - 1 ? color : color.withValues(alpha: 0.3),
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: m.Text(labels[i], style: const TextStyle(color: Pal.muted, fontSize: 10.5)),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}


// ======================================================================
// Seats, funnel, area, treemap, icon tiles.

/// A half circle of seats, filled left to right in the order given.
class _SeatChart extends StatelessWidget {
  const _SeatChart({required this.colors, required this.center, this.dim});

  final List<Color> colors;
  final List<bool>? dim;
  final Widget center;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 900),
        curve: Curves.easeOutCubic,
        builder: (context, t, _) => CustomPaint(
          painter: _SeatPainter(colors: colors, dim: dim, progress: t),
          child: Align(alignment: const Alignment(0, 0.95), child: center),
        ),
      );
}

class _SeatPainter extends CustomPainter {
  _SeatPainter({required this.colors, required this.dim, required this.progress});

  final List<Color> colors;
  final List<bool>? dim;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final n = colors.length;
    if (n == 0) return;
    final cx = size.width / 2;
    final cy = size.height - 4;
    final outer = math.min(size.width / 2, size.height) - 4;
    final inner = outer * 0.42;
    // Rows from inside out; seats in a row grow with its radius.
    final rows = n <= 40 ? 3 : n <= 90 ? 5 : 7;
    final radii = [for (var i = 0; i < rows; i++) inner + (outer - inner) * (i + 0.5) / rows];
    final total = radii.fold(0.0, (a, r) => a + r);
    final perRow = [for (final r in radii) (n * r / total).floor()];
    var left = n - perRow.fold(0, (a, b) => a + b);
    for (var i = rows - 1; left > 0; i = (i - 1 + rows) % rows) {
      perRow[i]++;
      left--;
    }
    final seats = <(double angle, Offset at)>[];
    for (var i = 0; i < rows; i++) {
      final k = perRow[i];
      for (var j = 0; j < k; j++) {
        final a = k == 1 ? math.pi / 2 : math.pi - math.pi * j / (k - 1);
        seats.add((a, Offset(cx + radii[i] * math.cos(a), cy - radii[i] * math.sin(a))));
      }
    }
    // Left to right across all rows, so each colour is one wedge.
    seats.sort((a, b) => b.$1.compareTo(a.$1));
    final dot = math.min((outer - inner) / rows * 0.36, outer * math.pi / (perRow.last + 1) * 0.42);
    final shown = (n * progress).ceil();
    for (var i = 0; i < math.min(shown, seats.length); i++) {
      final off = dim != null && dim![i];
      canvas.drawCircle(seats[i].$2, dot, Paint()..color = off ? colors[i].withValues(alpha: 0.18) : colors[i]);
    }
  }

  @override
  bool shouldRepaint(_SeatPainter old) => old.colors != colors || old.dim != dim || old.progress != progress;
}

/// Bars that narrow step by step: the number inside, the step and its share
/// of the first under it.
class _Funnel extends StatelessWidget {
  const _Funnel({required this.steps});

  final List<(String, int)> steps;

  @override
  Widget build(BuildContext context) {
    final first = steps.isEmpty ? 0 : steps.first.$2;
    const shades = [Color(0xFF6E0A10), Color(0xFF931018), Color(0xFFB3121B), Color(0xFFD5453F), Color(0xFFEE7E6C)];
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 800),
      curve: Curves.easeOutCubic,
      builder: (context, t, _) => LayoutBuilder(
        builder: (context, box) => Column(
          children: [
            for (final (i, (label, n)) in steps.indexed) ...[
              Container(
                width: math.max(96.0, box.maxWidth * (first == 0 ? 0 : n / first)) * t + 1,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: shades[i % shades.length],
                  borderRadius: BorderRadius.circular(10),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: m.Text(bigNum(n),
                        style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800)),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 3, bottom: 8),
                child: Text(
                  i == 0 ? tr(label) : '${tr(label)} · ${_pct(n, first)}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Pal.muted, fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// A smooth line with a soft fill; touch to read a week.
class _AreaChart extends StatefulWidget {
  const _AreaChart({required this.values, required this.labels});

  final List<int> values;
  final List<String> labels;

  @override
  State<_AreaChart> createState() => _AreaChartState();
}

class _AreaChartState extends State<_AreaChart> {
  int? _at;

  int _index(double x, double width) {
    final n = widget.values.length;
    if (n < 2) return 0;
    return ((x / width) * (n - 1)).round().clamp(0, n - 1);
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.values;
    if (v.isEmpty) return const SizedBox.shrink();
    final at = _at ?? v.length - 1;
    return LayoutBuilder(
      builder: (context, box) => GestureDetector(
        onPanDown: (d) => setState(() => _at = _index(d.localPosition.dx, box.maxWidth)),
        onPanUpdate: (d) => setState(() => _at = _index(d.localPosition.dx, box.maxWidth)),
        onPanEnd: (_) => setState(() => _at = null),
        onPanCancel: () => setState(() => _at = null),
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 800),
          curve: Curves.easeOutCubic,
          builder: (context, t, _) => CustomPaint(
            size: Size(box.maxWidth, box.maxHeight),
            painter: _AreaPainter(values: v, labels: widget.labels, at: at, progress: t),
          ),
        ),
      ),
    );
  }
}

class _AreaPainter extends CustomPainter {
  _AreaPainter({required this.values, required this.labels, required this.at, required this.progress});

  final List<int> values;
  final List<String> labels;
  final int at;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    const top = 26.0;
    const bottom = 20.0;
    final h = size.height - top - bottom;
    final maxV = math.max(1, values.fold(0, math.max)).toDouble();
    final n = values.length;
    Offset pt(int i) => Offset(
          n == 1 ? size.width / 2 : size.width * i / (n - 1),
          top + h - h * (values[i] / maxV) * progress,
        );
    // Grid: three faint lines.
    final grid = Paint()
      ..color = const Color(0xFFEFE9E5)
      ..strokeWidth = 1;
    for (var k = 0; k <= 2; k++) {
      final y = top + h * k / 2;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    final line = Path()..moveTo(pt(0).dx, pt(0).dy);
    for (var i = 1; i < n; i++) {
      final a = pt(i - 1);
      final b = pt(i);
      final mx = (a.dx + b.dx) / 2;
      line.cubicTo(mx, a.dy, mx, b.dy, b.dx, b.dy);
    }
    final fill = Path.from(line)
      ..lineTo(pt(n - 1).dx, top + h)
      ..lineTo(pt(0).dx, top + h)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x55B3121B), Color(0x05B3121B)],
        ).createShader(Rect.fromLTWH(0, top, size.width, h)),
    );
    canvas.drawPath(
      line,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFFB3121B),
    );
    // The week being read: a guide, a ringed dot and its number.
    final p = pt(at);
    canvas.drawLine(Offset(p.dx, top), Offset(p.dx, top + h), Paint()..color = const Color(0x33B3121B)..strokeWidth = 1);
    canvas.drawCircle(p, 6, Paint()..color = Colors.white);
    canvas.drawCircle(p, 4.5, Paint()..color = const Color(0xFFB3121B));
    final tp = TextPainter(
      text: TextSpan(
        text: bigNum(values[at]),
        style: const TextStyle(color: Color(0xFF1F1A17), fontSize: 12, fontWeight: FontWeight.w800),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final lx = (p.dx - tp.width / 2).clamp(0.0, size.width - tp.width);
    final bg = RRect.fromRectAndRadius(Rect.fromLTWH(lx - 6, p.dy - tp.height - 14, tp.width + 12, tp.height + 6), const Radius.circular(6));
    canvas.drawRRect(bg, Paint()..color = Colors.white);
    canvas.drawRRect(bg, Paint()..style = PaintingStyle.stroke..color = const Color(0xFFEADFD9));
    tp.paint(canvas, Offset(lx, p.dy - tp.height - 11));
    // Week labels: first, the one being read, and last.
    for (final i in {0, at, n - 1}) {
      final lp = TextPainter(
        text: TextSpan(
          text: labels[i],
          style: TextStyle(
              color: i == at ? const Color(0xFF1F1A17) : const Color(0xFF8A817C),
              fontSize: 10.5,
              fontWeight: i == at ? FontWeight.w700 : FontWeight.w400),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final x = (pt(i).dx - lp.width / 2).clamp(0.0, size.width - lp.width);
      if (i != at && (x - (pt(at).dx - lp.width / 2)).abs() < lp.width + 4) continue;
      lp.paint(canvas, Offset(x, size.height - bottom + 5));
    }
  }

  @override
  bool shouldRepaint(_AreaPainter old) => old.at != at || old.progress != progress || old.values != values;
}

/// Tiles sized by share, split in two again and again.
class _Treemap extends StatelessWidget {
  const _Treemap({required this.items});

  final List<(String, int, String)> items;

  static const _shades = [
    Color(0xFF7A4A00), Color(0xFF8A5A00), Color(0xFFA36A0A), Color(0xFFB97D1A),
    Color(0xFFC99234), Color(0xFFD6A653), Color(0xFFE1BA77), Color(0xFFEACB97),
  ];

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) {
          final rects = <(Rect, int)>[];
          void split(List<int> idx, Rect r) {
            if (idx.isEmpty) return;
            if (idx.length == 1) {
              rects.add((r, idx.first));
              return;
            }
            final total = idx.fold(0, (a, i) => a + items[i].$2);
            var acc = 0;
            var cut = 0;
            for (; cut < idx.length - 1; cut++) {
              if ((acc + items[idx[cut]].$2) * 2 > total && cut > 0) break;
              acc += items[idx[cut]].$2;
            }
            if (cut == 0) cut = 1;
            final a = idx.sublist(0, cut);
            final b = idx.sublist(cut);
            final share = total == 0 ? 0.5 : a.fold(0, (s, i) => s + items[i].$2) / total;
            if (r.width >= r.height) {
              final w = r.width * share;
              split(a, Rect.fromLTWH(r.left, r.top, w, r.height));
              split(b, Rect.fromLTWH(r.left + w, r.top, r.width - w, r.height));
            } else {
              final h = r.height * share;
              split(a, Rect.fromLTWH(r.left, r.top, r.width, h));
              split(b, Rect.fromLTWH(r.left, r.top + h, r.width, r.height - h));
            }
          }

          split([for (var i = 0; i < items.length; i++) i], Offset.zero & box.biggest);
          return Stack(
            children: [
              for (final (r, i) in rects)
                Positioned.fromRect(
                  rect: r.deflate(1.5),
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: _shades[i % _shades.length],
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: r.width < 46 || r.height < 34
                        ? const SizedBox.shrink()
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // One line, shrunk to fit: never broken inside a word.
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(items[i].$1,
                                    maxLines: 1,
                                    softWrap: false,
                                    style: TextStyle(
                                        color: i < 5 ? Colors.white : const Color(0xFF3B2600),
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        height: 1.15)),
                              ),
                              if (r.height >= 52)
                                m.Text(items[i].$3,
                                    style: TextStyle(
                                        color: (i < 5 ? Colors.white : const Color(0xFF3B2600)).withValues(alpha: 0.85),
                                        fontSize: 11.5)),
                            ],
                          ),
                  ),
                ),
            ],
          );
        },
      );
}

class _IconGrid extends StatelessWidget {
  const _IconGrid({required this.tiles});

  final List<(IconData, String, String, Color)> tiles;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) {
          final w = (box.maxWidth - 10) / 2;
          return Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final (icon, label, value, color) in tiles)
                Container(
                  width: w,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(11)),
                        child: Icon(icon, color: Colors.white, size: 19),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            m.Text(value, style: const TextStyle(color: Pal.ink, fontSize: 17, fontWeight: FontWeight.w800)),
                            Text(label,
                                maxLines: 2,
                                style: const TextStyle(color: Pal.muted, fontSize: 11.5, height: 1.2)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          );
        },
      );
}


/// Districts as bubbles: across, how much is visited; up, how many of those
/// noted are ours; size, voters. Top right is strong and worked; bottom left
/// needs a push. Districts with fewer than 50 noted sit on the floor.
class _DistrictBubbles extends StatelessWidget {
  const _DistrictBubbles({required this.districts, required this.onTap});

  final List<BigDistrict> districts;
  final ValueChanged<BigDistrict> onTap;

  static String short(String name) {
    final w = name.split(' ').first;
    return w.length <= 7 ? w : w.substring(0, 6);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) {
          final size = box.biggest;
          final layout = _BubbleLayout(districts, size);
          return GestureDetector(
            onTapUp: (t) {
              final d = layout.hit(t.localPosition);
              if (d != null) onTap(d);
            },
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(milliseconds: 900),
              curve: Curves.easeOutBack,
              builder: (context, t, _) => CustomPaint(size: size, painter: _BubblePainter(layout, t)),
            ),
          );
        },
      );
}

class _BubbleLayout {
  _BubbleLayout(this.districts, this.size) {
    final maxV = districts.fold(1, (a, d) => math.max(a, d.voters));
    plot = Rect.fromLTRB(34, 16, size.width - 10, size.height - 30);
    // The "ours" axis fits the districts, in steps of 5%.
    final rates = [for (final d in districts) if (d.oursRate != null) d.oursRate!];
    final lo = rates.isEmpty ? 0.0 : rates.reduce(math.min);
    final hi = rates.isEmpty ? 0.6 : rates.reduce(math.max);
    yMin = math.max(0, ((lo - 0.04) * 20).floor() / 20);
    yMax = math.min(1, ((hi + 0.04) * 20).ceil() / 20);
    if (yMax - yMin < 0.1) yMax = yMin + 0.1;
    // Kerala averages split the chart into four.
    final voters = districts.fold(0, (a, d) => a + d.voters);
    final noted = districts.fold(0, (a, d) => a + d.noted);
    avgVisited = voters == 0 ? 0.5 : districts.fold(0, (a, d) => a + d.visited) / voters;
    avgOurs = noted == 0 ? (yMin + yMax) / 2 : districts.fold(0, (a, d) => a + d.ours) / noted;
    for (final d in districts) {
      final x = plot.left + plot.width * d.visitedRate.clamp(0.0, 1.0);
      final o = d.oursRate;
      final y = o == null ? plot.bottom : yOf(o);
      final r = 6 + 13 * math.sqrt(d.voters / maxV);
      spots.add((d, Offset(x, y), r));
    }
  }

  late final double yMin;
  late final double yMax;
  late final double avgVisited;
  late final double avgOurs;

  double yOf(double v) => plot.bottom - plot.height * ((v - yMin) / (yMax - yMin)).clamp(0.0, 1.0);

  final List<BigDistrict> districts;
  final Size size;
  late final Rect plot;
  final List<(BigDistrict, Offset, double)> spots = [];

  BigDistrict? hit(Offset at) {
    (BigDistrict, double)? best;
    for (final (d, c, r) in spots) {
      final dist = (at - c).distance;
      if (dist <= r + 10 && (best == null || dist < best.$2)) best = (d, dist);
    }
    return best?.$1;
  }
}

class _BubblePainter extends CustomPainter {
  _BubblePainter(this.l, this.t);

  final _BubbleLayout l;
  final double t;

  void _text(Canvas c, String s, Offset at, {double size = 10, Color color = const Color(0xFF8A817C), bool bold = false, bool centre = false}) {
    final tp = TextPainter(
      text: TextSpan(text: s, style: TextStyle(color: color, fontSize: size, fontWeight: bold ? FontWeight.w700 : FontWeight.w400)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(c, centre ? at - Offset(tp.width / 2, tp.height / 2) : at);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final p = l.plot;
    // Quadrants at Kerala's averages: a soft wash where things stand well and
    // where they need a push.
    final mid = Offset(p.left + p.width * l.avgVisited.clamp(0.0, 1.0), l.yOf(l.avgOurs));
    canvas.drawRect(Rect.fromLTRB(mid.dx, p.top, p.right, mid.dy), Paint()..color = const Color(0x0F1E6B3E));
    canvas.drawRect(Rect.fromLTRB(p.left, mid.dy, mid.dx, p.bottom), Paint()..color = const Color(0x0FB3121B));
    final grid = Paint()
      ..color = const Color(0xFFEFE9E5)
      ..strokeWidth = 1;
    for (final f in [0.0, 0.25, 0.5, 0.75, 1.0]) {
      final x = p.left + p.width * f;
      canvas.drawLine(Offset(x, p.top), Offset(x, p.bottom), grid);
      _text(canvas, '${(f * 100).round()}%', Offset(x - 10, p.bottom + 4));
    }
    for (var k = 0; k <= 4; k++) {
      final f = l.yMin + (l.yMax - l.yMin) * k / 4;
      final y = l.yOf(f);
      canvas.drawLine(Offset(p.left, y), Offset(p.right, y), grid);
      _text(canvas, '${(f * 100).round()}%', Offset(0, y - 6));
    }
    canvas.drawLine(Offset(mid.dx, p.top), Offset(mid.dx, p.bottom),
        Paint()..color = const Color(0xFFD9CFC9)..strokeWidth = 1);
    canvas.drawLine(Offset(p.left, mid.dy), Offset(p.right, mid.dy),
        Paint()..color = const Color(0xFFD9CFC9)..strokeWidth = 1);
    _text(canvas, tr('Visited →'), Offset(p.right - 52, p.bottom + 16), bold: true);
    _text(canvas, tr('Kerala average'), Offset(mid.dx + 4, p.top - 14), color: const Color(0xFF8A817C));
    _text(canvas, tr('Ours ↑'), Offset(0, p.top - 14), bold: true);
    _text(canvas, tr('Strong, worked'), Offset(p.right - 82, p.top + 4), color: const Color(0xFF1E6B3E), bold: true);
    _text(canvas, tr('Needs a push'), Offset(p.left + 6, p.bottom - 16), color: const Color(0xFFB3121B), bold: true);
    // Biggest first, so small ones stay on top and tappable.
    final order = [...l.spots]..sort((a, b) => b.$3.compareTo(a.$3));
    for (final (d, c, r) in order) {
      final rr = r * t.clamp(0.0, 1.2);
      final known = d.oursRate != null;
      canvas.drawCircle(c, rr, Paint()..color = (known ? const Color(0xFFB3121B) : const Color(0xFFB8AEA8)).withValues(alpha: 0.78));
      canvas.drawCircle(c, rr, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = Colors.white);
      if (r >= 13) {
        _text(canvas, _DistrictBubbles.short(d.name), c, size: 9, color: Colors.white, bold: true, centre: true);
      } else {
        _text(canvas, _DistrictBubbles.short(d.name), c + Offset(r + 2, -6), size: 9, color: const Color(0xFF5E5752));
      }
    }
  }

  @override
  bool shouldRepaint(_BubblePainter old) => old.t != t || old.l != l;
}

/// One district on one line: rank, name, visited and ours.
class _DistrictLine extends StatelessWidget {
  const _DistrictLine({required this.rank, required this.d, required this.onTap});

  final int rank;
  final BigDistrict d;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ours = d.oursRate;
    Widget mini(double v, Color c) => SizedBox(
          width: 44,
          height: 6,
          child: Stack(
            children: [
              Container(decoration: BoxDecoration(color: Pal.line, borderRadius: BorderRadius.circular(3))),
              FractionallySizedBox(
                widthFactor: v.clamp(0.0, 1.0),
                child: Container(decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3))),
              ),
            ],
          ),
        );
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(
          children: [
            SizedBox(
              width: 22,
              child: m.Text('$rank', style: const TextStyle(color: Pal.muted, fontSize: 12, fontWeight: FontWeight.w700)),
            ),
            Expanded(
              child: Text(d.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Pal.ink, fontSize: 13.5, fontWeight: FontWeight.w600)),
            ),
            mini(d.visitedRate, Pal.red),
            SizedBox(
              width: 38,
              child: m.Text(_pct(d.visited, d.voters),
                  textAlign: TextAlign.right, style: const TextStyle(color: Pal.ink, fontSize: 12, fontWeight: FontWeight.w700)),
            ),
            const SizedBox(width: 10),
            mini(ours ?? 0, const Color(0xFF6E0A10)),
            SizedBox(
              width: 38,
              child: m.Text(ours == null ? '–' : '${(ours * 100).round()}%',
                  textAlign: TextAlign.right, style: const TextStyle(color: Pal.ink, fontSize: 12, fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      ),
    );
  }
}
