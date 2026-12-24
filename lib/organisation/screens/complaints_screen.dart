import 'package:flutter/material.dart' hide Text;

import '../../l10n/l10n.dart';
import '../data/org_api.dart';
import '../data/org_models.dart';
import '../data/org_repository.dart';
import '../data/org_session.dart';
import '../org_tiles.dart' show unitPathLabel;
import '../org_ui.dart';
import '../utils/org_format.dart';
import '../widgets/top_toast.dart';
import '../../home/party_style.dart' show Pal;

void openComplaints(BuildContext context) {
  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ComplaintsScreen()));
}

/// The district committee this member's complaints go to.
OrgUnit? myDistrict() {
  final repo = OrgRepository.instance;
  final session = OrgSession.instance;
  final me = session.memberId;
  if (me == null || !repo.hasMember(me)) return null;
  final home = repo.member(me).homeBranchId;
  final start = home != null && repo.hasUnit(home) ? home : session.unitId;
  for (final u in repo.pathTo(start)) {
    if (u.level == OrgLevel.district) return u;
  }
  return null;
}

/// Complaints to the district secretary are for branch-level members: an
/// active member with a home branch who sits on no committee above branch
/// level. Committee members raise matters in their committee. (The server
/// checks the same.)
bool canSendComplaint() {
  final repo = OrgRepository.instance;
  final me = OrgSession.instance.memberId;
  if (me == null || !repo.hasMember(me)) return false;
  final member = repo.member(me);
  final home = member.homeBranchId;
  if (!member.isActive || home == null || !repo.hasUnit(home)) return false;
  if (repo.seatsOf(me).any((s) => s.unit.level != OrgLevel.branch)) return false;
  return repo.pathTo(home).any((u) => u.level == OrgLevel.district);
}

/// Complaints go straight to the district secretary. Nobody in between
/// (branch, local or area secretaries) sees them. The member sees their own
/// complaints and the replies; the district secretary sees every complaint
/// to the district, with the sender's name.
class ComplaintsScreen extends StatefulWidget {
  const ComplaintsScreen({super.key});

  @override
  State<ComplaintsScreen> createState() => _ComplaintsScreenState();
}

class _ComplaintsScreenState extends State<ComplaintsScreen> {
  List<Complaint>? _all;
  Map<String, String> _names = {};
  String? _error;
  ComplaintStatus _tab = ComplaintStatus.open;

  bool get _isDistrictSecretary {
    final s = OrgSession.instance;
    return s.isSecretary && s.unit.level == OrgLevel.district;
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final list = await OrgApi.complaints();
      final repo = OrgRepository.instance;
      final unknown = list.map((c) => c.memberId).where((id) => !repo.knowsMember(id));
      final names = _isDistrictSecretary ? await OrgApi.memberNames(unknown) : <String, String>{};
      if (mounted) {
        setState(() {
          _all = list;
          _names = names;
        });
      }
    } on OrgApiError catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  String _name(String id) {
    final repo = OrgRepository.instance;
    return repo.knowsMember(id) ? repo.member(id).name : (_names[id] ?? tr('Party member'));
  }

