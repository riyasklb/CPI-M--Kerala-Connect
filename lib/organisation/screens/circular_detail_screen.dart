import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../../backend/backend.dart';
import '../data/org_models.dart';
import '../data/org_repository.dart';
import '../data/org_session.dart';
import '../org_routes.dart';
import '../org_ui.dart';
import '../utils/org_format.dart';
import '../widgets/circular_card.dart';
import '../widgets/circular_extras.dart';
import '../widgets/kerala_reading_map.dart';
import '../widgets/member_sheet.dart';
import 'circular_compose_screen.dart';
import '../../l10n/l10n.dart';

/// One circular: the letter itself, which committees have seen it (for the
/// State office), and its full history: every edit and every opening.
/// Circulars go one way; opening one marks it seen for the reader's
/// committee.
class CircularDetailScreen extends StatefulWidget {
  const CircularDetailScreen({super.key, required this.circularId, this.viewingUnitId, this.startOnSeenBy = false});

  final String circularId;
  final String? viewingUnitId;

  /// Open on "Seen by" (State office) rather than the letter.
  final bool startOnSeenBy;

  @override
  State<CircularDetailScreen> createState() => _CircularDetailScreenState();
}

class _CircularDetailScreenState extends State<CircularDetailScreen> with SingleTickerProviderStateMixin {
  late Future<(List<CircularVersion>, List<CircularEvent>)> _history;
  TabController? _tabs;
  int _seenVersion = 0;

  @override
  void initState() {
    super.initState();
    _history = Backend.loadCircularHistory(widget.circularId);
    // Opening it counts as read for the secretary's committee.
    final repo = OrgRepository.instance;
    final c = repo.circular(widget.circularId);
    final mine = circularMyUnit(c);
    if (mine != null && !c.responseOf(mine).isRead) {
      Backend.markCircularRead(widget.circularId).then((_) => _reloadHistory());
    }
    _seenVersion = c.version;
  }

  @override
  void dispose() {
    _tabs?.dispose();
    super.dispose();
  }

