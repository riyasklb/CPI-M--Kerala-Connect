import 'package:flutter/material.dart' hide Text;

import '../../organisation/org_ui.dart';
import '../../organisation/utils/org_format.dart';
import 'visitor_widgets.dart';
import '../../l10n/l10n.dart';

// Official portals. The app only links to them; it does not submit forms.
const String _eciVoters = 'https://voters.eci.gov.in/';
const String _eciSearch = 'https://electoralsearch.eci.gov.in/';
const String _keralaCeo = 'https://ceo.kerala.gov.in/';
const String _keralaSec = 'https://www.sec.kerala.gov.in/';

/// Voter tab for visitors: eligibility check, roll search and the official
/// Election Commission services. Information only and nonpartisan.
class VoterHelpScreen extends StatelessWidget {
  const VoterHelpScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return ColoredBox(
      color: OrgColors.background,
      child: ListView(
        padding: EdgeInsets.only(bottom: 110 + bottom),
        children: [
          const VisitorHeader(
            icon: Icons.how_to_vote_rounded,
            eyebrow: 'Voter help',
            title: 'Every vote counts.\nMake sure yours does.',
            subtitle: 'Check your name, register or fix your details using the '
                'Election Commission’s official services.',
            height: 250,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: _SearchRollCard(onTap: () => openLink(context, _eciSearch)),
          ),
          const VisitorSectionTitle('Can I register?'),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: _EligibilityChecker(),
          ),
          const VisitorSectionTitle('What do you need to do?'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 1.18,
              children: [
                _ServiceTile(
                  icon: Icons.person_add_alt_1_rounded,
                  title: 'New voter',
                  form: 'Form 6',
                  detail: 'First time on the roll',
                  onTap: () => openLink(context, _eciVoters),
                ),
                _ServiceTile(
                  icon: Icons.edit_location_alt_rounded,
                  title: 'Moved or need a correction',
                  form: 'Form 8',
                  detail: 'Address, name, photo, replacement card',
                  onTap: () => openLink(context, _eciVoters),
                ),
                _ServiceTile(
                  icon: Icons.download_rounded,
                  title: 'Download e-EPIC',
                  form: 'Digital voter ID',
                  detail: 'Save your card as a PDF',
                  onTap: () => openLink(context, _eciVoters),
                ),
                _ServiceTile(
                  icon: Icons.flight_takeoff_rounded,
                  title: 'Living abroad',
                  form: 'Form 6A',
                  detail: 'Overseas Indian voters',
                  onTap: () => openLink(context, _eciVoters),
                ),
                _ServiceTile(
                  icon: Icons.fingerprint_rounded,
                  title: 'Add Aadhaar',
                  form: 'Form 6B',
                  detail: 'For existing voters',
                  onTap: () => openLink(context, _eciVoters),
                ),
                _ServiceTile(
                  icon: Icons.person_remove_alt_1_rounded,
                  title: 'Remove a name',
                  form: 'Form 7',
                  detail: 'Death, shifted out or an objection',
                  onTap: () => openLink(context, _eciVoters),
                ),
              ],
            ),
          ),
          const VisitorSectionTitle('Panchayat & municipality elections'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: OrgCard(
              onTap: () => openLink(context, _keralaSec),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _RoundIcon(Icons.account_balance_rounded, color: OrgColors.warning),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'A separate voter list',
                          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'Local body elections in Kerala use a roll kept by the '
                          'State Election Commission. Check and register for it '
                          'separately at sec.kerala.gov.in.',
                          style: TextStyle(color: OrgColors.muted, fontSize: 12.5, height: 1.4),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.open_in_new_rounded, size: 18, color: OrgColors.muted),
                ],
              ),
            ),
          ),
          const VisitorSectionTitle('Need help?'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              children: [
                _HelpRow(
                  icon: Icons.call_rounded,
                  color: OrgColors.success,
                  title: 'Call 1950',
                  subtitle: 'National voter helpline of the Election Commission',
                  onTap: () => openLink(context, 'tel:1950'),
                ),
                const SizedBox(height: 10),
                _HelpRow(
                  icon: Icons.support_agent_rounded,
                  color: OrgColors.info,
                  title: 'Talk to your BLO',
                  subtitle: 'Book a call with your Booth Level Officer on the voters portal',
                  onTap: () => openLink(context, _eciVoters),
                ),
                const SizedBox(height: 10),
                _HelpRow(
                  icon: Icons.phone_iphone_rounded,
                  color: OrgColors.brandRed,
                  title: 'Voter Helpline app',
                  subtitle: 'The Election Commission’s official app — search the app store',
                  onTap: () => showOrgSnack(
                    context,
                    'Search “Voter Helpline” in the Play Store or App Store.',
                  ),
                ),
                const SizedBox(height: 10),
                _HelpRow(
                  icon: Icons.language_rounded,
                  color: OrgColors.deepRed,
                  title: 'Chief Electoral Officer, Kerala',
                  subtitle: 'Schedules, roll revisions and notices for Kerala',
                  onTap: () => openLink(context, _keralaCeo),
                ),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(24, 18, 24, 0),
            child: Text(
              'For information only. Applications are made on the official '
              'Election Commission portals; the party does not collect or '
              'submit them.',
              textAlign: TextAlign.center,
              style: TextStyle(color: OrgColors.muted, fontSize: 11.5, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}

class _SearchRollCard extends StatelessWidget {
  const _SearchRollCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: OrgColors.line),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF7A1010).withValues(alpha: 0.08),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Is your name on the voter list?',
              style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            const Text(
              'Search by your details, EPIC number or mobile.',
              style: TextStyle(color: OrgColors.muted, fontSize: 12.5),
            ),
            const SizedBox(height: 12),
            Container(
              height: 48,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                gradient: OrgColors.header,
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Row(
                children: [
                  Icon(Icons.search_rounded, color: Colors.white),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Search the electoral roll',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 14.5,
                      ),
                    ),
                  ),
                  Icon(Icons.open_in_new_rounded, color: Colors.white, size: 18),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Works out from a date of birth whether someone can register now,
/// apply in advance (17+), or when they can start.
class _EligibilityChecker extends StatefulWidget {
  const _EligibilityChecker();

  @override
  State<_EligibilityChecker> createState() => _EligibilityCheckerState();
}

class _EligibilityCheckerState extends State<_EligibilityChecker> {
  DateTime? _dob;

  Future<void> _pick() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _dob ?? DateTime(now.year - 18, now.month, now.day),
      firstDate: DateTime(now.year - 110),
      lastDate: now,
      helpText: tr('Your date of birth'),
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: Theme.of(context).colorScheme.copyWith(primary: OrgColors.brandRed),
        ),
        child: child!,
      ),
    );
    if (picked != null) setState(() => _dob = picked);
  }

  /// The first of 1 Jan, 1 Apr, 1 Jul or 1 Oct on or after [d].
  static DateTime _nextQualifyingDate(DateTime d) {
    for (final m in [1, 4, 7, 10]) {
      final q = DateTime(d.year, m, 1);
      if (!q.isBefore(d)) return q;
    }
    return DateTime(d.year + 1, 1, 1);
  }

  ({IconData icon, Color color, String title, String body}) _result(DateTime dob) {
    final today = dateOnly(DateTime.now());
    final turns18 = DateTime(dob.year + 18, dob.month, dob.day);
    final turns17 = DateTime(dob.year + 17, dob.month, dob.day);
    if (!turns18.isAfter(today)) {
      return (
        icon: Icons.check_circle_rounded,
        color: OrgColors.success,
        title: 'You can register now',
        body: 'You are 18 or older. If your name is not on the roll yet, '
            'apply with Form 6.',
      );
    }
    final qualifying = formatDate(_nextQualifyingDate(turns18));
    if (!turns17.isAfter(today)) {
      return (
        icon: Icons.schedule_rounded,
        color: OrgColors.info,
        title: 'You can apply in advance',
        body: 'You’re 17+. Apply now with Form 6 — your name can be added '
            'from the $qualifying qualifying date.',
      );
    }
    return (
      icon: Icons.hourglass_bottom_rounded,
      color: OrgColors.warning,
      title: 'Not yet',
      body: 'You can apply in advance from ${formatDate(turns17)} (your 17th '
          'birthday), and be added from the $qualifying qualifying date.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final dob = _dob;
    final r = dob == null ? null : _result(dob);
    return OrgCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Indian citizens can register from 18. There are four qualifying '
            'dates a year — 1 Jan, 1 Apr, 1 Jul and 1 Oct — and you can apply '
            'in advance from 17.',
            style: TextStyle(color: OrgColors.muted, fontSize: 12.5, height: 1.4),
          ),
          const SizedBox(height: 12),
          PickerField(
            icon: Icons.cake_outlined,
            label: 'Date of birth',
            value: dob == null ? 'Choose your date of birth' : formatDate(dob),
            onTap: _pick,
          ),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: r == null
                ? const SizedBox(height: 0)
                : Container(
                    key: ValueKey(dob),
                    margin: const EdgeInsets.only(top: 12),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: r.color.withValues(alpha: 0.09),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: r.color.withValues(alpha: 0.3)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(r.icon, color: r.color),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                r.title,
                                style: TextStyle(
                                  color: r.color,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 14.5,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                r.body,
                                style: const TextStyle(fontSize: 13, height: 1.4),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _ServiceTile extends StatelessWidget {
  const _ServiceTile({
    required this.icon,
    required this.title,
    required this.form,
    required this.detail,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String form;
  final String detail;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: OrgColors.line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _RoundIcon(icon, color: OrgColors.brandRed, size: 36),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: OrgColors.background,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      form,
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: OrgColors.deepRed,
                      ),
                    ),
                  ),
                ],
              ),
              const Spacer(),
              Text(
                title,
                maxLines: 2,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 13.5,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                detail,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: OrgColors.muted, fontSize: 11.5, height: 1.25),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HelpRow extends StatelessWidget {
  const _HelpRow({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return OrgCard(
      onTap: onTap,
      child: Row(
        children: [
          _RoundIcon(icon, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(color: OrgColors.muted, fontSize: 12.5),
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
        ],
      ),
    );
  }
}

class _RoundIcon extends StatelessWidget {
  const _RoundIcon(this.icon, {required this.color, this.size = 42});

  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color.withValues(alpha: 0.11),
      ),
      child: Icon(icon, color: color, size: size * 0.5),
    );
  }
}
