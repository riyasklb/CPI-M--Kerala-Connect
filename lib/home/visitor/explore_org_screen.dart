import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../../organisation/data/org_models.dart';
import '../../organisation/data/org_repository.dart';
import '../../organisation/org_ui.dart';
import '../../organisation/screens/membership_screen.dart';
import '../../l10n/l10n.dart';
import '../public_content.dart';
import 'leadership_screen.dart';
import 'news_feed_screen.dart' show PublicationStrip, SocialRow;
import 'visitor_widgets.dart';

// "Explore the party" for visitors: how the CPI(M) is organised, Kerala's
// committees (browsable down to the branches), the leadership, party
// offices, the party's story and where to read more.
//
// Facts are from cpim.org (About us, Party Constitution, Leadership,
// Contact us), written in our own words.

const String _cpimAbout = 'https://cpim.org/page-about-us/';
const String _cpimProgramme = 'https://cpim.org/party-programme/';
const String _cpimConstitution = 'https://cpim.org/party-constitution/';
const String _cpimKerala = 'https://www.cpimkerala.org';

/// Visitor tab: explore the party's organisation and offices.
class ExploreOrganisationScreen extends StatelessWidget {
  const ExploreOrganisationScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return ColoredBox(
      color: OrgColors.background,
      child: ListenableBuilder(
        listenable: Listenable.merge([OrgRepository.instance, PublicContent.instance]),
        builder: (context, _) {
          final repo = OrgRepository.instance;
          return ListView(
            padding: EdgeInsets.only(bottom: 110 + bottom),
            children: [
              const VisitorHeader(
                image: 'assets/images/leaders_rally.jpg',
                eyebrow: 'Our organisation',
                title: 'Explore the party',
                subtitle: 'How the CPI(M) is organised, from the Party Congress to your local branch.',
              ),
              const SizedBox(height: 14),
              const _FactStrip(),
              const _FindCommitteeBar(),
              if (repo.isLoaded) ...[
                const VisitorSectionTitle('Committees in Kerala'),
                _StateCommitteeCard(unit: repo.root),
                const SizedBox(height: 12),
                _DistrictGrid(districts: repo.unitsAt(OrgLevel.district)),
              ],
              const VisitorSectionTitle('How the party is organised'),
              const _StructureLadder(),
              const SizedBox(height: 6),
              const _PrinciplesRow(),
              if (PublicContent.instance.leaders.isNotEmpty) ...[
                VisitorSectionTitle(
                  'Leadership',
                  action: 'Full list',
                  onAction: () => openLeadership(context),
                ),
                _LeaderStrip(leaders: PublicContent.instance.leaders),
              ],
              if (PublicContent.instance.leadersIn('district').isNotEmpty) ...[
                const SizedBox(height: 12),
                const _DistrictOfficesBanner(),
              ],
              const VisitorSectionTitle('Party offices'),
              if (repo.isLoaded && !repo.root.office.isEmpty)
                _OfficeCard(
                  title: repo.root.office.name,
                  subtitle: repo.root.name,
                  office: repo.root.office,
                  highlight: true,
                ),
              const _OfficeCard(
                title: 'A. K. Gopalan Bhawan',
                subtitle: 'Central Committee, New Delhi',
                office: UnitOffice(
                  address: '27-29 Bhai Vir Singh Marg, New Delhi 110 001',
                  phone: '011 23344918',
                  email: 'cc@cpim.org',
                  website: 'https://cpim.org',
                ),
              ),
              if (PublicContent.instance.documents.isNotEmpty) ...[
                VisitorSectionTitle(
                  'Party documents',
                  action: 'See all',
                  onAction: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const DocumentsScreen()),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(
                    children: [
                      for (final d in PublicContent.instance.documents.take(3)) DocumentTile(doc: d),
                    ],
                  ),
                ),
              ],
              const VisitorSectionTitle('Roots in Kerala'),
              const _RootsCard(),
              const VisitorSectionTitle('Our journey'),
              const _Timeline(),
              const VisitorSectionTitle('Remembering our martyrs'),
              const _Martyrs(),
              const VisitorSectionTitle('Read the party press'),
              const PublicationStrip(),
              const VisitorSectionTitle('Follow CPI(M) Kerala'),
              const SocialRow(),
              const VisitorSectionTitle('Read more'),
              const _ReadMore(),
            ],
          );
        },
      ),
    );
  }
}

