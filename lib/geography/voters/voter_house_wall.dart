import 'dart:math' as math;

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;
import 'package:flutter/services.dart';

import '../../home/party_style.dart';
import '../../l10n/l10n.dart';
import '../geo_repository.dart';
import 'family_screens.dart' show FamilyScreen;
import 'house_visit_screen.dart';
import 'voter_atlas.dart';
import 'voter_data.dart';
import 'voter_widgets.dart';

// Every house of a booth as one small square, for whoever walks the street:
// grey is not visited, pale green is begun, green is done, and a dot means
// "visit again". Tap a house for its name, step to the next, open the family.
// Only for those who may see names; others never load it.

class HouseWall extends StatefulWidget {
  const HouseWall({super.key, required this.scope, required this.canVisit, required this.version, required this.onChanged});

  final VoterScope scope;

  /// This person notes visits: offers the next house to go to.
  final bool canVisit;

  /// Goes up each time the page counts again; the houses load again too.
  final int version;

  /// A family was changed: the page counts again.
  final VoidCallback onChanged;

  @override
  State<HouseWall> createState() => _HouseWallState();
}

class _HouseWallState extends State<HouseWall> {
  List<VoterHousehold>? _all;
  bool _failed = false;
  String? _booth;
  String? _id;
  bool _side = false;
  final _card = GlobalKey();

  static const _none = Color(0xFFE5DFDB);
  static const _begun = Color(0xFFA5D3B8);
  static const _done = Color(0xFF2C8157);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(HouseWall old) {
    super.didUpdateWidget(old);
    if (old.version != widget.version) _load();
  }

  Future<void> _load() async {
    try {
      final l = await VoterData.households(widget.scope);
      if (!mounted) return;
      setState(() {
        _all = l;
        _failed = false;
        if (!l.any((h) => h.partId == _booth)) _booth = l.firstOrNull?.partId;
      });
    } catch (e) {
      debugPrint('house wall: $e');
      if (mounted) setState(() => _failed = true);
    }
  }

  /// The house's card is under the wall; bring it up if it is off the screen.
  void _reveal() => WidgetsBinding.instance.addPostFrameCallback((_) {
        final c = _card.currentContext;
        if (c == null || !c.mounted) return;
        Scrollable.ensureVisible(c,
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd);
      });

  static bool _left(VoterHousehold h) => h.updated < h.members;

  Color _colour(VoterHousehold h) {
    if (!_side) return h.updated == 0 ? _none : (_left(h) ? _begun : _done);
    final top = math.max(h.withUs, math.max(h.undecided, h.against));
    if (top == 0) return _none;
    // A tie is undecided: never shown as won or lost.
    if (h.withUs == top && h.undecided < top && h.against < top) return Pal.red;
    if (h.against == top && h.undecided < top && h.withUs < top) return atlasBlue;
    return const Color(0xFFB9ADA6);
  }

  Future<void> _open(VoterHousehold h) async {
    setState(() => _id = h.id);
    final changed = GeoRepository.instance.canUpdateVoters
        ? await HouseVisitScreen.open(context, widget.scope, houseId: h.id)
        : await FamilyScreen.open(context, VoterScope.booth(h.partId), h);
    if (!mounted || !changed) return;
    // Back to "Next house", so the round goes on.
    setState(() => _id = null);
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final all = _all;
    if (all == null) {
      return _failed
          ? TextButton(onPressed: _load, child: const Text('Could not load the houses. Tap to try again.'))
          : const SizedBox(height: 120, child: Center(child: CircularProgressIndicator(color: Pal.red, strokeWidth: 2.5)));
    }
    if (all.isEmpty) return const SizedBox.shrink();
    final booths = <String, int>{for (final h in all) h.partId: h.partNumber};
    final houses = [for (final h in all) if (h.partId == _booth) h];
    final left = houses.where((h) => h.updated == 0).length;
    final begun = houses.where((h) => h.updated > 0 && _left(h)).length;
    final again = houses.where((h) => h.followUp > 0).length;
    // Half-done houses first: someone there is still to be met.
    final next = houses.where((h) => h.updated > 0 && _left(h)).firstOrNull ?? houses.where(_left).firstOrNull;
    final at = houses.indexWhere((h) => h.id == _id);
    final sel = at < 0 ? null : houses[at];
    void step(int by) {
      HapticFeedback.selectionClick();
      setState(() => _id = houses[(at + by) % houses.length].id);
    }

    return VoterSection(
      title: 'House by house',
      line: left + begun == 0
          ? tr('Every house is visited')
          : [
              '${voterNum(left)} ${tr('of')} ${voterNum(houses.length)} ${tr('houses not visited yet')}',
              if (begun > 0) '${voterNum(begun)} ${tr('half done')}',
              if (again > 0) '${voterNum(again)} ${tr('to visit again')}',
            ].join(', '),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (booths.length > 1) ...[
          SizedBox(
            height: 40,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              for (final b in booths.entries)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: SoftChip(
                    label: '${tr('Booth')} ${b.value}',
                    selected: b.key == _booth,
                    onTap: () => setState(() {
                      _booth = b.key;
                      _id = null;
                    }),
                  ),
                ),
            ]),
          ),
          const SizedBox(height: 10),
        ],
        AtlasSwitch<bool>(
          values: const [(false, 'Visits'), (true, 'Which side')],
          selected: _side,
          onChanged: (v) => setState(() => _side = v),
        ),
        const SizedBox(height: 14),
        LayoutBuilder(builder: (context, box) {
          final columns = math.max(8, (box.maxWidth / 22).floor());
          final cell = box.maxWidth / columns;
          final rows = (houses.length / columns).ceil();
          return Semantics(
            label: tr('Houses in roll order'),
            image: true,
            child: GestureDetector(
              excludeFromSemantics: true,
              behavior: HitTestBehavior.opaque,
              onTapUp: (d) {
                final i = (d.localPosition.dy / cell).floor() * columns + (d.localPosition.dx / cell).floor();
                if (i < 0 || i >= houses.length) return;
                HapticFeedback.selectionClick();
                setState(() => _id = houses[i].id);
                _reveal();
              },
              child: CustomPaint(
                size: Size(box.maxWidth, rows * cell),
                painter: _WallPainter(
                  colours: [for (final h in houses) _colour(h)],
                  again: {for (final (i, h) in houses.indexed) if (h.followUp > 0) i},
                  columns: columns,
                  chosen: at,
                ),
              ),
            ),
          );
        }),
        const SizedBox(height: 12),
        Wrap(spacing: 14, runSpacing: 6, children: [
          for (final (c, l) in _side
              ? const [(Pal.red, 'Ours or can win'), (Color(0xFFB9ADA6), 'Neutral or equal'), (atlasBlue, 'Against'), (_none, 'Not noted')]
              : const [(_none, 'Not visited'), (_begun, 'Half done'), (_done, 'Done')])
            _Key(colour: c, label: l),
          if (again > 0) const _Key(colour: Pal.ink, label: 'Visit again', dot: true),
        ]),
        const SizedBox(height: 14),
        if (sel != null)
          _HouseCard(key: _card, house: sel, onBack: () => step(-1), onNext: () => step(1), onOpen: () => _open(sel))
        else if (widget.canVisit && next != null)
          FilledButton.icon(
            onPressed: () => _open(next),
            style: FilledButton.styleFrom(
              backgroundColor: Pal.red,
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(50),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            icon: const Icon(Icons.directions_walk_rounded, size: 19),
            label: m.Text('${tr('Next house')}: ${next.label}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
          )
        else
          const Text('Tap a house to see it', style: TextStyle(color: Pal.muted, fontSize: 13)),
      ]),
    );
  }
}

