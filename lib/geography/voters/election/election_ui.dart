import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../backend/backend.dart';
import '../../../home/party_style.dart';
import '../../../l10n/l10n.dart' show AppLanguage;
import '../../../organisation/utils/org_format.dart' show formatIndian;
import '../voter_atlas.dart' show AcShapes;
import '../ac_map_data.dart';
import 'election_forecast.dart';
import 'election_model.dart';

// Pieces shared by the election picture pages. Every sentence is written
// whole in both languages here, because the words come in another order in
// Malayalam; [L] picks one.

String L(String en, String ml) => AppLanguage.instance.isMalayalam ? ml : en;

String fmt(int n) => formatIndian(n);

const Color ldfColor = Color(0xFFB3121B), udfColor = Color(0xFF1F5FAE), ndaColor = Color(0xFFE8780C);
const List<Color> frontColors = [ldfColor, udfColor, ndaColor];

/// Chance of winning, five shades from dark red (above 80) to grey (below 20).
const List<Color> chanceColors = [Color(0xFF8F0D15), Color(0xFFCC4A49), Color(0xFFE88C82), Color(0xFFF3C9C1), Color(0xFFEDE7E3)];

int chanceBin(int p) => p >= 80 ? 0 : p >= 60 ? 1 : p >= 40 ? 2 : p >= 20 ? 3 : 4;

/// A readable text colour for a chance: red when likely, amber when open, grey when unlikely.
Color chanceColour(int p) => p >= 60 ? Pal.red : p >= 40 ? const Color(0xFF8A4300) : Pal.muted;

List<String> frontNames() => [L('LDF', 'എൽഡിഎഫ്'), L('UDF', 'യുഡിഎഫ്'), L('NDA', 'എൻഡിഎ')];

/// The deep card every page starts with.
class DarkCard extends StatelessWidget {
  const DarkCard({super.key, required this.child, this.padding = const EdgeInsets.all(20)});

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Container(
        padding: padding,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(26),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF2A1113), Color(0xFF17110F)],
          ),
          boxShadow: [BoxShadow(color: const Color(0xFF17110F).withValues(alpha: 0.22), blurRadius: 34, offset: const Offset(0, 14))],
        ),
        child: child,
      );
}

/// A number in 100 on a ring.
class ChanceRing extends StatelessWidget {
  const ChanceRing({super.key, required this.value, this.size = 118});

  final int value;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _RingPainter(value / 100),
          child: Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('$value', style: const TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.w700, height: 1)),
              Text(L('in 100', '100-ൽ'), style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 12)),
            ]),
          ),
        ),
      );
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.share);

  final double share;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero), r = size.width / 2 - 7;
    final rect = Rect.fromCircle(center: c, radius: r);
    canvas.drawCircle(c, r, Paint()..color = Colors.white.withValues(alpha: 0.14)..style = PaintingStyle.stroke..strokeWidth = 12);
    canvas.drawArc(
        rect,
        -math.pi / 2,
        2 * math.pi * share,
        false,
        Paint()
          ..color = const Color(0xFFFF6A5C)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 12
          ..strokeCap = StrokeCap.round);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.share != share;
}

/// Three buttons in a row, one pressed.
class PillTabs extends StatelessWidget {
  const PillTabs({super.key, required this.labels, required this.selected, required this.onChanged, this.dark = false});

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onChanged;
  final bool dark;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: dark ? Colors.white.withValues(alpha: 0.08) : Pal.cream,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(children: [
          for (final (i, l) in labels.indexed)
            Expanded(
              child: Material(
                color: i == selected ? Colors.white : Colors.transparent,
                borderRadius: BorderRadius.circular(11),
                child: InkWell(
                  borderRadius: BorderRadius.circular(11),
                  onTap: () => onChanged(i),
                  child: Container(
                    height: 40,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Text(l,
                        maxLines: 2,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.2,
                          fontWeight: FontWeight.w600,
                          color: i == selected ? Pal.red : (dark ? Colors.white.withValues(alpha: 0.85) : Pal.inkSoft),
                        )),
                  ),
                ),
              ),
            ),
        ]),
      );
}

/// What the figure rests on: past results alone, or the house visits too.
class SourceTag extends StatelessWidget {
  const SourceTag({super.key, required this.text, this.warn = false});

  final String text;
  final bool warn;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: warn ? const Color(0x38FFAA50) : const Color(0x3878DC96), borderRadius: BorderRadius.circular(10)),
        child: Text(text, style: TextStyle(color: warn ? const Color(0xFFFFD39B) : const Color(0xFFA9F0C0), fontSize: 11.5, fontWeight: FontWeight.w700)),
      );
}

