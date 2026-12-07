import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../../l10n/l10n.dart';
import '../../organisation/org_ui.dart';
import '../../organisation/widgets/form_widgets.dart';
import '../geo_actions.dart';
import '../geo_models.dart';
import '../geo_repository.dart';
import '../geo_ui.dart';
import '../voters/voter_data.dart';
import '../voters/roll_upload_screen.dart';
import '../voters/voter_list_screen.dart';
import 'wards_screen.dart';

String _date(DateTime? d) => d == null ? '' : '${d.day.toString().padLeft(2, '0')}-${d.month.toString().padLeft(2, '0')}-${d.year}';

/// Assembly booths of one constituency that this person may see.
class BoothsScreen extends StatefulWidget {
  const BoothsScreen({super.key, required this.acId});

  final String acId;

  @override
  State<BoothsScreen> createState() => _BoothsScreenState();
}

class _BoothsScreenState extends State<BoothsScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final repo = GeoRepository.instance;
    return ListenableBuilder(
      listenable: repo,
      builder: (context, _) {
        final ac = repo.constituency(widget.acId);
        final q = _query.trim().toLowerCase();
        final booths = repo
            .boothsIn(widget.acId)
            .where((b) => q.isEmpty || '${b.partNumber}' == q || b.title.toLowerCase().contains(q))
            .toList();
        return GeoPage(
          title: ac == null ? 'Booths' : '${ac.name} booths',
          action: repo.canAddBoothIn(widget.acId)
              ? FloatingActionButton.extended(
                  backgroundColor: OrgColors.brandRed,
                  foregroundColor: Colors.white,
                  onPressed: () => showOrgSheet<void>(context, _AddBoothSheet(acId: widget.acId)),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Add booth'),
                )
              : null,
          children: [
            if (ac != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: OrgCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      GeoFact('Constituency', ac.label),
                      GeoFact('Lok Sabha', ac.pcName == null ? null : '${ac.pcNumber} – ${ac.pcName}'),
                      GeoFact('Booths added', '${repo.boothsIn(ac.id).length}'),
                      const GeoNote('Booth numbers come from the Election Commission roll. '
                          'Add a booth when you have its official roll PDF.'),
                    ],
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: OutlinedButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const RollUploadScreen()),
                ),
                icon: const Icon(Icons.upload_file_rounded),
                label: const Text('Upload roll PDFs (many at once)'),
                style: orgOutlinedButton,
              ),
            ),
            TextField(
              onChanged: (v) => setState(() => _query = v),
              keyboardType: TextInputType.text,
              decoration: orgInput('Find a booth by number or name', icon: Icons.search_rounded),
            ),
            const SizedBox(height: 12),
            if (booths.isEmpty)
              const EmptyHint(icon: Icons.how_to_vote_outlined, message: 'No booths added yet.')
            else
              for (final b in booths)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _BoothTile(booth: b),
                ),
          ],
        );
      },
    );
  }
}

class _BoothTile extends StatelessWidget {
  const _BoothTile({required this.booth});

  final GeoPart booth;

  @override
  Widget build(BuildContext context) {
    final repo = GeoRepository.instance;
    final roll = repo.latestRoll(booth.id);
    final links = repo.linksOfBooth(booth.id);
    return OrgCard(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => BoothDetailScreen(partId: booth.id)),
      ),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              color: OrgColors.info.withValues(alpha: 0.1),
            ),
            child: Text(
              '${booth.partNumber}',
              style: const TextStyle(color: OrgColors.info, fontSize: 16, fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  booth.title,
                  style: const TextStyle(color: OrgColors.text, fontSize: 14.5, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 10,
                  children: [
                    if (roll?.total != null) MetaText(icon: Icons.groups_outlined, text: '${roll!.total} electors'),
                    MetaText(
                      icon: Icons.link_rounded,
                      text: links.isEmpty ? 'No ward linked' : '${links.length} ward link',
                      color: links.isEmpty ? OrgColors.warning : null,
                    ),
                  ],
                ),
              ],
            ),
          ),
          GeoStatusPill(booth.status),
        ],
      ),
    );
  }
}

