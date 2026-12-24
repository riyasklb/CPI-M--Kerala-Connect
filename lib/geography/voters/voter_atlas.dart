import 'dart:math' as math;

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;
import 'package:flutter/services.dart';

import '../../home/party_style.dart';
import '../../l10n/l10n.dart';
import '../../organisation/org_ui.dart' show OrgSheet, showOrgSheet;
import '../geo_repository.dart';
import 'fit_words.dart';
import 'voter_fronts.dart';
import 'ac_map_data.dart';
import 'voter_data.dart';
import 'voter_widgets.dart';

// Kerala as the way in to the voters: the 140 constituencies on one map.
// Tap a district and the map moves in to it; tap a constituency there for its
// figures and open it. The same map heads the district and constituency pages.
//
// Colours keep the app's meaning: green is "visited", red is "with us", gold
// is "go here first", and each front has its own (voter_fronts.dart). A share of fewer than 50 noted voters
// misleads, so it is never coloured.

/// One constituency with its totals.
class AcStat {
  AcStat(this.booths) : t = OverviewTotals(booths);

  final List<BoothOverview> booths;
  final OverviewTotals t;

  BoothOverview get _b => booths.first;
  String get id => _b.acId;
  int get number => _b.acNumber;
  String get name => _b.acName;
  String get district => _b.districtName ?? '';

  int get undecided => t.leanings[VoterLeaning.undecided] ?? 0;
  int get left => math.max(0, t.total - t.updated);
  double get visited => t.total == 0 ? 0 : t.updated / t.total;
  double? get withUs => t.assessed < 50 ? null : t.withUs / t.assessed;

  /// Who is ahead; null before 50 are noted.
  late final Standing? standing = Standing.of(t);

  /// Points ahead (+) or behind (-) of the strongest rival, among voters noted.
  int? get margin => standing?.margin;

  /// Where a visit counts most: many people still to meet or undecided, in a
  /// close place. Used only to put places in order, never shown as a number.
  late final double need = (left + 2 * undecided) / (3 + (margin?.abs() ?? 6));

  static List<AcStat> from(List<BoothOverview> booths) {
    final g = <String, List<BoothOverview>>{};
    for (final b in booths) {
      g.putIfAbsent(b.acId, () => []).add(b);
    }
    return [for (final l in g.values) AcStat(l)]..sort((a, b) => a.number.compareTo(b.number));
  }

  /// Constituency number -> its place in the order (1 is first).
  static Map<int, int> order(List<AcStat> acs) {
    final l = [for (final a in acs) if (a.left + a.undecided > 0) a]..sort((a, b) => b.need.compareTo(a.need));
    return {for (final (i, a) in l.indexed) a.number: i + 1};
  }
}

enum AtlasLayer {
  /// First, so the map opens on it (owner, 24 December 2026).
  lead('Lead'),
  visits('Visited'),
  withUs('With us'),
  goFirst('Go first');

  const AtlasLayer(this.label);
  final String label;
}

const Color atlasNoData = Color(0xFFEDE8E5);
const Color atlasGreen = Color(0xFF14633F);
const Color atlasBlue = Color(0xFF1F5FAE);
const Color atlasGold = Color(0xFF9A5B00);

const _greens = [Color(0xFFDDEFE4), Color(0xFFB0D9C1), Color(0xFF74BC94), Color(0xFF379163), atlasGreen];
const _reds = [Color(0xFFFADFDA), Color(0xFFF1B0A7), Color(0xFFE07167), Color(0xFFC3282D), Color(0xFF8A0C13)];

/// Green, darker where more are visited.
Color visitColour(double r) => _greens[r >= .65 ? 4 : r >= .5 ? 3 : r >= .35 ? 2 : r >= .2 ? 1 : 0];

/// Red, darker where more are with us.
Color withUsColour(double? r) =>
    r == null ? atlasNoData : _reds[r >= .55 ? 4 : r >= .48 ? 3 : r >= .42 ? 2 : r >= .35 ? 1 : 0];

Color _orderColour(int? rank) => rank == null || rank > 15
    ? atlasNoData
    : rank <= 5
        ? atlasGold
        : const Color(0xFFE6B45C);

Color _colourOf(AcStat? a, AtlasLayer l, Map<int, int> order) => a == null || a.t.total == 0
    ? atlasNoData
    : switch (l) {
        AtlasLayer.visits => visitColour(a.visited),
        AtlasLayer.withUs => withUsColour(a.withUs),
        AtlasLayer.lead => a.standing?.color ?? atlasNoData,
        AtlasLayer.goFirst => _orderColour(order[a.number]),
      };

List<(Color, String)> _legend(AtlasLayer l) => switch (l) {
      AtlasLayer.visits => [
          (_greens[0], '<20%'), (_greens[1], '20–34'), (_greens[2], '35–49'), (_greens[3], '50–64'), (_greens[4], '65%+'),
        ],
      AtlasLayer.withUs => [
          (_reds[0], '<35%'), (_reds[1], '35–41'), (_reds[2], '42–47'), (_reds[3], '48–54'), (_reds[4], '55%+'),
        ],
      // Drawn by _FrontsLegend.
      AtlasLayer.lead => const [],
      AtlasLayer.goFirst => [(atlasGold, tr('First 5')), (const Color(0xFFE6B45C), tr('Next 10'))],
    };

String signed(int v) => v > 0 ? '+$v' : '$v';

/// The shapes, read once from the map data.
class AcShapes {
  AcShapes._();

  static Path _ring(Path p, String ring) {
    final v = ring.split(' ');
    var x = double.parse(v[0]), y = double.parse(v[1]);
    p.moveTo(x, y);
    for (var i = 2; i + 1 < v.length; i += 2) {
      x += double.parse(v[i]);
      y += double.parse(v[i + 1]);
      p.lineTo(x, y);
    }
    return p;
  }

  static final Map<int, Path> paths = {
    for (final e in acMapShapes.entries)
      e.key: () {
        final p = Path();
        for (final r in e.value.$4.split('|')) {
          _ring(p, r).close();
        }
        return p;
      }(),
  };

  static final Map<String, List<int>> byDistrict = () {
    final g = <String, List<int>>{};
    for (final e in acMapShapes.entries) {
      g.putIfAbsent(e.value.$1, () => []).add(e.key);
    }
    return g;
  }();

