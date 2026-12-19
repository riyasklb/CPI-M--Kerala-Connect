import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../home/page_bar.dart';
import '../home/party_style.dart';
import '../l10n/l10n.dart';
import '../organisation/org_ui.dart';
import '../organisation/utils/org_format.dart';
import '../organisation/widgets/form_widgets.dart';
import '../organisation/widgets/member_manage.dart' show runMemberAction;
import 'mass_org_store.dart';

// The monthly report of a DYFI block or SFI area to its party Area
// Committee: figures from the month's programmes, how things are going,
// membership, highlights, issues and help needed. Due by the 5th; can be
// corrected for 7 days; the area secretary marks it as seen with a note.

const _months = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December',
];

String monthName(DateTime m) => tr(_months[m.month - 1]);
String monthYear(DateTime m) => '${monthName(m)} ${m.year}';

const Color _amber = Color(0xFFB7791F);

(String, Color, IconData) moodLook(String? mood) => switch (mood) {
      'good' => ('Going well', OrgColors.success, Icons.trending_up_rounded),
      'attention' => ('Needs attention', _amber, Icons.error_outline_rounded),
      'serious' => ('Serious', Pal.red, Icons.warning_amber_rounded),
      _ => ('Not said', Pal.muted, Icons.remove_rounded),
    };

void openReport(BuildContext context, String unitId, DateTime month) =>
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => ReportScreen(unitId: unitId, month: DateTime(month.year, month.month)),
    ));

void openReportById(BuildContext context, String id) {
  final r = MassOrgStore.instance.report(id);
  if (r != null) openReport(context, r.unitId, r.month);
}

/// "Sent 3 Dec · Seen", "Draft", "Not sent · due by 5 Jan", "Not sent".
(String, Color) reportStatus(MoReport? r, DateTime month) {
  if (r != null && r.isSent) {
    final seen = r.seenAt != null ? ' · ${tr('Seen by the party')}' : '';
    return ('${tr('Sent')} ${formatDayMonth(r.sentAt!)}$seen', r.seenAt != null ? OrgColors.success : Pal.inkSoft);
  }
  final due = MassOrgStore.dueDate(month);
  final late = DateTime.now().isAfter(due.add(const Duration(days: 1)));
  final draft = r != null ? '${tr('Draft')} · ' : '';
  if (late) return ('$draft${tr('Not sent')} · ${tr('was due')} ${formatDayMonth(due)}', Pal.red);
  return ('$draft${tr('Not sent yet')} · ${tr('due by')} ${formatDayMonth(due)}', _amber);
}

/// On the block / area page of its office-bearers: this month, last month
/// and the one before, with their state.
class ReportSection extends StatelessWidget {
  const ReportSection({super.key, required this.unitId});

  final String unitId;

  @override
  Widget build(BuildContext context) {
    final store = MassOrgStore.instance;
    final now = DateTime.now();
    // Last month first (the one due), then this month, then the one before.
    final due = MassOrgStore.dueMonth;
    final before = DateTime(due.year, due.month - 1);
    final ordered = [
      due,
      DateTime(now.year, now.month),
      // The month before only when there is something to show for it.
      if (store.reportFor(unitId, before) != null) before,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const StarTitle('Monthly report'),
        const SizedBox(height: 4),
        Text(
          '${tr('To the party')} ${tr('Area Committee')}, ${tr('by the 5th of each month')}',
          style: const TextStyle(color: Pal.muted, fontSize: 12.5),
        ),
        const SizedBox(height: 10),
        PaperCard(
          padding: EdgeInsets.zero,
          radius: 18,
          child: Column(
            children: [
              for (final (i, m) in ordered.indexed) ...[
                if (i > 0) const Divider(height: 1, thickness: 0.6, indent: 16, color: Pal.line),
                _MonthRow(unitId: unitId, month: m, highlight: m == due),
              ],
            ],
          ),
        ),
        if (store.reportsFor(unitId).where((r) => !ordered.any((m) => m.month == r.month.month && m.year == r.month.year)).isNotEmpty)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => ReportListScreen(unitId: unitId),
              )),
              child: Text(tr('Earlier reports'), style: const TextStyle(color: Pal.red)),
            ),
          ),
      ],
    );
  }
}