/// One Assembly booth: roll details, totals, roll PDFs and linked wards.
class BoothDetailScreen extends StatelessWidget {
  const BoothDetailScreen({super.key, required this.partId});

  final String partId;

  @override
  Widget build(BuildContext context) {
    final repo = GeoRepository.instance;
    return ListenableBuilder(
      listenable: repo,
      builder: (context, _) {
        final b = repo.part(partId);
        if (b == null) {
          return const GeoPage(
            title: 'Booth',
            children: [EmptyHint(icon: Icons.search_off_rounded, message: 'This booth is no longer listed.')],
          );
        }
        final ac = repo.constituency(b.acId);
        final lb = repo.localBody(b.localBodyId);
        final canEdit = repo.canEditPart(b);
        final canVerify = repo.canVerifyPart(b);
        final sections = repo.sectionsOf(b.id);
        final rolls = repo.rollsOf(b.id);
        final latest = rolls.firstOrNull;
        final links = repo.linksOfBooth(b.id);
        return GeoPage(
          title: 'Booth ${b.partNumber}',
          action: canEdit
              ? FloatingActionButton.extended(
                  backgroundColor: OrgColors.brandRed,
                  foregroundColor: Colors.white,
                  onPressed: () => showOrgSheet<void>(context, _AddRollSheet(booth: b)),
                  icon: const Icon(Icons.upload_file_rounded),
                  label: const Text('Add roll PDF'),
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
                          b.title,
                          style: const TextStyle(color: OrgColors.text, fontSize: 18, fontWeight: FontWeight.w800),
                        ),
                      ),
                      GeoStatusPill(b.status),
                    ],
                  ),
                  if (b.nameMl != null && b.nameEn != null)
                    Text(b.nameMl!, style: const TextStyle(color: OrgColors.muted, fontSize: 13)),
                  const SizedBox(height: 8),
                  GeoFact('Constituency', ac?.label),
                  GeoFact('Booth number', '${b.partNumber}'),
                  GeoFact('Local body', lb?.name),
                  GeoFact('Type', b.stationType),
                  GeoFact('Police station', b.policeStation),
                  GeoFact('Post office', [b.postOffice, b.pincode].whereType<String>().join(' ')),
                  if (b.auxiliaryCount > 0) GeoFact('Auxiliary booths', '${b.auxiliaryCount}'),
                  if (canVerify) ...[
                    const SizedBox(height: 8),
                    GeoReviewButtons(kind: GeoItemKind.booth, id: b.id, status: b.status),
                  ],
                ],
              ),
            ),
            if (latest?.total != null) ...[
              const SizedBox(height: 14),
              _TotalsCard(roll: latest!),
            ],
            const SizedBox(height: 14),
            VoterListButton(
              scope: VoterScope.booth(b.id),
              title: 'Booth ${b.partNumber} voters',
              subtitle: 'Search, filter, update and track house visits',
            ),
            if (ac != null) RollImportStatusLine(ac: ac.number, part: b.partNumber),
            if (sections.isNotEmpty) ...[
              const SizedBox(height: 22),
              const OrgSectionTitle('Areas in this booth'),
              const GeoNote('Sections printed on the roll cover.'),
              const SizedBox(height: 4),
              OrgCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final s in sections)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              width: 42,
                              child: Text('${s.number}',
                                  style: const TextStyle(color: OrgColors.brandRed, fontWeight: FontWeight.w800)),
                            ),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(s.nameEn ?? s.nameMl,
                                      style: const TextStyle(color: OrgColors.text, fontWeight: FontWeight.w600)),
                                  if (s.nameEn != null)
                                    Text(s.nameMl, style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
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
            const SizedBox(height: 22),
            const OrgSectionTitle('Wards linked to this booth'),
            const SizedBox(height: 6),
            if (links.isEmpty)
              const EmptyHint(icon: Icons.link_off_rounded, message: 'No ward linked yet. Link it from the ward.')
            else
              for (final m in links)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _WardLinkTile(link: m),
                ),
            const SizedBox(height: 12),
            const OrgSectionTitle('Roll PDFs'),
            const GeoNote('Official rolls only. The app keeps the cover details and totals; '
                'it does not read or store individual voters.', icon: Icons.lock_outline_rounded),
            const SizedBox(height: 6),
            if (rolls.isEmpty)
              const EmptyHint(icon: Icons.picture_as_pdf_outlined, message: 'No roll PDF yet.')
            else
              for (final r in rolls)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _RollCard(roll: r, canVerify: canVerify),
                ),
          ],
        );
      },
    );
  }
}

