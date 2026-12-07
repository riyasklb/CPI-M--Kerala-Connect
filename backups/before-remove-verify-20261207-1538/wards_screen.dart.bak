import 'package:flutter/material.dart' hide Text;

import '../../l10n/l10n.dart';
import '../../organisation/org_ui.dart';
import '../geo_actions.dart';
import '../geo_models.dart';
import '../geo_repository.dart';
import '../geo_ui.dart';
import '../voters/voter_data.dart';
import 'booths_screen.dart';

/// Every ward of one local body, with a filter box.
class WardsScreen extends StatefulWidget {
  const WardsScreen({super.key, required this.localBodyId});

  final String localBodyId;

  @override
  State<WardsScreen> createState() => _WardsScreenState();
}

class _WardsScreenState extends State<WardsScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final repo = GeoRepository.instance;
    return ListenableBuilder(
      listenable: repo,
      builder: (context, _) {
        final lb = repo.localBody(widget.localBodyId);
        final q = _query.trim().toLowerCase();
        final wards = repo
            .wardsOf(widget.localBodyId)
            .where((w) => q.isEmpty || w.name.toLowerCase().contains(q) || '${w.number}' == q)
            .toList();
        return GeoPage(
          title: lb == null ? 'Wards' : '${lb.name} wards',
          children: [
            if (lb != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: OrgCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      GeoFact('Local body', '${lb.name} ${lb.bodyType}'),
                      GeoFact('Block / taluk', [lb.block, lb.taluk].whereType<String>().join(' / ')),
                      GeoFact('SEC code', lb.secCode),
                      GeoFact('Wards', '${repo.wardsOf(lb.id).length}'),
                      GeoFact('Constituency', repo.constituenciesOf(lb.id).map((a) => a.label).join(', ')),
                      const GeoNote('Wards and polling stations are from the State Election Commission list.'),
                    ],
                  ),
                ),
              ),
            if (lb != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: VoterListButton(
                  scope: VoterScope.localBody(lb.id),
                  title: '${lb.name} voters',
                  subtitle: 'Whole panchayat: every booth added so far',
                ),
              ),
            TextField(
              onChanged: (v) => setState(() => _query = v),
              decoration: orgInput('Find a ward by name or number', icon: Icons.search_rounded),
            ),
            const SizedBox(height: 12),
            if (wards.isEmpty)
              const EmptyHint(icon: Icons.search_off_rounded, message: 'No wards match.')
            else
              for (final w in wards)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _WardTile(ward: w),
                ),
          ],
        );
      },
    );
  }
}

class _WardTile extends StatelessWidget {
  const _WardTile({required this.ward});

  final GeoWard ward;

  @override
  Widget build(BuildContext context) {
    final repo = GeoRepository.instance;
    final stations = repo.stationsOf(ward.id).length;
    final links = repo.linksOfWard(ward.id);
    return OrgCard(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => WardDetailScreen(wardId: ward.id)),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: OrgColors.brandRed.withValues(alpha: 0.09),
            ),
            child: Text(
              '${ward.number}',
              style: const TextStyle(color: OrgColors.brandRed, fontSize: 16, fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  ward.name,
                  style: const TextStyle(color: OrgColors.text, fontSize: 15, fontWeight: FontWeight.w700),
                ),
                if (ward.nameMl != null)
                  Text(ward.nameMl!, style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 10,
                  children: [
                    MetaText(icon: Icons.how_to_vote_outlined, text: '$stations polling stations'),
                    MetaText(
                      icon: Icons.link_rounded,
                      text: links.isEmpty ? 'No Assembly booth linked' : '${links.length} Assembly booth link',
                      color: links.isEmpty ? OrgColors.warning : null,
                    ),
                  ],
                ),
              ],
            ),
          ),
          GeoStatusPill(ward.status),
        ],
      ),
    );
  }
}

/// One ward: its SEC polling stations and the Assembly booths linked to it.
class WardDetailScreen extends StatelessWidget {
  const WardDetailScreen({super.key, required this.wardId});

  final String wardId;

