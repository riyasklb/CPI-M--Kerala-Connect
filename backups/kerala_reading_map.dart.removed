import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../../home/visitor/district_identity.dart';
import '../../home/visitor/kerala_map.dart' show KeralaShapes;
import '../../home/visitor/kerala_map_data.dart';
import '../data/org_models.dart';
import '../data/org_repository.dart';
import '../org_ui.dart';
import '../../l10n/l10n.dart';

/// Circulars delivered to the committees in one district, and how many of
/// those its secretaries have opened.
typedef DistrictReading = ({int seen, int total});

/// Per district: State circulars ([only], or all of them) delivered to the
/// district committee and every committee below it, and how many were
/// opened.
Map<String, DistrictReading> districtReadings({Circular? only}) {
  final repo = OrgRepository.instance;
  final circulars = only != null
      ? [only]
      : [for (final c in repo.allCirculars()) if (c.fromUnitId == repo.root.id) c];
  final result = <String, DistrictReading>{};
  for (final d in repo.unitsAt(OrgLevel.district)) {
    final ids = {for (final u in repo.subtreeOf(d.id)) u.id};
    var seen = 0, total = 0;
    for (final c in circulars) {
      for (final t in c.targetIds) {
        if (!ids.contains(t)) continue;
        total++;
        final r = c.responseOf(t);
        if (r.isSeen) seen++;
      }
    }
    result[d.id] = (seen: seen, total: total);
  }
  return result;
}

const Color _good = Color(0xFF3BB273);
const Color _fair = Color(0xFFF2B233);
const Color _poor = Color(0xFFFF5A4F);
const Color _gold = Color(0xFFFFD27A);

Color readingColor(DistrictReading r) {
  if (r.total == 0) return Colors.white.withValues(alpha: 0.14);
  final rate = r.seen / r.total;
  return rate >= 0.75 ? _good : rate >= 0.4 ? _fair : _poor;
}

/// Kerala, each district coloured by how much of what was sent its
/// committees have opened. Tap a district for its figures.
class KeralaReadingMap extends StatefulWidget {
  const KeralaReadingMap({
    super.key,
    required this.readings,
    required this.title,
    required this.subtitle,
    this.selected,
    this.onSelect,
    this.actionLabel = 'Open district',
    this.onAction,
  });

  final Map<String, DistrictReading> readings;
  final String title;
  final String subtitle;

  /// Controlled selection; leave null to let the map keep its own.
  final String? selected;
  final ValueChanged<String?>? onSelect;
  final String actionLabel;
  final ValueChanged<String>? onAction;

  @override
  State<KeralaReadingMap> createState() => _KeralaReadingMapState();
}

class _KeralaReadingMapState extends State<KeralaReadingMap> with SingleTickerProviderStateMixin {
  late final AnimationController _intro =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..forward();
  String? _own;

  String? get _selected => widget.onSelect != null ? widget.selected : _own;

  @override
  void dispose() {
    _intro.dispose();
    super.dispose();
  }

