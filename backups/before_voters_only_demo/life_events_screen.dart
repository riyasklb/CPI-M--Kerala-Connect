import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;
import 'package:url_launcher/url_launcher.dart';

import '../../l10n/l10n.dart';
import '../../organisation/org_ui.dart';
import '../../organisation/utils/org_format.dart';
import '../geo_ui.dart';
import 'family_screens.dart' show openFamilyById;
import 'voter_demo.dart';
import 'voter_demo_bar.dart';

// What is happening in the families: birthdays and weddings of the next 7
// days, people turning 18 in the next 30, and deaths of the last 14. The
// branch secretary and the branch's voter admins also get a notification
// (a death at once, the rest at 8 in the morning), with no names in it.
// Nobody above the local committee sees these: GeoRepository.seesFamilyEvents.

enum LifeEventKind {
  birthday('birthday', 'Birthday', Icons.cake_rounded, Color(0xFFB7832F)),
  turns18('turns18', 'Turns 18', Icons.how_to_vote_rounded, OrgColors.brandRed),
  wedding('wedding', 'Wedding', Icons.celebration_rounded, Color(0xFF9E2F6E)),
  anniversary('anniversary', 'Wedding anniversary', Icons.favorite_rounded, Color(0xFF9E2F6E)),
  death('death', 'Died', Icons.do_not_disturb_on_outlined, OrgColors.muted);

  const LifeEventKind(this.db, this.label, this.icon, this.color);

  final String db;
  final String label;
  final IconData icon;
  final Color color;

  static LifeEventKind? parse(Object? v) => values.where((k) => k.db == v).firstOrNull;
}

class LifeEvent {
  LifeEvent.fromRow(Map<String, dynamic> r)
      : kind = LifeEventKind.parse(r['kind']) ?? LifeEventKind.birthday,
        on = DateTime.parse(r['on_date'] as String),
        years = (r['years'] as num?)?.toInt(),
        name = r['name'] as String? ?? '',
        phone = r['phone'] as String?,
        offRoll = r['off_roll'] as bool? ?? false,
        familyId = r['household_id'] as String?,
        familyLabel = r['household_label'] as String?,
        partId = r['part_id'] as String,
        partNumber = (r['part_number'] as num?)?.toInt() ?? 0,
        branchName = r['branch_name'] as String?;

  final LifeEventKind kind;
  final DateTime on;
  final int? years;
  final String name;
  final String? phone;
  final bool offRoll;
  final String? familyId;
  final String? familyLabel;
  final String partId;
  final int partNumber;
  final String? branchName;

  /// 0 today, 1 tomorrow, below 0 past.
  int get days {
    final n = DateTime.now();
    return DateTime.utc(on.year, on.month, on.day).difference(DateTime.utc(n.year, n.month, n.day)).inDays;
  }

  static Future<List<LifeEvent>> load() async {
    final rows = await voterRpc('voter_life_events') as List;
    return [for (final r in rows) LifeEvent.fromRow((r as Map).cast<String, dynamic>())];
  }
}

/// The way in, on the Voters tab.
class LifeEventsCard extends StatelessWidget {
  const LifeEventsCard({super.key, required this.events, required this.onTap});

  final List<LifeEvent> events;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final today = events.where((e) => e.days == 0 && e.kind != LifeEventKind.death).length;
    final week = events.where((e) => e.days >= 0 && e.days <= 7 && e.kind != LifeEventKind.death).length;
    final deaths = events.where((e) => e.kind == LifeEventKind.death).length;
    return OrgCard(
      onTap: onTap,
      borderColor: today > 0 ? OrgColors.brandRed.withValues(alpha: 0.35) : null,
      child: Row(
        children: [
          const Icon(Icons.cake_rounded, color: OrgColors.brandRed),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Family events',
                    style: TextStyle(color: OrgColors.text, fontSize: 15, fontWeight: FontWeight.w600)),
                Text(
                  week + deaths == 0
                      ? 'Birthdays, weddings and deaths in your families'
                      : [
                          if (today > 0) '$today today',
                          if (week > 0) '$week this week',
                          if (deaths > 0) (deaths == 1 ? '1 death' : '$deaths deaths'),
                        ].join(' · '),
                  style: const TextStyle(color: OrgColors.muted, fontSize: 12.5),
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
        ],
      ),
    );
  }
}

void openLifeEvents(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const LifeEventsScreen()));

class LifeEventsScreen extends StatefulWidget {
  const LifeEventsScreen({super.key});

  @override
  State<LifeEventsScreen> createState() => _LifeEventsScreenState();
}

