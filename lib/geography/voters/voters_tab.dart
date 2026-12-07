import 'package:cpim_digital_connect/geography/geo_ui.dart';
import 'package:flutter/material.dart' hide Text;

import '../../app_features.dart';
import '../../l10n/l10n.dart';
import '../../organisation/data/org_repository.dart';
import '../../organisation/data/org_session.dart';
import '../../organisation/org_ui.dart';
import '../../organisation/widgets/org_visuals.dart' show FadeSlideIn;
import '../../organisation/widgets/page_header.dart';
import '../geo_repository.dart';
import '../screens/geography_home_screen.dart';
import 'roll_upload_screen.dart';
import 'sample_overview.dart';
import 'voter_data.dart';
import 'voter_field_map.dart';
import 'voter_list_screen.dart';
import 'voter_overview_screen.dart';
import 'voter_update_screen.dart';
import 'voter_widgets.dart';

/// The Voters tab: everything about voters in one place, apart from the
/// committee work on the Party tab.
///
/// Top: your numbers and "Find a voter". Then the Kerala map (State office),
/// your booths, tools and the latest house-visit updates.
class VotersTab extends StatefulWidget {
  const VotersTab({super.key});

  @override
  State<VotersTab> createState() => _VotersTabState();
}

class _VotersTabState extends State<VotersTab> {
  List<BoothOverview>? _booths;
  List<WardOverview> _wards = const [];
  List<RecentUpdate> _recent = const [];
  SampleOverview? _demo;
  bool _failed = false;
  bool _sample = AppFeatures.voterOverviewSample;

  bool get _isOffice => OrgRepository.instance.isStateOffice(OrgSession.instance.memberId);

