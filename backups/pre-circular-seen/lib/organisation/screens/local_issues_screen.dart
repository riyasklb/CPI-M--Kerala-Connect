import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;
import 'package:flutter/services.dart';

import '../../backend/backend.dart';
import '../../home/visitor/visitor_widgets.dart' show openLink;
import '../../l10n/l10n.dart';
import '../data/org_models.dart';
import '../data/org_repository.dart';
import '../data/org_session.dart';
import '../org_ui.dart';
import '../utils/org_format.dart';
import '../widgets/top_toast.dart';

// Local issues members report from the app (table member_issues). Each
// report goes to the member's local committee. The member follows their
// own reports; the secretary of that committee (and of the committees
// above it) answers them and moves them along.

enum IssueCategory {
  road('Roads', Icons.add_road_rounded),
  water('Drinking water', Icons.water_drop_rounded),
  electricity('Electricity', Icons.bolt_rounded),
  waste('Waste', Icons.delete_outline_rounded),
  health('Health', Icons.local_hospital_rounded),
  welfare('Welfare & pension', Icons.volunteer_activism_rounded),
  other('Other', Icons.report_problem_rounded);

  const IssueCategory(this.label, this.icon);

  final String label;
  final IconData icon;

  static IssueCategory fromDb(String v) => values.where((c) => c.name == v).firstOrNull ?? other;
}

class MemberIssue {
  const MemberIssue({
    required this.id,
    required this.memberId,
    required this.unitId,
    required this.category,
    required this.place,
    required this.description,
    required this.status,
    required this.reply,
    required this.repliedBy,
    required this.repliedAt,
    required this.createdAt,
  });

  final String id;
  final String memberId;
  final String unitId;
  final IssueCategory category;
  final String place;
  final String description;
  final IssueStatus status;
  final String reply;
  final String? repliedBy;
  final DateTime? repliedAt;
  final DateTime createdAt;

  bool get isOpen => status != IssueStatus.resolved;
}

IssueStatus _statusFromDb(String? v) => switch (v) {
      'in_progress' => IssueStatus.inProgress,
      'resolved' => IssueStatus.resolved,
      _ => IssueStatus.received,
    };

String _statusToDb(IssueStatus s) => switch (s) {
      IssueStatus.received => 'new',
      IssueStatus.inProgress => 'in_progress',
      IssueStatus.resolved => 'resolved',
    };

Color issueColour(IssueStatus s) => switch (s) {
      IssueStatus.received => OrgColors.brandRed,
      IssueStatus.inProgress => OrgColors.warning,
      IssueStatus.resolved => OrgColors.success,
    };

class MemberIssues extends ChangeNotifier {
  MemberIssues._();

  static final MemberIssues instance = MemberIssues._();

  List<MemberIssue> items = const [];
  bool loading = false;
  bool loaded = false;
  bool failed = false;

  String get _me => OrgSession.instance.me.id;

  /// Whose reports [items] holds; cleared when someone else signs in.
  String? _loadedFor;

  /// Forget another person's list. Safe to call while building.
  void forgetIfOtherUser() {
    if (_loadedFor != null && _loadedFor != _me) {
      items = const [];
      loaded = false;
      failed = false;
      _loadedFor = null;
    }
  }

  List<MemberIssue> get mine => [for (final i in items) if (i.memberId == _me) i];

  /// Reported by others to a committee this secretary runs, or below it.
  List<MemberIssue> get toUs {
    final s = OrgSession.instance;
    if (!s.isSecretary) return const [];
    final repo = OrgRepository.instance;
    final list = [
      for (final i in items)
        if (i.memberId != _me && repo.hasUnit(i.unitId) && repo.isWithin(i.unitId, s.unitId)) i,
    ];
    list.sort((a, b) {
      if (a.isOpen != b.isOpen) return a.isOpen ? -1 : 1;
      return b.createdAt.compareTo(a.createdAt);
    });
    return list;
  }

  int get openToUs => toUs.where((i) => i.isOpen).length;

  /// The committee a report from this member goes to: the local committee
  /// above their branch, else the nearest committee they belong to.
  String? get targetUnitId {
    final s = OrgSession.instance;
    final repo = OrgRepository.instance;
    var id = s.me.homeBranchId ?? s.unitId;
    if (!repo.hasUnit(id)) return repo.hasUnit(s.unitId) ? s.unitId : null;
    var u = repo.unit(id);
    if (u.level.index <= OrgLevel.local.index) return u.id;
    while (u.parentId != null && repo.hasUnit(u.parentId!)) {
      u = repo.unit(u.parentId!);
      if (u.level.index <= OrgLevel.local.index) return u.id;
    }
    return id;
  }

