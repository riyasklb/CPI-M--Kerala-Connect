import 'package:flutter/material.dart' hide Text;

import '../../backend/backend.dart';
import '../../l10n/l10n.dart';
import '../data/org_models.dart';
import '../data/org_repository.dart';
import '../org_ui.dart';
import 'top_toast.dart';

// Who receives a circular (concept note, flow 11): levels, each with the
// roles that get it, optionally only some districts. "All committee
// secretaries" is the default and works as circulars always did.

class AudiencePart {
  const AudiencePart(this.level, this.roles);

  final OrgLevel level;
  final Set<CommitteeRole> roles;

  Map<String, dynamic> toJson() => {
        'level': level.name,
        'roles': [for (final r in CommitteeRole.values) if (roles.contains(r)) r.name],
      };
}

class CircularAudience {
  const CircularAudience({
    required this.name,
    required this.parts,
    this.districts = const [],
    this.isSecretariesDefault = false,
    this.presetId,
  });

  final String name;
  final List<AudiencePart> parts;

  /// District unit ids; empty means every district.
  final List<String> districts;

  /// The usual circular: secretaries of the chosen levels (old path).
  final bool isSecretariesDefault;

  /// Saved by the State office (can be deleted).
  final String? presetId;

  List<Map<String, dynamic>> toJson() => [for (final p in parts) p.toJson()];

  String get key => '${toJson()}|${districts.join(',')}';

  static CircularAudience fromRow(Map<String, dynamic> r) => CircularAudience(
        name: r['name'] as String,
        presetId: r['id'] as String,
        districts: [for (final d in (r['districts'] as List? ?? const [])) d as String],
        parts: [
          for (final a in (r['audience'] as List).cast<Map<String, dynamic>>())
            AudiencePart(
              OrgLevel.values.byName(a['level'] as String),
              {for (final x in (a['roles'] as List)) CommitteeRole.values.byName(x as String)},
            ),
        ],
      );
}

const Set<CommitteeRole> _everyone = {CommitteeRole.secretary, CommitteeRole.secretariat, CommitteeRole.member};

/// The ready-made groups. The first is the default.
List<CircularAudience> builtInAudiences(Set<OrgLevel> secretaryLevels) => [
      CircularAudience(
        name: 'All committee secretaries',
        isSecretariesDefault: true,
        parts: [for (final l in secretaryLevels) AudiencePart(l, const {CommitteeRole.secretary})],
      ),
      const CircularAudience(
        name: 'State committee members only',
        parts: [AudiencePart(OrgLevel.state, _everyone)],
      ),
      const CircularAudience(
        name: 'State committee + district secretaries',
        parts: [
          AudiencePart(OrgLevel.state, _everyone),
          AudiencePart(OrgLevel.district, {CommitteeRole.secretary}),
        ],
      ),
      const CircularAudience(
        name: 'State and district committee members',
        parts: [
          AudiencePart(OrgLevel.state, _everyone),
          AudiencePart(OrgLevel.district, _everyone),
        ],
      ),
    ];

class AudienceApi {
  AudienceApi._();

  static final Map<String, ({int committees, int people})> _counts = {};

  static Future<({int committees, int people})?> count(CircularAudience a) async {
    if (a.parts.isEmpty) return (committees: 0, people: 0);
    final cached = _counts[a.key];
    if (cached != null) return cached;
    try {
      final r = await Backend.db.rpc('circular_audience_count', params: {
        'p_audience': a.toJson(),
        'p_districts': a.districts.isEmpty ? null : a.districts,
      }) as Map<String, dynamic>;
      final v = (committees: (r['committees'] as num).toInt(), people: (r['people'] as num).toInt());
      _counts[a.key] = v;
      return v;
    } catch (e) {
      debugPrint('audience count: $e');
      return null;
    }
  }

  static Future<List<CircularAudience>> presets() async {
    try {
      final rows = await Backend.db
          .from('circular_audience_presets')
          .select('id, name, audience, districts')
          .order('created_at');
      return [for (final r in rows) CircularAudience.fromRow(r)];
    } catch (e) {
      debugPrint('audience presets: $e');
      return const [];
    }
  }

  static Future<bool> save(String name, CircularAudience a) async {
    try {
      await Backend.db.from('circular_audience_presets').insert({
        'name': name.trim(),
        'audience': a.toJson(),
        'districts': a.districts.isEmpty ? null : a.districts,
      });
      return true;
    } catch (e) {
      debugPrint('save preset: $e');
      return false;
    }
  }

