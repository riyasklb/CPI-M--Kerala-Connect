import 'package:flutter/material.dart' hide Text;

import '../../home/party_style.dart';
import '../../l10n/l10n.dart';
import '../data/org_api.dart';
import '../data/org_repository.dart';
import '../org_ui.dart';
import '../utils/org_format.dart';

void openJourney(BuildContext context, String memberId) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => JourneyScreen(memberId: memberId)),
  );
}

/// A member's party journey, year by year: membership, positions (kept even
/// after they end), transfers, responsibilities, finished tasks and meeting
/// attendance. It builds itself from what happens in the app; the member's
/// secretaries add what happened before the app.
class JourneyScreen extends StatefulWidget {
  const JourneyScreen({super.key, required this.memberId});

  final String memberId;

  @override
  State<JourneyScreen> createState() => _JourneyScreenState();
}

class _JourneyScreenState extends State<JourneyScreen> {
  late Future<Journey> _future = OrgApi.journey(widget.memberId);

  void _reload() => setState(() => _future = OrgApi.journey(widget.memberId));

  Future<void> _add() async {
    final saved = await showOrgSheet<bool>(context, _AddHistorySheet(memberId: widget.memberId));
    if (saved == true) _reload();
  }

  Future<void> _remove(JourneyEvent e) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove this from the journey?'),
        content: Text(e.title),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: Pal.red),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await OrgApi.deleteHistory(e.id!);
      _reload();
    } on OrgApiError catch (err) {
      if (mounted) showOrgSnack(context, err.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final member = repo.member(widget.memberId);
    final home = member.homeBranchId != null && repo.hasUnit(member.homeBranchId!)
        ? repo.unit(member.homeBranchId!)
        : null;
    return Scaffold(
      backgroundColor: Pal.ivory,
      appBar: AppBar(title: const Text('Party journey')),
      body: FutureBuilder<Journey>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator(color: Pal.red));
          }
          if (snap.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('${snap.error}', textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    FilledButton(onPressed: _reload, style: orgFilledButton, child: const Text('Try again')),
                  ],
                ),
              ),
            );
          }
          final j = snap.data!;
          final byYear = <int, List<JourneyEvent>>{};
          for (final e in j.events) {
            byYear.putIfAbsent(e.year, () => []).add(e);
          }
          final years = byYear.keys.toList()..sort((a, b) => b.compareTo(a));
          return ListView(
            padding: EdgeInsets.fromLTRB(18, 6, 18, 32 + MediaQuery.paddingOf(context).bottom),
            children: [
              // The member, on the party red card.
              Container(
                padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
                decoration: BoxDecoration(
                  gradient: Pal.hero,
                  borderRadius: BorderRadius.circular(22),
                  boxShadow: [
                    BoxShadow(color: Pal.redDeep.withValues(alpha: 0.28), blurRadius: 24, offset: const Offset(0, 10)),
                  ],
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(2),
                      decoration: const BoxDecoration(shape: BoxShape.circle, color: Pal.goldLight),
                      child: InitialsAvatar(member: member, size: 54, onDark: true),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(member.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: Pal.serif(size: 22, color: Colors.white, weight: FontWeight.w700)),
                          if (home != null)
                            Text(home.name, style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 13)),
                          if (member.memberSince > 0)
                            Text('${tr('Member since')} ${member.memberSince}',
                                style: const TextStyle(color: Pal.goldLight, fontSize: 12.5, fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _Stat(
                      icon: Icons.task_alt_rounded,
                      color: Pal.gold,
                      value: '${j.tasksDone}/${j.tasksGiven}',
                      label: 'Tasks done',
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _Stat(
                      icon: Icons.how_to_reg_rounded,
                      color: Pal.red,
                      value: j.attendancePct == null ? '–' : '${j.attendancePct}%',
                      label: 'Attendance',
                    ),
                  ),
                ],
              ),
              if (j.canEdit) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _add,
                  style: orgOutlinedButton,
                  icon: const Icon(Icons.history_edu_rounded, size: 20),
                  label: const Text('Add history from before the app'),
                ),
              ],
              const SizedBox(height: 22),
              const StarTitle('Year by year'),
              const SizedBox(height: 8),
              const Text(
                'Built from what happens in the app. Positions stay here after they end.',
                style: TextStyle(color: Pal.muted, fontSize: 12.5, height: 1.35),
              ),
              const SizedBox(height: 14),
              if (years.isEmpty)
                const EmptyHint(icon: Icons.timeline_rounded, message: 'Nothing recorded yet.')
              else
                for (final y in years) ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 4, bottom: 10),
                    child: Text('$y', style: Pal.serif(size: 22, color: Pal.red, weight: FontWeight.w700)),
                  ),
                  for (final (i, e) in byYear[y]!.indexed)
                    _EventRow(
                      event: e,
                      last: i == byYear[y]!.length - 1,
                      onRemove: j.canEdit && e.entered && e.id != null ? () => _remove(e) : null,
                    ),
                ],
            ],
          );
        },
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.icon, required this.color, required this.value, required this.label});

  final IconData icon;
  final Color color;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return PaperCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      child: Row(
        children: [
          ModuleBadge(icon: icon, color: color, size: 38),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(value, style: Pal.serif(size: 20, weight: FontWeight.w700, height: 1.1)),
                Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Pal.muted, fontSize: 12)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _EventRow extends StatelessWidget {
  const _EventRow({required this.event, required this.last, this.onRemove});

  final JourneyEvent event;
  final bool last;
  final VoidCallback? onRemove;

  /// "2008 – 2014", "2019 – now", or just the year.
  String _years() {
    final e = event;
    final from = e.year;
    final to = e.until?.year;
    if (to == null) return '$from – ${tr('now')}';
    if (to == from) return '$from';
    return '$from – $to';
  }

  String _role(String r) => tr(switch (r) {
        'secretary' => 'Secretary',
        'secretariat' => 'Secretariat member',
        'member' => 'Committee member',
        _ => r,
      });

  (IconData, Color, String, String) _look() {
    final e = event;
    return switch (e.kind) {
      JourneyKind.membership => (Icons.flag_rounded, Pal.red, tr('Party membership'), e.title),
      JourneyKind.position => (
          Icons.military_tech_rounded,
          Pal.gold,
          e.title,
          [
            if (!e.entered) _role(e.detail) else if (e.detail.isNotEmpty) e.detail,
            _years(),
          ].join(' · '),
        ),
      JourneyKind.transfer => (
          Icons.swap_horiz_rounded,
          Pal.voters,
          'Transferred to ${e.title}',
          e.detail.isEmpty ? formatDate(e.date) : 'From ${e.detail} · ${formatDate(e.date)}',
        ),
      JourneyKind.status => (
          Icons.info_outline_rounded,
          Pal.muted,
          tr(switch (e.title) {
            'lapsed' => 'Membership lapsed',
            'deceased' => 'Passed away',
            'removed' => 'Removed from membership',
            _ => 'Membership restored',
          }),
          [if (e.detail.isNotEmpty) e.detail, formatDate(e.date)].join(' · '),
        ),
      JourneyKind.responsibility => (
          Icons.workspace_premium_outlined,
          Pal.study,
          e.title,
          [if (e.entered && e.detail.isNotEmpty) e.detail, '${tr('Responsibility')} · ${_years()}'].join(' · '),
        ),
      JourneyKind.event => (
          Icons.event_note_rounded,
          Pal.media,
          e.title,
          [if (e.detail.isNotEmpty) e.detail, _years()].join(' · '),
        ),
      JourneyKind.taskDone => (
          Icons.task_alt_rounded,
          OrgColors.success,
          e.title,
          '${tr('Task done')} · ${formatDate(e.date)}',
        ),
      JourneyKind.attendance => (
          Icons.how_to_reg_rounded,
          Pal.muted,
          tr('Meeting attendance'),
          '${tr('Present in')} ${e.detail} ${tr('meetings')}',
        ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final (icon, color, title, sub) = _look();
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 36,
            child: Column(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: color.withValues(alpha: 0.13)),
                  child: Icon(icon, size: 17, color: color),
                ),
                if (!last) Expanded(child: Container(width: 1.6, color: Pal.line)),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 16, top: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: const TextStyle(fontWeight: FontWeight.w700, color: Pal.ink, fontSize: 14.5)),
                        if (sub.isNotEmpty)
                          Text(sub, style: const TextStyle(color: Pal.muted, fontSize: 12.5, height: 1.35)),
                        if (event.entered)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(color: Pal.goldSoft, borderRadius: BorderRadius.circular(20)),
                              child: const Text('Before the app',
                                  style: TextStyle(color: Pal.gold, fontSize: 10.5, fontWeight: FontWeight.w700)),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (onRemove != null)
                    IconButton(
                      tooltip: tr('Remove'),
                      visualDensity: VisualDensity.compact,
                      onPressed: onRemove,
                      icon: const Icon(Icons.delete_outline_rounded, size: 20, color: Pal.muted),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Adds a position, responsibility or event from before the app.
class _AddHistorySheet extends StatefulWidget {
  const _AddHistorySheet({required this.memberId});

  final String memberId;

  @override
  State<_AddHistorySheet> createState() => _AddHistorySheetState();
}

class _AddHistorySheetState extends State<_AddHistorySheet> {
  String _kind = 'position';
  final _title = TextEditingController();
  final _detail = TextEditingController();
  final _from = TextEditingController();
  final _to = TextEditingController();
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _title.dispose();
    _detail.dispose();
    _from.dispose();
    _to.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final from = int.tryParse(_from.text.trim());
    final to = _to.text.trim().isEmpty ? null : int.tryParse(_to.text.trim());
    final now = DateTime.now().year;
    String? problem;
    if (_title.text.trim().isEmpty) {
      problem = tr('Write what it was.');
    } else if (from == null || from < 1920 || from > now) {
      problem = tr('Give the year it started.');
    } else if (_to.text.trim().isNotEmpty && (to == null || to < from || to > now)) {
      problem = tr('The end year must be after the start year.');
    }
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await OrgApi.addHistory(
        widget.memberId,
        kind: _kind,
        title: _title.text.trim(),
        detail: _detail.text.trim(),
        fromYear: from!,
        toYear: _kind == 'event' ? null : to,
      );
      if (mounted) Navigator.pop(context, true);
    } on OrgApiError catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final hint = switch (_kind) {
      'position' => 'e.g. Branch secretary, Kololamb',
      'responsibility' => 'e.g. Branch media in-charge',
      _ => 'e.g. Delegate to the district conference',
    };
    return OrgSheet(
      title: 'Add from before the app',
      subtitle: 'Positions, responsibilities and events from earlier years.',
      children: [
        Wrap(
          spacing: 8,
          children: [
            for (final (k, label) in const [
              ('position', 'Position'),
              ('responsibility', 'Responsibility'),
              ('event', 'Event'),
            ])
              ChoiceChip(
                label: Text(label),
                selected: _kind == k,
                onSelected: (_) => setState(() => _kind = k),
                showCheckmark: false,
                selectedColor: Pal.red,
                backgroundColor: Pal.paper,
                shape: const StadiumBorder(),
                side: BorderSide(color: _kind == k ? Pal.red : Pal.line),
                labelStyle: TextStyle(color: _kind == k ? Colors.white : Pal.ink, fontWeight: FontWeight.w600),
              ),
          ],
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _title,
          textCapitalization: TextCapitalization.sentences,
          decoration: orgInput('What it was', hint: hint, icon: Icons.edit_note_rounded),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _from,
                keyboardType: TextInputType.number,
                maxLength: 4,
                decoration: orgInput(_kind == 'event' ? 'Year' : 'From year', icon: Icons.calendar_today_rounded)
                    .copyWith(counterText: ''),
              ),
            ),
            if (_kind != 'event') ...[
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _to,
                  keyboardType: TextInputType.number,
                  maxLength: 4,
                  decoration: orgInput('To year', hint: 'Blank if it continues').copyWith(counterText: ''),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _detail,
          maxLines: 2,
          textCapitalization: TextCapitalization.sentences,
          decoration: orgInput('Note (optional)', icon: Icons.notes_rounded),
        ),
        if (_error != null) ...[
          const SizedBox(height: 10),
          Text(_error!, style: const TextStyle(color: Pal.red, fontSize: 13)),
        ],
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _saving ? null : _save,
          style: orgFilledButton,
          child: Text(_saving ? 'Saving…' : 'Add to the journey'),
        ),
      ],
    );
  }
}