class _MonthRow extends StatelessWidget {
  const _MonthRow({required this.unitId, required this.month, this.highlight = false});

  final String unitId;
  final DateTime month;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final r = MassOrgStore.instance.reportFor(unitId, month);
    final isCurrent = month.year == DateTime.now().year && month.month == DateTime.now().month;
    final (status, color) = isCurrent && (r == null || !r.isSent)
        ? (r == null ? tr('Month still running') : '${tr('Draft')} · ${tr('month still running')}', Pal.muted)
        : reportStatus(r, month);
    final (moodText, moodColor, _) = moodLook(r?.mood);
    return InkWell(
      onTap: () => openReport(context, unitId, month),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(monthYear(month),
                      style: TextStyle(fontWeight: highlight ? FontWeight.w700 : FontWeight.w600, fontSize: 14.5)),
                  const SizedBox(height: 2),
                  Text(status, style: TextStyle(color: color, fontSize: 12.5, fontWeight: FontWeight.w600)),
                ],
              ),
            ),
            if (r?.isSent ?? false)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: moodColor.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
                child: Text(tr(moodText), style: TextStyle(color: moodColor, fontSize: 11.5, fontWeight: FontWeight.w600)),
              ),
            const Icon(Icons.chevron_right_rounded, color: Pal.muted),
          ],
        ),
      ),
    );
  }
}

class ReportListScreen extends StatelessWidget {
  const ReportListScreen({super.key, required this.unitId});

  final String unitId;

