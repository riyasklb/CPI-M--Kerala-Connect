import 'dart:async';

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;

import '../backend/backend.dart';
import '../l10n/ml_endings.dart';
import '../l10n/l10n.dart';
import '../organisation/org_ui.dart';
import '../organisation/utils/org_format.dart';
import 'access_data.dart';
import 'give_access_sheet.dart';

export 'access_data.dart' show AccessService, AccessPlace, AccessJob, canManageAccessAt;

// The one Access screen: who can do what (People), which places still have
// nobody (Places) and everything that was given or ended (History). Voters,
// Media and Study open this same screen on their own job.

class AccessHubScreen extends StatefulWidget {
  const AccessHubScreen({super.key, this.job, this.place});

  final String? job;
  final AccessPlace? place;

  @override
  State<AccessHubScreen> createState() => _AccessHubScreenState();
}

class _AccessHubScreenState extends State<AccessHubScreen> {
  late String? _job = widget.place == null ? widget.job : null;
  late AccessPlace? _place = widget.place;
  int _rev = 0;
  bool _ready = AccessService.jobs.isNotEmpty;

  @override
  void initState() {
    super.initState();
    AccessService.refresh().then((_) {
      if (mounted) setState(() => _ready = true);
    });
  }

  void _changed() {
    setState(() => _rev++);
    AccessService.refresh();
  }

  Future<void> _give() async {
    final place = _place;
    final saved = await GiveAccessSheet.show(
      context,
      job: place != null ? AccessJob.electoral : _job,
      placeId: place?.code,
    );
    if (saved && mounted) _changed();
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        backgroundColor: OrgColors.background,
        appBar: AppBar(
          backgroundColor: OrgColors.background,
          surfaceTintColor: Colors.transparent,
          title: const Text('Access', style: TextStyle(fontWeight: FontWeight.w600)),
          bottom: TabBar(
            labelColor: OrgColors.brandRed,
            indicatorColor: OrgColors.brandRed,
            unselectedLabelColor: OrgColors.muted,
            labelStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
            tabs: [Tab(text: tr('People')), Tab(text: tr('Places')), Tab(text: tr('History'))],
          ),
        ),
        floatingActionButton: ValueListenableBuilder<bool>(
          valueListenable: AccessService.canGive,
          builder: (context, can, _) => !can
              ? const SizedBox.shrink()
              : FloatingActionButton.extended(
                  backgroundColor: OrgColors.brandRed,
                  foregroundColor: Colors.white,
                  onPressed: _give,
                  icon: const Icon(Icons.person_add_alt_1_rounded),
                  label: const Text('Give access'),
                ),
        ),
        body: !_ready
            ? const SkeletonList(padding: EdgeInsets.all(16))
            : TabBarView(
                children: [
                  _PeopleTab(
                    key: ValueKey('p$_rev$_job${_place?.code}'),
                    job: _job,
                    place: _place,
                    onJob: (j) => setState(() => _job = j),
                    onClearPlace: () => setState(() => _place = null),
                    onChanged: _changed,
                  ),
                  _PlacesTab(key: ValueKey('pl$_rev'), job: _job, onChanged: _changed),
                  _HistoryTab(key: ValueKey('h$_rev')),
                ],
              ),
      ),
    );
  }
}

EdgeInsets _pagePadding(BuildContext context) =>
    EdgeInsets.fromLTRB(16, 14, 16, 110 + MediaQuery.paddingOf(context).bottom);

class _JobChip extends StatelessWidget {
  const _JobChip({required this.label, required this.selected, required this.onTap, this.count});

