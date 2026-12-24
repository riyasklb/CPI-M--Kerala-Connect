import 'package:flutter/material.dart' hide Text;

import '../../l10n/l10n.dart';
import '../data/org_api.dart';
import '../data/org_repository.dart';
import '../org_ui.dart';
import '../utils/org_format.dart';
import '../widgets/top_toast.dart';
import '../../home/party_style.dart' show Pal;

/// Marking attendance in about twenty seconds: everyone starts as present,
/// those who said they can't come start as on leave, and the secretary taps
/// only the people who did not come. For a general body, [branchId] is the
/// branch being marked.
class AttendanceScreen extends StatefulWidget {
  const AttendanceScreen({super.key, required this.meetingId, this.branchId});

  final String meetingId;
  final String? branchId;

  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen> {
  List<RollEntry>? _roll;
  final Map<String, Presence> _marks = {};
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final all = await OrgApi.roll(widget.meetingId);
      final list = widget.branchId == null ? all : all.where((r) => r.branchId == widget.branchId).toList();
      if (!mounted) return;
      setState(() {
        _roll = list;
        for (final r in list) {
          _marks[r.memberId] = r.status ??
              (r.reply != null && !r.reply!.coming ? Presence.leave : Presence.present);
        }
      });
    } on OrgApiError catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  void _cycle(String id) {
    setState(() {
      _marks[id] = switch (_marks[id] ?? Presence.present) {
        Presence.present => Presence.absent,
        Presence.absent => Presence.leave,
        Presence.leave => Presence.present,
      };
    });
  }

  int _count(Presence p) => _marks.values.where((v) => v == p).length;

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final result = await OrgApi.saveAttendance(
        widget.meetingId,
        branchId: widget.branchId,
        absent: [for (final e in _marks.entries) if (e.value == Presence.absent) e.key],
        leave: [for (final e in _marks.entries) if (e.value == Presence.leave) e.key],
      );
      if (!mounted) return;
      showOrgSnack(
        context,
        '${tr('Attendance saved.')} ${result.present}/${result.invited} ${tr('present')}',
        kind: ToastKind.success,
      );
      Navigator.of(context).pop(true);
    } on OrgApiError catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showOrgSnack(context, e.message, kind: ToastKind.error, title: 'Not saved');
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final meeting = repo.meeting(widget.meetingId);
    final branch = widget.branchId != null && repo.hasUnit(widget.branchId!) ? repo.unit(widget.branchId!) : null;
    final roll = _roll;
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Scaffold(
      backgroundColor: OrgColors.background,
      appBar: AppBar(
        backgroundColor: OrgColors.background,
        surfaceTintColor: Colors.transparent,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(branch == null ? 'Attendance' : '${tr('Attendance')} · ${branch.name}',
                style: const TextStyle(fontFamily: Pal.serifFont, fontFamilyFallback: Pal.serifFallback, letterSpacing: -0.3, fontWeight: FontWeight.w600, fontSize: 19)),
            Text(
              '${meeting.title} · ${formatDate(meeting.startsAt)}${roll == null ? '' : ' · ${roll.length} ${tr('called')}'}',
              style: const TextStyle(fontFamily: Pal.sansFont, fontFamilyFallback: Pal.sansFallback, color: OrgColors.muted, fontSize: 12.5, fontWeight: FontWeight.w400),
            ),
          ],
        ),
      ),
      bottomNavigationBar: roll == null || roll.isEmpty
          ? null
          : SafeArea(
              minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: FilledButton.icon(
                onPressed: _saving ? null : _save,
                style: orgFilledButton,
                icon: const Icon(Icons.check_rounded),
                label: Text(_saving ? 'Saving…' : 'Save attendance'),
              ),
            ),
      body: _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_error!, textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    FilledButton(onPressed: _load, style: orgFilledButton, child: const Text('Try again')),
                  ],
                ),
              ),
            )
          : roll == null
              ? const SkeletonList()
              : ListView(
                  padding: EdgeInsets.fromLTRB(16, 4, 16, 24 + bottom),
                  children: [
                    Row(
                      children: [
                        Expanded(child: _Counter(value: _count(Presence.present), label: 'Present', color: OrgColors.success)),
                        const SizedBox(width: 8),
                        Expanded(child: _Counter(value: _count(Presence.leave), label: 'Leave', color: OrgColors.warning)),
                        const SizedBox(width: 8),
                        Expanded(child: _Counter(value: _count(Presence.absent), label: 'Absent', color: OrgColors.brandRed)),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: OrgColors.info.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.touch_app_rounded, color: OrgColors.info, size: 20),
                          SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Everyone starts as present. Tap only those who did not come: once for absent, twice for leave.',
                              style: TextStyle(color: OrgColors.info, fontSize: 12.5, height: 1.35),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (roll.isEmpty)
                      const EmptyHint(icon: Icons.groups_outlined, message: 'Nobody is called to this meeting.')
                    else
                      Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: OrgColors.line),
                        ),
                        child: Column(
                          children: [
                            for (final (i, r) in roll.indexed) ...[
                              if (i > 0) const Divider(height: 1, indent: 60, color: OrgColors.line),
                              _PersonRow(entry: r, mark: _marks[r.memberId]!, onTap: () => _cycle(r.memberId)),
                            ],
                          ],
                        ),
                      ),
                  ],
                ),
    );
  }
}

class _Counter extends StatelessWidget {
  const _Counter({required this.value, required this.label, required this.color});

  final int value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          Text('$value', style: TextStyle(color: color, fontSize: 24, fontWeight: FontWeight.w700)),
          Text(label, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

class _PersonRow extends StatelessWidget {
  const _PersonRow({required this.entry, required this.mark, required this.onTap});

  final RollEntry entry;
  final Presence mark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (mark) {
      Presence.present => ('Present', OrgColors.success),
      Presence.leave => ('Leave', OrgColors.warning),
      Presence.absent => ('Absent', OrgColors.brandRed),
    };
    final reply = entry.reply;
    final said = reply == null
        ? null
        : reply.coming
            ? tr('Said they will come')
            : [
                tr('Said they can’t attend'),
                if (reply.reason != null) tr(reply.reason!.label),
                if (reply.note.isNotEmpty) reply.note,
              ].join(' · ');
    final initials = entry.name.trim().isEmpty ? '?' : entry.name.trim().substring(0, 1).toUpperCase();
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Row(
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: color.withValues(alpha: 0.12),
              child: Text(initials, style: TextStyle(color: color, fontWeight: FontWeight.w600)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(entry.name, style: const TextStyle(fontWeight: FontWeight.w600, color: OrgColors.text)),
                  if (said != null)
                    Text(said,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: OrgColors.muted, fontSize: 12)),
                ],
              ),
            ),
            AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: mark == Presence.present ? Colors.transparent : color,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: color),
              ),
              child: Text(
                label,
                style: TextStyle(
                  color: mark == Presence.present ? color : Colors.white,
                  fontWeight: FontWeight.w600,
                  fontSize: 12.5,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