  static Path _join(Iterable<int> acs) {
    final p = Path();
    for (final n in acs) {
      p.addPath(paths[n]!, Offset.zero);
    }
    return p;
  }

  static final Path state = _join(paths.keys);
  static final Map<String, Path> districts = {for (final e in byDistrict.entries) e.key: _join(e.value)};

  /// The coast, carried on past both ends of Kerala.
  static final Path coast = () {
    final v = [for (final s in acMapCoast.split(' ')) double.parse(s)];
    var x = v[0], y = v[1];
    final p = Path()..moveTo(x - 900, y - 2300);
    p.lineTo(x, y);
    for (var i = 2; i + 1 < v.length; i += 2) {
      x += v[i];
      y += v[i + 1];
      p.lineTo(x, y);
    }
    p.lineTo(x + 1500, y + 1900);
    return p;
  }();

  static String? districtOf(int ac) => acMapShapes[ac]?.$1;
  static Offset centre(int ac) => Offset(acMapShapes[ac]!.$2, acMapShapes[ac]!.$3);
}

/// The map with its layers, legend and the figures of the place chosen.
class KeralaAtlas extends StatefulWidget {
  const KeralaAtlas({
    super.key,
    required this.stats,
    required this.onOpenAc,
    this.onOpenDistrict,
    this.district,
    this.ac,
    this.height = 446,
    this.aside,
    this.layer,
    this.layers = AtlasLayer.values,
    this.chosen,
    this.compare = true,
    this.inset = 20,
  });

  final List<AcStat> stats;

  /// Null: a constituency shows its figures and leads nowhere.
  final ValueChanged<AcStat>? onOpenAc;
  final List<AtlasLayer> layers;

  /// This constituency is chosen from the start.
  final int? chosen;

  /// Kerala's figure under each of the place's.
  final bool compare;

  /// Room at the sides; 0 where the page already leaves it.
  final double inset;

  /// Opens a district by its map key ('d-malappuram').
  final ValueChanged<String>? onOpenDistrict;

  /// Stay on this district (its page).
  final String? district;

  /// Stay on this constituency (its page).
  final int? ac;
  final double height;

  /// Shown in the empty corner over the sea, on the whole map only.
  final Widget? aside;

  /// What the map opens on; the first of [layers] when null.
  final AtlasLayer? layer;

  @override
  State<KeralaAtlas> createState() => _KeralaAtlasState();
}

