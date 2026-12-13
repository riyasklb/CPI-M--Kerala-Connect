import 'package:flutter/material.dart' hide Text;

import '../../l10n/l10n.dart';
import '../data/org_api.dart';
import '../data/org_models.dart';
import '../data/org_repository.dart';
import '../data/org_session.dart';
import '../org_ui.dart';
import '../screens/attendance_screen.dart';
import '../utils/org_format.dart';
import 'top_toast.dart';

/// Whether the signed-in member is called to [m]: on the committee for a
/// committee meeting, in a branch under the local committee for a general body.
bool isCalledTo(Meeting m) {
  final me = OrgSession.instance.memberId;
  if (me == null) return false;
  final repo = OrgRepository.instance;
  if (m.isGeneralBody) {
    final home = repo.member(me).homeBranchId;
    return home != null && repo.hasUnit(home) && repo.isWithin(home, m.unitId);
  }
  return repo.hasUnit(m.unitId) && repo.unit(m.unitId).seats.any((s) => s.memberId == me);
}

/// Attendance can be marked from two hours before the start.
bool meetingStarted(Meeting m) => m.startsAt.isBefore(DateTime.now().add(const Duration(hours: 2)));

/// On a meeting's page: "will you come?" for those called, and attendance
/// (by branch for a general body) with the way to mark it.
class MeetingAttendancePanel extends StatefulWidget {
  const MeetingAttendancePanel({super.key, required this.meeting});

  final Meeting meeting;

  @override
  State<MeetingAttendancePanel> createState() => _MeetingAttendancePanelState();
}

class _MeetingAttendancePanelState extends State<MeetingAttendancePanel> {
  MeetingReply? _reply;
  List<BranchCount>? _branches;
  bool _loadingBranches = false;

  Meeting get _m => widget.meeting;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (isCalledTo(_m) && !_m.isHeld) {
      try {
        final replies = await OrgApi.myReplies();
        if (mounted) setState(() => _reply = replies[_m.id]);
      } on OrgApiError {
        // No reply shown; the buttons still work.
      }
    }
    if (_m.isGeneralBody) await _loadBranches();
  }

  Future<void> _loadBranches() async {
    setState(() => _loadingBranches = true);
    try {
      final b = await OrgApi.generalBodyBranches(_m.id);
      if (mounted) setState(() => _branches = b);
    } on OrgApiError {
      if (mounted) setState(() => _branches = const []);
    } finally {
      if (mounted) setState(() => _loadingBranches = false);
    }
  }

  Future<void> _answer(bool coming) async {
    MeetingReply? reply;
    if (coming) {
      reply = const MeetingReply(coming: true);
    } else {
      reply = await showOrgSheet<MeetingReply>(context, CantAttendSheet(meeting: _m));
      if (reply == null) return;
    }
    try {
      await OrgApi.reply(_m.id, reply);
      if (!mounted) return;
      setState(() => _reply = reply);
      showOrgSnack(
        context,
        coming ? 'Thank you. See you at the meeting.' : 'Your secretary will see you as on leave.',
        kind: ToastKind.success,
      );
    } on OrgApiError catch (e) {
      if (mounted) showOrgSnack(context, e.message, kind: ToastKind.error, title: 'Not sent');
    }
  }

  Future<void> _mark({String? branchId}) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => AttendanceScreen(meetingId: _m.id, branchId: branchId)),
    );
    if (saved == true && _m.isGeneralBody) _loadBranches();
  }

  @override
  Widget build(BuildContext context) {
    final session = OrgSession.instance;
    final called = isCalledTo(_m);
    final started = meetingStarted(_m);
    final canMarkCommittee = !_m.isGeneralBody && session.manages(_m.unitId);
    final showReply = called && !_m.isHeld && !_m.attendanceMarked &&
        _m.startsAt.isAfter(DateTime.now().subtract(const Duration(hours: 3)));
    final children = <Widget>[
      if (showReply) ...[
        _ReplyCard(reply: _reply, onComing: () => _answer(true), onCant: () => _answer(false)),
        const SizedBox(height: 14),
      ],
      if (_m.isGeneralBody)
        _GeneralBodyCard(
          meeting: _m,
          branches: _branches,
          loading: _loadingBranches,
          started: started,
          onMark: (b) => _mark(branchId: b),
        )
      else if (_m.attendanceMarked || canMarkCommittee)
        _CommitteeCard(
          meeting: _m,
          canMark: canMarkCommittee,
          started: started,
          onMark: () => _mark(),
        ),
    ];
    if (children.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    );
  }
}