  void _tap(String? id) {
    HapticFeedback.selectionClick();
    final next = id == _selected ? null : id;
    if (widget.onSelect != null) {
      widget.onSelect!(next);
    } else {
      setState(() => _own = next);
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final sel = _selected;
    final unit = sel != null && repo.hasUnit(sel) ? repo.unit(sel) : null;
    final totals = widget.readings.values.fold<DistrictReading>(
      (seen: 0, total: 0),
      (a, b) => (seen: a.seen + b.seen, total: a.total + b.total),
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF3D0000), Color(0xFF6E0505), Color(0xFF8E0606)],
        ),
        boxShadow: [
          BoxShadow(color: OrgColors.deepRed.withValues(alpha: 0.3), blurRadius: 22, offset: const Offset(0, 10)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.title,
                      style: const TextStyle(color: Colors.white, fontSize: 16.5, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      widget.subtitle,
                      style: TextStyle(color: Colors.white.withValues(alpha: 0.72), fontSize: 12, height: 1.3),
                    ),
                  ],
                ),
              ),
              if (totals.total > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    children: [
                      Text(
                        '${(totals.seen * 100 / totals.total).round()}%',
                        style: const TextStyle(color: _gold, fontSize: 18, fontWeight: FontWeight.w800, height: 1.1),
                      ),
                      Text(
                        'Kerala',
                        style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 10.5),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 300,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  flex: 11,
                  child: LayoutBuilder(
                    builder: (context, box) {
                      final size = Size(box.maxWidth, box.maxHeight);
                      return GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTapUp: (d) => _tap(KeralaShapes.hit(d.localPosition, size)),
                        child: AnimatedBuilder(
                          animation: _intro,
                          builder: (context, _) => CustomPaint(
                            size: size,
                            painter: _ReadingPainter(
                              readings: widget.readings,
                              selected: sel,
                              intro: Curves.easeOutCubic.transform(_intro.value),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 10,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 250),
                    child: unit == null
                        ? _Legend(key: const ValueKey('legend'), readings: widget.readings)
                        : _Panel(
                            key: ValueKey(unit.id),
                            unit: unit,
                            reading: widget.readings[unit.id] ?? (seen: 0, total: 0),
                            actionLabel: widget.actionLabel,
                            onAction: widget.onAction == null ? null : () => widget.onAction!(unit.id),
                            onClose: () => _tap(null),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ReadingPainter extends CustomPainter {
  _ReadingPainter({required this.readings, required this.selected, required this.intro});

  final Map<String, DistrictReading> readings;
  final String? selected;
  final double intro;

  @override
  void paint(Canvas canvas, Size size) {
    final (s, o) = KeralaShapes.fit(size);
    canvas.save();
    canvas.translate(o.dx, o.dy);
    canvas.scale(s);
    final ids = KeralaShapes.paths.keys.toList();
    for (var i = 0; i < ids.length; i++) {
      final id = ids[i];
      final path = KeralaShapes.paths[id]!;
      // North to south, the colours come in one after another.
      final t = ((intro * 1.5) - i / ids.length * 0.5).clamp(0.0, 1.0);
      final r = readings[id] ?? (seen: 0, total: 0);
      final colour = Color.lerp(Colors.white.withValues(alpha: 0.08), readingColor(r), t)!;
      final on = id == selected;
      if (on) {
        canvas.drawPath(
          path,
          Paint()
            ..color = _gold.withValues(alpha: 0.7)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, 7 / s),
        );
      }
      canvas.drawPath(path, Paint()..color = on ? colour : colour.withValues(alpha: colour.a * 0.88));
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = (on ? 2.6 : 1.1) / s
          ..color = on ? _gold : const Color(0xFF3D0000).withValues(alpha: 0.85),
      );
    }
    final c = selected == null ? null : keralaDistrictCentres[selected];
    if (c != null) {
      final p = Offset(c.$1 * KeralaShapes.width, c.$2 * KeralaShapes.height);
      canvas.drawCircle(p, 8 / s, Paint()..color = Colors.white);
      canvas.drawCircle(p, 4.5 / s, Paint()..color = const Color(0xFF8E0606));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ReadingPainter old) =>
      old.selected != selected || old.intro != intro || old.readings != readings;
}

class _Legend extends StatelessWidget {
  const _Legend({super.key, required this.readings});

  final Map<String, DistrictReading> readings;

  @override
  Widget build(BuildContext context) {
    int count(bool Function(DistrictReading) f) => readings.values.where(f).length;
    double rate(DistrictReading r) => r.seen / r.total;
    final rows = [
      (_good, '75% or more', count((r) => r.total > 0 && rate(r) >= 0.75)),
      (_fair, '40 to 74%', count((r) => r.total > 0 && rate(r) >= 0.4 && rate(r) < 0.75)),
      (_poor, 'Under 40%', count((r) => r.total > 0 && rate(r) < 0.4)),
      (Colors.white.withValues(alpha: 0.25), 'Nothing sent', count((r) => r.total == 0)),
    ];
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'OPENED',
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.6),
            fontSize: 10.5,
            fontWeight: FontWeight.w800,
            letterSpacing: 1,
          ),
        ),
        const SizedBox(height: 8),
        for (final (color, label, n) in rows)
          Padding(
            padding: const EdgeInsets.only(bottom: 9),
            child: Row(
              children: [
                Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(4)),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(label, style: const TextStyle(color: Colors.white, fontSize: 12.5)),
                ),
                Text(
                  '$n',
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 12.5, fontWeight: FontWeight.w800),
                ),
              ],
            ),
          ),
        const SizedBox(height: 6),
        Row(
          children: [
            const Icon(Icons.touch_app_rounded, size: 16, color: _gold),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                'Tap a district',
                style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 12, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({
    super.key,
    required this.unit,
    required this.reading,
    required this.actionLabel,
    required this.onAction,
    required this.onClose,
  });

  final OrgUnit unit;
  final DistrictReading reading;
  final String actionLabel;
  final VoidCallback? onAction;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final id = districtIdentity(unit.id);
    final secretary = OrgRepository.instance.secretaryOf(unit.id);
    final r = reading;
    final pct = r.total == 0 ? null : (r.seen * 100 / r.total).round();
    final colour = r.total == 0 ? Colors.white54 : readingColor(r);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (secretary != null)
              InitialsAvatar(member: secretary, size: 42, onDark: true)
            else
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: id.color.withValues(alpha: 0.25),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
                ),
                child: Icon(id.icon, size: 18, color: Colors.white),
              ),
            const Spacer(),
            InkWell(
              onTap: onClose,
              customBorder: const CircleBorder(),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(Icons.close_rounded, size: 18, color: Colors.white.withValues(alpha: 0.7)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          unit.place.isEmpty ? unit.name : unit.place,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800, height: 1.15),
        ),
        if (secretary != null)
          Text(
            '${secretary.name} · ${tr('Secretary')}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 11.5, fontWeight: FontWeight.w600),
          ),
        if (id.tagline.isNotEmpty)
          Text(
            id.tagline,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: _gold, fontSize: 11, height: 1.25),
          ),
        const Spacer(),
        Text(
          pct == null ? '–' : '$pct%',
          style: TextStyle(color: colour, fontSize: 30, fontWeight: FontWeight.w800, height: 1),
        ),
        const SizedBox(height: 2),
        Text(
          r.total == 0 ? 'Nothing sent here yet' : 'Opened ${r.seen} of ${r.total}',
          style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 12, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: r.total == 0 ? 0 : r.seen / r.total,
            minHeight: 6,
            backgroundColor: Colors.white.withValues(alpha: 0.15),
            color: colour,
          ),
        ),
        const SizedBox(height: 10),
        if (onAction != null)
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: onAction,
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: OrgColors.deepRed,
                padding: const EdgeInsets.symmetric(vertical: 10),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(actionLabel, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
              ),
            ),
          ),
      ],
    );
  }
}
