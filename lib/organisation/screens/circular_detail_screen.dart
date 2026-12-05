import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../data/org_models.dart';
import '../data/org_repository.dart';
import '../data/org_session.dart';
import '../org_forms.dart';
import '../org_routes.dart';
import '../org_ui.dart';
import '../utils/org_format.dart';
import 'committee_detail_screen.dart';
import '../../l10n/l10n.dart';

/// One circular: the message, the viewing committee's reply, and every
/// recipient's status, including how far each one passed it down.
class CircularDetailScreen extends StatelessWidget {
  const CircularDetailScreen({super.key, required this.circularId, this.viewingUnitId});

  final String circularId;

  /// The committee looking at it. When it is a recipient, reply buttons show.
  final String? viewingUnitId;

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
            final c = repo.circular(circularId);
            final from = repo.unit(c.fromUnitId);
            final parentId = c.forwardedFromId;
            final viewer = viewingUnitId;
            final total = c.targetIds.length;
            final pending = c.count(ResponseStatus.pending);
            final replied = total - pending;
            final targets = [for (final id in c.targetIds) repo.unit(id)]
              ..sort((a, b) => a.name.compareTo(b.name));
            final committees = pending == 1 ? 'committee' : 'committees';
            final senderView = OrgSession.instance.canSee(c.fromUnitId);
            return ListView(
              padding: EdgeInsets.only(bottom: 32 + MediaQuery.paddingOf(context).bottom),
              children: [
                _CircularHeader(circular: c, from: from),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (parentId != null) ...[
                        OrgCard(
                          onTap: _canOpen(repo.circular(parentId))
                              ? () => openCircular(context, parentId)
                              : null,
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            children: [
                              const Icon(Icons.subdirectory_arrow_right_rounded,
                                  color: OrgColors.muted),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Passed on from ${repo.unit(repo.circular(parentId).fromUnitId).name}',
                                  style: const TextStyle(
                                    color: OrgColors.text,
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              const Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                      OrgCard(
                        child: Text(
                          c.body,
                          style: const TextStyle(
                            color: OrgColors.text,
                            fontSize: 14.5,
                            height: 1.5,
                          ),
                        ),
                      ),
                      if (viewer != null &&
                          viewer == OrgSession.instance.unitId &&
                          c.targetIds.contains(viewer)) ...[
                        const SizedBox(height: 22),
                        const OrgSectionTitle('Your committee’s reply'),
                        const SizedBox(height: 10),
                        _ReplyPanel(circular: c, unitId: viewer),
                      ],
                      if (senderView) ...[
                      const SizedBox(height: 22),
                      OrgSectionTitle(
                        'Replies',
                        trailing: Text(
                          '$replied / $total',
                          style: const TextStyle(
                            color: OrgColors.info,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      OrgCard(
                        child: Column(
                          children: [
                            ProgressLine(
                              value: total == 0 ? 0 : replied / total,
                              label: '$replied of $total replied',
                            ),
                            const SizedBox(height: 14),
                            Row(
                              children: [
                                for (final s in ResponseStatus.values)
                                  Expanded(child: _CountCell(status: s, count: c.count(s))),
                              ],
                            ),
                          ],
                        ),
                      ),
                      if (pending > 0) ...[
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          onPressed: () => showOrgSnack(
                            context,
                            'Reminder sent to $pending $committees (demo).',
                          ),
                          style: orgOutlinedButton,
                          icon: const Icon(Icons.notifications_active_outlined),
                          label: Text('Remind $pending $committees'),
                        ),
                      ],
                      const SizedBox(height: 14),
                      for (final t in targets)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: _RecipientTile(circular: c, unit: t),
                        ),
                      ],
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

class _CircularHeader extends StatelessWidget {
  const _CircularHeader({required this.circular, required this.from});

  final Circular circular;
  final OrgUnit from;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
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
                tooltip: tr('Back'),
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
              ),
              Expanded(
                child: Text(
                  'Circular from ${from.name}',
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
                Row(
                  children: [
                    LevelBadge(level: from.level, onDark: true, long: true),
                    if (circular.isUrgent) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Text(
                          'URGENT',
                          style: TextStyle(
                            color: OrgColors.brandRed,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  circular.title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 21,
                    fontWeight: FontWeight.w800,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _HeaderChip(
                      icon: Icons.event_rounded,
                      text: 'Issued ${formatDate(circular.issuedAt)}',
                    ),
                    _HeaderChip(
                      icon: Icons.flag_outlined,
                      text: 'Reply by ${formatDate(circular.dueBy)}',
                    ),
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
          Text(
            text,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _CountCell extends StatelessWidget {
  const _CountCell({required this.status, required this.count});

  final ResponseStatus status;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Icon(status.icon, color: status.color, size: 18),
        const SizedBox(height: 4),
        Text(
          '$count',
          style: TextStyle(color: status.color, fontSize: 17, fontWeight: FontWeight.w800),
        ),
        Text(status.label, style: const TextStyle(color: OrgColors.muted, fontSize: 11)),
      ],
    );
  }
}

class _ReplyPanel extends StatelessWidget {
  const _ReplyPanel({required this.circular, required this.unitId});

  final Circular circular;
  final String unitId;

  Future<void> _actedOn(BuildContext context) async {
    final note = await showNoteDialog(
      context,
      title: 'Mark as acted on',
      hint: 'What was done? (optional)',
    );
    if (note == null) return;
    OrgRepository.instance.respond(
      circular.id,
      unitId,
      ResponseStatus.actedOn,
      note: note,
    );
  }

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final unit = repo.unit(unitId);
    final reply = circular.responseOf(unitId);
    final at = reply.at;
    final below = unit.level.below;
    final hasUnitsBelow = repo.childrenOf(unitId).isNotEmpty;
    final copy = repo.forwardOf(circular.id, unitId);
    return OrgCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  unit.name,
                  style: const TextStyle(
                    color: OrgColors.text,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              TextPill(text: reply.status.label, color: reply.status.color),
            ],
          ),
          if (at != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                'Replied ${relativeDay(at).toLowerCase()}',
                style: const TextStyle(color: OrgColors.muted, fontSize: 12),
              ),
            ),
          if (!OrgSession.instance.runs(unitId))
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                OrgSession.instance.isSecretary
                    ? 'Only the secretary of {0} can reply for it.'.replaceFirst('{0}', unit.name)
                    : OrgSession.instance.isCommitteeMember
                        ? 'The committee secretary replies to circulars on behalf of the committee.'
                        : 'Your branch secretary replies to circulars on behalf of the branch.',
                style: TextStyle(color: OrgColors.muted, fontSize: 12.5),
              ),
            )
          else ...[
          if (reply.status == ResponseStatus.pending) ...[
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () {
                repo.respond(circular.id, unitId, ResponseStatus.acknowledged);
                showOrgSnack(context, 'Acknowledged.');
              },
              style: orgFilledButton,
              icon: const Icon(Icons.mark_email_read_rounded),
              label: const Text('Acknowledge'),
            ),
          ],
          if (reply.status != ResponseStatus.actedOn) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () => _actedOn(context),
              style: orgOutlinedButton,
              icon: const Icon(Icons.task_alt_rounded),
              label: const Text('Mark as acted on'),
            ),
          ],
          if (hasUnitsBelow && below != null) ...[
            const SizedBox(height: 10),
            if (copy == null)
              OutlinedButton.icon(
                onPressed: () {
                  final passed = repo.forwardCircular(circular.id, unitId);
                  showOrgSnack(
                    context,
                    'Passed on to ${passed.targetIds.length} ${below.plural.toLowerCase()}.',
                  );
                },
                style: orgOutlinedButton,
                icon: const Icon(Icons.forward_to_inbox_rounded),
                label: Text('Pass on to ${below.plural.toLowerCase()}'),
              )
            else
              OutlinedButton.icon(
                onPressed: () => openCircular(context, copy.id),
                style: orgOutlinedButton,
                icon: const Icon(Icons.subdirectory_arrow_right_rounded),
                label: Text(
                  'Passed on · ${copy.respondedCount}/${copy.targetIds.length} replied',
                ),
              ),
          ],
          ],
        ],
      ),
    );
  }
}

class _RecipientTile extends StatelessWidget {
  const _RecipientTile({required this.circular, required this.unit});

