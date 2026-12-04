import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/org_models.dart';
import '../data/org_repository.dart';
import '../org_forms.dart';
import '../org_tiles.dart';
import '../org_ui.dart';
import '../utils/org_format.dart';

/// A single meeting: agenda, attendance roll-call, minutes and decisions.
class MeetingDetailScreen extends StatelessWidget {
  const MeetingDetailScreen({super.key, required this.meetingId});

  final String meetingId;

  Future<void> _markHeld(BuildContext context) async {
    final minutes = await showDialog<String>(
      context: context,
      builder: (_) => const _MinutesDialog(),
    );
    if (minutes == null) return;
    OrgRepository.instance.markHeld(
      meetingId,
      minutes.isEmpty ? 'Meeting held. Minutes to be added.' : minutes,
    );
  }

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: OrgColors.background,
        body: StatusBarScrim(
          child: ListenableBuilder(
          listenable: repo,
          builder: (context, _) {
            final meeting = repo.meeting(meetingId);
            final unit = repo.unit(meeting.unitId);
            final decisions = repo.actionsFromMeeting(meeting.id);
            final total = unit.seats.length;
            final present = meeting.present.length;
            return ListView(
              padding: EdgeInsets.only(bottom: 32 + MediaQuery.paddingOf(context).bottom),
              children: [
                _MeetingHeader(meeting: meeting, unit: unit),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const OrgSectionTitle('Agenda'),
                      const SizedBox(height: 10),
                      OrgCard(
                        child: Column(
                          children: [
                            for (var i = 0; i < meeting.agenda.length; i++)
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 5),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Container(
                                      width: 24,
                                      height: 24,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: OrgColors.brandRed.withValues(alpha: 0.10),
                                      ),
                                      child: Text(
                                        '${i + 1}',
                                        style: const TextStyle(
                                          color: OrgColors.brandRed,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Padding(
                                        padding: const EdgeInsets.only(top: 2),
                                        child: Text(
                                          meeting.agenda[i],
                                          style: const TextStyle(
                                            color: OrgColors.text,
                                            fontSize: 14,
                                            height: 1.35,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 22),
                      OrgSectionTitle(
                        'Attendance',
                        trailing: Text(
                          '$present / $total present',
                          style: const TextStyle(
                            color: OrgColors.success,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      OrgCard(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(4),
                                child: LinearProgressIndicator(
                                  value: total == 0 ? 0 : present / total,
                                  minHeight: 6,
                                  color: OrgColors.success,
                                  backgroundColor: OrgColors.line,
                                ),
                              ),
                            ),
                            if (!meeting.isHeld)
                              const Padding(
                                padding: EdgeInsets.fromLTRB(14, 2, 14, 6),
                                child: Text(
                                  'Tap members to mark them present as they arrive.',
                                  style: TextStyle(color: OrgColors.muted, fontSize: 12),
                                ),
                              ),
                            for (final seat in unit.seats)
                              _AttendanceRow(
                                member: repo.member(seat.memberId),
                                roleLabel: seat.role.labelAt(unit.level),
                                present: meeting.present.contains(seat.memberId),
                                onTap: () => repo.setPresent(
                                  meeting.id,
                                  seat.memberId,
                                  !meeting.present.contains(seat.memberId),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 22),
                      const OrgSectionTitle('Minutes'),
                      const SizedBox(height: 10),
                      if (meeting.isHeld)
                        OrgCard(
                          child: Text(
                            meeting.minutes,
                            style: const TextStyle(
                              color: OrgColors.text,
                              fontSize: 14,
                              height: 1.45,
                            ),
                          ),
                        )
                      else
                        OrgCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const Text(
                                'Minutes are recorded once the meeting has been held.',
                                style: TextStyle(color: OrgColors.muted, fontSize: 13),
                              ),
                              const SizedBox(height: 12),
                              FilledButton.icon(
                                onPressed: () => _markHeld(context),
                                style: orgFilledButton,
                                icon: const Icon(Icons.edit_note_rounded),
                                label: const Text('Mark as held & add minutes'),
                              ),
                            ],
                          ),
                        ),
                      const SizedBox(height: 22),
                      OrgSectionTitle(
                        'Decisions & tasks',
                        trailing: TextButton.icon(
                          onPressed: () =>
                              showAddActionSheet(context, unit, meetingId: meeting.id),
                          style: TextButton.styleFrom(foregroundColor: OrgColors.brandRed),
                          icon: const Icon(Icons.add_rounded, size: 18),
                          label: const Text('Add'),
                        ),
                      ),
                      const SizedBox(height: 10),
                      if (decisions.isEmpty)
                        const EmptyHint(
                          icon: Icons.task_alt_rounded,
                          message: 'No decisions recorded for this meeting yet.',
                        )
                      else
                        for (final a in decisions)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: ActionTile(action: a),
                          ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
        ),
      ),
    );
  }
}

class _MeetingHeader extends StatelessWidget {
  const _MeetingHeader({required this.meeting, required this.unit});

  final Meeting meeting;
  final OrgUnit unit;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final d = meeting.startsAt;
    final days = daysFromToday(d);
    final status = meeting.isHeld
        ? 'Held'
        : days < 0
            ? 'Awaiting minutes'
            : 'Scheduled · ${relativeDay(d)}';
    return Container(
      decoration: const BoxDecoration(
        gradient: OrgColors.header,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(26)),
      ),
      padding: EdgeInsets.fromLTRB(4, top + 2, 16, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconButton(
                tooltip: 'Back',
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
              ),
              Expanded(
                child: Text(
                  unit.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.85),
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(left: 12, top: 2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
                  ),
                  child: Text(
                    status,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  meeting.title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    height: 1.15,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _HeaderChip(icon: Icons.event_rounded, text: formatDate(d)),
                    _HeaderChip(icon: Icons.schedule_rounded, text: formatTime(d)),
                    _HeaderChip(icon: Icons.place_outlined, text: meeting.venue),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HeaderChip extends StatelessWidget {
  const _HeaderChip({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: Colors.white),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              text,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AttendanceRow extends StatelessWidget {
  const _AttendanceRow({
    required this.member,
    required this.roleLabel,
    required this.present,
    required this.onTap,
  });

  final Member member;
  final String roleLabel;
  final bool present;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = present ? OrgColors.success : OrgColors.muted;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Row(
          children: [
            InitialsAvatar(member: member, size: 34),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    member.name,
                    style: const TextStyle(
                      color: OrgColors.text,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    roleLabel,
                    style: const TextStyle(color: OrgColors.muted, fontSize: 11.5),
                  ),
                ],
              ),
            ),
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: present
                    ? OrgColors.success.withValues(alpha: 0.12)
                    : OrgColors.line.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(present ? Icons.check_rounded : Icons.close_rounded,
                      size: 14, color: color),
                  const SizedBox(width: 4),
                  Text(
                    present ? 'Present' : 'Absent',
                    style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MinutesDialog extends StatefulWidget {
  const _MinutesDialog();

  @override
  State<_MinutesDialog> createState() => _MinutesDialogState();
}

class _MinutesDialogState extends State<_MinutesDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: OrgColors.background,
      title: const Text('Minutes'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        minLines: 4,
        maxLines: 8,
        textCapitalization: TextCapitalization.sentences,
        decoration: orgInput('Minutes', hint: 'What was discussed and decided?'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text.trim()),
          style: FilledButton.styleFrom(backgroundColor: OrgColors.brandRed),
          child: const Text('Save'),
        ),
      ],
    );
  }
}
