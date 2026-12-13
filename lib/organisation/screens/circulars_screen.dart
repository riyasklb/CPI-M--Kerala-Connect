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

enum _Filter { all, open, urgent, closed }

/// Circulars from the State Committee. The State office writes and sends
/// them; committee secretaries and members read them.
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
          // State circulars only: every one for the State office, the ones
          // addressed to their own committee for everyone else.
          final all = repo
              .allCirculars()
              .where((c) => c.fromUnitId == repo.root.id && (office || c.targetIds.contains(session.unitId)))
              .toList();
          const filters = [_Filter.all, _Filter.open, _Filter.urgent, _Filter.closed];
          List<Circular> apply(_Filter f) => switch (f) {
                _Filter.all => all,
                _Filter.open => all.where(circularIsOpen).toList(),
                _Filter.urgent => all.where((c) => c.isUrgent).toList(),
                _Filter.closed => all.where((c) => !circularIsOpen(c)).toList(),
              };
          final filter = _filter ?? _Filter.all;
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
            stats = [
              ('$thisYear', 'Sent in ${DateTime.now().year}', Icons.outbox_rounded),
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
              child: CircularCard(circular: c, viewingUnitId: session.unitId),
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
                    itemCount: filters.length + (months.length > 1 || _month != null ? 1 : 0),
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (context, i) {
                      if (i == filters.length) {
                        return _MonthButton(
                          months: months,
                          counts: monthCounts,
                          total: monthCounts.values.fold(0, (a, b) => a + b),
                          selected: _month,
                          onSelect: (m) {
                            HapticFeedback.selectionClick();
                            setState(() => _month = m);
                          },
                        );
                      }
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
                            color: on ? OrgColors.brandRed : Colors.white,
                            borderRadius: BorderRadius.circular(19),
                            border: Border.all(color: on ? OrgColors.brandRed : OrgColors.line),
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
                                  color: on ? Colors.white : OrgColors.brandRed.withValues(alpha: 0.08),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  '${apply(f).where(inMonth).length}',
                                  style: TextStyle(
                                    color: OrgColors.brandRed,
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
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: shown.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.only(top: 40),
                          child: EmptyHint(
                            icon: Icons.inbox_rounded,
                            message: _query.trim().isNotEmpty
                                ? 'No circular matches “${_query.trim()}”.'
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

/// Month-wise filter as one chip: "All months" or the chosen month; tap
/// for the list of months that have circulars.
class _MonthButton extends StatelessWidget {
  const _MonthButton({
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

  String _label(DateTime m) =>
      m.year == DateTime.now().year ? monthShort(m) : '${monthShort(m)} ${m.year}';

  Future<void> _pick(BuildContext context) async {
    final items = <(DateTime?, String, int)>[
      (null, tr('All months'), total),
      for (final m in months) (m, _label(m), counts[m] ?? 0),
    ];
    final picked = await showModalBottomSheet<(DateTime?,)>(
      context: context,
      backgroundColor: OrgColors.background,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (sheet) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 10),
              const SheetHandle(),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 6),
                child: Text('Show month', style: Lux.serif(size: 18, weight: FontWeight.w700)),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  children: [
                    for (final (m, label, n) in items)
                      ListTile(
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        selected: m == selected,
                        selectedTileColor: OrgColors.brandRed.withValues(alpha: 0.07),
                        leading: Icon(m == null ? Icons.calendar_month_rounded : Icons.event_note_rounded,
                            color: m == selected ? OrgColors.brandRed : OrgColors.muted),
                        title: Text(label,
                            style: TextStyle(
                              color: m == selected ? OrgColors.brandRed : OrgColors.text,
                              fontWeight: m == selected ? FontWeight.w800 : FontWeight.w600,
                            )),
                        trailing: Text('$n',
                            style: const TextStyle(color: OrgColors.muted, fontWeight: FontWeight.w700)),
                        onTap: () => Navigator.of(sheet).pop((m,)),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (picked != null) onSelect(picked.$1);
  }

  @override
  Widget build(BuildContext context) {
    final on = selected != null;
    return GestureDetector(
      onTap: () => _pick(context),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.only(left: 12, right: 8),
        decoration: BoxDecoration(
          color: on ? OrgColors.brandRed.withValues(alpha: 0.08) : Colors.white,
          borderRadius: BorderRadius.circular(19),
          border: Border.all(color: on ? OrgColors.brandRed : OrgColors.line),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.calendar_month_rounded, size: 15, color: on ? OrgColors.brandRed : OrgColors.muted),
            const SizedBox(width: 5),
            Text(
              on ? _label(selected!) : 'All months',
              style: TextStyle(
                color: on ? OrgColors.brandRed : OrgColors.text,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
            Icon(Icons.expand_more_rounded, size: 18, color: on ? OrgColors.brandRed : OrgColors.muted),
          ],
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
    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: OrgColors.header,
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(28)),
        boxShadow: [
          BoxShadow(color: OrgColors.deepRed.withValues(alpha: 0.22), blurRadius: 22, offset: const Offset(0, 10)),
        ],
      ),
      child: Stack(
        children: [
          // The rally sketch, faint, bottom right (as on the other Party pages).
          Positioned(
            right: -10,
            bottom: 52,
            width: 220,
            child: Opacity(
              opacity: 0.5,
              child: Image.asset(
                'assets/images/home/rally_sketch.webp',
                color: const Color(0xFF7E0A10),
                colorBlendMode: BlendMode.multiply,
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(16, top + 8, 16, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (canPop) ...[
                      IconButton(
                        tooltip: tr('Back'),
                        onPressed: () => Navigator.of(context).maybePop(),
                        style: IconButton.styleFrom(backgroundColor: Colors.white.withValues(alpha: 0.14)),
                        icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            office ? 'STATE OFFICE' : 'KERALA STATE COMMITTEE',
                            style: const TextStyle(
                              color: Color(0xFFE9BE72),
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.4,
                            ),
                          ),
                          Text('Circulars', style: Lux.serif(size: 28, color: Colors.white, height: 1.15)),
                        ],
                      ),
                    ),
                  ],
                ),
                Padding(
                  padding: EdgeInsets.only(left: canPop ? 58 : 0, top: 2),
                  child: Text(
                    subtitle,
                    maxLines: 2,
                    style: TextStyle(color: Colors.white.withValues(alpha: 0.82), fontSize: 13, height: 1.35),
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
                  ),
                  child: IntrinsicHeight(
                    child: Row(
                      children: [
                        for (final (i, (value, label, icon)) in stats.indexed) ...[
                          if (i > 0) VerticalDivider(width: 1, color: Colors.white.withValues(alpha: 0.22)),
                          Expanded(child: _HeaderStat(value: value, label: label, icon: icon)),
                        ],
                      ],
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

/// One number in the header's summary strip.
class _HeaderStat extends StatelessWidget {
  const _HeaderStat({required this.value, required this.label, required this.icon});

  final String value;
  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: const Color(0xFFE9BE72)),
            const SizedBox(width: 5),
            Text(value, style: Lux.serif(size: 22, color: Colors.white, height: 1.1)),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          label,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 11.5, fontWeight: FontWeight.w600),
        ),
      ],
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
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: () {
          HapticFeedback.lightImpact();
          onTap();
        },
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: OrgColors.brandRed.withValues(alpha: 0.25)),
            boxShadow: [
              BoxShadow(color: OrgColors.deepRed.withValues(alpha: 0.08), blurRadius: 18, offset: const Offset(0, 8)),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: const BoxDecoration(shape: BoxShape.circle, gradient: OrgColors.header),
                child: const Icon(Icons.edit_note_rounded, color: Colors.white, size: 26),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Write a circular', style: Lux.serif(size: 18, weight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(
                      'Reaches up to ${compactCount(count)} committee secretaries at once',
                      style: const TextStyle(color: OrgColors.muted, fontSize: 12.5, height: 1.3),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 36,
                height: 36,
                decoration: const BoxDecoration(shape: BoxShape.circle, color: OrgColors.brandRed),
                child: const Icon(Icons.arrow_forward_rounded, color: Colors.white, size: 19),
              ),
            ],
          ),
        ),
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
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: OrgColors.line),
        boxShadow: Lux.softShadow(),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.edit_document, size: 18, color: OrgColors.warning),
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
                    Container(
                      width: 36,
                      height: 36,
                      margin: const EdgeInsets.only(right: 10),
                      decoration: BoxDecoration(
                        color: OrgColors.warning.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.description_outlined, size: 18, color: OrgColors.warning),
                    ),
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
