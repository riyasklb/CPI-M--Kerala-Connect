import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../../geography/geo_repository.dart';
import '../../home/party_style.dart' show Pal;
import '../../l10n/l10n.dart';
import '../data/org_models.dart';
import '../data/org_repository.dart';
import '../data/org_session.dart';
import '../org_routes.dart';
import '../org_tiles.dart' show unitPathLabel;
import '../org_ui.dart';
import '../widgets/member_sheet.dart';

enum _Show {
  all('All'),
  members('Members'),
  committees('Committees');

  const _Show(this.label);

  final String label;
}

/// Find a person (name or phone number) or a committee (name or place), in
/// the user's own committee and below. Before anything is typed it offers
/// what was opened last and the committees directly below, so the page is
/// never empty.
class OrgSearchScreen extends StatefulWidget {
  const OrgSearchScreen({super.key});

  @override
  State<OrgSearchScreen> createState() => _OrgSearchScreenState();
}

class _OrgSearchScreenState extends State<OrgSearchScreen> {
  /// What was opened from here, newest first; kept while the app is open,
  /// for one login.
  static final List<String> _recent = [];
  static String? _recentFor;

  /// How many of each kind "All" shows.
  static const _few = 4;

  final _q = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();
  _Show _show = _Show.all;

  @override
  void initState() {
    super.initState();
    final me = OrgSession.instance.memberId;
    if (_recentFor != me) {
      _recent.clear();
      _recentFor = me;
    }
  }

