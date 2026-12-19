import 'package:flutter/material.dart' hide Text;

import '../home/page_bar.dart';
import '../home/party_style.dart';
import '../l10n/l10n.dart';
import '../organisation/org_ui.dart';
import '../organisation/utils/org_format.dart';
import '../organisation/widgets/form_widgets.dart';
import '../organisation/widgets/member_manage.dart' show runMemberAction;
import 'mass_org_programmes.dart';
import 'mass_org_reports.dart';
import 'mass_org_screens.dart' show openMassOrgUnit;
import 'mass_org_store.dart';

// Step 7: campaigns started by a State or district committee, and the view
// from above: every block / area below at a glance.

/// A list page with the app bar, for a section opened from a tile.
void pushMoPage(BuildContext context, String title, Widget child) => Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => Scaffold(
        backgroundColor: Pal.page,
        appBar: palAppBar(tr(title)),
        body: ListenableBuilder(
          listenable: Listenable.merge([MassOrgStore.instance, AppLanguage.instance]),
          builder: (context, _) => ListView(
            padding: EdgeInsets.fromLTRB(18, 8, 18, 30 + MediaQuery.paddingOf(context).bottom),
            children: [child],
          ),
        ),
      ),
    ));

void openCampaign(BuildContext context, String id) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => CampaignScreen(id: id)));


String _range(MoCampaign c) => '${formatDayMonth(c.startsOn)} – ${formatDayMonth(c.endsOn)}';

(String, Color) _campaignState(MoCampaign c) {
  if (c.isEnded) return ('${tr('Ended')} ${formatDayMonth(c.endsOn)}', Pal.muted);
  if (c.isComing) return ('${tr('Starts')} ${formatDayMonth(c.startsOn)}', Pal.inkSoft);
  final left = c.endsOn.difference(DateTime.now()).inDays + 1;
  return ('${tr('Running')} · $left ${tr(left == 1 ? 'day left' : 'days left')}', OrgColors.success);
}

// ------------------------------------------------------------- sections

/// On every committee page: the campaigns it takes part in.
class CampaignSection extends StatelessWidget {
  const CampaignSection({super.key, required this.unitId});

  final String unitId;

  @override
  Widget build(BuildContext context) {
    final store = MassOrgStore.instance;
    final list = store.campaignsFor(unitId);
    final canStart = store.canStartCampaign(unitId);
    if (list.isEmpty && !canStart) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StarTitle(
          'Campaigns',
          action: canStart ? tr('+ Start') : null,
          onAction: () => showOrgSheet<void>(context, _StartSheet(unitId: unitId)),
        ),
        const SizedBox(height: 12),
        if (list.isEmpty)
          PaperCard(
            radius: 18,
            onTap: () => showOrgSheet<void>(context, _StartSheet(unitId: unitId)),
            child: const Text(
              'Start a campaign: every committee below is told, and the programmes they hold for it add up here.',
              style: TextStyle(color: Pal.muted, height: 1.4),
            ),
          ),
        for (final c in list.take(4))
          Padding(padding: const EdgeInsets.only(bottom: 10), child: _CampaignCard(campaign: c)),
      ],
    );
  }
}

class _CampaignCard extends StatelessWidget {
  const _CampaignCard({required this.campaign});

  final MoCampaign campaign;

  @override
  Widget build(BuildContext context) {
    final store = MassOrgStore.instance;
    final c = campaign;
    final (state, color) = _campaignState(c);
    final owner = store.hasUnit(c.unitId) ? store.unit(c.unitId).label : '';
    return PaperCard(
      radius: 18,
      onTap: () => openCampaign(context, c.id),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: c.isEnded ? Pal.cream : Pal.redSoft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(Icons.campaign_rounded, color: c.isEnded ? Pal.muted : Pal.red),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(c.title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                Text('${store.orgShort(c.orgId)} · $owner · ${_range(c)}',
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Pal.muted, fontSize: 12.5)),
                const SizedBox(height: 2),
                Text(state, style: TextStyle(color: color, fontSize: 12.5, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded, color: Pal.red),
        ],
      ),
    );
  }
}

/// On a State or district page: every block / area below with its report
/// and this month's activity, the ones that need a look first.
class OverviewSection extends StatelessWidget {
  const OverviewSection({super.key, required this.unitId});

