import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;

import '../../l10n/l10n.dart';
import '../../organisation/org_ui.dart';
import '../geo_ui.dart';
import 'duplicate_voters_screen.dart';
import 'family_screens.dart' show openFamilyById;
import 'house_visit_screen.dart';
import 'life_events_screen.dart';
import 'suspicious_votes.dart';
import 'voter_data.dart' show VoterScope;
import 'voter_widgets.dart';
import 'voter_demo.dart';

// "Today's work" for someone who updates voters (a voter admin, the branch or
// local secretary, an area voter role): houses to visit, houses to visit
// again, duplicates and suspicious votes to check, and family events, in one
// place. Only what they can act on themselves is counted.

enum WorkList {
  visit('visit', 'Houses to visit'),
  again('again', 'Visit again'),
  match('match', 'Now on the roll?');

  const WorkList(this.db, this.title);

  final String db;
  final String title;
}

class WorkHouse {
  WorkHouse.fromJson(Map<String, dynamic> r)
      : list = r['list'] as String,
        id = r['id'] as String,
        label = r['label'] as String? ?? '–',
        partId = r['part_id'] as String,
        partNumber = (r['part_number'] as num?)?.toInt() ?? 0,
        members = (r['members'] as num?)?.toInt() ?? 0,
        todo = (r['todo'] as num?)?.toInt() ?? 0,
        names = r['names'] as String? ?? '';

  final String list;
  final String id;
  final String label;
  final String partId;
  final int partNumber;
  final int members;

  /// Voters of this house not updated yet.
  final int todo;
  final String names;
}

class TodaysWork {
  TodaysWork.fromJson(Map<String, dynamic> r)
      : families = _i(r['families']),
        counts = {for (final l in WorkList.values) l: _i(r[l.db])},
        duplicates = _i(r['dups']),
        suspicious = _i(r['flags']),
        seesEvents = r['sees_events'] as bool? ?? false,
        eventsToday = _i(r['events_today']),
        events = {
          for (final e in ((r['events'] as Map?) ?? const {}).entries)
            if (LifeEventKind.parse(e.key) != null) LifeEventKind.parse(e.key)!: _i(e.value),
        },
        doneByMe = _i(r['done_by_me']),
        houses = [
          for (final h in r['houses'] as List? ?? const []) WorkHouse.fromJson((h as Map).cast<String, dynamic>()),
        ];

  static int _i(Object? v) => (v as num?)?.toInt() ?? 0;

  final int families;
  final Map<WorkList, int> counts;
  final int duplicates;
  final int suspicious;

  /// Not for anyone above the local committee (a constituency's electoral admin).
  final bool seesEvents;
  final int eventsToday;

  /// The next 7 days, by kind.
  final Map<LifeEventKind, int> events;

  /// Voters this person updated today.
  final int doneByMe;

  /// The first 30 of each list.
  final List<WorkHouse> houses;

  List<WorkHouse> of(WorkList l) => [for (final h in houses) if (h.list == l.db) h];

  /// Null for someone who does not update voters.
  static Future<TodaysWork?> load() async {
    final r = await voterRpc('voter_today');
    return r == null ? null : TodaysWork.fromJson((r as Map).cast<String, dynamic>());
  }
}

/// The card at the top of the Voters tab.
class TodaysWorkCard extends StatelessWidget {
  const TodaysWorkCard({super.key, required this.work, required this.name, required this.onOpen});

  final TodaysWork work;

  /// The area, for the pages opened from here.
  final String name;

  /// Opens a page, then loads everything again.
  final Future<void> Function(Widget page) onOpen;

