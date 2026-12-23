import 'dart:async';

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;

import '../../home/party_style.dart';
import '../../l10n/l10n.dart';
import '../../organisation/org_ui.dart';
import '../geo_ui.dart';
import 'roll_checks.dart' show VoterChecks;
import 'voter_data.dart';
import 'voter_list_screen.dart';
import 'voter_tools.dart';
import 'voter_widgets.dart';

// The people behind the numbers, for those who look on from above: who is not
// on the voters list yet, who is on it but should not be, who needs help on
// polling day, and who is still to be visited. Each line opens one page that
// shows where they are, from the district down to the booth. Numbers only;
// names start at the booth's own voters or families.

enum VoterGroupSection {
  toAdd('Not on the voters list'),
  toCorrect('On the list, to correct'),
  pollingDay('For polling day'),
  visits('House visits');

  const VoterGroupSection(this.label);
  final String label;
}

enum VoterGroup {
  adults(VoterGroupSection.toAdd, 'Adults to add', 'Found on house visits, not enrolled yet',
      Icons.person_add_alt_1_rounded, OrgColors.brandRed),
  turning18(VoterGroupSection.toAdd, 'Turning 18', 'In the next 12 months', Icons.cake_outlined, OrgColors.warning),
  children(VoterGroupSection.toAdd, 'Children', 'Under 18, in the families visited', Icons.child_care_rounded,
      OrgColors.info),
  died(VoterGroupSection.toCorrect, 'Died', 'Still on the voters list', Icons.do_not_disturb_on_outlined,
      OrgColors.text),
  moved(VoterGroupSection.toCorrect, 'Moved away', 'Shifted or married, still on the list', Icons.moving_rounded,
      OrgColors.warning),
  correction(VoterGroupSection.toCorrect, 'Wrong details', 'Name, age or house to be corrected',
      Icons.edit_note_rounded, OrgColors.warning),
  newVoters(VoterGroupSection.pollingDay, 'New voters', 'Age 18 to 21, on the list', Icons.how_to_reg_rounded,
      OrgColors.success),
  notHere(VoterGroupSection.pollingDay, 'Abroad or away', 'Ask if they will come to vote',
      Icons.flight_takeoff_rounded, OrgColors.warning),
  transport(VoterGroupSection.pollingDay, 'Need transport', 'A vehicle to the booth', Icons.directions_car_rounded,
      OrgColors.info),
  homeVote(VoterGroupSection.pollingDay, 'Home voting', 'Cannot reach the booth', Icons.home_rounded, OrgColors.info),
  notVisited(VoterGroupSection.visits, 'Not visited yet', 'Plan the next house visits here',
      Icons.door_front_door_outlined, OrgColors.brandRed),
  undecided(VoterGroupSection.visits, 'Undecided', 'Worth another visit', Icons.help_outline_rounded,
      OrgColors.warning),
  visitAgain(VoterGroupSection.visits, 'Visit again', 'A worker asked for another visit', Icons.replay_rounded,
      OrgColors.brandRed);

  const VoterGroup(this.section, this.label, this.hint, this.icon, this.color);

  final VoterGroupSection section;
  final String label;
  final String hint;
  final IconData icon;
  final Color color;

  int countIn(BoothOverview b) => switch (this) {
        adults => b.offRoll.adults,
        turning18 => b.offRoll.turning18,
        children => b.offRoll.children,
        died => b.statuses[VoterStatus.died] ?? 0,
        moved => (b.statuses[VoterStatus.shifted] ?? 0) + (b.statuses[VoterStatus.married] ?? 0),
        correction => b.needs[VoterNeed.correction] ?? 0,
        newVoters => b.firstTime,
        notHere => (b.statuses[VoterStatus.abroad] ?? 0) + (b.statuses[VoterStatus.away] ?? 0),
        transport => b.needs[VoterNeed.transport] ?? 0,
        homeVote => b.needs[VoterNeed.homeVote] ?? 0,
        notVisited => b.total - b.updated,
        undecided => b.leanings[VoterLeaning.undecided] ?? 0,
        visitAgain => b.needs[VoterNeed.followUp] ?? 0,
      };

