import 'dart:async';

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;

import '../backend/backend.dart';
import '../l10n/l10n.dart';
import '../organisation/data/org_models.dart';
import '../organisation/org_ui.dart';
import 'access_data.dart';

/// The only place access is given: Who → What → Where → Until.
/// Opened from the Access screen, a place or a member's page, with what is
/// already known filled in.
class GiveAccessSheet extends StatefulWidget {
  const GiveAccessSheet({super.key, this.person, this.job, this.placeId});

  final Member? person;
  final String? job;

  /// A committee's id, or "ac:…" / "lb:…".
  final String? placeId;

  static Future<bool> show(BuildContext context, {Member? person, String? job, String? placeId}) async {
    if (AccessService.jobs.isEmpty) await AccessService.refresh();
    if (!context.mounted) return false;
    final saved = await showOrgSheet<bool>(context, GiveAccessSheet(person: person, job: job, placeId: placeId));
    if (saved == true && context.mounted) showOrgSnack(context, 'Access given. They have been told.');
    return saved == true;
  }

  @override
  State<GiveAccessSheet> createState() => _GiveAccessSheetState();
}

class _GiveAccessSheetState extends State<GiveAccessSheet> {
  static const int _fewPeople = 6;

  late final List<Member> _everyone = accessCandidates();
  late final List<AccessJob> _jobs = AccessService.givable;
  late Member? _person = widget.person;
  String? _job;
  String _who = '';
  String _where = '';
  Timer? _typing;
  JobPlaces? _places;
  bool _placesFailed = false;

