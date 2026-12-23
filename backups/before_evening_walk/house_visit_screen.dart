import 'dart:async';

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;
import 'package:flutter/services.dart';

import '../../home/party_style.dart';
import '../../l10n/l10n.dart';
import '../../organisation/org_ui.dart';
import '../../organisation/widgets/top_toast.dart' show ToastKind;
import '../geo_ui.dart';
import 'family_screens.dart' show FamilyScreen;
import 'voter_atlas.dart' show atlasGreen;
import 'voter_data.dart';
import 'voter_update_screen.dart';
import 'voter_widgets.dart';

// One house, one page. Everyone who lives there is on it: one tap gives the
// whole house a side, one more changes whoever is different, and one button
// saves it all and goes to the next house in the order of the roll. A house
// where nobody is home is left for another day and stays "not visited".

/// [u] with some answers changed; the others stay as they are.
VoterUpdate changeUpdate(
  VoterUpdate u, {
  Object? side = _same,
  Object? community = _same,
  Object? status = _same,
  Object? plan = _same,
  Set<VoterNeed>? needs,
  String? job,
}) {
  final st = status == _same ? u.status : status as VoterStatus?;
  final moved = st != u.status;
  return VoterUpdate(
    side: side == _same ? u.side : side as VoterSide?,
    community: community == _same ? u.community : community as VoterCommunity?,
    status: st,
    needs: needs ?? u.needs,
    phone: u.phone,
    employment: job ?? u.employment,
    remark: u.remark,
    life: VoterLife(
      // Another place: the old date, place and plan no longer fit.
      statusOn: moved ? null : u.life.statusOn,
      statusPlace: moved ? '' : u.life.statusPlace,
      votePlan: plan != _same ? plan as VotePlan? : (moved ? null : u.life.votePlan),
      bornOn: u.life.bornOn,
      weddingOn: u.life.weddingOn,
    ),
  );
}

const Object _same = Object();

class HouseVisitScreen extends StatefulWidget {
  const HouseVisitScreen({super.key, required this.scope, this.houseId});

  /// The branch or booth whose houses are walked.
  final VoterScope scope;

  /// Starts here; null: the first house not finished.
  final String? houseId;

  /// True when anything was saved.
  static Future<bool> open(BuildContext context, VoterScope scope, {String? houseId}) async {
    final r = await Navigator.of(context).push<bool>(
        MaterialPageRoute(builder: (_) => HouseVisitScreen(scope: scope, houseId: houseId)));
    return r ?? false;
  }

  @override
  State<HouseVisitScreen> createState() => _HouseVisitScreenState();
}

class _HouseVisitScreenState extends State<HouseVisitScreen> {
  List<VoterHousehold>? _houses;
  int _at = 0;
  List<Voter>? _people;
  final Map<String, VoterUpdate> _draft = {};

  /// Given a side by "Everyone" and not touched since.
  final Set<String> _byAll = {};

  /// Voters noted in a house, as saved on this page.
  final Map<String, int> _noted = {};

  /// Nobody home, or left without a note, on this round.
  final Set<String> _skipped = {};
  final Set<String> _finished = {};
  final Map<String, Future<List<Voter>>> _ahead = {};
  String? _open;
  bool _failed = false;
  bool _saving = false;
  bool _changed = false;
  bool _over = false;
  final _scroll = ScrollController();

  VoterHousehold get _house => _houses![_at];

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  int _doneIn(VoterHousehold h) => _noted[h.id] ?? h.updated;
  bool _left(VoterHousehold h) => _doneIn(h) < h.members;