  @override
  void dispose() {
    _q.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _typed(String _) {
    if (_scroll.hasClients) _scroll.jumpTo(0);
    setState(() => _show = _Show.all);
  }

  void _clear() {
    _q.clear();
    _typed('');
    _focus.requestFocus();
  }

  void _remember(String key) => setState(() {
        _recent
          ..remove(key)
          ..insert(0, key);
        if (_recent.length > 5) _recent.removeLast();
      });

  void _openMember(Member m) {
    _focus.unfocus();
    _remember('m:${m.id}');
    showMemberSheet(context, m.id);
  }

  void _openUnit(OrgUnit u) {
    _focus.unfocus();
    _remember('u:${u.id}');
    openCommittee(context, u.id);
  }

  Widget _member(Member m, [String query = '']) => _MemberRow(member: m, query: query, onTap: () => _openMember(m));
  Widget _unit(OrgUnit u, [String query = '']) => _UnitRow(unit: u, query: query, onTap: () => _openUnit(u));

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final unit = repo.unit(OrgSession.instance.unitId);
    final query = _q.text.trim();
    return Scaffold(
      backgroundColor: OrgColors.background,
      appBar: AppBar(
        backgroundColor: OrgColors.background,
        surfaceTintColor: Colors.transparent,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Search', style: Pal.serif(size: 19, weight: FontWeight.w600)),
            Text(
              repo.childrenOf(unit.id).isEmpty ? tr(unit.name) : '${tr(unit.name)} ${tr('and below')}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  fontFamily: Pal.sansFont,
                  fontFamilyFallback: Pal.sansFallback,
                  color: OrgColors.muted,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w400),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: _SearchBox(controller: _q, focus: _focus, onChanged: _typed, onClear: _clear),
          ),
          Expanded(
            child: ListView(
              controller: _scroll,
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: EdgeInsets.fromLTRB(16, 4, 16, 32 + MediaQuery.paddingOf(context).bottom),
              children: query.isEmpty ? _start(unit) : _results(query, unit),
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------ before typing

  List<Widget> _start(OrgUnit unit) {
    final repo = OrgRepository.instance;
    final recent = [
      for (final k in _recent)
        if (k.startsWith('m:') && repo.knowsMember(k.substring(2)))
          _member(repo.member(k.substring(2)))
        else if (k.startsWith('u:') && repo.hasUnit(k.substring(2)))
          _unit(repo.unit(k.substring(2))),
    ];
    final below = repo.childrenOf(unit.id);
    return [
      if (recent.isNotEmpty) ...[
        OrgSectionTitle(
          'Opened recently',
          trailing: TextButton(
            onPressed: () => setState(_recent.clear),
            style: TextButton.styleFrom(foregroundColor: OrgColors.brandRed),
            child: const Text('Clear', style: TextStyle(fontWeight: FontWeight.w600)),
          ),
        ),
        const SizedBox(height: 6),
        _Group(rows: recent),
        const SizedBox(height: 26),
      ],
      if (below.isNotEmpty) ...[
        OrgSectionTitle(below.first.level.plural),
        const SizedBox(height: 12),
        _Group(rows: [for (final u in below) _UnitRow(unit: u, query: '', showPath: false, onTap: () => _openUnit(u))]),
      ] else ...[
        const OrgSectionTitle('Members'),
        const SizedBox(height: 12),
        _Group(rows: [
          for (final m in _find('', unit.id).members) _member(m),
        ]),
      ],
    ];
  }

  // ------------------------------------------------------------ results

  List<Widget> _results(String query, OrgUnit unit) {
    final found = _find(query, unit.id);
    final members = found.members, units = found.units;
    if (members.isEmpty && units.isEmpty) return [_Nothing(query: query, onClear: _clear)];
    final both = members.isNotEmpty && units.isNotEmpty;
    final show = both ? _show : (members.isEmpty ? _Show.committees : _Show.members);

    List<Widget> section(_Show kind, String title, int total, Widget Function(int) row) {
      final few = show == _Show.all && total > _few + 1;
      return [
        OrgSectionTitle(title,
            trailing: Text('$total', style: const TextStyle(color: OrgColors.muted, fontSize: 14, fontWeight: FontWeight.w600))),
        const SizedBox(height: 12),
        _Group(
          rows: [for (var i = 0; i < (few ? _few : total.clamp(0, 60)); i++) row(i)],
          footer: few
              ? InkWell(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    if (_scroll.hasClients) _scroll.jumpTo(0);
                    setState(() => _show = kind);
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    child: Center(
                      child: Text('${tr('See all')} ($total)',
                          style: const TextStyle(color: OrgColors.brandRed, fontSize: 14, fontWeight: FontWeight.w600)),
                    ),
                  ),
                )
              : null,
        ),
        if (!few && total > 60)
          const Padding(
            padding: EdgeInsets.only(top: 10),
            child: Text('Type more letters to see fewer names.',
                textAlign: TextAlign.center, style: TextStyle(color: OrgColors.muted, fontSize: 12.5)),
          ),
        const SizedBox(height: 26),
      ];
    }

    return [
      if (both) ...[
        Row(
          children: [
            for (final s in _Show.values) ...[
              if (s != _Show.all) const SizedBox(width: 8),
              Expanded(
                flex: s == _Show.all ? 2 : 4,
                child: _Choice(
                  label: s.label,
                  selected: s == show,
                  onTap: () {
                    if (_scroll.hasClients) _scroll.jumpTo(0);
                    setState(() => _show = s);
                  },
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 18),
      ],
      if (units.isNotEmpty && show != _Show.members)
        ...section(_Show.committees, 'Committees', units.length, (i) => _unit(units[i], query)),
      if (members.isNotEmpty && show != _Show.committees)
        ...section(_Show.members, 'Members', members.length, (i) => _member(members[i], query)),
    ];
  }
}

// ---------------------------------------------------------------- finding

/// The same name is written in many ways (Riyas / Riyaz, Sreeja / Srija):
/// this brings them together, for when the letters as typed find nothing.
String _sound(String s) {
  var t = s.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');
  for (final (from, to) in const [
    ('ph', 'f'), ('sh', 's'), ('zh', 'l'), ('th', 't'), ('dh', 'd'), ('kh', 'k'), ('bh', 'b'),
    ('ee', 'i'), ('oo', 'u'), ('z', 's'), ('w', 'v'), ('y', 'i'),
  ]) {
    t = t.replaceAll(from, to);
  }
  return t.replaceAllMapped(RegExp(r'(.)\1+'), (m) => m[1]!);
}

/// 0: starts with it. 1: a later word does. 2: somewhere inside. 3: sounds
/// like it. Null: no match.
int? _rank(String text, String q) {
  final t = text.toLowerCase();
  final at = t.indexOf(q);
  if (at == 0) return 0;
  if (at > 0) return RegExp('[ .]${RegExp.escape(q)}').hasMatch(t) ? 1 : 2;
  final sound = _sound(q);
  return sound.length >= 3 && _sound(text).contains(sound) ? 3 : null;
}

({List<Member> members, List<OrgUnit> units}) _find(String query, String withinUnitId) {
  final repo = OrgRepository.instance;
  final q = query.toLowerCase();
  final digits = query.replaceAll(RegExp(r'[^0-9]'), '');
  final byPhone = digits.length >= 4 && !RegExp(r'[^0-9+ \-]').hasMatch(query);
  // '+91 98460…' and '98460…' are the same number.
  final number = digits.length > 10 && digits.startsWith('91') ? digits.substring(2) : digits;

  final units = <(int, OrgUnit)>[];
  if (q.isNotEmpty && !byPhone) {
    for (final u in repo.subtreeOf(withinUnitId)) {
      final ranks = [_rank(u.name, q), _rank(u.place, q), _rank(tr(u.name), q)].whereType<int>().toList()..sort();
      if (ranks.isNotEmpty) units.add((ranks.first, u));
    }
    units.sort((a, b) {
      final byRank = a.$1.compareTo(b.$1);
      if (byRank != 0) return byRank;
      final byLevel = a.$2.level.index.compareTo(b.$2.level.index);
      return byLevel != 0 ? byLevel : a.$2.name.compareTo(b.$2.name);
    });
  }
  final members = <(int, Member)>[
    for (final m in repo.peopleWithin(withinUnitId))
      if (q.isEmpty)
        (0, m)
      else if (byPhone)
        if (m.localPhone.contains(number)) (0, m) else ...const []
      else if (_rank(m.name, q) ?? _rank(tr(m.name), q) case final r?)
        (r, m),
  ]..sort((a, b) {
      final byRank = a.$1.compareTo(b.$1);
      return byRank != 0 ? byRank : a.$2.name.compareTo(b.$2.name);
    });
  return (members: [for (final (_, m) in members) m], units: [for (final (_, u) in units) u]);
}

// ----------------------------------------------------------------- pieces

class _SearchBox extends StatelessWidget {
  const _SearchBox({required this.controller, required this.focus, required this.onChanged, required this.onClear});

  final TextEditingController controller;
  final FocusNode focus;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder border(Color c, double w) =>
        OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: c, width: w));
    return TextField(
      controller: controller,
      focusNode: focus,
      autofocus: true,
      // Names are not dictionary words: no "Riya's" for "riyas".
      autocorrect: false,
      enableSuggestions: false,
      textInputAction: TextInputAction.search,
      onChanged: onChanged,
      cursorColor: OrgColors.brandRed,
      style: const TextStyle(color: OrgColors.text, fontSize: 16),
      decoration: InputDecoration(
        hintText: tr('Name, phone number or place'),
        hintStyle: const TextStyle(color: OrgColors.muted, fontSize: 15),
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(vertical: 15),
        prefixIcon: const Icon(Icons.search_rounded, color: OrgColors.brandRed, size: 23),
        suffixIcon: controller.text.isEmpty
            ? null
            : IconButton(
                tooltip: tr('Clear'),
                onPressed: onClear,
                icon: const Icon(Icons.cancel_rounded, color: OrgColors.muted, size: 21),
              ),
        enabledBorder: border(OrgColors.line, 1.2),
        focusedBorder: border(OrgColors.brandRed, 1.4),
      ),
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: selected,
        child: InkWell(
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          borderRadius: BorderRadius.circular(12),
          child: Container(
            height: 40,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            decoration: BoxDecoration(
              color: selected ? const Color(0xFFFDF1EF) : Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: selected ? OrgColors.brandRed : OrgColors.line),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(label,
                  style: TextStyle(
                    color: selected ? OrgColors.brandRed : OrgColors.text,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  )),
            ),
          ),
        ),
      );
}

/// Rows in one white card, a thin line between them.
class _Group extends StatelessWidget {
  const _Group({required this.rows, this.footer});

  final List<Widget> rows;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final all = [...rows, if (footer != null) footer!];
    return OrgCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, r) in all.indexed) ...[
            if (i > 0) Divider(height: 1, thickness: 0.6, indent: r == footer ? 0 : 68, color: OrgColors.line),
            r,
          ],
        ],
      ),
    );
  }
}

