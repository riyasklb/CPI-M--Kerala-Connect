import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../home/party_style.dart';
import 'election_forecast.dart';
import 'election_model.dart';
import 'election_seat_screen.dart';
import 'election_ui.dart';

/// The election picture for the State office and district secretaries: the
/// chance of a majority next time, the seat range, "what if more people vote
/// for us", the map by chance, the districts, where to work, and where we
/// fell most since 2021. A district secretary sees the lists for their
/// district; the state-wide numbers stay the same for everyone.
class ElectionPictureScreen extends StatefulWidget {
  const ElectionPictureScreen({super.key, this.district});

  /// English district name, as in the data ('Kannur'), or null for Kerala.
  final String? district;

  @override
  State<ElectionPictureScreen> createState() => _ElectionPictureScreenState();
}

class _ElectionPictureScreenState extends State<ElectionPictureScreen> {
  final ElectionPicture _p = ElectionPicture.instance;

  /// Past results only, + house visits, + survey.
  int _step = 0;

  /// More in every 100 voting for us, -3 to 10 by halves.
  double _x = 0;
  SeatGroup? _open = SeatGroup.reach;
  bool _all = false;

  Forecast get _f => _p.forecast(_step);

  @override
  void initState() {
    super.initState();
    if (_p.notes == null) _p.loadNotes().then((_) { if (mounted) setState(() {}); }).catchError((Object _) {});
    if (!_p.resultsLoaded) _p.loadResults().then((_) { if (mounted) setState(() {}); }).catchError((Object _) {});
  }

  /// The numbers the AI is asked to put into words.
  Map<String, Object?> _facts(Forecast f) {
    final past = _p.forecast(0), n = _p.notes;
    return {
      'area': widget.district ?? 'Kerala',
      'LDF seats in 2026': _p.count(0)[ldf],
      'LDF vote share in 2026': '${_p.share.toStringAsFixed(1)}%',
      'LDF seats in 2021': 99,
      'LDF vote share in 2021': '${_p.share21.toStringAsFixed(0)}%',
      'what is used': _step == 0 ? 'past results only' : 'past results and our house visits',
      'chance of an LDF majority next time': '${f.majority} in 100',
      'LDF seats next time': 'about ${f.middle[ldf]} (anywhere from ${f.low} to ${f.high}); ${ElectionPicture.majority} needed for a majority',
      if (_step == 1) 'LDF seats next time from past results alone, before the house visits': 'about ${past.middle[ldf]} (from ${past.low} to ${past.high})',
      if (_step == 1 && n != null) 'voters noted on house visits': '${fmt(n.noted)} voters, in ${n.usable} of 140 constituencies with enough notes',
      if (_step == 1) 'correction': '${ElectionForecaster.politeness.toInt()}% taken off what workers noted, for politeness',
      'constituencies within reach (lost by under 5 percent)': _p.inGroup(SeatGroup.reach, district: _district).length,
      'constituencies at risk (won by under 5 percent)': _p.inGroup(SeatGroup.risk, district: _district).length,
      'districts with most seats within reach': _p.districts().take(3).map((d) => d.name).join(', '),
    };
  }
  String? get _district => widget.district;