  Future<void> _start() async {
    if (_failed) setState(() => _failed = false);
    try {
      final all = [for (final h in await VoterData.households(widget.scope)) if (h.members > 0) h];
      if (!mounted) return;
      final from = all.indexWhere((h) => h.id == widget.houseId);
      final begun = all.indexWhere((h) => h.updated > 0 && h.updated < h.members);
      final first = begun >= 0 ? begun : all.indexWhere((h) => h.updated < h.members);
      setState(() {
        _houses = all;
        _at = from >= 0 ? from : (first >= 0 ? first : 0);
        _over = all.isEmpty;
      });
      if (all.isNotEmpty) await _load();
    } catch (e) {
      debugPrint('house visit: $e');
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<List<Voter>> _fetch(VoterHousehold h) =>
      VoterData.list(VoterScope.booth(h.partId), VoterFilter(householdId: h.id));

  Future<void> _load() async {
    final h = _house;
    setState(() {
      _people = null;
      _failed = false;
      _open = null;
      _byAll.clear();
    });
    try {
      final people = await (_ahead.remove(h.id) ?? _fetch(h));
      if (!mounted || _house.id != h.id) return;
      setState(() {
        _people = people;
        _draft
          ..clear()
          ..addAll({for (final v in people) v.id: v.update});
      });
      if (_scroll.hasClients) _scroll.jumpTo(0);
      // The next house is ready before the door is reached.
      final n = _next();
      if (n != null) {
        final to = _houses![n];
        final f = _ahead.putIfAbsent(to.id, () => _fetch(to));
        unawaited(f.then<void>((_) {}, onError: (Object _) {
          _ahead.remove(to.id);
        }));
      }
    } catch (e) {
      debugPrint('house visit: $e');
      if (mounted && _house.id == h.id) setState(() => _failed = true);
    }
  }

  /// The next house on the roll with someone still to note, then from the top.
  int? _next() {
    final all = _houses!;
    for (var k = 1; k < all.length; k++) {
      final i = (_at + k) % all.length;
      if (_left(all[i]) && !_skipped.contains(all[i].id)) return i;
    }
    return null;
  }

  List<Voter> get _dirty => [
        for (final v in _people ?? const <Voter>[])
          if (_draft[v.id] != v.update) v,
      ];

  // --------------------------------------------------------------- answers

  void _set(Voter v, VoterUpdate u) {
    HapticFeedback.selectionClick();
    setState(() {
      _draft[v.id] = u;
      _byAll.remove(v.id);
    });
  }

  static bool _gone(VoterUpdate u) => u.status == VoterStatus.died || u.status == VoterStatus.duplicate;

  /// Everyone without a side yet (or given one by the last tap here). With all
  /// noted already, everyone.
  void _sideForAll(VoterSide s) {
    HapticFeedback.selectionClick();
    final here = [for (final v in _people!) if (!_gone(_draft[v.id]!)) v];
    final off = here.isNotEmpty && here.every((v) => _draft[v.id]!.side == s) && _byAll.isNotEmpty;
    var to = [for (final v in here) if (_draft[v.id]!.side == null || _byAll.contains(v.id)) v];
    if (to.isEmpty) to = here;
    setState(() {
      for (final v in to) {
        _draft[v.id] = changeUpdate(_draft[v.id]!, side: off ? v.side : s);
        off ? _byAll.remove(v.id) : _byAll.add(v.id);
      }
    });
  }

  void _communityForAll(VoterCommunity c) {
    HapticFeedback.selectionClick();
    final all = _people!;
    final off = all.every((v) => _draft[v.id]!.community == c);
    setState(() {
      for (final v in all) {
        _draft[v.id] = changeUpdate(_draft[v.id]!, community: off ? null : c);
      }
    });
  }

  // ---------------------------------------------------------------- saving

  /// Saves whoever was changed. What could not be saved stays on the page.
  Future<bool> _save() async {
    final list = _dirty;
    if (list.isEmpty) return true;
    setState(() => _saving = true);
    Object? error;
    await Future.wait([
      for (final v in list)
        () async {
          final u = _draft[v.id]!;
          try {
            await VoterData.save(v.id, u);
            final i = _people!.indexWhere((x) => x.id == v.id);
            if (i >= 0) _people![i] = v.withUpdate(u, by: tr('You'));
            _changed = true;
          } catch (e) {
            error = e;
          }
        }(),
    ]);
    if (!mounted) return false;
    setState(() {
      _saving = false;
      _count();
    });
    if (error != null) showOrgSnack(context, geoErrorText(error!), kind: ToastKind.error);
    return error == null;
  }

  void _count() {
    final h = _house;
    final n = _people!.where((v) => v.isUpdated).length;
    if (n > (_noted[h.id] ?? h.updated)) _finished.add(h.id);
    _noted[h.id] = n;
  }

  Future<void> _go(int? to) async {
    if (to == null) {
      setState(() => _over = true);
      return;
    }
    setState(() => _at = to);
    await _load();
  }

  Future<void> _saveAndNext() async {
    final had = _dirty.isNotEmpty;
    if (!await _save() || !mounted) return;
    if (had) unawaited(HapticFeedback.lightImpact());
    if (_left(_house)) _skipped.add(_house.id);
    await _go(_next());
  }

  Future<void> _nobodyHome() async {
    if (!await _okToLeave() || !mounted) return;
    _skipped.add(_house.id);
    await _go(_next());
  }

  Future<void> _step(int by) async {
    if (!await _okToLeave() || !mounted) return;
    final n = _houses!.length;
    await _go((_at + by + n) % n);
  }

  Future<bool> _okToLeave() async {
    if (_over || _dirty.isEmpty) return true;
    final c = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Save this house?'),
        content: const Text('You noted something here but did not save it.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(context, 'drop'), child: const Text('Don\'t save')),
          FilledButton(
            onPressed: () => Navigator.pop(context, 'save'),
            style: FilledButton.styleFrom(backgroundColor: Pal.red),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    return c == 'save' ? _save() : c == 'drop';
  }

  Future<void> _leave() async {
    if (await _okToLeave() && mounted) Navigator.of(context).pop(_changed);
  }

  /// Phone, birthday, remark: the voter's own page.
  Future<void> _voterPage(Voter v) async {
    if (!await _save() || !mounted) return;
    final i = _people!.indexWhere((x) => x.id == v.id);
    final saved = await VoterUpdateScreen.open(context, List.of(_people!), i, onSaved: (u) {
      final k = _people?.indexWhere((x) => x.id == u.id) ?? -1;
      if (k >= 0 && mounted) {
        setState(() {
          _people![k] = u;
          _draft[u.id] = u.update;
          _count();
        });
      }
    });
    if (saved) _changed = true;
  }

  /// Adding, moving and people not on the roll.
  Future<void> _familyPage() async {
    if (!await _okToLeave() || !mounted) return;
    final h = _house;
    final changed = await FamilyScreen.open(context, widget.scope, h, visiting: true);
    if (!mounted || !changed) return;
    _changed = true;
    _ahead.clear();
    await _load();
    if (mounted && (_people?.isNotEmpty ?? false)) setState(_count);
  }

  // ----------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final all = _houses;
    final ready = all != null && !_over;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: Scaffold(
        backgroundColor: Pal.page,
        appBar: AppBar(
          backgroundColor: Pal.page,
          surfaceTintColor: Colors.transparent,
          foregroundColor: Pal.ink,
          titleSpacing: 0,
          title: !ready
              ? Text('House visit', style: Pal.serif(size: 20))
              : m.Text('${tr('House')} ${_at + 1} ${tr('of')} ${all.length} · ${tr('Booth')} ${_house.partNumber}',
                  style: const TextStyle(
                      fontFamily: Pal.sansFont,
                      fontFamilyFallback: Pal.sansFallback,
                      color: Pal.muted,
                      fontSize: 14,
                      fontWeight: FontWeight.w500)),
          actions: [
            if (ready && all.length > 1) ...[
              IconButton(
                tooltip: tr('Previous house'),
                onPressed: _saving ? null : () => _step(-1),
                icon: const Icon(Icons.chevron_left_rounded),
              ),
              IconButton(
                tooltip: tr('Next house'),
                onPressed: _saving ? null : () => _step(1),
                icon: const Icon(Icons.chevron_right_rounded),
              ),
            ],
          ],
          bottom: !ready
              ? null
              : PreferredSize(
                  preferredSize: const Size.fromHeight(4),
                  child: LinearProgressIndicator(
                    value: all.where((h) => !_left(h)).length / all.length,
                    minHeight: 4,
                    color: atlasGreen,
                    backgroundColor: const Color(0xFFE4F0E9),
                  ),
                ),
        ),
        body: _failed
            ? Padding(
                padding: const EdgeInsets.all(16),
                child: PaperCard(
                  onTap: all == null ? _start : _load,
                  child: const EmptyHint(
                      icon: Icons.cloud_off_rounded, message: 'Could not load this house. Tap to try again.'),
                ),
              )
            : all == null
                ? const Center(child: CircularProgressIndicator(color: Pal.red))
                : _over
                    ? _roundOver()
                    : _page(),
        bottomNavigationBar: ready && _people != null && !_failed ? _bar() : null,
      ),
    );
  }

