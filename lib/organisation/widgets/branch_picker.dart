import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../data/org_models.dart';
import '../data/org_repository.dart';
import '../org_ui.dart';
import '../../l10n/l10n.dart';
import '../../home/party_style.dart' show Pal;

/// Opens the branch chooser; returns the chosen branch id (null if closed).
Future<String?> showBranchPicker(BuildContext context, {String? selectedId, String? withinUnitId}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => BranchPicker(selectedId: selectedId, withinUnitId: withinUnitId),
  );
}

/// Choose a branch: search by name or place, narrow by district, and pick
/// from cards grouped by area. The current choice is marked.
class BranchPicker extends StatefulWidget {
  const BranchPicker({super.key, this.selectedId, this.withinUnitId});

  final String? selectedId;

  /// Only branches under this committee (for adding someone to it).
  final String? withinUnitId;

  @override
  State<BranchPicker> createState() => _BranchPickerState();
}

class _BranchPickerState extends State<BranchPicker> {
  final _search = TextEditingController();
  String? _districtId;

  OrgRepository get _repo => OrgRepository.instance;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// District, area, local committee (and so on) above a branch.
  List<OrgUnit> _above(OrgUnit b) {
    final path = _repo.pathTo(b.id);
    return path.length <= 2 ? const [] : path.sublist(1, path.length - 1);
  }

  OrgUnit? _districtOf(OrgUnit b) =>
      _above(b).where((u) => u.level == OrgLevel.district).firstOrNull;