  final String unitId;

  @override
  Widget build(BuildContext context) {
    final store = MassOrgStore.instance;
    final below = store.reportingBelow(unitId);
    if (below.isEmpty) return const SizedBox.shrink();
    final due = MassOrgStore.dueMonth;
    // A State committee: one line per district first.
    final districts = [
      for (final c in store.childrenOf(unitId))
        if (store.isLeadership(c.id)) c,
    ];
    int rank(MoUnit u) {
      final r = store.reportFor(u.id, due);
      if (r == null || !r.isSent) return 0;
      return switch (r.mood) { 'serious' => 1, 'attention' => 2, _ => 3 };
    }

    below.sort((a, b) {
      final d = rank(a).compareTo(rank(b));
      return d != 0 ? d : a.name.compareTo(b.name);
    });
    final sent = below.where((u) => store.reportFor(u.id, due)?.isSent ?? false).length;
    final level = store.levelOf(below.first)?.plural ?? 'Below';
    // With districts, list only the blocks / areas that need a look.
    final shown = districts.isEmpty ? below : [for (final u in below) if (rank(u) < 3) u];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (districts.isNotEmpty) ...[
          StarTitle(tr(store.levelOf(districts.first)?.plural ?? 'Districts')),
          const SizedBox(height: 10),
          PaperCard(
            padding: EdgeInsets.zero,
            radius: 18,
            child: Column(
              children: [
                for (final (i, d) in districts.indexed) ...[
                  if (i > 0) const Divider(height: 1, thickness: 0.6, indent: 16, color: Pal.line),
                  _DistrictRow(unit: d),
                ],
              ],
            ),
          ),
          const SizedBox(height: 22),
        ],
        StarTitle(districts.isEmpty ? '${tr(level)} ${tr('at a glance')}' : tr('Need a look')),
        const SizedBox(height: 4),
        Text(
          '$sent ${tr('of')} ${below.length} ${tr('sent the')} ${monthName(due)} ${tr('report')}',
          style: const TextStyle(color: Pal.muted, fontSize: 12.5),
        ),
        const SizedBox(height: 10),
        PaperCard(
          padding: EdgeInsets.zero,
          radius: 18,
          child: Column(
            children: [
              if (shown.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('Every report is in, and none says Serious or Needs attention.',
                      style: TextStyle(color: Pal.muted)),
                ),
              for (final (i, u) in shown.indexed) ...[
                if (i > 0) const Divider(height: 1, thickness: 0.6, indent: 16, color: Pal.line),
                _OverviewRow(unit: u),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// A district under the State: its secretary, reports in, worries, activity.
class _DistrictRow extends StatelessWidget {
  const _DistrictRow({required this.unit});

  final MoUnit unit;

  @override
  Widget build(BuildContext context) {
    final store = MassOrgStore.instance;
    final due = MassOrgStore.dueMonth;
    final areas = store.reportingBelow(unit.id);
    final reports = [for (final a in areas) store.reportFor(a.id, due)];
    final sent = reports.where((r) => r?.isSent ?? false).length;
    final serious = reports.where((r) => (r?.isSent ?? false) && r!.mood == 'serious').length;
    final attention = reports.where((r) => (r?.isSent ?? false) && r!.mood == 'attention').length;
    final now = DateTime.now();
    final monthStart = DateTime(now.year, now.month);
    final held = store.programmesUnder(unit.id).where((p) => p.isHeld && !p.startsAt.isBefore(monthStart)).length;
    final sec = store.holder(unit.id, MoRoleKind.secretary)?.person.name;
    final worry = serious > 0 ? Pal.red : (attention > 0 || sent < areas.length ? const Color(0xFFB7791F) : OrgColors.success);
    return InkWell(
      onTap: () => openMassOrgUnit(context, unit.id),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
        child: Row(
          children: [
            Container(width: 8, height: 8, decoration: BoxDecoration(color: worry, shape: BoxShape.circle)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(unit.label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5)),
                  Text(
                    [
                      '$sent/${areas.length} ${tr('reports in')}',
                      if (serious > 0) '$serious ${tr('Serious')}',
                      if (attention > 0) '$attention ${tr('Needs attention')}',
                      '$held ${tr('held this month')}',
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: worry, fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                  Text(sec == null ? tr('No secretary yet') : '${tr('Secretary')}: $sec',
                      style: const TextStyle(color: Pal.muted, fontSize: 12)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: Pal.muted),
          ],
        ),
      ),
    );
  }
}

class _OverviewRow extends StatelessWidget {
  const _OverviewRow({required this.unit});

  final MoUnit unit;

  @override
  Widget build(BuildContext context) {
    final store = MassOrgStore.instance;
    final due = MassOrgStore.dueMonth;
    final r = store.reportFor(unit.id, due);
    final (moodText, moodColor, moodIcon) = moodLook(r?.isSent ?? false ? r!.mood : null);
    final now = DateTime.now();
    final monthStart = DateTime(now.year, now.month);
    final from30 = now.subtract(const Duration(days: 30));
    final progs = [for (final p in store.programmesUnder(unit.id)) if (!p.isCancelled) p];
    final held = progs.where((p) => p.isHeld && !p.startsAt.isBefore(monthStart)).length;
    final units = [for (final u in store.below(unit.id)) if (u.isUnit) u];
    final active = {for (final p in progs) if (p.startsAt.isAfter(from30) && p.startsAt.isBefore(now)) p.unitId};
    final activeUnits = units.where((u) => active.contains(u.id)).length;
    final sec = store.holder(unit.id, MoRoleKind.secretary)?.person.name;
    final (status, statusColor) = r != null && r.isSent ? ('${tr('Sent')} · ${tr(moodText)}', moodColor) : reportStatus(r, due);
    return InkWell(
      onTap: () => openMassOrgUnit(context, unit.id),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
        child: Row(
          children: [
            Icon(r != null && r.isSent ? moodIcon : Icons.hourglass_empty_rounded,
                color: r != null && r.isSent ? moodColor : statusColor, size: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(unit.label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5)),
                  Text('${monthName(due)}: $status',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: statusColor, fontSize: 12.5, fontWeight: FontWeight.w600)),
                  Text(
                    [
                      if (sec != null) '${tr('Secretary')}: $sec',
                      '$held ${tr('held this month')}',
                      if (units.isNotEmpty) '$activeUnits/${units.length} ${tr('units active')}',
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Pal.muted, fontSize: 12),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: Pal.muted),
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------------- one campaign

class CampaignScreen extends StatefulWidget {
  const CampaignScreen({super.key, required this.id});

  final String id;

  @override
  State<CampaignScreen> createState() => _CampaignScreenState();
}

class _CampaignScreenState extends State<CampaignScreen> {
  late Future<MoCampaignResults> _results = MassOrgStore.instance.campaignResults(widget.id);

  Future<void> _reload() async {
    await MassOrgStore.instance.load();
    setState(() => _results = MassOrgStore.instance.campaignResults(widget.id));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([MassOrgStore.instance, AppLanguage.instance]),
        builder: (context, _) {
          final store = MassOrgStore.instance;
          final c = store.campaign(widget.id);
          if (c == null) {
            return Scaffold(
              backgroundColor: Pal.page,
              appBar: palAppBar(tr('Campaign')),
              body: Center(
                child: store.loading
                    ? const CircularProgressIndicator(color: Pal.red)
                    : Text(tr('This campaign is no longer here.'), style: const TextStyle(color: Pal.muted)),
              ),
            );
          }
          final owner = store.hasUnit(c.unitId) ? store.unit(c.unitId).label : '';
          final (state, stateColor) = _campaignState(c);
          final kind = c.kind == null ? null : store.kind(c.orgId, c.kind!);
          final progs = store.campaignProgrammes(c.id);
          final canEnd = store.canStartCampaign(c.unitId) && !c.isEnded;
          return Scaffold(
            backgroundColor: Pal.page,
            appBar: palAppBar(tr('Campaign'), subtitle: '${store.orgShort(c.orgId)} · $owner'),
            body: RefreshIndicator(
              color: Pal.red,
              onRefresh: _reload,
              child: ListView(
                padding: EdgeInsets.fromLTRB(18, 8, 18, 30 + MediaQuery.paddingOf(context).bottom),
                children: [
                  Text(c.title, style: Pal.serif(size: 26, height: 1.15)),
                  const SizedBox(height: 6),
                  Text('${_range(c)} · $state', style: TextStyle(color: stateColor, fontWeight: FontWeight.w600)),
                  if (c.description.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text(c.description, style: const TextStyle(fontSize: 14.5, height: 1.45)),
                  ],
                  if (kind != null) ...[
                    const SizedBox(height: 8),
                    Text('${tr('Programme type')}: ${kind.label}', style: const TextStyle(color: Pal.muted, fontSize: 13)),
                  ],
                  const SizedBox(height: 18),
                  FutureBuilder<MoCampaignResults>(
                    future: _results,
                    builder: (context, snap) {
                      if (snap.hasError) {
                        return PaperCard(
                          onTap: () => setState(() => _results = store.campaignResults(c.id)),
                          child: Text('${snap.error} ${tr('Tap to try again.')}', style: const TextStyle(color: Pal.red)),
                        );
                      }
                      if (!snap.hasData) {
                        return const PaperCard(
                          child: SizedBox(height: 90, child: Center(child: CircularProgressIndicator(color: Pal.red))),
                        );
                      }
                      return _Results(results: snap.data!, kindLabel: kind?.countText);
                    },
                  ),
                  const SizedBox(height: 22),
                  StarTitle('${tr('Programmes')} (${progs.length})'),
                  const SizedBox(height: 10),
                  if (progs.isEmpty)
                    const PaperCard(
                      radius: 18,
                      child: Text('No programme for this campaign yet. Units choose it when they plan a programme.',
                          style: TextStyle(color: Pal.muted, height: 1.4)),
                    ),
                  for (final p in progs.take(20))
                    Padding(padding: const EdgeInsets.only(bottom: 10), child: ProgrammeRow(programme: p, unitId: '')),
                  if (canEnd) ...[
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      style: orgOutlinedButton,
                      icon: const Icon(Icons.flag_circle_outlined),
                      label: Text(tr('End the campaign today')),
                      onPressed: () async {
                        final ok = await showDialog<bool>(
                          context: context,
                          builder: (d) => AlertDialog(
                            title: Text(tr('End the campaign today?')),
                            content: Text(tr('Units can no longer add programmes to it. The results stay.')),
                            actions: [
                              TextButton(onPressed: () => Navigator.pop(d, false), child: Text(tr('Keep it'))),
                              FilledButton(
                                  style: orgFilledButton, onPressed: () => Navigator.pop(d, true), child: Text(tr('End it'))),
                            ],
                          ),
                        );
                        if (ok == true && context.mounted) {
                          await runMemberAction(context, () => store.endCampaign(c), done: tr('Campaign ended.'));
                        }
                      },
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      );
}

class _Results extends StatelessWidget {
  const _Results({required this.results, this.kindLabel});

  final MoCampaignResults results;
  final String? kindLabel;

  @override
  Widget build(BuildContext context) {
    final r = results;
    Widget stat(String n, String label) => Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(n, style: Pal.number(size: 24, color: Colors.white)),
              Text(label, style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 12)),
            ],
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
          decoration: BoxDecoration(gradient: Pal.hero, borderRadius: BorderRadius.circular(22), boxShadow: Pal.soft),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${r.unitsTookPart} ${tr('of')} ${r.unitsTotal} ${tr('units took part')}',
                style: Pal.serif(size: 19, color: Colors.white),
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: r.unitsTotal == 0 ? 0 : r.unitsTookPart / r.unitsTotal,
                  minHeight: 7,
                  backgroundColor: Colors.white.withValues(alpha: 0.2),
                  valueColor: const AlwaysStoppedAnimation(Colors.white),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  stat('${r.held}', tr('Held')),
                  stat('${r.tookPart}', tr('Took part')),
                  if (kindLabel != null && r.kindCount != null) stat('${r.kindCount}', kindLabel!),
                  stat('${r.planned}', tr('Coming up')),
                ],
              ),
            ],
          ),
        ),
        if (r.committees.length > 1) ...[
          const SizedBox(height: 18),
          const StarTitle('By committee'),
          const SizedBox(height: 10),
          PaperCard(
            radius: 18,
            child: Column(
              children: [
                for (final c in [...r.committees]..sort((a, b) => b.unitsTookPart.compareTo(a.unitsTookPart)))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(child: Text(c.name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5))),
                            Text('${c.unitsTookPart}/${c.unitsTotal} · ${c.held} ${tr('held')} · ${c.tookPart} ${tr('took part')}',
                                style: const TextStyle(color: Pal.muted, fontSize: 12)),
                          ],
                        ),
                        const SizedBox(height: 5),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(3),
                          child: LinearProgressIndicator(
                            value: c.unitsTotal == 0 ? 0 : c.unitsTookPart / c.unitsTotal,
                            minHeight: 5,
                            backgroundColor: Pal.cream,
                            valueColor: const AlwaysStoppedAnimation(Pal.red),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

// ----------------------------------------------------------- start sheet

class _StartSheet extends StatefulWidget {
  const _StartSheet({required this.unitId});

  final String unitId;

  @override
  State<_StartSheet> createState() => _StartSheetState();
}

class _StartSheetState extends State<_StartSheet> {
  final _title = TextEditingController();
  final _about = TextEditingController();
  String? _kind;
  DateTime _starts = DateTime.now();
  DateTime _ends = DateTime.now().add(const Duration(days: 30));

  @override
  void dispose() {
    _title.dispose();
    _about.dispose();
    super.dispose();
  }

  Future<void> _pick(bool start) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: start ? _starts : _ends,
      firstDate: start ? DateTime(now.year, now.month, now.day) : _starts,
      lastDate: now.add(const Duration(days: 400)),
    );
    if (picked == null) return;
    setState(() {
      if (start) {
        _starts = picked;
        if (_ends.isBefore(_starts)) _ends = _starts.add(const Duration(days: 30));
      } else {
        _ends = picked;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final store = MassOrgStore.instance;
    final unit = store.unit(widget.unitId);
    return OrgSheet(
      title: 'Start a campaign',
      subtitle: '${store.orgShort(unit.orgId)} · ${unit.label}',
      children: [
        TextField(
          controller: _title,
          maxLength: 80,
          textCapitalization: TextCapitalization.sentences,
          onChanged: (_) => setState(() {}),
          decoration: orgInput('Name of the campaign', icon: Icons.campaign_rounded),
        ),
        TextField(
          controller: _about,
          maxLength: 600,
          minLines: 2,
          maxLines: 5,
          textCapitalization: TextCapitalization.sentences,
          decoration: orgInput('What units should do', hint: 'For example: a camp in every unit; note how many gave blood'),
        ),
        Text(tr('Programme type (optional)'),
            style: const TextStyle(color: Pal.muted, fontWeight: FontWeight.w600, fontSize: 13)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final k in store.kindsFor(unit.orgId))
              ChoiceChip(
                label: Text(k.label),
                selected: _kind == k.key,
                showCheckmark: false,
                selectedColor: Pal.red,
                backgroundColor: Colors.white,
                side: BorderSide(color: _kind == k.key ? Pal.red : Pal.line),
                labelStyle: TextStyle(color: _kind == k.key ? Colors.white : Pal.ink, fontWeight: FontWeight.w600),
                onSelected: (_) => setState(() => _kind = _kind == k.key ? null : k.key),
              ),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: PickerField(
                icon: Icons.play_arrow_rounded,
                label: 'From',
                value: '${weekdayShort(_starts)}, ${formatDayMonth(_starts)}',
                onTap: () => _pick(true),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: PickerField(
                icon: Icons.flag_rounded,
                label: 'To',
                value: '${weekdayShort(_ends)}, ${formatDayMonth(_ends)}',
                onTap: () => _pick(false),
              ),
            ),
          ],
        ),
        const FormNote(
          icon: Icons.notifications_active_outlined,
          text: 'The secretaries, presidents and reporters of every committee below are told now.',
        ),
        const SizedBox(height: 14),
        SendButton(
          label: 'Start campaign',
          icon: Icons.campaign_rounded,
          ready: _title.text.trim().length >= 3,
          onPressed: () async {
            final navigator = Navigator.of(context);
            final ok = await runMemberAction(
              context,
              () => store.startCampaign(
                unitId: widget.unitId,
                title: _title.text.trim(),
                description: _about.text.trim(),
                kind: _kind,
                starts: _starts,
                ends: _ends,
              ),
              done: tr('Campaign started. The committees below have been told.'),
            );
            if (ok) navigator.pop();
          },
        ),
      ],
    );
  }
}
