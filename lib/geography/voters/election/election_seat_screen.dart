import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../home/party_style.dart';
import 'election_charts.dart';
import 'election_forecast.dart';
import 'election_model.dart';
import 'election_ui.dart';

/// One constituency: the chance of winning, what it would take, the 2026
/// result of all three fronts with the change since 2021, the share lines
/// since 2016, and a place for the booth results once Form 20 is loaded.
class ElectionSeatScreen extends StatelessWidget {
  const ElectionSeatScreen({super.key, required this.seat, this.step = 0});

  final Seat seat;
  final int step;

  @override
  Widget build(BuildContext context) {
    final p = ElectionPicture.instance;
    final f = p.forecast(step);
    final notes = step == 1 && p.hasVisits ? p.notes?.of(seat) : null;
    final ch = f.of(seat);
    final names = frontNames();
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: Pal.page,
        appBar: AppBar(
          backgroundColor: Pal.page,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          foregroundColor: Pal.ink,
          title: Text(seat.name, style: Pal.serif(size: 20)),
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(18, 4, 18, 40),
          children: [
            Text('${seat.number} · ${seat.district}', style: const TextStyle(color: Pal.muted, fontSize: 13.5)),
            const SizedBox(height: 16),
            DarkCard(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
              child: Row(children: [
                ChanceRing(value: ch[ldf], size: 110),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(L('Chance that LDF wins here', 'ഇവിടെ എൽഡിഎഫ് ജയിക്കാനുള്ള സാധ്യത'),
                        style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600, height: 1.4)),
                    const SizedBox(height: 8),
                    for (final i in [udf, nda]) ...[
                      Row(children: [
                        SizedBox(width: 60, child: Text(names[i], style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 12.5))),
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(3),
                            child: SizedBox(
                              height: 6,
                              child: Stack(children: [
                                ColoredBox(color: Colors.white.withValues(alpha: 0.14), child: const SizedBox.expand()),
                                FractionallySizedBox(alignment: Alignment.centerLeft, widthFactor: ch[i] / 100, heightFactor: 1, child: ColoredBox(color: frontColors[i])),
                              ]),
                            ),
                          ),
                        ),
                        SizedBox(width: 28, child: Text('${ch[i]}', textAlign: TextAlign.right, style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w700))),
                      ]),
                      const SizedBox(height: 6),
                    ],
                    Text(sourceText(step, p),
                        style: TextStyle(color: Colors.white.withValues(alpha: 0.65), fontSize: 11.5)),
                  ]),
                ),
              ]),
            ),
            const SizedBox(height: 16),
            _plan(names),
            if (notes != null && notes.usable) ...[const SizedBox(height: 16), _visits(notes)],
            const SizedBox(height: 24),
            _result(names),
            const SizedBox(height: 24),
            SectionTitle(L('Share of votes since 2016', 'വോട്ട് ശതമാനം, 2016 മുതൽ')),
            const SizedBox(height: 10),
            ShareTrendChart(seat: seat),
            const SizedBox(height: 24),
            AiCard(lines: _aiLines(names), scope: 'seat', facts: _facts(ch, notes)),
            const SizedBox(height: 24),
            Container(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
              decoration: BoxDecoration(border: Border.all(color: const Color(0xFFD5C6BD)), borderRadius: BorderRadius.circular(18)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(L('Booth by booth', 'ബൂത്ത് തിരിച്ചുള്ള ഫലം'), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Pal.ink)),
                const SizedBox(height: 3),
                Text(
                  L('Once the official booth results (Form 20) are added, you will see here which booths lost votes.',
                      'ഔദ്യോഗിക ബൂത്ത് ഫലം (ഫോം 20) ചേർത്തശേഷം, ഏത് ബൂത്തിലാണ് വോട്ട് കുറഞ്ഞതെന്ന് ഇവിടെ കാണാം.'),
                  style: const TextStyle(fontSize: 13, color: Pal.muted, height: 1.5),
                ),
              ]),
            ),
            const SizedBox(height: 20),
            const ElectionNote(),
          ],
        ),
      ),
    );
  }

  Widget _plan(List<String> names) {
    final g = seat.gap, third = seat.third, rival = names[seat.rival];
    final sw = seat.switchers, booths = seat.booths;
    final title = third ? L('Third place here', 'ഇവിടെ മൂന്നാം സ്ഥാനം') : g < 0 ? L('What it takes to win', 'ജയിക്കാൻ വേണ്ടത്') : L('What it takes to hold', 'നിലനിർത്താൻ ശ്രദ്ധിക്കേണ്ടത്');
    final big = third ? fmt(-g) : fmt(sw);
    final line = third
        ? L('votes behind the winner', 'വോട്ടിന് പിന്നിലാണ് ഒന്നാം സ്ഥാനത്തുനിന്ന്')
        : g < 0
            ? L('people switching from $rival to us wins it', 'പേർ $rival വിട്ട് നമുക്ക് വോട്ട് ചെയ്താൽ ജയിക്കാം')
            : L('people switching from us to $rival loses it', 'പേർ നമ്മെ വിട്ട് $rival പക്ഷത്തേക്ക് പോയാൽ തോൽക്കും');
    final per100 = sw * 100 / seat.total;
    final tiles = [
      ('$booths', L('Booths (about)', 'ബൂത്തുകൾ (ഏകദേശം)')),
      ('${(sw / booths).ceil()}', L('People per booth', 'ഓരോ ബൂത്തിലും ഇത്ര പേർ')),
      (per100 < 0.1 ? per100.toStringAsFixed(2) : per100.toStringAsFixed(1), L('In every 100 voters', 'ഓരോ 100 വോട്ടർമാരിലും')),
    ];
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: const Color(0xFFFBEBD9), borderRadius: BorderRadius.circular(22)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(title, style: Pal.serif(size: 19, color: const Color(0xFF5A2A00), height: 1.3)),
        const SizedBox(height: 10),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(big, style: const TextStyle(fontSize: 54, fontWeight: FontWeight.w800, color: Pal.red, height: 1, letterSpacing: -2)),
          const SizedBox(width: 8),
          Expanded(child: Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(line, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: Pal.inkSoft, height: 1.4)))),
        ]),
        const SizedBox(height: 12),
        IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (i, t) in tiles.indexed) ...[
            if (i > 0) const SizedBox(width: 10),
            Expanded(
              child: Container(
                padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.7), borderRadius: BorderRadius.circular(14)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t.$1, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Pal.ink, height: 1.1)),
                  Text(t.$2, style: const TextStyle(fontSize: 11.5, color: Pal.inkSoft, height: 1.35)),
                ]),
              ),
            ),
          ],
        ])),
        const SizedBox(height: 10),
        Text(
          L('Bring this many people over in each booth and the seat turns. Note the "can win" voters during house visits.',
              'ഓരോ ബൂത്തിലും ഇത്രയും പേരെ നമ്മുടെ പക്ഷത്തേക്ക് കൊണ്ടുവന്നാൽ മതി. "പിടിക്കാവുന്ന" വോട്ടർമാരെ വീട് സന്ദർശനത്തിൽ കുറിക്കുക.'),
          style: const TextStyle(fontSize: 12.5, color: Color(0xFF5A2A00), height: 1.5),
        ),
      ]),
    );
  }

  Widget _result(List<String> names) {
    final s = seat.shares, s21 = seat.shares21;
    final order = [0, 1, 2]..sort((a, b) => s[b].compareTo(s[a]));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(child: SectionTitle(L('Result in 2026', '2026-ലെ ഫലം'))),
        Text(L('${fmt(seat.total)} votes in all', 'ആകെ ${fmt(seat.total)} വോട്ട്'), style: const TextStyle(fontSize: 12.5, color: Pal.muted)),
      ]),
      const SizedBox(height: 12),
      ResultBarChart(seat: seat),
      const SizedBox(height: 16),
      for (final i in order) ...[
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(child: Text(names[i], style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: Pal.ink))),
          Text(L('${fmt(seat.votes[i])} votes', '${fmt(seat.votes[i])} വോട്ട്'), style: const TextStyle(fontSize: 12.5, color: Pal.muted)),
          SizedBox(width: 58, child: Text('${s[i].toStringAsFixed(1)}%', textAlign: TextAlign.right, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Pal.ink))),
          SizedBox(
            width: 46,
            child: Text('${s[i] - s21[i] >= 0 ? '+' : '−'}${(s[i] - s21[i]).abs().toStringAsFixed(1)}',
                textAlign: TextAlign.right,
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: s[i] - s21[i] >= 0 ? const Color(0xFF24613A) : Pal.red)),
          ),
        ]),
        const SizedBox(height: 10),
      ],
      Text(L('Right-hand figure: change since 2021, in 100', 'വലത്തെ സംഖ്യ: 2021-നെ അപേക്ഷിച്ചുള്ള മാറ്റം, 100-ൽ'), style: const TextStyle(fontSize: 12, color: Pal.muted)),
    ]);
  }

  Map<String, Object?> _facts(List<int> ch, AcNotes? a) {
    final g = seat.gap, s = seat.shares, s21 = seat.shares21;
    return {
      'constituency': seat.en,
      'district': seat.districtEn,
      'result in 2026': 'LDF ${s[ldf].toStringAsFixed(1)}%, UDF ${s[udf].toStringAsFixed(1)}%, NDA ${s[nda].toStringAsFixed(1)}%; total votes ${fmt(seat.total)}',
      'result in 2021': 'LDF ${s21[ldf].toStringAsFixed(1)}%, UDF ${s21[udf].toStringAsFixed(1)}%, NDA ${s21[nda].toStringAsFixed(1)}%',
      'LDF vote share in 2016': '${seat.share16.toStringAsFixed(1)}%',
      'LDF vote share in Lok Sabha 2019 and 2024': '${seat.share19.toStringAsFixed(1)}%, ${seat.share24.toStringAsFixed(1)}%',
      'who won in 2026': seat.winner == 'L' ? 'LDF' : seat.winner == 'U' ? 'UDF' : 'NDA',
      g >= 0 ? 'LDF won in 2026 by (votes)' : 'LDF lost in 2026 by (votes)': fmt(g.abs()),
      'voters who would have to switch for the result to turn': fmt(seat.switchers),
      'booths (about)': seat.booths,
      'what is used': step == 0 ? 'past results only' : 'past results and our house visits',
      'chance next time, in 100': 'LDF ${ch[ldf]}, UDF ${ch[udf]}, NDA ${ch[nda]}',
      if (a != null) 'house visits here': '${fmt(a.noted)} voters noted; ${a.share.toStringAsFixed(0)}% said with us; ${a.corrected.toStringAsFixed(0)}% after ${ElectionForecaster.politeness.toInt()}% taken off for politeness',
    };
  }

  String _visitLine() {
    final p = ElectionPicture.instance;
    final a = step == 1 && p.hasVisits ? p.notes?.of(seat) : null;
    if (a == null || !a.usable) {
      return L('With visit notes from here the figure will be more exact.', 'ഇവിടത്തെ സന്ദർശനവിവരം കിട്ടിയാൽ കണക്ക് കൂടുതൽ കൃത്യമാകും.');
    }
    final c = a.corrected.round(), b = seat.shares[ldf].round();
    if (c > b) {
      return L('Our workers noted ${fmt(a.noted)} voters here; after the correction $c in 100 are with us, more than the $b of 2026.',
          'ഇവിടെ പ്രവർത്തകർ ${fmt(a.noted)} വോട്ടർമാരുടെ പക്ഷം രേഖപ്പെടുത്തി; തിരുത്തിയശേഷം 100-ൽ $c നമ്മോടൊപ്പം, 2026-ലെ $b-നേക്കാൾ കൂടുതൽ.');
    }
    return L('Our workers noted ${fmt(a.noted)} voters here; after the correction $c in 100 are with us, against $b in 2026.',
        'ഇവിടെ പ്രവർത്തകർ ${fmt(a.noted)} വോട്ടർമാരുടെ പക്ഷം രേഖപ്പെടുത്തി; തിരുത്തിയശേഷം 100-ൽ $c നമ്മോടൊപ്പം, 2026-ൽ $b ആയിരുന്നു.');
  }

  /// What the visits say here and how the AI corrects it.
  Widget _visits(AcNotes a) {
    final tiles = [
      (fmt(a.noted), L('voters noted', 'പക്ഷം രേഖപ്പെടുത്തിയവർ'), Pal.ink),
      (a.share.toStringAsFixed(0), L('with us, in 100, as noted', 'നമ്മോടൊപ്പം, 100-ൽ, രേഖപ്പെടുത്തിയത്'), Pal.muted),
      (a.corrected.toStringAsFixed(0), L('after the AI corrects it', 'AI തിരുത്തിയശേഷം'), Pal.red),
    ];
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(border: Border.all(color: Pal.line), borderRadius: BorderRadius.circular(22)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(L('Our house visits here', 'ഇവിടത്തെ വീട് സന്ദർശനം'), style: Pal.serif(size: 18, height: 1.3)),
        const SizedBox(height: 10),
        IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (i, t) in tiles.indexed) ...[
            if (i > 0) const SizedBox(width: 10),
            Expanded(
              child: Container(
                padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
                decoration: BoxDecoration(color: Pal.cream, borderRadius: BorderRadius.circular(14)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t.$1, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: t.$3, height: 1.1)),
                  Text(t.$2, style: const TextStyle(fontSize: 11.5, color: Pal.inkSoft, height: 1.35)),
                ]),
              ),
            ),
          ],
        ])),
        const SizedBox(height: 10),
        Text(
          a.weight < 1
              ? L('These notes count ${(a.weight * 100).round()} in 100; from ${fmt(ElectionForecaster.enough)} voters they count in full. ${ElectionForecaster.politeness.toInt()} in 100 are taken off for politeness.',
                  'ഈ കുറിപ്പുകൾ 100-ൽ ${(a.weight * 100).round()} കണക്കിൽ വരും; ${fmt(ElectionForecaster.enough)} വോട്ടർമാരായാൽ മുഴുവനായും. മര്യാദയ്ക്ക് പറയുന്നത് കണക്കാക്കി 100-ൽ ${ElectionForecaster.politeness.toInt()} കുറയ്ക്കുന്നു.')
              : L('Enough voters are noted here for the visits to count in full. ${ElectionForecaster.politeness.toInt()} in 100 are taken off for politeness.',
                  'സന്ദർശനം മുഴുവനായും കണക്കിൽ വരാൻ വേണ്ടത്ര വോട്ടർമാരെ ഇവിടെ രേഖപ്പെടുത്തി. മര്യാദയ്ക്ക് പറയുന്നത് കണക്കാക്കി 100-ൽ ${ElectionForecaster.politeness.toInt()} കുറയ്ക്കുന്നു.'),
          style: const TextStyle(fontSize: 12.5, color: Pal.muted, height: 1.5),
        ),
      ]),
    );
  }

  List<String> _aiLines(List<String> names) {
    final g = seat.gap;
    final a = seat.shares21[ldf].round(), b = seat.shares[ldf].round();
    final ndaUp = seat.shares[nda] - seat.shares21[nda];
    return [
      seat.third
          ? L('We came third here in 2026.', '2026-ൽ ഇവിടെ മൂന്നാം സ്ഥാനത്തായിരുന്നു.')
          : g < 0
              ? L('We lost by ${fmt(-g)} votes in 2026.', '2026-ൽ ${fmt(-g)} വോട്ടിന് തോറ്റു.')
              : L('We won by ${fmt(g)} votes in 2026.', '2026-ൽ ${fmt(g)} വോട്ടിന് ജയിച്ചു.'),
      b >= a
          ? L('Our votes were $a in 100 in 2021 and $b in 2026. We moved forward here.', 'നമ്മുടെ വോട്ട് 2021-ൽ 100-ൽ $a, 2026-ൽ $b. ഇവിടെ നമ്മൾ മുന്നോട്ട് പോയി.')
          : L('Our votes were $a in 100 in 2021 and $b in 2026.', 'നമ്മുടെ വോട്ട് 2021-ൽ 100-ൽ $a, 2026-ൽ $b.'),
      ndaUp >= 5
          ? L('NDA grew by ${ndaUp.toStringAsFixed(0)} points. Check in the booth figures whose votes went to them.',
              'എൻഡിഎ ${ndaUp.toStringAsFixed(0)} പോയിന്റ് വളർന്നു. അവരിലേക്ക് പോയ വോട്ട് ആരുടേതെന്ന് ബൂത്ത് കണക്കിൽ നോക്കണം.')
          : _visitLine(),
    ];
  }
}