  Widget _page() {
    final h = _house;
    final people = _people;
    return ListView(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: m.Text(h.label, style: Pal.serif(size: 27, height: 1.2)),
        ),
        const SizedBox(height: 6),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: m.Text(
            [
              '${h.members} ${tr(h.members == 1 ? 'voter' : 'voters')}',
              if (people != null) '${people.where((v) => !_draft[v.id]!.isEmpty).length} ${tr('noted')}',
              if (h.followUp > 0) tr('visit again'),
            ].join(' · '),
            style: const TextStyle(color: Pal.muted, fontSize: 14),
          ),
        ),
        const SizedBox(height: 18),
        if (people == null)
          const Padding(
            padding: EdgeInsets.only(top: 60),
            child: Center(child: CircularProgressIndicator(color: Pal.red)),
          )
        else if (people.isEmpty)
          const PaperCard(child: EmptyHint(icon: Icons.group_off_rounded, message: 'Nobody is in this house now.'))
        else ...[
          _everyone(people),
          const SizedBox(height: 14),
          for (final v in people)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _PersonCard(
                voter: v,
                draft: _draft[v.id]!,
                open: _open == v.id,
                alone: people.length == 1,
                onOpen: () => setState(() => _open = _open == v.id ? null : v.id),
                onChange: (u) => _set(v, u),
                onPage: () => _voterPage(v),
              ),
            ),
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _familyPage,
              style: TextButton.styleFrom(foregroundColor: Pal.red),
              icon: const Icon(Icons.person_add_alt_1_rounded, size: 20),
              label: const Text('Someone missing, or in the wrong house?',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(8, 6, 8, 0),
            child: Text('Note side and community only as people told you or as you saw yourself. Never guess from a name.',
                style: TextStyle(color: Pal.muted, fontSize: 12.5, height: 1.4)),
          ),
        ],
      ],
    );
  }

  Widget _everyone(List<Voter> people) {
    final here = [for (final v in people) if (!_gone(_draft[v.id]!)) v];
    VoterSide? side;
    if (here.isNotEmpty) {
      final s = _draft[here.first.id]!.side;
      if (here.every((v) => _draft[v.id]!.side == s)) side = s;
    }
    VoterCommunity? community = _draft[people.first.id]!.community;
    if (people.any((v) => _draft[v.id]!.community != community)) community = null;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      decoration: BoxDecoration(color: Pal.cream, borderRadius: BorderRadius.circular(22)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (people.length > 1) ...[
          Text('Everyone in this house', style: Pal.serif(size: 17)),
          const SizedBox(height: 2),
          const Text('One tap for all. Then change anyone who is different.',
              style: TextStyle(color: Pal.muted, fontSize: 12.5)),
          const SizedBox(height: 11),
          SideButtons(value: side, onPick: _sideForAll, height: 50),
          const SizedBox(height: 14),
        ],
        const Text('Community, if they told you',
            style: TextStyle(color: Pal.inkSoft, fontSize: 13, fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final c in VoterCommunity.values)
            SoftChip(label: c.label, color: Pal.ink, selected: c == community, onTap: () => _communityForAll(c)),
        ]),
      ]),
    );
  }

  Widget _bar() {
    final n = _dirty.length;
    final last = _next() == null;
    return Container(
      padding: EdgeInsets.fromLTRB(16, 10, 16, 10 + MediaQuery.paddingOf(context).bottom),
      decoration: const BoxDecoration(
        color: Pal.paper,
        border: Border(top: BorderSide(color: Pal.edge)),
      ),
      child: Row(children: [
        OutlinedButton(
          onPressed: _saving ? null : _nobodyHome,
          style: OutlinedButton.styleFrom(
            foregroundColor: Pal.inkSoft,
            minimumSize: const Size(0, 54),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            side: const BorderSide(color: Pal.line),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          ),
          child: const Text('Nobody home', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: FilledButton(
            onPressed: _saving ? null : _saveAndNext,
            style: FilledButton.styleFrom(
              backgroundColor: Pal.red,
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(54),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(
                    _saving
                        ? 'Saving…'
                        : n > 0
                            ? (last ? 'Save and finish' : 'Save · next house')
                            : (last ? 'Finish' : 'Next house'),
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                if (!last && !_saving) ...[
                  const SizedBox(width: 8),
                  const Icon(Icons.arrow_forward_rounded, size: 21),
                ],
              ]),
            ),
          ),
        ),
      ]),
    );
  }

  /// No house left on this round, or only those skipped.
  Widget _roundOver() {
    final all = _houses!;
    final left = all.where(_left).length;
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 60, 24, 32),
      children: [
        Center(
          child: Container(
            width: 104,
            height: 104,
            decoration: const BoxDecoration(color: Color(0xFFE4F0E9), shape: BoxShape.circle),
            child: Icon(left == 0 ? Icons.verified_rounded : Icons.check_rounded, color: atlasGreen, size: 54),
          ),
        ),
        const SizedBox(height: 24),
        Text(left == 0 ? 'Every house is visited' : 'Round finished',
            textAlign: TextAlign.center, style: Pal.serif(size: 28)),
        const SizedBox(height: 8),
        m.Text(
          [
            if (_finished.isNotEmpty) '${voterNum(_finished.length)} ${tr(_finished.length == 1 ? 'house noted' : 'houses noted')}',
            if (left > 0) '${voterNum(left)} ${tr(left == 1 ? 'house left for another day' : 'houses left for another day')}',
          ].join('. '),
          textAlign: TextAlign.center,
          style: const TextStyle(color: Pal.muted, fontSize: 15, height: 1.4),
        ),
        const SizedBox(height: 30),
        FilledButton(
          onPressed: _leave,
          style: FilledButton.styleFrom(
            backgroundColor: Pal.red,
            minimumSize: const Size.fromHeight(54),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          ),
          child: const Text('Back to Voters', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        ),
        if (left > 0) ...[
          const SizedBox(height: 8),
          TextButton(
            onPressed: () {
              setState(() {
                _skipped.clear();
                _over = false;
                _at = all.indexWhere(_left);
              });
              _load();
            },
            style: TextButton.styleFrom(foregroundColor: Pal.red, minimumSize: const Size.fromHeight(48)),
            child: const Text('Go through the houses left', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
          ),
        ],
      ],
    );
  }
}