class _Key extends StatelessWidget {
  const _Key({required this.colour, required this.label, this.dot = false});

  final Color colour;
  final String label;
  final bool dot;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: dot ? 7 : 12,
          height: dot ? 7 : 12,
          decoration: BoxDecoration(color: colour, borderRadius: BorderRadius.circular(dot ? 4 : 3)),
        ),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(color: Pal.inkSoft, fontSize: 12.5)),
      ]);
}

class _HouseCard extends StatelessWidget {
  const _HouseCard({super.key, required this.house, required this.onBack, required this.onNext, required this.onOpen});

  final VoterHousehold house;
  final VoidCallback onBack;
  final VoidCallback onNext;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final h = house;
    Widget arrow(IconData i, String tip, VoidCallback f) => IconButton(
          tooltip: tr(tip),
          onPressed: f,
          visualDensity: VisualDensity.compact,
          icon: Icon(i, color: Pal.ink),
        );
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      decoration: BoxDecoration(color: const Color(0xFFF7F4F2), borderRadius: BorderRadius.circular(18)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: m.Text(h.label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Pal.ink, fontSize: 16, fontWeight: FontWeight.w600, height: 1.25)),
          ),
          arrow(Icons.chevron_left_rounded, 'Previous house', onBack),
          arrow(Icons.chevron_right_rounded, 'Next house', onNext),
        ]),
        if (h.memberNames.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: m.Text(h.memberNames,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Pal.inkSoft, fontSize: 13, height: 1.35)),
          ),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: m.Text(
              [
                '${h.updated} ${tr('of')} ${h.members} ${tr('visited')}',
                if (h.followUp > 0) tr('visit again'),
              ].join(', '),
              style: TextStyle(
                  color: h.updated == h.members ? atlasGreen : Pal.muted, fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ),
          FilledButton(
            onPressed: onOpen,
            style: FilledButton.styleFrom(
                backgroundColor: Pal.red, foregroundColor: Colors.white, minimumSize: const Size(84, 44), shape: const StadiumBorder()),
            child: const Text('Open', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
          ),
          const SizedBox(width: 8),
        ]),
      ]),
    );
  }
}

class _WallPainter extends CustomPainter {
  _WallPainter({required this.colours, required this.again, required this.columns, required this.chosen});

  final List<Color> colours;
  final Set<int> again;
  final int columns;
  final int chosen;

  @override
  void paint(Canvas canvas, Size size) {
    final cell = size.width / columns;
    for (final (i, c) in colours.indexed) {
      final box = Rect.fromLTWH(i % columns * cell, i ~/ columns * cell, cell, cell);
      final r = RRect.fromRectAndRadius(box.deflate(1.4), Radius.circular(cell * 0.2));
      canvas.drawRRect(r, Paint()..color = c);
      if (again.contains(i)) {
        canvas.drawCircle(box.center, cell * 0.17, Paint()..color = Colors.white);
        canvas.drawCircle(box.center, cell * 0.12, Paint()..color = Pal.ink);
      }
      if (i == chosen) {
        canvas.drawRRect(r, Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4
          ..color = Pal.ink);
      }
    }
  }

  @override
  bool shouldRepaint(_WallPainter old) => true;
}