  @override
  Widget build(BuildContext context) {
    final q = _search.text.trim().toLowerCase();
    final scope = widget.withinUnitId;
    final all = _repo
        .unitsAt(OrgLevel.branch)
        .where((b) => scope == null || _repo.isWithin(b.id, scope))
        .toList();
    final districts = <String, OrgUnit>{
      for (final b in all)
        if (_districtOf(b) case final d?) d.id: d,
    }.values.toList()
      ..sort((a, b) => a.place.compareTo(b.place));

    final branches = all.where((b) {
      if (_districtId != null && _districtOf(b)?.id != _districtId) return false;
      if (q.isEmpty) return true;
      return b.name.toLowerCase().contains(q) ||
          b.place.toLowerCase().contains(q) ||
          _above(b).any((u) => u.place.toLowerCase().contains(q) || u.name.toLowerCase().contains(q));
    }).toList();

    // Group under "District · Area" headings, in path order.
    final groups = <String, List<OrgUnit>>{};
    for (final b in branches) {
      final above = _above(b);
      final key = above.take(2).map((u) => u.place).join(' · ');
      groups.putIfAbsent(key, () => []).add(b);
    }
    final keys = groups.keys.toList()..sort();

    final height = MediaQuery.sizeOf(context).height * 0.86;
    final bottom = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: Container(
        height: height,
        decoration: const BoxDecoration(
          color: OrgColors.background,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 10),
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: OrgColors.line,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            // Title row with close.
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 10, 0),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(13),
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFFE02020), Color(0xFF8E0606)],
                      ),
                    ),
                    child: const Icon(Icons.home_work_rounded, color: Colors.white, size: 22),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Choose your branch',
                          style: TextStyle(fontFamily: Pal.serifFont, fontFamilyFallback: Pal.serifFallback, letterSpacing: -0.3, 
                            color: OrgColors.text,
                            fontSize: 19,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'The one nearest to where you live or work',
                          style: TextStyle(color: OrgColors.muted, fontSize: 12.5),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: tr('Close'),
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, color: OrgColors.muted),
                  ),
                ],
              ),
            ),
            // Search.
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
              child: Container(
                height: 50,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(25),
                  border: Border.all(color: OrgColors.line),
                  boxShadow: [
                    BoxShadow(
                      color: OrgColors.deepRed.withValues(alpha: 0.05),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    const SizedBox(width: 16),
                    const Icon(Icons.search_rounded, color: OrgColors.brandRed, size: 22),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _search,
                        onChanged: (_) => setState(() {}),
                        textInputAction: TextInputAction.search,
                        style: const TextStyle(fontSize: 15, color: OrgColors.text),
                        decoration: InputDecoration(
                          isCollapsed: true,
                          border: InputBorder.none,
                          hintText: tr('Branch, place or area'),
                          hintStyle: const TextStyle(color: Color(0xFFA89A9A), fontSize: 15),
                        ),
                      ),
                    ),
                    if (_search.text.isNotEmpty)
                      IconButton(
                        tooltip: tr('Clear'),
                        onPressed: () => setState(_search.clear),
                        icon: const Icon(Icons.cancel_rounded, color: Color(0xFFC9B8B8), size: 20),
                      )
                    else
                      const SizedBox(width: 12),
                  ],
                ),
              ),
            ),
            // District filter.
            if (districts.length > 1)
              SizedBox(
                height: 52,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  children: [
                    _chip('All districts', _districtId == null, () => setState(() => _districtId = null)),
                    for (final d in districts)
                      _chip(d.place, _districtId == d.id, () => setState(() => _districtId = d.id)),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 4),
              child: Text(
                branches.length == 1 ? '1 branch' : '${branches.length} branches',
                style: const TextStyle(color: OrgColors.muted, fontSize: 12, fontWeight: FontWeight.w600),
              ),
            ),
            Expanded(
              child: branches.isEmpty
                  ? const _NoResults()
                  : ListView(
                      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: EdgeInsets.fromLTRB(16, 4, 16, 24 + MediaQuery.paddingOf(context).bottom),
                      children: [
                        for (final k in keys) ...[
                          if (k.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
                              child: Row(
                                children: [
                                  const Icon(Icons.place_rounded, size: 15, color: OrgColors.brandRed),
                                  const SizedBox(width: 5),
                                  Text(
                                    k,
                                    style: const TextStyle(
                                      color: OrgColors.text,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          for (final b in groups[k]!)
                            _BranchCard(
                              branch: b,
                              local: _above(b).length > 2 ? _above(b).sublist(2).map((u) => u.place).join(' › ') : '',
                              query: q,
                              selected: b.id == widget.selectedId,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                Navigator.of(context).pop(b.id);
                              },
                            ),
                        ],
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _chip(String label, bool selected, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? OrgColors.brandRed : Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: selected ? OrgColors.brandRed : OrgColors.line),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? Colors.white : OrgColors.text,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

class _BranchCard extends StatelessWidget {
  const _BranchCard({
    required this.branch,
    required this.local,
    required this.query,
    required this.selected,
    required this.onTap,
  });

  final OrgUnit branch;

  /// "Fort Kochi" (the local committee and anything between).
  final String local;
  final String query;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final name = tr(branch.name);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: selected ? OrgColors.brandRed.withValues(alpha: 0.06) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          splashColor: OrgColors.brandRed.withValues(alpha: 0.06),
          highlightColor: Colors.transparent,
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: selected ? OrgColors.brandRed.withValues(alpha: 0.5) : OrgColors.line,
                width: selected ? 1.4 : 1,
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: OrgLevel.branch.color.withValues(alpha: 0.10),
                  ),
                  child: Icon(OrgLevel.branch.icon, color: OrgLevel.branch.color, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text.rich(
                        _highlight(name, query),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: OrgColors.text,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (local.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            const Icon(Icons.subdirectory_arrow_right_rounded, size: 14, color: OrgColors.muted),
                            const SizedBox(width: 3),
                            Expanded(
                              child: Text(
                                '$local Local Committee',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: OrgColors.muted, fontSize: 12.5),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: selected ? OrgColors.brandRed : Colors.white,
                    border: Border.all(
                      color: selected ? OrgColors.brandRed : const Color(0xFFC9B8B8),
                      width: 1.6,
                    ),
                  ),
                  child: selected
                      ? const Icon(Icons.check_rounded, size: 16, color: Colors.white)
                      : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// [text] with the part matching [query] in brand red.
  static TextSpan _highlight(String text, String query) {
    if (query.isEmpty) return TextSpan(text: text);
    final i = text.toLowerCase().indexOf(query);
    if (i < 0) return TextSpan(text: text);
    return TextSpan(children: [
      TextSpan(text: text.substring(0, i)),
      TextSpan(
        text: text.substring(i, i + query.length),
        style: const TextStyle(color: OrgColors.brandRed),
      ),
      TextSpan(text: text.substring(i + query.length)),
    ]);
  }
}

class _NoResults extends StatelessWidget {
  const _NoResults();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.fromLTRB(32, 30, 32, 0),
      child: Column(
        children: [
          Icon(Icons.search_off_rounded, size: 44, color: Color(0xFFC9B8B8)),
          SizedBox(height: 10),
          Text(
            'No branch found',
            style: TextStyle(color: OrgColors.text, fontSize: 15, fontWeight: FontWeight.w600),
          ),
          SizedBox(height: 4),
          Text(
            'Try the name of your area or local committee.',
            textAlign: TextAlign.center,
            style: TextStyle(color: OrgColors.muted, fontSize: 13),
          ),
        ],
      ),
    );
  }
}