class _ReplyCard extends StatelessWidget {
  const _ReplyCard({required this.reply, required this.onComing, required this.onCant});

  final MeetingReply? reply;
  final VoidCallback onComing;
  final VoidCallback onCant;

  @override
  Widget build(BuildContext context) {
    final r = reply;
    return OrgCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.event_available_rounded, color: OrgColors.brandRed),
              const SizedBox(width: 10),
              const Expanded(
                child: Text('Will you come?',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5, color: OrgColors.text)),
              ),
              if (r != null)
                TextPill(
                  text: r.coming ? 'Coming' : [tr('Can’t attend'), if (r.reason != null) tr(r.reason!.label)].join(' · '),
                  color: r.coming ? OrgColors.success : OrgColors.warning,
                ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'Reminders come the evening before (6 pm) and that morning (7 am).',
            style: TextStyle(color: OrgColors.muted, fontSize: 12.5),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: onComing,
                  style: FilledButton.styleFrom(
                    backgroundColor: r?.coming == true ? OrgColors.success : const Color(0xFFE8F5EC),
                    foregroundColor: r?.coming == true ? Colors.white : OrgColors.success,
                    minimumSize: const Size.fromHeight(44),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  icon: const Icon(Icons.check_rounded, size: 18),
                  label: const Text('Coming'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  onPressed: onCant,
                  style: FilledButton.styleFrom(
                    backgroundColor: r != null && !r.coming ? OrgColors.brandRed : const Color(0xFFFDECEC),
                    foregroundColor: r != null && !r.coming ? Colors.white : OrgColors.brandRed,
                    minimumSize: const Size.fromHeight(44),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  child: const Text('Can’t attend'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Why the member can't come, and a note for the secretary.
class CantAttendSheet extends StatefulWidget {
  const CantAttendSheet({super.key, required this.meeting});

  final Meeting meeting;

  @override
  State<CantAttendSheet> createState() => _CantAttendSheetState();
}

class _CantAttendSheetState extends State<CantAttendSheet> {
  CantReason? _reason;
  final _note = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.meeting;
    final repo = OrgRepository.instance;
    final secretary = repo.hasUnit(m.unitId) ? repo.unit(m.unitId).name : '';
    return OrgSheet(
      title: 'Can’t attend: why?',
      subtitle: '${m.title} · ${formatDate(m.startsAt)}',
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final r in CantReason.values)
              ChoiceChip(
                label: Text(r.label),
                selected: _reason == r,
                onSelected: (_) => setState(() {
                  _reason = r;
                  _error = null;
                }),
                selectedColor: OrgColors.brandRed,
                labelStyle: TextStyle(
                  color: _reason == r ? Colors.white : OrgColors.text,
                  fontWeight: FontWeight.w600,
                ),
                backgroundColor: Colors.white,
                side: const BorderSide(color: OrgColors.line),
                showCheckmark: false,
              ),
          ],
        ),
        if (_error != null) ...[
          const SizedBox(height: 6),
          Text(_error!, style: const TextStyle(color: OrgColors.brandRed, fontSize: 12.5)),
        ],
        const SizedBox(height: 12),
        TextField(
          controller: _note,
          minLines: 2,
          maxLines: 4,
          maxLength: 300,
          textCapitalization: TextCapitalization.sentences,
          decoration: orgInput('Note (optional)', icon: Icons.edit_note_rounded),
        ),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFFDF2F6),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFF2D3DF)),
          ),
          child: Row(
            children: [
              const Icon(Icons.verified_user_outlined, color: Color(0xFF9C2B5B), size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '${tr('Only the secretary sees this')}${secretary.isEmpty ? '' : ' ($secretary)'}. '
                  '${tr('You will be marked as on leave in the attendance list.')}',
                  style: const TextStyle(color: Color(0xFF7A2148), fontSize: 12.5, height: 1.35),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: () {
            if (_reason == null) {
              setState(() => _error = tr('Choose a reason'));
              return;
            }
            Navigator.of(context).pop(MeetingReply(coming: false, reason: _reason, note: _note.text.trim()));
          },
          style: orgFilledButton,
          icon: const Icon(Icons.send_rounded, size: 18),
          label: const Text('Let them know'),
        ),
      ],
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.value});

  final double value;

  @override
  Widget build(BuildContext context) {
    final color = value >= 0.75
        ? OrgColors.success
        : value >= 0.5
            ? OrgColors.warning
            : OrgColors.brandRed;
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: LinearProgressIndicator(
        value: value.clamp(0, 1),
        minHeight: 8,
        backgroundColor: OrgColors.line,
        color: color,
      ),
    );
  }
}