  Future<void> _new() async {
    final sent = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const _NewComplaintScreen()),
    );
    if (sent == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    final me = OrgSession.instance.memberId;
    final all = _all;
    final district = myDistrict();
    final inbox = _isDistrictSecretary;
    final mine = all?.where((c) => c.memberId == me).toList() ?? const <Complaint>[];
    final toUs = all?.where((c) => c.memberId != me).toList() ?? const <Complaint>[];
    final shown = inbox ? toUs.where((c) => c.status == _tab).toList() : mine;
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Scaffold(
      backgroundColor: OrgColors.background,
      appBar: AppBar(
        backgroundColor: OrgColors.background,
        surfaceTintColor: Colors.transparent,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(inbox ? 'Complaints' : 'Complaint', style: const TextStyle(fontFamily: Pal.serifFont, fontFamilyFallback: Pal.serifFallback, letterSpacing: -0.3, fontWeight: FontWeight.w600, fontSize: 19)),
            Text(
              inbox
                  ? OrgSession.instance.unit.name
                  : district == null
                      ? 'Straight to the district secretary'
                      : '${tr('Straight to the secretary of')} ${district.name}',
              style: const TextStyle(fontFamily: Pal.sansFont, fontFamilyFallback: Pal.sansFallback, color: OrgColors.muted, fontSize: 12.5, fontWeight: FontWeight.w400),
            ),
          ],
        ),
      ),
      floatingActionButton: inbox || district == null || !canSendComplaint()
          ? null
          : FloatingActionButton.extended(
              onPressed: _new,
              backgroundColor: OrgColors.brandRed,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.edit_rounded),
              label: const Text('New complaint'),
            ),
      body: RefreshIndicator(
        color: OrgColors.brandRed,
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(16, 4, 16, 100 + bottom),
          children: [
            if (!inbox && !canSendComplaint())
              const _OnlyBranchMembers()
            else if (!inbox)
              const _PrivacyNote(
                text: 'Branch, local and area secretaries cannot see your complaint. '
                    'Only the district secretary sees it, with your name.',
              )
            else ...[
              SegmentedButton<ComplaintStatus>(
                showSelectedIcon: false,
                style: SegmentedButton.styleFrom(
                  selectedBackgroundColor: OrgColors.brandRed,
                  selectedForegroundColor: Colors.white,
                ),
                segments: [
                  for (final st in ComplaintStatus.values)
                    ButtonSegment(
                      value: st,
                      label: Text('${tr(st.label)} ${toUs.where((c) => c.status == st).length}'),
                    ),
                ],
                selected: {_tab},
                onSelectionChanged: (v) => setState(() => _tab = v.first),
              ),
            ],
            const SizedBox(height: 12),
            if (_error != null)
              Column(
                children: [
                  const SizedBox(height: 40),
                  Text(_error!, textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  FilledButton(onPressed: _load, style: orgFilledButton, child: const Text('Try again')),
                ],
              )
            else if (all == null)
              const Padding(
                padding: EdgeInsets.only(top: 60),
                child: SkeletonList(),
              )
            else if (shown.isEmpty)
              EmptyHint(
                icon: Icons.mark_chat_read_outlined,
                message: inbox ? 'No complaints here.' : 'You have not sent any complaint.',
              )
            else
              for (final c in shown)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: inbox
                      ? _InboxCard(complaint: c, name: _name(c.memberId), onChanged: _load)
                      : _MyCard(complaint: c),
                ),
          ],
        ),
      ),
    );
  }
}

/// For committee members who open Complaints: why there is no "New
/// complaint" for them.
class _OnlyBranchMembers extends StatelessWidget {
  const _OnlyBranchMembers();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: OrgColors.line),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline_rounded, color: OrgColors.info, size: 20),
          SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Complaints are for branch members',
                    style: TextStyle(color: OrgColors.text, fontWeight: FontWeight.w600, fontSize: 14)),
                SizedBox(height: 4),
                Text(
                  'Members of a branch send complaints straight to the district secretary. '
                  'As a member of a committee above the branch, raise the matter in your '
                  'committee meeting or with the secretary of the committee above.',
                  style: TextStyle(color: OrgColors.muted, fontSize: 13, height: 1.4),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PrivacyNote extends StatelessWidget {
  const _PrivacyNote({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFDF1EF),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFF3CFCB)),
      ),
      child: Row(
        children: [
          const Icon(Icons.shield_outlined, color: Color(0xFFB3121B), size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text, style: const TextStyle(color: Color(0xFF7E0A0F), fontSize: 12.5, height: 1.35)),
          ),
        ],
      ),
    );
  }
}