// ------------------------------------------------------------------ facts

class _FactStrip extends StatelessWidget {
  const _FactStrip();

  @override
  Widget build(BuildContext context) {
    // Party-wide figures (cpim.org): founded 1964, about 9.86 lakh members
    // in 2021. Kerala has a committee for each of its 14 districts.
    final facts = [
      (value: 1964, suffix: '', label: 'Founded', icon: Icons.flag_rounded),
      (value: 9.86, suffix: ' lakh', label: 'Members in India', icon: Icons.groups_rounded),
      (value: 14, suffix: '', label: 'District committees in Kerala', icon: Icons.location_city_rounded),
    ];
    return SizedBox(
      height: 112,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: facts.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (context, i) {
          final f = facts[i];
          return Container(
            width: 150,
            padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: OrgColors.line),
              boxShadow: [
                BoxShadow(
                  color: OrgColors.deepRed.withValues(alpha: 0.06),
                  blurRadius: 14,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(f.icon, color: OrgColors.brandRed, size: 20),
                const Spacer(),
                // Counts up when the tab opens.
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: f.value.toDouble()),
                  duration: Duration(milliseconds: 900 + i * 250),
                  curve: Curves.easeOutCubic,
                  builder: (context, v, _) => Text(
                    f.value is int ? '${v.round()}${f.suffix}' : '${v.toStringAsFixed(2)}${f.suffix}',
                    style: const TextStyle(
                      color: OrgColors.text,
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      height: 1.1,
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  f.label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: OrgColors.muted, fontSize: 11.5, height: 1.25),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

// ------------------------------------------------------------------ search

class _FindCommitteeBar extends StatelessWidget {
  const _FindCommitteeBar();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(30),
        child: InkWell(
          borderRadius: BorderRadius.circular(30),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const CommitteeSearchScreen()),
          ),
          child: Container(
            height: 50,
            padding: const EdgeInsets.symmetric(horizontal: 18),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(30),
              border: Border.all(color: OrgColors.line),
            ),
            child: const Row(
              children: [
                Icon(Icons.search_rounded, color: OrgColors.brandRed),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Find your committee or branch',
                    style: TextStyle(color: OrgColors.muted, fontSize: 14.5),
                  ),
                ),
                Icon(Icons.place_outlined, color: OrgColors.muted, size: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Search committees and branches by name or place.
class CommitteeSearchScreen extends StatefulWidget {
  const CommitteeSearchScreen({super.key});

  @override
  State<CommitteeSearchScreen> createState() => _CommitteeSearchScreenState();
}

class _CommitteeSearchScreenState extends State<CommitteeSearchScreen> {
  final _q = TextEditingController();

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final results = OrgRepository.instance.search(_q.text).units;
    return Scaffold(
      backgroundColor: OrgColors.background,
      appBar: AppBar(
        backgroundColor: OrgColors.background,
        surfaceTintColor: Colors.transparent,
        titleSpacing: 0,
        title: TextField(
          controller: _q,
          autofocus: true,
          textInputAction: TextInputAction.search,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            hintText: tr('Place, committee or branch'),
            border: InputBorder.none,
          ),
        ),
        actions: [
          if (_q.text.isNotEmpty)
            IconButton(
              tooltip: tr('Clear'),
              onPressed: () => setState(_q.clear),
              icon: const Icon(Icons.close_rounded),
            ),
        ],
      ),
      body: _q.text.trim().isEmpty
          ? const Padding(
              padding: EdgeInsets.all(24),
              child: EmptyHint(
                icon: Icons.travel_explore_rounded,
                message: 'Type a place, such as Kochi or Kannur, to find its committee.',
              ),
            )
          : results.isEmpty
              ? const Padding(
                  padding: EdgeInsets.all(24),
                  child: EmptyHint(icon: Icons.search_off_rounded, message: 'Nothing found.'),
                )
              : ListView.separated(
                  padding: EdgeInsets.fromLTRB(16, 8, 16, 24 + MediaQuery.paddingOf(context).bottom),
                  itemCount: results.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, i) => _UnitRow(unit: results[i], showPath: true),
                ),
    );
  }
}

void openCommittee(BuildContext context, OrgUnit unit) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => CommitteeScreen(unitId: unit.id)),
  );
}

// ---------------------------------------------------------- Kerala tree

class _StateCommitteeCard extends StatelessWidget {
  const _StateCommitteeCard({required this.unit});