/// The six sides in one row, for a thumb.
class SideButtons extends StatelessWidget {
  const SideButtons({super.key, required this.value, required this.onPick, this.height = 46});

  final VoterSide? value;
  final ValueChanged<VoterSide> onPick;
  final double height;

  @override
  Widget build(BuildContext context) => Row(children: [
        for (final (i, s) in VoterSide.values.indexed) ...[
          if (i > 0) const SizedBox(width: 5),
          Expanded(
            child: Semantics(
              button: true,
              selected: s == value,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onPick(s),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  height: height,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    color: s == value ? s.color : Color.alphaBlend(s.color.withValues(alpha: 0.10), Colors.white),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(s.label,
                        maxLines: 1,
                        style: TextStyle(
                          color: s == value ? (s.color.computeLuminance() < 0.32 ? Colors.white : Pal.ink) : Pal.ink,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        )),
                  ),
                ),
              ),
            ),
          ),
        ],
      ]);
}

/// One voter of the house: the side at once, the rest when opened.
class _PersonCard extends StatelessWidget {
  const _PersonCard({
    required this.voter,
    required this.draft,
    required this.open,
    required this.alone,
    required this.onOpen,
    required this.onChange,
    required this.onPage,
  });

  final Voter voter;
  final VoterUpdate draft;
  final bool open;
  final bool alone;
  final VoidCallback onOpen;
  final ValueChanged<VoterUpdate> onChange;
  final VoidCallback onPage;