  static Future<void> delete(String id) async {
    try {
      await Backend.db.from('circular_audience_presets').delete().eq('id', id);
    } catch (e) {
      debugPrint('delete preset: $e');
    }
  }
}

/// One choice in the list: name, what it means, and how many it reaches.
class AudienceOption extends StatefulWidget {
  const AudienceOption({
    super.key,
    required this.audience,
    required this.selected,
    required this.onTap,
    this.isDefault = false,
    this.onDelete,
  });

  final CircularAudience audience;
  final bool selected;
  final bool isDefault;
  final VoidCallback onTap;
  final VoidCallback? onDelete;

  @override
  State<AudienceOption> createState() => _AudienceOptionState();
}

class _AudienceOptionState extends State<AudienceOption> {
  ({int committees, int people})? _count;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(AudienceOption old) {
    super.didUpdateWidget(old);
    if (old.audience.key != widget.audience.key) _load();
  }

  Future<void> _load() async {
    final c = await AudienceApi.count(widget.audience);
    if (mounted) setState(() => _count = c);
  }

  @override
  Widget build(BuildContext context) {
    final sel = widget.selected;
    final c = _count;
    final detail = [
      if (widget.isDefault) tr('Default'),
      if (c != null) '${formatCount(c.people)} ${tr('people')}',
      if (widget.audience.districts.isNotEmpty) '${widget.audience.districts.length} ${tr('districts')}',
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: widget.onTap,
        borderRadius: BorderRadius.circular(14),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.fromLTRB(12, 11, 8, 11),
          decoration: BoxDecoration(
            color: sel ? const Color(0xFFFDF2F6) : Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: sel ? const Color(0xFF8E2157) : OrgColors.line, width: sel ? 1.6 : 1),
          ),
          child: Row(
            children: [
              Icon(sel ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                  color: sel ? const Color(0xFF8E2157) : OrgColors.muted, size: 21),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(widget.audience.name,
                        style: const TextStyle(fontWeight: FontWeight.w700, color: OrgColors.text, fontSize: 14)),
                    if (detail.isNotEmpty)
                      Text(detail, style: const TextStyle(color: OrgColors.muted, fontSize: 12)),
                  ],
                ),
              ),
              if (widget.onDelete != null)
                IconButton(
                  onPressed: widget.onDelete,
                  icon: const Icon(Icons.delete_outline_rounded, size: 19, color: OrgColors.muted),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

String formatCount(int n) => n.toString().replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},');

/// Build a group: levels × roles, and which districts.
Future<CircularAudience?> showCustomAudienceSheet(BuildContext context, {CircularAudience? start}) =>
    showOrgSheet<CircularAudience>(context, _CustomAudienceSheet(start: start));

class _CustomAudienceSheet extends StatefulWidget {
  const _CustomAudienceSheet({this.start});

  final CircularAudience? start;

  @override
  State<_CustomAudienceSheet> createState() => _CustomAudienceSheetState();
}

class _CustomAudienceSheetState extends State<_CustomAudienceSheet> {
  late final Map<OrgLevel, Set<CommitteeRole>> _grid = {
    for (final l in OrgLevel.values) l: <CommitteeRole>{},
    for (final p in widget.start?.parts ?? const <AudiencePart>[]) p.level: {...p.roles},
  };
  late final Set<String> _districts = {...?widget.start?.districts};
  final _name = TextEditingController();
  bool _save = false;
  ({int committees, int people})? _count;
  int _ticket = 0;