  String _events() {
    String part(LifeEventKind k, String one, String many) {
      final n = work.events[k] ?? 0;
      return n == 0 ? '' : tr(n == 1 ? '1 $one' : '$n $many');
    }

    final parts = [
      part(LifeEventKind.birthday, 'birthday', 'birthdays'),
      part(LifeEventKind.wedding, 'wedding', 'weddings'),
      part(LifeEventKind.anniversary, 'wedding anniversary', 'wedding anniversaries'),
      part(LifeEventKind.turns18, 'turning 18', 'turning 18'),
    ].where((s) => s.isNotEmpty);
    return parts.isEmpty ? tr('Nothing this week') : parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final w = work;
    final visit = w.counts[WorkList.visit]!;
    final next = w.of(WorkList.visit).firstOrNull;
    void openList(WorkList l) => onOpen(WorkHousesScreen(list: l));
    final rows = <Widget>[
      _WorkRow(
        icon: Icons.door_front_door_outlined,
        color: visit == 0 ? OrgColors.success : OrgColors.brandRed,
        count: visit,
        title: visit == 0 ? 'Every house is visited' : 'Houses to visit',
        subtitle: next == null ? null : '${tr('Next')}: ${[next.label, next.names.split(', ').first].where((x) => x.isNotEmpty).join(' · ')}',
        onTap: visit == 0 ? null : () => openList(WorkList.visit),
      ),
      if (w.counts[WorkList.again]! > 0)
        _WorkRow(
          icon: Icons.replay_rounded,
          color: OrgColors.brandRed,
          count: w.counts[WorkList.again]!,
          title: 'Visit again',
          subtitle: tr('Houses someone marked to visit again'),
          onTap: () => openList(WorkList.again),
        ),
      if (w.duplicates > 0)
        _WorkRow(
          icon: Icons.people_alt_outlined,
          color: OrgColors.warning,
          count: w.duplicates,
          title: 'Possible duplicates',
          subtitle: tr('Same person or different people?'),
          onTap: () => onOpen(DuplicateVotersScreen(name: name)),
        ),
      if (w.suspicious > 0)
        _WorkRow(
          icon: Icons.flag_outlined,
          color: OrgColors.warning,
          count: w.suspicious,
          title: 'Suspicious votes to check',
          subtitle: tr('Go there and check'),
          onTap: () => onOpen(SuspiciousVotesScreen(name: name)),
        ),
      if (w.counts[WorkList.match]! > 0)
        _WorkRow(
          icon: Icons.how_to_reg_rounded,
          color: OrgColors.success,
          count: w.counts[WorkList.match]!,
          title: 'Now on the roll?',
          subtitle: tr('People you added may now be voters'),
          onTap: () => openList(WorkList.match),
        ),
      if (w.seesEvents)
        _WorkRow(
          icon: Icons.cake_outlined,
          color: const Color(0xFFB7832F),
          count: w.eventsToday,
          title: w.eventsToday > 0 ? 'Family events today' : 'Family events this week',
          subtitle: _events(),
          onTap: () => onOpen(const LifeEventsScreen()),
        ),
    ];
    return OrgCard(
      padding: const EdgeInsets.fromLTRB(14, 14, 10, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text('Today\'s work', style: TextStyle(
                    fontFamily: 'Fraunces',
                    fontFamilyFallback: ['NotoSerifMalayalam', 'NotoSansMalayalam'],
                    color: OrgColors.text,
                    fontSize: 20,
                    fontWeight: FontWeight.w600)),
              ),
              if (w.doneByMe > 0)
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: IconPill(
                    icon: Icons.check_rounded,
                    text: w.doneByMe == 1 ? '1 visited today' : '${voterNum(w.doneByMe)} visited today',
                    color: OrgColors.success,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) const Divider(height: 1, indent: 50, color: OrgColors.line),
            rows[i],
          ],
        ],
      ),
    );
  }
}

class _WorkRow extends StatelessWidget {
  const _WorkRow({
    required this.icon,
    required this.color,
    required this.count,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final int count;
  final String title;

  /// Already translated.
  final String? subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(color: color.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(12)),
                child: Icon(icon, color: color, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: const TextStyle(color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w600)),
                    if (subtitle != null)
                      m.Text(subtitle!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
                  ],
                ),
              ),
              if (count > 0)
                m.Text(voterNum(count), style: TextStyle(color: color, fontSize: 17, fontWeight: FontWeight.w700)),
              if (onTap != null) const Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
            ],
          ),
        ),
      );
}

/// The houses of one list, next one first. Tap to open the family.
class WorkHousesScreen extends StatefulWidget {
  const WorkHousesScreen({super.key, required this.list});

  final WorkList list;

  @override
  State<WorkHousesScreen> createState() => _WorkHousesScreenState();
}

class _WorkHousesScreenState extends State<WorkHousesScreen> {
  TodaysWork? _work;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final w = await TodaysWork.load();
      if (mounted) {
        setState(() {
          _work = w;
          _failed = w == null;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _open(WorkHouse h) async {
    // People added by hand are joined with the roll on the family's own page.
    if (widget.list == WorkList.match) {
      final ok = await openFamilyById(context, partId: h.partId, familyId: h.id);
      if (!mounted) return;
      if (!ok) showOrgSnack(context, 'Could not open this family.');
    } else {
      await HouseVisitScreen.open(context, VoterScope.booth(h.partId), houseId: h.id);
      if (!mounted) return;
    }
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final w = _work;
    final houses = w?.of(widget.list) ?? const <WorkHouse>[];
    final total = w?.counts[widget.list] ?? 0;
    return GeoPage(
      title: widget.list.title,
      children: [
        if (w == null && !_failed)
          const SkeletonList(count: 5)
        else if (w == null)
          OrgCard(
            onTap: _load,
            child: const EmptyHint(icon: Icons.cloud_off_rounded, message: 'Could not load. Tap to try again.'),
          )
        else if (houses.isEmpty)
          const OrgCard(child: EmptyHint(icon: Icons.verified_rounded, message: 'Nothing left here. Well done.'))
        else ...[
          GeoNote(total > houses.length
              ? 'The next ${houses.length} of ${voterNum(total)} houses. Tap one to open the family.'
              : 'Tap a house to open the family.'),
          const SizedBox(height: 6),
          for (final h in houses)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: OrgCard(
                onTap: () => _open(h),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          m.Text(h.label, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                          if (h.names.isNotEmpty)
                            m.Text(h.names,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: OrgColors.text, fontSize: 12.5)),
                          const SizedBox(height: 2),
                          m.Text(
                            [
                              tr('Booth ${h.partNumber}'),
                              if (h.members > 0) tr('${h.members - h.todo} of ${h.members} visited'),
                            ].join(' · '),
                            style: TextStyle(
                              color: h.todo > 0 && h.todo < h.members ? OrgColors.warning : OrgColors.muted,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
                  ],
                ),
              ),
            ),
        ],
      ],
    );
  }
}
