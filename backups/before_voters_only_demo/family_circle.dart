import 'dart:async';

import 'package:flutter/material.dart' hide Text;

import '../../l10n/l10n.dart';
import '../../organisation/org_ui.dart';
import '../geo_repository.dart';
import '../geo_ui.dart';
import 'family_circle_data.dart';
import 'family_screens.dart';
import 'voter_data.dart';
import 'voter_widgets.dart';
import '../../home/party_style.dart' show Pal;

// Who influences whom, drawn as a tree on a family's page:
//
//   people who can influence the whole family
//        ▼
//   the family
//    ├─ member ◀ people who can influence this member
//    │         ▶ families this member can influence
//    └─ member
//
// Workers record only what they know in person, never religion, caste or
// community. Only the area's voter admins and the State office see it.

const Color _wine = Color(0xFF5E0B0B);
const Color _rail = Color(0xFFC9B79A);
const Color _gold = Color(0xFFB7832F);
const double _railWidth = 30;
const double _railX = 15;

// ------------------------------------------------------------ connectors

/// The line from an influencer down towards the family.
class _InRail extends CustomPainter {
  const _InRail({required this.first});

  final bool first;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = OrgColors.brandRed.withValues(alpha: 0.55)
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    final mid = size.height / 2;
    canvas.drawLine(Offset(_railX, first ? mid : 0), Offset(_railX, size.height), p);
    canvas.drawLine(Offset(_railX, mid), Offset(size.width, mid), p);
  }

  @override
  bool shouldRepaint(covariant _InRail old) => old.first != first;
}

/// The arrow into the family card.
class _ArrowDown extends CustomPainter {
  const _ArrowDown({required this.active});

  final bool active;

  @override
  void paint(Canvas canvas, Size size) {
    final color = active ? OrgColors.brandRed.withValues(alpha: 0.7) : _rail;
    final p = Paint()
      ..color = color
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(_railX, 0), Offset(_railX, size.height - 7), p);
    if (active) {
      final path = Path()
        ..moveTo(_railX, size.height)
        ..lineTo(_railX - 6, size.height - 9)
        ..lineTo(_railX + 6, size.height - 9)
        ..close();
      canvas.drawPath(path, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(covariant _ArrowDown old) => old.active != active;
}

/// A branch from the family down to one member: ├── or └──.
class _Branch extends CustomPainter {
  const _Branch({required this.last});

  final bool last;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = _rail
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    const y = 26.0; // level with the member's name
    canvas.drawLine(const Offset(_railX, 0), Offset(_railX, last ? y : size.height), p);
    canvas.drawLine(const Offset(_railX, y), Offset(size.width, y), p);
  }

  @override
  bool shouldRepaint(covariant _Branch old) => old.last != last;
}

// --------------------------------------------------------------- section

/// "Who influences whom" on a family's page.
class FamilyCircleSection extends StatefulWidget {
  const FamilyCircleSection({
    super.key,
    required this.scope,
    required this.familyId,
    required this.members,
    required this.onChanged,
    this.onOpenVoter,
  });

  /// Where to search for people who can influence (the list the family was
  /// opened from: a booth or the whole panchayat).
  final VoterScope scope;
  final String familyId;
  final List<Voter> members;
  final VoidCallback onChanged;
  final ValueChanged<Voter>? onOpenVoter;

  @override
  State<FamilyCircleSection> createState() => _FamilyCircleSectionState();
}

class _FamilyCircleSectionState extends State<FamilyCircleSection> {
  FamilyCircle? _c;