  /// Kept for each list of booths: the State has about 24,000.
  static final Expando<Map<VoterGroup, int>> _totals = Expando();

  int total(List<BoothOverview> booths) =>
      (_totals[booths] ??= {})[this] ??= booths.fold<int>(0, (n, b) => n + countIn(b));

  /// They are not voters: they are found on their family's page.
  bool get offRoll => section == VoterGroupSection.toAdd;

  /// Shown even when there is nobody, so it is clear that nobody is noted.
  bool get always => this != correction && this != undecided && this != visitAgain;

  /// Opens the booth's voters with only these people.
  VoterFilter get filter => switch (this) {
        died => const VoterFilter(status: 'died'),
        moved => const VoterFilter(status: 'moved'),
        correction => const VoterFilter(need: 'correction'),
        newVoters => const VoterFilter(ageMax: 21),
        notHere => const VoterFilter(status: 'not_here'),
        transport => const VoterFilter(need: 'transport'),
        homeVote => const VoterFilter(need: 'home_vote'),
        notVisited => const VoterFilter(updated: false),
        undecided => const VoterFilter(leaning: 'undecided'),
        visitAgain => const VoterFilter(need: 'follow_up'),
        _ => const VoterFilter(),
      };

  /// Where the number comes from, when there is none yet.
  String get howNoted => offRoll
      ? 'Nobody is noted yet. Branches add them on a family\'s page during house visits.'
      : 'Nobody is noted yet. Branches mark this on the voter\'s page during house visits.';
}

/// One card for each question, one line for each group of people.
class VoterGroupCards extends StatelessWidget {
  const VoterGroupCards({super.key, required this.booths, required this.name, this.localBodyId, this.wholeArea = false});

  final List<BoothOverview> booths;
  final String name;
  final String? localBodyId;

  /// Everything this person sees, not a part of it.
  final bool wholeArea;

  @override
  Widget build(BuildContext context) {
    final parts = wholeArea ? null : {for (final b in booths) b.partId};
    void push(Widget page) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, s) in VoterGroupSection.values.indexed) ...[
          if (i > 0) const SizedBox(height: 20),
          StarTitle(s.label),
          const SizedBox(height: 10),
          OrgCard(
            padding: const EdgeInsets.fromLTRB(14, 4, 8, 4),
            child: Column(
              children: _lines([
                for (final g in VoterGroup.values)
                  if (g.section == s)
                    if (g.total(booths) case final n when n > 0 || g.always)
                      _GroupLine(
                        icon: g.icon,
                        color: g.color,
                        label: g.label,
                        hint: g.hint,
                        count: n,
                        onTap: () => push(VoterGroupScreen(group: g, booths: booths, name: name)),
                      ),
                if (s == VoterGroupSection.toCorrect)
                  ListenableBuilder(
                    listenable: VoterChecks.instance,
                    builder: (context, _) => _GroupLine(
                      icon: Icons.fact_check_rounded,
                      color: OrgColors.brandRed,
                      label: 'Duplicates and suspicious votes',
                      hint: 'Check them before anyone reports them',
                      count: VoterChecks.instance.duplicates(parts: parts) +
                          VoterChecks.instance.suspicious(parts: parts),
                      onTap: () => push(CheckRollScreen(name: name, localBodyId: localBodyId, parts: parts)),
                    ),
                  ),
              ]),
            ),
          ),
        ],
      ],
    );
  }

  static List<Widget> _lines(List<Widget> rows) => [
        for (final (i, r) in rows.indexed) ...[
          if (i > 0) const Divider(height: 1, color: OrgColors.line, indent: 50),
          r,
        ],
      ];
}

