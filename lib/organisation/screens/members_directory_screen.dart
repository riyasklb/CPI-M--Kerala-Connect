import 'package:flutter/material.dart' hide Text;

import '../data/org_models.dart';
import '../data/org_repository.dart';
import '../data/org_session.dart';
import '../org_ui.dart';
import '../widgets/member_sheet.dart';
import '../../l10n/l10n.dart';

/// Everyone on a committee or branch in the signed-in committee's area,
/// with quick ways to get in touch.
class MembersDirectoryScreen extends StatefulWidget {
  const MembersDirectoryScreen({super.key});

  @override
  State<MembersDirectoryScreen> createState() => _MembersDirectoryScreenState();
}

class _MembersDirectoryScreenState extends State<MembersDirectoryScreen> {
  String _query = '';
  OrgLevel? _level;

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final session = OrgSession.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([repo, session]),
      builder: (context, _) {
        final everyone = repo.membersWithin(session.unitId);
        final levels = {for (final e in everyone) e.unit.level}.toList()
          ..sort((a, b) => a.index.compareTo(b.index));
        final q = _query.trim().toLowerCase();
        final shown = everyone.where((e) {
          if (_level != null && e.unit.level != _level) return false;
          if (q.isEmpty) return true;
          return e.member.name.toLowerCase().contains(q) ||
              e.unit.name.toLowerCase().contains(q) ||
              e.member.occupation.toLowerCase().contains(q);
        }).toList();
        return Scaffold(
          backgroundColor: OrgColors.background,
          appBar: AppBar(
            backgroundColor: OrgColors.background,
            surfaceTintColor: Colors.transparent,
            titleSpacing: 0,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Contact members',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
                ),
                Text(
                  '${everyone.length} people · ${session.unit.name}',
                  style: const TextStyle(color: OrgColors.muted, fontSize: 12.5),
                ),
              ],
            ),
          ),
          body: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: TextField(
                  onChanged: (v) => setState(() => _query = v),
                  decoration: orgInput(
                    'Search by name, committee or occupation',
                    icon: Icons.search_rounded,
                  ),
                ),
              ),
              SizedBox(
                height: 40,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    _LevelChip(
                      label: 'All ${everyone.length}',
                      selected: _level == null,
                      onTap: () => setState(() => _level = null),
                    ),
                    for (final l in levels)
                      _LevelChip(
                        label: '${l.plural} '
                            '${everyone.where((e) => e.unit.level == l).length}',
                        selected: _level == l,
                        onTap: () => setState(() => _level = l),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Expanded(
                child: shown.isEmpty
                    ? const EmptyHint(
                        icon: Icons.person_search_rounded,
                        message: 'No one matches your search.',
                      )
                    : ListView.separated(
                        padding: EdgeInsets.fromLTRB(
                            16, 4, 16, 24 + MediaQuery.paddingOf(context).bottom),
                        itemCount: shown.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (context, i) {
                          final e = shown[i];
                          return _MemberRow(
                            member: e.member,
                            unit: e.unit,
                            role: e.role,
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _LevelChip extends StatelessWidget {
  const _LevelChip({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        showCheckmark: false,
        onSelected: (_) => onTap(),
        backgroundColor: Colors.white,
        selectedColor: OrgColors.brandRed.withValues(alpha: 0.12),
        side: BorderSide(color: selected ? OrgColors.brandRed : OrgColors.line),
        labelStyle: TextStyle(
          color: selected ? OrgColors.brandRed : OrgColors.text,
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _MemberRow extends StatelessWidget {
  const _MemberRow({required this.member, required this.unit, required this.role});

  final Member member;
  final OrgUnit unit;
  final CommitteeRole role;

  @override
  Widget build(BuildContext context) {
    return OrgCard(
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
      onTap: () => showMemberSheet(context, member.id),
      child: Row(
        children: [
          InitialsAvatar(member: member, size: 42),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  member.name,
                  style: const TextStyle(
                    color: OrgColors.text,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  '${role.labelAt(unit.level)} · ${unit.name}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: unit.level.color,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  member.displayPhone,
                  style: const TextStyle(color: OrgColors.muted, fontSize: 11.5),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: tr('Call ${member.name}'),
            onPressed: () => contactMember(context, member, ContactMethod.call),
            icon: const Icon(Icons.call_rounded, color: OrgColors.success),
          ),
          IconButton(
            tooltip: tr('WhatsApp ${member.name}'),
            onPressed: () => contactMember(context, member, ContactMethod.whatsapp),
            icon: const Icon(Icons.chat_rounded, color: Color(0xFF1FA855)),
          ),
        ],
      ),
    );
  }
}