  /// Only those who visit the house change the family.
  bool get _canChange => GeoRepository.instance.canUpdateVoters;
  bool _failed = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final c = await FamilyCircleData.circle(widget.familyId);
      if (mounted) setState(() => (_c = c, _failed = false));
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _run(Future<void> Function() action, String done) async {
    setState(() => _busy = true);
    try {
      await action();
      widget.onChanged();
      if (mounted) showOrgSnack(context, done);
      await _load();
    } catch (e) {
      if (mounted) showOrgSnack(context, familyErrorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openFamily(FamilyBrief f) async {
    final changed = await FamilyScreen.open(context, widget.scope, f.asHousehold);
    if (changed) {
      widget.onChanged();
      _load();
    }
  }

  Future<void> _addInfluencer({Voter? member}) async {
    final result = await showOrgSheet<_NewInfluence>(
      context,
      _InfluencerSheet(
        scope: widget.scope,
        members: widget.members,
        excludeIds: {for (final m in widget.members) m.id},
        initialTarget: member?.id,
      ),
    );
    if (result == null) return;
    await _run(
      () => FamilyCircleData.addInfluence(result.voterId, widget.familyId, targetVoterId: result.targetId, note: result.note),
      'Saved who can influence this family.',
    );
  }

  Future<void> _influencerActions(InfluenceLink i) async {
    final remove = await showOrgSheet<bool>(
      context,
      SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(i.person?.name ?? 'Not on the roll now', style: const TextStyle(fontFamily: Pal.serifFont, fontFamilyFallback: Pal.serifFallback, letterSpacing: -0.3, fontSize: 17, fontWeight: FontWeight.w600)),
              if (i.person?.familyLabel != null)
                Text(i.person!.familyLabel!, style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
              const SizedBox(height: 8),
              Text(i.targetName == null ? 'Can influence: the whole family' : 'Can influence: ${i.targetName}',
                  style: const TextStyle(color: OrgColors.brandRed, fontSize: 13, fontWeight: FontWeight.w600)),
              if (i.note.isNotEmpty) Text(i.note, style: const TextStyle(fontSize: 14)),
              if (i.by != null) Text('Added by ${i.by}', style: const TextStyle(color: OrgColors.muted, fontSize: 12)),
              const SizedBox(height: 12),
              if (_canChange)
                OutlinedButton.icon(
                  onPressed: () => Navigator.of(context).pop(true),
                  style: orgOutlinedButton,
                  icon: const Icon(Icons.link_off_rounded),
                  label: const Text('Remove this link'),
                ),
            ],
          ),
        ),
      ),
    );
    if (remove == true) await _run(() => FamilyCircleData.removeInfluence(i.id), 'Link removed.');
  }

  Future<void> _memberActions(Voter m, bool isKey) async {
    final action = await showOrgSheet<String>(
      context,
      SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(m.name, style: const TextStyle(fontFamily: Pal.serifFont, fontFamilyFallback: Pal.serifFallback, letterSpacing: -0.3, fontSize: 17, fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              _ActionTile(
                icon: Icons.person_add_alt_rounded,
                color: OrgColors.brandRed,
                title: 'Add who can influence ${m.name}',
                onTap: () => Navigator.of(context).pop('add'),
              ),
              _ActionTile(
                icon: isKey ? Icons.star_border_rounded : Icons.star_rounded,
                color: _gold,
                title: isKey ? 'Not the key person' : 'The family listens to this person',
                onTap: () => Navigator.of(context).pop(isKey ? 'unkey' : 'key'),
              ),
              if (widget.onOpenVoter != null)
                _ActionTile(
                  icon: Icons.how_to_reg_outlined,
                  color: OrgColors.info,
                  title: 'Open voter',
                  onTap: () => Navigator.of(context).pop('open'),
                ),
            ],
          ),
        ),
      ),
    );
    switch (action) {
      case 'add':
        await _addInfluencer(member: m);
      case 'key':
        await _run(() => FamilyCircleData.setKey(widget.familyId, m.id), 'Key person saved.');
      case 'unkey':
        await _run(() => FamilyCircleData.setKey(widget.familyId, null), 'Key person cleared.');
      case 'open':
        widget.onOpenVoter?.call(m);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    final heading = SmallHeading(
      'Who influences whom',
      trailing: _busy
          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: OrgColors.brandRed))
          : null,
    );
    if (c == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          heading,
          OrgCard(
            onTap: _failed ? _load : null,
            child: _failed
                ? const EmptyHint(icon: Icons.cloud_off_rounded, message: 'Could not load. Tap to try again.')
                : const Padding(
                    padding: EdgeInsets.all(24),
                    child: SkeletonList(),
                  ),
          ),
        ],
      );
    }

    final memberIds = {for (final m in widget.members) m.id};
    final wholeFamily = [for (final i in c.influencers) if (i.targetId == null || !memberIds.contains(i.targetId)) i];
    List<InfluenceLink> onMember(String id) => [for (final i in c.influencers) if (i.targetId == id) i];
    List<OutgoingInfluence> fromMember(String id) => [for (final o in c.influences) if (o.byMemberId == id) o];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        heading,
        OrgCard(
          padding: const EdgeInsets.fromLTRB(10, 14, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. People who can influence the whole family.
              for (var i = 0; i < wholeFamily.length; i++)
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(width: _railWidth, child: CustomPaint(painter: _InRail(first: i == 0))),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: _PersonPill(link: wholeFamily[i], onTap: () => _influencerActions(wholeFamily[i])),
                        ),
                      ),
                    ],
                  ),
                ),
              if (wholeFamily.isEmpty && _canChange)
                Padding(
                  padding: const EdgeInsets.only(left: _railWidth - 4, bottom: 2),
                  child: _AddPill(text: 'Add who can influence the whole family', onTap: _busy ? null : () => _addInfluencer()),
                ),
              SizedBox(height: 22, width: double.infinity, child: CustomPaint(painter: _ArrowDown(active: wholeFamily.isNotEmpty))),

              // 2. The family.
              _FamilyNode(
                family: c.family,
                onAdd: _busy || !_canChange ? null : () => _addInfluencer(),
              ),

              // 3. Members, each with who can influence them and whom they influence.
              if (widget.members.isNotEmpty) const SizedBox(height: 4),
              for (var i = 0; i < widget.members.length; i++)
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(width: _railWidth, child: CustomPaint(painter: _Branch(last: i == widget.members.length - 1))),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: _MemberNode(
                            voter: widget.members[i],
                            isKey: widget.members[i].id == c.family.keyId,
                            influencedBy: onMember(widget.members[i].id),
                            influences: fromMember(widget.members[i].id),
                            onTap: _busy
                                ? null
                                : !_canChange
                                ? () => widget.onOpenVoter?.call(widget.members[i])
                                : () => _memberActions(widget.members[i], widget.members[i].id == c.family.keyId),
                            onInfluencer: _influencerActions,
                            onFamily: _openFamily,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 12),
              const _Legend(),
            ],
          ),
        ),
        const SizedBox(height: 4),
        if (_canChange)
          const GeoNote('Tap a member to add who can influence them or to mark the person the family listens to. '
            'Record only what you know in person.'),
      ],
    );
  }
}

