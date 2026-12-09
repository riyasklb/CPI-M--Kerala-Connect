import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;

import '../../backend/backend.dart';
import '../../home/visitor/visitor_widgets.dart' show openLink;
import '../../l10n/l10n.dart';
import '../data/org_repository.dart';
import '../data/org_session.dart';
import '../org_ui.dart';
import '../utils/org_format.dart';
import '../widgets/top_toast.dart';

// Birthdays of members the user can see (rpc upcoming_birthdays): their own
// branch, or everything under the committees they sit on. Day and month
// only, with the age they turn. Members set their own date in Profile.

class Birthday {
  Birthday.fromRow(Map<String, dynamic> r)
      : memberId = '${r['member_id']}',
        name = '${r['full_name']}',
        unitId = r['unit_id'] as String?,
        day = DateTime.parse('${r['birth_day']}'),
        daysAway = (r['days_away'] as num).toInt(),
        turns = (r['turns'] as num?)?.toInt(),
        isMe = r['is_me'] == true;

  final String memberId;
  final String name;
  final String? unitId;
  final DateTime day;
  final int daysAway;
  final int? turns;
  final bool isMe;
}

class Birthdays extends ChangeNotifier {
  Birthdays._();

  static final Birthdays instance = Birthdays._();

  /// The next 30 days; the card shows the first week.
  List<Birthday> items = const [];
  bool loaded = false;
  bool loading = false;
  String? _for;

  List<Birthday> get thisWeek => [for (final b in items) if (b.daysAway <= 6) b];

  Future<void> load({bool force = false}) async {
    final me = OrgSession.instance.me.id;
    if (_for != me) {
      items = const [];
      loaded = false;
    }
    if (loading || (loaded && !force)) return;
    loading = true;
    try {
      final rows = await Backend.db.rpc('upcoming_birthdays', params: {'p_days': 30}) as List<dynamic>;
      items = [for (final r in rows) Birthday.fromRow(Map<String, dynamic>.from(r as Map))];
      loaded = true;
      _for = me;
    } catch (e) {
      debugPrint('upcoming_birthdays: $e');
    }
    loading = false;
    notifyListeners();
  }
}

String _when(Birthday b) => switch (b.daysAway) {
      0 => tr('Today'),
      1 => tr('Tomorrow'),
      _ => '${weekdayShort(b.day)} ${formatDayMonth(b.day)}',
    };

/// "Birthdays this week" for the Party tab. Hidden when there are none.
class BirthdaysCard extends StatefulWidget {
  const BirthdaysCard({super.key, this.padding = const EdgeInsets.only(top: 22)});

  final EdgeInsets padding;

  @override
  State<BirthdaysCard> createState() => _BirthdaysCardState();
}

class _BirthdaysCardState extends State<BirthdaysCard> {
  @override
  void initState() {
    super.initState();
    Birthdays.instance.load();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Birthdays.instance,
      builder: (context, _) {
        final week = Birthdays.instance.thisWeek;
        if (week.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: widget.padding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              OrgSectionTitle(
                'Birthdays this week',
                trailing: GestureDetector(
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const BirthdaysScreen()),
                  ),
                  child: const Text('See all',
                      style: TextStyle(color: OrgColors.brandRed, fontWeight: FontWeight.w700, fontSize: 13)),
                ),
              ),
              const SizedBox(height: 10),
              OrgCard(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  children: [
                    for (final (i, b) in week.take(5).indexed) ...[
                      if (i > 0) const Divider(height: 1, indent: 60, color: OrgColors.line),
                      _BirthdayRow(b: b),
                    ],
                    if (week.length > 5)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
                        child: m.Text(tr('+${week.length - 5} more'),
                            style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _BirthdayRow extends StatelessWidget {
  const _BirthdayRow({required this.b});

  final Birthday b;

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final unit = b.unitId != null && repo.hasUnit(b.unitId!) ? repo.unit(b.unitId!).name : '';
    final today = b.daysAway == 0;
    final phone = repo.knowsMember(b.memberId) ? repo.member(b.memberId).phone : '';
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: (today ? OrgColors.brandRed : OrgColors.warning).withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.cake_rounded, color: today ? OrgColors.brandRed : OrgColors.warning, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                m.Text(b.isMe ? '${b.name} (${tr('You')})' : b.name,
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
                m.Text(
                  [
                    _when(b),
                    if (b.turns != null && b.turns! > 0) tr('turns ${b.turns}'),
                    if (unit.isNotEmpty) unit,
                  ].join(' · '),
                  style: TextStyle(
                      color: today ? OrgColors.brandRed : OrgColors.muted,
                      fontSize: 12,
                      fontWeight: today ? FontWeight.w700 : FontWeight.w400),
                ),
              ],
            ),
          ),
          if (!b.isMe && phone.isNotEmpty)
            IconButton(
              tooltip: tr('Send wishes on WhatsApp'),
              onPressed: () => openLink(
                context,
                'https://wa.me/$phone?text=${Uri.encodeComponent(tr('Happy birthday, comrade! Red salute.'))}',
              ),
              icon: const Icon(Icons.chat_rounded, color: Color(0xFF1FA855), size: 21),
            ),
        ],
      ),
    );
  }
}