  /// Ward and booth links waiting for this person's check.
  int get _waiting {
    final geo = GeoRepository.instance;
    return geo.loaded && geo.isVerifier ? geo.reviewQueue.length : 0;
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await Future.wait([
        VoterOverviewData.booths(),
        VoterOverviewData.wards(),
        VoterOverviewData.recent(limit: 8),
      ]);
      if (!mounted) return;
      final booths = r[0] as List<BoothOverview>;
      final wards = r[1] as List<WardOverview>;
      setState(() {
        _booths = booths;
        _wards = wards;
        _recent = r[2] as List<RecentUpdate>;
        _demo = AppFeatures.voterOverviewSample && _isOffice
            ? SampleOverview.build(real: booths, realWards: wards)
            : null;
        _failed = false;
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _push(Widget page) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
    if (mounted) _load();
  }

  void _openBooth(BoothOverview b) =>
      _push(VoterListScreen(scope: VoterScope.booth(b.partId), title: 'Booth ${b.partNumber} voters'));

  Future<void> _openUpdate(RecentUpdate u) async {
    final v = await VoterOverviewData.voter(u);
    if (!mounted) return;
    if (v == null) {
      showOrgSnack(context, 'Could not open this voter.');
      return;
    }
    if (await VoterUpdateScreen.open(context, [v], 0)) _load();
  }

  /// Search the voters of one local body (or booth). With one area, straight
  /// in; with several, pick first.
  Future<void> _findVoter() async {
    final booths = _booths ?? const <BoothOverview>[];
    final areas = <String, (VoterScope, String, String)>{};
    for (final b in booths) {
      if (b.localBodyId != null) {
        final name = b.localBodyName ?? tr('Local body');
        areas.putIfAbsent('lb:${b.localBodyId}',
            () => (VoterScope.localBody(b.localBodyId!), '$name voters', '${b.acNumber} ${b.acName}'));
      } else {
        areas.putIfAbsent('b:${b.partId}',
            () => (VoterScope.booth(b.partId), 'Booth ${b.partNumber} voters', '${b.acNumber} ${b.acName}'));
      }
    }
    if (areas.isEmpty) {
      showOrgSnack(context, 'No voter lists are loaded in your areas yet.');
      return;
    }
    final pick = areas.length == 1
        ? areas.values.first
        : await showOrgSheet<(VoterScope, String, String)>(
            context,
            OrgSheet(
              title: 'Search in',
              children: [
                for (final a in areas.values)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.location_city_rounded, color: OrgColors.brandRed),
                    title: Text(a.$2, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(a.$3),
                    onTap: () => Navigator.of(context).pop(a),
                  ),
              ],
            ),
          );
    if (pick != null && mounted) _push(VoterListScreen(scope: pick.$1, title: pick.$2));
  }

  @override
  Widget build(BuildContext context) {
    final booths = _booths;
    final t = OverviewTotals(booths ?? const []);
    var step = 0;
    Widget reveal(Widget child) => FadeSlideIn(index: step++, child: child);
    return RefreshIndicator(
      color: OrgColors.brandRed,
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 130),
        children: [
          OrgPageHeader(
            title: 'Voters',
            subtitle: _isOffice ? 'Kerala · voter lists and house visits' : 'Your booths and house visits',
            icon: Icons.how_to_vote_rounded,
            bottom: _HeaderBottom(t: booths == null ? null : t, onFind: _findVoter),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (booths == null && !_failed)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 40),
                    child: Center(child: CircularProgressIndicator(color: OrgColors.brandRed)),
                  )
                else if (booths == null)
                  OrgCard(
                    onTap: _load,
                    child: const EmptyHint(
                      icon: Icons.cloud_off_rounded,
                      message: 'Could not load voters. Tap to try again.',
                    ),
                  )
                else ...[
                  if (_isOffice) ...[
                    reveal(_mapSection(booths)),
                    const SizedBox(height: 22),
                  ],
                  reveal(OrgSectionTitle(
                    'Your booths',
                    trailing: booths.isEmpty
                        ? null
                        : TextButton(
                            onPressed: () => _push(const VoterOverviewScreen(sample: false)),
                            child: const Text('Full overview',
                                style: TextStyle(color: OrgColors.brandRed, fontWeight: FontWeight.w700)),
                          ),
                  )),
                  const SizedBox(height: 10),
                  if (booths.isEmpty)
                    reveal(const EmptyHint(
                      icon: Icons.how_to_vote_outlined,
                      message: 'No voter lists are loaded in your areas yet. Upload roll PDFs below.',
                    ))
                  else
                    for (final b in _myBooths(booths))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: reveal(_BoothTile(booth: b, onTap: () => _openBooth(b))),
                      ),
                  if (booths.length > 6)
                    TextButton(
                      onPressed: () => _push(const VoterOverviewScreen(sample: false)),
                      child: Text('See all ${booths.length} booths',
                          style: const TextStyle(color: OrgColors.brandRed, fontWeight: FontWeight.w700)),
                    ),
                  const SizedBox(height: 18),
                  reveal(const OrgSectionTitle('Tools')),
                  const SizedBox(height: 10),
                  reveal(Row(
                    children: [
                      Expanded(
                        child: _ToolTile(
                          icon: Icons.upload_file_rounded,
                          title: 'Upload rolls',
                          subtitle: 'Add roll PDFs for booths',
                          onTap: () => _push(const RollUploadScreen()),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _ToolTile(
                          icon: Icons.map_rounded,
                          title: 'Booths & wards',
                          subtitle: _waiting > 0 ? '$_waiting waiting for your check' : 'Polling stations, ward links',
                          highlight: _waiting > 0,
                          onTap: () => _push(const GeographyHomeScreen(asPage: true)),
                        ),
                      ),
                    ],
                  )),
                  const SizedBox(height: 22),
                  reveal(const OrgSectionTitle('Latest updates')),
                  const SizedBox(height: 10),
                  if (_recent.isEmpty)
                    reveal(const EmptyHint(
                      icon: Icons.history_rounded,
                      message: 'Updates from house visits will show here.',
                    ))
                  else
                    for (final u in _recent)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: reveal(VoterRecentTile(update: u, onTap: () => _openUpdate(u))),
                      ),
                  const SizedBox(height: 8),
                  const GeoNote(
                    'Leaning is only what a worker saw or heard in person, never guessed from a name or '
                    'community. Every voter list opened is recorded.',
                    icon: Icons.lock_outline_rounded,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Least updated first: where work is needed.
  List<BoothOverview> _myBooths(List<BoothOverview> all) {
    final l = [...all]..sort((a, b) => a.progress.compareTo(b.progress));
    return l.take(6).toList();
  }

  Widget _mapSection(List<BoothOverview> real) {
    final sample = _sample && _demo != null;
    final source = sample ? _demo!.booths : real;
    final groups = <String, List<BoothOverview>>{};
    final names = <String, String>{};
    for (final b in source) {
      final key = fieldMapKey(b.districtName);
      groups.putIfAbsent(key, () => []).add(b);
      names[key] = b.districtName ?? key;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(child: OrgSectionTitle('Across Kerala')),
            if (_demo != null) VoterDataSwitch(sample: sample, onChanged: (v) => setState(() => _sample = v)),
          ],
        ),
        const SizedBox(height: 10),
        if (sample) ...[
          const VoterSampleBanner(),
          const SizedBox(height: 10),
        ],
        VoterFieldMap(
          key: ValueKey(sample),
          sample: sample,
          districts: {for (final e in groups.entries) e.key: OverviewTotals(e.value)},
          names: names,
          onOpen: (key) => _push(VoterOverviewScreen(startDistrict: key, sample: sample)),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () => _push(VoterOverviewScreen(sample: sample)),
          icon: const Icon(Icons.insights_rounded),
          label: const Text('Open the full overview'),
          style: orgOutlinedButton,
        ),
      ],
    );
  }
}

