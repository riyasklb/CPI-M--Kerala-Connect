import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../data/org_models.dart';
import '../data/org_repository.dart';
import '../data/org_session.dart';
import '../org_tiles.dart';
import '../org_ui.dart';
import '../utils/org_format.dart';
import '../widgets/org_visuals.dart';
import '../../home/visitor/visitor_widgets.dart';
import '../../l10n/l10n.dart';

/// Membership: apply to join, renew, and (for secretaries) review the
/// applications sent to the branches under them.
class MembershipScreen extends StatelessWidget {
  const MembershipScreen({super.key});

  void _open(BuildContext context, Widget page) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final session = OrgSession.instance;
    final top = MediaQuery.paddingOf(context).top;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: OrgColors.background,
        body: ListenableBuilder(
          listenable: Listenable.merge([repo, session]),
          builder: (context, _) {
            final pending = repo.pendingApplicationsWithin(session.unitId);
            return ListView(
              padding: EdgeInsets.only(bottom: 32 + MediaQuery.paddingOf(context).bottom),
              children: [
                Container(
                  decoration: const BoxDecoration(
                    gradient: OrgColors.header,
                    borderRadius: BorderRadius.vertical(bottom: Radius.circular(26)),
                  ),
                  padding: EdgeInsets.fromLTRB(4, top + 2, 20, 22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      IconButton(
                        tooltip: tr('Back'),
                        onPressed: () => Navigator.of(context).maybePop(),
                        icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
                      ),
                      const Padding(
                        padding: EdgeInsets.only(left: 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Membership',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 24,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            SizedBox(height: 4),
                            Text(
                              'Join the Party or renew your membership through '
                              'your local branch.',
                              style: TextStyle(color: Colors.white70, fontSize: 13, height: 1.35),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      FadeSlideIn(
                        index: 0,
                        child: _OptionCard(
                          icon: Icons.how_to_reg_rounded,
                          title: 'Apply for membership',
                          text: 'Send an application to the branch where you live or work.',
                          onTap: () => _open(
                            context,
                            const MembershipApplicationScreen(kind: ApplicationKind.join),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      FadeSlideIn(
                        index: 1,
                        child: _OptionCard(
                          icon: Icons.autorenew_rounded,
                          title: 'Renew membership',
                          text: 'Existing members: renew for this year with your membership number.',
                          onTap: () => _open(
                            context,
                            const MembershipApplicationScreen(kind: ApplicationKind.renew),
                          ),
                        ),
                      ),
                      if (session.isSecretary) ...[
                      const SizedBox(height: 10),
                      FadeSlideIn(
                        index: 2,
                        child: _OptionCard(
                          icon: Icons.fact_check_rounded,
                          title: 'Applications to review',
                          text: pending == 0
                              ? 'Nothing waiting in ${session.unit.name}.'
                              : '$pending waiting in the branches under ${session.unit.name}.',
                          badge: pending,
                          onTap: () => _open(context, const ApplicationsScreen()),
                        ),
                      ),
                      const SizedBox(height: 10),
                      FadeSlideIn(
                        index: 3,
                        child: Builder(builder: (context) {
                          final offers = OrgRepository.instance
                              .volunteersWithin(session.unitId)
                              .where((v) => !v.contacted)
                              .length;
                          return _OptionCard(
                            icon: Icons.volunteer_activism_rounded,
                            title: 'Volunteer offers',
                            text: offers == 0
                                ? 'No new volunteers in ${session.unit.name}.'
                                : '$offers new volunteer${offers == 1 ? '' : 's'} to call back.',
                            badge: offers,
                            onTap: () => _open(context, const VolunteerOffersScreen()),
                          );
                        }),
                      ),
                      const SizedBox(height: 10),
                      FadeSlideIn(
                        index: 4,
                        child: Builder(builder: (context) {
                          final open =
                              OrgRepository.instance.openIssuesWithin(session.unitId);
                          return _OptionCard(
                            icon: Icons.report_problem_rounded,
                            title: 'Issues from the public',
                            text: open == 0
                                ? 'No open issues in ${session.unit.name}.'
                                : '$open open issue${open == 1 ? '' : 's'} to follow up.',
                            badge: open,
                            onTap: () => _open(context, const PublicIssuesScreen()),
                          );
                        }),
                      ),
                      ],
                      const SizedBox(height: 24),
                      const OrgSectionTitle('How it works'),
                      const SizedBox(height: 10),
                      const OrgCard(
                        child: Column(
                          children: [
                            _Step(
                              number: 1,
                              title: 'Apply through a branch',
                              text: 'Choose the branch nearest to where you live or work.',
                            ),
                            _Step(
                              number: 2,
                              title: 'The branch reviews it',
                              text: 'The branch secretary contacts you and the branch decides.',
                            ),
                            _Step(
                              number: 3,
                              title: 'Candidate membership',
                              text: 'Approved applicants first become candidate members, '
                                  'then full members.',
                              last: true,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _OptionCard extends StatelessWidget {
  const _OptionCard({
    required this.icon,
    required this.title,
    required this.text,
    required this.onTap,
    this.badge = 0,
  });

  final IconData icon;
  final String title;
  final String text;
  final VoidCallback onTap;
  final int badge;

  @override
  Widget build(BuildContext context) {
    return OrgCard(
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: OrgColors.brandRed.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: OrgColors.brandRed),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: OrgColors.text,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  text,
                  style: const TextStyle(color: OrgColors.muted, fontSize: 12.5, height: 1.3),
                ),
              ],
            ),
          ),
          if (badge > 0)
            Container(
              margin: const EdgeInsets.only(left: 8),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: OrgColors.brandRed,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '$badge',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          const Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
        ],
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({
    required this.number,
    required this.title,
    required this.text,
    this.last = false,
  });

  final int number;
  final String title;
  final String text;
  final bool last;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: last ? 0 : 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 26,
            height: 26,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: OrgColors.brandRed,
            ),
            child: Text(
              '$number',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: OrgColors.text,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  text,
                  style: const TextStyle(color: OrgColors.muted, fontSize: 12.5, height: 1.35),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- the form

/// Application form for joining or renewing. Goes to the chosen branch.
class MembershipApplicationScreen extends StatefulWidget {
  const MembershipApplicationScreen({super.key, required this.kind});

  final ApplicationKind kind;

  @override
  State<MembershipApplicationScreen> createState() =>
      _MembershipApplicationScreenState();
}

class _MembershipApplicationScreenState extends State<MembershipApplicationScreen> {
  final _name = TextEditingController();
  final _age = TextEditingController();
  final _phone = TextEditingController();
  final _occupation = TextEditingController();
  final _locality = TextEditingController();
  final _recommended = TextEditingController();
  final _number = TextEditingController();
  String? _branchId;
  bool _acceptsProgramme = false;
  bool _consentsToShare = false;
  final Map<String, String> _errors = {};

  bool get _isJoin => widget.kind == ApplicationKind.join;

  @override
  void dispose() {
    for (final c in [_name, _age, _phone, _occupation, _locality, _recommended, _number]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickBranch() async {
    final picked = await showOrgSheet<String>(context, const BranchPicker());
    if (picked != null) {
      setState(() {
        _branchId = picked;
        _errors.remove('branch');
      });
    }
  }

  void _submit() {
    final errors = <String, String>{};
    final age = int.tryParse(_age.text.trim());
    final digits = _phone.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (_name.text.trim().isEmpty) errors['name'] = 'Enter your full name';
    if (age == null) {
      errors['age'] = 'Enter your age';
    } else if (age < 18) {
      errors['age'] = 'You must be 18 or older';
    }
    if (digits.length < 10) errors['phone'] = 'Enter a 10-digit mobile number';
    if (_locality.text.trim().isEmpty) errors['locality'] = 'Enter your locality or ward';
    if (_branchId == null) errors['branch'] = 'Choose a branch';
    if (!_isJoin && _number.text.trim().isEmpty) {
      errors['number'] = 'Enter your membership number';
    }
    if (_isJoin && !_acceptsProgramme) {
      errors['programme'] = 'Please confirm to continue';
    }
    if (!_consentsToShare) errors['consent'] = 'Please confirm to continue';
    setState(() {
      _errors
        ..clear()
        ..addAll(errors);
    });
    if (errors.isNotEmpty) {
      showOrgSnack(context, 'Please complete the highlighted fields.');
      return;
    }
    final application = OrgRepository.instance.submitApplication(
      kind: widget.kind,
      name: _name.text.trim(),
      age: age!,
      phone: _phone.text.trim(),
      occupation: _occupation.text.trim(),
      locality: _locality.text.trim(),
      branchId: _branchId!,
      recommendedBy: _recommended.text.trim(),
      membershipNumber: _number.text.trim(),
    );
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(builder: (_) => _SubmittedScreen(application: application)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final branchId = _branchId;
    final branch = branchId == null ? null : repo.unit(branchId);
    final branchPath = branch == null ? null : unitPathLabel(branch);
    return Scaffold(
      backgroundColor: OrgColors.background,
      appBar: AppBar(
        backgroundColor: OrgColors.background,
        surfaceTintColor: Colors.transparent,
        title: Text(
          _isJoin ? 'Apply for membership' : 'Renew membership',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          const _FormSection('Your details'),
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            decoration: orgInput('Full name', icon: Icons.person_outline_rounded)
                .copyWith(errorText: trn(_errors['name'])),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 110,
                child: TextField(
                  controller: _age,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: orgInput('Age').copyWith(errorText: trn(_errors['age'])),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  decoration: orgInput('Mobile number', icon: Icons.phone_outlined)
                      .copyWith(errorText: trn(_errors['phone'])),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _occupation,
            textCapitalization: TextCapitalization.sentences,
            decoration: orgInput('Occupation', icon: Icons.work_outline_rounded),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _locality,
            textCapitalization: TextCapitalization.words,
            decoration: orgInput('Locality / ward', icon: Icons.place_outlined)
                .copyWith(errorText: trn(_errors['locality'])),
          ),
          const SizedBox(height: 18),
          const _FormSection('Branch'),
          InkWell(
            onTap: _pickBranch,
            borderRadius: BorderRadius.circular(14),
            child: InputDecorator(
              decoration: orgInput('Branch', icon: Icons.home_work_outlined).copyWith(
                errorText: trn(_errors['branch']),
                suffixIcon: const Icon(Icons.arrow_drop_down_rounded),
              ),
              child: Text(
                branch == null
                    ? 'Choose the branch near you'
                    : branchPath == null
                        ? branch.name
                        : '${branch.name} · $branchPath',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14.5,
                  color: branch == null ? OrgColors.muted : OrgColors.text,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (_isJoin)
            TextField(
              controller: _recommended,
              textCapitalization: TextCapitalization.words,
              decoration: orgInput(
                'Recommended by (optional)',
                hint: 'Party members who know you',
                icon: Icons.group_outlined,
              ),
            )
          else
            TextField(
              controller: _number,
              textCapitalization: TextCapitalization.characters,
              decoration: orgInput('Membership number', icon: Icons.badge_outlined)
                  .copyWith(errorText: trn(_errors['number'])),
            ),
          const SizedBox(height: 18),
          if (_isJoin)
            _CheckRow(
              value: _acceptsProgramme,
              error: _errors['programme'],
              text: 'I accept the Party Programme and Constitution and will work '
                  'in a Party unit.',
              onChanged: (v) => setState(() {
                _acceptsProgramme = v;
                _errors.remove('programme');
              }),
            ),
          _CheckRow(
            value: _consentsToShare,
            error: _errors['consent'],
            text: 'I agree that my details are shared with the branch and the '
                'committees above it, only to process this application.',
            onChanged: (v) => setState(() {
              _consentsToShare = v;
              _errors.remove('consent');
            }),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: FilledButton.icon(
          onPressed: _submit,
          style: orgFilledButton,
          icon: const Icon(Icons.send_rounded),
          label: Text(_isJoin ? 'Send application' : 'Send renewal'),
        ),
      ),
    );
  }
}

class _FormSection extends StatelessWidget {
  const _FormSection(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(
        tr(title).toUpperCase(),
        style: const TextStyle(
          color: OrgColors.muted,
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.8,
        ),
      ),
    );
  }
}

class _CheckRow extends StatelessWidget {
  const _CheckRow({
    required this.value,
    required this.text,
    required this.onChanged,
    this.error,
  });

  final bool value;
  final String text;
  final String? error;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => onChanged(!value),
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Checkbox(
              value: value,
              activeColor: OrgColors.brandRed,
              side: BorderSide(
                color: error != null ? OrgColors.brandRed : OrgColors.muted,
                width: 1.5,
              ),
              onChanged: (v) => onChanged(v ?? false),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  text,
                  style: TextStyle(
                    color: error != null ? OrgColors.brandRed : OrgColors.text,
                    fontSize: 13,
                    height: 1.35,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Opens the branch list; returns the chosen branch id.
Future<String?> showBranchPicker(BuildContext context) =>
    showOrgSheet<String>(context, const BranchPicker());

/// Searchable list of every branch.
class BranchPicker extends StatefulWidget {
  const BranchPicker();

  @override
  State<BranchPicker> createState() => _BranchPickerState();
}

class _BranchPickerState extends State<BranchPicker> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final branches = OrgRepository.instance.unitsAt(OrgLevel.branch).where((b) {
      final q = _query.trim().toLowerCase();
      if (q.isEmpty) return true;
      final path = unitPathLabel(b) ?? '';
      return b.name.toLowerCase().contains(q) || path.toLowerCase().contains(q);
    }).toList();
    return OrgSheet(
      title: 'Choose a branch',
      subtitle: 'Search by branch, local committee or area',
      children: [
        TextField(
          onChanged: (v) => setState(() => _query = v),
          decoration: orgInput('Search', icon: Icons.search_rounded),
        ),
        const SizedBox(height: 10),
        if (branches.isEmpty)
          const EmptyHint(icon: Icons.search_off_rounded, message: 'No branch found.')
        else
          for (final b in branches)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(b.level.icon, color: b.level.color),
              title: Text(b.name, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text(unitPathLabel(b) ?? ''),
              onTap: () => Navigator.of(context).pop(b.id),
            ),
      ],
    );
  }
}

class _SubmittedScreen extends StatelessWidget {
  const _SubmittedScreen({required this.application});

  final MembershipApplication application;

  @override
  Widget build(BuildContext context) {
    final branch = OrgRepository.instance.unit(application.branchId);
    return Scaffold(
      backgroundColor: OrgColors.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                width: 84,
                height: 84,
                alignment: Alignment.center,
                margin: const EdgeInsets.only(bottom: 18),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: OrgColors.success.withValues(alpha: 0.12),
                ),
                child: const Icon(Icons.check_rounded, color: OrgColors.success, size: 44),
              ),
              Text(
                application.kind == ApplicationKind.join
                    ? 'Application sent'
                    : 'Renewal sent',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: OrgColors.text,
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'It has gone to ${branch.name}. The branch secretary will '
                'contact you on ${application.phone}.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: OrgColors.muted, fontSize: 14, height: 1.4),
              ),
              const SizedBox(height: 28),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                style: orgFilledButton,
                child: const Text('OK'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ----------------------------------------------------------- review inbox

/// Applications sent to branches in the signed-in committee's area.
class ApplicationsScreen extends StatefulWidget {
  const ApplicationsScreen({super.key});

  @override
  State<ApplicationsScreen> createState() => _ApplicationsScreenState();
}

class _ApplicationsScreenState extends State<ApplicationsScreen> {
  int _tab = 0;

  Future<void> _decide(MembershipApplication a, ApplicationStatus status) async {
    final approve = status == ApplicationStatus.approved;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: OrgColors.background,
        title: Text(approve ? 'Approve ${a.name}?' : 'Decline ${a.name}?'),
        content: Text(
          approve
              ? a.kind == ApplicationKind.join
                  ? 'They will be added as a candidate member of the branch.'
                  : 'Their membership will be renewed for this year.'
              : 'The application will be marked as not approved.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: approve ? OrgColors.success : OrgColors.brandRed,
            ),
            child: Text(approve ? 'Approve' : 'Decline'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    OrgRepository.instance.decideApplication(a.id, status);
    showOrgSnack(
      context,
      approve ? '${a.name} approved.' : '${a.name} marked as not approved.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final session = OrgSession.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([repo, session]),
      builder: (context, _) {
        final all = repo.applicationsWithin(session.unitId);
        final pending = all.where((a) => a.isPending).toList();
        final decided = all.where((a) => !a.isPending).toList();
        final shown = _tab == 0 ? pending : decided;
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
                  'Membership applications',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
                ),
                Text(
                  session.unit.name,
                  style: const TextStyle(color: OrgColors.muted, fontSize: 12.5),
                ),
              ],
            ),
          ),
          body: ListView(
            padding: EdgeInsets.fromLTRB(16, 4, 16, 32 + MediaQuery.paddingOf(context).bottom),
            children: [
              PillToggle(
                labels: ['To review ${pending.length}', 'Decided ${decided.length}'],
                index: _tab,
                onChanged: (i) => setState(() => _tab = i),
              ),
              const SizedBox(height: 14),
              if (shown.isEmpty)
                EmptyHint(
                  icon: Icons.inbox_rounded,
                  message: _tab == 0
                      ? 'No applications waiting in ${session.unit.name}.'
                      : 'No decisions yet.',
                )
              else
                for (final a in shown)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _ApplicationCard(
                      application: a,
                      onApprove: () => _decide(a, ApplicationStatus.approved),
                      onDecline: () => _decide(a, ApplicationStatus.declined),
                    ),
                  ),
            ],
          ),
        );
      },
    );
  }
}

class _ApplicationCard extends StatelessWidget {
  const _ApplicationCard({
    required this.application,
    required this.onApprove,
    required this.onDecline,
  });

  final MembershipApplication application;
  final VoidCallback onApprove;
  final VoidCallback onDecline;

  @override
  Widget build(BuildContext context) {
    final a = application;
    final branch = OrgRepository.instance.unit(a.branchId);
    final statusColor = switch (a.status) {
      ApplicationStatus.pending => OrgColors.warning,
      ApplicationStatus.approved => OrgColors.success,
      ApplicationStatus.declined => OrgColors.brandRed,
    };
    return OrgCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  a.name,
                  style: const TextStyle(
                    color: OrgColors.text,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              TextPill(text: a.kind.label, color: OrgColors.info),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            [
              '${a.age} yrs',
              if (a.occupation.isNotEmpty) a.occupation,
              a.locality,
            ].join(' · '),
            style: const TextStyle(color: OrgColors.muted, fontSize: 12.5),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            children: [
              MetaText(icon: Icons.home_work_outlined, text: branch.name),
              MetaText(icon: Icons.phone_outlined, text: a.phone),
              MetaText(
                icon: Icons.schedule_rounded,
                text: 'Sent ${relativeDay(a.submittedAt).toLowerCase()}',
              ),
              if (a.recommendedBy.isNotEmpty)
                MetaText(icon: Icons.group_outlined, text: 'Recommended: ${a.recommendedBy}'),
              if (a.membershipNumber.isNotEmpty)
                MetaText(icon: Icons.badge_outlined, text: 'No. ${a.membershipNumber}'),
            ],
          ),
          const SizedBox(height: 12),
          if (a.isPending)
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: onDecline,
                    style: orgOutlinedButton.copyWith(
                      minimumSize: const WidgetStatePropertyAll(Size.fromHeight(42)),
                    ),
                    child: const Text('Decline'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: onApprove,
                    style: orgFilledButton.copyWith(
                      backgroundColor: const WidgetStatePropertyAll(OrgColors.success),
                      minimumSize: const WidgetStatePropertyAll(Size.fromHeight(42)),
                    ),
                    icon: const Icon(Icons.check_rounded, size: 18),
                    label: const Text('Approve'),
                  ),
                ),
              ],
            )
          else
            Align(
              alignment: Alignment.centerLeft,
              child: TextPill(text: a.status.label, color: statusColor),
            ),
        ],
      ),
    );
  }
}


/// Volunteer offers sent from the public "Get involved" page to branches
/// under the signed-in secretary.
class VolunteerOffersScreen extends StatelessWidget {
  const VolunteerOffersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final session = OrgSession.instance;
    return Scaffold(
      backgroundColor: OrgColors.background,
      appBar: AppBar(
        backgroundColor: OrgColors.background,
        surfaceTintColor: Colors.transparent,
        title: const Text('Volunteer offers', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: ListenableBuilder(
        listenable: repo,
        builder: (context, _) {
          final offers = repo.volunteersWithin(session.unitId);
          if (offers.isEmpty) {
            return const EmptyHint(
              icon: Icons.volunteer_activism_outlined,
              message: 'No volunteer offers yet. They appear here when someone '
                  'signs up from the app.',
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            itemCount: offers.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (context, i) {
              final v = offers[i];
              return OrgCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 20,
                          backgroundColor: OrgColors.brandRed.withValues(alpha: 0.12),
                          child: Text(
                            v.name.isEmpty ? '?' : v.name[0].toUpperCase(),
                            style: const TextStyle(
                              color: OrgColors.brandRed,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(v.name,
                                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                              Text(
                                '${v.age} · ${repo.unit(v.branchId).name} · ${relativeDay(v.submittedAt)}',
                                style: const TextStyle(color: OrgColors.muted, fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                        if (v.contacted)
                          const TextPill(text: 'Contacted', color: OrgColors.success),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final s in v.skills) TextPill(text: s, color: OrgColors.brandRed),
                        TextPill(text: v.availability, color: OrgColors.info),
                      ],
                    ),
                    if (v.note.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(v.note, style: const TextStyle(fontSize: 13)),
                    ],
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => openLink(context, 'tel:${v.phone}'),
                            style: orgOutlinedButton,
                            icon: const Icon(Icons.call_rounded, size: 18),
                            label: Text(v.phone),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: FilledButton(
                            onPressed: () =>
                                repo.markVolunteerContacted(v.id, contacted: !v.contacted),
                            style: orgFilledButton,
                            child: Text(v.contacted ? 'Undo' : 'Mark contacted'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}


/// Issues people reported from "Report an issue", for the branches under
/// the signed-in secretary.
class PublicIssuesScreen extends StatelessWidget {
  const PublicIssuesScreen({super.key});

  static Color _colour(IssueStatus s) => switch (s) {
        IssueStatus.received => OrgColors.brandRed,
        IssueStatus.inProgress => OrgColors.warning,
        IssueStatus.resolved => OrgColors.success,
      };

  @override
  Widget build(BuildContext context) {
    final repo = OrgRepository.instance;
    final session = OrgSession.instance;
    return Scaffold(
      backgroundColor: OrgColors.background,
      appBar: AppBar(
        backgroundColor: OrgColors.background,
        surfaceTintColor: Colors.transparent,
        title: const Text('Issues from the public', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: ListenableBuilder(
        listenable: repo,
        builder: (context, _) {
          final issues = repo.issuesWithin(session.unitId);
          if (issues.isEmpty) {
            return const EmptyHint(
              icon: Icons.report_problem_outlined,
              message: 'No issues reported yet. They appear here when someone '
                  'uses "Report an issue" in the app.',
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            itemCount: issues.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (context, i) {
              final issue = issues[i];
              return OrgCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(issue.name,
                                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                              Text(
                                '${repo.unit(issue.branchId).name} · ${relativeDay(issue.submittedAt)}',
                                style: const TextStyle(color: OrgColors.muted, fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                        TextPill(text: issue.status.label, color: _colour(issue.status)),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(issue.description, style: const TextStyle(fontSize: 13.5, height: 1.4)),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => openLink(context, 'tel:${issue.phone}'),
                            style: orgOutlinedButton,
                            icon: const Icon(Icons.call_rounded, size: 18),
                            label: Text(issue.phone),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: FilledButton(
                            onPressed: () => repo.advanceIssue(issue.id),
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
                ),
              );
            },
          );
        },
      ),
    );
  }
}