  final String label;
  final int? count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ChoiceChip(
          label: m.Text(count == null ? tr(label) : '${tr(label)} · $count'),
          selected: selected,
          onSelected: (_) => onTap(),
          showCheckmark: false,
          selectedColor: OrgColors.brandRed,
          backgroundColor: Colors.white,
          side: BorderSide(color: selected ? OrgColors.brandRed : OrgColors.line),
          shape: const StadiumBorder(),
          labelStyle: TextStyle(
            color: selected ? Colors.white : OrgColors.text,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
}

/// Search that asks the server once the typing pauses.
mixin _Search<T extends StatefulWidget> on State<T> {
  String query = '';
  Timer? _typing;

  Future<void> load();

  void search(String v) {
    query = v.trim();
    _typing?.cancel();
    _typing = Timer(const Duration(milliseconds: 350), load);
  }

  @override
  void dispose() {
    _typing?.cancel();
    super.dispose();
  }
}

Widget _loadFailed(VoidCallback retry) => OrgCard(
      onTap: retry,
      child: const EmptyHint(icon: Icons.cloud_off_rounded, message: 'Could not load. Tap to try again.'),
    );

// ------------------------------------------------------------------ people

class _PeopleTab extends StatefulWidget {
  const _PeopleTab({
    super.key,
    required this.job,
    required this.place,
    required this.onJob,
    required this.onClearPlace,
    required this.onChanged,
  });

  final String? job;
  final AccessPlace? place;
  final ValueChanged<String?> onJob;
  final VoidCallback onClearPlace;
  final VoidCallback onChanged;

  @override
  State<_PeopleTab> createState() => _PeopleTabState();
}

class _PeopleTabState extends State<_PeopleTab> with _Search {
  AccessList? _list;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  Future<void> load() async {
    final q = query;
    try {
      final l = await AccessList.load(job: widget.job, query: q, place: widget.place);
      if (mounted && q == query) {
        setState(() {
          _list = l;
          _failed = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _review() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const _ReviewScreen()));
    if (mounted) widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final list = _list;
    final byPerson = <String, List<AccessGrant>>{};
    for (final g in list?.rows ?? const <AccessGrant>[]) {
      byPerson.putIfAbsent(g.memberId, () => []).add(g);
    }
    // The signed-in person's own access comes last.
    final people = [
      ...byPerson.values.where((l) => !l.first.isMe),
      ...byPerson.values.where((l) => l.first.isMe),
    ];
    final jobs = [
      for (final j in AccessService.jobs)
        if (j.canGive || (list?.counts[j.code] ?? 0) > 0 || j.code == widget.job) j,
    ];
    final picked = jobs.where((j) => j.code == widget.job).firstOrNull;
    return RefreshIndicator(
      color: OrgColors.brandRed,
      onRefresh: load,
      child: ListView(
        padding: _pagePadding(context),
        children: [
          ValueListenableBuilder<int>(
            valueListenable: AccessService.review,
            builder: (context, n, _) => n == 0
                ? const SizedBox.shrink()
                : Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: OrgCard(
                      onTap: _review,
                      borderColor: OrgColors.warning,
                      child: Row(
                        children: [
                          const Icon(Icons.rule_rounded, color: OrgColors.warning),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(n == 1 ? '1 access to check' : '$n access to check',
                                    style: const TextStyle(
                                        color: OrgColors.text, fontSize: 15, fontWeight: FontWeight.w600)),
                                const Text('Given before you became secretary. Keep or remove each one.',
                                    style: TextStyle(color: OrgColors.muted, fontSize: 12.5)),
                              ],
                            ),
                          ),
                          const Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
                        ],
                      ),
                    ),
                  ),
          ),
          if (widget.place != null)
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: InputChip(
                  avatar: const Icon(Icons.location_on_rounded, size: 18, color: OrgColors.brandRed),
                  label: m.Text(widget.place!.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                  backgroundColor: Colors.white,
                  side: const BorderSide(color: OrgColors.line),
                  onDeleted: widget.onClearPlace,
                ),
              ),
            ),
          TextField(
            onChanged: search,
            autocorrect: false,
            enableSuggestions: false,
            decoration: orgInput('Search a person or place', icon: Icons.search_rounded),
          ),
          const SizedBox(height: 10),
          if (jobs.length > 1)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _JobChip(
                      label: 'All', count: list?.people, selected: widget.job == null, onTap: () => widget.onJob(null)),
                  for (final j in jobs)
                    _JobChip(
                      label: j.name,
                      count: list?.counts[j.code] ?? (list == null ? null : 0),
                      selected: widget.job == j.code,
                      onTap: () => widget.onJob(j.code),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          Text(
            picked == null
                ? 'Secretaries already have access to their own committee. Here you give a job to someone else.'
                : picked.description,
            style: const TextStyle(color: OrgColors.muted, fontSize: 12.5, height: 1.35),
          ),
          const SizedBox(height: 12),
          if (_failed)
            _loadFailed(load)
          else if (list == null)
            const SkeletonList(count: 4)
          else if (people.isEmpty)
            OrgCard(
              child: EmptyHint(
                icon: Icons.person_off_outlined,
                message: query.isNotEmpty
                    ? 'Nobody matches.'
                    : 'No one has access here yet. Use "Give access" below.',
              ),
            )
          else ...[
            for (final rows in people)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _PersonCard(
                  grants: rows,
                  onTap: () async {
                    final changed = await openAccessPerson(context, rows.first.memberId, rows.first.memberName);
                    if (changed && mounted) widget.onChanged();
                  },
                ),
              ),
            if (list.rows.length >= 300)
              const Text('Type a name to see more people.', style: TextStyle(color: OrgColors.muted, fontSize: 12.5)),
          ],
        ],
      ),
    );
  }
}