class BirthdaysScreen extends StatefulWidget {
  const BirthdaysScreen({super.key});

  @override
  State<BirthdaysScreen> createState() => _BirthdaysScreenState();
}

class _BirthdaysScreenState extends State<BirthdaysScreen> {
  @override
  void initState() {
    super.initState();
    Birthdays.instance.load(force: true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: OrgColors.background,
      appBar: AppBar(
        backgroundColor: OrgColors.background,
        surfaceTintColor: Colors.transparent,
        title: const Text('Birthdays', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: ListenableBuilder(
        listenable: Birthdays.instance,
        builder: (context, _) {
          final s = Birthdays.instance;
          if (!s.loaded) {
            return const Center(child: CircularProgressIndicator(color: OrgColors.brandRed));
          }
          return ListView(
            padding: EdgeInsets.fromLTRB(16, 4, 16, 24 + MediaQuery.paddingOf(context).bottom),
            children: [
              const Text('Next 30 days, in your branch and the committees you are part of.',
                  style: TextStyle(color: OrgColors.muted, fontSize: 13)),
              const SizedBox(height: 10),
              if (s.items.isEmpty)
                const OrgCard(
                  child: EmptyHint(icon: Icons.cake_outlined, message: 'No birthdays in the next 30 days.'),
                )
              else
                OrgCard(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    children: [
                      for (final (i, b) in s.items.indexed) ...[
                        if (i > 0) const Divider(height: 1, indent: 60, color: OrgColors.line),
                        _BirthdayRow(b: b),
                      ],
                    ],
                  ),
                ),
              const SizedBox(height: 10),
              const GeoLikeNote('Members add their own date of birth in Profile. Only the day and month are shown.'),
            ],
          );
        },
      ),
    );
  }
}

class GeoLikeNote extends StatelessWidget {
  const GeoLikeNote(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.info_outline_rounded, size: 15, color: OrgColors.muted),
          const SizedBox(width: 6),
          Expanded(child: Text(text, style: const TextStyle(color: OrgColors.muted, fontSize: 12.5, height: 1.4))),
        ],
      );
}

/// Profile row: the member's own date of birth.
class MyBirthdayRow extends StatefulWidget {
  const MyBirthdayRow({super.key});

  @override
  State<MyBirthdayRow> createState() => _MyBirthdayRowState();
}

class _MyBirthdayRowState extends State<MyBirthdayRow> {
  DateTime? _date;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _read();
  }

  Future<void> _read() async {
    try {
      final uid = Backend.db.auth.currentUser?.id;
      if (uid == null) return;
      final row = await Backend.db.from('members').select('birth_date').eq('user_id', uid).maybeSingle();
      final v = row?['birth_date'];
      if (mounted) {
        setState(() {
          _date = v == null ? null : DateTime.tryParse('$v');
          _loaded = true;
        });
      }
    } catch (e) {
      debugPrint('birth_date: $e');
      if (mounted) setState(() => _loaded = true);
    }
  }

  Future<void> _pick() async {
    final now = DateTime.now();
    final last = DateTime(now.year - 15, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: _date ?? DateTime(now.year - 40, now.month, now.day),
      firstDate: DateTime(1920),
      lastDate: last,
      initialDatePickerMode: DatePickerMode.year,
      helpText: tr('Your date of birth'),
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: Theme.of(context).colorScheme.copyWith(primary: OrgColors.brandRed),
        ),
        child: child!,
      ),
    );
    if (picked == null) return;
    try {
      await Backend.db.rpc('set_my_birth_date', params: {
        'p_date': '${picked.year.toString().padLeft(4, '0')}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}',
      });
      if (mounted) setState(() => _date = picked);
      Birthdays.instance.load(force: true);
      showTopToast('Birthday saved.');
    } catch (e) {
      debugPrint('set_my_birth_date: $e');
      showTopToast('Check the internet connection and try again.', title: 'Could not save', kind: ToastKind.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _date;
    return InkWell(
      onTap: _loaded ? _pick : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            const Icon(Icons.cake_outlined, color: OrgColors.brandRed, size: 22),
            const SizedBox(width: 16),
            const Expanded(
              child: Text('Birthday', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5)),
            ),
            m.Text(
              d == null ? tr(_loaded ? 'Add' : '…') : formatDate(d),
              style: const TextStyle(color: OrgColors.muted, fontSize: 13),
            ),
            const SizedBox(width: 4),
            const Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
          ],
        ),
      ),
    );
  }
}