class _GroupLine extends StatelessWidget {
  const _GroupLine({
    required this.icon,
    required this.color,
    required this.label,
    required this.hint,
    required this.count,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String label;
  final String hint;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = count == 0 ? OrgColors.muted : color;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(color: c.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(11)),
              child: Icon(icon, size: 20, color: c),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label,
                      style: const TextStyle(color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w600)),
                  Text(hint, style: const TextStyle(color: OrgColors.muted, fontSize: 12, height: 1.3)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            m.Text(voterCompact(count), style: TextStyle(color: c, fontSize: 17, fontWeight: FontWeight.w700)),
            const Icon(Icons.chevron_right_rounded, color: OrgColors.muted, size: 20),
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------------- one group

enum _PlaceLevel {
  district(Icons.map_outlined),
  constituency(Icons.how_to_vote_outlined),
  localBody(Icons.location_city_rounded),
  place(Icons.place_outlined),
  booth(Icons.door_front_door_outlined);

  const _PlaceLevel(this.icon);
  final IconData icon;
}

class _Place {
  _Place(this.key, this.level, this.name, this.sub, this.count, this.under, [this.booth]);

  final String key;
  final _PlaceLevel level;
  final String name;
  final String sub;
  final int count;
  final List<_Place> under;
  final BoothOverview? booth;
}

/// One group of people: how many, and where they are. District ›
/// constituency › panchayat › booth, the place with the most first.
class VoterGroupScreen extends StatefulWidget {
  const VoterGroupScreen({super.key, required this.group, required this.booths, required this.name});

  final VoterGroup group;
  final List<BoothOverview> booths;
  final String name;

  @override
  State<VoterGroupScreen> createState() => _VoterGroupScreenState();
}

class _VoterGroupScreenState extends State<VoterGroupScreen> {
  late List<BoothOverview> _booths = widget.booths;
  late List<_Place> _places = _build();
  final Set<String> _open = {};

  VoterGroup get _g => widget.group;

  @override
  void initState() {
    super.initState();
    if (_places.length == 1) _openDown(_places.first);
  }

  List<_Place> _build() {
    final here = [for (final b in _booths) if (_g.countIn(b) > 0) b];
    // A level with only one place above it all says nothing new.
    bool many(Object? Function(BoothOverview) by) => _booths.map(by).toSet().length > 1;
    return _group(here, [
      if (many((b) => b.districtId)) _PlaceLevel.district,
      if (many((b) => b.acId)) _PlaceLevel.constituency,
      if (many((b) => b.localBodyId)) _PlaceLevel.localBody,
      if (groupByPlace(_booths)) _PlaceLevel.place,
    ], '');
  }

  List<_Place> _group(List<BoothOverview> booths, List<_PlaceLevel> levels, String path) {
    final out = <_Place>[];
    if (levels.isEmpty) {
      for (final b in booths) {
        out.add(_Place('$path/${b.partId}', _PlaceLevel.booth, tr('Booth ${b.partNumber}'), b.stationName ?? '',
            _g.countIn(b), const [], b));
      }
    } else {
      final level = levels.first;
      final by = <String, List<BoothOverview>>{};
      for (final b in booths) {
        final k = switch (level) {
          _PlaceLevel.district => b.districtId,
          _PlaceLevel.constituency => b.acId,
          _PlaceLevel.place => b.place?.id,
          _ => b.localBodyId,
        };
        by.putIfAbsent(k ?? '-', () => []).add(b);
      }
      for (final e in by.entries) {
        final b = e.value.first;
        final key = '$path/${e.key}';
        out.add(_Place(
          key,
          level,
          switch (level) {
            _PlaceLevel.district => tr(b.districtName ?? 'District not set'),
            _PlaceLevel.constituency => '${b.acNumber} ${tr(b.acName)}',
            _PlaceLevel.place => b.place?.name ?? tr('Other booths'),
            _ => tr(b.localBodyName ?? 'Booths not yet in a panchayat'),
          },
          tr(e.value.length == 1 ? 'In 1 booth' : 'In ${e.value.length} booths'),
          _g.total(e.value),
          _group(
            e.value,
            [
              ...levels.sublist(1),
              // A city beside panchayats: its own booths by place.
              if (level == _PlaceLevel.localBody && groupByPlace(e.value)) _PlaceLevel.place,
            ],
            key,
          ),
        ));
      }
    }
    return out..sort((a, b) => b.count.compareTo(a.count));
  }

  /// Opens a place, and the only place inside it, and so on.
  void _openDown(_Place p) {
    _Place? at = p;
    while (at != null && at.booth == null) {
      _open.add(at.key);
      at = at.under.length == 1 ? at.under.first : null;
    }
  }

  void _tap(_Place p, List<_Place> beside) {
    final b = p.booth;
    if (b != null) {
      unawaited(_openBooth(b));
      return;
    }
    setState(() {
      final wasOpen = _open.contains(p.key);
      _open.removeAll([for (final x in beside) x.key]);
      if (!wasOpen) _openDown(p);
    });
  }

  Future<void> _openBooth(BoothOverview b) async {
    if (b.isSample) {
      showOrgSnack(context, 'Booth ${b.partNumber}: voter list not loaded yet.');
      return;
    }
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => VoterListScreen(
        scope: VoterScope.booth(b.partId),
        title: 'Booth ${b.partNumber} voters',
        filter: _g.filter,
        offRollFamilies: _g.offRoll,
      ),
    ));
    if (!mounted) return;
    // Something may have been changed there.
    try {
      final fresh = await VoterOverviewData.booths(people: true);
      final ids = {for (final x in widget.booths) x.partId};
      if (!mounted) return;
      setState(() {
        _booths = [for (final x in fresh) if (ids.contains(x.partId)) x];
        _places = _build();
      });
    } catch (_) {
      // The numbers from before stay.
    }
  }

  @override
  Widget build(BuildContext context) {
    final n = _g.total(_booths);
    return GeoPage(
      title: _g.label,
      children: [
        OrgCard(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration:
                    BoxDecoration(color: _g.color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(14)),
                child: Icon(_g.icon, color: _g.color, size: 25),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(widget.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: OrgColors.muted, fontSize: 12.5, fontWeight: FontWeight.w600)),
                    m.Text(voterNum(n),
                        style: TextStyle(
                            color: n == 0 ? OrgColors.muted : _g.color,
                            fontSize: 30,
                            fontWeight: FontWeight.w700,
                            height: 1.15)),
                    Text(_g.hint, style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        if (n == 0)
          OrgCard(child: EmptyHint(icon: _g.icon, message: _g.howNoted))
        else ...[
          const StarTitle('Where they are'),
          const SizedBox(height: 10),
          OrgCard(
            padding: const EdgeInsets.fromLTRB(10, 10, 12, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  _g.offRoll ? 'Most first. Tap a booth to see the families.' : 'Most first. Tap a booth to see the voters.',
                  style: const TextStyle(color: OrgColors.muted, fontSize: 12),
                ),
                const SizedBox(height: 4),
                ..._rows(_places, 0),
              ],
            ),
          ),
        ],
      ],
    );
  }

