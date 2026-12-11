import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../../backend/backend.dart';

import '../data/org_models.dart';
import '../data/org_repository.dart';
import '../data/party_strength.dart';
import '../data/org_session.dart';
import '../org_ui.dart';
import '../utils/org_format.dart';
import '../widgets/circular_card.dart';
import '../widgets/luxe.dart';
import 'circular_compose_screen.dart';
import '../../l10n/l10n.dart';

enum _Filter { unread, all, open, urgent, closed }

/// Circulars from the State Committee. The State office writes them and
/// sees who has opened them; committee secretaries and members read them.
class CircularsScreen extends StatefulWidget {
  const CircularsScreen({super.key});

  @override
  State<CircularsScreen> createState() => _CircularsScreenState();
}

class _CircularsScreenState extends State<CircularsScreen> {
  _Filter? _filter;
  /// First day of the chosen month; null shows every month.
  DateTime? _month;
  final _search = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    if (OrgRepository.instance.isStateOffice(OrgSession.instance.memberId)) Backend.loadCircularDrafts();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// Subject, number or any word of the text.
  bool _matches(Circular c) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return c.title.toLowerCase().contains(q) ||
        c.refNo.toLowerCase().contains(q) ||
        c.body.toLowerCase().contains(q);
  }

  static String _label(_Filter f) => switch (f) {
        _Filter.unread => 'New',
        _Filter.all => 'All',
        _Filter.open => 'Current',
        _Filter.urgent => 'Urgent',
        _Filter.closed => 'Past',
      };

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final session = OrgSession.instance;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: ListenableBuilder(
        listenable: Listenable.merge([repo, session]),
        builder: (context, _) {
          final office = repo.isStateOffice(session.memberId);
          final myUnit = session.isSecretary && !office ? session.unitId : null;
          // State circulars only: every one for the State office, the ones
          // addressed to their own committee for everyone else.
          final all = repo
              .allCirculars()
              .where((c) => c.fromUnitId == repo.root.id && (office || c.targetIds.contains(session.unitId)))
              .toList();
          bool isNew(Circular c) => myUnit != null && c.targetIds.contains(myUnit) && !circularSeenBy(c, myUnit);
          final filters = office
              ? const [_Filter.all, _Filter.open, _Filter.urgent, _Filter.closed]
              : myUnit != null
                  ? const [_Filter.unread, _Filter.all, _Filter.urgent, _Filter.closed]
                  : const [_Filter.all, _Filter.open, _Filter.urgent];
          List<Circular> apply(_Filter f) => switch (f) {
                _Filter.unread => all.where(isNew).toList(),
                _Filter.all => all,
                _Filter.open => all.where(circularIsOpen).toList(),
                _Filter.urgent => all.where((c) => c.isUrgent).toList(),
                _Filter.closed => all.where((c) => !circularIsOpen(c)).toList(),
              };
          final filter = _filter ?? (all.any(isNew) ? _Filter.unread : _Filter.all);
          bool inMonth(Circular c) =>
              _month == null || (c.issuedAt.year == _month!.year && c.issuedAt.month == _month!.month);
          final shown = apply(filter).where(inMonth).where(_matches).toList();

          // Months that have circulars in the chosen list, newest first.
          final monthCounts = <DateTime, int>{};
          for (final c in apply(filter).where(_matches)) {
            final k = DateTime(c.issuedAt.year, c.issuedAt.month);
            monthCounts[k] = (monthCounts[k] ?? 0) + 1;
          }
          final months = {...monthCounts.keys, if (_month != null) _month!}.toList()
            ..sort((a, b) => b.compareTo(a));

          // Header numbers.
          final List<(String, String, IconData)> stats;
          if (office) {
            final thisYear = all.where((c) => c.issuedAt.year == DateTime.now().year).length;
            final current = all.where(circularIsOpen).toList();
            final sent = current.fold<int>(0, (s, c) => s + c.targetIds.length);
            final seen = current.fold<int>(0, (s, c) => s + circularTally(c).seen);
            stats = [
              ('$thisYear', 'Sent in ${DateTime.now().year}', Icons.outbox_rounded),
              (sent == 0 ? '–' : '${(seen * 100 / sent).round()}%', 'Opened', Icons.mark_email_read_rounded),
              (compactCount(sent - seen), 'Not opened yet', Icons.mark_email_unread_rounded),
            ];
          } else if (myUnit != null) {
            stats = [
              ('${all.where(isNew).length}', 'New', Icons.mark_email_unread_rounded),
              ('${all.where(circularIsOpen).length}', 'Current', Icons.schedule_rounded),
              ('${all.where((c) => c.isUrgent).length}', 'Urgent', Icons.bolt_rounded),
            ];
          } else {
            stats = [
              ('${all.length}', 'Circulars', Icons.mail_rounded),
              ('${all.where(circularIsOpen).length}', 'Current', Icons.schedule_rounded),
              ('${all.where((c) => c.isUrgent).length}', 'Urgent', Icons.bolt_rounded),
            ];
          }

          // Newest first: this year under month headings, earlier years
          // under one heading each (the archive).
          final rows = <Widget>[];
          final thisYear = DateTime.now().year;
          String? month;
          for (final c in shown) {
            final old = c.issuedAt.year < thisYear;
            final m = old
                ? '${c.issuedAt.year} · ${tr('Archive')} · ${shown.where((o) => o.issuedAt.year == c.issuedAt.year).length}'
                : '${monthShort(c.issuedAt)} ${c.issuedAt.year}';
            if (m != month) {
              month = m;
              rows.add(Padding(
                padding: const EdgeInsets.fromLTRB(4, 16, 4, 10),
                child: Row(
                  children: [
                    Container(width: 6, height: 6, decoration: const BoxDecoration(shape: BoxShape.circle, color: Lux.gold)),
                    const SizedBox(width: 8),
                    Text(
                      m.toUpperCase(),
                      style: const TextStyle(
                        color: Lux.goldDeep,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.4,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(child: Container(height: 1, color: Lux.hairline)),
                  ],
                ),
              ));
            }
            rows.add(Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: CircularCard(circular: c, viewingUnitId: myUnit ?? session.unitId),
            ));
          }

          return Scaffold(
            backgroundColor: OrgColors.background,
            body: ListView(
              padding: EdgeInsets.only(bottom: 130 + MediaQuery.paddingOf(context).bottom),
              children: [
                _Header(
                  office: office,
                  subtitle: office
                      ? 'From the State Committee to every secretary.'
                      : 'From the State Committee to ${session.unit.name}.',
                  stats: stats,
                ),
                if (office) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                    child: _WriteCard(onTap: () => openCircularCompose(context)),
                  ),
                  ValueListenableBuilder(
                    valueListenable: Backend.circularDrafts,
                    builder: (context, drafts, _) => drafts.isEmpty
                        ? const SizedBox.shrink()
                        : Padding(
                            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                            child: _DraftsCard(drafts: drafts),
                          ),
                  ),
                ],
                if (all.length > 3)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                    child: TextField(
                      controller: _search,
                      onChanged: (v) => setState(() => _query = v),
                      textInputAction: TextInputAction.search,
                      decoration: orgInput('Search by subject, number or text', icon: Icons.search_rounded).copyWith(
                        suffixIcon: _query.isEmpty
                            ? null
                            : IconButton(
                                tooltip: tr('Clear'),
                                onPressed: () => setState(() {
                                  _search.clear();
                                  _query = '';
                                }),
                                icon: const Icon(Icons.close_rounded, size: 18),
                              ),
                      ),
                    ),
                  ),
                const SizedBox(height: 14),
                SizedBox(
                  height: 38,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: filters.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (context, i) {
                      final f = filters[i];
                      final on = f == filter;
                      return GestureDetector(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() => _filter = f);
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          padding: const EdgeInsets.only(left: 14, right: 8),
                          decoration: BoxDecoration(
                            color: on ? null : Lux.paper,
                            gradient: on ? Lux.night : null,
                            borderRadius: BorderRadius.circular(19),
                            border: Border.all(color: on ? Lux.gold.withValues(alpha: 0.7) : Lux.hairline),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _label(f),
                                style: TextStyle(
                                  color: on ? Colors.white : OrgColors.text,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: on ? Lux.gold.withValues(alpha: 0.9) : Lux.crimson.withValues(alpha: 0.07),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  '${apply(f).where(inMonth).length}',
                                  style: TextStyle(
                                    color: on ? Lux.wine : Lux.crimson,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                if (months.length > 1 || _month != null)
                  _MonthStrip(
                    months: months,
                    counts: monthCounts,
                    total: monthCounts.values.fold(0, (a, b) => a + b),
                    selected: _month,
                    onSelect: (m) {
                      HapticFeedback.selectionClick();
                      setState(() => _month = m);
                    },
                  ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: shown.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.only(top: 40),
                          child: EmptyHint(
                            icon: filter == _Filter.unread ? Icons.mark_email_read_rounded : Icons.inbox_rounded,
                            message: _query.trim().isNotEmpty
                                ? 'No circular matches “${_query.trim()}”.'
                                : filter == _Filter.unread
                                ? 'All caught up. You have read every circular.'
                                : _month != null
                                ? 'No circulars in this month.'
                                : office && all.isEmpty
                                    ? 'No circulars yet. Write the first one above.'
                                    : 'Nothing in this list.',
                          ),
                        )
                      : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Month-wise filter: "All months", then each month that has circulars.
class _MonthStrip extends StatelessWidget {
  const _MonthStrip({
    required this.months,
    required this.counts,
    required this.total,
    required this.selected,
    required this.onSelect,
  });

  final List<DateTime> months;
  final Map<DateTime, int> counts;
  final int total;
  final DateTime? selected;
  final ValueChanged<DateTime?> onSelect;

  @override
  Widget build(BuildContext context) {
    final thisYear = DateTime.now().year;
    final items = <(DateTime?, String, int)>[
      (null, 'All months', total),
      for (final m in months)
        (m, m.year == thisYear ? monthShort(m) : '${monthShort(m)} ${m.year}', counts[m] ?? 0),
    ];
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: SizedBox(
        height: 34,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          itemCount: items.length,
          separatorBuilder: (_, __) => const SizedBox(width: 6),
          itemBuilder: (context, i) {
            final (m, label, n) = items[i];
            final on = m == selected;
            return GestureDetector(
              onTap: () => onSelect(m),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: on ? Lux.crimson.withValues(alpha: 0.09) : Colors.transparent,
                  borderRadius: BorderRadius.circular(17),
                  border: Border.all(color: on ? Lux.crimson.withValues(alpha: 0.55) : Lux.hairline),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (m == null) ...[
                      Icon(Icons.calendar_month_rounded, size: 15, color: on ? Lux.crimson : OrgColors.muted),
                      const SizedBox(width: 5),
                    ],
                    Text(
                      label,
                      style: TextStyle(
                        color: on ? Lux.crimson : OrgColors.text,
                        fontSize: 12.5,
                        fontWeight: on ? FontWeight.w800 : FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      '$n',
                      style: TextStyle(
                        color: on ? Lux.crimson : OrgColors.muted,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.office, required this.subtitle, required this.stats});

  final bool office;
  final String subtitle;
  final List<(String, String, IconData)> stats;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final canPop = Navigator.of(context).canPop();
    return LuxHeroBackdrop(
      image: 'assets/images/hero_flag.jpg.png',
      child: Padding(
        padding: EdgeInsets.fromLTRB(canPop ? 4 : 20, top + (canPop ? 2 : 14), 16, 22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (canPop)
              IconButton(
                tooltip: tr('Back'),
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
              ),
            Padding(
              padding: EdgeInsets.only(left: canPop ? 16 : 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: Lux.gold.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: Lux.gold.withValues(alpha: 0.6)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.workspace_premium_rounded, size: 12, color: Lux.goldLight),
                            const SizedBox(width: 5),
                            Text(
                              office ? 'STATE OFFICE' : 'KERALA STATE COMMITTEE',
                              style: const TextStyle(
                                color: Lux.goldLight,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text('Circulars', style: Lux.serif(size: 30, color: Colors.white, height: 1.1)),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    maxLines: 2,
                    style: TextStyle(color: Colors.white.withValues(alpha: 0.78), fontSize: 13.5, height: 1.35),
                  ),
                  const SizedBox(height: 16),
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final (i, (value, label, icon)) in stats.indexed) ...[
                          if (i > 0) const SizedBox(width: 8),
                          Expanded(child: _HeaderStat(value: value, label: label, icon: icon)),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One glass tile in the header; a share gets a small gold bar.
class _HeaderStat extends StatelessWidget {
  const _HeaderStat({required this.value, required this.label, required this.icon});

  final String value;
  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final share = value.endsWith('%') ? (int.tryParse(value.replaceAll('%', '')) ?? 0) / 100 : null;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Colors.white.withValues(alpha: 0.14), Colors.white.withValues(alpha: 0.04)],
        ),
        border: Border.all(color: Lux.gold.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: Lux.goldLight),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: Lux.serif(size: 24, color: Colors.white, height: 1),
            ),
          ),
          const SizedBox(height: 5),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: Colors.white.withValues(alpha: 0.72), fontSize: 11.5),
          ),
          if (share != null) ...[
            const Spacer(),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: share,
                minHeight: 4,
                backgroundColor: Colors.white.withValues(alpha: 0.15),
                valueColor: const AlwaysStoppedAnimation(Lux.goldLight),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// "Write a circular" for the State office.
class _WriteCard extends StatelessWidget {
  const _WriteCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final count = PartyStrength.belowState;
    return LuxCard(
      dark: true,
      radius: 24,
      padding: EdgeInsets.zero,
      onTap: () {
        HapticFeedback.lightImpact();
        onTap();
      },
      child: Stack(
        children: [
          Positioned(
            right: -20,
            bottom: -30,
            child: Opacity(
              opacity: 0.06,
              child: Image.asset('assets/images/cpim_emblem.png', width: 130, height: 130),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                const LuxMedallion(icon: Icons.history_edu_rounded, size: 52, onDark: true),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Write a circular', style: Lux.serif(size: 17, color: Colors.white)),
                      const SizedBox(height: 3),
                      Text(
                        'Reaches up to ${compactCount(count)} committee secretaries at once',
                        style: TextStyle(color: Colors.white.withValues(alpha: 0.72), fontSize: 12.5, height: 1.3),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  width: 34,
                  height: 34,
                  decoration: const BoxDecoration(shape: BoxShape.circle, gradient: Lux.foil),
                  child: const Icon(Icons.arrow_forward_rounded, color: Lux.wine, size: 19),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The State office's unsent circulars: carry on with one, or delete it.
class _DraftsCard extends StatelessWidget {
  const _DraftsCard({required this.drafts});

  final List<CircularDraft> drafts;

  Future<void> _delete(BuildContext context, CircularDraft d) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: OrgColors.background,
        title: const Text('Delete this draft?'),
        content: Text(d.title.isEmpty ? tr('Untitled draft') : d.title),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: FilledButton.styleFrom(backgroundColor: OrgColors.brandRed),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (yes != true || !context.mounted) return;
    try {
      await Backend.deleteCircularDraft(d.id);
      if (context.mounted) showOrgSnack(context, 'Draft deleted.');
    } on MemberActionError catch (e) {
      if (context.mounted) showOrgSnack(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 6, 6),
      decoration: BoxDecoration(
        color: Lux.paper,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Lux.gold.withValues(alpha: 0.5)),
        boxShadow: Lux.softShadow(),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.edit_document, size: 18, color: circularGold),
              const SizedBox(width: 8),
              Text(
                drafts.length == 1 ? '1 draft not sent yet' : '${drafts.length} drafts not sent yet',
                style: Lux.serif(size: 14.5),
              ),
            ],
          ),
          const SizedBox(height: 4),
          for (final d in drafts)
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => openCircularCompose(context, draft: d),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            d.title.isEmpty ? tr('Untitled draft') : d.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: d.title.isEmpty ? OrgColors.muted : OrgColors.text,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            [
                              if (d.updatedAt != null) '${formatDayMonth(d.updatedAt!)}, ${formatTime(d.updatedAt!)}',
                              if (d.updatedBy != null && repo.knowsMember(d.updatedBy!)) repo.member(d.updatedBy!).name,
                              if (d.attachments.isNotEmpty)
                                d.attachments.length == 1 ? '1 file' : '${d.attachments.length} files',
                            ].join(' · '),
                            style: const TextStyle(color: OrgColors.muted, fontSize: 11.5),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: tr('Delete draft'),
                      onPressed: () => _delete(context, d),
                      icon: const Icon(Icons.delete_outline_rounded, size: 20, color: OrgColors.muted),
                    ),
                    const Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