class _CommitteeCard extends StatelessWidget {
  const _CommitteeCard({
    required this.meeting,
    required this.canMark,
    required this.started,
    required this.onMark,
  });

  final Meeting meeting;
  final bool canMark;
  final bool started;
  final VoidCallback onMark;

  @override
  Widget build(BuildContext context) {
    final m = meeting;
    final pct = m.attendancePct;
    return OrgCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.how_to_reg_rounded, color: OrgColors.info),
              const SizedBox(width: 10),
              const Expanded(
                child: Text('Attendance',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5, color: OrgColors.text)),
              ),
              if (pct != null)
                Text('$pct%',
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18, color: OrgColors.text)),
            ],
          ),
          const SizedBox(height: 8),
          if (m.attendanceMarked) ...[
            _Bar(value: m.invitedCount == 0 ? 0 : m.presentCount / m.invitedCount),
            const SizedBox(height: 6),
            Text('${m.presentCount} ${tr('of')} ${m.invitedCount} ${tr('present')}',
                style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
          ] else if (!started)
            const Text('You can mark attendance once the meeting starts.',
                style: TextStyle(color: OrgColors.muted, fontSize: 13))
          else
            const Text('Not marked yet. Everyone starts as present: tap only those who did not come.',
                style: TextStyle(color: OrgColors.muted, fontSize: 13, height: 1.35)),
          if (canMark && started) ...[
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: onMark,
              style: orgFilledButton,
              icon: Icon(m.attendanceMarked ? Icons.edit_rounded : Icons.fact_check_rounded),
              label: Text(m.attendanceMarked ? 'Change attendance' : 'Mark attendance'),
            ),
          ],
        ],
      ),
    );
  }
}

class _GeneralBodyCard extends StatelessWidget {
  const _GeneralBodyCard({
    required this.meeting,
    required this.branches,
    required this.loading,
    required this.started,
    required this.onMark,
  });

  final Meeting meeting;
  final List<BranchCount>? branches;
  final bool loading;
  final bool started;
  final ValueChanged<String> onMark;

  @override
  Widget build(BuildContext context) {
    final session = OrgSession.instance;
    final list = branches ?? const <BranchCount>[];
    final invited = list.fold<int>(0, (s, b) => s + b.invited);
    final present = list.fold<int>(0, (s, b) => s + b.present);
    final marked = list.where((b) => b.marked).length;
    return OrgCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.groups_rounded, color: OrgColors.info),
              const SizedBox(width: 10),
              const Expanded(
                child: Text('General body attendance',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5, color: OrgColors.text)),
              ),
              if (invited > 0 && marked > 0)
                Text('${(100 * present / invited).round()}%',
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18, color: OrgColors.text)),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            started
                ? '${tr('Each branch secretary marks their own branch.')} $marked / ${list.length} ${tr('branches so far')}'
                : tr('Each branch secretary marks their own branch once the meeting starts.'),
            style: const TextStyle(color: OrgColors.muted, fontSize: 12.5, height: 1.35),
          ),
          if (marked > 0) ...[
            const SizedBox(height: 10),
            _Bar(value: invited == 0 ? 0 : present / invited),
            const SizedBox(height: 4),
            Text('$present ${tr('of')} $invited ${tr('present')}',
                style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
          ],
          const SizedBox(height: 10),
          if (loading && branches == null)
            const Padding(
              padding: EdgeInsets.all(12),
              child: Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2.4, color: OrgColors.brandRed),
                ),
              ),
            )
          else
            for (final b in list)
              Container(
                margin: const EdgeInsets.only(top: 6),
                padding: const EdgeInsets.fromLTRB(12, 9, 8, 9),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: OrgColors.line),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(b.name, style: const TextStyle(fontWeight: FontWeight.w700, color: OrgColors.text)),
                          Text(
                            b.marked
                                ? '${tr('Marked by')} ${b.markedBy ?? tr('the secretary')}'
                                : tr('Waiting'),
                            style: TextStyle(
                              color: b.marked ? OrgColors.muted : OrgColors.warning,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (b.marked)
                      Text('${b.present}/${b.invited}',
                          style: const TextStyle(fontWeight: FontWeight.w800, color: OrgColors.text)),
                    if (started && session.manages(b.branchId))
                      TextButton(
                        onPressed: () => onMark(b.branchId),
                        style: TextButton.styleFrom(foregroundColor: OrgColors.brandRed),
                        child: Text(b.marked ? 'Change' : 'Mark'),
                      ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}