class _KeralaAtlasState extends State<KeralaAtlas> with TickerProviderStateMixin {
  late final AnimationController _move =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 620), value: 1);
  late final AnimationController _tint =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 700))..forward();

  late AtlasLayer _layer = widget.layer ?? widget.layers.first;
  late Map<int, AcStat> _by;
  late Map<int, int> _order;
  late Map<int, Color> _to;
  Map<int, Color> _from = const {};
  String? _district;
  int? _ac;
  Rect? _camFrom;
  Rect? _camTo;
  Size _size = Size.zero;

  /// The height kept free for the card over a zoomed map.
  static const double _cardRoom = 186;

  bool get _locked => widget.district != null || widget.ac != null;

  @override
  void initState() {
    super.initState();
    _read();
    _place();
  }

  /// Also of the constituencies with no voter lists yet.
  late Map<int, String> _names;

  void _read() {
    _names = {
      for (final a in GeoRepository.instance.allConstituencies) a.number: a.name,
      for (final a in widget.stats) a.number: a.name,
    };
    _by = {for (final a in widget.stats) a.number: a};
    _order = AcStat.order(widget.stats);
    _to = _tints();
  }

  void _place() {
    _ac = widget.ac ?? widget.chosen;
    _district = widget.district ?? (widget.ac == null ? null : AcShapes.districtOf(widget.ac!));
    if (!AcShapes.byDistrict.containsKey(_district)) _district = null;
  }

  Map<int, Color> _tints() => {for (final n in AcShapes.paths.keys) n: _colourOf(_by[n], _layer, _order)};

  @override
  void didUpdateWidget(KeralaAtlas old) {
    super.didUpdateWidget(old);
    if (old.stats != widget.stats) _read();
    if (old.district != widget.district || old.ac != widget.ac) {
      _place();
      _travel();
    }
  }

  @override
  void dispose() {
    _move.dispose();
    _tint.dispose();
    super.dispose();
  }

  void _pick(AtlasLayer l) {
    if (l == _layer) return;
    HapticFeedback.selectionClick();
    setState(() {
      _from = _to;
      _layer = l;
      _to = _tints();
    });
    _tint.forward(from: 0);
  }

  // ---------------------------------------------------------------- camera

  /// The part of the map that fills the box: all of Kerala to the right (the
  /// sea keeps the headline), or the district chosen.
  Rect _target(Size s) {
    final d = widget.ac != null
        ? AcShapes.paths[widget.ac]?.getBounds()
        : _district == null
            ? null
            : AcShapes.districts[_district]?.getBounds();
    if (d == null) {
      final scale = (s.height - 22) / acMapHeight;
      final w = s.width / scale;
      // The land ends where the page's text ends.
      return Rect.fromLTWH(acMapWidth + 20 / scale - w, -8 / scale, w, s.height / scale);
    }
    final pad = widget.ac != null ? 46.0 : 24.0;
    // Room for "All Kerala" above and the place's card below.
    final top = _locked ? 0.0 : 34.0, bottom = _locked ? 0.0 : _cardRoom;
    final scale = math.min((s.width - pad * 2) / d.width, (s.height - top - bottom - pad * 2) / d.height);
    return Rect.fromCenter(
      center: d.center + Offset(0, (bottom - top) / 2 / scale),
      width: s.width / scale,
      height: s.height / scale,
    );
  }

  Rect _cam() =>
      Rect.lerp(_camFrom ?? _camTo, _camTo, Curves.easeInOutCubic.transform(_move.value)) ?? _target(_size);

  void _travel() {
    _camFrom = _camTo == null ? null : _cam();
    _camTo = _target(_size);
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _move.value = 1;
    } else {
      _move.forward(from: 0);
    }
  }

  void _goTo(String? district) {
    HapticFeedback.selectionClick();
    setState(() {
      _district = district;
      _ac = null;
      _travel();
    });
  }

  void _tap(Offset at) {
    final cam = _cam();
    final scale = _size.width / cam.width;
    final p = cam.topLeft + at / scale;
    int? hit;
    for (final e in AcShapes.paths.entries) {
      if (e.value.contains(p)) {
        hit = e.key;
        break;
      }
    }
    if (hit == null) {
      // Thin coastal places: the nearest one within a finger's width.
      var best = 26 / scale;
      for (final n in AcShapes.paths.keys) {
        final d = (AcShapes.centre(n) - p).distance;
        if (d < best) {
          best = d;
          hit = n;
        }
      }
    }
    if (hit == null) {
      if (_ac != null && widget.ac == null) {
        setState(() => _ac = null);
      } else if (!_locked && _district != null) {
        _goTo(null);
      }
      return;
    }
    final d = AcShapes.districtOf(hit);
    if (widget.ac != null) return;
    if (d != _district) {
      if (!_locked) _goTo(d);
      return;
    }
    HapticFeedback.selectionClick();
    setState(() => _ac = _ac == hit ? null : hit);
  }

  // ----------------------------------------------------------------- build

  List<AcStat> _statsOf(String d) => [for (final n in AcShapes.byDistrict[d] ?? const <int>[]) if (_by[n] case final a?) a];

  @override
  Widget build(BuildContext context) {
    final all = OverviewTotals.sum(widget.stats.map((a) => a.t));
    final whole = _district == null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.layers.length > 1) ...[
          Padding(
            padding: EdgeInsets.symmetric(horizontal: widget.inset),
            child: AtlasSwitch<AtlasLayer>(
              values: [for (final l in widget.layers) (l, l.label)],
              selected: _layer,
              onChanged: _pick,
            ),
          ),
          const SizedBox(height: 10),
        ],
        LayoutBuilder(builder: (context, box) {
          final size = Size(box.maxWidth, widget.height);
          if (size != _size) {
            _size = size;
            _camFrom = null;
            _camTo = _target(size);
          }
          return ClipRRect(
            borderRadius: BorderRadius.circular(widget.inset == 0 ? 20 : 0),
            child: SizedBox(
              height: widget.height,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Semantics(
                      label: tr('Map of Kerala by constituency'),
                      image: true,
                      // The lists below reach every place without the map.
                      child: GestureDetector(
                        excludeFromSemantics: true,
                        behavior: HitTestBehavior.opaque,
                        onTapUp: (d) => _tap(d.localPosition),
                        child: RepaintBoundary(
                          child: AnimatedBuilder(
                            animation: Listenable.merge([_move, _tint]),
                            builder: (context, _) => CustomPaint(
                              painter: _AtlasPainter(
                                cam: _cam(),
                                rest: _camTo ?? _target(size),
                                free: _locked
                                    ? Offset.zero & size
                                    : Rect.fromLTRB(0, 34, size.width, size.height - _cardRoom),
                                from: _from,
                                to: _to,
                                tint: Curves.easeOut.transform(_tint.value),
                                district: _district,
                                ac: _ac,
                                names: _names,
                                loaded: _by.keys.toSet(),
                                labels: whole ? 0 : ((_move.value - 0.7) / 0.3).clamp(0.0, 1.0),
                                pins: whole && _layer == AtlasLayer.goFirst
                                    ? {for (final e in _order.entries) if (e.value <= 5) e.key: e.value}
                                    : const {},
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 20,
                    bottom: 14,
                    width: size.width * 0.44,
                    child: IgnorePointer(
                      child: AnimatedOpacity(
                        opacity: whole ? 1 : 0,
                        duration: const Duration(milliseconds: 220),
                        child: _layer == AtlasLayer.lead
                            ? _LeadBoard(stats: widget.stats)
                            : _Headline(layer: _layer, all: all, stats: widget.stats),
                      ),
                    ),
                  ),
                  if (widget.aside != null || _layer == AtlasLayer.lead)
                    Positioned(
                      // Over the sea, clear of the land: on a narrow phone
                      // lower down, where the coast has moved away.
                      left: 20,
                      top: size.width >= 455 ? 6 : 92,
                      width: size.width >= 455 ? 184 : math.max(120.0, size.width - 225),
                      child: IgnorePointer(
                        child: AnimatedOpacity(
                          opacity: whole ? 1 : 0,
                          duration: const Duration(milliseconds: 220),
                          child: _layer == AtlasLayer.lead ? _LeadTitle(all: all) : widget.aside!,
                        ),
                      ),
                    ),
                  if (!whole && !_locked)
                    Positioned(
                      left: 14,
                      right: 14,
                      bottom: 12,
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: const [BoxShadow(color: Color(0x292A1A14), blurRadius: 22, offset: Offset(0, 7))],
                        ),
                        child: _panel(all),
                      ),
                    ),
                  if (!whole && !_locked)
                    Positioned(
                      left: 16,
                      top: 4,
                      child: Material(
                        color: Colors.white,
                        elevation: 3,
                        shadowColor: const Color(0x40000000),
                        shape: const StadiumBorder(),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () => _goTo(null),
                          child: const Padding(
                            padding: EdgeInsets.fromLTRB(10, 11, 16, 11),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              Icon(Icons.zoom_out_map_rounded, size: 18, color: Pal.ink),
                              SizedBox(width: 7),
                              Text('All Kerala',
                                  style: TextStyle(color: Pal.ink, fontSize: 13.5, fontWeight: FontWeight.w600)),
                            ]),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          );
        }),
        const SizedBox(height: 12),
        Padding(padding: EdgeInsets.symmetric(horizontal: widget.inset), child: _layer == AtlasLayer.lead ? _FrontsLegend(stats: widget.stats) : _LegendBar(items: _legend(_layer))),
        if (whole || _locked) Padding(padding: EdgeInsets.fromLTRB(widget.inset, 14, widget.inset, 0), child: _panel(all)),
      ],
    );
  }

  Widget _panel(OverviewTotals all) {
    final n = _ac;
    if (n != null) {
      final a = _by[n];
      return PlaceSummary(
        key: ValueKey(n),
        name: widget.ac != null ? '' : '$n ${tr(a?.name ?? _names[n] ?? '')}'.trim(),
        line: a == null ? tr('No voter lists here yet') : '${tr(a.district)} · ${voterCompact(a.t.total)} ${tr('voters')}',
        t: a?.t,
        visitsOnly: widget.layers.length == 1,
        kerala: widget.ac != null || !widget.compare ? null : all,
        onOpen: a == null || widget.ac != null || widget.onOpenAc == null ? null : () => widget.onOpenAc!(a),
      );
    }
    final d = _district;
    if (d != null) {
      final acs = _statsOf(d);
      final t = OverviewTotals.sum(acs.map((a) => a.t));
      return PlaceSummary(
        key: ValueKey(d),
        name: widget.district != null
            ? ''
            : acs.isEmpty
                ? tr('No voter lists here yet')
                : tr(acs.first.district),
        line: acs.isEmpty
            ? ''
            : '${acs.length} / ${AcShapes.byDistrict[d]?.length ?? acs.length} ${tr('constituencies')} · ${voterCompact(t.total)} ${tr('voters')}${widget.district == null ? '' : ' · ${tr('tap one')}'}',
        t: acs.isEmpty ? null : t,
        visitsOnly: widget.layers.length == 1,
        kerala: widget.district != null || !widget.compare ? null : all,
        onOpen: acs.isEmpty || widget.district != null || widget.onOpenDistrict == null
            ? null
            : () => widget.onOpenDistrict!(d),
      );
    }
    return const Row(children: [
      Icon(Icons.touch_app_outlined, size: 17, color: Pal.muted),
      SizedBox(width: 7),
      Expanded(
        child: Text('Tap a district to move in, then a constituency',
            style: TextStyle(color: Pal.muted, fontSize: 13)),
      ),
    ]);
  }
}

/// The one number for the layer shown, over the sea.
class _Headline extends StatelessWidget {
  const _Headline({required this.layer, required this.all, required this.stats});

  final AtlasLayer layer;
  final OverviewTotals all;
  final List<AcStat> stats;

  @override
  Widget build(BuildContext context) {
    final (big, line, colour) = switch (layer) {
      AtlasLayer.visits => (
          '${voterPct(all.updated, all.total)}%',
          tr('${voterCompact(all.updated)} of ${voterCompact(all.total)} voters visited'),
          atlasGreen,
        ),
      AtlasLayer.withUs => (
          all.assessed < 50 ? voterNum(all.withUs) : '${voterPct(all.withUs, all.assessed)}%',
          tr('with us, among ${voterCompact(all.assessed)} voters noted'),
          Pal.red,
        ),
      // Its own board: _LeadBoard.
      AtlasLayer.lead => ('', '', Pal.red),
      AtlasLayer.goFirst => ('${math.min(15, AcStat.order(stats).length)}', tr('places where house visits count most now'), atlasGold),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: m.Text(big,
              style: TextStyle(
                  color: colour, fontSize: 62, fontWeight: FontWeight.w700, height: 1, letterSpacing: -2.5)),
        ),
        const SizedBox(height: 5),
        m.Text(line, style: const TextStyle(color: Pal.inkSoft, fontSize: 13.5, height: 1.35, fontWeight: FontWeight.w500)),
      ],
    );
  }
}