  @override
  Widget build(BuildContext context) {
    final store = MassOrgStore.instance;
    return Scaffold(
      backgroundColor: Pal.page,
      appBar: palAppBar(tr('Monthly reports'), subtitle: store.hasUnit(unitId) ? store.unit(unitId).label : null),
      body: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final list = store.reportsFor(unitId);
          return ListView(
            padding: EdgeInsets.fromLTRB(18, 12, 18, 30 + MediaQuery.paddingOf(context).bottom),
            children: [
              if (list.isEmpty)
                const PaperCard(child: Text('No report yet.', style: TextStyle(color: Pal.muted))),
              if (list.isNotEmpty)
                PaperCard(
                  padding: EdgeInsets.zero,
                  radius: 18,
                  child: Column(
                    children: [
                      for (final (i, r) in list.indexed) ...[
                        if (i > 0) const Divider(height: 1, thickness: 0.6, indent: 16, color: Pal.line),
                        _MonthRow(unitId: unitId, month: r.month),
                      ],
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

// ------------------------------------------------------------ the report

/// Opens on the report: the form when this person can write it and it is
/// not sent (or "Correct" was tapped), otherwise the report to read.
class ReportScreen extends StatefulWidget {
  const ReportScreen({super.key, required this.unitId, required this.month});

  final String unitId;
  final DateTime month;

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  bool _editing = false;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([MassOrgStore.instance, AppLanguage.instance]),
        builder: (context, _) {
          final store = MassOrgStore.instance;
          final r = store.reportFor(widget.unitId, widget.month);
          final unit = store.hasUnit(widget.unitId) ? store.unit(widget.unitId) : null;
          final mayWrite = store.canReport(widget.unitId) && (r == null || r.canEdit);
          final form = mayWrite && (r == null || !r.isSent || _editing);
          return Scaffold(
            backgroundColor: Pal.page,
            appBar: palAppBar(
              '${monthYear(widget.month)} ${tr('report')}',
              subtitle: unit == null ? null : '${store.orgShort(unit.orgId)} · ${unit.label}',
            ),
            body: form
                ? _ReportForm(
                    unitId: widget.unitId,
                    month: widget.month,
                    existing: r,
                    onDone: () => setState(() => _editing = false),
                  )
                : r == null || !r.isSent && !mayWrite
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(30),
                          child: Text(
                            reportStatus(r, widget.month).$1,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Pal.muted, fontSize: 15),
                          ),
                        ),
                      )
                    : _ReportView(report: r, onCorrect: mayWrite && r.isSent ? () => setState(() => _editing = true) : null),
          );
        },
      );
}

class _FiguresCard extends StatelessWidget {
  const _FiguresCard({required this.figures, required this.orgId});

  final MoFigures figures;
  final String orgId;

  @override
  Widget build(BuildContext context) {
    final store = MassOrgStore.instance;
    Widget stat(String n, String label) => Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(n, style: Pal.number(size: 22, color: Pal.red)),
              Text(label, style: const TextStyle(color: Pal.muted, fontSize: 12)),
            ],
          ),
        );
    final kinds = figures.byKind;
    return PaperCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.auto_awesome_rounded, size: 16, color: Pal.muted),
              const SizedBox(width: 6),
              Expanded(
                child: Text(tr('From the programmes added in the app'),
                    style: const TextStyle(color: Pal.muted, fontSize: 12, fontWeight: FontWeight.w600)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              stat('${figures.held}', tr('Programmes held')),
              stat('${figures.tookPart}', tr('Took part')),
              stat('${figures.unitsActive}/${figures.unitsTotal}', tr('Units active')),
            ],
          ),
          if (kinds.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Divider(height: 1, color: Pal.line),
            const SizedBox(height: 8),
            for (final (kind, n, took, count) in kinds)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    Expanded(child: Text(store.kind(orgId, kind)?.label ?? kind, style: const TextStyle(fontSize: 13.5))),
                    Text(
                      [
                        '$n',
                        '$took ${tr('took part')}',
                        if (count != null && store.kind(orgId, kind)?.countText != null)
                          '$count ${store.kind(orgId, kind)!.countText!.toLowerCase()}',
                      ].join(' · '),
                      style: const TextStyle(color: Pal.muted, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
          ],
          if (figures.campaigns.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              '${tr('Campaigns')}: ${figures.campaigns.map((c) => '${c.$1} (${c.$2})').join(', ')}',
              style: const TextStyle(color: Pal.inkSoft, fontSize: 12.5),
            ),
          ],
        ],
      ),
    );
  }
}

class _ReportForm extends StatefulWidget {
  const _ReportForm({required this.unitId, required this.month, required this.existing, required this.onDone});

  final String unitId;
  final DateTime month;
  final MoReport? existing;
  final VoidCallback onDone;

  @override
  State<_ReportForm> createState() => _ReportFormState();
}

class _ReportFormState extends State<_ReportForm> {
  late final _total = TextEditingController(text: widget.existing?.membersTotal?.toString() ?? '');
  late final _new = TextEditingController(text: widget.existing?.membersNew?.toString() ?? '');
  late final _highlights = TextEditingController(text: widget.existing?.highlights ?? '');
  late final _issues = TextEditingController(text: widget.existing?.issues ?? '');
  late final _help = TextEditingController(text: widget.existing?.helpNeeded ?? '');
  late String? _mood = widget.existing?.mood;
  late Future<MoFigures> _figures = MassOrgStore.instance.reportFigures(widget.unitId, widget.month);
  bool _moodMissing = false;

  @override
  void dispose() {
    _total.dispose();
    _new.dispose();
    _highlights.dispose();
    _issues.dispose();
    _help.dispose();
    super.dispose();
  }

