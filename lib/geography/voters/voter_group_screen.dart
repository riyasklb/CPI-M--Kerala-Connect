import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;

import '../../home/page_bar.dart';
import '../../home/party_style.dart';
import '../../l10n/l10n.dart';
import '../../organisation/org_ui.dart';
import '../geo_repository.dart';
import 'family_screens.dart' show openFamilyById;
import 'house_visit_screen.dart';
import 'voter_data.dart';
import 'voter_walk.dart';
import 'voter_widgets.dart';

// One group of voters, house by house in walking order: who is in it, why,
// and one button to go to them. A filter changes the houses and the button.

typedef _Kind = ({String label, bool Function(WalkHouse, WalkPerson) has});

class VoterGroupScreen extends StatefulWidget {
  const VoterGroupScreen({super.key, required this.scope, required this.title, required this.group});

  final VoterScope scope;
  final String title;
  final VoterGroup group;

  @override
  State<VoterGroupScreen> createState() => _VoterGroupScreenState();
}

class _VoterGroupScreenState extends State<VoterGroupScreen> {
  VoterWalk? _w;
  bool _failed = false;
  String? _kind;
  bool _mine = false;
  final _search = TextEditingController();

  static final Map<VoterGroup, List<_Kind>> _kinds = {
    VoterGroup.meet: [
      (label: 'New house', has: (h, _) => h.tries == 0 && h.lastAt == null),
      (label: 'Half done', has: (h, _) => h.lastAt != null),
      (label: 'Nobody was home', has: (h, _) => h.tries > 0 && h.lastAt == null),
    ],
    VoterGroup.talk: [
      (label: 'Can win', has: (_, p) => p.side == VoterSide.canWin),
      (label: 'Neutral', has: (_, p) => p.side == VoterSide.neutral),
      (label: 'Not known', has: (_, p) => p.side == null),
      (label: 'Asked again', has: (_, p) => p.again),
      for (final x in VoterHold.values) (label: x.label, has: (_, p) => p.hold == x),
    ],
    VoterGroup.keep: [
      (label: 'Need transport', has: (_, p) => p.needs.contains(VoterNeed.transport)),
      (label: 'Home voting', has: (_, p) => p.needs.contains(VoterNeed.homeVote)),
      (label: 'Away', has: (_, p) => p.away),
    ],
    VoterGroup.rest: [
      for (final s in const [VoterSide.udf, VoterSide.bjp, VoterSide.other]) (label: s.label, has: (_, p) => p.side == s),
    ],
    VoterGroup.fix: [
      for (final s in const [VoterStatus.died, VoterStatus.shifted, VoterStatus.married, VoterStatus.duplicate])
        (label: s.label, has: (_, p) => p.status == s),
    ],
  };