/// What the lead map shows, over the sea at the top.
class _LeadTitle extends StatelessWidget {
  const _LeadTitle({required this.all});

  final OverviewTotals all;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Who is ahead', style: Pal.serif(size: 20, height: 1.2)),
        const SizedBox(height: 3),
        m.Text(tr('Among ${voterCompact(all.assessed)} voters noted. Not a forecast.'),
            style: const TextStyle(color: Pal.muted, fontSize: 12.5, height: 1.35)),
      ]);
}

/// The constituencies each front is ahead in, like a result board.
class _LeadBoard extends StatelessWidget {
  const _LeadBoard({required this.stats});

  final List<AcStat> stats;

  @override
  Widget build(BuildContext context) {
    final count = frontCounts(stats);
    final close = stats.where((a) => a.standing?.close ?? false).length;
    final rest = [for (final f in Front.values) if (f != Front.ldf && (count[f] ?? 0) > 0) f];
    Widget key(Color c, String label, int n) => Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 10, height: 10, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3))),
          const SizedBox(width: 6),
          Flexible(child: Text(label, style: const TextStyle(color: Pal.inkSoft, fontSize: 13, height: 1.3))),
          const SizedBox(width: 5),
          m.Text('$n', style: const TextStyle(color: Pal.ink, fontSize: 15, fontWeight: FontWeight.w700, height: 1.3)),
        ]);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        m.Text('${count[Front.ldf] ?? 0}',
            style: TextStyle(color: Front.ldf.color, fontSize: 56, fontWeight: FontWeight.w700, height: 1, letterSpacing: -2.2)),
        const SizedBox(height: 3),
        m.Text(tr('LDF ahead, of ${stats.length}'),
            style: const TextStyle(color: Pal.ink, fontSize: 13.5, fontWeight: FontWeight.w600, height: 1.35)),
        const SizedBox(height: 8),
        FrontsBar(parts: [
          for (final f in [Front.ldf, ...rest]) (f.color, count[f] ?? 0),
          (frontsClose, close),
        ]),
        const SizedBox(height: 8),
        Wrap(spacing: 14, runSpacing: 3, children: [
          for (final f in rest) key(f.color, f.label, count[f]!),
          if (close > 0) key(frontsClose, 'Level', close),
        ]),
      ],
    );
  }
}

/// Constituencies by the front ahead; the close ones are left out.
Map<Front, int> frontCounts(Iterable<AcStat> stats) {
  final out = <Front, int>{};
  for (final a in stats) {
    if (a.standing?.ahead case final f?) out[f] = (out[f] ?? 0) + 1;
  }
  return out;
}

/// Each front with its two shades, and grey for close.
class _FrontsLegend extends StatelessWidget {
  const _FrontsLegend({required this.stats});

  final List<AcStat> stats;

  @override
  Widget build(BuildContext context) {
    final count = frontCounts(stats);
    final split = !count.containsKey(Front.against);
    final shown = [
      Front.ldf,
      if (split) ...[Front.udf, Front.bjp],
      for (final f in Front.values) if (f.index > Front.bjp.index && count.containsKey(f)) f,
    ];
    Widget part(List<Color> shades, String label, int flex) => Expanded(
          flex: flex,
          child: Column(children: [
            Row(children: [for (final c in shades) Expanded(child: Container(height: 8, color: c))]),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(label, maxLines: 1, style: const TextStyle(color: Pal.ink, fontSize: 12, fontWeight: FontWeight.w600)),
            ),
          ]),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final f in shown) ...[part([f.pale, f.color], f.label, 3), const SizedBox(width: 6)],
        part(const [frontsClose], 'Level', 2),
      ]),
      const SizedBox(height: 6),
      const Text('Dark: ahead by 10 points or more. Pale: by less.', style: TextStyle(color: Pal.muted, fontSize: 12)),
    ]);
  }
}