/// Numbers in the red header, and the search pill.
class _HeaderBottom extends StatelessWidget {
  const _HeaderBottom({required this.t, required this.onFind});

  final OverviewTotals? t;
  final VoidCallback onFind;

  @override
  Widget build(BuildContext context) {
    final t = this.t;
    Widget stat(String value, String label) => Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(value, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
              Text(label, style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 11.5)),
            ],
          ),
        );
    final pct = t == null || t.total == 0 ? 0 : (t.updated * 100 / t.total).round();
    final withUs = t == null || t.assessed == 0 ? null : (t.withUs * 100 / t.assessed).round();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            stat(t == null ? '–' : fieldNumber(t.total), 'Voters'),
            stat(t == null ? '–' : '${t.booths}', 'Booths'),
            stat(t == null ? '–' : '$pct%', 'Updated'),
            stat(withUs == null ? '–' : '$withUs%', 'With us'),
          ],
        ),
        if (t != null && t.total > 0) ...[
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: t.updated / t.total,
              minHeight: 5,
              backgroundColor: Colors.white.withValues(alpha: 0.18),
              color: const Color(0xFFFFD27A),
            ),
          ),
        ],
        const SizedBox(height: 14),
        Material(
          color: Colors.white,
          shape: const StadiumBorder(),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: onFind,
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  Icon(Icons.search_rounded, color: OrgColors.brandRed),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text('Find a voter: name, house, ID or phone',
                        style: TextStyle(color: OrgColors.muted, fontSize: 14)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _BoothTile extends StatelessWidget {
  const _BoothTile({required this.booth, required this.onTap});

  final BoothOverview booth;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final b = booth;
    return OrgCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: OrgColors.brandRed.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text('${b.partNumber}',
                    style: const TextStyle(color: OrgColors.brandRed, fontSize: 16, fontWeight: FontWeight.w900)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(b.stationName ?? 'Booth ${b.partNumber}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w700)),
                    Text(
                      [
                        if (b.localBodyName != null) b.localBodyName!,
                        '${b.total} voters',
                        if (b.lastUpdate != null) tr(voterDay(b.lastUpdate!)),
                      ].join(' · '),
                      style: const TextStyle(color: OrgColors.muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
            ],
          ),
          const SizedBox(height: 10),
          UpdateProgress(done: b.updated, total: b.total, compact: true),
        ],
      ),
    );
  }
}

class _ToolTile extends StatelessWidget {
  const _ToolTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.highlight = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool highlight;

  @override
  Widget build(BuildContext context) => OrgCard(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: OrgColors.brandRed),
            const SizedBox(height: 8),
            Text(title, style: const TextStyle(color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w800)),
            Text(subtitle,
                maxLines: 2,
                style: TextStyle(
                  color: highlight ? OrgColors.warning : OrgColors.muted,
                  fontSize: 11.5,
                  height: 1.25,
                  fontWeight: highlight ? FontWeight.w700 : FontWeight.w400,
                )),
          ],
        ),
      );
}