/// "Voter admin · Veli Branch".
class AccessGrantChip extends StatelessWidget {
  const AccessGrantChip({super.key, required this.grant});

  final AccessGrant grant;

  @override
  Widget build(BuildContext context) {
    final look = accessJobLook(grant.job);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: look.color.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(8)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(look.icon, size: 13, color: look.color),
          const SizedBox(width: 4),
          Flexible(
            child: m.Text(
              '${tr(grant.jobName)} · ${tr(grant.place)}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: look.color, fontSize: 11.5, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

class _PersonCard extends StatelessWidget {
  const _PersonCard({required this.grants, required this.onTap});

  final List<AccessGrant> grants;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final g = grants.first;
    final seat = accessSeatLine(g.memberId);
    return OrgCard(
      onTap: onTap,
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InitialsAvatar(member: accessMember(g.memberId, g.memberName), size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: m.Text(g.memberName,
                          style: const TextStyle(color: OrgColors.text, fontSize: 15, fontWeight: FontWeight.w600)),
                    ),
                    if (g.isMe) ...[
                      const SizedBox(width: 6),
                      const TextPill(text: 'You', color: OrgColors.info),
                    ],
                  ],
                ),
                if (seat.isNotEmpty)
                  m.Text(seat,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: OrgColors.muted, fontSize: 12)),
                const SizedBox(height: 8),
                Wrap(spacing: 6, runSpacing: 6, children: [for (final x in grants) AccessGrantChip(grant: x)]),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
        ],
      ),
    );
  }
}

/// One job at one place: who gave it, since when, until when, the work done.
class _GrantRow extends StatelessWidget {
  const _GrantRow({required this.grant, this.trailing, this.below});

  final AccessGrant grant;
  final Widget? trailing;
  final Widget? below;

  @override
  Widget build(BuildContext context) {
    final g = grant;
    final look = accessJobLook(g.job);
    const small = TextStyle(color: OrgColors.muted, fontSize: 12, height: 1.35);
    return OrgCard(
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(padding: const EdgeInsets.only(top: 2), child: Icon(look.icon, color: look.color, size: 22)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(g.jobName,
                        style: const TextStyle(color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w600)),
                    m.Text([tr(g.place), if (g.detail.isNotEmpty) tr(g.detail)].join(' · '),
                        style: const TextStyle(color: OrgColors.text, fontSize: 13)),
                    m.Text(
                      [
                        g.givenBy == null ? tr('Set up by the app team') : tr('Given by ${g.givenBy}'),
                        if (g.givenAt != null) accessDate(g.givenAt!),
                      ].join(' · '),
                      style: small,
                    ),
                    if (g.endsAt != null)
                      m.Text('${tr('Until')} ${accessDate(g.endsAt!)}',
                          style: small.copyWith(color: OrgColors.warning, fontWeight: FontWeight.w700)),
                    if (g.updated != null)
                      m.Text(
                        g.updated == 0
                            ? tr('No voters updated yet')
                            : [
                                tr(g.updated == 1 ? '1 voter updated' : '${g.updated} voters updated'),
                                if (g.lastUpdate != null) tr('Last on ${formatDayMonth(g.lastUpdate!)}'),
                              ].join(' · '),
                        style: small,
                      ),
                  ],
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
          if (below != null) below!,
        ],
      ),
    );
  }
}

/// Asks first, then removes. True when it was removed.
Future<bool> _confirmRemove(BuildContext context, AccessGrant g) async {
  final yes = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('Remove ${g.memberName}\'s access?'),
      content: Text('${g.memberName} will no longer be able to use ${g.jobName} in ${g.place}. '
          'The record stays in the history.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          style: TextButton.styleFrom(foregroundColor: OrgColors.brandRed),
          child: const Text('Remove'),
        ),
      ],
    ),
  );
  if (yes != true) return false;
  try {
    await g.remove();
    if (context.mounted) showOrgSnack(context, 'Access removed.');
    return true;
  } catch (e) {
    if (context.mounted) showOrgSnack(context, accessErrorText(e));
    return false;
  }
}