/// The colours as one bar, each with its meaning under it.
class _LegendBar extends StatelessWidget {
  const _LegendBar({required this.items});

  final List<(Color, String)> items;

  @override
  Widget build(BuildContext context) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (i, (c, label)) in items.indexed) ...[
            if (i > 0) const SizedBox(width: 2),
            Expanded(
              child: Column(children: [
                Container(height: 6, color: c),
                const SizedBox(height: 4),
                m.Text(label, maxLines: 1, style: const TextStyle(color: Pal.muted, fontSize: 11.5)),
              ]),
            ),
          ],
        ],
      );
}

/// A place in three figures, each beside Kerala's, and the way in.
class PlaceSummary extends StatelessWidget {
  const PlaceSummary({super.key, required this.name, required this.line, this.t, this.kerala, this.onOpen, this.visitsOnly = false});

  /// Who is with us is not known for this part of the place.
  final bool visitsOnly;

  final String name;
  final String line;
  final OverviewTotals? t;

  /// To compare with; left out on the place's own page.
  final OverviewTotals? kerala;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final t = this.t;
    final k = kerala;
    Widget figure(String value, String label, Color c, String? all) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            m.Text(value, style: TextStyle(color: c, fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: -0.6, height: 1.1)),
            const SizedBox(height: 2),
            m.Text(label, style: const TextStyle(color: Pal.ink, fontSize: 12.5, fontWeight: FontWeight.w500)),
            if (all != null) m.Text('${tr('Kerala')} $all', style: const TextStyle(color: Pal.muted, fontSize: 12)),
          ]),
        );
    final standing = t == null || visitsOnly ? null : Standing.of(t);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (name.isNotEmpty || line.isNotEmpty) Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (name.isNotEmpty)
                m.Text(name, maxLines: 2, overflow: TextOverflow.ellipsis, style: Pal.serif(size: 21, height: 1.15)),
              if (line.isNotEmpty) ...[
                if (name.isNotEmpty) const SizedBox(height: 3),
                m.Text(line, style: const TextStyle(color: Pal.muted, fontSize: 13)),
              ],
            ]),
          ),
          if (onOpen != null) ...[
            const SizedBox(width: 12),
            FilledButton(
              onPressed: onOpen,
              style: FilledButton.styleFrom(
                backgroundColor: Pal.red,
                foregroundColor: Colors.white,
                minimumSize: const Size(84, 44),
                shape: const StadiumBorder(),
              ),
              child: const Text('View', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
            ),
          ],
        ]),
        if (t != null) ...[
          const SizedBox(height: 14),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            figure('${voterPct(t.updated, t.total)}%', tr('visited'), atlasGreen,
                k == null ? null : '${voterPct(k.updated, k.total)}%'),
            if (standing != null) Expanded(flex: 2, child: _FrontsLine(standing)),
            if (standing == null && !visitsOnly) figure('–', tr('with us'), Pal.red, null),
          ]),
          if (t.assessed < 50 && !visitsOnly) ...[
            const SizedBox(height: 8),
            const Text('Shares show once 50 voters are noted.', style: TextStyle(color: Pal.muted, fontSize: 12.5)),
          ],
        ],
      ],
    );
  }
}

/// Who is ahead in one place, and every front's share.
class _FrontsLine extends StatelessWidget {
  const _FrontsLine(this.standing);

  final Standing standing;

  @override
  Widget build(BuildContext context) {
    final s = standing;
    final shown = [
      for (final f in Front.values)
        if (f == Front.ldf || (s.votes[f] ?? 0) > 0) f,
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      m.Text(
        s.close ? tr('Too close to call') : tr('${s.first.label} ahead by ${s.lead} points'),
        style: TextStyle(
            color: s.close || s.first == Front.bjp ? Pal.ink : s.first.color, fontSize: 15, fontWeight: FontWeight.w700, height: 1.25),
      ),
      const SizedBox(height: 6),
      FrontsBar(
        parts: [for (final f in shown) (f.color, s.votes[f]!)],
        rest: s.noted - s.votes.values.fold(0, (a, b) => a + b),
      ),
      const SizedBox(height: 6),
      Wrap(spacing: 10, runSpacing: 2, children: [
        for (final f in shown)
          Row(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 8, height: 8, decoration: BoxDecoration(color: f.color, borderRadius: BorderRadius.circular(2))),
            const SizedBox(width: 4),
            m.Text('${f == Front.other ? trAs('Other', 'people') : tr(f.label)} ${s.share(f)}%',
                style: const TextStyle(color: Pal.inkSoft, fontSize: 12)),
          ]),
      ]),
    ]);
  }
}

/// Two to four choices in one quiet row; the chosen one is lifted.
class AtlasSwitch<T> extends StatelessWidget {
  const AtlasSwitch({super.key, required this.values, required this.selected, required this.onChanged});

  final List<(T, String)> values;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(color: const Color(0xFFF3EFEC), borderRadius: BorderRadius.circular(13)),
        child: LayoutBuilder(builder: (context, box) {
          // Each choice as wide as its word needs, all words in one size.
          const side = 5.0;
          final fit = FitWords.of(
            context,
            [for (final (_, label) in values) tr(label)],
            const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
            box.maxWidth - values.length * side * 2,
          );
          final spare = math.max(0.0, box.maxWidth - fit.total) / values.length;
          final even = box.maxWidth / values.length;
          final equal = fit.widths.every((w) => w + side * 2 <= even);
          return Row(children: [
          for (final (i, (v, label)) in values.indexed)
            SizedBox(
              width: equal ? even : fit.widths[i] + spare,
              child: Semantics(
                button: true,
                selected: v == selected,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onChanged(v),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: v == selected ? Colors.white : const Color(0x00FFFFFF),
                      borderRadius: BorderRadius.circular(10),
                      boxShadow: v == selected
                          ? const [BoxShadow(color: Color(0x1A2A1A14), blurRadius: 6, offset: Offset(0, 1))]
                          : null,
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(label,
                          style: TextStyle(
                              color: v == selected ? Pal.ink : Pal.muted,
                              fontSize: 13.5 * fit.scale,
                              fontWeight: v == selected ? FontWeight.w600 : FontWeight.w500)),
                    ),
                  ),
                ),
              ),
            ),
          ]);
        }),
      );
}