/// The line under the chance: where it comes from.
String sourceText(int step, ElectionPicture p) {
  if (step == 0) return L('From past results', 'പഴയ ഫലങ്ങളിൽനിന്ന്');
  final n = p.notes;
  if (n == null) return L('Loading the house visits…', 'വീട് സന്ദർശനം ലോഡ് ചെയ്യുന്നു…');
  if (!p.hasVisits) return L('Too few visits noted yet; past results only', 'സന്ദർശനം ഇതുവരെ വളരെ കുറവ്; പഴയ ഫലം മാത്രം');
  return L('Past results and ${fmt(n.noted)} voters noted', 'പഴയ ഫലവും ${fmt(n.noted)} വോട്ടർമാരുടെ പക്ഷവും');
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.line});

  final String title;
  final String? line;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: Pal.serif(size: 20, height: 1.3)),
        if (line != null) ...[
          const SizedBox(height: 2),
          Text(line!, style: const TextStyle(color: Pal.muted, fontSize: 13)),
        ],
      ]);
}

/// Asks the `election-explain` function to put the numbers into words.
/// Answers are kept for the session; a failure leaves the app's own lines.
class ElectionAi {
  ElectionAi._();

  static final Map<String, Future<String?>> _asked = {};

  static Future<String?> explain(String scope, Map<String, Object?> facts) {
    final lang = AppLanguage.instance.isMalayalam ? 'ml' : 'en';
    final key = '$lang|$scope|${facts.entries.map((e) => '${e.key}=${e.value}').join(';')}';
    return _asked[key] ??= Backend.db.functions
        .invoke('election-explain', body: {'language': lang, 'scope': scope, 'facts': facts})
        .then<String?>((r) => (r.data is Map ? (r.data as Map)['text'] : null) as String?)
        .catchError((Object _) => null);
  }
}

/// What the AI says, in a cream card: the app's own lines at once, the AI's
/// words from the server when they arrive.
class AiCard extends StatelessWidget {
  const AiCard({super.key, required this.lines, this.scope, this.facts});

  final List<String> lines;

  /// When given, the server is asked and its text replaces [lines].
  final String? scope;
  final Map<String, Object?>? facts;

  @override
  Widget build(BuildContext context) {
    if (scope == null || facts == null) return _card(lines, false);
    return FutureBuilder<String?>(
      future: ElectionAi.explain(scope!, facts!),
      builder: (context, snap) {
        final text = snap.data;
        if (text == null || text.isEmpty) return _card(lines, snap.connectionState != ConnectionState.done);
        return _card([text], false);
      },
    );
  }

  Widget _card(List<String> lines, bool waiting) => Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: Pal.cream, borderRadius: BorderRadius.circular(22)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              width: 26,
              height: 26,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: Pal.red, borderRadius: BorderRadius.circular(8)),
              child: const Text('AI', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
            ),
            const SizedBox(width: 8),
            Text(L('What the AI says', 'AI പറയുന്നത്'), style: Pal.serif(size: 18)),
            if (waiting) ...[
              const Spacer(),
              const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Pal.red)),
            ],
          ]),
          for (final l in lines) ...[
            const SizedBox(height: 8),
            Text(l, style: const TextStyle(fontSize: 14.5, height: 1.55, color: Pal.ink)),
          ],
        ]),
      );
}

/// What the AI has been given.
class SourcesList extends StatelessWidget {
  const SourcesList({super.key, required this.step});

  final int step;