class _TotalsCard extends StatelessWidget {
  const _TotalsCard({required this.roll});

  final GeoRollDoc roll;

  @override
  Widget build(BuildContext context) {
    Widget box(String label, int? value, Color color) => Expanded(
          child: Column(
            children: [
              Text('${value ?? '–'}', style: TextStyle(color: color, fontSize: 21, fontWeight: FontWeight.w800)),
              Text(label, style: const TextStyle(color: OrgColors.muted, fontSize: 11.5)),
            ],
          ),
        );
    return OrgCard(
      child: Column(
        children: [
          Row(
            children: [
              box('Total electors', roll.total, OrgColors.brandRed),
              box('Men', roll.male, OrgColors.info),
              box('Women', roll.female, const Color(0xFF9E2F6E)),
              box('Third gender', roll.thirdGender, OrgColors.muted),
            ],
          ),
          const SizedBox(height: 8),
          GeoNote('From ${roll.rollType}${roll.publishedDate == null ? '' : ', published ${_date(roll.publishedDate)}'}.'),
        ],
      ),
    );
  }
}

class _WardLinkTile extends StatelessWidget {
  const _WardLinkTile({required this.link});

  final GeoMapping link;

  @override
  Widget build(BuildContext context) {
    final ward = GeoRepository.instance.ward(link.wardId);
    return OrgCard(
      onTap: ward == null
          ? null
          : () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => WardDetailScreen(wardId: ward.id)),
              ),
      child: Row(
        children: [
          const Icon(Icons.holiday_village_outlined, color: OrgColors.brandRed),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              ward == null ? 'Ward' : 'Ward ${ward.number} · ${ward.name}',
              style: const TextStyle(color: OrgColors.text, fontSize: 14.5, fontWeight: FontWeight.w700),
            ),
          ),
          GeoStatusPill(link.status),
        ],
      ),
    );
  }
}

class _RollCard extends StatelessWidget {
  const _RollCard({required this.roll, required this.canVerify});

  final GeoRollDoc roll;
  final bool canVerify;

  Future<void> _open(BuildContext context) async {
    try {
      final link = await GeoRepository.instance.rollLink(roll);
      if (context.mounted) await openGeoLink(context, link);
    } catch (e) {
      if (context.mounted) showOrgSnack(context, 'Could not open the PDF.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return OrgCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.picture_as_pdf_rounded, color: OrgColors.brandRed),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  roll.rollType,
                  style: const TextStyle(color: OrgColors.text, fontSize: 14.5, fontWeight: FontWeight.w700),
                ),
              ),
              GeoStatusPill(roll.status),
            ],
          ),
          const SizedBox(height: 6),
          GeoFact('Revision', [ '${roll.revisionYear}', roll.revisionLabel].whereType<String>().join(' · ')),
          GeoFact('Language', roll.language),
          GeoFact('Published', _date(roll.publishedDate)),
          GeoFact('Qualifying date', _date(roll.qualifyingDate)),
          GeoFact('File', roll.fileName),
          Row(
            children: [
              TextButton.icon(
                onPressed: () => _open(context),
                icon: const Icon(Icons.open_in_new_rounded, size: 18),
                label: Text(roll.storagePath == null ? 'Open portal' : 'Open PDF'),
                style: TextButton.styleFrom(foregroundColor: OrgColors.brandRed),
              ),
            ],
          ),
          if (canVerify && roll.status.needsReview)
            GeoReviewButtons(kind: GeoItemKind.roll, id: roll.id, status: roll.status),
        ],
      ),
    );
  }
}

class _AddBoothSheet extends StatefulWidget {
  const _AddBoothSheet({required this.acId});

  final String acId;

  @override
  State<_AddBoothSheet> createState() => _AddBoothSheetState();
}