class _LifeEventsScreenState extends State<LifeEventsScreen> {
  List<LifeEvent>? _events;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final e = await LifeEvent.load();
      if (mounted) {
        setState(() {
          _events = e;
          _failed = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _open(LifeEvent e) async {
    final id = e.familyId;
    if (id == null) return;
    if (!await openFamilyById(context, partId: e.partId, familyId: id) && mounted) {
      showOrgSnack(context, 'Could not open this family.');
      return;
    }
    if (mounted) _load();
  }

  Future<void> _call(String phone) async {
    final ok = await launchUrl(Uri(scheme: 'tel', path: phone));
    if (!ok && mounted) showOrgSnack(context, 'Could not open the phone app.');
  }

  List<Widget> _group(String title, List<LifeEvent> list) => list.isEmpty
      ? const []
      : [
          const SizedBox(height: 14),
          OrgSectionTitle(title),
          const SizedBox(height: 8),
          for (final e in list)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _EventTile(event: e, onTap: () => _open(e), onCall: e.phone == null ? null : () => _call(e.phone!)),
            ),
        ];

  @override
  Widget build(BuildContext context) {
    final all = _events;
    final coming = [for (final e in all ?? const <LifeEvent>[]) if (e.kind != LifeEventKind.death) e];
    final deaths = [for (final e in all ?? const <LifeEvent>[]) if (e.kind == LifeEventKind.death) e];
    return GeoPage(
      tag: const DemoTag(),
      title: 'Family events',
      children: [
        const GeoNote(
          'The branch secretary and its voter admins are told about a death at once, and about birthdays, weddings '
          'and people turning 18 at 8 in the morning. The notification has no names.',
          icon: Icons.notifications_none_rounded,
        ),
        if (all == null && !_failed)
          const SkeletonList(count: 3)
        else if (all == null)
          OrgCard(
            onTap: _load,
            child: const EmptyHint(icon: Icons.cloud_off_rounded, message: 'Could not load. Tap to try again.'),
          )
        else if (all.isEmpty)
          const OrgCard(
            child: EmptyHint(
              icon: Icons.event_available_outlined,
              message: 'Nothing this week. Add birthdays and wedding days during house visits, and they show here.',
            ),
          )
        else ...[
          ..._group('Today', [for (final e in coming) if (e.days == 0) e]),
          ..._group('Tomorrow', [for (final e in coming) if (e.days == 1) e]),
          ..._group('Next 7 days', [for (final e in coming) if (e.days > 1 && e.days <= 7) e]),
          ..._group('Turning 18 soon', [for (final e in coming) if (e.days > 7) e]),
          ..._group('Deaths in the last 2 weeks', deaths.reversed.toList()),
        ],
      ],
    );
  }
}

class _EventTile extends StatelessWidget {
  const _EventTile({required this.event, required this.onTap, required this.onCall});

  final LifeEvent event;
  final VoidCallback onTap;
  final VoidCallback? onCall;

  @override
  Widget build(BuildContext context) {
    final e = event;
    final what = switch (e.kind) {
      LifeEventKind.birthday => e.years == null ? tr('Birthday') : '${tr('Birthday')} · ${e.years}',
      LifeEventKind.anniversary => '${tr('Wedding anniversary')} · ${e.years}',
      LifeEventKind.turns18 => tr('Turns 18. Help them enrol as a voter.'),
      _ => tr(e.kind.label),
    };
    return OrgCard(
      onTap: onTap,
      child: Row(
        children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: e.kind.color.withValues(alpha: 0.10),
            child: Icon(e.kind.icon, color: e.kind.color, size: 21),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                m.Text(e.name,
                    style: const TextStyle(color: OrgColors.text, fontSize: 15, fontWeight: FontWeight.w600)),
                m.Text('$what · ${formatDayMonth(e.on)}',
                    style: TextStyle(color: e.kind.color, fontSize: 12.5, fontWeight: FontWeight.w600)),
                m.Text(
                  [
                    if (e.familyLabel != null) e.familyLabel!,
                    tr('Booth ${e.partNumber}'),
                    if (e.branchName != null) tr(e.branchName!),
                  ].join(' · '),
                  style: const TextStyle(color: OrgColors.muted, fontSize: 12.5),
                ),
              ],
            ),
          ),
          if (onCall != null)
            IconButton(
              tooltip: tr('Call'),
              onPressed: onCall,
              icon: const Icon(Icons.call_rounded, color: OrgColors.success),
            )
          else
            const Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
        ],
      ),
    );
  }
}
