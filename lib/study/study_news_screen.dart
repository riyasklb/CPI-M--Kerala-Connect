import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;
import 'package:url_launcher/url_launcher.dart';

import '../backend/backend.dart';
import '../home/party_style.dart';
import '../l10n/l10n.dart';
import '../organisation/org_ui.dart' show orgInput, showOrgSheet, OrgSheet, orgFilledButton;
import '../organisation/utils/org_format.dart';
import '../organisation/widgets/skeleton.dart';
import '../organisation/widgets/top_toast.dart';
import 'news/news_feed.dart';
import 'news/news_player_screen.dart';
import 'news/news_widgets.dart';
import 'study_form_screen.dart';
import 'study_item_screen.dart';
import 'study_models.dart';
import 'study_section_screen.dart' show studyAppBar;
import 'study_store.dart';
import 'study_widgets.dart';

void openStudyNews(BuildContext context) => Navigator.of(context).push(MaterialPageRoute<void>(
      settings: const RouteSettings(name: 'study/news'),
      builder: (_) => const StudyNewsScreen(),
    ));

const Color _newsBlue = Color(0xFF2563A8);

String newsKindLabel(String? subtype) => switch (subtype) {
      'daily' => 'Daily',
      'weekly' => 'Weekly',
      'website' => 'Website',
      'youtube' => 'YouTube',
      _ => 'News',
    };

/// When a news item came out: "Today, 7:30", "Yesterday", "3 days ago".
String newsWhen(DateTime d) {
  final days = DateUtils.dateOnly(DateTime.now()).difference(DateUtils.dateOnly(d)).inDays;
  if (days <= 0) return '${tr('Today')}, ${d.hour}:${d.minute.toString().padLeft(2, '0')}';
  return relativeDay(d);
}

/// News & Media (concept note, flow 4, widened on 14 Dec 2026): the main
/// Malayalam news channels and the party's own, in one place.
///  * Live now: every channel streaming at this moment, one tap to watch.
///  * A row of channel pictures to show one channel (party channels first,
///    marked with a red star).
///  * Videos (newest large, then a list) or Headlines from the channels'
///    websites and the library's own news links.
/// Videos play inside the app; headlines open in an in-app browser.
class StudyNewsScreen extends StatefulWidget {
  const StudyNewsScreen({super.key});

  @override
  State<StudyNewsScreen> createState() => _StudyNewsScreenState();
}

class _StudyNewsScreenState extends State<StudyNewsScreen> {
  /// Null shows every channel.
  String? _channel;
  bool _headlines = false;
  int _shown = 30;

  bool get _canManageSources {
    final r = StudyStore.instance.rights;
    return r.stateOffice || r.adminUnitIds.contains('state');
  }

  @override
  void initState() {
    super.initState();
    NewsFeed.instance.load(force: true);
  }

  Future<void> _refresh() => Future.wait([NewsFeed.instance.load(force: true), StudyStore.instance.load()]);

  void _pick(String? channel) => setState(() {
        _channel = channel;
        _shown = 30;
      });

  Future<void> _openArticle(String url) async {
    final uri = Uri.parse(url);
    try {
      if (await launchUrl(uri, mode: LaunchMode.inAppBrowserView)) return;
    } catch (_) {/* fall through */}
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {/* nothing can open it */}
  }