  @override
  Widget build(BuildContext context) {
    final repo = GeoRepository.instance;
    return ListenableBuilder(
      listenable: repo,
      builder: (context, _) {
        final ward = repo.ward(wardId);
        if (ward == null) {
          return const GeoPage(
            title: 'Ward',
            children: [EmptyHint(icon: Icons.search_off_rounded, message: 'This ward is no longer listed.')],
          );
        }
        final lb = repo.localBody(ward.localBodyId);
        final canEdit = repo.canEditLocalBody(ward.localBodyId);
        final canVerify = repo.canVerifyLocalBody(ward.localBodyId);
        final stations = repo.stationsOf(ward.id);
        final links = repo.linksOfWard(ward.id);
        return GeoPage(
          title: 'Ward ${ward.number}',
          action: canEdit
              ? FloatingActionButton.extended(
                  backgroundColor: OrgColors.brandRed,
                  foregroundColor: Colors.white,
                  onPressed: () => showOrgSheet<void>(context, _SuggestBoothSheet(ward: ward)),
                  icon: const Icon(Icons.add_link_rounded),
                  label: const Text('Link a booth'),
                )
              : null,
          children: [
            OrgCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          ward.name,
                          style: const TextStyle(color: OrgColors.text, fontSize: 19, fontWeight: FontWeight.w800),
                        ),
                      ),
                      GeoStatusPill(ward.status),
                    ],
                  ),
                  const SizedBox(height: 6),
                  GeoFact('Malayalam name', ward.nameMl ?? '—'),
                  GeoFact('Ward code', ward.code),
                  GeoFact('Local body', lb?.name),
                  if (canEdit)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () => showOrgSheet<void>(context, _WardNameSheet(ward: ward)),
                        icon: const Icon(Icons.edit_rounded, size: 18),
                        label: const Text('Edit Malayalam name'),
                        style: TextButton.styleFrom(foregroundColor: OrgColors.brandRed),
                      ),
                    ),
                  if (canVerify) ...[
                    const SizedBox(height: 6),
                    GeoReviewButtons(kind: GeoItemKind.ward, id: ward.id, status: ward.status),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),
            VoterListButton(
              scope: VoterScope.ward(ward.id),
              title: 'Ward ${ward.number} voters',
              subtitle: 'From the State Election Commission ward roll',
            ),
            const SizedBox(height: 22),
            const OrgSectionTitle('Local-body polling stations'),
            const GeoNote('State Election Commission list, used for panchayat elections. '
                'Its numbers are not Assembly booth numbers.'),
            const SizedBox(height: 6),
            if (stations.isEmpty)
              const EmptyHint(icon: Icons.how_to_vote_outlined, message: 'No polling stations listed.')
            else
              for (final s in stations)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _StationCard(station: s, canVerify: canVerify),
                ),
            const SizedBox(height: 18),
            const OrgSectionTitle('Assembly booths for this ward'),
            const GeoNote('Election Commission booths used for Assembly and Lok Sabha elections. '
                'A ward can vote at more than one booth.'),
            const SizedBox(height: 6),
            if (links.isEmpty)
              EmptyHint(
                icon: Icons.link_off_rounded,
                message: canEdit
                    ? 'No booth linked yet. Use "Link a booth" to suggest one.'
                    : 'No booth linked yet.',
              )
            else
              for (final m in links)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _LinkCard(link: m, canVerify: repo.canVerifyMapping(m)),
                ),
          ],
        );
      },
    );
  }
}

class _StationCard extends StatelessWidget {
  const _StationCard({required this.station, required this.canVerify});

  final GeoStation station;
  final bool canVerify;

  @override
  Widget build(BuildContext context) {
    return OrgCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              TextPill(text: 'No. ${station.code}', color: OrgColors.brandRed),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  station.building ?? station.name,
                  style: const TextStyle(color: OrgColors.text, fontSize: 14.5, fontWeight: FontWeight.w700),
                ),
              ),
              GeoStatusPill(station.status),
            ],
          ),
          if (station.roomOrSide != null) ...[
            const SizedBox(height: 6),
            MetaText(icon: Icons.meeting_room_outlined, text: station.roomOrSide!),
          ],
          const SizedBox(height: 4),
          Text(station.name, style: const TextStyle(color: OrgColors.muted, fontSize: 11.5)),
          if (canVerify && station.status.needsReview) ...[
            const SizedBox(height: 10),
            GeoReviewButtons(kind: GeoItemKind.station, id: station.id, status: station.status),
          ],
        ],
      ),
    );
  }
}

class _LinkCard extends StatelessWidget {
  const _LinkCard({required this.link, required this.canVerify});

  final GeoMapping link;
  final bool canVerify;

