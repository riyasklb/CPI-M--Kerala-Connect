import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../../backend/backend.dart';
import '../../l10n/l10n.dart';
import '../data/org_models.dart';
import '../data/org_repository.dart';
import '../org_tiles.dart' show unitPathLabel;
import '../org_ui.dart';
import '../utils/org_format.dart';
import '../../home/party_style.dart' show Pal;

// Who receives a circular. Three choices: all secretaries, all secretaries
// and members, or the committees and branches the sender picks.

const Color _red = Color(0xFFB3121B);
const Color _tint = Color(0xFFFDF1EF);

/// "All secretaries and members", or "Kochi Area Committee +2 more ·
/// Secretaries".
String recipientsLabel(CircularRecipients to) {
  if (to.mode != SendMode.chosen) {
    return tr(to.toMembers ? 'All secretaries and members' : 'All secretaries');
  }
  final repo = OrgRepository.instance;
  final names = [for (final id in to.unitIds) if (repo.hasUnit(id)) tr(repo.unit(id).name)];
  final shown = names.take(2).join(', ');
  return [
    names.length > 2 ? '$shown +${names.length - 2} ${tr('more')}' : shown,
    if (to.below) tr('and everything under them'),
    tr(to.toMembers ? 'Secretaries and members' : 'Secretaries only'),
  ].where((s) => s.isNotEmpty).join(' · ');
}

/// How many people in the app a choice reaches, counted by the server.
class CircularReach {
  CircularReach._();

  static final Map<String, int> _people = {};

  static Future<int?> people(CircularRecipients to) async {
    if (!to.isComplete) return 0;
    final key = to.key;
    final known = _people[key];
    if (known != null) return known;
    try {
      final r = await Backend.db.rpc('circular_reach', params: {
        'p_members': to.toMembers,
        'p_units': to.units,
        'p_below': to.below,
      }) as Map<String, dynamic>;
      return _people[key] = (r['people'] as num).toInt();
    } catch (e) {
      debugPrint('circular reach: $e');
      return null;
    }
  }

  /// Members come and go: count afresh each time a circular is written.
  static void forget() => _people.clear();
}

/// The Send to step: the three choices and, for the third, what was picked.
class CircularSendTo extends StatelessWidget {
  const CircularSendTo({super.key, required this.value, required this.onChanged});

  final CircularRecipients value;
  final ValueChanged<CircularRecipients> onChanged;

  Future<void> _pick(BuildContext context) async {
    final ids = await showUnitPicker(context, value.unitIds);
    if (ids != null) onChanged(value.copyWith(mode: SendMode.chosen, unitIds: ids));
  }

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final chosen = value.mode == SendMode.chosen;
    final units = [for (final id in value.unitIds) if (repo.hasUnit(id)) repo.unit(id)];
    final canGoBelow = units.any((u) => repo.childrenOf(u.id).isNotEmpty);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Choice(
          title: 'All secretaries',
          about: 'District, area, local and branch',
          to: value.copyWith(mode: SendMode.secretaries),
          selected: value.mode == SendMode.secretaries,
          onTap: () => onChanged(value.copyWith(mode: SendMode.secretaries)),
        ),
        _Choice(
          title: 'All secretaries and members',
          about: 'Everyone, in every committee and branch',
          to: value.copyWith(mode: SendMode.everyone),
          selected: value.mode == SendMode.everyone,
          onTap: () => onChanged(value.copyWith(mode: SendMode.everyone)),
        ),
        _Choice(
          title: 'Specific committees or branches',
          about: 'You choose which ones',
          to: value.copyWith(mode: SendMode.chosen),
          selected: chosen,
          onTap: () {
            onChanged(value.copyWith(mode: SendMode.chosen));
            if (units.isEmpty) _pick(context);
          },
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: !chosen
              ? const SizedBox(width: double.infinity)
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 6),
                    for (final u in units)
                      _PickedRow(
                        unit: u,
                        onRemove: () => onChanged(value.copyWith(
                          unitIds: [for (final id in value.unitIds) if (id != u.id) id],
                        )),
                      ),
                    OutlinedButton.icon(
                      onPressed: () => _pick(context),
                      style: orgOutlinedButton,
                      icon: const Icon(Icons.add_rounded, size: 20),
                      label: Text(units.isEmpty ? 'Choose committees or branches' : 'Add or change'),
                    ),
                    if (units.isNotEmpty) ...[
                      const SizedBox(height: 18),
                      const Text('Who in them?',
                          style: TextStyle(fontWeight: FontWeight.w600, color: OrgColors.text, fontSize: 13)),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: _Half(
                              label: 'Secretaries only',
                              selected: !value.members,
                              onTap: () => onChanged(value.copyWith(members: false)),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _Half(
                              label: 'Secretaries and members',
                              selected: value.members,
                              onTap: () => onChanged(value.copyWith(members: true)),
                            ),
                          ),
                        ],
                      ),
                      if (canGoBelow) ...[
                        const SizedBox(height: 8),
                        Material(
                          type: MaterialType.transparency,
                          child: SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            value: value.below,
                            onChanged: (v) => onChanged(value.copyWith(below: v)),
                            activeTrackColor: _red,
                            title: const Text('Also everything under them',
                                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: OrgColors.text)),
                            subtitle: const Text('All their committees and branches',
                                style: TextStyle(fontSize: 12, color: OrgColors.muted)),
                          ),
                        ),
                      ],
                    ],
                  ],
                ),
        ),
      ],
    );
  }
}