  void _reloadHistory() {
    if (!mounted) return;
    setState(() => _history = Backend.loadCircularHistory(widget.circularId));
  }

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    return ListenableBuilder(
      listenable: repo,
      builder: (context, _) {
        final c = repo.circular(widget.circularId);
        if (c.version != _seenVersion) {
          _seenVersion = c.version;
          WidgetsBinding.instance.addPostFrameCallback((_) => _reloadHistory());
        }
        final session = OrgSession.instance;
        final office = repo.isStateOffice(session.memberId);
        final showSeen = office || c.fromUnitId == session.unitId;
        final tabNames = ['Circular', if (showSeen) 'Seen by', 'History'];
        if (_tabs?.length != tabNames.length) {
          _tabs?.dispose();
          _tabs = TabController(
            length: tabNames.length,
            vsync: this,
            initialIndex: widget.startOnSeenBy && showSeen ? 1 : 0,
          );
        }
        final canEdit = office && c.fromUnitId == repo.root.id;
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle.light,
          child: Scaffold(
            backgroundColor: OrgColors.background,
            body: Column(
              children: [
                _Header(circular: c, canEdit: canEdit),
                TabBar(
                  controller: _tabs,
                  labelColor: OrgColors.brandRed,
                  unselectedLabelColor: OrgColors.muted,
                  indicator: BoxDecoration(
                    color: OrgColors.brandRed.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  indicatorSize: TabBarIndicatorSize.tab,
                  splashBorderRadius: BorderRadius.circular(20),
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 2),
                  dividerColor: Colors.transparent,
                  labelStyle: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                  unselectedLabelStyle: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                  tabs: [for (final t in tabNames) Tab(text: tr(t), height: 38)],
                ),
                Expanded(
                  child: TabBarView(
                    controller: _tabs,
                    children: [
                      _LetterTab(
                        circular: c,
                        onShowHistory: () => _tabs?.animateTo(tabNames.length - 1),
                        history: _history,
                      ),
                      if (showSeen) _SeenTab(circular: c, units: c.targetIds),
                      _HistoryTab(circular: c, history: _history),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

// ------------------------------------------------------------------- header

class _Header extends StatelessWidget {
  const _Header({required this.circular, required this.canEdit});

  final Circular circular;
  final bool canEdit;

  @override
  Widget build(BuildContext context) {
    final c = circular;
    final top = MediaQuery.paddingOf(context).top;
    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(28)),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: c.isUrgent
              ? const [Color(0xFF7A0000), Color(0xFFB80A0A), Color(0xFFD41616)]
              : const [Color(0xFF5D0000), Color(0xFF8E0606), Color(0xFFB80A0A)],
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            right: -30,
            bottom: -40,
            child: Icon(circularCategoryIcon(c.category), size: 170, color: Colors.white.withValues(alpha: 0.07)),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(4, top + 2, 12, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    IconButton(
                      tooltip: tr('Back'),
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
                    ),
                    const Spacer(),
                    Builder(
                      builder: (context) => IconButton(
                        tooltip: tr('Share'),
                        onPressed: () => shareCircular(context, c),
                        icon: const Icon(Icons.ios_share_rounded, color: Colors.white),
                      ),
                    ),
                    if (canEdit)
                      TextButton.icon(
                        onPressed: () => openCircularCompose(context, editing: c),
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.white,
                          backgroundColor: Colors.white.withValues(alpha: 0.14),
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                        ),
                        icon: const Icon(Icons.edit_rounded, size: 17),
                        label: const Text('Edit', style: TextStyle(fontWeight: FontWeight.w700)),
                      ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 16, right: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          CircularCategoryChip(category: c.category, onDark: true),
                          if (c.isSample) const SamplePill(onDark: true),
                          if (c.isUrgent) const UrgentPill(onDark: true),
                          if (c.refNo.isNotEmpty)
                            Text(
                              c.refNo,
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.4,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        c.title,
                        style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800, height: 1.2),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 14,
                        runSpacing: 6,
                        children: [
                          _HeaderFact(icon: Icons.outbox_rounded, text: 'Issued ${formatDate(c.issuedAt)}'),
                          _HeaderFact(
                            icon: Icons.schedule_rounded,
                            text: 'Due by ${formatDate(c.dueBy)}',
                          ),
                          if (c.isEdited)
                            _HeaderFact(icon: Icons.history_edu_rounded, text: 'Version ${c.version}'),
                        ],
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

class _HeaderFact extends StatelessWidget {
  const _HeaderFact({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final color = Colors.white.withValues(alpha: 0.85);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: color),
        const SizedBox(width: 5),
        Text(text, style: TextStyle(color: color, fontSize: 12.5, fontWeight: FontWeight.w600)),
      ],
    );
  }
}

// ------------------------------------------------------------------- letter

/// The circular laid out as the party's official letter.
class _LetterTab extends StatelessWidget {
  const _LetterTab({required this.circular, required this.onShowHistory, required this.history});

  final Circular circular;
  final VoidCallback onShowHistory;
  final Future<(List<CircularVersion>, List<CircularEvent>)> history;

  /// "All District Committee, Area Committee and Branch secretaries".
  String _addressee(OrgRepository repo) {
    final levels = <OrgLevel>{
      for (final u in circular.targetIds)
        if (repo.hasUnit(u)) repo.unit(u).level,
    }.toList()
      ..sort((a, b) => a.index.compareTo(b.index));
    if (levels.isEmpty) return '';
    String join(List<String> xs) =>
        xs.length == 1 ? xs.first : '${xs.sublist(0, xs.length - 1).join(', ')} and ${xs.last}';
    final committees = [for (final l in levels) if (l != OrgLevel.branch) l.short];
    final parts = [
      if (committees.isNotEmpty) '${join(committees)} committees',
      if (levels.contains(OrgLevel.branch)) 'branches',
    ];
    return 'The secretaries of all ${parts.join(' and ')}';
  }

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final c = circular;
    final from = repo.hasUnit(c.fromUnitId) ? repo.unit(c.fromUnitId) : repo.root;
    final isState = from.id == repo.root.id;
    final signerId = c.createdBy ?? repo.secretaryOf(from.id)?.id;
    // Someone outside the viewer's area is signed by office, not by name.
    final signer = signerId != null && repo.knowsMember(signerId) ? repo.member(signerId) : null;
    final signerSeat = signer == null
        ? null
        : from.seats.where((s) => s.memberId == signer.id).firstOrNull;
    return ListView(
      padding: EdgeInsets.fromLTRB(16, 14, 16, 32 + MediaQuery.paddingOf(context).bottom),
      children: [
        if (c.isSample)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFF3EEEE),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFD9CFCF)),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.science_outlined, size: 20, color: Color(0xFF6B5E5E)),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Sample circular, made up to show how the app works. It is not a directive '
                    'of the State Committee and was not issued or signed by anyone.',
                    style: TextStyle(color: Color(0xFF4A3F3F), fontSize: 12.5, height: 1.4, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        if (c.isEdited)
          FutureBuilder(
            future: history,
            builder: (context, snap) {
              final note = snap.data?.$2
                  .where((e) => e.kind == CircularEventKind.edited)
                  .firstOrNull
                  ?.note
                  .replaceFirst(RegExp(r'^Version \d+: '), '');
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Material(
                  color: circularGold.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: onShowHistory,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          const Icon(Icons.history_edu_rounded, color: circularGold),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Updated${c.updatedAt == null ? '' : ' on ${formatDayMonth(c.updatedAt!)}'} · version ${c.version}',
                                  style: const TextStyle(color: OrgColors.text, fontSize: 13, fontWeight: FontWeight.w700),
                                ),
                                if (note != null && note.isNotEmpty)
                                  Text(note, style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
                              ],
                            ),
                          ),
                          const Text(
                            'History',
                            style: TextStyle(color: circularGold, fontSize: 12.5, fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: OrgColors.line.withValues(alpha: 0.8)),
            boxShadow: [
              BoxShadow(color: OrgColors.deepRed.withValues(alpha: 0.06), blurRadius: 18, offset: const Offset(0, 8)),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Letterhead.
              Container(
                padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
                decoration: const BoxDecoration(
                  border: Border(bottom: BorderSide(color: OrgColors.brandRed, width: 2.5)),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 50,
                      height: 50,
                      padding: const EdgeInsets.all(9),
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(colors: [Color(0xFFD01414), Color(0xFF8E0606)]),
                      ),
                      child: Image.asset('assets/images/cpim_emblem.png', fit: BoxFit.contain),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Communist Party of India (Marxist)',
                            style: TextStyle(color: OrgColors.brandRed, fontSize: 14.5, fontWeight: FontWeight.w800),
                          ),
                          Text(
                            isState ? 'Kerala State Committee' : from.name,
                            style: const TextStyle(color: OrgColors.text, fontSize: 13, fontWeight: FontWeight.w700),
                          ),
                          if (from.office.address.isNotEmpty || isState)
                            Text(
                              from.office.name.isNotEmpty ? from.office.name : 'AKG Centre, Thiruvananthapuram',
                              style: const TextStyle(color: OrgColors.muted, fontSize: 11.5),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (c.refNo.isNotEmpty)
                          Text(
                            'No. ${c.refNo}',
                            style: const TextStyle(color: OrgColors.text, fontSize: 12.5, fontWeight: FontWeight.w700),
                          ),
                        const Spacer(),
                        Text(formatDate(c.issuedAt), style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'To: ${_addressee(repo)}',
                      style: const TextStyle(color: OrgColors.text, fontSize: 13, height: 1.4),
                    ),
                    const SizedBox(height: 12),
                    Text.rich(
                      TextSpan(
                        children: [
                          const TextSpan(text: 'Sub: ', style: TextStyle(fontWeight: FontWeight.w800)),
                          TextSpan(
                            text: c.title,
                            style: const TextStyle(fontWeight: FontWeight.w800, decoration: TextDecoration.underline),
                          ),
                        ],
                      ),
                      style: const TextStyle(color: OrgColors.text, fontSize: 14.5, height: 1.4),
                    ),
                    const SizedBox(height: 14),
                    const Text('Comrades,', style: TextStyle(color: OrgColors.text, fontSize: 14.5)),
                    const SizedBox(height: 8),
                    SelectableText(
                      c.body,
                      style: const TextStyle(color: OrgColors.text, fontSize: 14.5, height: 1.65),
                    ),
                    if (c.attachments.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      Text(
                        c.attachments.length == 1 ? 'Attachment' : 'Attachments (${c.attachments.length})',
                        style: const TextStyle(color: OrgColors.text, fontSize: 13, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 8),
                      for (final a in c.attachments)
                        AttachmentTile(attachment: a, onTap: () => openCircularAttachment(context, a)),
                    ],
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: OrgColors.brandRed.withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.event_rounded, size: 18, color: OrgColors.brandRed),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'To be carried out by ${formatDate(c.dueBy)}.',
                              style: const TextStyle(color: OrgColors.text, fontSize: 13, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    if (c.isSample)
                      const Text(
                        'Sample – not signed',
                        style: TextStyle(color: OrgColors.muted, fontSize: 13, fontStyle: FontStyle.italic),
                      )
                    else ...[
                    const Text('With comradely greetings,', style: TextStyle(color: OrgColors.muted, fontSize: 13)),
                    const SizedBox(height: 6),
                    if (signer != null) ...[
                      Text(signer.name, style: const TextStyle(color: OrgColors.text, fontSize: 15, fontWeight: FontWeight.w800)),
                      Text(
                        signerSeat == null
                            ? from.name
                            : '${signerSeat.role.labelAt(from.level)}, ${isState ? 'Kerala State Committee' : from.name}',
                        style: const TextStyle(color: OrgColors.muted, fontSize: 12.5),
                      ),
                    ] else ...[
                      Text(
                        isState ? 'State Secretary' : 'Secretary',
                        style: const TextStyle(color: OrgColors.text, fontSize: 15, fontWeight: FontWeight.w800),
                      ),
                      Text(
                        isState ? 'Kerala State Committee' : from.name,
                        style: const TextStyle(color: OrgColors.muted, fontSize: 12.5),
                      ),
                    ],
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ------------------------------------------------------------------ seen by

enum _SeenFilter { all, seen, unseen }

/// For the State office: which committees' secretaries have opened it.
class _SeenTab extends StatefulWidget {
  const _SeenTab({required this.circular, required this.units});

  final Circular circular;
  final List<String> units;

  @override
  State<_SeenTab> createState() => _SeenTabState();
}

class _SeenTabState extends State<_SeenTab> {
  _SeenFilter _filter = _SeenFilter.all;
  String _query = '';

  /// A district picked on the map: only its committees are listed.
  String? _district;

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final c = widget.circular;
    final units = [for (final id in widget.units) if (repo.hasUnit(id)) repo.unit(id)];
    final t = circularTally(c, units: widget.units);
    final pct = t.total == 0 ? 0 : (t.seen * 100 / t.total).round();
    final levels = <OrgLevel>{for (final u in units) u.level}.toList()..sort((a, b) => a.index.compareTo(b.index));
    bool matches(OrgUnit u) {
      final seen = circularSeenBy(c, u.id);
      final ok = switch (_filter) {
        _SeenFilter.all => true,
        _SeenFilter.seen => seen,
        _SeenFilter.unseen => !seen,
      };
      final q = _query.trim().toLowerCase();
      final inDistrict = _district == null || repo.isWithin(u.id, _district!);
      return ok && inDistrict && (q.isEmpty || u.name.toLowerCase().contains(q) || u.place.toLowerCase().contains(q));
    }
    final readings = districtReadings(only: c);
    final hasMap = readings.values.any((r) => r.total > 0);

    // Not seen first, so the office knows whom to call.
    final shown = units.where(matches).toList()
      ..sort((a, b) {
        final bySeen = (circularSeenBy(c, a.id) ? 1 : 0).compareTo(circularSeenBy(c, b.id) ? 1 : 0);
        if (bySeen != 0) return bySeen;
        final byLevel = a.level.index.compareTo(b.level.index);
        return byLevel != 0 ? byLevel : a.name.compareTo(b.name);
      });

    return ListView(
      padding: EdgeInsets.fromLTRB(16, 14, 16, 32 + MediaQuery.paddingOf(context).bottom),
      children: [
        if (hasMap) ...[
          KeralaReadingMap(
            readings: readings,
            title: 'Where it has been opened',
            subtitle: 'Committees in each district that opened this circular',
            selected: _district,
            onSelect: (id) => setState(() => _district = id),
          ),
          const SizedBox(height: 14),
        ],
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: OrgColors.line.withValues(alpha: 0.8)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '$pct%',
                    style: const TextStyle(color: Color(0xFF1E8E4E), fontSize: 34, fontWeight: FontWeight.w800, height: 1),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 3),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${t.seen} of ${t.total} have opened it',
                            style: const TextStyle(color: OrgColors.text, fontSize: 13.5, fontWeight: FontWeight.w700),
                          ),
                          Text(
                            'Delivered to ${t.total} committees in the app',
                            style: const TextStyle(color: OrgColors.muted, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              DeliveryBar(circular: c, units: widget.units, height: 12),
              const SizedBox(height: 10),
              Wrap(
                spacing: 12,
                runSpacing: 6,
                children: [
                  for (final (i, (label, color)) in deliveryLegend.indexed)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          '${tr(label)} ${[t.seen, t.unseen][i]}',
                          style: const TextStyle(color: OrgColors.muted, fontSize: 12),
                        ),
                      ],
                    ),
                ],
              ),
              if (levels.length > 1) ...[
                const SizedBox(height: 14),
                const Divider(height: 1, color: OrgColors.line),
                const SizedBox(height: 10),
                for (final l in levels)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Builder(builder: (context) {
                      final ids = [for (final u in units) if (u.level == l) u.id];
                      final lt = circularTally(c, units: ids);
                      return Row(
                        children: [
                          SizedBox(
                            width: 118,
                            child: Text(
                              l.plural,
                              style: const TextStyle(color: OrgColors.text, fontSize: 12.5, fontWeight: FontWeight.w600),
                            ),
                          ),
                          Expanded(child: DeliveryBar(circular: c, units: ids, height: 7)),
                          SizedBox(
                            width: 52,
                            child: Text(
                              '${lt.seen}/${lt.total}',
                              textAlign: TextAlign.end,
                              style: const TextStyle(color: OrgColors.muted, fontSize: 12, fontWeight: FontWeight.w700),
                            ),
                          ),
                        ],
                      );
                    }),
                  ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        TextField(
          onChanged: (v) => setState(() => _query = v),
          decoration: orgInput('Find a committee', icon: Icons.search_rounded),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final f in _SeenFilter.values)
              ChoiceChip(
                label: Text(switch (f) {
                  _SeenFilter.all => 'All ${units.length}',
                  _SeenFilter.seen => 'Seen ${t.seen}',
                  _SeenFilter.unseen => 'Not seen yet ${t.unseen}',
                }),
                selected: _filter == f,
                showCheckmark: false,
                onSelected: (_) => setState(() => _filter = f),
                backgroundColor: Colors.white,
                selectedColor: OrgColors.brandRed,
                side: BorderSide(color: _filter == f ? OrgColors.brandRed : OrgColors.line),
                labelStyle: TextStyle(
                  color: _filter == f ? Colors.white : OrgColors.text,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (_district != null && repo.hasUnit(_district!))
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Align(
              alignment: Alignment.centerLeft,
              child: InputChip(
                avatar: const Icon(Icons.place_rounded, size: 16, color: OrgColors.brandRed),
                label: Text(
                  tr('Only ${repo.unit(_district!).place}'),
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
                ),
                onDeleted: () => setState(() => _district = null),
                backgroundColor: OrgColors.brandRed.withValues(alpha: 0.07),
                side: BorderSide(color: OrgColors.brandRed.withValues(alpha: 0.3)),
              ),
            ),
          ),
        if (shown.isEmpty)
          const EmptyHint(icon: Icons.search_off_rounded, message: 'No committees in this list.')
        else
          for (final u in shown)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _SeenRow(circular: c, unit: u),
            ),
      ],
    );
  }
}

class _SeenRow extends StatelessWidget {
  const _SeenRow({required this.circular, required this.unit});

  final Circular circular;
  final OrgUnit unit;

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final r = circular.responseOf(unit.id);
    final seen = circularSeenBy(circular, unit.id);
    final opened = r.readAt ?? r.at;
    final secretary = repo.secretaryOf(unit.id);
    return OrgCard(
      onTap: OrgSession.instance.canSee(unit.id) ? () => openCommittee(context, unit.id) : null,
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
      child: Row(
        children: [
          if (secretary != null)
            InitialsAvatar(member: secretary, size: 40)
          else
            LevelBadge(level: unit.level),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(unit.name, style: const TextStyle(color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w700)),
                Text(
                  [
                    if (secretary != null) secretary.name,
                    if (seen && opened != null) 'Opened ${formatDayMonth(opened)}, ${formatTime(opened)}',
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: OrgColors.muted, fontSize: 12),
                ),
                const SizedBox(height: 6),
                SeenPill(seen: seen),
              ],
            ),
          ),
          if (secretary != null && secretary.localPhone.isNotEmpty && secretary.id != OrgSession.instance.memberId)
            IconButton(
              tooltip: tr('Call the secretary'),
              onPressed: () => contactMember(context, secretary, ContactMethod.call),
              style: IconButton.styleFrom(backgroundColor: OrgColors.brandRed.withValues(alpha: 0.08)),
              icon: const Icon(Icons.call_rounded, color: OrgColors.brandRed, size: 19),
            ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ history

enum _HistoryFilter { all, changes, opened }

class _HistoryTab extends StatefulWidget {
  const _HistoryTab({required this.circular, required this.history});

  final Circular circular;
  final Future<(List<CircularVersion>, List<CircularEvent>)> history;

  @override
  State<_HistoryTab> createState() => _HistoryTabState();
}

class _HistoryTabState extends State<_HistoryTab> {
  _HistoryFilter _filter = _HistoryFilter.all;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder(
      future: widget.history,
      builder: (context, snap) {
        if (snap.hasError) {
          return const Padding(
            padding: EdgeInsets.all(24),
            child: EmptyHint(icon: Icons.cloud_off_rounded, message: 'Could not load the history. Check your connection.'),
          );
        }
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator(color: OrgColors.brandRed, strokeWidth: 2.5));
        }
        final (versions, allEvents) = snap.data!;
        // Older circulars took replies; those entries are no longer shown.
        final events = allEvents
            .where((e) => e.kind == CircularEventKind.issued ||
                e.kind == CircularEventKind.edited ||
                e.kind == CircularEventKind.read)
            .toList();
        // The n-th edit (oldest first) replaced the n-th stored version.
        final edits = events.where((e) => e.kind == CircularEventKind.edited).toList().reversed.toList();
        CircularVersion? replacedBy(CircularEvent e) {
          final i = edits.indexOf(e);
          return i >= 0 && i < versions.length ? versions[i] : null;
        }

        final shown = events.where((e) => switch (_filter) {
              _HistoryFilter.all => true,
              _HistoryFilter.changes => e.kind == CircularEventKind.issued || e.kind == CircularEventKind.edited,
              _HistoryFilter.opened => e.kind == CircularEventKind.read,
            }).toList();
        int count(_HistoryFilter f) => events
            .where((e) => switch (f) {
                  _HistoryFilter.all => true,
                  _HistoryFilter.changes => e.kind == CircularEventKind.issued || e.kind == CircularEventKind.edited,
                  _HistoryFilter.opened => e.kind == CircularEventKind.read,
                })
            .length;

        return ListView(
          padding: EdgeInsets.fromLTRB(16, 14, 16, 32 + MediaQuery.paddingOf(context).bottom),
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final f in _HistoryFilter.values)
                  ChoiceChip(
                    label: Text('${switch (f) {
                      _HistoryFilter.all => tr('Everything'),
                      _HistoryFilter.changes => tr('Issued & edits'),
                      _HistoryFilter.opened => tr('Opened'),
                    }} ${count(f)}'),
                    selected: _filter == f,
                    showCheckmark: false,
                    onSelected: (_) => setState(() => _filter = f),
                    backgroundColor: Colors.white,
                    selectedColor: OrgColors.brandRed,
                    side: BorderSide(color: _filter == f ? OrgColors.brandRed : OrgColors.line),
                    labelStyle: TextStyle(
                      color: _filter == f ? Colors.white : OrgColors.text,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            if (shown.isEmpty)
              const EmptyHint(icon: Icons.history_rounded, message: 'Nothing here yet.')
            else
              for (final (i, e) in shown.indexed)
                _TimelineRow(
                  event: e,
                  first: i == 0,
                  last: i == shown.length - 1,
                  replaced: e.kind == CircularEventKind.edited ? replacedBy(e) : null,
                  hideNames: widget.circular.isSample,
                ),
          ],
        );
      },
    );
  }
}

class _TimelineRow extends StatefulWidget {
  const _TimelineRow({
    required this.event,
    required this.first,
    required this.last,
    this.replaced,
    this.hideNames = false,
  });

  /// Sample circulars: no person is named as having done anything.
  final bool hideNames;

  final CircularEvent event;
  final bool first;
  final bool last;

  /// For an edit: the text it replaced.
  final CircularVersion? replaced;

  @override
  State<_TimelineRow> createState() => _TimelineRowState();
}

class _TimelineRowState extends State<_TimelineRow> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final e = widget.event;
    final unit = e.unitId != null && repo.hasUnit(e.unitId!) ? repo.unit(e.unitId!).name : null;
    // Someone outside the viewer's area shows by office, not by name.
    final who = widget.hideNames
        ? null
        : e.memberId != null && repo.knowsMember(e.memberId!)
        ? repo.member(e.memberId!).name
        : e.kind == CircularEventKind.issued || e.kind == CircularEventKind.edited
            ? 'State office'
            : null;
    final (icon, color, title) = switch (e.kind) {
      CircularEventKind.issued => (Icons.send_rounded, OrgColors.brandRed, 'Issued to ${e.note}'),
      CircularEventKind.edited => (Icons.edit_rounded, circularGold, e.note.replaceFirst(RegExp(r':.*$'), '') == e.note
          ? 'Edited'
          : 'Edited: ${e.note.replaceFirst(RegExp(r'^Version \d+: '), '')}'),
      CircularEventKind.read => (Icons.drafts_outlined, const Color(0xFF8A7F7F), '${unit ?? 'A committee'} opened it'),
      CircularEventKind.acknowledged => (Icons.done_all_rounded, const Color(0xFF2563A8), '${unit ?? 'A committee'} acknowledged'),
      CircularEventKind.actedOn => (Icons.task_alt_rounded, const Color(0xFF1E8E4E), '${unit ?? 'A committee'} acted on it'),
      CircularEventKind.reopened => (Icons.undo_rounded, OrgColors.warning, '${unit ?? 'A committee'} withdrew its reply'),
    };
    final version = e.kind == CircularEventKind.edited ? RegExp(r'^Version (\d+)').firstMatch(e.note)?.group(1) : null;
    final showNote = e.note.isNotEmpty &&
        (e.kind == CircularEventKind.acknowledged ||
            e.kind == CircularEventKind.actedOn ||
            e.kind == CircularEventKind.reopened);
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 36,
            child: Column(
              children: [
                Container(width: 2, height: 10, color: widget.first ? Colors.transparent : OrgColors.line),
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: color.withValues(alpha: 0.12),
                    border: Border.all(color: color.withValues(alpha: 0.4)),
                  ),
                  child: Icon(icon, size: 15, color: color),
                ),
                Expanded(
                  child: Container(width: 2, color: widget.last ? Colors.transparent : OrgColors.line),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 12, bottom: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(color: OrgColors.text, fontSize: 13.5, fontWeight: FontWeight.w700, height: 1.3)),
                  const SizedBox(height: 2),
                  Text(
                    [
                      '${formatDayMonth(e.at)}, ${formatTime(e.at)}',
                      if (who != null) who,
                      if (version != null) 'now version $version',
                    ].join(' · '),
                    style: const TextStyle(color: OrgColors.muted, fontSize: 12),
                  ),
                  if (showNote) ...[
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: OrgColors.line),
                      ),
                      child: Text('“${e.note}”', style: const TextStyle(color: OrgColors.text, fontSize: 12.5, height: 1.4)),
                    ),
                  ],
                  if (widget.replaced != null) ...[
                    const SizedBox(height: 6),
                    GestureDetector(
                      onTap: () => setState(() => _open = !_open),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _open ? 'Hide version ${widget.replaced!.version}' : 'Show version ${widget.replaced!.version}',
                            style: const TextStyle(color: circularGold, fontSize: 12.5, fontWeight: FontWeight.w700),
                          ),
                          Icon(_open ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: circularGold, size: 18),
                        ],
                      ),
                    ),
                    AnimatedSize(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOut,
                      alignment: Alignment.topCenter,
                      child: !_open
                          ? const SizedBox(width: double.infinity)
                          : Container(
                              width: double.infinity,
                              margin: const EdgeInsets.only(top: 8),
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: circularGold.withValues(alpha: 0.06),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: circularGold.withValues(alpha: 0.3)),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    widget.replaced!.title,
                                    style: const TextStyle(color: OrgColors.text, fontSize: 13.5, fontWeight: FontWeight.w800),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${widget.replaced!.category.label} · reply by ${formatDate(widget.replaced!.dueBy)}'
                                    '${widget.replaced!.urgent ? ' · urgent' : ''}',
                                    style: const TextStyle(color: OrgColors.muted, fontSize: 11.5),
                                  ),
                                  const SizedBox(height: 8),
                                  SelectableText(
                                    widget.replaced!.body,
                                    style: const TextStyle(color: OrgColors.text, fontSize: 13, height: 1.55),
                                  ),
                                  if (widget.replaced!.attachments.isNotEmpty) ...[
                                    const SizedBox(height: 8),
                                    for (final a in widget.replaced!.attachments)
                                      AttachmentTile(attachment: a, onTap: () => openCircularAttachment(context, a)),
                                  ],
                                ],
                              ),
                            ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Opens a circular on its "Seen by" tab.
void openCircularSeenBy(BuildContext context, String circularId) => Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CircularDetailScreen(circularId: circularId, startOnSeenBy: true),
      ),
    );