  Future<void> _save({required bool send}) async {
    if (send && _mood == null) {
      setState(() => _moodMissing = true);
      return;
    }
    final store = MassOrgStore.instance;
    final unit = store.unit(widget.unitId);
    final wasSent = widget.existing?.isSent ?? false;
    if (send && !wasSent) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text('${tr('Send the')} ${monthName(widget.month)} ${tr('report?')}'),
          content: Text(tr('It goes to the party area secretary and the in-charge. You can correct it for 7 days.')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Not yet'))),
            FilledButton(style: orgFilledButton, onPressed: () => Navigator.pop(c, true), child: Text(tr('Send'))),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    final ok = await runMemberAction(
      context,
      () => store.saveReport(
        unitId: unit.id,
        month: widget.month,
        mood: _mood,
        membersTotal: int.tryParse(_total.text.trim()),
        membersNew: int.tryParse(_new.text.trim()),
        highlights: _highlights.text,
        issues: _issues.text,
        help: _help.text,
        send: send || wasSent,
      ),
      done: wasSent
          ? tr('Report corrected.')
          : send
              ? tr('Report sent to the Area Committee.')
              : tr('Draft saved.'),
    );
    if (ok) widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    final store = MassOrgStore.instance;
    final unit = store.unit(widget.unitId);
    final wasSent = widget.existing?.isSent ?? false;
    Widget field(TextEditingController c, String label, String hint, {int max = 1500}) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: TextField(
            controller: c,
            maxLength: max,
            minLines: 2,
            maxLines: 6,
            textCapitalization: TextCapitalization.sentences,
            decoration: orgInput(label, hint: hint),
          ),
        );
    return ListView(
      padding: EdgeInsets.fromLTRB(18, 8, 18, 30 + MediaQuery.paddingOf(context).bottom),
      children: [
        FutureBuilder<MoFigures>(
          future: _figures,
          builder: (context, snap) {
            if (snap.hasError) {
              return PaperCard(
                onTap: () => setState(() => _figures = store.reportFigures(widget.unitId, widget.month)),
                child: Text('${snap.error} ${tr('Tap to try again.')}', style: const TextStyle(color: Pal.red)),
              );
            }
            if (!snap.hasData) {
              return const PaperCard(
                child: SizedBox(height: 80, child: Center(child: CircularProgressIndicator(color: Pal.red))),
              );
            }
            final f = snap.data!;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _FiguresCard(figures: f, orgId: unit.orgId),
                if (f.notLogged > 0)
                  FormNote(
                    icon: Icons.info_outline_rounded,
                    text: '${f.notLogged} ${tr('programmes this month have no "what happened" yet. Add it so they count.')}',
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 20),
        Text(tr('How are things going?'), style: Pal.serif(size: 17)),
        const SizedBox(height: 10),
        Row(
          children: [
            for (final (i, m) in const ['good', 'attention', 'serious'].indexed) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(child: _MoodChoice(mood: m, selected: _mood == m, onTap: () => setState(() {
                    HapticFeedback.selectionClick();
                    _mood = m;
                    _moodMissing = false;
                  }))),
            ],
          ],
        ),
        if (_moodMissing) ...[
          const SizedBox(height: 6),
          Text(tr('Choose how things are going.'), style: const TextStyle(color: Pal.red, fontSize: 12.5)),
        ],
        if (_mood == 'serious')
          const FormNote(
            icon: Icons.warning_amber_rounded,
            text: 'The area secretary is told at once. For an incident that cannot wait, call them as well.',
          ),
        const SizedBox(height: 20),
        Text(tr('Membership'), style: Pal.serif(size: 17)),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _total,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(7)],
                decoration: orgInput('Total members', icon: Icons.groups_rounded),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _new,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
                decoration: orgInput('New', icon: Icons.person_add_alt_1_rounded),
              ),
            ),
          ],
        ),
        const FormNote(
          icon: Icons.info_outline_rounded,
          text: 'The full membership, not only the members who use the app.',
        ),
        const SizedBox(height: 20),
        field(_highlights, 'What went well', 'The main programmes and what came of them'),
        field(_issues, 'Issues in the area', 'Problems of young people or students, and in the organisation'),
        field(_help, 'Help needed from the party', 'Speakers, support on an issue, anything else', max: 1000),
        const FormNote(
          icon: Icons.gavel_rounded,
          text: 'Write facts about activities and issues. Do not name people in allegations.',
        ),
        const SizedBox(height: 18),
        if (!wasSent) ...[
          OutlinedButton.icon(
            style: orgOutlinedButton,
            icon: const Icon(Icons.save_outlined),
            label: Text(tr('Save draft')),
            onPressed: () => _save(send: false),
          ),
          const SizedBox(height: 10),
        ],
        SendButton(
          label: wasSent ? 'Save the correction' : 'Send to the Area Committee',
          icon: wasSent ? Icons.check_rounded : Icons.send_rounded,
          onPressed: () => _save(send: true),
        ),
        if (wasSent)
          TextButton(onPressed: widget.onDone, child: Text(tr('Cancel'), style: const TextStyle(color: Pal.muted))),
      ],
    );
  }
}