  Future<void> load() async {
    if (loading) return;
    loading = true;
    notifyListeners();
    try {
      final rows = await Backend.db
          .from('member_issues')
          .select('id, member_id, unit_id, category, place, description, status, reply, replied_by, replied_at, created_at')
          .order('created_at', ascending: false)
          .limit(500);
      items = [
        for (final r in rows)
          MemberIssue(
            id: '${r['id']}',
            memberId: '${r['member_id']}',
            unitId: '${r['unit_id']}',
            category: IssueCategory.fromDb('${r['category']}'),
            place: '${r['place'] ?? ''}',
            description: '${r['description']}',
            status: _statusFromDb(r['status'] as String?),
            reply: '${r['reply'] ?? ''}',
            repliedBy: r['replied_by'] as String?,
            repliedAt: DateTime.tryParse('${r['replied_at']}')?.toLocal(),
            createdAt: DateTime.tryParse('${r['created_at']}')?.toLocal() ?? DateTime.now(),
          ),
      ];
      failed = false;
      loaded = true;
      _loadedFor = _me;
    } catch (e) {
      debugPrint('member_issues: $e');
      failed = !loaded;
    }
    loading = false;
    notifyListeners();
  }

  Future<void> report({
    required String unitId,
    required IssueCategory category,
    required String place,
    required String description,
  }) async {
    await Backend.db.from('member_issues').insert({
      'unit_id': unitId,
      'category': category.name,
      'place': place,
      'description': description,
    });
    await load();
  }

  Future<void> answer(MemberIssue i, {IssueStatus? status, String? reply}) async {
    final row = <String, dynamic>{
      if (status != null) 'status': _statusToDb(status),
      if (reply != null) ...{
        'reply': reply,
        'replied_by': OrgSession.instance.me.id,
        'replied_at': DateTime.now().toUtc().toIso8601String(),
      },
    };
    final rows = await Backend.db.from('member_issues').update(row).eq('id', i.id).select('id');
    if (rows.isEmpty) throw StateError('not allowed');
    await load();
  }
}

void openLocalIssues(BuildContext context) {
  Navigator.of(context).push(MaterialPageRoute<void>(
    settings: const RouteSettings(name: 'local-issues'),
    builder: (_) => const LocalIssuesScreen(),
  ));
}

// ----------------------------------------------------------------- screen

class LocalIssuesScreen extends StatefulWidget {
  const LocalIssuesScreen({super.key});

  @override
  State<LocalIssuesScreen> createState() => _LocalIssuesScreenState();
}

class _LocalIssuesScreenState extends State<LocalIssuesScreen> {
  final _store = MemberIssues.instance;

  /// Secretaries start on what was reported to them.
  late bool _toUs = OrgSession.instance.isSecretary;