/// [text] with the letters that were typed in red.
class _Marked extends StatelessWidget {
  const _Marked(this.text, this.query);

  final String text;
  final String query;

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(color: OrgColors.text, fontSize: 15, fontWeight: FontWeight.w600, height: 1.3);
    final at = query.isEmpty ? -1 : text.toLowerCase().indexOf(query.toLowerCase());
    if (at < 0) return Text.rich(TextSpan(text: text), style: style);
    final end = at + query.length;
    return Text.rich(
      TextSpan(children: [
        TextSpan(text: text.substring(0, at)),
        TextSpan(text: text.substring(at, end), style: const TextStyle(color: OrgColors.brandRed)),
        TextSpan(text: text.substring(end)),
      ]),
      style: style,
    );
  }
}

const _quiet = TextStyle(color: OrgColors.muted, fontSize: 12.5, height: 1.35);

class _MemberRow extends StatelessWidget {
  const _MemberRow({required this.member, required this.query, required this.onTap});

  final Member member;
  final String query;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final m = member;
    final seats = repo.seatsOf(m.id);
    final top = seats.firstOrNull;
    final geo = GeoRepository.instance.rolesOf(m.id);
    final where = top != null
        ? top.unit.name
        : m.homeBranchId != null && repo.hasUnit(m.homeBranchId!)
            ? repo.unit(m.homeBranchId!).name
            : null;
    final role = top != null ? top.role.labelAt(top.unit.level) : 'Member';
    // A number was typed: show which one it is.
    final number = RegExp(r'^[0-9+ \-]{4,}$').hasMatch(query) && m.localPhone.isNotEmpty;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
        child: Row(
          children: [
            InitialsAvatar(member: m, size: 42),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _Marked(tr(m.name), query),
                  const SizedBox(height: 1),
                  // Role and place each on a line of their own, never cut.
                  Text(where ?? 'Not in a branch or committee', style: _quiet),
                  if (where != null)
                    Text(seats.length > 1 ? '${tr(role)} · ${tr('${seats.length} committees')}' : role, style: _quiet),
                  if (number) Text(m.displayPhone, style: _quiet.copyWith(color: OrgColors.text)),
                  if (geo.isNotEmpty)
                    Text(
                      '${tr('Electoral admin')} · ${geo.map(GeoRepository.instance.roleAreaName).join(', ')}',
                      style: _quiet.copyWith(color: OrgColors.info, fontWeight: FontWeight.w600),
                    ),
                ],
              ),
            ),
            if (m.localPhone.isNotEmpty)
              IconButton(
                tooltip: tr('Call ${m.name}'),
                onPressed: () => contactMember(context, m, ContactMethod.call),
                icon: const Icon(Icons.call_rounded, color: OrgColors.success, size: 21),
              )
            else
              const Padding(
                padding: EdgeInsets.only(right: 8),
                child: Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
              ),
          ],
        ),
      ),
    );
  }
}

