import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../../app_features.dart';
import '../../l10n/l10n.dart';
import '../../organisation/org_ui.dart';
import '../../organisation/widgets/org_visuals.dart';
import '../../organisation/widgets/page_header.dart';
import '../geo_models.dart';
import '../geo_repository.dart';
import '../geo_ui.dart';
import '../voters/roll_upload_screen.dart';
import 'booths_screen.dart';
import 'wards_screen.dart';
import '../../home/party_style.dart' show Pal;

/// Booths & wards home: the person's areas, what waits for their check,
/// and where to get official roll PDFs.
///
/// It is the Party tab for someone whose only role is booths and wards
/// (Nasar, Arif), and a page opened from the Party tab for the State office.
class GeographyHomeScreen extends StatefulWidget {
  const GeographyHomeScreen({super.key, this.asPage = false});

  /// Opened on top of another screen (with a back button).
  final bool asPage;

  @override
  State<GeographyHomeScreen> createState() => _GeographyHomeScreenState();
}

class _GeographyHomeScreenState extends State<GeographyHomeScreen> {
  final _repo = GeoRepository.instance;
  bool _failed = false;
  String _query = '';

  /// With many local bodies (the State office sees all 1,034): the ones with
  /// booths or wards, or whatever the search finds.
  static const int _few = 20;

  List<GeoLocalBody> _shown(List<GeoLocalBody> all) {
    if (all.length <= _few) return all;
    final q = _query.trim().toLowerCase();
    if (q.isNotEmpty) return all.where((l) => GeoRepository.localBodyMatches(l, q)).take(_few).toList();
    final started = {
      for (final ac in _repo.constituenciesInScope)
        for (final b in _repo.boothsIn(ac.id))
          if (b.localBodyId != null) b.localBodyId!,
    };
    return all.where((l) => started.contains(l.id) || _repo.wardsOf(l.id).isNotEmpty).take(_few).toList();
  }

  @override
  void initState() {
    super.initState();
    if (!_repo.loaded) _refresh();
  }

  Future<void> _refresh() async {
    try {
      await _repo.load();
      if (mounted && _failed) setState(() => _failed = false);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _push(Widget page) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    final body = AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: ListenableBuilder(
        listenable: _repo,
        builder: (context, _) {
          final localBodies = _repo.localBodiesInScope;
          final acs = _repo.constituenciesInScope;
          var step = 0;
          Widget reveal(Widget child) => FadeSlideIn(index: step++, child: child);

          return RefreshIndicator(
            color: OrgColors.brandRed,
            onRefresh: _refresh,
            child: ListView(
              padding: const EdgeInsets.only(bottom: 130),
              children: [
                OrgPageHeader(
                  title: 'Booths & wards',
                  subtitle: _repo.areaNames.join(' · '),
                  icon: Icons.how_to_vote_rounded,
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (!_repo.loaded && !_failed)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 40),
                          child: SkeletonList(),
                        )
                      else if (_failed && !_repo.loaded)
                        OrgCard(
                          onTap: _refresh,
                          child: const EmptyHint(
                            icon: Icons.cloud_off_rounded,
                            message: 'Could not load booths and wards. Tap to try again.',
                          ),
                        )
                      else ...[
                        if (localBodies.isNotEmpty) ...[
                          reveal(const OrgSectionTitle('Local bodies and wards')),
                          const SizedBox(height: 10),
                          if (localBodies.length > _few) ...[
                            TextField(
                              onChanged: (v) => setState(() => _query = v),
                              decoration: orgInput('Find a panchayat, municipality or corporation',
                                  icon: Icons.search_rounded),
                            ),
                            const SizedBox(height: 10),
                            if (_shown(localBodies).isEmpty)
                              const EmptyHint(icon: Icons.location_off_outlined, message: 'No places match.'),
                          ],
                          for (final lb in _shown(localBodies))
                            Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: reveal(_LocalBodyCard(
                                localBody: lb,
                                onTap: () => _push(WardsScreen(localBodyId: lb.id)),
                              )),
                            ),
                          const SizedBox(height: 12),
                        ],
                        if (acs.isNotEmpty) ...[
                          reveal(const OrgSectionTitle('Assembly booths')),
                          const SizedBox(height: 10),
                          for (final ac in acs)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: reveal(_ConstituencyCard(
                                ac: ac,
                                onTap: () => _push(BoothsScreen(acId: ac.id)),
                              )),
                            ),
                          const SizedBox(height: 12),
                        ],
                        if (localBodies.isEmpty && acs.isEmpty)
                          const EmptyHint(
                            icon: Icons.map_outlined,
                            message: 'No areas are assigned to you yet. The State office assigns them.',
                          ),
                        if (AppFeatures.rollUpload) ...[
                          reveal(_UploadCard(onTap: () => _push(const RollUploadScreen()))),
                          const SizedBox(height: 10),
                          reveal(const _RollPortalCard()),
                        ],
                      ],
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
    if (!widget.asPage) return body;
    return Scaffold(
      backgroundColor: OrgColors.background,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: body,
    );
  }
}

class _LocalBodyCard extends StatelessWidget {
  const _LocalBodyCard({required this.localBody, required this.onTap});

  final GeoLocalBody localBody;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final repo = GeoRepository.instance;
    final wards = repo.wardsOf(localBody.id);
    final acs = repo.constituenciesOf(localBody.id).map((a) => a.name).join(', ');
    return OrgCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.holiday_village_rounded, color: OrgColors.brandRed),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      localBody.name,
                      style: const TextStyle(fontFamily: Pal.serifFont, fontFamilyFallback: Pal.serifFallback, letterSpacing: -0.3, color: OrgColors.text, fontSize: 17, fontWeight: FontWeight.w600),
                    ),
                    Text(
                      [repo.localBodyDetail(localBody), if (acs.isNotEmpty) '$acs constituency'].join(' · '),
                      style: const TextStyle(color: OrgColors.muted, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _Count(value: '${wards.length}', label: 'Wards'),
              _Count(value: '${repo.stationCountIn(localBody.id)}', label: 'Polling stations'),
              _Count(value: '${repo.boothsOfLocalBody(localBody.id).length}', label: 'Assembly booths'),
            ],
          ),
        ],
      ),
    );
  }
}