class _AddBoothSheetState extends State<_AddBoothSheet> {
  final _number = TextEditingController();
  final _nameMl = TextEditingController();
  final _nameEn = TextEditingController();
  String? _localBodyId;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final lbs = _localBodies;
    if (lbs.length == 1) _localBodyId = lbs.first.id;
  }

  List<GeoLocalBody> get _localBodies {
    final repo = GeoRepository.instance;
    return [
      for (final lb in repo.localBodiesInScope)
        if (repo.constituenciesOf(lb.id).any((a) => a.id == widget.acId)) lb,
    ];
  }

  @override
  void dispose() {
    _number.dispose();
    _nameMl.dispose();
    _nameEn.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final n = int.tryParse(_number.text.trim());
    if (n == null || n <= 0) {
      showOrgSnack(context, 'Enter the booth number from the roll.');
      return;
    }
    if (_nameMl.text.trim().isEmpty && _nameEn.text.trim().isEmpty) {
      showOrgSnack(context, 'Enter the polling station name from the roll.');
      return;
    }
    setState(() => _saving = true);
    try {
      await GeoRepository.instance.addBooth(
        acId: widget.acId,
        partNumber: n,
        nameMl: _nameMl.text.trim().isEmpty ? _nameEn.text : _nameMl.text,
        nameEn: _nameEn.text,
        localBodyId: _localBodyId,
      );
      if (!mounted) return;
      Navigator.of(context).pop();
      showOrgSnack(context, 'Booth $n added. It waits for a verifier.');
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showOrgSnack(context, geoErrorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final lbs = _localBodies;
    return OrgSheet(
      title: 'Add a booth',
      subtitle: 'Copy the details from page 1 of the official roll.',
      children: [
        TextField(
          controller: _number,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: orgInput('Booth (part) number', icon: Icons.tag_rounded),
        ),
        const SizedBox(height: 12),
        TextField(controller: _nameMl, decoration: orgInput('Polling station name (Malayalam)', icon: Icons.translate_rounded)),
        const SizedBox(height: 12),
        TextField(controller: _nameEn, decoration: orgInput('Name in English (optional)', icon: Icons.school_outlined)),
        const SizedBox(height: 12),
        DropdownButtonFormField<String?>(
          initialValue: _localBodyId,
          isExpanded: true,
          decoration: orgInput('Panchayat on the roll', icon: Icons.holiday_village_outlined),
          items: [
            for (final lb in lbs) DropdownMenuItem<String?>(value: lb.id, child: Text(lb.name)),
          ],
          onChanged: (v) => setState(() => _localBodyId = v),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _saving ? null : _save,
          style: orgFilledButton,
          child: Text(_saving ? 'Saving…' : 'Add booth'),
        ),
      ],
    );
  }
}

/// Uploads an official roll PDF with its cover details and totals.
class _AddRollSheet extends StatefulWidget {
  const _AddRollSheet({required this.booth});

  final GeoPart booth;

  @override
  State<_AddRollSheet> createState() => _AddRollSheetState();
}

class _AddRollSheetState extends State<_AddRollSheet> {
  PlatformFile? _file;
  Uint8List? _bytes;
  final _year = TextEditingController(text: '${DateTime.now().year + 1}');
  final _type = TextEditingController(text: 'SSR Draft Roll ${DateTime.now().year + 1}');
  final _male = TextEditingController();
  final _female = TextEditingController();
  final _third = TextEditingController(text: '0');
  String _language = 'Malayalam';
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_year, _type, _male, _female, _third]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pick() async {
    PlatformFile? f;
    Uint8List? bytes;
    try {
      f = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: const ['pdf']);
      bytes = await f?.readAsBytes();
    } catch (error) {
      debugPrint('File picker failed: $error');
    }
    if (f == null || !mounted) return;
    if (bytes == null) {
      showOrgSnack(context, 'Could not read that file.');
      return;
    }
    if (bytes.length > 20 * 1024 * 1024) {
      showOrgSnack(context, 'That PDF is over 20 MB.');
      return;
    }
    final name = f.name;
    setState(() {
      _file = f;
      _bytes = bytes;
      // Election Commission file names carry year and type, e.g.
      // 2027-EROLLGEN-S11-47-SSR-DraftRoll-Revision1-MAL-185-WI.pdf
      final m = RegExp(r'^(\d{4})-EROLLGEN-S\d+-\d+-([A-Za-z]+)-([A-Za-z]+)').firstMatch(name);
      if (m != null) {
        _year.text = m.group(1)!;
        final kind = m.group(3)!.replaceAll('Roll', ' Roll');
        _type.text = '${m.group(2)} $kind ${m.group(1)}';
      }
      if (name.contains('-MAL-')) _language = 'Malayalam';
      if (name.contains('-ENG-')) _language = 'English';
    });
  }

  Future<void> _save() async {
    final f = _file;
    final bytes = _bytes;
    final year = int.tryParse(_year.text.trim());
    if (f == null || bytes == null) {
      showOrgSnack(context, 'Choose the roll PDF first.');
      return;
    }
    if (year == null || _type.text.trim().isEmpty) {
      showOrgSnack(context, 'Enter the revision year and roll type.');
      return;
    }
    setState(() => _saving = true);
    try {
      final queued = await GeoRepository.instance.addRoll(
        part: widget.booth,
        bytes: bytes,
        fileName: f.name,
        revisionYear: year,
        rollType: _type.text,
        language: _language,
        male: int.tryParse(_male.text.trim()),
        female: int.tryParse(_female.text.trim()),
        thirdGender: int.tryParse(_third.text.trim()),
      );
      if (!mounted) return;
      Navigator.of(context).pop();
      showOrgSnack(
        context,
        queued
            ? 'Roll PDF added. Its voters will be added by about ${rollClock(nextRollImportCheck())}.'
            : 'Roll PDF added. It waits for a verifier.',
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showOrgSnack(context, geoErrorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget number(TextEditingController c, String label) => Expanded(
          child: TextField(
            controller: c,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: orgInput(label),
          ),
        );
    return OrgSheet(
      title: 'Add roll PDF',
      subtitle: 'Booth ${widget.booth.partNumber} · ${widget.booth.title}',
      children: [
        OutlinedButton.icon(
          onPressed: _saving ? null : _pick,
          icon: const Icon(Icons.picture_as_pdf_rounded),
          label: Text(_file?.name ?? 'Choose the official PDF', overflow: TextOverflow.ellipsis),
          style: orgOutlinedButton,
        ),
        const GeoNote('Download it from the Election Commission portal (link on the Booths & wards page).'),
        const SizedBox(height: 10),
        Row(
          children: [
            SizedBox(
              width: 110,
              child: TextField(
                controller: _year,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: orgInput('Year'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(child: TextField(controller: _type, decoration: orgInput('Roll type'))),
          ],
        ),
        const SizedBox(height: 12),
        PillChoice(
          options: const ['Malayalam', 'English'],
          value: _language,
          onChanged: (v) => setState(() => _language = v),
        ),
        const SizedBox(height: 14),
        const Text(
          'Totals from the last page of the roll',
          style: TextStyle(color: OrgColors.text, fontSize: 13.5, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            number(_male, 'Men'),
            const SizedBox(width: 8),
            number(_female, 'Women'),
            const SizedBox(width: 8),
            number(_third, 'Third gender'),
          ],
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _saving ? null : _save,
          style: orgFilledButton,
          child: Text(_saving ? 'Uploading…' : 'Upload'),
        ),
      ],
    );
  }
}

/// Opens a voter list: booth, whole panchayat or ward.
class VoterListButton extends StatelessWidget {
  const VoterListButton({super.key, required this.scope, required this.title, required this.subtitle});

  final VoterScope scope;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return OrgCard(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => VoterListScreen(scope: scope, title: title)),
      ),
      borderColor: OrgColors.brandRed.withValues(alpha: 0.35),
      child: Row(
        children: [
          const Icon(Icons.groups_rounded, color: OrgColors.brandRed),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(color: OrgColors.text, fontSize: 15.5, fontWeight: FontWeight.w800)),
                Text(subtitle, style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
        ],
      ),
    );
  }
}