/// Everything one person can do, with remove and "Give more access".
/// True when something changed.
Future<bool> openAccessPerson(BuildContext context, String memberId, String name) async =>
    await showOrgSheet<bool>(context, _PersonSheet(memberId: memberId, name: name)) ?? false;

class _PersonSheet extends StatefulWidget {
  const _PersonSheet({required this.memberId, required this.name});

  final String memberId;
  final String name;

  @override
  State<_PersonSheet> createState() => _PersonSheetState();
}

class _PersonSheetState extends State<_PersonSheet> {
  List<AccessGrant>? _grants;
  bool _failed = false;
  bool _changed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final l = await AccessList.load(memberId: widget.memberId);
      if (mounted) {
        setState(() {
          _grants = l.rows;
          _failed = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _give() async {
    final saved = await GiveAccessSheet.show(context, person: accessMember(widget.memberId, widget.name));
    if (!saved || !mounted) return;
    _changed = true;
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final grants = _grants;
    final isMe = grants?.firstOrNull?.isMe ?? false;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_changed);
      },
      child: OrgSheet(
        title: widget.name,
        subtitle: isMe ? tr('What you can do') : tr('What they can do'),
        children: [
          if (_failed)
            _loadFailed(_load)
          else if (grants == null)
            const SkeletonList(count: 2)
          else if (grants.isEmpty)
            const EmptyHint(icon: Icons.person_off_outlined, message: 'No extra access now.')
          else
            for (final g in grants)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _GrantRow(
                  grant: g,
                  trailing: !g.canRemove
                      ? null
                      : IconButton(
                          tooltip: tr('Remove access'),
                          onPressed: () async {
                            if (await _confirmRemove(context, g) && mounted) {
                              _changed = true;
                              _load();
                            }
                          },
                          icon: const Icon(Icons.remove_circle_outline_rounded, color: OrgColors.brandRed),
                        ),
                ),
              ),
          if (!isMe && AccessService.canGive.value && grants != null) ...[
            const SizedBox(height: 6),
            OutlinedButton.icon(
              onPressed: _give,
              style: orgOutlinedButton,
              icon: const Icon(Icons.add_rounded),
              label: Text(grants.isEmpty ? 'Give access' : 'Give ${widget.name} more access'),
            ),
          ],
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ review

/// For a new secretary: what the one before them gave. Keep or remove each.
class _ReviewScreen extends StatefulWidget {
  const _ReviewScreen();

  @override
  State<_ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<_ReviewScreen> {
  List<AccessGrant>? _rows;
  bool _failed = false;
  String? _busy;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final l = await AccessList.load(review: true);
      if (mounted) {
        setState(() {
          _rows = l.rows;
          _failed = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _keep(AccessGrant g) async {
    setState(() => _busy = g.id);
    try {
      await g.keep();
      if (mounted) setState(() => _rows!.remove(g));
    } catch (e) {
      if (mounted) showOrgSnack(context, accessErrorText(e));
    }
    if (mounted) setState(() => _busy = null);
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    return Scaffold(
      backgroundColor: OrgColors.background,
      appBar: AppBar(
        backgroundColor: OrgColors.background,
        surfaceTintColor: Colors.transparent,
        title: const Text('Keep or remove', style: TextStyle(fontWeight: FontWeight.w600)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
        children: [
          const Text(
            'These people got access before you became secretary. Their access works until you remove it.',
            style: TextStyle(color: OrgColors.muted, fontSize: 13, height: 1.4),
          ),
          const SizedBox(height: 14),
          if (_failed)
            _loadFailed(_load)
          else if (rows == null)
            const SkeletonList(count: 3)
          else if (rows.isEmpty)
            const OrgCard(child: EmptyHint(icon: Icons.task_alt_rounded, message: 'All checked.'))
          else
            for (final g in rows)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    m.Text(g.memberName,
                        style: const TextStyle(color: OrgColors.text, fontSize: 15, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 6),
                    _GrantRow(
                      grant: g,
                      below: Padding(
                        padding: const EdgeInsets.fromLTRB(0, 12, 6, 2),
                        child: Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                style: orgOutlinedButton,
                                onPressed: _busy != null
                                    ? null
                                    : () async {
                                        if (await _confirmRemove(context, g) && mounted) {
                                          setState(() => _rows!.remove(g));
                                        }
                                      },
                                child: const Text('Remove'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: FilledButton(
                                style: orgFilledButton,
                                onPressed: _busy != null ? null : () => _keep(g),
                                child: const Text('Keep'),
                              ),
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

// ------------------------------------------------------------------ places

/// Where a job can be given, and the places where nobody has it yet.
class _PlacesTab extends StatefulWidget {
  const _PlacesTab({super.key, required this.job, required this.onChanged});

  final String? job;
  final VoidCallback onChanged;

  @override
  State<_PlacesTab> createState() => _PlacesTabState();
}

class _PlacesTabState extends State<_PlacesTab> with _Search {
  late String? _job = AccessService.givable.any((j) => j.code == widget.job)
      ? widget.job
      : AccessService.givable.firstOrNull?.code;
  bool _onlyEmpty = false;
  JobPlaces? _places;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  Future<void> load() async {
    final job = _job;
    if (job == null) return;
    final q = query;
    final empty = _onlyEmpty;
    try {
      final p = await JobPlaces.load(job, query: q, onlyEmpty: empty);
      if (mounted && job == _job && q == query && empty == _onlyEmpty) {
        setState(() {
          _places = p;
          _failed = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _pick(String job) {
    setState(() {
      _job = job;
      _places = null;
    });
    load();
  }

  @override
  Widget build(BuildContext context) {
    final jobs = AccessService.givable;
    if (jobs.isEmpty) {
      return const EmptyHint(icon: Icons.lock_outline_rounded, message: 'Only secretaries and admins can give access.');
    }
    final places = _places;
    return ListView(
      padding: _pagePadding(context),
      children: [
        TextField(
          onChanged: search,
          decoration: orgInput(
              _job == AccessJob.electoral ? 'Find a constituency or panchayat' : 'Find a place',
              icon: Icons.search_rounded),
        ),
        const SizedBox(height: 10),
        if (jobs.length > 1)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              for (final j in jobs) _JobChip(label: j.name, selected: j.code == _job, onTap: () => _pick(j.code)),
            ]),
          ),
        const SizedBox(height: 6),
        if (places != null && places.total > 0)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            activeColor: OrgColors.brandRed,
            value: _onlyEmpty,
            onChanged: (v) {
              setState(() => _onlyEmpty = v);
              load();
            },
            title: const Text('Only places with no one',
                style: TextStyle(color: OrgColors.text, fontSize: 14, fontWeight: FontWeight.w600)),
            subtitle: Text('${places.empty} of ${places.total} places have no one',
                style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
          ),
        const SizedBox(height: 6),
        if (_failed)
          _loadFailed(load)
        else if (places == null)
          const SkeletonList(count: 5)
        else if (places.rows.isEmpty)
          EmptyHint(
            icon: _onlyEmpty ? Icons.task_alt_rounded : Icons.location_off_outlined,
            message: _onlyEmpty ? 'Every place has someone.' : 'No places match.',
          )
        else
          for (final p in places.rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _PlaceCard(
                place: p,
                job: _job!,
                onTap: () async {
                  final saved = await GiveAccessSheet.show(context, job: _job, placeId: p.id);
                  if (saved && mounted) widget.onChanged();
                },
              ),
            ),
        if (places != null && places.rows.length >= 60)
          const Text('More places match. Type more of the name to find one.',
              style: TextStyle(color: OrgColors.muted, fontSize: 12.5)),
      ],
    );
  }
}

class _PlaceCard extends StatelessWidget {
  const _PlaceCard({required this.place, required this.job, required this.onTap});

  final JobPlace place;
  final String job;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = place;
    final color = accessJobLook(job).color;
    return OrgCard(
      onTap: onTap,
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: color.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(12)),
            child: Icon(
              p.isLocalBody
                  ? Icons.holiday_village_rounded
                  : p.isConstituency
                      ? Icons.account_balance_rounded
                      : Icons.groups_rounded,
              color: color,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(p.name, style: const TextStyle(color: OrgColors.text, fontSize: 15, fontWeight: FontWeight.w600)),
                m.Text(
                  [if (p.subtitle.isNotEmpty) p.subtitle, if ((p.voters ?? 0) > 0) tr('${p.voters} voters')].join(' · '),
                  style: const TextStyle(color: OrgColors.muted, fontSize: 12),
                ),
                const SizedBox(height: 3),
                if (p.people.isEmpty)
                  const Text('No one yet',
                      style: TextStyle(color: OrgColors.warning, fontSize: 12.5, fontWeight: FontWeight.w600))
                else
                  m.Text(p.people.map((x) => x.name).join(', '),
                      style: const TextStyle(color: OrgColors.success, fontSize: 12.5, fontWeight: FontWeight.w600)),
                if (p.voters == 0)
                  const Text('No houses linked yet', style: TextStyle(color: OrgColors.muted, fontSize: 12)),
              ],
            ),
          ),
          const Icon(Icons.person_add_alt_1_outlined, color: OrgColors.muted, size: 20),
        ],
      ),
    );
  }
}

// ----------------------------------------------------------------- history

String _when(DateTime t) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(t.year, t.month, t.day);
  final hm = '${t.hour % 12 == 0 ? 12 : t.hour % 12}:${t.minute.toString().padLeft(2, '0')} ${t.hour < 12 ? 'AM' : 'PM'}';
  if (day == today) return '${tr('Today')} $hm';
  if (day == today.subtract(const Duration(days: 1))) return '${tr('Yesterday')} $hm';
  return accessDate(t);
}

class _HistoryTab extends StatefulWidget {
  const _HistoryTab({super.key});

  @override
  State<_HistoryTab> createState() => _HistoryTabState();
}

class _HistoryTabState extends State<_HistoryTab> {
  List<Map<String, dynamic>>? _rows;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final rows = await Backend.db.rpc('access_log', params: {'p_limit': 120}) as List;
      if (mounted) {
        setState(() {
          _rows = [for (final r in rows) (r as Map).cast<String, dynamic>()];
          _failed = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  String _line(Map<String, dynamic> r) {
    final by = r['by'] as String? ?? tr('The app team');
    final name = r['name'] as String? ?? '';
    final job = tr(r['job'] as String? ?? '');
    final place = tr(r['place'] as String? ?? '');
    final ml = AppLanguage.instance.isMalayalam;
    // Built here: from the sentence alone the app cannot tell where the
    // member's name ends and the job begins.
    if (r['what'] == 'given') {
      return ml
          ? '${tr(by)}, ${joinEnding(tr(name), 'ന്')} ${joinEnding(place, 'ൽ')} $job അനുമതി നൽകി'
          : '$by gave $name $job at $place';
    }
    return switch (r['reason']) {
      'ended' => tr('$name: $job at $place reached its end date'),
      'transferred' => tr('$name moved to another area. $job at $place stopped.'),
      'membership' => tr('$name is not an active member now. $job at $place stopped.'),
      'replaced' => tr('$name: $job at $place was changed'),
      _ => ml
          ? '${tr(by)}, ${joinEnding(place, 'ൽ')} ${joinEnding(tr(name), 'ന്റെ')} $job അനുമതി നീക്കി'
          : '$by removed $name\'s $job at $place',
    };
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    if (_failed) return ListView(padding: const EdgeInsets.all(16), children: [_loadFailed(_load)]);
    if (rows == null) return const SkeletonList(padding: EdgeInsets.all(16));
    if (rows.isEmpty) {
      return const EmptyHint(icon: Icons.history_rounded, message: 'Access given or removed in your area shows here.');
    }
    return ListView.separated(
      padding: _pagePadding(context),
      itemCount: rows.length,
      separatorBuilder: (_, __) => const Divider(height: 1, color: OrgColors.line),
      itemBuilder: (context, i) {
        final r = rows[i];
        final given = r['what'] == 'given';
        final at = DateTime.tryParse(r['at'] as String? ?? '')?.toLocal();
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: (given ? OrgColors.success : OrgColors.muted).withValues(alpha: 0.12),
                ),
                child: Icon(given ? Icons.add_rounded : Icons.remove_rounded,
                    size: 18, color: given ? OrgColors.success : OrgColors.muted),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    m.Text(_line(r), style: const TextStyle(color: OrgColors.text, fontSize: 13, height: 1.35)),
                    if (at != null) m.Text(_when(at), style: const TextStyle(color: OrgColors.muted, fontSize: 11.5)),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