  List<Widget> _rows(List<_Place> places, int depth) => [
        for (final p in places) ...[
          _PlaceRow(
            place: p,
            color: _g.color,
            depth: depth,
            open: _open.contains(p.key),
            onTap: () => _tap(p, places),
          ),
          if (p.booth == null && _open.contains(p.key)) ..._rows(p.under, depth + 1),
        ],
      ];
}

class _PlaceRow extends StatelessWidget {
  const _PlaceRow({required this.place, required this.color, required this.depth, required this.open, required this.onTap});

  final _Place place;
  final Color color;
  final int depth;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    Widget row = InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 9),
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: open ? color : color.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(place.level.icon, size: 17, color: open ? Colors.white : color),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  m.Text(place.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w600)),
                  if (place.sub.isNotEmpty)
                    m.Text(place.sub,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: OrgColors.muted, fontSize: 12)),
                ],
              ),
            ),
            const SizedBox(width: 10),
            m.Text(voterNum(place.count), style: TextStyle(color: color, fontSize: 15, fontWeight: FontWeight.w600)),
            Icon(
              place.booth != null
                  ? Icons.chevron_right_rounded
                  : open
                      ? Icons.expand_less_rounded
                      : Icons.expand_more_rounded,
              color: OrgColors.muted,
              size: 20,
            ),
          ],
        ),
      ),
    );
    for (var i = 0; i < depth; i++) {
      row = Container(
        margin: const EdgeInsets.only(left: 10),
        padding: const EdgeInsets.only(left: 6),
        decoration: const BoxDecoration(border: Border(left: BorderSide(color: OrgColors.line, width: 1.5))),
        child: row,
      );
    }
    return row;
  }
}
