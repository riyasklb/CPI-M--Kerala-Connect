import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart' hide Text;

import '../../organisation/data/org_models.dart';
import '../../organisation/data/org_repository.dart';
import '../../organisation/org_ui.dart';
import '../../l10n/l10n.dart';
import '../public_content.dart';
import 'district_identity.dart';
import 'explore_org_screen.dart' show openCommittee;
import 'kerala_map_data.dart';
import 'leadership_screen.dart' show LeaderAvatar;
import 'visitor_widgets.dart';

const Color _gold = Color(0xFFF2B233);

/// District outlines as paths in a 1000-wide box (height by the aspect).
/// Built once; painters scale them to whatever size they draw at.
class KeralaShapes {
  KeralaShapes._();

  static const double width = 1000;
  static final double height = width / keralaMapAspect;

  static final Map<String, Path> paths = {
    for (final MapEntry(key: id, value: rings) in keralaDistrictRings.entries) id: _path(rings),
  };

  static Path _path(List<List<double>> rings) {
    final p = Path()..fillType = PathFillType.evenOdd;
    for (final r in rings) {
      p.moveTo(r[0] * width, r[1] * height);
      for (var i = 2; i < r.length; i += 2) {
        p.lineTo(r[i] * width, r[i + 1] * height);
      }
      p.close();
    }
    return p;
  }

  /// The whole state, for the small locator maps.
  static final Path state = () {
    final p = Path();
    for (final d in paths.values) {
      p.addPath(d, Offset.zero);
    }
    return p;
  }();

  /// Scale that fits the map into [size], and the offset that centres it.
  static (double, Offset) fit(Size size) {
    final s = math.min(size.width / width, size.height / height);
    return (s, Offset((size.width - width * s) / 2, (size.height - height * s) / 2));
  }

  /// Which district is under [local] (in a box of [size]), if any.
  static String? hit(Offset local, Size size) {
    final (s, o) = fit(size);
    final p = (local - o) / s;
    for (final MapEntry(key: id, value: path) in paths.entries) {
      if (path.contains(p)) return id;
    }
    // Small districts are hard to hit: take the nearest centre within reach.
    String? best;
    var bestD = 70.0;
    for (final MapEntry(key: id, value: (cx, cy)) in keralaDistrictCentres.entries) {
      final d = (Offset(cx * width, cy * height) - p).distance;
      if (d < bestD) {
        bestD = d;
        best = id;
      }
    }
    return best;
  }
}

/// "Explore by district": a map of Kerala to tap, with the chosen
/// district's secretary, office phone and page beside it.
class KeralaDistrictMap extends StatefulWidget {
  const KeralaDistrictMap({super.key});

  @override
  State<KeralaDistrictMap> createState() => _KeralaDistrictMapState();
}