  @override
  Widget build(BuildContext context) {
    final v = voter;
    final u = draft;
    final job = VoterJob.parse(u.employment);
    final facts = [
      if (u.status != null) tr(u.status!.label),
      if (job != null) tr(job.label) else if (u.employment.trim().isNotEmpty) u.employment.trim(),
      if (u.life.votePlan != null)
        tr(switch (u.life.votePlan!) {
          VotePlan.coming => 'Will vote',
          VotePlan.notComing => 'Will not vote',
          VotePlan.notSure => 'Not sure to vote',
        }),
      for (final n in u.needs) tr(_need(n)),
    ];
    final gone = u.status?.gone ?? false;
    return PaperCard(
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              m.Text(v.name,
                  style: TextStyle(
                      color: gone ? Pal.muted : Pal.ink, fontSize: 17, fontWeight: FontWeight.w700, height: 1.25)),
              const SizedBox(height: 1),
              m.Text(
                [
                  '${v.age ?? '–'}',
                  if (v.genderLabel.isNotEmpty) tr(v.genderLabel),
                  if (v.relationName != null) '${tr(v.relationLabel)}: ${v.relationName}',
                ].join(', '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Pal.muted, fontSize: 13),
              ),
            ]),
          ),
          const SizedBox(width: 8),
          Icon(
            u.isEmpty ? Icons.radio_button_unchecked_rounded : Icons.check_circle_rounded,
            color: u.isEmpty ? const Color(0xFFCFC5BF) : atlasGreen,
            size: 23,
          ),
        ]),
        const SizedBox(height: 11),
        SideButtons(value: u.side, onPick: (s) => onChange(changeUpdate(u, side: u.side == s ? null : s))),
        InkWell(
          onTap: onOpen,
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(2, 11, 0, 7),
            child: Row(children: [
              Expanded(
                child: facts.isEmpty
                    ? const Text('Job, where now, needs',
                        style: TextStyle(color: Pal.muted, fontSize: 13, fontWeight: FontWeight.w500))
                    : m.Text(facts.join(' · '),
                        maxLines: open ? 3 : 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Pal.inkSoft, fontSize: 13, fontWeight: FontWeight.w600)),
              ),
              Icon(open ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: Pal.muted, size: 22),
            ]),
          ),
        ),
        if (open) ...[
          _head('Where now?'),
          _chips([
            SoftChip(
                label: 'Here', color: Pal.ink, selected: u.status == null, onTap: () => onChange(changeUpdate(u, status: null))),
            for (final s in VoterStatus.values)
              SoftChip(
                  label: s.label, color: Pal.ink, selected: u.status == s, onTap: () => onChange(changeUpdate(u, status: s))),
          ]),
          if (u.status == null || u.status!.mayCome) ...[
            _head('Will they vote?'),
            _chips([
              for (final (p, l) in const [
                (VotePlan.coming, 'Yes'),
                (VotePlan.notComing, 'No'),
                (VotePlan.notSure, 'Not sure'),
              ])
                SoftChip(
                    label: l,
                    color: Pal.ink,
                    selected: u.life.votePlan == p,
                    onTap: () => onChange(changeUpdate(u, plan: u.life.votePlan == p ? null : p))),
            ]),
          ],
          _head('Needs'),
          _chips([
            for (final n in VoterNeed.values)
              SoftChip(
                label: _need(n),
                icon: n.icon,
                color: Pal.ink,
                selected: u.needs.contains(n),
                onTap: () => onChange(
                    changeUpdate(u, needs: u.needs.contains(n) ? ({...u.needs}..remove(n)) : {...u.needs, n})),
              ),
          ]),
          _head('Job'),
          _chips([
            for (final j in VoterJob.values)
              SoftChip(
                  label: j.label,
                  color: Pal.ink,
                  selected: job == j,
                  onTap: () => onChange(changeUpdate(u, job: job == j ? '' : j.db))),
          ]),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: onPage,
              style: TextButton.styleFrom(foregroundColor: Pal.red, padding: EdgeInsets.zero),
              icon: const Icon(Icons.phone_outlined, size: 19),
              label: const Text('Phone, birthday, remark and voter ID',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
            ),
          ),
        ],
      ]),
    );
  }

  static String _need(VoterNeed n) => switch (n) {
        VoterNeed.transport => 'Transport',
        VoterNeed.homeVote => 'Home voting',
        VoterNeed.correction => 'Roll correction',
        VoterNeed.followUp => 'Visit again',
      };

  static Widget _head(String t) => Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 8),
        child: Text(t, style: const TextStyle(color: Pal.ink, fontSize: 13.5, fontWeight: FontWeight.w600)),
      );

  static Widget _chips(List<Widget> c) => Wrap(spacing: 8, runSpacing: 8, children: c);
}