  final OrgUnit unit;

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: GestureDetector(
        onTap: () => openCommittee(context, unit),
        child: Container(
          height: 150,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFD01414), Color(0xFF8E0606), Color(0xFF4E0202)],
            ),
            boxShadow: [
              BoxShadow(
                color: OrgColors.deepRed.withValues(alpha: 0.28),
                blurRadius: 20,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Stack(
            children: [
              Positioned(
                right: -26,
                bottom: -30,
                child: Opacity(
                  opacity: 0.14,
                  child: Image.asset('assets/images/cpim_emblem.png', width: 170),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const LevelBadge(level: OrgLevel.state, onDark: true, long: true),
                    const Spacer(),
                    Text(
                      unit.name,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 21,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            unit.office.name.isNotEmpty
                                ? '${unit.office.name} · ${unit.place}'
                                : unit.place,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.85),
                              fontSize: 13,
                            ),
                          ),
                        ),
                        Text(
                          '${repo.childrenOf(unit.id).length} districts',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Icon(Icons.arrow_forward_rounded, color: Colors.white, size: 18),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DistrictGrid extends StatelessWidget {
  const _DistrictGrid({required this.districts});

  final List<OrgUnit> districts;

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        mainAxisExtent: 76,
      ),
      itemCount: districts.length,
      itemBuilder: (context, i) {
        final d = districts[i];
        final areas = repo.childrenOf(d.id).length;
        // Pops in one after another when the tab opens.
        return TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: Duration(milliseconds: 350 + i * 45),
          curve: Curves.easeOutCubic,
          builder: (context, v, child) => Opacity(
            opacity: v,
            child: Transform.translate(offset: Offset(0, 14 * (1 - v)), child: child),
          ),
          child: Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => openCommittee(context, d),
              child: Container(
                padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: OrgColors.line),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: OrgLevel.district.color.withValues(alpha: 0.10),
                      ),
                      child: Icon(OrgLevel.district.icon, color: OrgLevel.district.color, size: 19),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Long names (Thiruvananthapuram) shrink to fit.
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              d.place,
                              maxLines: 1,
                              style: const TextStyle(
                                color: OrgColors.text,
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            areas == 1 ? '1 area committee' : '$areas area committees',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: OrgColors.muted, fontSize: 11.5),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// One committee in a list: level icon, name, place (and where it sits).
class _UnitRow extends StatelessWidget {
  const _UnitRow({required this.unit, this.showPath = false});

  final OrgUnit unit;
  final bool showPath;

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final below = repo.childrenOf(unit.id).length;
    final parent = unit.parentId != null && repo.hasUnit(unit.parentId!)
        ? repo.unit(unit.parentId!)
        : null;
    final sub = [
      if (showPath && parent != null) parent.name else unit.place,
      if (below > 0 && unit.level.below != null)
        below == 1 ? '1 ${unit.level.below!.title}' : '$below ${unit.level.below!.plural}',
    ].join(' · ');
    return OrgCard(
      onTap: () => openCommittee(context, unit),
      padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: unit.level.color.withValues(alpha: 0.10),
            ),
            child: Icon(unit.level.icon, color: unit.level.color, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  unit.name,
                  style: const TextStyle(
                    color: OrgColors.text,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(sub, style: const TextStyle(color: OrgColors.muted, fontSize: 12)),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
        ],
      ),
    );
  }
}

/// A committee's public page: where it sits, its office, the committees
/// under it, and how to get involved there.
class CommitteeScreen extends StatelessWidget {
  const CommitteeScreen({super.key, required this.unitId});

  final String unitId;

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final unit = repo.unit(unitId);
    final path = repo.pathTo(unitId);
    final children = repo.childrenOf(unitId);
    final top = MediaQuery.paddingOf(context).top;
    final color = unit.level.color;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: OrgColors.background,
        body: ListView(
          padding: EdgeInsets.only(bottom: 32 + MediaQuery.paddingOf(context).bottom),
          children: [
            Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                borderRadius: const BorderRadius.vertical(bottom: Radius.circular(28)),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color.lerp(color, Colors.white, 0.08)!, Color.lerp(color, Colors.black, 0.45)!],
                ),
              ),
              child: Stack(
                children: [
                  Positioned(
                    right: -40,
                    bottom: -40,
                    child: Icon(unit.level.icon, size: 200, color: Colors.white.withValues(alpha: 0.08)),
                  ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(4, top + 2, 20, 22),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        IconButton(
                          tooltip: tr('Back'),
                          onPressed: () => Navigator.of(context).maybePop(),
                          icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
                        ),
                        Padding(
                          padding: const EdgeInsets.only(left: 16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              LevelBadge(level: unit.level, onDark: true, long: true),
                              const SizedBox(height: 10),
                              Text(
                                unit.name,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 24,
                                  fontWeight: FontWeight.w800,
                                  height: 1.15,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                unit.place,
                                style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 14),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            // Where it sits: tap a step to go up.
            if (path.length > 1)
              SizedBox(
                height: 52,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  itemCount: path.length,
                  separatorBuilder: (_, __) => const Icon(Icons.chevron_right_rounded, color: OrgColors.muted, size: 18),
                  itemBuilder: (context, i) {
                    final u = path[i];
                    final here = u.id == unitId;
                    return GestureDetector(
                      onTap: here
                          ? null
                          : () => Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
                                builder: (_) => CommitteeScreen(unitId: u.id),
                              )),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: here ? u.level.color.withValues(alpha: 0.12) : Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: here ? u.level.color.withValues(alpha: 0.3) : OrgColors.line),
                        ),
                        child: Text(
                          u.level == OrgLevel.state ? 'Kerala' : u.place,
                          style: TextStyle(
                            color: here ? u.level.color : OrgColors.text,
                            fontWeight: here ? FontWeight.w700 : FontWeight.w500,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: OrgCard(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.info_outline_rounded, color: color, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _levelAbout(unit.level),
                        style: const TextStyle(color: OrgColors.text, fontSize: 13.5, height: 1.5),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (_secretaryFor(unit) case final sec?) ...[
              const VisitorSectionTitle('Secretary'),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: OrgCard(
                  child: Row(
                    children: [
                      GestureDetector(
                        onTap: () => showLeaderSheet(context, sec),
                        child: LeaderAvatar(leader: sec, size: 50),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              sec.displayName,
                              style: const TextStyle(
                                color: OrgColors.text,
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              sec.displayRole,
                              style: const TextStyle(color: OrgColors.muted, fontSize: 12.5),
                            ),
                          ],
                        ),
                      ),
                      TextButton(
                        onPressed: () => openLeadership(
                          context,
                          unit.level == OrgLevel.state ? 'secretariat' : 'district',
                        ),
                        child: const Text('Leadership'),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            const VisitorSectionTitle('Office'),
            if (unit.office.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: EmptyHint(
                  icon: Icons.storefront_outlined,
                  message: 'Office details will appear here once the committee adds them.',
                ),
              )
            else
              _OfficeCard(
                title: unit.office.name.isEmpty ? unit.name : unit.office.name,
                subtitle: unit.name,
                office: unit.office,
                highlight: true,
              ),
            if (children.isNotEmpty) ...[
              VisitorSectionTitle(
                unit.level.below == null
                    ? 'Under this committee'
                    : '${unit.level.below!.plural} (${children.length})',
              ),
              for (final c in children)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: _UnitRow(unit: c),
                ),
            ],
            const VisitorSectionTitle('Get involved here'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(builder: (_) => const MembershipScreen()),
                      ),
                      style: orgFilledButton,
                      icon: const Icon(Icons.card_membership_rounded),
                      label: const Text('Become a member'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _levelAbout(OrgLevel level) => switch (level) {
      OrgLevel.state =>
        'The State Committee leads the party in Kerala between State Conferences. It is elected by the State Conference, which also chooses delegates to the Party Congress.',
      OrgLevel.district =>
        'A District Committee leads the party across its district. It is elected by the District Conference, the highest body at that level.',
      OrgLevel.area =>
        'An Area Committee links the District Committee with the local committees and branches in its area. It is elected by a conference of delegates.',
      OrgLevel.local =>
        'A Local Committee guides the branches in its locality and is elected by a conference of their delegates.',
      OrgLevel.branch =>
        'The branch is the party’s primary unit, organised in a locality or workplace. Members meet here, take up local issues and elect their branch secretary.',
    };

// ------------------------------------------------------- structure ladder

typedef _Tier = ({IconData icon, String title, String tag, String about, Color color});

const List<_Tier> _tiers = [
  (
    icon: Icons.account_balance_rounded,
    title: 'Party Congress',
    tag: 'Supreme body · every 3 years',
    about:
        'Delegates from every state meet, ordinarily every three years. The Congress reviews the work done, sets the party’s political line, can revise the Programme and Constitution, and elects the Central Committee by secret ballot.',
    color: Color(0xFF5A0303),
  ),
  (
    icon: Icons.groups_2_rounded,
    title: 'Central Committee',
    tag: 'Highest body between Congresses',
    about:
        'Elected by the Party Congress, it leads the party between Congresses and normally meets at least once every three months.',
    color: Color(0xFF7A0404),
  ),
  (
    icon: Icons.star_rounded,
    title: 'Polit Bureau & General Secretary',
    tag: 'Leads day to day nationally',
    about:
        'The Central Committee elects the Polit Bureau, headed by the General Secretary, from among its members. It carries on the party’s work between Central Committee meetings, with a Secretariat for daily work.',
    color: Color(0xFF9A0707),
  ),
  (
    icon: Icons.account_balance_rounded,
    title: 'State Committee',
    tag: 'Kerala · AKG Centre',
    about:
        'Elected by the State Conference, which also sends delegates to the Party Congress. The State Committee and its Secretariat lead the party across Kerala.',
    color: Color(0xFFB80A0A),
  ),
  (
    icon: Icons.location_city_rounded,
    title: 'District Committees',
    tag: '14 in Kerala',
    about: 'Each district elects its committee at a District Conference, the highest body at district level.',
    color: Color(0xFFCF2E15),
  ),
  (
    icon: Icons.apartment_rounded,
    title: 'Area & Local Committees',
    tag: 'Elected by delegate conferences',
    about:
        'Set up by the State Committee where needed, these committees connect the districts with the branches and are elected by conferences of delegates.',
    color: Color(0xFFCF5215),
  ),
  (
    icon: Icons.home_rounded,
    title: 'Branch',
    tag: 'Primary unit · up to 15 members',
    about:
        'The base of the party, organised by locality or workplace. A branch has no more than 15 members and elects its own secretary.',
    color: Color(0xFF2D6A8F),
  ),
];

/// The levels of the party, top to bottom, joined by a line. Tap a level
/// to read what it does.
class _StructureLadder extends StatefulWidget {
  const _StructureLadder();

  @override
  State<_StructureLadder> createState() => _StructureLadderState();
}

class _StructureLadderState extends State<_StructureLadder> {
  int? _open = 0;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        children: [
          for (var i = 0; i < _tiers.length; i++) _step(i),
          const SizedBox(height: 4),
          Row(
            children: [
              const Icon(Icons.swap_vert_rounded, size: 16, color: OrgColors.muted),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Every level is elected from below; decisions flow from above.',
                  style: TextStyle(color: OrgColors.muted.withValues(alpha: 0.9), fontSize: 12),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _step(int i) {
    final t = _tiers[i];
    final open = _open == i;
    final last = i == _tiers.length - 1;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Rail: dot and the line to the next level.
          SizedBox(
            width: 34,
            child: Column(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  margin: const EdgeInsets.only(top: 8),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: t.color,
                    boxShadow: [
                      BoxShadow(color: t.color.withValues(alpha: 0.35), blurRadius: 8, offset: const Offset(0, 3)),
                    ],
                  ),
                  child: Icon(t.icon, color: Colors.white, size: 17),
                ),
                if (!last)
                  Expanded(
                    child: Container(
                      width: 2,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [t.color, _tiers[i + 1].color],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => setState(() => _open = open ? null : i),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    padding: const EdgeInsets.fromLTRB(14, 11, 10, 11),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: open ? t.color.withValues(alpha: 0.45) : OrgColors.line,
                        width: open ? 1.4 : 1,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    t.title,
                                    style: const TextStyle(
                                      color: OrgColors.text,
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 1),
                                  Text(
                                    t.tag,
                                    style: TextStyle(color: t.color, fontSize: 11.5, fontWeight: FontWeight.w600),
                                  ),
                                ],
                              ),
                            ),
                            AnimatedRotation(
                              turns: open ? 0.5 : 0,
                              duration: const Duration(milliseconds: 220),
                              child: const Icon(Icons.expand_more_rounded, color: OrgColors.muted),
                            ),
                          ],
                        ),
                        AnimatedSize(
                          duration: const Duration(milliseconds: 240),
                          curve: Curves.easeOutCubic,
                          alignment: Alignment.topCenter,
                          child: open
                              ? Padding(
                                  padding: const EdgeInsets.only(top: 8, right: 4),
                                  child: Text(
                                    t.about,
                                    style: const TextStyle(color: OrgColors.text, fontSize: 13, height: 1.5),
                                  ),
                                )
                              : const SizedBox(width: double.infinity),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PrinciplesRow extends StatelessWidget {
  const _PrinciplesRow();

  @override
  Widget build(BuildContext context) {
    Widget card(IconData icon, String title, String body, {VoidCallback? onTap, String? action}) => Expanded(
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: OrgColors.line),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, color: OrgColors.brandRed, size: 22),
                const SizedBox(height: 8),
                Text(title, style: const TextStyle(color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(body, style: const TextStyle(color: OrgColors.muted, fontSize: 12, height: 1.45)),
                if (action != null) ...[
                  const SizedBox(height: 6),
                  GestureDetector(
                    onTap: onTap,
                    child: Text(
                      action,
                      style: const TextStyle(color: OrgColors.brandRed, fontSize: 12.5, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            card(
              Icons.how_to_vote_outlined,
              'Democratic centralism',
              'Committees are elected from below and decide together. The minority carries out the majority decision.',
            ),
            const SizedBox(width: 10),
            card(
              Icons.badge_outlined,
              'Who can join',
              'Anyone in India aged 18 or over who accepts the Programme, recommended by two members. New members serve a year as candidates.',
              action: 'Apply',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const MembershipScreen()),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------------- leadership

class _LeaderStrip extends StatelessWidget {
  const _LeaderStrip({required this.leaders});

  final List<PublicLeader> leaders;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 168,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: leaders.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (context, i) {
          final l = leaders[i];
          final lead = i == 0;
          return GestureDetector(
            onTap: () => showLeaderSheet(context, l),
            child: Container(
            width: 140,
            padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
            decoration: BoxDecoration(
              color: lead ? null : Colors.white,
              gradient: lead
                  ? const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFFC81212), Color(0xFF6E0303)],
                    )
                  : null,
              borderRadius: BorderRadius.circular(20),
              border: lead ? null : Border.all(color: OrgColors.line),
            ),
            child: Column(
              children: [
                LeaderAvatar(leader: l, size: 62, onDark: lead),
                const SizedBox(height: 10),
                Text(
                  l.displayName,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: lead ? Colors.white : OrgColors.text,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  l.displayRole,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: lead ? Colors.white.withValues(alpha: 0.85) : OrgColors.muted,
                    fontSize: 11.5,
                    height: 1.25,
                  ),
                ),
              ],
            ),
          ),
          );
        },
      ),
    );
  }
}

/// The district secretary, or the State Secretary for the State Committee.
PublicLeader? _secretaryFor(OrgUnit unit) {
  final c = PublicContent.instance;
  if (unit.level == OrgLevel.state) return c.leadersIn('secretariat').firstOrNull;
  if (unit.level == OrgLevel.district) return c.secretaryOf(unit.id);
  return null;
}

/// "Find your district office": opens the district secretaries list.
class _DistrictOfficesBanner extends StatelessWidget {
  const _DistrictOfficesBanner();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          splashColor: Colors.transparent,
          onTap: () => openLeadership(context, 'district'),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: OrgColors.line),
            ),
            child: Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: OrgColors.brandRed.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(Icons.phone_in_talk_rounded, color: OrgColors.brandRed),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Find your district office',
                        style: TextStyle(color: OrgColors.text, fontSize: 15, fontWeight: FontWeight.w800),
                      ),
                      SizedBox(height: 2),
                      Text(
                        '14 district secretaries, office addresses and phone numbers',
                        style: TextStyle(color: OrgColors.muted, fontSize: 12.5, height: 1.3),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- offices

class _OfficeCard extends StatelessWidget {
  const _OfficeCard({
    required this.title,
    required this.subtitle,
    required this.office,
    this.highlight = false,
  });

  final String title;
  final String subtitle;
  final UnitOffice office;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    Widget action(IconData icon, String label, String url) => Expanded(
          child: OutlinedButton.icon(
            onPressed: () => openLink(context, url),
            style: OutlinedButton.styleFrom(
              foregroundColor: OrgColors.brandRed,
              side: const BorderSide(color: OrgColors.line),
              padding: const EdgeInsets.symmetric(vertical: 10),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
            ),
            icon: Icon(icon, size: 17),
            label: Text(label),
          ),
        );
    final actions = [
      if (office.phone.isNotEmpty)
        action(Icons.call_rounded, 'Call', 'tel:${office.phone.replaceAll(' ', '')}'),
      if (office.email.isNotEmpty) action(Icons.mail_outline_rounded, 'Email', 'mailto:${office.email}'),
      if (office.address.isNotEmpty)
        action(
          Icons.map_outlined,
          'Map',
          'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent('$title, ${office.address}')}',
        ),
      if (office.website.isNotEmpty) action(Icons.public_rounded, 'Website', office.website),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: highlight ? OrgColors.brandRed.withValues(alpha: 0.3) : OrgColors.line,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    color: OrgColors.brandRed.withValues(alpha: 0.09),
                  ),
                  child: const Icon(Icons.apartment_rounded, color: OrgColors.brandRed),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(color: OrgColors.text, fontSize: 15, fontWeight: FontWeight.w700),
                      ),
                      Text(subtitle, style: const TextStyle(color: OrgColors.muted, fontSize: 12)),
                    ],
                  ),
                ),
              ],
            ),
            if (office.address.isNotEmpty) ...[
              const SizedBox(height: 10),
              MetaText(icon: Icons.place_outlined, text: office.address),
            ],
            if (office.phone.isNotEmpty) ...[
              const SizedBox(height: 4),
              MetaText(icon: Icons.call_outlined, text: office.phone),
            ],
            if (actions.isNotEmpty) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  for (var i = 0; i < actions.length; i++) ...[
                    if (i > 0) const SizedBox(width: 6),
                    actions[i],
                  ],
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// --------------------------------------------------------------- timeline

const List<({String year, String title, String body})> _journey = [
  (
    year: '1920',
    title: 'The communist movement in India begins',
    body: 'The undivided Communist Party of India is founded. The CPI(M) traces its heritage to it.',
  ),
  (
    year: '1957',
    title: 'Kerala’s first elected government',
    body: 'Kerala elects a communist-led government under E. M. S. Namboodiripad, among the first anywhere to come to power through the ballot.',
  ),
  (
    year: '1964',
    title: 'The CPI(M) is formed',
    body: 'Founded at the Seventh Congress of the Communist Party of India in Calcutta, with about 1.19 lakh members.',
  ),
  (
    year: '1977',
    title: 'Left Front in West Bengal',
    body: 'The Left Front begins 34 years of government in West Bengal.',
  ),
  (
    year: '2021',
    title: 'Kerala re-elects the LDF',
    body: 'The Left Democratic Front wins a second term in a row, the first time in decades a Kerala government is re-elected.',
  ),
  (
    year: '2025',
    title: '24th Party Congress, Madurai',
    body: 'The Congress elects a new Central Committee, with M. A. Baby as General Secretary.',
  ),
];

class _Timeline extends StatelessWidget {
  const _Timeline();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        children: [
          for (var i = 0; i < _journey.length; i++)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: 56,
                    child: Column(
                      children: [
                        Container(
                          margin: const EdgeInsets.only(top: 2),
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: OrgColors.brandRed,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            _journey[i].year,
                            style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800),
                          ),
                        ),
                        if (i < _journey.length - 1)
                          Expanded(
                            child: Container(
                              width: 2,
                              margin: const EdgeInsets.symmetric(vertical: 4),
                              color: OrgColors.brandRed.withValues(alpha: 0.2),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _journey[i].title,
                            style: const TextStyle(color: OrgColors.text, fontSize: 14.5, fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            _journey[i].body,
                            style: const TextStyle(color: OrgColors.muted, fontSize: 12.5, height: 1.45),
                          ),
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

// -------------------------------------------------------------- read more

class _ReadMore extends StatelessWidget {
  const _ReadMore();

  @override
  Widget build(BuildContext context) {
    final links = [
      (icon: Icons.info_outline_rounded, label: 'About the CPI(M)', url: _cpimAbout),
      (icon: Icons.menu_book_rounded, label: 'Party Programme', url: _cpimProgramme),
      (icon: Icons.gavel_rounded, label: 'Party Constitution', url: _cpimConstitution),
      (icon: Icons.public_rounded, label: 'CPI(M) Kerala website', url: _cpimKerala),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: OrgColors.line),
        ),
        child: Column(
          children: [
            for (var i = 0; i < links.length; i++) ...[
              if (i > 0) const Divider(height: 1, indent: 56, color: OrgColors.line),
              ListTile(
                leading: Icon(links[i].icon, color: OrgColors.brandRed),
                title: Text(
                  links[i].label,
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5),
                ),
                trailing: const Icon(Icons.open_in_new_rounded, size: 18, color: OrgColors.muted),
                onTap: () => openLink(context, links[i].url),
              ),
            ],
          ],
        ),
      ),
    );
  }
}


// ------------------------------------------------------- roots and martyrs

class _RootsCard extends StatelessWidget {
  const _RootsCard();

  @override
  Widget build(BuildContext context) {
    final roots = [
      (icon: Icons.diversity_3_rounded, label: 'Social reform movements'),
      (icon: Icons.school_rounded, label: 'Modern education'),
      (icon: Icons.flag_rounded, label: 'Freedom struggle'),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: OrgColors.line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'The communist movement in Kerala grew out of the early 20th-century social reform movements led by figures such as Sree Narayana Guru and Ayyankali, the spread of modern education, and the struggle against colonial rule.',
              style: TextStyle(color: OrgColors.text, fontSize: 14, height: 1.55),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                for (var i = 0; i < roots.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
                      decoration: BoxDecoration(
                        color: OrgColors.brandRed.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Column(
                        children: [
                          Icon(roots[i].icon, color: OrgColors.brandRed, size: 22),
                          const SizedBox(height: 6),
                          Text(
                            roots[i].label,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: OrgColors.text,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              height: 1.25,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Recent martyrs, as listed by the State Committee on cpimkerala.org.
const List<({String name, String year})> _martyrs = [
  (name: 'Jithin Shaji', year: '2025'),
  (name: 'Pushpan', year: '2024'),
  (name: 'P. V. Sathyanathan', year: '2024'),
  (name: 'Ambadi', year: '2023'),
  (name: 'K. Khalid', year: '2022'),
  (name: 'Poovanazhi Shameer', year: '2022'),
];

class _Martyrs extends StatelessWidget {
  const _Martyrs();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SizedBox(
          height: 118,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: _martyrs.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (context, i) {
              final m = _martyrs[i];
              return Container(
                width: 112,
                padding: const EdgeInsets.fromLTRB(8, 12, 8, 10),
                decoration: BoxDecoration(
                  color: const Color(0xFF2A0707),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: const Color(0xFFE8231F), width: 1.6),
                      ),
                      child: const Icon(Icons.local_florist_rounded, color: Color(0xFFFF6A4D), size: 20),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      m.name,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        height: 1.2,
                      ),
                    ),
                    const Spacer(),
                    Text(m.year, style: const TextStyle(color: Colors.white60, fontSize: 11.5)),
                  ],
                ),
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => openLink(context, 'https://www.cpimkerala.org/index.php/martyrs'),
              style: TextButton.styleFrom(foregroundColor: OrgColors.brandRed),
              icon: const Icon(Icons.open_in_new_rounded, size: 16),
              label: const Text('Full list on cpimkerala.org'),
            ),
          ),
        ),
      ],
    );
  }
}