  @override
  Widget build(BuildContext context) {
    final repo = GeoRepository.instance;
    final part = repo.part(link.partId);
    final source = repo.source(link.sourceId);
    return OrgCard(
      onTap: part == null
          ? null
          : () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => BoothDetailScreen(partId: part.id)),
              ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              TextPill(text: 'Booth ${part?.partNumber ?? '?'}', color: OrgColors.info),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  part?.title ?? 'Booth',
                  style: const TextStyle(color: OrgColors.text, fontSize: 14.5, fontWeight: FontWeight.w700),
                ),
              ),
              GeoStatusPill(link.status),
            ],
          ),
          if (link.evidence.isNotEmpty) GeoNote(link.evidence, icon: Icons.lightbulb_outline_rounded),
          if (link.status != GeoStatus.verified && link.missingEvidence.isNotEmpty)
            GeoNote(link.missingEvidence, icon: Icons.warning_amber_rounded),
          if (source != null) GeoNote('Confirmed by: ${source.title}', icon: Icons.verified_outlined),
          if (canVerify) ...[
            const SizedBox(height: 8),
            GeoReviewButtons(kind: GeoItemKind.link, id: link.id, status: link.status),
          ],
        ],
      ),
    );
  }
}

class _WardNameSheet extends StatefulWidget {
  const _WardNameSheet({required this.ward});

  final GeoWard ward;

  @override
  State<_WardNameSheet> createState() => _WardNameSheetState();
}

class _WardNameSheetState extends State<_WardNameSheet> {
  late final _name = TextEditingController(text: widget.ward.nameMl ?? '');
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await GeoRepository.instance.setWardNameMl(widget.ward, _name.text);
      if (!mounted) return;
      Navigator.of(context).pop();
      showOrgSnack(context, 'Saved.');
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showOrgSnack(context, geoErrorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = GeoRepository.instance;
    final sendsBack = widget.ward.status == GeoStatus.verified && !repo.canVerifyLocalBody(widget.ward.localBodyId);
    return OrgSheet(
      title: 'Malayalam name',
      subtitle: 'Ward ${widget.ward.number} · ${widget.ward.name}',
      children: [
        TextField(controller: _name, decoration: orgInput('Name in Malayalam', icon: Icons.translate_rounded)),
        if (sendsBack) const GeoNote('This ward is verified. Saving a change sends it back for checking.'),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _saving ? null : _save,
          style: orgFilledButton,
          child: Text(_saving ? 'Saving…' : 'Save'),
        ),
      ],
    );
  }
}

/// Suggests an Assembly booth for a ward, with the reason.
class _SuggestBoothSheet extends StatefulWidget {
  const _SuggestBoothSheet({required this.ward});

  final GeoWard ward;

  @override
  State<_SuggestBoothSheet> createState() => _SuggestBoothSheetState();
}

class _SuggestBoothSheetState extends State<_SuggestBoothSheet> {
  String? _partId;
  final _why = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _why.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_partId == null) return;
    if (_why.text.trim().isEmpty) {
      showOrgSnack(context, 'Say why this booth belongs to the ward.');
      return;
    }
    setState(() => _saving = true);
    try {
      await GeoRepository.instance.suggestLink(widget.ward.id, _partId!, _why.text);
      if (!mounted) return;
      Navigator.of(context).pop();
      showOrgSnack(context, 'Link suggested. It waits for a verifier.');
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showOrgSnack(context, geoErrorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = GeoRepository.instance;
    final linked = {for (final m in repo.linksOfWard(widget.ward.id)) m.partId};
    final booths = [
      for (final ac in repo.constituenciesOf(widget.ward.localBodyId))
        for (final b in repo.boothsIn(ac.id))
          if (!linked.contains(b.id)) b,
    ];
    return OrgSheet(
      title: 'Link an Assembly booth',
      subtitle: 'Ward ${widget.ward.number} · ${widget.ward.name}',
      children: [
        if (booths.isEmpty)
          const EmptyHint(
            icon: Icons.how_to_vote_outlined,
            message: 'No other booths added yet. Add the booth first under Assembly booths.',
          )
        else ...[
          DropdownButtonFormField<String>(
            initialValue: _partId,
            isExpanded: true,
            decoration: orgInput('Booth', icon: Icons.how_to_vote_rounded),
            items: [
              for (final b in booths)
                DropdownMenuItem(value: b.id, child: Text('${b.partNumber} – ${b.title}', overflow: TextOverflow.ellipsis)),
            ],
            onChanged: (v) => setState(() => _partId = v),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _why,
            minLines: 2,
            maxLines: 4,
            decoration: orgInput('Why (e.g. roll section name, same school)', icon: Icons.notes_rounded),
          ),
          const GeoNote('A suggestion is not a fact. It stays "Suggested" until a verifier checks it '
              'against an official document.'),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _saving || _partId == null ? null : _save,
            style: orgFilledButton,
            child: Text(_saving ? 'Saving…' : 'Suggest link'),
          ),
        ],
      ],
    );
  }
}