/// The state of one complaint; the tabs use the plural.
String _statusText(ComplaintStatus s) => s == ComplaintStatus.closed ? trAs('Closed', 'one') : s.label;

Color _statusColor(ComplaintStatus s) => switch (s) {
      ComplaintStatus.open => OrgColors.brandRed,
      ComplaintStatus.inReview => OrgColors.warning,
      ComplaintStatus.closed => OrgColors.success,
    };

class _MyCard extends StatelessWidget {
  const _MyCard({required this.complaint});

  final Complaint complaint;

  @override
  Widget build(BuildContext context) {
    final c = complaint;
    return OrgCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              TextPill(text: _statusText(c.status), color: _statusColor(c.status)),
              const SizedBox(width: 8),
              Expanded(
                child: Text('${tr(c.subject.label)} · ${relativeDay(c.createdAt)}',
                    style: const TextStyle(color: OrgColors.muted, fontSize: 12)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(c.body, style: const TextStyle(color: OrgColors.text, fontSize: 14, height: 1.4)),
          if (c.reply.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFE8F5EC),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Reply from the district secretary',
                      style: TextStyle(color: OrgColors.success, fontWeight: FontWeight.w600, fontSize: 12)),
                  const SizedBox(height: 4),
                  Text(c.reply, style: const TextStyle(color: OrgColors.text, fontSize: 13, height: 1.4)),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _InboxCard extends StatefulWidget {
  const _InboxCard({required this.complaint, required this.name, required this.onChanged});

  final Complaint complaint;
  final String name;
  final VoidCallback onChanged;

  @override
  State<_InboxCard> createState() => _InboxCardState();
}

class _InboxCardState extends State<_InboxCard> {
  late final TextEditingController _reply = TextEditingController(text: widget.complaint.reply);
  bool _saving = false;

  @override
  void dispose() {
    _reply.dispose();
    super.dispose();
  }

  Future<void> _save(ComplaintStatus status) async {
    setState(() => _saving = true);
    try {
      await OrgApi.answerComplaint(widget.complaint.id, status, _reply.text.trim());
      if (!mounted) return;
      showOrgSnack(context, 'Saved. The member sees your reply.', kind: ToastKind.success);
      widget.onChanged();
    } on OrgApiError catch (e) {
      if (mounted) showOrgSnack(context, e.message, kind: ToastKind.error, title: 'Not saved');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.complaint;
    final repo = OrgRepository.instance;
    final branch = c.branchId != null && repo.hasUnit(c.branchId!) ? repo.unit(c.branchId!) : null;
    final where = branch == null ? '' : [branch.name, unitPathLabel(branch) ?? ''].where((x) => x.isNotEmpty).join(' · ');
    return OrgCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              TextPill(text: _statusText(c.status), color: _statusColor(c.status)),
              const SizedBox(width: 8),
              Expanded(
                child: Text('${tr(c.subject.label)} · ${relativeDay(c.createdAt)}',
                    style: const TextStyle(color: OrgColors.muted, fontSize: 12)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(widget.name, style: const TextStyle(fontWeight: FontWeight.w600, color: OrgColors.text)),
          if (where.isNotEmpty)
            Text(where, style: const TextStyle(color: OrgColors.muted, fontSize: 12)),
          const SizedBox(height: 8),
          Text(c.body, style: const TextStyle(color: OrgColors.text, fontSize: 14, height: 1.4)),
          const SizedBox(height: 12),
          TextField(
            controller: _reply,
            minLines: 2,
            maxLines: 5,
            textCapitalization: TextCapitalization.sentences,
            decoration: orgInput('Reply (the member sees it)', icon: Icons.reply_rounded),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              if (c.status != ComplaintStatus.inReview)
                Expanded(
                  child: OutlinedButton(
                    onPressed: _saving ? null : () => _save(ComplaintStatus.inReview),
                    style: orgOutlinedButton,
                    child: const Text('In review'),
                  ),
                ),
              if (c.status != ComplaintStatus.inReview && c.status != ComplaintStatus.closed)
                const SizedBox(width: 8),
              if (c.status != ComplaintStatus.closed)
                Expanded(
                  child: FilledButton(
                    onPressed: _saving ? null : () => _save(ComplaintStatus.closed),
                    style: orgFilledButton,
                    child: const Text('Close'),
                  ),
                ),
              if (c.status == ComplaintStatus.closed)
                Expanded(
                  child: FilledButton(
                    onPressed: _saving ? null : () => _save(ComplaintStatus.closed),
                    style: orgFilledButton,
                    child: const Text('Save reply'),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _NewComplaintScreen extends StatefulWidget {
  const _NewComplaintScreen();

  @override
  State<_NewComplaintScreen> createState() => _NewComplaintScreenState();
}

class _NewComplaintScreenState extends State<_NewComplaintScreen> {
  ComplaintSubject _subject = ComplaintSubject.organisation;
  final _body = TextEditingController();
  String? _error;
  bool _sending = false;

  @override
  void dispose() {
    _body.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_body.text.trim().length < 10) {
      setState(() => _error = 'Write the complaint (a few words at least).');
      return;
    }
    setState(() => _sending = true);
    try {
      await OrgApi.sendComplaint(_subject, _body.text.trim());
      if (!mounted) return;
      showOrgSnack(context, 'Sent to the district secretary.', kind: ToastKind.success);
      Navigator.of(context).pop(true);
    } on OrgApiError catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      showOrgSnack(context, e.message, kind: ToastKind.error, title: 'Not sent');
    }
  }

  @override
  Widget build(BuildContext context) {
    final district = myDistrict();
    final secretary = district == null ? null : OrgRepository.instance.secretaryOf(district.id);
    return Scaffold(
      backgroundColor: OrgColors.background,
      appBar: AppBar(
        backgroundColor: OrgColors.background,
        surfaceTintColor: Colors.transparent,
        title: const Text('New complaint', style: TextStyle(fontWeight: FontWeight.w600)),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: FilledButton.icon(
          onPressed: _sending ? null : _send,
          style: orgFilledButton,
          icon: const Icon(Icons.send_rounded),
          label: Text(_sending ? 'Sending…' : 'Send'),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          OrgCard(
            child: Row(
              children: [
                const Icon(Icons.account_balance_rounded, color: OrgColors.brandRed),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${tr('To')}: ${district == null ? tr('District secretary') : '${district.name} ${tr('secretary')}'}',
                        style: const TextStyle(fontWeight: FontWeight.w600, color: OrgColors.text),
                      ),
                      if (secretary != null)
                        Text(secretary.name, style: const TextStyle(color: OrgColors.muted, fontSize: 12.5)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          const _PrivacyNote(
            text: 'Branch, local and area secretaries cannot see this. Your name is shown only to the district secretary.',
          ),
          const SizedBox(height: 16),
          const Text('About', style: TextStyle(fontWeight: FontWeight.w600, color: OrgColors.text)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final s in ComplaintSubject.values)
                ChoiceChip(
                  label: Text(s.label),
                  selected: _subject == s,
                  onSelected: (_) => setState(() => _subject = s),
                  selectedColor: const Color(0xFFB3121B),
                  labelStyle: TextStyle(
                    color: _subject == s ? Colors.white : OrgColors.text,
                    fontWeight: FontWeight.w600,
                  ),
                  backgroundColor: Colors.white,
                  side: const BorderSide(color: OrgColors.line),
                  showCheckmark: false,
                ),
            ],
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _body,
            minLines: 6,
            maxLines: 14,
            maxLength: 4000,
            textCapitalization: TextCapitalization.sentences,
            decoration: orgInput('Complaint', hint: 'What happened? Where, and since when?')
                .copyWith(errorText: trn(_error)),
          ),
        ],
      ),
    );
  }
}
