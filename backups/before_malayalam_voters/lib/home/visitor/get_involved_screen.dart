import 'package:flutter/material.dart' hide Text;

import '../../organisation/org_ui.dart';
import '../login_screen.dart';
import '../public_pages.dart';
import 'commitments_carousel.dart';
import 'visitor_widgets.dart';
import '../../l10n/l10n.dart';

/// Join tab for visitors: report an issue to the local branch.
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
            subtitle: 'Tell your local branch about a problem in your area.',
            height: 250,
          ),
          const VisitorSectionTitle('What we stand for'),
          const CommitmentsCarousel(),
          const SizedBox(height: 4),
          const VisitorSectionTitle('Something wrong in your area?'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              children: [
                _PhotoActionCard(
                  image: 'assets/images/hero_rally_sunrise.jpg',
                  icon: Icons.report_problem_rounded,
                  title: 'Report an issue',
                  subtitle: 'Roads, water, ration — tell your branch',
                  cta: trAs('Report', 'tell'),
                  onTap: () => _push(context, const PublicIssueScreen()),
                ),
              ],
            ),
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