  @override
  Widget build(BuildContext context) {
    final store = StudyStore.instance;
    final feed = NewsFeed.instance;
    return Scaffold(
      backgroundColor: Pal.page,
      appBar: studyAppBar(
        context,
        actions: [
          if (store.rights.canAdd)
            IconButton(
              tooltip: tr('Add a news link'),
              onPressed: () => openStudyForm(context, section: StudySection.news),
              icon: const Icon(Icons.add_link_rounded),
            ),
          if (_canManageSources)
            IconButton(
              tooltip: tr('News sources'),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const _SourcesScreen())),
              icon: const Icon(Icons.rss_feed_rounded),
            ),
        ],
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge([feed, store, AppLanguage.instance]),
        builder: (context, _) {
          const g = 18.0;
          final live = feed.liveNow;
          final selected = _channel == null ? null : feed.channel(_channel!);
          final videos = feed.videos(_channel);
          // Headlines: the channels' websites, plus (for All) the news links
          // added to the library by hand.
          final library = _channel != null
              ? const <StudyItem>[]
              : [for (final i in store.inSection(StudySection.news)) if (i.kind != StudyKind.video) i];
          final headlines = <(DateTime, Widget)>[
            for (final h in feed.headlines(_channel))
              (
                h.published,
                HeadlineRow(
                  title: h.title,
                  when: h.published,
                  channel: feed.channel(h.channelId),
                  imageUrl: h.imageUrl,
                  onTap: () => _openArticle(h.url),
                ),
              ),
            for (final i in library)
              (
                i.publishedAt,
                HeadlineRow(
                  title: i.title,
                  when: i.publishedAt,
                  sourceName: i.source.isNotEmpty ? i.source : tr(newsKindLabel(i.subtype)),
                  imageUrl: i.meta['thumb'] as String?,
                  onTap: () => openStudyItem(context, i.id),
                ),
              ),
          ]..sort((a, b) => b.$1.compareTo(a.$1));

          final children = <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(g, 2, g, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('News & Media', style: Pal.serif(size: 28, height: 1.1)),
                  const SizedBox(height: 6),
                  Text('Malayalam news channels, live and latest',
                      style: const TextStyle(color: Pal.muted, fontSize: 13.5, height: 1.4)),
                ],
              ),
            ),
            if (live.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(g, 20, g, 10),
                child: NewsSectionTitle(
                  'Live now',
                  live: true,
                  trailing: m.Text(tr('${live.length} channels'),
                      style: const TextStyle(color: Pal.muted, fontSize: 12.5, fontWeight: FontWeight.w500)),
                ),
              ),
              SizedBox(
                height: 133,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: g),
                  itemCount: live.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 12),
                  itemBuilder: (context, k) => LiveCard(channel: live[k], onTap: () => openNewsLive(context, live[k])),
                ),
              ),
            ],
            if (feed.channels.isNotEmpty) ...[
              const SizedBox(height: 18),
              SizedBox(
                // Room for a name on two lines.
                height: 104,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: g - 6),
                  children: [
                    _ChannelChip(label: tr('All'), selected: _channel == null, onTap: () => _pick(null)),
                    for (final c in feed.shown)
                      _ChannelChip(
                        channel: c,
                        label: c.name,
                        selected: _channel == c.id,
                        onTap: () => _pick(_channel == c.id ? null : c.id),
                      ),
                  ],
                ),
              ),
            ],
            Padding(
              padding: const EdgeInsets.fromLTRB(g, 10, g, 6),
              child: _ModeSwitch(
                headlines: _headlines,
                onChanged: (v) => setState(() {
                  _headlines = v;
                  _shown = 30;
                }),
              ),
            ),
          ];

          Widget more(int total) => total <= _shown
              ? const SizedBox(height: 8)
              : Padding(
                  padding: const EdgeInsets.fromLTRB(g, 6, g, 0),
                  child: OutlinedButton(
                    onPressed: () => setState(() => _shown += 30),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Pal.ink,
                      side: const BorderSide(color: Pal.line),
                      shape: const StadiumBorder(),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    child: Text('Show more'),
                  ),
                );

          if (!feed.loaded && feed.loading) {
            children.add(const Padding(
              padding: EdgeInsets.fromLTRB(g, 12, g, 0),
              child: Column(children: [SkeletonBlock(height: 190), SizedBox(height: 14), SkeletonBlock(height: 80), SizedBox(height: 10), SkeletonBlock(height: 80)]),
            ));
          } else if (feed.failed) {
            children.add(const StudyEmpty(
              icon: Icons.wifi_off_rounded,
              title: 'News could not be loaded',
              message: 'Check the internet connection and pull down to try again.',
            ));
          } else if (!_headlines) {
            if (videos.isEmpty) {
              children.add(StudyEmpty(
                icon: Icons.smart_display_outlined,
                title: 'No videos yet',
                message: selected == null ? 'New videos come in every 15 minutes.' : tr('${selected.name} has no new videos yet.'),
              ));
            } else {
              children.add(Padding(
                padding: const EdgeInsets.fromLTRB(g, 8, g, 6),
                child: HeroVideo(item: videos.first, onTap: () => openNewsVideo(context, videos.first)),
              ));
              children.add(Padding(
                padding: const EdgeInsets.symmetric(horizontal: g - 4),
                child: Column(
                  children: [
                    for (final v in videos.skip(1).take(_shown)) VideoRow(item: v, onTap: () => openNewsVideo(context, v)),
                  ],
                ),
              ));
              children.add(more(videos.length - 1));
            }
          } else {
            if (headlines.isEmpty) {
              children.add(StudyEmpty(
                icon: Icons.article_outlined,
                title: selected == null ? 'No headlines yet' : tr('No headlines from ${selected.name}'),
                message: selected == null
                    ? 'Headlines from the channels\' websites come in every 15 minutes.'
                    : 'This channel does not share its website headlines. Its videos are under Videos.',
              ));
            } else {
              children.add(Padding(
                padding: const EdgeInsets.symmetric(horizontal: g - 4),
                child: Column(
                  children: [
                    for (var k = 0; k < headlines.length && k < _shown; k++) ...[
                      if (k > 0) const StudyRule(),
                      headlines[k].$2,
                    ],
                  ],
                ),
              ));
              children.add(more(headlines.length));
            }
          }

          return RefreshIndicator(
            color: Pal.red,
            onRefresh: _refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.only(bottom: 40 + MediaQuery.paddingOf(context).bottom),
              children: children,
            ),
          );
        },
      ),
    );
  }
}