  @override
  void initState() {
    super.initState();
    _store.forgetIfOtherUser();
    _store.load();
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    final secretary = OrgSession.instance.isSecretary;
    final repo = OrgRepository.instance;
    final target = _store.targetUnitId;
    final targetName = target != null && repo.hasUnit(target) ? repo.unit(target).name : '';
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: OrgColors.background,
        floatingActionButton: target == null
            ? null
            : FloatingActionButton.extended(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => ReportIssueForm(unitId: target)),
                ),
                backgroundColor: OrgColors.brandRed,
                foregroundColor: Colors.white,
                icon: const Icon(Icons.add_comment_rounded),
                label: const Text('Report an issue'),
              ),
        body: ListenableBuilder(
          listenable: Listenable.merge([_store, AppLanguage.instance]),
          builder: (context, _) {
            final list = secretary && _toUs ? _store.toUs : _store.mine;
            return RefreshIndicator(
              color: OrgColors.brandRed,
              onRefresh: _store.load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.only(bottom: 100 + bottom),
                children: [
                  _Header(targetName: targetName),
                  const SizedBox(height: 14),
                  if (secretary)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: SegmentedButton<bool>(
                        showSelectedIcon: false,
                        style: SegmentedButton.styleFrom(
                          selectedBackgroundColor: OrgColors.brandRed,
                          selectedForegroundColor: Colors.white,
                        ),
                        segments: [
                          ButtonSegment(
                            value: true,
                            label: Text('${tr('Reported to us')} ${_store.openToUs > 0 ? '(${_store.openToUs})' : ''}'.trim()),
                          ),
                          const ButtonSegment(value: false, label: Text('My reports')),
                        ],
                        selected: {_toUs},
                        onSelectionChanged: (s) => setState(() => _toUs = s.first),
                      ),
                    ),
                  const SizedBox(height: 12),
                  if (!_store.loaded && _store.loading)
                    const Padding(
                      padding: EdgeInsets.only(top: 60),
                      child: Center(child: CircularProgressIndicator(color: OrgColors.brandRed)),
                    )
                  else if (_store.failed)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(28, 40, 28, 0),
                      child: Column(
                        children: [
                          const Text('Could not load.',
                              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                          const SizedBox(height: 12),
                          FilledButton(
                            onPressed: _store.load,
                            style: FilledButton.styleFrom(backgroundColor: OrgColors.brandRed),
                            child: const Text('Try again'),
                          ),
                        ],
                      ),
                    )
                  else if (list.isEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(28, 40, 28, 0),
                      child: Column(
                        children: [
                          const Icon(Icons.forum_outlined, size: 44, color: OrgColors.muted),
                          const SizedBox(height: 12),
                          Text(
                            secretary && _toUs
                                ? 'No issues reported to your committee yet.'
                                : 'You have not reported any issue yet.',
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            secretary && _toUs
                                ? 'When members report a problem in their area, it appears here.'
                                : 'Tap "Report an issue" to tell the committee about a problem in your area.',
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: OrgColors.muted),
                          ),
                        ],
                      ),
                    )
                  else
                    for (final i in list)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                        child: _IssueCard(issue: i, manage: secretary && _toUs),
                      ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.targetName});

  final String targetName;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Container(
      decoration: const BoxDecoration(
        gradient: OrgColors.header,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(8, top + 4, 20, 22),
      child: Stack(
        children: [
          Positioned(
            right: -14,
            bottom: -26,
            child: Icon(Icons.forum_rounded, size: 150, color: Colors.white.withValues(alpha: 0.08)),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IconButton(
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
              ),
              Padding(
                padding: const EdgeInsets.only(left: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Local issues',
                      style: TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800, height: 1.2),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Tell the party about a problem in your area. The committee follows it up and replies here.',
                      style: TextStyle(color: Colors.white.withValues(alpha: 0.86), fontSize: 14, height: 1.4),
                    ),
                    if (targetName.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: Colors.white.withValues(alpha: 0.3)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.send_rounded, size: 14, color: Colors.white),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                'Your reports go to $targetName',
                                style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _IssueCard extends StatelessWidget {
  const _IssueCard({required this.issue, required this.manage});

  final MemberIssue issue;

  /// The secretary's view: who sent it, and buttons to move it along.
  final bool manage;

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final unitName = repo.hasUnit(issue.unitId) ? repo.unit(issue.unitId).name : '';
    final who = repo.member(issue.memberId);
    final colour = issueColour(issue.status);
    return OrgCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: OrgColors.brandRed.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(issue.category.icon, color: OrgColors.brandRed, size: 21),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(issue.category.label,
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                    m.Text(
                      [
                        if (manage) who.name else unitName,
                        relativeDay(issue.createdAt),
                      ].where((s) => s.isNotEmpty).join(' · '),
                      style: const TextStyle(color: OrgColors.muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              TextPill(text: issue.status.label, color: colour),
            ],
          ),
          if (issue.place.trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                const Icon(Icons.place_rounded, size: 16, color: OrgColors.muted),
                const SizedBox(width: 4),
                Expanded(
                  child: m.Text(issue.place,
                      style: const TextStyle(color: OrgColors.text, fontSize: 13, fontWeight: FontWeight.w600)),
                ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          m.Text(issue.description, style: const TextStyle(fontSize: 13.5, height: 1.45)),
          if (issue.reply.trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: OrgColors.success.withValues(alpha: 0.07),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: OrgColors.success.withValues(alpha: 0.25)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    [
                      tr('Reply from the committee'),
                      if (issue.repliedAt != null) relativeDay(issue.repliedAt!),
                    ].join(' · '),
                    style: const TextStyle(color: OrgColors.success, fontSize: 11.5, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 3),
                  m.Text(issue.reply, style: const TextStyle(fontSize: 13.5, height: 1.4)),
                ],
              ),
            ),
          ],
          if (manage) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                if (who.phone.isNotEmpty) ...[
                  IconButton.outlined(
                    tooltip: tr('Call'),
                    onPressed: () => openLink(context, 'tel:+${who.phone}'),
                    icon: const Icon(Icons.call_rounded, color: OrgColors.brandRed, size: 20),
                  ),
                  const SizedBox(width: 6),
                ],
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _reply(context),
                    style: orgOutlinedButton,
                    icon: const Icon(Icons.reply_rounded, size: 18),
                    label: Text(issue.reply.isEmpty ? 'Reply' : 'Edit reply'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton(
                    onPressed: () => _move(issue.status.next),
                    style: orgFilledButton,
                    child: Text(switch (issue.status) {
                      IssueStatus.received => 'Start work',
                      IssueStatus.inProgress => 'Mark resolved',
                      IssueStatus.resolved => 'Reopen',
                    }),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _move(IssueStatus to) async {
    try {
      await MemberIssues.instance.answer(issue, status: to);
    } catch (e) {
      debugPrint('issue status: $e');
      showTopToast('Check the internet connection and try again.',
          title: 'Could not save', kind: ToastKind.error);
    }
  }

  Future<void> _reply(BuildContext context) async {
    final ctrl = TextEditingController(text: issue.reply);
    final text = await showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Reply to the member'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          minLines: 3,
          maxLines: 8,
          maxLength: 2000,
          textCapitalization: TextCapitalization.sentences,
          decoration: orgInput('What is being done?'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialog).pop(ctrl.text.trim()),
            style: FilledButton.styleFrom(backgroundColor: OrgColors.brandRed),
            child: const Text('Send reply'),
          ),
        ],
      ),
    );
    if (text == null) return;
    try {
      await MemberIssues.instance.answer(
        issue,
        reply: text,
        // A first reply on a new issue means work has started.
        status: issue.status == IssueStatus.received && text.isNotEmpty ? IssueStatus.inProgress : null,
      );
      showTopToast('Reply sent.');
    } catch (e) {
      debugPrint('issue reply: $e');
      showTopToast('Check the internet connection and try again.',
          title: 'Could not save', kind: ToastKind.error);
    }
  }
}

// ------------------------------------------------------------------- form

class ReportIssueForm extends StatefulWidget {
  const ReportIssueForm({super.key, required this.unitId});

  final String unitId;

  @override
  State<ReportIssueForm> createState() => _ReportIssueFormState();
}

class _ReportIssueFormState extends State<ReportIssueForm> {
  IssueCategory _category = IssueCategory.road;
  final _place = TextEditingController();
  final _description = TextEditingController();
  String? _error;
  bool _sending = false;

  @override
  void dispose() {
    _place.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _description.text.trim();
    if (text.length < 5) {
      setState(() => _error = 'Describe the problem in a few words.');
      return;
    }
    setState(() {
      _error = null;
      _sending = true;
    });
    try {
      await MemberIssues.instance.report(
        unitId: widget.unitId,
        category: _category,
        place: _place.text.trim(),
        description: text,
      );
    } catch (e) {
      debugPrint('report issue: $e');
      if (mounted) {
        setState(() => _sending = false);
        showOrgSnack(context, 'Could not send. Check your connection and try again.');
      }
      return;
    }
    if (!mounted) return;
    showTopToast('The committee will follow it up.', title: 'Issue sent');
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final name = repo.hasUnit(widget.unitId) ? repo.unit(widget.unitId).name : '';
    return Scaffold(
      backgroundColor: OrgColors.background,
      appBar: AppBar(
        backgroundColor: OrgColors.background,
        surfaceTintColor: Colors.transparent,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Report an issue', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
            if (name.isNotEmpty)
              Text('Goes to $name',
                  style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
          ],
        ),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 8, 16, 24 + MediaQuery.paddingOf(context).bottom),
        children: [
          const Text('What is it about?', style: TextStyle(fontWeight: FontWeight.w700, color: OrgColors.text)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final c in IssueCategory.values)
                ChoiceChip(
                  avatar: Icon(c.icon, size: 18, color: _category == c ? Colors.white : OrgColors.brandRed),
                  label: Text(c.label),
                  selected: _category == c,
                  onSelected: (_) => setState(() => _category = c),
                  selectedColor: OrgColors.brandRed,
                  backgroundColor: Colors.white,
                  labelStyle: TextStyle(
                    color: _category == c ? Colors.white : OrgColors.text,
                    fontWeight: FontWeight.w600,
                  ),
                  side: BorderSide(color: _category == c ? OrgColors.brandRed : OrgColors.line),
                  showCheckmark: false,
                ),
            ],
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _place,
            maxLength: 200,
            textCapitalization: TextCapitalization.sentences,
            decoration: orgInput('Where? (optional)', hint: 'Ward, road, landmark', icon: Icons.place_rounded),
          ),
          const SizedBox(height: 4),
          TextField(
            controller: _description,
            minLines: 5,
            maxLines: 12,
            maxLength: 2000,
            textCapitalization: TextCapitalization.sentences,
            decoration: orgInput('What is the problem?', hint: 'Who is affected, since when')
                .copyWith(errorText: trn(_error), alignLabelWithHint: true),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _sending ? null : _send,
            style: orgFilledButton,
            icon: _sending
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
                  )
                : const Icon(Icons.send_rounded),
            label: const Text('Send to the committee'),
          ),
        ],
      ),
    );
  }
}