class _ConstituencyCard extends StatelessWidget {
  const _ConstituencyCard({required this.ac, required this.onTap});

  final GeoConstituency ac;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final booths = GeoRepository.instance.boothsIn(ac.id);
    return OrgCard(
      onTap: onTap,
      child: Row(
        children: [
          const Icon(Icons.how_to_vote_rounded, color: OrgColors.brandRed),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  ac.label,
                  style: const TextStyle(fontFamily: Pal.serifFont, fontFamilyFallback: Pal.serifFallback, letterSpacing: -0.3, color: OrgColors.text, fontSize: 17, fontWeight: FontWeight.w600),
                ),
                Text(
                  [
                    if (ac.pcName != null) '${ac.pcName} Lok Sabha',
                    '${booths.length} booths added',
                  ].join(' · '),
                  style: const TextStyle(color: OrgColors.muted, fontSize: 12.5),
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
        ],
      ),
    );
  }
}

class _Count extends StatelessWidget {
  const _Count({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value, style: const TextStyle(color: OrgColors.text, fontSize: 20, fontWeight: FontWeight.w700)),
          Text(label, style: const TextStyle(color: OrgColors.muted, fontSize: 11.5)),
        ],
      ),
    );
  }
}

class _UploadCard extends StatelessWidget {
  const _UploadCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return OrgCard(
      onTap: onTap,
      borderColor: OrgColors.brandRed.withValues(alpha: 0.35),
      child: const Row(
        children: [
          Icon(Icons.upload_file_rounded, color: OrgColors.brandRed),
          SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Upload roll PDFs',
                    style: TextStyle(color: OrgColors.text, fontSize: 15, fontWeight: FontWeight.w600)),
                Text('Many booths at once: booth details and voters load automatically',
                    style: TextStyle(color: OrgColors.muted, fontSize: 12.5)),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
        ],
      ),
    );
  }
}

class _RollPortalCard extends StatelessWidget {
  const _RollPortalCard();

  @override
  Widget build(BuildContext context) {
    return OrgCard(
      onTap: () => openGeoLink(context, GeoRepository.eciRollPortal),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.picture_as_pdf_rounded, color: OrgColors.info),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Get official roll PDFs',
                  style: TextStyle(color: OrgColors.text, fontSize: 15, fontWeight: FontWeight.w600),
                ),
              ),
              Icon(Icons.open_in_new_rounded, color: OrgColors.muted, size: 18),
            ],
          ),
          SizedBox(height: 8),
          Text(
            'Election Commission portal: choose Kerala, year, roll type, district, constituency, '
            'language and booth number, then type the code shown (CAPTCHA). Upload the PDF to the booth here.',
            style: TextStyle(color: OrgColors.muted, fontSize: 12.5, height: 1.45),
          ),
        ],
      ),
    );
  }
}