  @override
  void initState() {
    super.initState();
    _recount();
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  CircularAudience get _audience => CircularAudience(
        name: _name.text.trim().isEmpty ? tr('Custom group') : _name.text.trim(),
        parts: [
          for (final l in OrgLevel.values)
            if (_grid[l]!.isNotEmpty) AudiencePart(l, {..._grid[l]!}),
        ],
        districts: _districts.toList(),
      );

  Future<void> _recount() async {
    final t = ++_ticket;
    final c = await AudienceApi.count(_audience);
    if (mounted && t == _ticket) setState(() => _count = c);
  }

  void _toggle(OrgLevel l, CommitteeRole? r) {
    setState(() {
      final set = _grid[l]!;
      if (r == null) {
        set.length == 3 ? set.clear() : set.addAll(_everyone);
      } else {
        set.contains(r) ? set.remove(r) : set.add(r);
      }
    });
    _recount();
  }

  Future<void> _done() async {
    final a = _audience;
    if (a.parts.isEmpty) {
      showOrgSnack(context, 'Choose at least one group.', kind: ToastKind.error);
      return;
    }
    if (_save) {
      if (_name.text.trim().isEmpty) {
        showOrgSnack(context, 'Give the group a name to save it.', kind: ToastKind.error);
        return;
      }
      final ok = await AudienceApi.save(_name.text, a);
      if (!mounted) return;
      if (!ok) showOrgSnack(context, 'Could not save the group.', kind: ToastKind.error);
    }
    if (mounted) Navigator.of(context).pop(a);
  }

  Widget _cell(bool on, VoidCallback onTap) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Icon(on ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded,
              color: on ? const Color(0xFF8E2157) : OrgColors.muted, size: 22),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final districts = repo.unitsAt(OrgLevel.district)..sort((a, b) => a.name.compareTo(b.name));
    const roles = [CommitteeRole.secretary, CommitteeRole.secretariat, CommitteeRole.member];
    const head = TextStyle(color: OrgColors.muted, fontSize: 11.5, fontWeight: FontWeight.w700);
    final c = _count;
    return OrgSheet(
      title: 'Choose who receives it',
      subtitle: 'Level × position, and which districts',
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(10, 8, 6, 6),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: OrgColors.line),
          ),
          child: Column(
            children: [
              const Row(
                children: [
                  Expanded(flex: 3, child: SizedBox()),
                  Expanded(flex: 2, child: Text('Secretary', style: head, textAlign: TextAlign.center)),
                  Expanded(flex: 2, child: Text('Secretariat', style: head, textAlign: TextAlign.center)),
                  Expanded(flex: 2, child: Text('Committee', style: head, textAlign: TextAlign.center)),
                  Expanded(flex: 2, child: Text('Everyone', style: head, textAlign: TextAlign.center)),
                ],
              ),
              for (final l in OrgLevel.values)
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: Text(l.title, style: const TextStyle(fontWeight: FontWeight.w700, color: OrgColors.text, fontSize: 13)),
                    ),
                    for (final r in roles)
                      Expanded(flex: 2, child: Center(child: _cell(_grid[l]!.contains(r), () => _toggle(l, r)))),
                    Expanded(flex: 2, child: Center(child: _cell(_grid[l]!.length == 3, () => _toggle(l, null)))),
                  ],
                ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        const Text('“Committee” means members of the committee who are not secretary or secretariat; for a branch, its members.',
            style: TextStyle(color: OrgColors.muted, fontSize: 11.5)),
        const SizedBox(height: 14),
        const Text('Districts', style: TextStyle(fontWeight: FontWeight.w700, color: OrgColors.text, fontSize: 13.5)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            ChoiceChip(
              label: Text('${tr('All')} (${districts.length})'),
              selected: _districts.isEmpty,
              onSelected: (_) {
                setState(() => _districts.clear());
                _recount();
              },
              selectedColor: OrgColors.deepRed,
              labelStyle: TextStyle(color: _districts.isEmpty ? Colors.white : OrgColors.text, fontWeight: FontWeight.w600),
              backgroundColor: Colors.white,
              side: const BorderSide(color: OrgColors.line),
              showCheckmark: false,
            ),
            for (final d in districts)
              FilterChip(
                label: Text(d.place.isEmpty ? d.name : d.place),
                selected: _districts.contains(d.id),
                onSelected: (on) {
                  setState(() => on ? _districts.add(d.id) : _districts.remove(d.id));
                  _recount();
                },
                selectedColor: OrgColors.deepRed,
                labelStyle: TextStyle(color: _districts.contains(d.id) ? Colors.white : OrgColors.text, fontWeight: FontWeight.w600),
                backgroundColor: Colors.white,
                side: const BorderSide(color: OrgColors.line),
                showCheckmark: false,
              ),
          ],
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFFDF2F6),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              const Icon(Icons.groups_rounded, color: Color(0xFF8E2157)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  c == null
                      ? tr('Counting…')
                      : '${tr('Reaches')} ${formatCount(c.people)} ${tr('people')} · ${formatCount(c.committees)} ${tr('committees')}',
                  style: const TextStyle(color: Color(0xFF7A2148), fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          value: _save,
          onChanged: (v) => setState(() => _save = v ?? false),
          activeColor: OrgColors.brandRed,
          controlAffinity: ListTileControlAffinity.leading,
          title: const Text('Save this group: one tap next time', style: TextStyle(fontSize: 13.5)),
        ),
        if (_save)
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.sentences,
            decoration: orgInput('Name of the group', hint: 'e.g. State + all area secretaries'),
          ),
        const SizedBox(height: 14),
        FilledButton(
          onPressed: _done,
          style: orgFilledButton,
          child: Text(c == null ? tr('Use this group') : '${tr('Use this group')} · ${formatCount(c.people)}'),
        ),
      ],
    );
  }
}