/// A channel's picture in the row: a red ring when chosen, LIVE under it
/// while it streams.
class _ChannelChip extends StatelessWidget {
  const _ChannelChip({this.channel, required this.label, required this.selected, required this.onTap});

  final NewsChannel? channel;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = channel;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: 88,
        child: Column(
          children: [
            Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.bottomCenter,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.all(2.5),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: selected ? Pal.red : Pal.line, width: selected ? 2.4 : 1),
                  ),
                  child: c == null
                      ? Container(
                          width: 50,
                          height: 50,
                          decoration: BoxDecoration(shape: BoxShape.circle, color: selected ? Pal.redSoft : Pal.paper),
                          child: Icon(Icons.grid_view_rounded, color: selected ? Pal.red : Pal.inkSoft, size: 22),
                        )
                      : ChannelLogo(channel: c, size: 50, showParty: true),
                ),
                if (c?.isLive == true) const Positioned(bottom: -5, child: LiveBadge(small: true)),
              ],
            ),
            const SizedBox(height: 8),
            m.Text(label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: selected ? Pal.ink : Pal.inkSoft,
                  fontSize: 11.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                )),
          ],
        ),
      ),
    );
  }
}

/// Videos or Headlines.
class _ModeSwitch extends StatelessWidget {
  const _ModeSwitch({required this.headlines, required this.onChanged});

  final bool headlines;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget half(bool value, IconData icon, String label) {
      final on = headlines == value;
      return Expanded(
        child: GestureDetector(
          onTap: () => onChanged(value),
          behavior: HitTestBehavior.opaque,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(vertical: 9),
            decoration: BoxDecoration(
              color: on ? Colors.white : Colors.transparent,
              borderRadius: BorderRadius.circular(99),
              boxShadow: on ? Pal.soft : null,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 17, color: on ? Pal.red : Pal.muted),
                const SizedBox(width: 6),
                Text(label, style: TextStyle(color: on ? Pal.ink : Pal.muted, fontWeight: FontWeight.w600, fontSize: 13.5)),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: Pal.cream, borderRadius: BorderRadius.circular(99)),
      child: Row(
        children: [
          half(false, Icons.smart_display_rounded, 'Videos'),
          half(true, Icons.article_rounded, 'Headlines'),
        ],
      ),
    );
  }
}

/// One news item (flow 4 right): when and where it came from, a short
/// summary, the original, and related study material to go deeper.
class StudyNewsDetail extends StatelessWidget {
  const StudyNewsDetail({super.key, required this.item});

  final StudyItem item;