/// A name on the map: where its middle is from the constituency's middle, its
/// size, and the end of the line when it stands beside the district.
typedef _NameSpot = ({Offset at, double size, Offset? lead});

class _AtlasPainter extends CustomPainter {
  _AtlasPainter({
    required this.cam,
    required this.rest,
    required this.free,
    required this.from,
    required this.to,
    required this.tint,
    required this.district,
    required this.ac,
    required this.names,
    required this.loaded,
    required this.labels,
    required this.pins,
  });

  final Rect cam;

  /// Where the map comes to rest, and the part of it nothing covers.
  final Rect rest;
  final Rect free;
  final Map<int, Color> from;
  final Map<int, Color> to;
  final double tint;
  final String? district;
  final int? ac;
  final Map<int, String> names;

  /// Constituencies with voter lists.
  final Set<int> loaded;
  final double labels;
  final Map<int, int> pins;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / cam.width;
    canvas.save();
    canvas.scale(s);
    canvas.translate(-cam.left, -cam.top);

    // The sea, in three depths along the coast; land covers the inner half.
    for (final (w, c) in const [(640.0, Color(0xFFF5FAFC)), (380.0, Color(0xFFEAF3F8)), (150.0, Color(0xFFDCEBF3))]) {
      canvas.drawPath(
        AcShapes.coast,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = w
          ..strokeJoin = StrokeJoin.round
          ..color = c,
      );
    }
    // The sea fades out above and below instead of ending in a straight cut.
    for (final (y, dir) in [(cam.top, 1.0), (cam.top + size.height / s, -1.0)]) {
      final end = y + dir * 46 / s;
      final r = Rect.fromLTRB(cam.left - 1, math.min(y, end) - (dir > 0 ? 1 : 0), cam.left + size.width / s + 1,
          math.max(y, end) + (dir > 0 ? 0 : 1));
      canvas.drawRect(
        r,
        Paint()
          ..shader = LinearGradient(
            begin: dir > 0 ? Alignment.topCenter : Alignment.bottomCenter,
            end: dir > 0 ? Alignment.bottomCenter : Alignment.topCenter,
            colors: const [Pal.page, Color(0x00FFFFFF)],
          ).createShader(r),
      );
    }
    // Kerala as a raised plate: a soft shadow and an edge under it.
    canvas.save();
    canvas.translate(0, 9 / s);
    canvas.drawPath(
      AcShapes.state,
      Paint()
        ..color = const Color(0x262A1A14)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 7 / s),
    );
    canvas.translate(0, -5 / s);
    canvas.drawPath(AcShapes.state, Paint()..color = const Color(0xFFC9BDB6));
    canvas.restore();

    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..color = Colors.white;
    for (final e in AcShapes.paths.entries) {
      // Through pale: red straight to green would pass through brown.
      var c = tint < 0.5
          ? Color.lerp(from[e.key] ?? atlasNoData, atlasNoData, tint * 2)!
          : Color.lerp(atlasNoData, to[e.key] ?? atlasNoData, tint * 2 - 1)!;
      final inside = district == null || AcShapes.districtOf(e.key) == district;
      if (!inside) c = Color.lerp(c, const Color(0xFFF8F6F4), 0.9)!;
      canvas.drawPath(e.value, Paint()..color = c);
      canvas.drawPath(e.value, line..strokeWidth = (district == null ? 0.7 : 1.2) / s);
    }
    if (district == null) {
      for (final p in AcShapes.byDistrict.keys) {
        _districtEdge(canvas, p, s);
      }
    } else {
      _districtEdge(canvas, district!, s, colour: Pal.inkSoft, width: 1.5);
    }
    final chosen = ac == null ? null : AcShapes.paths[ac];
    if (chosen != null) {
      canvas.drawPath(chosen, Paint()
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 2.6 / s
        ..color = Pal.ink);
    }
    canvas.restore();

    Offset at(int n) => (AcShapes.centre(n) - cam.topLeft) * s;
    if (labels > 0 && district != null) {
      final spots = _spots(size);
      // Lines first, so they pass behind the names.
      for (final e in spots.entries) {
        final lead = e.value.lead;
        if (lead == null) continue;
        final c = at(e.key);
        canvas.drawLine(c, c + lead, Paint()
          ..strokeWidth = 1
          ..color = Pal.muted.withValues(alpha: labels));
        canvas.drawCircle(c, 2.2, Paint()..color = Pal.ink.withValues(alpha: labels));
      }
      for (final e in spots.entries) {
        final (n, spot) = (e.key, e.value);
        final dark = spot.lead == null && (to[n] ?? atlasNoData).computeLuminance() < 0.36;
        final tp = _text(tr(names[n]!), spot.size, (dark ? Colors.white : Pal.ink).withValues(alpha: labels), FontWeight.w600, 112,
            glow: (dark ? Color.lerp(to[n], Colors.black, 0.35)! : Colors.white).withValues(alpha: labels * 0.85));
        tp.paint(canvas, at(n) + spot.at - Offset(tp.width / 2, tp.height / 2));
      }
    }
    for (final e in pins.entries) {
      final c = at(e.key);
      canvas.drawCircle(c, 11.5, Paint()..color = Colors.white);
      canvas.drawCircle(c, 10, Paint()..color = Pal.ink);
      final tp = _text('${e.value}', 11.5, Colors.white, FontWeight.w700, 20);
      tp.paint(canvas, c - Offset(tp.width / 2, tp.height / 2));
    }
  }

  static Object? _spotKey;
  static Map<int, _NameSpot> _spotCache = const {};

  /// Where each name of the district goes, worked out once for the resting
  /// map: in the middle of its constituency, else moved a little inside it,
  /// else a little smaller, else beside the district with a line to it.
  Map<int, _NameSpot> _spots(Size size) {
    final list = [
      for (final n in AcShapes.byDistrict[district] ?? const <int>[])
        if (names[n] != null) n,
    ];
    final key = Object.hash(rest, size, free, district, ac, Object.hashAllUnordered(loaded),
        Object.hashAll([for (final n in list) tr(names[n]!)]));
    if (key == _spotKey) return _spotCache;

    final s = size.width / rest.width;
    Offset at(int n) => (AcShapes.centre(n) - rest.topLeft) * s;
    final spots = <int, _NameSpot>{};
    // "All Kerala" sits in the top corner.
    final used = <Rect>[if (free.top > 0) const Rect.fromLTWH(0, 0, 112, 46)];
    bool taken(Rect r) => used.any((u) => u.overlaps(r));

    // The chosen one first, then those with voter lists.
    int rank(int n) => n == ac ? 0 : loaded.contains(n) ? 1 : 2;
    list.sort((a, b) => rank(a) != rank(b) ? rank(a) - rank(b) : a.compareTo(b));
    final outside = <int>[];
    for (final n in list) {
      final shape = AcShapes.paths[n]!;
      _NameSpot? found;
      for (final fs in const [11.0, 10.0, 9.0]) {
        final tp = _text(tr(names[n]!), fs, Pal.ink, FontWeight.w600, 112);
        for (final d in _nudges) {
          if (d != Offset.zero && !shape.contains(AcShapes.centre(n) + d / s)) continue;
          final r = Rect.fromCenter(center: at(n) + d, width: tp.width, height: tp.height);
          if (taken(r)) continue;
          used.add(r.inflate(1.5));
          found = (at: d, size: fs, lead: null);
          break;
        }
        if (found != null) break;
      }
      found == null ? outside.add(n) : spots[n] = found;
    }

    final whole = _edge(district!);
    for (final n in outside) {
      final tp = _text(tr(names[n]!), 10, Pal.ink, FontWeight.w600, 112);
      final c = at(n);
      var best = double.infinity;
      Rect? place;
      for (var dy = -84.0; dy <= 84; dy += 7) {
        for (final side in const [-1, 1]) {
          for (var q = 20.0; q < 250; q += 8) {
            final x = c.dx + side * q;
            final r = Rect.fromLTWH(side < 0 ? x - tp.width : x, c.dy + dy - tp.height / 2, tp.width, tp.height);
            if (r.left < 6 || r.right > size.width - 6) break;
            if (r.top < 4 || r.bottom > free.bottom - 2) break;
            if (taken(r)) continue;
            var over = false;
            for (var i = 0; i <= 4 && !over; i++) {
              for (final y in [r.top, r.bottom]) {
                if (whole.contains(rest.topLeft + Offset(r.left + r.width * i / 4, y) / s)) over = true;
              }
            }
            if (over) continue;
            // The nearest place, going round the other names where it can.
            final end = Offset(x, c.dy + dy);
            var crossed = 0;
            for (var i = 1; i < 30; i++) {
              final o = Offset.lerp(c, end, i / 30)!;
              if (used.any((u) => u.contains(o))) crossed++;
            }
            final cost = (end - c).distance + crossed * 12;
            if (cost < best) {
              best = cost;
              place = r;
            }
            break;
          }
        }
      }
      if (place == null) continue;
      used.add(place.inflate(2));
      final left = place.center.dx < c.dx;
      spots[n] = (
        at: place.center - c,
        size: 10,
        lead: Offset(left ? place.right + 2 : place.left - 2, place.center.dy) - c,
      );
    }
    _spotKey = key;
    return _spotCache = spots;
  }

  static final List<Offset> _nudges = [
    for (final y in const [0.0, -6.0, 6.0, -11.0, 11.0, -17.0, 17.0])
      for (final x in const [0.0, -10.0, 10.0, -20.0, 20.0, -32.0, 32.0]) Offset(x, y),
  ]..sort((a, b) => a.distance.compareTo(b.distance));

  /// District edges a little heavier than constituency ones.
  void _districtEdge(Canvas canvas, String d, double s, {Color colour = Colors.white, double width = 2}) {
    canvas.drawPath(_edge(d), Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = width / s
      ..color = colour);
  }

  static final Map<String, Path> _edges = {};
  static Path _edge(String d) => _edges[d] ??= () {
        var p = Path();
        for (final n in AcShapes.byDistrict[d]!) {
          p = Path.combine(PathOperation.union, p, AcShapes.paths[n]!);
        }
        return p;
      }();

  TextPainter _text(String s, double size, Color c, FontWeight w, double max, {Color? glow}) => TextPainter(
        text: TextSpan(
          text: s,
          style: TextStyle(
              fontFamily: Pal.sansFont, fontFamilyFallback: Pal.sansFallback, color: c, fontSize: size, fontWeight: w, height: 1.1,
              shadows: glow == null ? null : [Shadow(color: glow, blurRadius: 3), Shadow(color: glow, blurRadius: 5)]),
        ),
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: max);

  @override
  bool shouldRepaint(_AtlasPainter old) =>
      old.cam != cam ||
      old.tint != tint ||
      old.to != to ||
      old.district != district ||
      old.ac != ac ||
      old.labels != labels ||
      old.rest != rest ||
      old.loaded.length != loaded.length ||
      old.pins.length != pins.length;
}

