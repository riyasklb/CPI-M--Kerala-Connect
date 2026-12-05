import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../organisation/data/org_repository.dart';
import '../organisation/org_tiles.dart';
import '../organisation/org_ui.dart';
import '../organisation/screens/membership_screen.dart';
import '../organisation/utils/org_format.dart';
import 'home_pages.dart';
import '../l10n/l10n.dart';

// ------------------------------------------------------------------ data

class NewsItem {
  const NewsItem({
    required this.tag,
    required this.title,
    required this.meta,
    required this.imageAsset,
  });

  final String tag;
  final String title;
  final String meta;
  final String imageAsset;
}

/// Sample news shown on Home. Replace with the party's news feed.
const List<NewsItem> sampleNews = [
  NewsItem(
    tag: 'Party News',
    title: 'People’s welfare remains our commitment: CPI(M)',
    meta: 'Jul 28, 2025 • 5 min read',
    imageAsset: 'assets/images/news_cm_speaker.jpg',
  ),
  NewsItem(
    tag: 'State Committee',
    title: 'Public outreach campaign expands across all 14 districts',
    meta: 'Jul 26, 2025 • 4 min read',
    imageAsset: 'assets/images/leaders_rally.jpg',
  ),
  NewsItem(
    tag: 'Statement',
    title: 'Strengthening local self-governance and cooperative sector',
    meta: 'Jul 24, 2025 • 3 min read',
    imageAsset: 'assets/images/grassroots_flag.jpg',
  ),
];

/// A programme open to the public (unlike committee meetings).
class PublicEvent {
  const PublicEvent({
    required this.id,
    required this.title,
    required this.startsAt,
    required this.venue,
    required this.organiser,
    required this.about,
  });

  final String id;
  final String title;
  final DateTime startsAt;
  final String venue;
  final String organiser;
  final String about;
}

/// Sample public programmes, a few days apart from today.
List<PublicEvent> samplePublicEvents() {
  final t = DateTime.now();
  DateTime day(int offset, int hour, [int minute = 0]) =>
      DateTime(t.year, t.month, t.day + offset, hour, minute);
  return [
    PublicEvent(
      id: 'pe-1',
      title: 'Public meeting on local development',
      startsAt: day(2, 17),
      venue: 'Town Hall, Ernakulam',
      organiser: 'Ernakulam District Committee',
      about: 'An open meeting on local body development plans. Everyone is '
          'welcome to attend and raise questions.',
    ),
    PublicEvent(
      id: 'pe-2',
      title: 'Blood donation camp',
      startsAt: day(6, 9, 30),
      venue: 'Community hall, Fort Kochi',
      organiser: 'Fort Kochi Local Committee',
      about: 'Voluntary blood donation camp with the district blood bank. '
          'Donors should be 18 or older and in good health.',
    ),
    PublicEvent(
      id: 'pe-3',
      title: 'Study class: The Constitution of India',
      startsAt: day(11, 16),
      venue: 'Kochi Area Committee office',
      organiser: 'Kochi Area Committee',
      about: 'An introductory study class on the Constitution of India, '
          'open to students and the public.',
    ),
  ];
}

// --------------------------------------------------------------- screens

/// All news items.
class NewsListScreen extends StatelessWidget {
  const NewsListScreen({super.key, this.items = sampleNews});