  @override
  Widget build(BuildContext context) {
    final store = StudyStore.instance;
    final i = item;
    final thumb = i.meta['thumb'] as String?;
    final video = i.kind == StudyKind.video;
    final related = store.relatedToNews(i);
    final saved = store.isSaved(i.id);
    return Scaffold(
      backgroundColor: Pal.page,
      appBar: AppBar(
        backgroundColor: Pal.page,
        surfaceTintColor: Colors.transparent,
        actions: [
          IconButton(
            tooltip: tr(saved ? 'Saved' : 'Save'),
            onPressed: () => store.toggleSave(i),
            icon: Icon(saved ? Icons.bookmark_rounded : Icons.bookmark_border_rounded, color: saved ? Pal.red : Pal.ink),
          ),
        ],
      ),
      bottomNavigationBar: i.linkUrl == null
          ? null
          : Container(
              padding: EdgeInsets.fromLTRB(16, 10, 16, 10 + MediaQuery.paddingOf(context).bottom),
              decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: Pal.line))),
              child: FilledButton.icon(
                onPressed: () => store.open(context, i),
                style: FilledButton.styleFrom(
                  backgroundColor: _newsBlue,
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                icon: Icon(video ? Icons.play_arrow_rounded : Icons.open_in_new_rounded),
                label: Text(video ? 'Watch on YouTube' : 'Read the original article',
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
              ),
            ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 30),
        children: [
          m.Text(
            [tr(newsKindLabel(i.subtype)), if (i.source.isNotEmpty) i.source, newsWhen(i.publishedAt)].join(', '),
            style: const TextStyle(color: _newsBlue, fontSize: 12.5, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          m.Text(i.title, style: Pal.serif(size: 24, weight: FontWeight.w700, height: 1.25)),
          if (video && thumb != null) ...[
            const SizedBox(height: 16),
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: InkWell(
                  onTap: () => store.open(context, i),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Image.network(thumb, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(color: Pal.redDeep)),
                      Container(color: Colors.black.withValues(alpha: 0.15)),
                      const Center(child: Icon(Icons.play_circle_fill_rounded, color: Colors.white, size: 60)),
                    ],
                  ),
                ),
              ),
            ),
          ],
          if (i.description.isNotEmpty) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: Pal.line)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Summary', style: TextStyle(color: Pal.muted, fontSize: 12, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  m.Text(i.description, style: const TextStyle(color: Pal.ink, fontSize: 14.5, height: 1.55)),
                ],
              ),
            ),
          ],
          if (related.isNotEmpty) ...[
            const SizedBox(height: 22),
            const Text('Related study material', style: TextStyle(color: Pal.ink, fontWeight: FontWeight.w800, fontSize: 14)),
            const SizedBox(height: 8),
            for (final r in related.take(4))
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: PaperCard(
                  onTap: () => openStudyItem(context, r.id),
                  radius: 14,
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SectionPill(section: r.section),
                      const SizedBox(height: 6),
                      m.Text(r.title, style: const TextStyle(color: Pal.ink, fontWeight: FontWeight.w800, fontSize: 14)),
                    ],
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

// ------------------------------------------------------------ news sources

class _Source {
  const _Source(this.id, this.name, this.kind, this.feedUrl, this.active, this.lastFetched, this.lastError);
  final String id;
  final String name;
  final String kind;
  final String feedUrl;
  final bool active;
  final DateTime? lastFetched;
  final String? lastError;
}

/// For State study admins: the feeds the news comes from.
class _SourcesScreen extends StatefulWidget {
  const _SourcesScreen();

  @override
  State<_SourcesScreen> createState() => _SourcesScreenState();
}

class _SourcesScreenState extends State<_SourcesScreen> {
  late Future<List<_Source>> _load = _fetch();

  Future<List<_Source>> _fetch() async {
    final rows = await Backend.db.from('news_sources').select('id, name, kind, feed_url, active, last_fetched_at, last_error').order('created_at');
    return [
      for (final r in rows)
        _Source('${r['id']}', '${r['name']}', '${r['kind']}', '${r['feed_url']}', r['active'] as bool? ?? true,
            DateTime.tryParse('${r['last_fetched_at'] ?? ''}')?.toLocal(), r['last_error'] as String?),
    ];
  }

  Future<void> _toggle(_Source s) async {
    try {
      await Backend.db.from('news_sources').update({'active': !s.active}).eq('id', s.id);
      setState(() => _load = _fetch());
    } catch (e) {
      showTopToast('Check the internet connection and try again.', title: 'Not saved', kind: ToastKind.error);
    }
  }

  Future<void> _add() async {
    final added = await showOrgSheet<bool>(context, const _AddSourceSheet());
    if (added == true) setState(() => _load = _fetch());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Pal.page,
      appBar: AppBar(
        backgroundColor: Pal.page,
        surfaceTintColor: Colors.transparent,
        title: Text('News sources', style: Pal.serif(size: 20, weight: FontWeight.w700)),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        backgroundColor: Pal.red,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add a feed'),
      ),
      body: FutureBuilder<List<_Source>>(
        future: _load,
        builder: (context, snap) {
          final list = snap.data ?? const <_Source>[];
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 100),
            children: [
              const PaperCard(
                padding: EdgeInsets.all(14),
                child: Text(
                  'New items from these feeds are added every hour. Deshabhimani, Chintha and the party website need a feed (RSS) address from their web teams; until then, add their articles with "Add a news link".',
                  style: TextStyle(color: Pal.inkSoft, fontSize: 13, height: 1.45),
                ),
              ),
              const SizedBox(height: 14),
              for (final s in list)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: PaperCard(
                    padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
                    child: Row(
                      children: [
                        Icon(s.kind == 'youtube' ? Icons.smart_display_rounded : Icons.rss_feed_rounded,
                            color: s.lastError == null ? _newsBlue : Pal.red),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              m.Text(s.name, style: const TextStyle(color: Pal.ink, fontWeight: FontWeight.w800)),
                              m.Text(
                                s.lastError != null
                                    ? s.lastError!
                                    : s.lastFetched == null
                                        ? tr('Not checked yet')
                                        : '${tr('Checked')} ${relativeDay(s.lastFetched!)}',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: s.lastError == null ? Pal.muted : Pal.red, fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                        Switch(value: s.active, activeThumbColor: Pal.red, onChanged: (_) => _toggle(s)),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _AddSourceSheet extends StatefulWidget {
  const _AddSourceSheet();

  @override
  State<_AddSourceSheet> createState() => _AddSourceSheetState();
}

class _AddSourceSheetState extends State<_AddSourceSheet> {
  final _name = TextEditingController();
  final _url = TextEditingController();
  String _kind = 'daily';
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _url.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    var url = _url.text.trim();
    if (url.startsWith('http://')) url = url.replaceFirst('http://', 'https://');
    if (_name.text.trim().isEmpty || !url.startsWith('https://')) {
      setState(() => _error = 'Write the name and the full feed address (https://…).');
      return;
    }
    setState(() => _saving = true);
    try {
      await Backend.db.from('news_sources').insert({'name': _name.text.trim(), 'kind': _kind, 'feed_url': url});
      if (mounted) Navigator.of(context).pop(true);
      showTopToast('Feed added. Its news comes in within the hour.', kind: ToastKind.success);
    } catch (e) {
      if (mounted) setState(() => _saving = false);
      showTopToast('Only State study admins can add feeds.', title: 'Not saved', kind: ToastKind.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    return OrgSheet(
      title: 'Add a feed',
      children: [
        Wrap(
          spacing: 8,
          children: [
            for (final k in const ['daily', 'weekly', 'website', 'youtube'])
              ChoiceChip(
                label: Text(newsKindLabel(k)),
                selected: _kind == k,
                onSelected: (_) => setState(() => _kind = k),
                selectedColor: Pal.red,
                labelStyle: TextStyle(color: _kind == k ? Colors.white : Pal.ink, fontWeight: FontWeight.w700),
                showCheckmark: false,
              ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(controller: _name, decoration: orgInput('Name', hint: 'e.g. Deshabhimani — Kerala')),
        const SizedBox(height: 12),
        TextField(
          controller: _url,
          keyboardType: TextInputType.url,
          autocorrect: false,
          decoration: orgInput('Feed address (RSS)', hint: 'https://…').copyWith(errorText: trn(_error)),
        ),
        const SizedBox(height: 16),
        FilledButton(onPressed: _saving ? null : _save, style: orgFilledButton, child: Text(_saving ? 'Saving…' : 'Add')),
      ],
    );
  }
}