// ---------------------------------------------------------------- pieces

class _FamilyNode extends StatelessWidget {
  const _FamilyNode({required this.family, required this.onAdd});

  final FamilyBrief family;
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: const LinearGradient(colors: [Color(0xFF8E1010), _wine]),
        boxShadow: [BoxShadow(color: _wine.withValues(alpha: 0.25), blurRadius: 12, offset: const Offset(0, 5))],
      ),
      child: Row(
        children: [
          const Icon(Icons.home_rounded, color: Colors.white, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(family.label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 14)),
                Text(
                  [
                    tr('${family.members} voters'),
                    if (family.withUs > 0) tr('${family.withUs} with us'),
                    if (family.keyName != null) '★ ${family.keyName}',
                  ].join(' · '),
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.82), fontSize: 12),
                ),
              ],
            ),
          ),
          if (onAdd != null)
            IconButton(
              tooltip: tr('Add who can influence the whole family'),
              onPressed: onAdd,
              icon: const Icon(Icons.person_add_alt_rounded, color: Colors.white),
            ),
        ],
      ),
    );
  }
}

class _MemberNode extends StatelessWidget {
  const _MemberNode({
    required this.voter,
    required this.isKey,
    required this.influencedBy,
    required this.influences,
    required this.onTap,
    required this.onInfluencer,
    required this.onFamily,
  });

  final Voter voter;
  final bool isKey;
  final List<InfluenceLink> influencedBy;
  final List<OutgoingInfluence> influences;
  final VoidCallback? onTap;
  final ValueChanged<InfluenceLink> onInfluencer;
  final ValueChanged<FamilyBrief> onFamily;