  @override
  Widget build(BuildContext context) {
    final p = ElectionPicture.instance, n = p.notes;
    final visits = n == null
        ? (L('Loading…', 'ലോഡ് ചെയ്യുന്നു…'), 2)
        : n.usable == 0
            ? (L('${fmt(n.noted)} voters noted so far. A constituency counts from ${ElectionForecaster.few} and in full from ${fmt(ElectionForecaster.enough)}.',
                    'ഇതുവരെ ${fmt(n.noted)} വോട്ടർമാരുടെ പക്ഷം. ${ElectionForecaster.few} പേരിൽനിന്ന് ഒരു മണ്ഡലം കണക്കിൽ വരും, ${fmt(ElectionForecaster.enough)} പേരിൽ മുഴുവനായും.'), 1)
            : (L('${fmt(n.noted)} voters noted in ${n.usable} constituencies. ${ElectionForecaster.politeness.toInt()} in 100 are taken off for politeness.',
                    '${n.usable} മണ്ഡലങ്ങളിൽ ${fmt(n.noted)} വോട്ടർമാരുടെ പക്ഷം. മര്യാദയ്ക്ക് പറയുന്നത് കണക്കാക്കി 100-ൽ ${ElectionForecaster.politeness.toInt()} കുറയ്ക്കുന്നു.'), step == 1 ? 0 : 2);
    final rows = [
      (L('Past results', 'പഴയ ഫലങ്ങൾ'), L('2016 to 2026, 140 constituencies, votes of all three fronts', '2016 മുതൽ 2026 വരെ, 140 മണ്ഡലം, മൂന്ന് മുന്നണികളുടെയും വോട്ട്'), 0),
      (L('Our house visits', 'നമ്മുടെ വീട് സന്ദർശനം'), visits.$1, visits.$2),
    ];
    const states = [('In use', 'ഉപയോഗിക്കുന്നു'), ('Too few', 'പോരാ'), ('Not in use', 'ഉപയോഗിക്കുന്നില്ല')];
    const bg = [Color(0xFFE6F0E8), Color(0xFFFBEBD9), Color(0xFFF1EBE7)];
    const ink = [Color(0xFF24613A), Color(0xFF8A4300), Color(0xFF5B4F49)];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionTitle(L('What the AI has been given', 'AI-ക്ക് കിട്ടിയ വിവരം')),
      const SizedBox(height: 8),
      for (final (name, line, k) in rows)
        Container(
          padding: const EdgeInsets.symmetric(vertical: 11),
          decoration: const BoxDecoration(border: Border(top: BorderSide(color: Pal.edge))),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Pal.ink)),
                Text(line, style: const TextStyle(fontSize: 13, color: Pal.muted, height: 1.45)),
              ]),
            ),
            const SizedBox(width: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(color: bg[k], borderRadius: BorderRadius.circular(11)),
              child: Text(L(states[k].$1, states[k].$2), style: TextStyle(color: ink[k], fontSize: 12.5, fontWeight: FontWeight.w600)),
            ),
          ]),
        ),
    ]);
  }
}

/// A bar of the three fronts' shares.
class FrontsBar extends StatelessWidget {
  const FrontsBar({super.key, required this.shares, this.height = 7});

  final List<double> shares;
  final double height;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(height / 2),
        child: SizedBox(
          height: height,
          child: Row(children: [
            for (var i = 0; i < 3; i++) ...[
              Expanded(flex: math.max(1, (shares[i] * 10).round()), child: ColoredBox(color: frontColors[i])),
              if (i < 2) const SizedBox(width: 1.5),
            ],
            Expanded(flex: math.max(1, ((100 - shares[0] - shares[1] - shares[2]) * 10).round()), child: const ColoredBox(color: Color(0xFFE9E3DF))),
          ]),
        ),
      );
}

/// One constituency in a list: name, the gap, the bar, what it would take.
class SeatRow extends StatelessWidget {
  const SeatRow({super.key, required this.seat, required this.onTap, this.chance});

  final Seat seat;
  final VoidCallback onTap;

  /// LDF's chance of winning here, in 100, from the chosen forecast.
  final int? chance;

  @override
  Widget build(BuildContext context) {
    final g = seat.gap;
    final gapText = g < 0 ? L('Lost by ${fmt(-g)}', '${fmt(-g)} വോട്ടിന് തോറ്റു') : L('Won by ${fmt(g)}', '${fmt(g)} വോട്ടിന് ജയിച്ചു');
    final need = g < 0
        ? L('We win if ${fmt(seat.switchers)} people switch', '${fmt(seat.switchers)} പേർ മാറിയാൽ ജയിക്കാം')
        : L('We lose if ${fmt(seat.switchers)} people switch', '${fmt(seat.switchers)} പേർ മാറിയാൽ നഷ്ടമാകും');
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0xFFF4EFEC)))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Text(seat.name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Pal.ink, height: 1.35))),
            const SizedBox(width: 10),
            Text(gapText, style: const TextStyle(fontSize: 13, color: Pal.inkSoft)),
            if (chance != null) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(color: chanceColour(chance!).withValues(alpha: 0.14), borderRadius: BorderRadius.circular(8)),
                child: Text(L('$chance in 100', '100-ൽ $chance'), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: chanceColour(chance!))),
              ),
            ],
          ]),
          const SizedBox(height: 6),
          FrontsBar(shares: seat.shares),
          const SizedBox(height: 6),
          Text('${seat.district} · $need', style: const TextStyle(fontSize: 12.5, color: Pal.muted, height: 1.35)),
        ]),
      ),
    );
  }
}