class _KeralaDistrictMapState extends State<KeralaDistrictMap> with TickerProviderStateMixin {
  String? _selected;
  String? _previous;
  late final AnimationController _change =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 380));
  late final AnimationController _pulse =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))..repeat();
  late final AnimationController _intro =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..forward();
  final _chips = ScrollController();

  @override
  void dispose() {
    _change.dispose();
    _pulse.dispose();
    _intro.dispose();
    _chips.dispose();
    super.dispose();
  }

  void _select(String? id) {
    if (id == _selected) return;
    setState(() {
      _previous = _selected;
      _selected = id;
    });
    _change.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final districts = repo.unitsAt(OrgLevel.district).toList()..sort((a, b) => a.place.compareTo(b.place));
    final unit = _selected != null && repo.hasUnit(_selected!) ? repo.unit(_selected!) : null;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(26),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF5A0A0A), Color(0xFF2A0505), Color(0xFF170202)],
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF5A0A0A).withValues(alpha: 0.35),
              blurRadius: 24,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        child: Stack(
          children: [
            // Warm glow behind the map.
            Positioned(
              left: -60,
              top: 40,
              child: Container(
                width: 260,
                height: 260,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [const Color(0xFFE8231F).withValues(alpha: 0.28), Colors.transparent],
                  ),
                ),
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(18, 18, 18, 0),
                  child: Row(
                    children: [
                      Icon(Icons.travel_explore_rounded, color: _gold, size: 18),
                      SizedBox(width: 8),
                      Text(
                        'EXPLORE BY DISTRICT',
                        style: TextStyle(
                          color: _gold,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.2,
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(
                  height: 318,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // The map.
                      SizedBox(
                        width: 168,
                        child: LayoutBuilder(
                          builder: (context, box) {
                            final size = Size(box.maxWidth, box.maxHeight);
                            return GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTapUp: (d) => _select(
                                KeralaShapes.hit(d.localPosition - const Offset(8, 8), Size(size.width - 16, size.height - 16)),
                              ),
                              child: AnimatedBuilder(
                                animation: Listenable.merge([_change, _pulse, _intro]),
                                builder: (context, _) => CustomPaint(
                                  size: size,
                                  painter: _MapPainter(
                                    selected: _selected,
                                    previous: _previous,
                                    change: Curves.easeOutCubic.transform(_change.value),
                                    pulse: _pulse.value,
                                    intro: _intro.value,
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      // What was picked.
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(4, 14, 16, 14),
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 300),
                            transitionBuilder: (child, a) => FadeTransition(
                              opacity: a,
                              child: SlideTransition(
                                position: Tween(begin: const Offset(0.08, 0), end: Offset.zero).animate(a),
                                child: child,
                              ),
                            ),
                            child: unit == null
                                ? _Intro(key: const ValueKey('intro'), count: districts.length)
                                : _DistrictPanel(key: ValueKey(unit.id), unit: unit),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                // Districts by name, for the small ones on the map.
                SizedBox(
                  height: 36,
                  child: ListView.separated(
                    controller: _chips,
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: districts.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 6),
                    itemBuilder: (context, i) {
                      final d = districts[i];
                      final on = d.id == _selected;
                      return GestureDetector(
                        onTap: () => _select(d.id),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: on ? _gold : Colors.white.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: on ? _gold : Colors.white.withValues(alpha: 0.14)),
                          ),
                          child: Text(
                            d.place,
                            style: TextStyle(
                              color: on ? const Color(0xFF2A0505) : Colors.white.withValues(alpha: 0.85),
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 10, 18, 14),
                  child: Text(
                    'Map: DataMeet (CC BY 2.5)',
                    style: TextStyle(color: Colors.white.withValues(alpha: 0.32), fontSize: 9.5),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MapPainter extends CustomPainter {
  _MapPainter({
    required this.selected,
    required this.previous,
    required this.change,
    required this.pulse,
    required this.intro,
  });

  final String? selected;
  final String? previous;
  final double change;
  final double pulse;
  final double intro;

  @override
  void paint(Canvas canvas, Size size) {
    final (s, o) = KeralaShapes.fit(Size(size.width - 16, size.height - 16));
    canvas.save();
    canvas.translate(o.dx + 8, o.dy + 8);
    canvas.scale(s);

    final ids = KeralaShapes.paths.keys.toList();
    for (var i = 0; i < ids.length; i++) {
      final id = ids[i];
      final path = KeralaShapes.paths[id]!;
      // Districts fade in from north to south on first show.
      final t = ((intro * 1.6) - i / ids.length * 0.6).clamp(0.0, 1.0);
      final on = id == selected ? change : (id == previous ? 1 - change : 0.0);
      final base = Color.lerp(Colors.white.withValues(alpha: 0.0), Colors.white.withValues(alpha: 0.10), t)!;
      final fill = Paint()
        ..style = PaintingStyle.fill
        ..color = Color.lerp(base, const Color(0xFFE8231F), on)!;
      if (on > 0) {
        canvas.drawPath(
          path,
          Paint()
            ..color = const Color(0xFFE8231F).withValues(alpha: 0.6 * on)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, 6 / s),
        );
      }
      canvas.drawPath(path, fill);
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = (on > 0 ? 2.2 : 1.1) / s
          ..color = Color.lerp(Colors.white.withValues(alpha: 0.32 * t), _gold, on)!,
      );
    }

    // Pulsing marker on the chosen district.
    final c = selected == null ? null : keralaDistrictCentres[selected];
    if (c != null) {
      final p = Offset(c.$1 * KeralaShapes.width, c.$2 * KeralaShapes.height);
      final r = 7 / s;
      canvas.drawCircle(
        p,
        r + pulse * 16 / s,
        Paint()..color = _gold.withValues(alpha: (1 - pulse) * 0.5 * change),
      );
      canvas.drawCircle(p, r, Paint()..color = Colors.white.withValues(alpha: change));
      canvas.drawCircle(p, r * 0.55, Paint()..color = _gold.withValues(alpha: change));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_MapPainter old) =>
      old.selected != selected ||
      old.previous != previous ||
      old.change != change ||
      old.pulse != pulse ||
      old.intro != intro;
}

class _Intro extends StatelessWidget {
  const _Intro({super.key, required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          '$count',
          style: const TextStyle(color: Colors.white, fontSize: 52, fontWeight: FontWeight.w800, height: 1),
        ),
        const Text(
          'district committees',
          style: TextStyle(color: _gold, fontSize: 14, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 12),
        Text(
          'Tap a district on the map to meet its secretary and reach the office.',
          style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 13, height: 1.45),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Icon(Icons.touch_app_rounded, color: Colors.white.withValues(alpha: 0.6), size: 18),
            const SizedBox(width: 6),
            Text(
              'Tap the map',
              style: TextStyle(color: Colors.white.withValues(alpha: 0.6), fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ],
    );
  }
}

class _DistrictPanel extends StatelessWidget {
  const _DistrictPanel({super.key, required this.unit});

  final OrgUnit unit;

  @override
  Widget build(BuildContext context) {
    final sec = PublicContent.instance.secretaryOf(unit.id);
    final areas = OrgRepository.instance.childrenOf(unit.id).length;
    final phone = unit.office.phone;
    final id = districtIdentity(unit.id);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            unit.place,
            maxLines: 1,
            style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800, height: 1.1),
          ),
        ),
        if (id.tagline.isNotEmpty)
          Text(
            id.tagline.toUpperCase(),
            style: const TextStyle(color: _gold, fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 1),
          ),
        const SizedBox(height: 14),
        if (sec != null) ...[
          LeaderAvatar(leader: sec, size: 58, onDark: true),
          const SizedBox(height: 8),
          Text(
            sec.displayName,
            style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w700),
          ),
          Text(
            sec.displayRole,
            style: TextStyle(color: Colors.white.withValues(alpha: 0.65), fontSize: 12),
          ),
        ],
        const SizedBox(height: 6),
        Text(
          areas == 1 ? '1 area committee' : '$areas area committees',
          style: TextStyle(color: Colors.white.withValues(alpha: 0.65), fontSize: 12),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            if (phone.isNotEmpty) ...[
              _RoundAction(
                icon: Icons.call_rounded,
                tooltip: 'Call the district office',
                filled: true,
                onTap: () => openLink(context, 'tel:${phone.replaceAll(' ', '')}'),
              ),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: OutlinedButton(
                onPressed: () => openCommittee(context, unit),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: BorderSide(color: Colors.white.withValues(alpha: 0.4)),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                ),
                child: const Text('Open'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _RoundAction extends StatelessWidget {
  const _RoundAction({required this.icon, required this.tooltip, required this.onTap, this.filled = false});

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tr(tooltip),
      child: Material(
        color: filled ? _gold : Colors.transparent,
        shape: CircleBorder(side: filled ? BorderSide.none : const BorderSide(color: OrgColors.line)),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Icon(icon, size: 19, color: filled ? const Color(0xFF2A0505) : OrgColors.brandRed),
          ),
        ),
      ),
    );
  }
}

/// A small map of Kerala with one district marked: where it is in the state.
class KeralaLocator extends StatelessWidget {
  const KeralaLocator({super.key, required this.unitId, this.height = 58});

  final String unitId;
  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: height * keralaMapAspect,
      height: height,
      child: CustomPaint(painter: _LocatorPainter(unitId)),
    );
  }
}

class _LocatorPainter extends CustomPainter {
  _LocatorPainter(this.unitId);

  final String unitId;

  @override
  void paint(Canvas canvas, Size size) {
    final (s, o) = KeralaShapes.fit(size);
    canvas.save();
    canvas.translate(o.dx, o.dy);
    canvas.scale(s);
    canvas.drawPath(KeralaShapes.state, Paint()..color = const Color(0xFFEAD6D6));
    final d = KeralaShapes.paths[unitId];
    if (d != null) {
      canvas.drawPath(
        d,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset.zero,
            Offset(KeralaShapes.width, KeralaShapes.height),
            const [Color(0xFFE02020), Color(0xFF8E0606)],
          ),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_LocatorPainter old) => old.unitId != unitId;
}