class _MoodChoice extends StatelessWidget {
  const _MoodChoice({required this.mood, required this.selected, required this.onTap});

  final String mood;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (label, color, icon) = moodLook(mood);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
        decoration: BoxDecoration(
          color: selected ? color : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: selected ? color : Pal.line),
        ),
        child: Column(
          children: [
            Icon(icon, color: selected ? Colors.white : color),
            const SizedBox(height: 4),
            Text(
              tr(label),
              textAlign: TextAlign.center,
              style: TextStyle(color: selected ? Colors.white : Pal.ink, fontWeight: FontWeight.w600, fontSize: 12.5),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReportView extends StatelessWidget {
  const _ReportView({required this.report, this.onCorrect});

  final MoReport report;
  final VoidCallback? onCorrect;

  @override
  Widget build(BuildContext context) {
    final r = report;
    final store = MassOrgStore.instance;
    final (moodText, moodColor, moodIcon) = moodLook(r.mood);
    final canMarkSeen = r.full && r.areaId != null && store.partyFull(r.areaId!, r.orgId);
    Widget block(String title, String? text) => text == null || text.trim().isEmpty
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr(title), style: const TextStyle(color: Pal.muted, fontSize: 12.5, fontWeight: FontWeight.w600)),
                const SizedBox(height: 3),
                Text(text, style: const TextStyle(fontSize: 14.5, height: 1.45)),
              ],
            ),
          );
    return ListView(
      padding: EdgeInsets.fromLTRB(18, 8, 18, 30 + MediaQuery.paddingOf(context).bottom),
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: moodColor.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(16)),
          child: Row(
            children: [
              Icon(moodIcon, color: moodColor),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(tr(moodText), style: TextStyle(color: moodColor, fontWeight: FontWeight.w700, fontSize: 15.5)),
                    Text(
                      [
                        if (r.sentAt != null) '${tr('Sent')} ${formatDayMonth(r.sentAt!)}',
                        if (r.sentBy != null) r.sentBy!,
                        if (r.correctedAt != null) '${tr('corrected')} ${formatDayMonth(r.correctedAt!)}',
                      ].join(' · '),
                      style: const TextStyle(color: Pal.inkSoft, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _FiguresCard(figures: r.figures, orgId: r.orgId),
        const SizedBox(height: 18),
        if (r.full) ...[
          if (r.membersTotal != null || r.membersNew != null)
            block(
              'Membership',
              [
                if (r.membersTotal != null) '${r.membersTotal} ${tr('members')}',
                if (r.membersNew != null) '${r.membersNew} ${tr('new this month')}',
              ].join(' · '),
            ),
          block('What went well', r.highlights),
          block('Issues in the area', r.issues),
          block('Help needed from the party', r.helpNeeded),
        ] else
          const FormNote(
            icon: Icons.info_outline_rounded,
            text: 'You see how things are going and the figures. The full report is read by the area secretary and the DYFI / SFI in-charge.',
          ),
        const SizedBox(height: 6),
        // What the party said back.
        if (r.seenAt != null)
          PaperCard(
            color: Pal.cream,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.done_all_rounded, size: 18, color: OrgColors.success),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${tr('Seen by')} ${r.seenBy ?? tr('the party')} · ${formatDayMonth(r.seenAt!)}',
                        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
                      ),
                    ),
                  ],
                ),
                if ((r.partyNote ?? '').isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(r.partyNote!, style: const TextStyle(fontSize: 14, height: 1.4)),
                ],
              ],
            ),
          ),
        if (canMarkSeen) ...[
          const SizedBox(height: 14),
          FilledButton.icon(
            style: orgFilledButton,
            icon: Icon(r.seenAt == null ? Icons.done_all_rounded : Icons.edit_note_rounded),
            label: Text(tr(r.seenAt == null ? 'Mark as seen' : 'Change the note')),
            onPressed: () => showOrgSheet<void>(context, _SeenSheet(report: r)),
          ),
        ],
        if (onCorrect != null) ...[
          const SizedBox(height: 14),
          OutlinedButton.icon(
            style: orgOutlinedButton,
            icon: const Icon(Icons.edit_rounded),
            label: Text(tr('Correct the report')),
            onPressed: onCorrect,
          ),
          const FormNote(icon: Icons.schedule_rounded, text: 'A sent report can be corrected for 7 days.'),
        ],
      ],
    );
  }
}