  @override
  Widget build(BuildContext context) {
    final v = voter;
    final dot = v.leaning?.color;
    return Material(
      color: isKey ? const Color(0xFFFFF7E6) : OrgColors.cardTop,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: isKey ? _gold.withValues(alpha: 0.6) : OrgColors.line),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 9, 6, 9),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  if (isKey) ...[
                    const Icon(Icons.star_rounded, color: _gold, size: 18),
                    const SizedBox(width: 4),
                  ],
                  if (dot != null) ...[
                    Container(width: 9, height: 9, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
                    const SizedBox(width: 6),
                  ],
                  Expanded(
                    child: Text(v.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                  ),
                  Text('${v.age ?? '–'} ${v.genderShort}',
                      style: const TextStyle(color: OrgColors.muted, fontSize: 12, fontWeight: FontWeight.w600)),
                  const Icon(Icons.more_vert_rounded, size: 18, color: OrgColors.muted),
                ],
              ),
              if (isKey)
                const Padding(
                  padding: EdgeInsets.only(top: 1),
                  child: Text('The family listens to this person',
                      style: TextStyle(color: _gold, fontSize: 11, fontWeight: FontWeight.w600)),
                ),
              for (final i in influencedBy)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: _PersonPill(link: i, onTap: () => onInfluencer(i), compact: true),
                ),
              for (final o in influences)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: _OutPill(out: o, onTap: () => onFamily(o.family)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Someone who can influence: avatar ringed in their leaning colour, name,
/// and how they know the family.
class _PersonPill extends StatelessWidget {
  const _PersonPill({required this.link, required this.onTap, this.compact = false});

  final InfluenceLink link;
  final VoidCallback onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final p = link.person;
    final ring = p?.leaning?.color ?? OrgColors.muted;
    return Material(
      color: OrgColors.brandRed.withValues(alpha: 0.05),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(compact ? 12 : 14),
        side: BorderSide(color: OrgColors.brandRed.withValues(alpha: 0.25)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(compact ? 12 : 14),
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.fromLTRB(compact ? 6 : 8, compact ? 5 : 7, 10, compact ? 5 : 7),
          child: Row(
            children: [
              if (compact) ...[
                const Icon(Icons.west_rounded, size: 15, color: OrgColors.brandRed),
                const SizedBox(width: 4),
              ],
              Container(
                width: compact ? 26 : 32,
                height: compact ? 26 : 32,
                decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white, border: Border.all(color: ring, width: 2)),
                alignment: Alignment.center,
                child: Text(p == null || p.name.isEmpty ? '?' : p.name.characters.first,
                    style: TextStyle(color: ring, fontWeight: FontWeight.w700, fontSize: compact ? 12 : 14)),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p?.name ?? 'Not on the roll now',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: compact ? 12.5 : 13.5)),
                    if (link.note.isNotEmpty || (!compact && p?.familyLabel != null))
                      Text(
                        [
                          if (link.note.isNotEmpty) link.note,
                          if (!compact && p?.familyLabel != null) p!.familyLabel!,
                        ].join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: OrgColors.muted, fontSize: 11.5),
                      ),
                  ],
                ),
              ),
              if (p?.leaning != null) LeaningPill(p!.leaning!),
            ],
          ),
        ),
      ),
    );
  }
}

/// A family this member can influence.
class _OutPill extends StatelessWidget {
  const _OutPill({required this.out, required this.onTap});

  final OutgoingInfluence out;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: OrgColors.info.withValues(alpha: 0.06),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: OrgColors.info.withValues(alpha: 0.25)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(6, 6, 10, 6),
          child: Row(
            children: [
              const Icon(Icons.east_rounded, size: 15, color: OrgColors.info),
              const SizedBox(width: 6),
              const Icon(Icons.home_outlined, size: 16, color: OrgColors.info),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  out.targetName == null ? out.family.label : '${out.targetName} · ${out.family.label}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: OrgColors.info, fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AddPill extends StatelessWidget {
  const _AddPill({required this.text, required this.onTap});

  final String text;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: OrgColors.brandRed.withValues(alpha: 0.35)),
            color: OrgColors.brandRed.withValues(alpha: 0.03),
          ),
          child: Row(
            children: [
              const Icon(Icons.person_add_alt_rounded, size: 18, color: OrgColors.brandRed),
              const SizedBox(width: 8),
              Expanded(
                child: Text(text, style: const TextStyle(color: OrgColors.brandRed, fontSize: 13, fontWeight: FontWeight.w600)),
              ),
            ],
          ),
        ),
      );
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({required this.icon, required this.color, required this.title, required this.onTap});

  final IconData icon;
  final Color color;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: CircleAvatar(backgroundColor: color.withValues(alpha: 0.1), child: Icon(icon, color: color, size: 21)),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
        onTap: onTap,
      );
}

class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) {
    Widget item(IconData icon, Color color, String text) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 4),
            Text(text, style: const TextStyle(color: OrgColors.muted, fontSize: 11)),
          ],
        );
    return Wrap(
      spacing: 14,
      runSpacing: 4,
      alignment: WrapAlignment.center,
      children: [
        item(Icons.west_rounded, OrgColors.brandRed, 'Can influence them'),
        item(Icons.east_rounded, OrgColors.info, 'They can influence'),
        item(Icons.star_rounded, _gold, 'Family listens to'),
      ],
    );
  }
}

// ------------------------------------------------------- pick influencer

class _NewInfluence {
  const _NewInfluence(this.voterId, this.targetId, this.note);

  final String voterId;
  final String? targetId;
  final String note;
}

/// Find a voter who can influence this family, choose the whole family or
/// one member, and say how they know them.
class _InfluencerSheet extends StatefulWidget {
  const _InfluencerSheet({required this.scope, required this.members, required this.excludeIds, this.initialTarget});

  final VoterScope scope;
  final List<Voter> members;
  final Set<String> excludeIds;
  final String? initialTarget;