/// A district's own outline with its constituencies coloured, for lists.
class DistrictShape extends StatelessWidget {
  const DistrictShape({super.key, required this.district, required this.colours, this.size = 44});

  final String district;
  final Map<int, Color> colours;
  final double size;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _ShapePainter(district, colours));
}

class _ShapePainter extends CustomPainter {
  _ShapePainter(this.district, this.colours);

  final String district;
  final Map<int, Color> colours;

  @override
  void paint(Canvas canvas, Size size) {
    final b = AcShapes.districts[district]?.getBounds();
    if (b == null) return;
    final s = math.min(size.width / b.width, size.height / b.height);
    canvas.translate((size.width - b.width * s) / 2, (size.height - b.height * s) / 2);
    canvas.scale(s);
    canvas.translate(-b.left, -b.top);
    for (final n in AcShapes.byDistrict[district]!) {
      canvas.drawPath(AcShapes.paths[n]!, Paint()..color = colours[n] ?? atlasNoData);
      canvas.drawPath(AcShapes.paths[n]!, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.6 / s
        ..color = Colors.white);
    }
  }

  @override
  bool shouldRepaint(_ShapePainter old) => old.district != district || old.colours != colours;
}

/// Every booth of a place as one small square, in booth order: the gaps show
/// at once. Tap one for its name, then open it.
class BoothWall extends StatefulWidget {
  const BoothWall({super.key, required this.booths, required this.onOpen, this.visitsOnly = false});