class _SeenSheet extends StatefulWidget {
  const _SeenSheet({required this.report});

  final MoReport report;

  @override
  State<_SeenSheet> createState() => _SeenSheetState();
}

class _SeenSheetState extends State<_SeenSheet> {
  late final _note = TextEditingController(text: widget.report.partyNote ?? '');

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => OrgSheet(
        title: 'Mark as seen',
        subtitle: '${MassOrgStore.instance.orgShort(widget.report.orgId)} · ${monthYear(widget.report.month)}',
        children: [
          TextField(
            controller: _note,
            maxLength: 500,
            minLines: 2,
            maxLines: 5,
            textCapitalization: TextCapitalization.sentences,
            decoration: orgInput('Note to the committee (optional)', hint: 'A reply, a decision, help the party will give'),
          ),
          const FormNote(
            icon: Icons.notifications_active_outlined,
            text: 'The secretary and the reporter are told that the party has seen it.',
          ),
          const SizedBox(height: 14),
          SendButton(
            label: 'Mark as seen',
            icon: Icons.done_all_rounded,
            onPressed: () async {
              final navigator = Navigator.of(context);
              final ok = await runMemberAction(
                context,
                () => MassOrgStore.instance.markReportSeen(widget.report, _note.text.trim()),
                done: tr('Marked as seen.'),
              );
              if (ok) navigator.pop();
            },
          ),
        ],
      );
}

/// The party side's list of a committee's reports: last month (sent or
/// not) and the earlier sent ones.
class PartyReportList extends StatelessWidget {
  const PartyReportList({super.key, required this.unitId});

  final String unitId;

  @override
  Widget build(BuildContext context) {
    final store = MassOrgStore.instance;
    final due = MassOrgStore.dueMonth;
    final sent = [for (final r in store.reportsFor(unitId)) if (r.isSent) r];
    final months = [
      due,
      for (final r in sent)
        if (!(r.month.year == due.year && r.month.month == due.month)) r.month,
    ].take(6).toList();
    return PaperCard(
      padding: EdgeInsets.zero,
      radius: 18,
      child: Column(
        children: [
          for (final (i, m) in months.indexed) ...[
            if (i > 0) const Divider(height: 1, thickness: 0.6, indent: 16, color: Pal.line),
            _MonthRow(unitId: unitId, month: m, highlight: i == 0),
          ],
        ],
      ),
    );
  }
}

/// One line for a card: "November report: Sent · Needs attention".
String reportLine(String unitId) {
  final store = MassOrgStore.instance;
  final due = MassOrgStore.dueMonth;
  final r = store.reportFor(unitId, due);
  final head = '${monthName(due)} ${tr('report')}';
  if (r != null && r.isSent) return '$head: ${tr('Sent')} · ${tr(moodLook(r.mood).$1)}';
  return '$head: ${reportStatus(r, due).$1}';
}