class _UnitRow extends StatelessWidget {
  const _UnitRow({required this.unit, required this.query, required this.onTap, this.showPath = true});

  final OrgUnit unit;

  /// Where it sits: "Ernakulam › Kochi".
  final bool showPath;
  final String query;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final path = showPath ? unitPathLabel(unit)?.split(' › ').map(tr).join(' › ') : null;
    final secretary = OrgRepository.instance.secretaryOf(unit.id);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: const BoxDecoration(color: Color(0xFFF7E3E1), shape: BoxShape.circle),
              child: Icon(unit.level.icon, color: OrgColors.brandRed, size: 21),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _Marked(tr(unit.name), query),
                  if (path != null) Text(path, style: _quiet),
                  if (secretary != null) Text('Secretary: ${secretary.name}', style: _quiet),
                ],
              ),
            ),
            const SizedBox(width: 6),
            const Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
          ],
        ),
      ),
    );
  }
}

class _Nothing extends StatelessWidget {
  const _Nothing({required this.query, required this.onClear});

  final String query;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 36, 20, 0),
        child: Column(
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: const BoxDecoration(color: Color(0xFFF7E3E1), shape: BoxShape.circle),
              child: const Icon(Icons.search_off_rounded, color: OrgColors.brandRed, size: 30),
            ),
            const SizedBox(height: 16),
            Text('${tr('Nothing found for')} “$query”',
                textAlign: TextAlign.center, style: Pal.serif(size: 18, weight: FontWeight.w600)),
            const SizedBox(height: 6),
            const Text('Try the first few letters of the name, or the phone number.',
                textAlign: TextAlign.center, style: TextStyle(color: OrgColors.muted, fontSize: 13.5, height: 1.4)),
            const SizedBox(height: 16),
            OutlinedButton(onPressed: onClear, style: orgOutlinedButton, child: const Text('Search again')),
          ],
        ),
      );
}