  @override
  State<_InfluencerSheet> createState() => _InfluencerSheetState();
}

class _InfluencerSheetState extends State<_InfluencerSheet> {
  List<Voter>? _found;
  Voter? _picked;
  late String? _target = widget.initialTarget;
  final _note = TextEditingController();
  Timer? _debounce;
  int _request = 0;

  static const _hints = ['Relative', 'Neighbour', 'Friend', 'Respected locally', 'Works with them', 'Abroad, calls home'];

  @override
  void dispose() {
    _debounce?.cancel();
    _note.dispose();
    super.dispose();
  }

  void _search(String q) {
    _debounce?.cancel();
    final query = q.trim();
    if (query.isEmpty) {
      setState(() => _found = null);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      final req = ++_request;
      try {
        final list = await VoterData.list(widget.scope, VoterFilter(search: query));
        if (mounted && req == _request) {
          setState(() => _found = [for (final v in list) if (!widget.excludeIds.contains(v.id)) v]);
        }
      } catch (_) {
        if (mounted && req == _request) setState(() => _found = const []);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final picked = _picked;
    final targetName = widget.members.where((m) => m.id == _target).firstOrNull?.name;
    return Container(
      height: MediaQuery.sizeOf(context).height * 0.88,
      // The note and the button stay above the keyboard.
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
              children: [
                Text(targetName == null ? 'Who can influence this family?' : 'Who can influence $targetName?',
                    style: const TextStyle(fontFamily: Pal.serifFont, fontFamilyFallback: Pal.serifFallback, letterSpacing: -0.3, fontSize: 18, fontWeight: FontWeight.w600, color: OrgColors.text)),
                const SizedBox(height: 4),
                const Text('A person on the roll whose word they respect.',
                    style: TextStyle(color: OrgColors.muted, fontSize: 12.5)),
                const SizedBox(height: 12),
                if (picked == null) ...[
                  TextField(
                    autofocus: true,
                    onChanged: _search,
                    autocorrect: false,
                    enableSuggestions: false,
                    decoration: orgInput('Search voters', hint: 'Name, house name or serial number', icon: Icons.search_rounded),
                  ),
                  const SizedBox(height: 10),
                  if (_found == null)
                    const GeoNote('Type a name to find them.')
                  else if (_found!.isEmpty)
                    const EmptyHint(icon: Icons.person_search_rounded, message: 'Nobody matches.')
                  else
                    for (final v in _found!)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: VoterTile(voter: v, showBooth: widget.scope.partId == null, onTap: () => setState(() => _picked = v)),
                      ),
                ] else ...[
                  OrgCard(
                    borderColor: OrgColors.brandRed,
                    child: Row(
                      children: [
                        const Icon(Icons.person_rounded, color: OrgColors.brandRed),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(picked.name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                              if (picked.house != null)
                                Text(picked.house!, style: const TextStyle(color: OrgColors.muted, fontSize: 12)),
                            ],
                          ),
                        ),
                        TextButton(onPressed: () => setState(() => _picked = null), child: const Text('Change')),
                      ],
                    ),
                  ),
                  const SmallHeading('Can influence'),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      SoftChip(label: 'Whole family', selected: _target == null, onTap: () => setState(() => _target = null)),
                      for (final m in widget.members)
                        SoftChip(label: m.name, selected: _target == m.id, onTap: () => setState(() => _target = m.id)),
                    ],
                  ),
                  const SmallHeading('How do they know them?'),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final h in _hints)
                        SoftChip(
                          label: h,
                          selected: _note.text.trim() == tr(h),
                          onTap: () => setState(() => _note.text = tr(h)),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _note,
                    maxLines: 2,
                    maxLength: 300,
                    onChanged: (_) => setState(() {}),
                    decoration: orgInput('Note (optional)', hint: 'e.g. Uncle; the family asks him before deciding'),
                  ),
                  const GeoNote('Write only what you know in person. Never note religion, caste or community.'),
                ],
              ],
            ),
          ),
          Container(
            padding: EdgeInsets.fromLTRB(16, 10, 16, 10 + MediaQuery.paddingOf(context).bottom),
            decoration: const BoxDecoration(
              color: OrgColors.fill,
              border: Border(top: BorderSide(color: OrgColors.line)),
            ),
            child: FilledButton.icon(
              onPressed: picked == null ? null : () => Navigator.of(context).pop(_NewInfluence(picked.id, _target, _note.text)),
              style: orgFilledButton,
              icon: const Icon(Icons.east_rounded),
              label: const Text('Save link'),
            ),
          ),
        ],
      ),
    );
  }
}