  bool get _visits => GeoRepository.instance.canUpdateVoters;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (_failed) setState(() => _failed = false);
    try {
      final w = await VoterWalk.load(widget.scope);
      if (mounted) setState(() => _w = w);
    } catch (_) {
      if (mounted) setState(() => _failed = _w == null);
    }
  }

  Future<void> _open(WalkHouse h) async {
    if (_visits) {
      await HouseVisitScreen.open(context, widget.scope, houseId: h.id);
    } else {
      await openFamilyById(context, partId: h.partId, familyId: h.id);
    }
    if (mounted) await _load();
  }

  Future<void> _walkThem(List<WalkHouse> l) async {
    await HouseVisitScreen.open(context, widget.scope, stops: [for (final h in l) h.id]);
    if (mounted) await _load();
  }

  String _why(WalkHouse h, WalkPerson p) => [
        if (p.away || widget.group == VoterGroup.fix) tr(p.status!.label),
        if (widget.group == VoterGroup.talk)
          tr(p.side?.label ?? 'Side not known')
        else if (widget.group == VoterGroup.rest)
          tr(p.side?.label ?? ''),
        if (p.hold != null && widget.group == VoterGroup.talk) tr(p.hold!.label),
        if (p.again) tr('Asked again'),
        if (widget.group == VoterGroup.keep) ...[
          if (p.needs.contains(VoterNeed.transport)) tr('Need transport'),
          if (p.needs.contains(VoterNeed.homeVote)) tr('Home voting'),
        ],
      ].where((x) => x.isNotEmpty).join(' · ');

  @override
  Widget build(BuildContext context) {
    final w = _w;
    final g = widget.group;
    return Scaffold(
      backgroundColor: Pal.page,
      appBar: palAppBar(g.label, subtitle: widget.title),
      body: w == null
          ? Padding(
              padding: const EdgeInsets.all(20),
              child: _failed
                  ? PaperCard(
                      onTap: _load,
                      child: const EmptyHint(icon: Icons.cloud_off_rounded, message: 'Could not load. Tap to try again.'),
                    )
                  : const SkeletonList(count: 5),
            )
          : _page(w),
    );
  }

  static bool _isHold(_Kind k) => VoterHold.values.any((h) => h.label == k.label);

  Widget _chip(_Kind k, _Kind? now, int n) => SoftChip(
      label: '${tr(k.label)} ${voterNum(n)}',
      selected: now?.label == k.label,
      color: Pal.ink,
      onTap: () => setState(() => _kind = now?.label == k.label ? null : k.label));

  /// One line of filters, to slide sideways; it runs to the edges of the page.
  static Widget _chips(List<Widget> c) => SizedBox(
        height: 38,
        child: OverflowBox(
          maxWidth: double.infinity,
          alignment: Alignment.centerLeft,
          child: Builder(
            builder: (context) => SizedBox(
              width: MediaQuery.sizeOf(context).width - 20,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.only(right: 20),
                itemCount: c.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, i) => Center(child: c[i]),
              ),
            ),
          ),
        ),
      );

  Widget _page(VoterWalk w) {
    final g = widget.group;
    final split = w.shared && w.houses.any((h) => h.owner?.isMe ?? false);
    final find = WalkSearch(_search.text);
    // Who is found, worked out once; null when nothing is typed.
    final found = find.isEmpty
        ? null
        : {
            for (final h in w.houses)
              for (final p in h.people)
                if (p.group == g && find.finds(h, p)) p.id,
          };
    bool shows(WalkPerson p) => p.group == g && (found == null || found.contains(p.id));
    final here = [for (final h in w.houses) if (h.people.any(shows) && (!split || !_mine || w.mine(h))) h];
    List<WalkPerson> who(WalkHouse h, [_Kind? k]) => [for (final p in h.people) if (shows(p) && (k == null || k.has(h, p))) p];
    int total([_Kind? k]) => here.fold(0, (a, h) => a + who(h, k).length);
    final kinds = [for (final k in _kinds[g]!) if (total(k) > 0) k];
    final kind = kinds.where((k) => k.label == _kind).firstOrNull;
    final shown = [for (final h in here) if (who(h, kind).isNotEmpty) h];
    final now = DateTime.now();
    final walk = _visits && (g == VoterGroup.meet || g == VoterGroup.talk)
        ? [for (final h in shown) if (!h.goneToday(now) && (g == VoterGroup.meet || h.second)) h]
        : const <WalkHouse>[];
    final voters = total(kind);
    final typing = MediaQuery.viewInsetsOf(context).bottom > 0;
    OutlineInputBorder edge(Color c) =>
        OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: c));
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
        child: TextField(
          controller: _search,
          onChanged: (_) => setState(() {}),
          autocorrect: false,
          enableSuggestions: false,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: tr('Name, house or serial number'),
            hintStyle: const TextStyle(color: Pal.muted, fontSize: 15),
            prefixIcon: const Icon(Icons.search_rounded, color: Pal.muted),
            suffixIcon: _search.text.isEmpty
                ? null
                : IconButton(
                    tooltip: tr('Clear'),
                    onPressed: () => setState(_search.clear),
                    icon: const Icon(Icons.close_rounded, color: Pal.muted, size: 20),
                  ),
            filled: true,
            fillColor: Colors.white,
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(vertical: 14),
            border: edge(Pal.edge),
            enabledBorder: edge(Pal.edge),
            focusedBorder: edge(Pal.red),
          ),
        ),
      ),
      Expanded(
        child: RefreshIndicator(
          color: Pal.red,
          onRefresh: _load,
          child: ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: EdgeInsets.fromLTRB(20, 4, 20, 24 + (walk.isEmpty ? MediaQuery.paddingOf(context).bottom : 0)),
            itemCount: shown.length + 1,
            itemBuilder: (context, i) {
              if (i > 0) {
                final h = shown[i - 1];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _HouseRow(
                    house: h,
                    people: [for (final p in who(h, kind)) (p, _why(h, p))],
                    color: g.color,
                    owner: split && !_mine && !w.mine(h) ? h.owner!.name : null,
                    onTap: () => _open(h),
                  ),
                );
              }
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  m.Text(voterNum(voters),
                      style: const TextStyle(
                          color: Pal.ink, fontSize: 44, fontWeight: FontWeight.w700, height: 1, letterSpacing: -1.6)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                          '${voters == 1 ? 'voter' : 'voters'} in ${voterNum(shown.length)} ${shown.length == 1 ? 'house' : 'houses'}'
                          // The others were visited today, or everyone to talk to is away.
                          '${walk.isNotEmpty && walk.length < shown.length ? ', ${voterNum(walk.length)} to go to now' : ''}',
                          style: const TextStyle(color: Pal.inkSoft, fontSize: 14.5, fontWeight: FontWeight.w500)),
                    ),
                  ),
                ]),
                const SizedBox(height: 14),
                if (kinds.length > 1) ...[
                  _chips([
                    SoftChip(
                        label: '${tr('All')} ${voterNum(total())}',
                        selected: kind == null,
                        color: Pal.ink,
                        onTap: () => setState(() => _kind = null)),
                    for (final k in kinds) if (!_isHold(k)) _chip(k, kind, total(k)),
                  ]),
                  if (kinds.any(_isHold)) ...[
                    const SizedBox(height: 14),
                    const Text('What is holding them back',
                        style: TextStyle(color: Pal.inkSoft, fontSize: 13, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 8),
                    _chips([for (final k in kinds) if (_isHold(k)) _chip(k, kind, total(k))]),
                  ],
                ],
                if (split) ...[
                  const SizedBox(height: 14),
                  VotersSwitchPlain(
                    left: 'All houses',
                    right: 'My houses',
                    value: _mine,
                    onChanged: (v) => setState(() => _mine = v),
                  ),
                ],
                const SizedBox(height: 16),
                if (shown.isEmpty)
                  PaperCard(
                    child: found == null
                        ? const EmptyHint(icon: Icons.verified_rounded, message: 'Nobody here now.')
                        : const EmptyHint(
                            icon: Icons.person_search_rounded,
                            message: 'Not found in this group. Try part of the name, or the house number.'),
                  ),
              ]);
            },
          ),
        ),
      ),
      // Out of the way while typing.
      if (walk.isNotEmpty && !typing)
        Container(
          padding: EdgeInsets.fromLTRB(20, 10, 20, 10 + MediaQuery.paddingOf(context).bottom),
          decoration: const BoxDecoration(color: Pal.paper, border: Border(top: BorderSide(color: Pal.edge))),
          child: FilledButton.icon(
            onPressed: () => _walkThem(walk),
            style: FilledButton.styleFrom(
              backgroundColor: Pal.red,
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(54),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            ),
            icon: const Icon(Icons.directions_walk_rounded, size: 22),
            label: Text('Go to ${walk.length == 1 ? 'this house' : 'these ${voterNum(walk.length)} houses'}',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          ),
        ),
    ]);
  }
}