  /// What is ticked; kept apart so a new search doesn't lose it.
  final Map<String, JobPlace> _chosen = {};
  DateTime? _until;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final want = widget.job;
    if (want != null && _jobs.any((j) => j.code == want)) {
      _job = want;
    } else if (_jobs.length == 1) {
      _job = _jobs.first.code;
    }
    if (_job != null) _loadPlaces(first: true);
  }

  @override
  void dispose() {
    _typing?.cancel();
    super.dispose();
  }

  bool _hasIt(JobPlace p) => p.people.any((x) => x.id == _person?.id);

  Future<void> _loadPlaces({bool first = false}) async {
    final job = _job!;
    final query = _where;
    try {
      final wanted = first && widget.placeId != null && job == (widget.job ?? job)
          ? (await JobPlaces.load(job, placeId: widget.placeId)).rows.firstOrNull
          : null;
      final found = await JobPlaces.load(job, query: query);
      if (!mounted || _job != job || _where != query) return;
      setState(() {
        _places = found;
        _placesFailed = false;
        if (wanted != null) {
          _chosen[wanted.id] = wanted;
        } else if (query.isEmpty && found.total == 1 && found.rows.length == 1 && !_hasIt(found.rows.first)) {
          // A branch secretary has only one place to give.
          _chosen[found.rows.first.id] = found.rows.first;
        }
      });
    } catch (_) {
      if (mounted && _job == job) setState(() => _placesFailed = true);
    }
  }

  void _pickJob(String code) {
    if (_job == code) return;
    setState(() {
      _job = code;
      _where = '';
      _places = null;
      _chosen.clear();
    });
    _loadPlaces();
  }

  void _searchPlaces(String v) {
    _where = v.trim();
    _typing?.cancel();
    _typing = Timer(const Duration(milliseconds: 350), _loadPlaces);
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _until ?? now.add(const Duration(days: 90)),
      firstDate: now.add(const Duration(days: 1)),
      lastDate: now.add(const Duration(days: 365 * 3)),
    );
    if (d != null && mounted) setState(() => _until = d);
  }

  List<String> get _ready => [for (final p in _chosen.values) if (!_hasIt(p)) p.id];

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await Backend.db.rpc('access_give', params: {
        'p_member': _person!.id,
        'p_job': _job,
        'p_places': _ready,
        'p_ends_at':
            _until == null ? null : DateTime(_until!.year, _until!.month, _until!.day, 23, 59).toUtc().toIso8601String(),
      });
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showOrgSnack(context, accessErrorText(e));
    }
  }

  Widget _step(String text) => Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 8),
        child: Text(text, style: const TextStyle(color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w600)),
      );

  Widget _hint(String text) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(text, style: const TextStyle(color: OrgColors.muted, fontSize: 12.5, height: 1.35)),
      );

  List<Widget> _whoPart() {
    final person = _person;
    if (person != null) {
      return [
        OrgCard(
          padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
          child: Row(
            children: [
              InitialsAvatar(member: person, size: 38),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    m.Text(person.name,
                        style: const TextStyle(color: OrgColors.text, fontSize: 15, fontWeight: FontWeight.w600)),
                    if (accessSeatLine(person.id).isNotEmpty)
                      m.Text(accessSeatLine(person.id),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: OrgColors.muted, fontSize: 12)),
                  ],
                ),
              ),
              TextButton(
                onPressed: () => setState(() => _person = null),
                child: const Text('Change', style: TextStyle(color: OrgColors.brandRed)),
              ),
            ],
          ),
        ),
      ];
    }
    final q = _who.trim().toLowerCase();
    final found = [for (final x in _everyone) if (q.isEmpty || x.name.toLowerCase().contains(q)) x];
    return [
      TextField(
        onChanged: (v) => setState(() => _who = v),
        autocorrect: false,
        enableSuggestions: false,
        decoration: orgInput('Search a member by name', icon: Icons.search_rounded),
      ),
      for (final x in found.take(_fewPeople))
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: InitialsAvatar(member: x, size: 36),
          title: m.Text(x.name, style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: m.Text(accessSeatLine(x.id), style: const TextStyle(fontSize: 12)),
          onTap: () => setState(() {
            _person = x;
            _chosen.removeWhere((_, p) => _hasIt(p));
          }),
        ),
      if (found.length > _fewPeople) _hint('Type a name to see more members.'),
      if (found.isEmpty) _hint('No active member with that name in your area.'),
    ];
  }

  List<Widget> _whatPart() => [
        for (final j in _jobs)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: OrgCard(
              onTap: () => _pickJob(j.code),
              borderColor: _job == j.code ? OrgColors.brandRed : null,
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: accessJobLook(j.code).color.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Icon(accessJobLook(j.code).icon, color: accessJobLook(j.code).color, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(j.name,
                            style: const TextStyle(color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w600)),
                        Text(j.description,
                            style: const TextStyle(color: OrgColors.muted, fontSize: 12.5, height: 1.3)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    _job == j.code ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                    color: _job == j.code ? OrgColors.brandRed : OrgColors.muted,
                  ),
                ],
              ),
            ),
          ),
      ];

  Widget _placeTile(JobPlace p) {
    final has = _hasIt(p);
    final on = _chosen.containsKey(p.id);
    return CheckboxListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      controlAffinity: ListTileControlAffinity.leading,
      activeColor: OrgColors.brandRed,
      value: has || on,
      onChanged: has ? null : (v) => setState(() => v == true ? _chosen[p.id] = p : _chosen.remove(p.id)),
      title: Text(p.name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          m.Text(
            [
              if (p.subtitle.isNotEmpty) p.subtitle,
              if ((p.voters ?? 0) > 0) tr('${p.voters} voters'),
            ].join(' · '),
            style: const TextStyle(color: OrgColors.muted, fontSize: 12),
          ),
          if (has)
            const Text('They already have this here',
                style: TextStyle(color: OrgColors.success, fontSize: 12, fontWeight: FontWeight.w600))
          else if (p.voters == 0)
            const Text('No houses linked yet, so there are no voters to see',
                style: TextStyle(color: OrgColors.warning, fontSize: 12, fontWeight: FontWeight.w600))
          else if (p.people.isNotEmpty)
            m.Text('${tr('Now')}: ${p.people.map((x) => x.name).join(', ')}',
                style: const TextStyle(color: OrgColors.muted, fontSize: 12)),
        ],
      ),
    );
  }

  List<Widget> _wherePart() {
    final places = _places;
    if (_placesFailed) {
      return [
        OrgCard(
          onTap: () {
            setState(() => _placesFailed = false);
            _loadPlaces();
          },
          child: const EmptyHint(icon: Icons.cloud_off_rounded, message: 'Could not load. Tap to try again.'),
        ),
      ];
    }
    if (places == null) return const [SkeletonList(count: 3)];
    final electoral = _job == AccessJob.electoral;
    final rest = [for (final p in places.rows) if (!_chosen.containsKey(p.id)) p];
    return [
      if (electoral || places.total > 8 || _where.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: TextField(
            onChanged: _searchPlaces,
            decoration: orgInput(
              electoral
                  ? 'Find a constituency or panchayat'
                  : _job == AccessJob.voter
                      ? 'Find a branch'
                      : 'Find a committee',
              icon: Icons.search_rounded,
            ),
          ),
        ),
      if (electoral) _hint('Choose the constituency. For a helper in one panchayat only, type the panchayat name.'),
      for (final p in _chosen.values) _placeTile(p),
      for (final p in rest.take(_where.isEmpty ? 12 : 30)) _placeTile(p),
      if (places.rows.isEmpty && _chosen.isEmpty) _hint('No places match.'),
      if (_where.isEmpty && rest.length > 12) _hint('Type a name to see more places.'),
    ];
  }

  @override
  Widget build(BuildContext context) {
    if (_jobs.isEmpty) {
      return const OrgSheet(title: 'Give access', children: [
        EmptyHint(icon: Icons.lock_outline_rounded, message: 'Only secretaries and admins can give access.'),
      ]);
    }
    return OrgSheet(
      title: 'Give access',
      children: [
        _step('1. Who'),
        ..._whoPart(),
        _step('2. What they can do'),
        ..._whatPart(),
        if (_job != null) ...[
          _step('3. Where'),
          ..._wherePart(),
          _step('4. Until (optional)'),
          OutlinedButton.icon(
            onPressed: _pickDate,
            style: orgOutlinedButton,
            icon: const Icon(Icons.event_rounded),
            label: m.Text(_until == null ? tr('No end date') : '${tr('Until')} ${accessDate(_until!)}'),
          ),
          if (_until != null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => setState(() => _until = null),
                child: const Text('Remove end date', style: TextStyle(color: OrgColors.muted)),
              ),
            ),
          if (_job == AccessJob.electoral) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: OrgColors.warning.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.privacy_tip_outlined, size: 18, color: OrgColors.warning),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text('An Electoral admin sees every voter there. Give this to very few people.',
                        style: TextStyle(color: OrgColors.text, fontSize: 12.5, height: 1.35)),
                  ),
                ],
              ),
            ),
          ],
        ],
        const SizedBox(height: 18),
        FilledButton(
          onPressed: _saving || _person == null || _job == null || _ready.isEmpty ? null : _save,
          style: orgFilledButton,
          child: Text(_saving ? 'Saving…' : 'Give access'),
        ),
      ],
    );
  }
}
