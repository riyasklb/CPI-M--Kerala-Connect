import 'package:flutter/material.dart' hide Text;

import '../../organisation/data/org_models.dart';
import '../../organisation/org_ui.dart';
import '../../organisation/screens/membership_screen.dart';
import '../donate_screen.dart';
import '../login_screen.dart';
import '../public_pages.dart';
import 'commitments_carousel.dart';
import 'visitor_widgets.dart';
import 'volunteer_screen.dart';
import '../../l10n/l10n.dart';

/// Join tab for visitors: become a member, volunteer, donate or report an
/// issue, each as a large photo card.
class GetInvolvedScreen extends StatelessWidget {
  const GetInvolvedScreen({super.key});

  void _push(BuildContext context, Widget page) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return ColoredBox(
      color: OrgColors.background,
      child: ListView(
        padding: EdgeInsets.only(bottom: 110 + bottom),
        children: [
          const VisitorHeader(
            image: 'assets/images/join_header.jpg',
            eyebrow: 'Get involved',
            title: 'Be part of the\nmovement',
            subtitle: 'Join the party, give your time in your area, or support '
                'our work.',
            height: 250,
          ),
          const VisitorSectionTitle('What we stand for'),
          const CommitmentsCarousel(),
          const SizedBox(height: 4),
          const VisitorSectionTitle('Choose how you’d like to help'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              children: [
                _PhotoActionCard(
                  image: 'assets/images/login_crowd.jpg',
                  icon: Icons.badge_rounded,
                  title: 'Become a member',
                  subtitle: 'Apply online. Your local branch will contact you.',
                  cta: 'Apply now',
                  onTap: () => _push(
                    context,
                    const MembershipApplicationScreen(kind: ApplicationKind.join),
                  ),
                ),
                const SizedBox(height: 12),
                _PhotoActionCard(
                  image: 'assets/images/hero_rally_sunrise.jpg',
                  icon: Icons.volunteer_activism_rounded,
                  title: 'Volunteer',
                  subtitle: 'Relief work, blood camps, campaigns — give an '
                      'hour or a weekend.',
                  cta: 'Sign up',
                  onTap: () => _push(context, const VolunteerScreen()),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _TileAction(
                        icon: Icons.favorite_rounded,
                        title: 'Donate',
                        subtitle: 'Party, relief or election fund',
                        dark: true,
                        onTap: () => _push(context, const DonateScreen()),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _TileAction(
                        icon: Icons.report_problem_rounded,
                        title: 'Report an issue',
                        subtitle: 'Roads, water, ration — tell your branch',
                        onTap: () => _push(context, const PublicIssueScreen()),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const VisitorSectionTitle('What happens after you apply'),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: _Timeline(steps: [
              (Icons.edit_note_rounded, 'You apply', 'Fill a short form with your branch and contact.'),
              (Icons.phone_in_talk_rounded, 'Your branch calls you', 'The branch secretary gets in touch.'),
              (Icons.groups_rounded, 'Meet the branch', 'Attend a branch meeting in your area.'),
              (Icons.verified_rounded, 'Decision', 'The branch shares its decision with you.'),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
            child: OrgCard(
              onTap: () => _push(context, const LoginScreen()),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: OrgColors.brandRed.withValues(alpha: 0.1),
                    ),
                    child: const Icon(Icons.login_rounded, color: OrgColors.brandRed),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Already a member?',
                          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Log in with your registered mobile number.',
                          style: TextStyle(color: OrgColors.muted, fontSize: 12.5),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PhotoActionCard extends StatelessWidget {
  const _PhotoActionCard({
    required this.image,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.cta,
    required this.onTap,
  });

  final String image;
  final IconData icon;
  final String title;
  final String subtitle;
  final String cta;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 156,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF7A1010).withValues(alpha: 0.2),
              blurRadius: 18,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset(image, fit: BoxFit.cover),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  stops: const [0, 0.55, 1],
                  colors: [
                    const Color(0xFF6E0303).withValues(alpha: 0.96),
                    const Color(0xFF8E0606).withValues(alpha: 0.72),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white.withValues(alpha: 0.18),
                    ),
                    child: Icon(icon, color: Colors.white, size: 21),
                  ),
                  const Spacer(),
                  Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 3),
                  SizedBox(
                    width: 230,
                    child: Text(
                      subtitle,
                      maxLines: 2,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.88),
                        fontSize: 12.5,
                        height: 1.3,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Positioned(
              right: 14,
              bottom: 14,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      cta,
                      style: const TextStyle(
                        color: OrgColors.brandRed,
                        fontWeight: FontWeight.w800,
                        fontSize: 12.5,
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(Icons.arrow_forward_rounded,
                        size: 15, color: OrgColors.brandRed),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TileAction extends StatelessWidget {
  const _TileAction({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.dark = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final fg = dark ? Colors.white : OrgColors.text;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 140,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          gradient: dark ? OrgColors.header : null,
          color: dark ? null : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: dark ? null : Border.all(color: OrgColors.line),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF7A1010).withValues(alpha: dark ? 0.25 : 0.06),
              blurRadius: 14,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: dark
                    ? Colors.white.withValues(alpha: 0.18)
                    : OrgColors.brandRed.withValues(alpha: 0.1),
              ),
              child: Icon(icon, size: 20, color: dark ? Colors.white : OrgColors.brandRed),
            ),
            const Spacer(),
            Text(
              title,
              style: TextStyle(color: fg, fontWeight: FontWeight.w800, fontSize: 16),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              maxLines: 2,
              style: TextStyle(
                color: dark ? Colors.white.withValues(alpha: 0.82) : OrgColors.muted,
                fontSize: 12,
                height: 1.3,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Timeline extends StatelessWidget {
  const _Timeline({required this.steps});

  final List<(IconData, String, String)> steps;

  @override
  Widget build(BuildContext context) {
    return OrgCard(
      child: Column(
        children: [
          for (var i = 0; i < steps.length; i++)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: 36,
                    child: Column(
                      children: [
                        Container(
                          width: 32,
                          height: 32,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: OrgColors.header,
                          ),
                          child: Icon(steps[i].$1, size: 17, color: Colors.white),
                        ),
                        if (i < steps.length - 1)
                          Expanded(
                            child: Container(
                              width: 2,
                              margin: const EdgeInsets.symmetric(vertical: 2),
                              color: OrgColors.line,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(top: 5, bottom: i < steps.length - 1 ? 16 : 0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            steps[i].$2,
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            steps[i].$3,
                            style: const TextStyle(color: OrgColors.muted, fontSize: 12.5),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