/// Two choices as words in one pill.
class VotersSwitchPlain extends StatelessWidget {
  const VotersSwitchPlain({super.key, required this.left, required this.right, required this.value, required this.onChanged});

  final String left;
  final String right;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(color: Pal.cream, borderRadius: BorderRadius.circular(13)),
        child: Row(children: [
          for (final (v, l) in [(false, left), (true, right)])
            Expanded(
              child: Semantics(
                button: true,
                selected: v == value,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onChanged(v),
                  child: Container(
                    height: 42,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: v == value ? Colors.white : null,
                      borderRadius: BorderRadius.circular(10),
                      border: v == value ? Border.all(color: Pal.edge) : null,
                    ),
                    child: Text(l,
                        style: TextStyle(
                            color: v == value ? Pal.ink : Pal.muted,
                            fontSize: 13.5,
                            fontWeight: v == value ? FontWeight.w600 : FontWeight.w500)),
                  ),
                ),
              ),
            ),
        ]),
      );
}

class _HouseRow extends StatelessWidget {
  const _HouseRow({required this.house, required this.people, required this.color, required this.owner, required this.onTap});

  final WalkHouse house;
  final List<(WalkPerson, String)> people;
  final Color color;
  final String? owner;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final h = house;
    final under = [
      if (h.tries > 0) h.tries == 1 ? tr('Nobody home once') : '${tr('Nobody home')} ${h.tries} ${tr('times')}',
      if (h.lastAt != null) '${tr('Last visit')} ${tr(voterDay(h.lastAt!))}',
      if (owner != null) '${tr('On the list of')} $owner',
    ].join(' · ');
    return PaperCard(
      onTap: onTap,
      radius: 18,
      padding: const EdgeInsets.fromLTRB(16, 13, 10, 13),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            m.Text(h.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Pal.ink, fontSize: 15.5, fontWeight: FontWeight.w700)),
            const SizedBox(height: 5),
            for (final (p, why) in people)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Row(children: [
                  Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(color: p.side?.color ?? color, shape: BoxShape.circle)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: m.Text.rich(
                      TextSpan(children: [
                        TextSpan(text: p.name, style: const TextStyle(color: Pal.ink, fontWeight: FontWeight.w500)),
                        if (why.isNotEmpty) TextSpan(text: '  $why', style: const TextStyle(color: Pal.muted, fontSize: 12.5)),
                      ]),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13.5),
                    ),
                  ),
                ]),
              ),
            if (under.isNotEmpty) ...[
              const SizedBox(height: 7),
              m.Text(under, style: const TextStyle(color: Pal.muted, fontSize: 12.5)),
            ],
          ]),
        ),
        const Icon(Icons.chevron_right_rounded, color: Pal.muted, size: 22),
      ]),
    );
  }
}