  final Circular circular;
  final OrgUnit unit;

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final reply = circular.responseOf(unit.id);
    final at = reply.at;
    final copy = repo.forwardOf(circular.id, unit.id);
    final below = unit.level.below;
    return OrgCard(
      onTap: () => openCommittee(context, unit.id, tab: CommitteeTab.circulars),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: unit.level.color.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(unit.level.icon, color: unit.level.color, size: 18),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      unit.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: OrgColors.text,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      at == null
                          ? 'No reply yet'
                          : '${reply.status.label} ${relativeDay(at).toLowerCase()}',
                      style: const TextStyle(color: OrgColors.muted, fontSize: 11.5),
                    ),
                  ],
                ),
              ),
              TextPill(text: reply.status.label, color: reply.status.color),
            ],
          ),
          if (reply.note.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(44, 6, 0, 0),
              child: Text(
                '“${reply.note}”',
                style: const TextStyle(
                  color: OrgColors.muted,
                  fontSize: 12.5,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),
          if (copy != null && below != null)
            Padding(
              padding: const EdgeInsets.only(left: 44, top: 6),
              child: InkWell(
                onTap: () => openCircular(context, copy.id),
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      const Icon(Icons.subdirectory_arrow_right_rounded,
                          size: 16, color: OrgColors.info),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Passed on to ${copy.targetIds.length} ${below.plural.toLowerCase()}'
                          ' · ${copy.respondedCount}/${copy.targetIds.length} replied',
                          style: const TextStyle(
                            color: OrgColors.info,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const Icon(Icons.chevron_right_rounded, size: 16, color: OrgColors.info),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A secretary can open a circular their side sent, or one sent to them.
bool _canOpen(Circular c) {
  final session = OrgSession.instance;
  return session.canSee(c.fromUnitId) || c.targetIds.contains(session.unitId);
}