/// Kerala, each constituency shaded by its chance of winning. Tap opens it.
class ChanceMap extends StatelessWidget {
  const ChanceMap({super.key, required this.forecast, required this.onOpen, this.district, this.height = 350});

  final Forecast forecast;
  final ValueChanged<Seat> onOpen;

  /// Only this district's constituencies are coloured.
  final String? district;
  final double height;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final w = c.maxWidth, h = height;
        final scale = math.min(w / acMapWidth, h / acMapHeight);
        final dx = (w - acMapWidth * scale) / 2, dy = (h - acMapHeight * scale) / 2;
        return GestureDetector(
          onTapUp: (d) {
            final p = Offset((d.localPosition.dx - dx) / scale, (d.localPosition.dy - dy) / scale);
            for (final s in ElectionPicture.instance.seats) {
              if (district != null && s.districtEn != district) continue;
              if (AcShapes.paths[s.number]?.contains(p) ?? false) {
                onOpen(s);
                return;
              }
            }
          },
          child: CustomPaint(
            size: Size(w, h),
            painter: _ChanceMapPainter(forecast, district, scale, Offset(dx, dy)),
          ),
        );
      });
}

class _ChanceMapPainter extends CustomPainter {
  _ChanceMapPainter(this.forecast, this.district, this.scale, this.shift);

  final Forecast forecast;
  final String? district;
  final double scale;
  final Offset shift;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(shift.dx, shift.dy);
    canvas.scale(scale);
    final line = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6 / scale
      ..strokeJoin = StrokeJoin.round;
    for (final s in ElectionPicture.instance.seats) {
      final path = AcShapes.paths[s.number];
      if (path == null) continue;
      final mine = district == null || s.districtEn == district;
      final c = mine ? chanceColors[chanceBin(forecast.of(s)[ldf])] : const Color(0xFFF4F0EE);
      canvas.drawPath(path, Paint()..color = c);
      canvas.drawPath(path, line);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ChanceMapPainter old) => old.forecast != forecast || old.district != district || old.scale != scale;
}

/// The key to the map's shades, with how many constituencies each has.
class ChanceKey extends StatelessWidget {
  const ChanceKey({super.key, required this.forecast, this.district});

  final Forecast forecast;
  final String? district;

  @override
  Widget build(BuildContext context) {
    final names = [L('Above 80', '80-ന് മുകളിൽ'), '60 – 80', '40 – 60', '20 – 40', L('Below 20', '20-ൽ താഴെ')];
    final counts = List.filled(5, 0);
    for (final s in ElectionPicture.instance.seats) {
      if (district == null || s.districtEn == district) counts[chanceBin(forecast.of(s)[ldf])]++;
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (var i = 0; i < 5; i++)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(children: [
            Container(width: 14, height: 14, decoration: BoxDecoration(color: chanceColors[i], borderRadius: BorderRadius.circular(4))),
            const SizedBox(width: 8),
            Expanded(child: Text(names[i], style: const TextStyle(fontSize: 12.5, color: Pal.inkSoft))),
            Text('${counts[i]}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Pal.ink)),
          ]),
        ),
      const SizedBox(height: 6),
      Text(L('Tap a constituency to open its page.', 'ഒരു മണ്ഡലത്തിൽ തൊട്ടാൽ അതിന്റെ പേജ് തുറക്കും.'),
          style: const TextStyle(fontSize: 11.5, color: Pal.muted, height: 1.45)),
    ]);
  }
}

/// The note under every page.
class ElectionNote extends StatelessWidget {
  const ElectionNote({super.key});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.only(top: 14),
        decoration: const BoxDecoration(border: Border(top: BorderSide(color: Pal.edge))),
        child: Text(
          L('A chance, not a certainty. The AI does not predict any one person\'s vote. Community is not used. Votes from Wikipedia; the official Form 20 will be added.',
              'ഇത് സാധ്യത മാത്രമാണ്, ഉറപ്പല്ല. ഒരാളുടെ വോട്ട് AI പ്രവചിക്കുന്നില്ല. സമുദായം കണക്കിൽ ഉപയോഗിക്കുന്നില്ല. വോട്ട് കണക്ക് വിക്കിപീഡിയയിൽനിന്ന്; ഔദ്യോഗിക ഫോം 20 ചേർക്കും.'),
          style: const TextStyle(fontSize: 12.5, color: Pal.muted, height: 1.55),
        ),
      );
}