  void _openSeat(Seat s) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ElectionSeatScreen(seat: s, step: _step)));

  void _set(double v) => setState(() => _x = (v.clamp(-3, 10) * 2).round() / 2);

  @override
  Widget build(BuildContext context) {
    final f = _f;
    final count = _p.count(_x);
    final base = _p.count(0)[ldf];
    final need = _p.needForMajority;
    final districtName = _district == null ? null : _p.seats.firstWhere((s) => s.districtEn == _district).district;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: Pal.page,
        appBar: AppBar(
          backgroundColor: Pal.page,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          foregroundColor: Pal.ink,
          title: Text(L('Election picture', 'തിരഞ്ഞെടുപ്പ് ചിത്രം'), style: Pal.serif(size: 20)),
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(18, 4, 18, 40),
          children: [
            Text(
              districtName == null
                  ? L('Kerala · Assembly · from the 2026 result', 'കേരളം · നിയമസഭ · 2026-ലെ ഫലത്തിൽനിന്ന്')
                  : L('$districtName · Assembly · from the 2026 result', '$districtName · നിയമസഭ · 2026-ലെ ഫലത്തിൽനിന്ന്'),
              style: const TextStyle(color: Pal.muted, fontSize: 13.5),
            ),
            const SizedBox(height: 16),
            _hero(f),
            const SizedBox(height: 16),
            _tiles(need),
            const SizedBox(height: 24),
            AiCard(lines: _aiLines(f), scope: _district == null ? 'state' : 'district', facts: _facts(f)),
            const SizedBox(height: 24),
            _whatIf(count, base, need),
            const SizedBox(height: 28),
            SectionTitle(L('Chance of winning, by constituency', 'ജയസാധ്യത, മണ്ഡലം തിരിച്ച്')),
            const SizedBox(height: 8),
            Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
              Expanded(flex: 55, child: ChanceMap(forecast: f, district: _district, onOpen: _openSeat)),
              const SizedBox(width: 8),
              Expanded(flex: 45, child: ChanceKey(forecast: f, district: _district)),
            ]),
            if (_district == null) ...[
              const SizedBox(height: 28),
              _districts(f),
            ],
            const SizedBox(height: 28),
            _whereToWork(f),
            const SizedBox(height: 28),
            _falls(),
            const SizedBox(height: 28),
            SourcesList(step: _step),
            const SizedBox(height: 20),
            const ElectionNote(),
          ],
        ),
      ),
    );
  }

  Widget _hero(Forecast f) {
    final mid = f.middle[ldf];
    double pc(int n) => n / 140;
    return DarkCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PillTabs(
          dark: true,
          labels: [L('Past results', 'പഴയ ഫലം'), L('+ House visits', '+ വീട് സന്ദർശനം')],
          selected: _step,
          onChanged: (i) => setState(() => _step = i),
        ),
        const SizedBox(height: 18),
        Row(children: [
          ChanceRing(value: f.majority),
          const SizedBox(width: 18),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(L('Chance that LDF gets a majority next time', 'അടുത്ത തവണ എൽഡിഎഫിന് ഭൂരിപക്ഷം കിട്ടാനുള്ള സാധ്യത'),
                  style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600, height: 1.4)),
              const SizedBox(height: 4),
              Text(
                L('LDF could get ${f.low} to ${f.high} constituencies. The middle figure is $mid. A majority needs 71.',
                    'മണ്ഡലങ്ങൾ ${f.low} മുതൽ ${f.high} വരെ കിട്ടാം. നടുവിലെ കണക്ക് $mid. ഭൂരിപക്ഷത്തിന് 71 വേണം.'),
                style: TextStyle(color: Colors.white.withValues(alpha: 0.72), fontSize: 12.5, height: 1.5),
              ),
              const SizedBox(height: 8),
              SourceTag(text: sourceText(_step, _p), warn: _step == 1 && !_p.hasVisits),
            ]),
          ),
        ]),
        const SizedBox(height: 18),
        Row(children: [
          Text(L('Constituencies LDF could get', 'എൽഡിഎഫിന് കിട്ടാവുന്ന മണ്ഡലങ്ങൾ'), style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 12.5)),
          const Spacer(),
          Text('${f.low} – ${f.high}', style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w700)),
        ]),
        const SizedBox(height: 6),
        LayoutBuilder(builder: (context, c) {
          final w = c.maxWidth;
          return SizedBox(
            height: 34,
            child: Stack(children: [
              Positioned(left: 0, right: 0, top: 11, child: Container(height: 12, decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(6)))),
              Positioned(left: w * pc(f.low), width: w * pc(f.high - f.low), top: 11, child: Container(height: 12, decoration: BoxDecoration(color: const Color(0xFFFF6A5C).withValues(alpha: 0.55), borderRadius: BorderRadius.circular(6)))),
              Positioned(left: w * pc(_p.count(0)[ldf]) - 2, top: 8, child: Container(width: 4, height: 18, decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.55), borderRadius: BorderRadius.circular(2)))),
              Positioned(left: w * pc(ElectionPicture.majority) - 1, top: 3, child: Container(width: 2, height: 28, color: Colors.white)),
              Positioned(
                left: w * pc(mid) - 11,
                top: 6,
                child: Container(width: 22, height: 22, decoration: BoxDecoration(color: const Color(0xFFFF6A5C), shape: BoxShape.circle, border: Border.all(color: const Color(0xFF17110F), width: 3))),
              ),
            ]),
          );
        }),
        const SizedBox(height: 4),
        DefaultTextStyle(
          style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 12),
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            _pair(L('Now', 'ഇപ്പോൾ'), '${_p.count(0)[ldf]}'),
            _pair(L('Middle', 'കണക്ക്'), '$mid'),
            _pair(L('Majority', 'ഭൂരിപക്ഷം'), '71'),
          ]),
        ),
      ]),
    );
  }

  Widget _pair(String a, String b) => Row(mainAxisSize: MainAxisSize.min, children: [
        Text(a),
        const SizedBox(width: 4),
        Text(b, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
      ]);

  Widget _tiles(double need) {
    final short = _p.shortBy;
    final tiles = [
      (_p.share.toStringAsFixed(1), L('Our votes, in 100 (2021: ${_p.share21.toStringAsFixed(0)})', 'നമ്മുടെ വോട്ട്, 100-ൽ (2021: ${_p.share21.toStringAsFixed(0)})'), Pal.ink),
      ('+${need % 1 == 0 ? need.toInt() : need}', L('More in 100 needed for a majority', 'ഭൂരിപക്ഷത്തിന് 100-ൽ ഇത്ര കൂടി'), Pal.red),
      (fmt(_p.switchersFor(short)), L('People who must switch to win the $short closest', 'ഏറ്റവും അടുത്ത $short മണ്ഡലം ജയിക്കാൻ ഇത്ര പേർ മാറണം'), Pal.red),
    ];
    return IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final (i, t) in tiles.indexed) ...[
        if (i > 0) const SizedBox(width: 10),
        Expanded(
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
            decoration: BoxDecoration(border: Border.all(color: Pal.line), borderRadius: BorderRadius.circular(18)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(t.$1, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: t.$3, height: 1.1, letterSpacing: -0.5))),
              const SizedBox(height: 2),
              Text(t.$2, style: const TextStyle(fontSize: 11.5, color: Pal.inkSoft, height: 1.35)),
            ]),
          ),
        ),
      ],
    ]));
  }

  List<String> _aiLines(Forecast f) {
    final top = _p.districts().take(3).map((d) => _p.seats.firstWhere((s) => s.districtEn == d.name).district).join(', ');
    final now = _p.count(0)[ldf];
    return switch (_step) {
      0 => [
          L('In 2026 we got $now constituencies and ${_p.share.toStringAsFixed(0)} votes in 100. In 2021 it was 99 and ${_p.share21.toStringAsFixed(0)}.',
              '2026-ൽ നമുക്ക് $now മണ്ഡലം, 100-ൽ ${_p.share.toStringAsFixed(0)} വോട്ട്. 2021-ൽ ഇത് 99 മണ്ഡലവും ${_p.share21.toStringAsFixed(0)} വോട്ടുമായിരുന്നു.'),
          L('From past results alone UDF is ahead again, but the range is very wide: ${f.low} to ${f.high}. Past results cannot show what people think now.',
              'പഴയ ഫലം മാത്രം നോക്കിയാൽ അടുത്ത തവണയും യുഡിഎഫാണ് മുന്നിൽ. പക്ഷേ പരിധി വളരെ വലുതാണ്: ${f.low} മുതൽ ${f.high} വരെ. ജനങ്ങളുടെ ഇപ്പോഴത്തെ മനസ്സ് പഴയ ഫലത്തിൽ കാണില്ല.'),
          L('$top have the most seats lost by under 5%. Start there.', '$top ജില്ലകളിൽ 5 ശതമാനത്തിൽ താഴെ തോറ്റ മണ്ഡലങ്ങൾ ഏറെയാണ്. അവിടെ ആദ്യം.'),
        ],
      _ => _visitLines(f),
    };
  }

  List<String> _visitLines(Forecast f) {
    final n = _p.notes;
    if (n == null) return [L('Loading the house visits…', 'വീട് സന്ദർശനം ലോഡ് ചെയ്യുന്നു…')];
    if (!_p.hasVisits) {
      return [
        L('Too few voters\' side has been noted yet (${fmt(n.noted)}), so this is still the past results alone.', 'ഇതുവരെ വളരെ കുറച്ച് വോട്ടർമാരുടെ പക്ഷമേ രേഖപ്പെടുത്തിയിട്ടുള്ളൂ (${fmt(n.noted)}). അതുകൊണ്ട് ഇത് ഇപ്പോഴും പഴയ ഫലം മാത്രമാണ്.'),
        L('From ${ElectionForecaster.few} voters noted in a constituency the visits start to count there.', 'ഒരു മണ്ഡലത്തിൽ ${ElectionForecaster.few} വോട്ടർമാരുടെ പക്ഷം രേഖപ്പെടുത്തിയാൽ അവിടെ സന്ദർശനം കണക്കിൽ വരും.'),
      ];
    }
    final past = _p.forecast(0);
    final up = f.middle[ldf] - past.middle[ldf];
    final first = up > 0
        ? L('Our workers\' notes show more support than the 2026 result: ${f.middle[ldf]} constituencies instead of ${past.middle[ldf]}.', 'പ്രവർത്തകർ രേഖപ്പെടുത്തിയത് 2026-ലെ ഫലത്തേക്കാൾ കൂടുതൽ പിന്തുണ കാണിക്കുന്നു: ${past.middle[ldf]} അല്ല, ${f.middle[ldf]} മണ്ഡലം.')
        : up < 0
            ? L('Our workers\' notes show less support than the 2026 result: ${f.middle[ldf]} constituencies instead of ${past.middle[ldf]}.', 'പ്രവർത്തകർ രേഖപ്പെടുത്തിയത് 2026-ലെ ഫലത്തേക്കാൾ കുറഞ്ഞ പിന്തുണ കാണിക്കുന്നു: ${past.middle[ldf]} അല്ല, ${f.middle[ldf]} മണ്ഡലം.')
            : L('Our workers\' notes agree with the 2026 result.', 'പ്രവർത്തകർ രേഖപ്പെടുത്തിയത് 2026-ലെ ഫലവുമായി ഒക്കുന്നു.');
    return [
      first,
      L('The range is ${f.low} to ${f.high}; it was ${past.low} to ${past.high} from past results alone. ${fmt(n.noted)} voters are noted in ${n.usable} constituencies.',
          'പരിധി ${f.low} മുതൽ ${f.high} വരെ; പഴയ ഫലം മാത്രം നോക്കിയാൽ ${past.low} മുതൽ ${past.high} വരെയായിരുന്നു. ${n.usable} മണ്ഡലങ്ങളിൽ ${fmt(n.noted)} വോട്ടർമാരുടെ പക്ഷം രേഖപ്പെടുത്തി.'),
      L('${ElectionForecaster.politeness.toInt()} in 100 are taken off what is noted, because people are polite to a party worker at the door. More notes in the "within reach" constituencies make this sharper.',
          'വീട്ടിൽ ചെല്ലുന്ന പ്രവർത്തകനോട് മര്യാദയ്ക്ക് "കൂടെയുണ്ട്" എന്ന് പറയുന്നവരുണ്ട്; അതിന് 100-ൽ ${ElectionForecaster.politeness.toInt()} കുറയ്ക്കുന്നു. "പിടിക്കാവുന്ന" മണ്ഡലങ്ങളിൽ കൂടുതൽ പേരെ രേഖപ്പെടുത്തിയാൽ കണക്ക് കൂടുതൽ കൃത്യമാകും.'),
    ];
  }

  Widget _whatIf(List<int> count, int base, double need) {
    final l = count[ldf], d = l - base;
    final xs = (_x > 0 ? '+' : _x < 0 ? '−' : '') + (_x.abs() % 1 == 0 ? '${_x.abs().toInt()}' : '${_x.abs()}');
    String verdict;
    if (_x == 0) {
      verdict = L('This is the real result of 2026.', 'ഇതാണ് 2026-ലെ യഥാർഥ ഫലം.');
    } else {
      final change = d > 0
          ? L('$d more ${d == 1 ? 'constituency' : 'constituencies'}.', '$d മണ്ഡലം കൂടുതൽ കിട്ടും.')
          : d < 0
              ? L('${-d} fewer.', '${-d} മണ്ഡലം കുറയും.')
              : L('The number does not change.', 'എണ്ണം മാറുന്നില്ല.');
      final maj = l >= ElectionPicture.majority ? L(' That is a majority.', ' ഭൂരിപക്ഷം കിട്ടും.') : L(' ${71 - l} short of a majority.', ' ഭൂരിപക്ഷത്തിന് ${71 - l} കൂടി വേണം.');
      verdict = change + maj;
    }
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(border: Border.all(color: Pal.line), borderRadius: BorderRadius.circular(22)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(L('What if more people vote for us?', 'കൂടുതൽ പേർ നമുക്ക് വോട്ട് ചെയ്താലോ?'), style: Pal.serif(size: 18, height: 1.35)),
        const SizedBox(height: 10),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(L('In every 100', '100 പേരിൽ'), style: const TextStyle(fontSize: 13.5, color: Pal.inkSoft)),
          const SizedBox(width: 8),
          Text(xs, style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, color: Pal.red, height: 1, letterSpacing: -1)),
          const SizedBox(width: 8),
          Text(L('people', 'പേർ'), style: const TextStyle(fontSize: 13.5, color: Pal.inkSoft)),
          const Spacer(),
          Text('$l', style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: Pal.ink, height: 1, letterSpacing: -1)),
          const SizedBox(width: 4),
          Text(L('seats', 'മണ്ഡലം'), style: const TextStyle(fontSize: 12.5, color: Pal.muted)),
        ]),
        const SizedBox(height: 6),
        Row(children: [
          _round('−', () => _set(_x - 0.5)),
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(activeTrackColor: Pal.red, thumbColor: Pal.red, inactiveTrackColor: Pal.line, overlayColor: Pal.red.withValues(alpha: 0.12)),
              child: Slider(min: -3, max: 10, divisions: 26, value: _x, onChanged: _set),
            ),
          ),
          _round('+', () => _set(_x + 0.5)),
        ]),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(7),
          child: SizedBox(
            height: 14,
            child: Row(children: [
              Expanded(flex: math_max(l, 1), child: const ColoredBox(color: ldfColor)),
              const SizedBox(width: 2),
              if (count[nda] > 0) ...[Expanded(flex: count[nda], child: const ColoredBox(color: ndaColor)), const SizedBox(width: 2)],
              Expanded(flex: math_max(count[udf], 1), child: const ColoredBox(color: udfColor)),
            ]),
          ),
        ),
        const SizedBox(height: 10),
        Text(verdict, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Pal.ink, height: 1.45)),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          FilledButton(
            onPressed: () => _set(need),
            style: FilledButton.styleFrom(backgroundColor: Pal.red, foregroundColor: Colors.white, minimumSize: const Size(0, 40), shape: const StadiumBorder(), textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
            child: Text(L('Reach 71', '71 എത്താൻ')),
          ),
          OutlinedButton(
            onPressed: () => _set(0),
            style: OutlinedButton.styleFrom(foregroundColor: Pal.ink, side: const BorderSide(color: Color(0xFFDCCFC8)), minimumSize: const Size(0, 40), shape: const StadiumBorder(), textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
            child: Text(L('2026 result', '2026-ലെ ഫലം')),
          ),
        ]),
      ]),
    );
  }

  Widget _round(String s, VoidCallback onTap) => SizedBox(
        width: 44,
        height: 44,
        child: OutlinedButton(
          onPressed: onTap,
          style: OutlinedButton.styleFrom(foregroundColor: Pal.ink, side: const BorderSide(color: Color(0xFFDCCFC8)), shape: const CircleBorder(), padding: EdgeInsets.zero),
          child: Text(s, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600)),
        ),
      );

  Widget _districts(Forecast f) {
    final rows = _p.districts(f);
    const w0 = 46.0, w1 = 58.0, w2 = 56.0, w3 = 64.0;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionTitle(L('By district', 'ജില്ല തിരിച്ച്')),
      Padding(
        padding: const EdgeInsets.only(top: 6, bottom: 4),
        child: DefaultTextStyle(
          style: const TextStyle(fontSize: 11.5, color: Pal.muted),
          child: Row(children: [
            const Spacer(),
            SizedBox(width: w0, child: Text(L('Now', 'ഇപ്പോൾ'), textAlign: TextAlign.right)),
            SizedBox(width: w1, child: Text(L('Next time', 'അടുത്തത്'), textAlign: TextAlign.right)),
            SizedBox(width: w2, child: Text(L('Reach', 'പിടിക്കാം'), textAlign: TextAlign.right)),
            SizedBox(width: w3, child: Text(L('At risk', 'നഷ്ടമാകാം'), textAlign: TextAlign.right)),
          ]),
        ),
      ),
      for (final d in rows)
        InkWell(
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ElectionPictureScreen(district: d.name))),
          child: Container(
            constraints: const BoxConstraints(minHeight: 46),
            decoration: const BoxDecoration(border: Border(top: BorderSide(color: Pal.edge))),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text(_p.seats.firstWhere((s) => s.districtEn == d.name).district, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Pal.ink)),
                  const SizedBox(height: 4),
                  SizedBox(width: 120, child: FrontsBar(shares: [d.l * 100 / d.all, d.u * 100 / d.all, d.n * 100 / d.all], height: 5)),
                ]),
              ),
              SizedBox(width: w0, child: Text('${d.now}', textAlign: TextAlign.right, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Pal.ink))),
              SizedBox(
                width: w1,
                child: Text('${d.next}',
                    textAlign: TextAlign.right,
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: d.next > d.now ? Pal.red : d.next < d.now ? const Color(0xFF8A4300) : Pal.ink)),
              ),
              SizedBox(width: w2, child: Text('${d.reach}', textAlign: TextAlign.right, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Pal.red))),
              SizedBox(width: w3, child: Text('${d.risk}', textAlign: TextAlign.right, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Color(0xFF8A4300)))),
            ]),
          ),
        ),
    ]);
  }

  Widget _whereToWork(Forecast f) {
    final names = {
      SeatGroup.reach: (L('Within reach', 'പിടിക്കാവുന്നവ'), L('Lost by less than 5%', 'തോറ്റത് 5 ശതമാനത്തിൽ താഴെ')),
      SeatGroup.risk: (L('Could be lost', 'നഷ്ടപ്പെടാവുന്നവ'), L('Won by less than 5%', 'ജയിച്ചത് 5 ശതമാനത്തിൽ താഴെ')),
      SeatGroup.safe: (L('Strong', 'ഉറച്ചവ'), L('Won by 5% or more', 'ജയിച്ചത് 5 ശതമാനമോ കൂടുതലോ')),
      SeatGroup.hard: (L('Hard', 'പ്രയാസമുള്ളവ'), L('Lost by 5% to 15%', 'തോറ്റത് 5 മുതൽ 15 ശതമാനം വരെ')),
      SeatGroup.far: (L('Far behind', 'ഏറെ പിന്നിൽ'), L('Lost by more than 15%', 'തോറ്റത് 15 ശതമാനത്തിൽ കൂടുതൽ')),
    };
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionTitle(L('Where to work', 'എവിടെ പ്രവർത്തിക്കണം'),
          line: L('Grouped by the gap in votes in 2026; the chance follows the tab above', '2026-ലെ വോട്ട് വ്യത്യാസം അനുസരിച്ച്; സാധ്യത മുകളിലെ ടാബ് അനുസരിച്ച്')),
      const SizedBox(height: 8),
      for (final g in SeatGroup.values) ...[
        Builder(builder: (context) {
          final list = _p.inGroup(g, district: _district);
          final open = _open == g;
          final shown = _all ? list : list.take(4).toList();
          final hot = g == SeatGroup.reach || g == SeatGroup.risk;
          return Container(
            decoration: const BoxDecoration(border: Border(top: BorderSide(color: Pal.edge))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              InkWell(
                onTap: () => setState(() {
                  _open = open ? null : g;
                  _all = false;
                }),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(children: [
                    SizedBox(width: 40, child: Text('${list.length}', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: hot ? Pal.red : Pal.ink, letterSpacing: -0.5))),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(names[g]!.$1, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Pal.ink, height: 1.35)),
                        Text(names[g]!.$2, style: const TextStyle(fontSize: 12.5, color: Pal.muted, height: 1.35)),
                      ]),
                    ),
                    Icon(open ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: Pal.muted),
                  ]),
                ),
              ),
              if (open)
                Padding(
                  padding: const EdgeInsets.only(left: 40, bottom: 12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    if (list.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(L('None here.', 'ഇവിടെ ഇല്ല.'), style: const TextStyle(color: Pal.muted, fontSize: 13)),
                      ),
                    for (final s in shown) SeatRow(seat: s, chance: f.chances[s.number - 1][ldf], onTap: () => _openSeat(s)),
                    if (list.length > 4)
                      TextButton(
                        onPressed: () => setState(() => _all = !_all),
                        style: TextButton.styleFrom(foregroundColor: Pal.red, alignment: Alignment.centerLeft, padding: EdgeInsets.zero, minimumSize: const Size(0, 44)),
                        child: Text(_all ? L('Show fewer', 'കുറച്ച് കാണുക') : L('Show all ${list.length}', 'എല്ലാം കാണുക (${list.length})'),
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                      ),
                  ]),
                ),
            ]),
          );
        }),
      ],
    ]);
  }

  Widget _falls() {
    final list = _p.falls(district: _district);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionTitle(L('Biggest falls since 2021', '2021-നെ അപേക്ഷിച്ച് വോട്ട് ഏറ്റവും കുറഞ്ഞത്'), line: L('Our share of votes, in 100', 'നമ്മുടെ വോട്ട് ശതമാനം, 100-ൽ')),
      const SizedBox(height: 6),
      for (final s in list)
        Builder(builder: (context) {
          final a = s.shares21[ldf], b = s.shares[ldf], d = b - a;
          return InkWell(
            onTap: () => _openSeat(s),
            child: Container(
              constraints: const BoxConstraints(minHeight: 50),
              padding: const EdgeInsets.symmetric(vertical: 6),
              decoration: const BoxDecoration(border: Border(top: BorderSide(color: Pal.edge))),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(s.name, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: Pal.ink)),
                    Text('${s.district} · ${L('${a.round()} in 2021 · ${b.round()} in 2026', '2021-ൽ ${a.round()} · 2026-ൽ ${b.round()}')}',
                        style: const TextStyle(fontSize: 12, color: Pal.muted)),
                  ]),
                ),
                const SizedBox(width: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: SizedBox(
                    width: 80,
                    height: 8,
                    child: Stack(children: [
                      const ColoredBox(color: Pal.cream, child: SizedBox.expand()),
                      FractionallySizedBox(alignment: Alignment.centerLeft, widthFactor: (d.abs() * 3.6 / 100).clamp(0, 1), heightFactor: 1, child: const ColoredBox(color: Pal.red)),
                    ]),
                  ),
                ),
                SizedBox(width: 52, child: Text('−${d.abs().toStringAsFixed(0)}', textAlign: TextAlign.right, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Pal.red))),
              ]),
            ),
          );
        }),
    ]);
  }
}

int math_max(int a, int b) => a > b ? a : b;