/// One of the three choices: what it is, and how many people it reaches.
class _Choice extends StatefulWidget {
  const _Choice({
    required this.title,
    required this.about,
    required this.to,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String about;
  final CircularRecipients to;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_Choice> createState() => _ChoiceState();
}

class _ChoiceState extends State<_Choice> {
  int? _people;
  String? _for;

  @override
  void initState() {
    super.initState();
    _count();
  }

  @override
  void didUpdateWidget(_Choice old) {
    super.didUpdateWidget(old);
    if (widget.to.key != _for) _count();
  }

  Future<void> _count() async {
    final key = _for = widget.to.key;
    final n = await CircularReach.people(widget.to);
    if (mounted && key == _for) setState(() => _people = n);
  }

  @override
  Widget build(BuildContext context) {
    final on = widget.selected;
    final n = _people;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: on,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Material(
          color: on ? _tint : Colors.white,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            onTap: () {
              HapticFeedback.selectionClick();
              widget.onTap();
            },
            borderRadius: BorderRadius.circular(16),
            child: Container(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: on ? _red : OrgColors.line, width: 1.4),
              ),
              child: Row(
                children: [
                  Icon(on ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                      color: on ? _red : OrgColors.muted, size: 22),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(widget.title,
                            style: const TextStyle(fontWeight: FontWeight.w600, color: OrgColors.text, fontSize: 15)),
                        const SizedBox(height: 2),
                        Text(widget.about,
                            style: const TextStyle(color: OrgColors.muted, fontSize: 12.5, height: 1.35)),
                        if (n != null && n > 0) ...[
                          const SizedBox(height: 4),
                          Text(
                            n == 1 ? tr('1 person in the app') : '${formatIndian(n)} ${tr('people in the app')}',
                            style: const TextStyle(color: _red, fontSize: 12.5, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A picked committee or branch, with a cross to take it out.
class _PickedRow extends StatelessWidget {
  const _PickedRow({required this.unit, required this.onRemove});

  final OrgUnit unit;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.only(left: 12),
        decoration: BoxDecoration(
          color: _tint,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            Icon(unit.level.icon, size: 19, color: _red),
            const SizedBox(width: 10),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: _UnitText(unit: unit),
              ),
            ),
            IconButton(
              tooltip: tr('Remove'),
              onPressed: onRemove,
              icon: const Icon(Icons.close_rounded, size: 19, color: OrgColors.muted),
            ),
          ],
        ),
      );
}

class _UnitText extends StatelessWidget {
  const _UnitText({required this.unit});

  final OrgUnit unit;

  @override
  Widget build(BuildContext context) {
    final path = unitPathLabel(unit);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(unit.name,
            style: const TextStyle(color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w600, height: 1.3)),
        if (path != null && path.isNotEmpty)
          Text(path, style: const TextStyle(color: OrgColors.muted, fontSize: 12, height: 1.35)),
      ],
    );
  }
}

/// One half of "Secretaries only | Secretaries and members".
class _Half extends StatelessWidget {
  const _Half({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        inMutuallyExclusiveGroup: true,
        checked: selected,
        child: InkWell(
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          borderRadius: BorderRadius.circular(14),
          child: Container(
            height: 54,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: selected ? _red : Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: selected ? _red : OrgColors.line),
            ),
            child: Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: selected ? Colors.white : OrgColors.text,
                fontSize: 13,
                height: 1.25,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      );
}

/// Tick committees and branches: search, or open a committee to see the
/// ones under it. Returns the ticked ids, or null when closed.
Future<List<String>?> showUnitPicker(BuildContext context, List<String> picked) =>
    showOrgSheet<List<String>>(context, _UnitPicker(picked: picked));

class _UnitPicker extends StatefulWidget {
  const _UnitPicker({required this.picked});

  final List<String> picked;

  @override
  State<_UnitPicker> createState() => _UnitPickerState();
}

class _UnitPickerState extends State<_UnitPicker> {
  final OrgRepository _repo = OrgRepository.instance;
  final _search = TextEditingController();
  final _scroll = ScrollController();
  late final List<String> _picked = [...widget.picked];
  late String _at = _repo.root.id;

  @override
  void dispose() {
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _toggle(String id) {
    HapticFeedback.selectionClick();
    setState(() => _picked.contains(id) ? _picked.remove(id) : _picked.add(id));
  }

  void _open(String id) {
    setState(() => _at = id);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  /// "14 District Committees": what opening a committee shows.
  String? _below(OrgUnit u) {
    final under = _repo.childrenOf(u.id);
    if (under.isEmpty) return null;
    final level = under.first.level;
    return '${under.length} ${tr(under.length == 1 ? level.title : level.plural)}';
  }

  @override
  Widget build(BuildContext context) {
    final q = _search.text.trim().toLowerCase();
    final here = _repo.unit(_at);
    final atTop = here.parentId == null;
    final found = q.isEmpty
        ? const <OrgUnit>[]
        : _repo
            .subtreeOf(_repo.root.id)
            .where((u) =>
                u.name.toLowerCase().contains(q) ||
                u.place.toLowerCase().contains(q) ||
                tr(u.name).toLowerCase().contains(q))
            .take(60)
            .toList();
    final rows = q.isNotEmpty
        ? [for (final u in found) _row(u, inSearch: true)]
        : [
            _row(here, self: true),
            for (final u in _repo.childrenOf(_at)) _row(u),
          ];
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.88,
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 10),
            const SheetHandle(),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 8, 0),
              child: Row(
                children: [
                  const Expanded(
                    child: Text('Choose committees or branches',
                        style: TextStyle(fontFamily: Pal.serifFont, fontFamilyFallback: Pal.serifFallback, letterSpacing: -0.3, color: OrgColors.text, fontSize: 18, fontWeight: FontWeight.w600)),
                  ),
                  IconButton(
                    tooltip: tr('Close'),
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, color: OrgColors.muted),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: TextField(
                controller: _search,
                onChanged: (_) => setState(() {}),
                textInputAction: TextInputAction.search,
                autocorrect: false,
                enableSuggestions: false,
                decoration: orgInput('Search by name or place', icon: Icons.search_rounded).copyWith(
                  suffixIcon: q.isEmpty
                      ? null
                      : IconButton(
                          tooltip: tr('Clear'),
                          onPressed: () => setState(_search.clear),
                          icon: const Icon(Icons.close_rounded, size: 18),
                        ),
                ),
              ),
            ),
            if (q.isEmpty && !atTop)
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 6, 16, 0),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => _open(here.parentId!),
                    style: TextButton.styleFrom(foregroundColor: _red),
                    icon: const Icon(Icons.arrow_back_rounded, size: 18),
                    label: Text(_repo.unit(here.parentId!).name,
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                  ),
                ),
              ),
            Expanded(
              child: rows.isEmpty
                  ? const Center(
                      child: EmptyHint(icon: Icons.search_off_rounded, message: 'No committee or branch found.'))
                  : ListView(
                      controller: _scroll,
                      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                      children: rows,
                    ),
            ),
            Container(
              padding: EdgeInsets.fromLTRB(16, 10, 16, 10 + MediaQuery.paddingOf(context).bottom),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: OrgColors.line)),
              ),
              child: FilledButton(
                onPressed: _picked.isEmpty ? null : () => Navigator.of(context).pop(_picked),
                style: orgFilledButton,
                child: Text(_picked.isEmpty
                    ? tr('Tick the ones that receive it')
                    : '${tr('Done')} · ${_picked.length} ${tr('ticked')}'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(OrgUnit u, {bool self = false, bool inSearch = false}) {
    final on = _picked.contains(u.id);
    final below = self || inSearch ? null : _below(u);
    final path = inSearch ? unitPathLabel(u) : null;
    return Padding(
      // The committee itself stands a little apart from those under it.
      padding: EdgeInsets.only(bottom: self ? 14 : 8),
      child: Material(
        color: on ? _tint : Colors.white,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: on ? _red : OrgColors.line, width: 1.2),
          ),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Semantics(
                    checked: on,
                    child: InkWell(
                      onTap: () => _toggle(u.id),
                      borderRadius: BorderRadius.circular(16),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 13, 10, 13),
                        child: Row(
                          children: [
                            Icon(on ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded,
                                size: 23, color: on ? _red : OrgColors.muted),
                            const SizedBox(width: 11),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(u.name,
                                      style: const TextStyle(
                                          color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w600, height: 1.3)),
                                  if (path != null && path.isNotEmpty)
                                    Text(path, style: const TextStyle(color: OrgColors.muted, fontSize: 12, height: 1.35)),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                if (below != null) ...[
                  const VerticalDivider(width: 1, color: OrgColors.line, indent: 10, endIndent: 10),
                  InkWell(
                    onTap: () => _open(u.id),
                    borderRadius: BorderRadius.circular(16),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 82,
                            child: Text(below,
                                textAlign: TextAlign.right,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    color: _red, fontSize: 12, fontWeight: FontWeight.w600, height: 1.25)),
                          ),
                          const Icon(Icons.chevron_right_rounded, color: _red, size: 22),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