  /// Who is with us is not known booth by booth here.
  final bool visitsOnly;

  final List<BoothOverview> booths;
  final ValueChanged<BoothOverview> onOpen;

  @override
  State<BoothWall> createState() => _BoothWallState();
}

class _BoothWallState extends State<BoothWall> {
  bool _withUs = false;
  String? _id;

  /// The booth's figures come up from the bottom: the wall is taller than the
  /// phone, so anything under it would not be seen.
  Future<void> _show(BoothOverview b) async {
    HapticFeedback.selectionClick();
    setState(() => _id = b.partId);
    final open = await showOrgSheet<bool>(
      context,
      Builder(
        builder: (context) => OrgSheet(
          title: '${tr('Booth')} ${b.partNumber}',
          subtitle: (b.stationName ?? '').isEmpty ? null : b.stationName,
          children: [
            const SizedBox(height: 6),
            if (widget.visitsOnly)
              m.Text('${voterNum(b.updated)} ${tr('of')} ${voterNum(b.total)} ${tr("of this committee's voters visited")}',
                  style: const TextStyle(color: Pal.inkSoft, fontSize: 14.5))
            else
              PlaceSummary(name: '', line: '${voterNum(b.total)} ${tr('voters')} · ${voterNum(b.households)} ${tr('houses')}', t: OverviewTotals([b])),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              style: FilledButton.styleFrom(
                backgroundColor: Pal.red,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(50),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              child: const Text('Open booth page', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
            ),
          ],
        ),
      ),
    );
    if (open == true && mounted) widget.onOpen(b);
  }

  Color _colour(BoothOverview b) => _withUs
      ? withUsColour(b.assessed < 50 ? null : b.withUs / b.assessed)
      : visitColour(b.total == 0 ? 0 : b.updated / b.total);

  @override
  Widget build(BuildContext context) {
    final booths = [...widget.booths]..sort((a, b) =>
        a.acNumber != b.acNumber ? a.acNumber.compareTo(b.acNumber) : a.partNumber.compareTo(b.partNumber));
    final low = booths.where((b) => b.total > 0 && b.updated / b.total < .2).length;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Booth by booth', style: Pal.serif(size: 20.5)),
      const SizedBox(height: 3),
      m.Text(
        low == 0
            ? '${booths.length} ${tr('booths')}'
            : '${voterNum(low)} ${tr('of')} ${voterNum(booths.length)} ${tr('booths are under 20% visited')}',
        style: const TextStyle(color: Pal.muted, fontSize: 13.5),
      ),
      const SizedBox(height: 2),
      const Text('Tap a booth to see it', style: TextStyle(color: Pal.muted, fontSize: 13.5)),
      const SizedBox(height: 14),
      if (!widget.visitsOnly) ...[
        AtlasSwitch<bool>(
          values: const [(false, 'Visited'), (true, 'With us')],
          selected: _withUs,
          onChanged: (v) => setState(() => _withUs = v),
        ),
        const SizedBox(height: 12),
      ],
      LayoutBuilder(builder: (context, box) {
        const gap = 3.0;
        final columns = math.max(6, (box.maxWidth / 33).floor());
        final side = (box.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(spacing: gap, runSpacing: gap, children: [
          for (final b in booths)
            Semantics(
              button: true,
              label: '${tr('Booth')} ${b.partNumber}',
              child: GestureDetector(
                onTap: () => _show(b),
                child: Container(
                  // A hair under, so rounding never drops a square to the next row.
                  width: side - 0.01,
                  height: side,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: _colour(b),
                    borderRadius: BorderRadius.circular(6),
                    border: b.partId == _id ? Border.all(color: Pal.ink, width: 2.2) : null,
                  ),
                  child: ExcludeSemantics(
                    child: m.Text('${b.partNumber}',
                        textScaler: TextScaler.noScaling,
                        style: TextStyle(
                            color: _colour(b).computeLuminance() < 0.36 ? Colors.white : Pal.ink,
                            fontSize: 11,
                            fontWeight: FontWeight.w600)),
                  ),
                ),
              ),
            ),
        ]);
      }),
      const SizedBox(height: 12),
      _LegendBar(items: _legend(_withUs ? AtlasLayer.withUs : AtlasLayer.visits)),
    ]);
  }
}

/// Who lives in a place, in plain figures.
class PlaceFacts extends StatelessWidget {
  const PlaceFacts({super.key, required this.t});

  final OverviewTotals t;

  @override
  Widget build(BuildContext context) {
    final facts = [
      ('Not visited yet', math.max(0, t.total - t.updated)),
      ('Families', t.households),
      ('Booths', t.booths),
      ('Women', t.women),
      ('Men', t.men),
      ('Phones', t.withPhone),
      ('First-time', t.firstTime),
      ('Aged 60+', t.seniors),
    ];
    return LayoutBuilder(builder: (context, box) {
      final w = (box.maxWidth - 24) / 3;
      return Wrap(spacing: 12, runSpacing: 16, children: [
        for (final (label, n) in facts)
          SizedBox(
            width: w - 0.01,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: m.Text(voterCompact(n),
                    style: const TextStyle(color: Pal.ink, fontSize: 19, fontWeight: FontWeight.w700, letterSpacing: -0.3)),
              ),
              Text(label, style: const TextStyle(color: Pal.muted, fontSize: 12.5)),
            ]),
          ),
      ]);
    });
  }
}

/// A heading and its one-line answer; no box around it.
class VoterSection extends StatelessWidget {
  const VoterSection({super.key, required this.title, this.line, this.action, required this.child});

  final String title;
  final String? line;
  final Widget? action;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: Pal.serif(size: 22, height: 1.15)),
                if (line != null) ...[
                  const SizedBox(height: 4),
                  m.Text(line!, style: const TextStyle(color: Pal.muted, fontSize: 13.5, height: 1.4)),
                ],
              ]),
            ),
            if (action != null) action!,
          ]),
          const SizedBox(height: 14),
          child,
        ],
      );
}
