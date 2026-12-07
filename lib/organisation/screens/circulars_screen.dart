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
          final shown = apply(filter).where(_matches).toList();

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
              ('${all.where(isNew).length}', 'New', Icons.fiber_new_rounded),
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
                padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
                child: Text(
                  m.toUpperCase(),
                  style: const TextStyle(
                    color: OrgColors.muted,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1,
                  ),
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
                      ? 'From the State Committee to every committee secretary.'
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
                                  color: on ? Colors.white.withValues(alpha: 0.22) : OrgColors.brandRed.withValues(alpha: 0.08),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  '${apply(f).length}',
                                  style: TextStyle(
                                    color: on ? Colors.white : OrgColors.brandRed,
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
                            icon: filter == _Filter.unread ? Icons.mark_email_read_rounded : Icons.inbox_rounded,
                            message: _query.trim().isNotEmpty
                                ? 'No circular matches “${_query.trim()}”.'
                                : filter == _Filter.unread
                                ? 'All caught up. You have read every circular.'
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
      clipBehavior: Clip.antiAlias,
      decoration: const BoxDecoration(
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(30)),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF5D0000), Color(0xFF8E0606), Color(0xFFB80A0A)],
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            right: -40,
            top: top + 10,
            child: Opacity(
              opacity: 0.10,
              child: Image.asset('assets/images/cpim_emblem.png', width: 210),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(canPop ? 4 : 20, top + (canPop ? 2 : 16), 16, 20),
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
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
                        ),
                        child: Text(
                          office ? 'STATE OFFICE' : 'KERALA STATE COMMITTEE',
                          style: const TextStyle(
                            color: Color(0xFFFFD27A),
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'Circulars',
                        style: TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 2),
                      Text(subtitle, style: const TextStyle(color: Colors.white70, fontSize: 13.5, height: 1.35)),
                      const SizedBox(height: 16),
                      IntrinsicHeight(
                        child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final (i, (value, label, icon)) in stats.indexed) ...[
                            if (i > 0) const SizedBox(width: 8),
                            Expanded(
                              child: Container(
                                padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Icon(icon, size: 18, color: const Color(0xFFFFD27A)),
                                    const SizedBox(height: 8),
                                    FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        value,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 24,
                                          fontWeight: FontWeight.w800,
                                          height: 1,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(color: Colors.white70, fontSize: 11.5),
                                    ),
                                    // A share gets a small bar to read at a glance.
                                    if (value.endsWith('%')) ...[
                                      const SizedBox(height: 6),
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(3),
                                        child: LinearProgressIndicator(
                                          value: (int.tryParse(value.replaceAll('%', '')) ?? 0) / 100,
                                          minHeight: 4,
                                          backgroundColor: Colors.white.withValues(alpha: 0.18),
                                          valueColor: const AlwaysStoppedAnimation(Color(0xFFFFD27A)),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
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
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(color: OrgColors.brandRed.withValues(alpha: 0.25), blurRadius: 18, offset: const Offset(0, 8)),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            HapticFeedback.lightImpact();
            onTap();
          },
          child: Ink(
            padding: const EdgeInsets.all(16),
            decoration: const BoxDecoration(
              gradient: LinearGradient(colors: [Color(0xFFD41616), Color(0xFFA80A0A)]),
            ),
            child: Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withValues(alpha: 0.18),
                  ),
                  child: const Icon(Icons.edit_note_rounded, color: Colors.white, size: 26),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Write a circular',
                        style: TextStyle(color: Colors.white, fontSize: 16.5, fontWeight: FontWeight.w800),
                      ),
                      Text(
                        'Reaches up to ${compactCount(count)} committee secretaries at once',
                        style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.arrow_forward_rounded, color: Colors.white),
              ],
            ),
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
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: circularGold.withValues(alpha: 0.4)),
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
                style: const TextStyle(color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w800),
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