  final List<NewsItem> items;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: OrgColors.background,
      appBar: AppBar(
        backgroundColor: OrgColors.background,
        surfaceTintColor: Colors.transparent,
        title: const Text('News', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: ListView.separated(
        padding: EdgeInsets.fromLTRB(16, 4, 16, 24 + MediaQuery.paddingOf(context).bottom),
        itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (context, i) {
          final n = items[i];
          return OrgCard(
            padding: EdgeInsets.zero,
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => NewsDetailScreen(
                  tag: n.tag,
                  title: n.title,
                  meta: n.meta,
                  imageAsset: n.imageAsset,
                ),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ClipRRect(
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(17)),
                  child: AspectRatio(
                    aspectRatio: 2,
                    child: Image.asset(n.imageAsset, fit: BoxFit.cover, cacheWidth: 900),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextPill(text: n.tag, color: OrgColors.brandRed),
                      const SizedBox(height: 8),
                      Text(
                        n.title,
                        style: const TextStyle(
                          color: OrgColors.text,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          height: 1.25,
                        ),
                      ),
                      const SizedBox(height: 6),
                      MetaText(icon: Icons.access_time_rounded, text: n.meta),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Public programmes, soonest first.
class PublicEventsScreen extends StatelessWidget {
  const PublicEventsScreen({super.key, required this.events});

  final List<PublicEvent> events;

  @override
  Widget build(BuildContext context) {
    final sorted = [...events]..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    return Scaffold(
      backgroundColor: OrgColors.background,
      appBar: AppBar(
        backgroundColor: OrgColors.background,
        surfaceTintColor: Colors.transparent,
        title: const Text('Programmes', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: ListView.separated(
        padding: EdgeInsets.fromLTRB(16, 4, 16, 24 + MediaQuery.paddingOf(context).bottom),
        itemCount: sorted.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (context, i) => _EventTile(event: sorted[i]),
      ),
    );
  }
}

class _EventTile extends StatelessWidget {
  const _EventTile({required this.event});

  final PublicEvent event;

  @override
  Widget build(BuildContext context) {
    final d = event.startsAt;
    return OrgCard(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => PublicEventDetailScreen(event: event)),
      ),
      padding: const EdgeInsets.fromLTRB(0, 12, 8, 12),
      child: Row(
        children: [
          SizedBox(
            width: 66,
            child: Column(
              children: [
                Text(
                  monthShort(d).toUpperCase(),
                  style: const TextStyle(
                    color: OrgColors.brandRed,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  twoDigits(d.day),
                  style: const TextStyle(
                    color: OrgColors.brandRed,
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    height: 1.1,
                  ),
                ),
                Text(weekdayShort(d),
                    style: const TextStyle(color: OrgColors.muted, fontSize: 11.5)),
              ],
            ),
          ),
          Container(width: 1, height: 52, color: OrgColors.line),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  event.title,
                  style: const TextStyle(
                    color: OrgColors.text,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                MetaText(icon: Icons.schedule_rounded, text: '${formatTime(d)} · ${event.venue}'),
                const SizedBox(height: 6),
                TextPill(text: relativeDay(d), color: OrgColors.info),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
        ],
      ),
    );
  }
}

class PublicEventDetailScreen extends StatelessWidget {
  const PublicEventDetailScreen({super.key, required this.event});

  final PublicEvent event;

  @override
  Widget build(BuildContext context) {
    final d = event.startsAt;
    final top = MediaQuery.paddingOf(context).top;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: OrgColors.background,
        body: ListView(
          padding: EdgeInsets.zero,
          children: [
            Container(
              decoration: const BoxDecoration(
                gradient: OrgColors.header,
                borderRadius: BorderRadius.vertical(bottom: Radius.circular(26)),
              ),
              padding: EdgeInsets.fromLTRB(4, top + 2, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  IconButton(
                    tooltip: tr('Back'),
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(left: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          event.organiser,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.85),
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          event.title,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                            height: 1.2,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  OrgCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        MetaText(
                          icon: Icons.event_rounded,
                          text: '${formatDate(d)} · ${relativeDay(d)}',
                        ),
                        const SizedBox(height: 6),
                        MetaText(icon: Icons.schedule_rounded, text: formatTime(d)),
                        const SizedBox(height: 6),
                        MetaText(icon: Icons.place_outlined, text: event.venue),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  OrgCard(
                    child: Text(
                      event.about,
                      style: const TextStyle(color: OrgColors.text, fontSize: 14, height: 1.5),
                    ),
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

/// "Report an issue" for anyone: goes to the chosen branch as a task for
/// its secretary.
class PublicIssueScreen extends StatefulWidget {
  const PublicIssueScreen({super.key});

  @override
  State<PublicIssueScreen> createState() => _PublicIssueScreenState();
}

class _PublicIssueScreenState extends State<PublicIssueScreen> {
  final _issue = TextEditingController();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  String? _branchId;
  final Map<String, String> _errors = {};

  @override
  void dispose() {
    for (final c in [_issue, _name, _phone]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickBranch() async {
    final picked = await showBranchPicker(context);
    if (picked != null) {
      setState(() {
        _branchId = picked;
        _errors.remove('branch');
      });
    }
  }

  void _send() {
    final errors = <String, String>{};
    final issue = _issue.text.trim();
    if (issue.length < 10) errors['issue'] = 'Describe the issue in a sentence or two';
    if (_name.text.trim().isEmpty) errors['name'] = 'Enter your name';
    if (_phone.text.replaceAll(RegExp(r'[^0-9]'), '').length < 10) {
      errors['phone'] = 'Enter a 10-digit mobile number';
    }
    if (_branchId == null) errors['branch'] = 'Choose the branch for your area';
    setState(() {
      _errors
        ..clear()
        ..addAll(errors);
    });
    if (errors.isNotEmpty) {
      showOrgSnack(context, 'Please complete the highlighted fields.');
      return;
    }
    final repo = OrgRepository.instance;
    final branch = repo.unit(_branchId!);
    final short = issue.length > 70 ? '${issue.substring(0, 70)}…' : issue;
    repo.addAction(
      unitId: branch.id,
      title: 'Public issue from ${_name.text.trim()}: $short',
      assigneeId: repo.secretaryOf(branch.id)?.id ?? branch.seats.first.memberId,
      due: dateOnly(DateTime.now()).add(const Duration(days: 7)),
    );
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text('Sent to ${branch.name}. They will contact you.'),
      ));
  }

  @override
  Widget build(BuildContext context) {
    final branchId = _branchId;
    final branch = branchId == null ? null : OrgRepository.instance.unit(branchId);
    return Scaffold(
      backgroundColor: OrgColors.background,
      appBar: AppBar(
        backgroundColor: OrgColors.background,
        surfaceTintColor: Colors.transparent,
        title: const Text('Report an issue', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          const Text(
            'Tell the local branch about a problem in your area: roads, water, '
            'ration, pensions or anything else. A party worker will follow up.',
            style: TextStyle(color: OrgColors.muted, fontSize: 13.5, height: 1.4),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _issue,
            minLines: 4,
            maxLines: 8,
            textCapitalization: TextCapitalization.sentences,
            decoration: orgInput('What is the issue?', hint: 'Describe it and where it is')
                .copyWith(errorText: trn(_errors['issue'])),
          ),
          const SizedBox(height: 12),
          InkWell(
            onTap: _pickBranch,
            borderRadius: BorderRadius.circular(14),
            child: InputDecorator(
              decoration: orgInput('Your area (branch)', icon: Icons.home_work_outlined)
                  .copyWith(
                errorText: trn(_errors['branch']),
                suffixIcon: const Icon(Icons.arrow_drop_down_rounded),
              ),
              child: Text(
                branch == null
                    ? 'Choose the branch near you'
                    : '${branch.name} · ${unitPathLabel(branch) ?? branch.place}',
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
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            decoration: orgInput('Your name', icon: Icons.person_outline_rounded)
                .copyWith(errorText: trn(_errors['name'])),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            decoration: orgInput('Mobile number', icon: Icons.phone_outlined)
                .copyWith(errorText: trn(_errors['phone'])),
          ),
          const SizedBox(height: 10),
          const Text(
            'Your name and number are shared only with the branch, to follow up '
            'on this issue.',
            style: TextStyle(color: OrgColors.muted, fontSize: 12),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: FilledButton.icon(
          onPressed: _send,
          style: orgFilledButton,
          icon: const Icon(Icons.send_rounded),
          label: const Text('Send to branch'),
        ),
      ),
    );
  }
}
