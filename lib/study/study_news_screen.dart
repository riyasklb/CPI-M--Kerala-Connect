import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;

import '../backend/backend.dart';
import '../home/party_style.dart';
import '../l10n/l10n.dart';
import '../organisation/org_ui.dart' show orgInput, showOrgSheet, OrgSheet, orgFilledButton;
import '../organisation/utils/org_format.dart';
import '../organisation/widgets/top_toast.dart';
import 'study_form_screen.dart';
import 'study_item_screen.dart';
import 'study_models.dart';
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

/// News & Media (concept note, flow 4): news, articles and videos from the
/// party's own publications, each with its date and source, newest first.
/// New items arrive on their own every hour; admins can add links too.
class StudyNewsScreen extends StatefulWidget {
  const StudyNewsScreen({super.key});

  @override
  State<StudyNewsScreen> createState() => _StudyNewsScreenState();
}

class _StudyNewsScreenState extends State<StudyNewsScreen> {
  String? _kind;

  bool get _canManageSources {
    final r = StudyStore.instance.rights;
    return r.stateOffice || r.adminUnitIds.contains('state');
  }

  @override
  Widget build(BuildContext context) {
    final store = StudyStore.instance;
    return Scaffold(
      backgroundColor: Pal.ivory,
      appBar: AppBar(
        backgroundColor: Pal.ivory,
        surfaceTintColor: Colors.transparent,
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('News & Media', style: Pal.serif(size: 19, weight: FontWeight.w700)),
            const Text('From the party\'s own publications', style: TextStyle(color: Pal.muted, fontSize: 12)),
          ],
        ),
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
        listenable: Listenable.merge([store, AppLanguage.instance]),
        builder: (context, _) {
          final all = store.inSection(StudySection.news);
          final kinds = [for (final k in const ['daily', 'weekly', 'website', 'youtube']) if (all.any((i) => i.subtype == k)) k];
          final shown = [for (final i in all) if (_kind == null || i.subtype == _kind) i];
          return RefreshIndicator(
            color: Pal.red,
            onRefresh: store.load,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(16, 0, 16, 40 + MediaQuery.paddingOf(context).bottom),
              children: [
                SizedBox(
                  height: 44,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    children: [
                      _chip('All', _kind == null, () => setState(() => _kind = null)),
                      for (final k in kinds) _chip(newsKindLabel(k), _kind == k, () => setState(() => _kind = _kind == k ? null : k)),
                    ],
                  ),
                ),
                if (shown.isEmpty)
                  const StudyEmpty(
                    icon: Icons.newspaper_rounded,
                    title: 'No news yet',
                    message: 'News from Deshabhimani, Chintha, the party website and the YouTube channel will appear here.',
                  )
                else
                  for (final i in shown.take(120))
                    Padding(padding: const EdgeInsets.only(top: 10), child: _NewsCard(item: i)),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _chip(String label, bool selected, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => onTap(),
        selectedColor: Pal.red,
        backgroundColor: Pal.paper,
        shape: const StadiumBorder(),
        labelStyle: TextStyle(color: selected ? Colors.white : Pal.ink, fontWeight: FontWeight.w700, fontSize: 13),
        side: BorderSide(color: selected ? Pal.red : Pal.line),
        showCheckmark: false,
      ),
    );
  }
}

class _NewsCard extends StatelessWidget {
  const _NewsCard({required this.item});

  final StudyItem item;

  @override
  Widget build(BuildContext context) {
    final i = item;
    final thumb = i.meta['thumb'] as String?;
    final video = i.kind == StudyKind.video;
    return PaperCard(
      onTap: () => openStudyItem(context, i.id),
      radius: 18,
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (video) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                width: 96,
                height: 72,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    thumb == null
                        ? Container(color: Pal.redDeep)
                        : Image.network(thumb, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(color: Pal.redDeep)),
                    Container(color: Colors.black.withValues(alpha: 0.18)),
                    const Center(child: Icon(Icons.play_circle_fill_rounded, color: Colors.white, size: 32)),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                m.Text(
                  [
                    tr(newsKindLabel(i.subtype)),
                    if (video && i.author.isNotEmpty) i.author.replaceAll(' (YouTube)', ''),
                    newsWhen(i.publishedAt),
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: _newsBlue, fontSize: 11.5, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                m.Text(i.title, maxLines: 3, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Pal.ink, fontWeight: FontWeight.w800, fontSize: 14.5, height: 1.3)),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Text(video ? 'Watch' : 'Original article',
                        style: const TextStyle(color: _newsBlue, fontSize: 12, fontWeight: FontWeight.w600)),
                    const SizedBox(width: 3),
                    const Icon(Icons.open_in_new_rounded, size: 13, color: _newsBlue),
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
      backgroundColor: Pal.ivory,
      appBar: AppBar(
        backgroundColor: Pal.ivory,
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
            [tr(newsKindLabel(i.subtype)), if (i.source.isNotEmpty) i.source, newsWhen(i.publishedAt)].join(' · '),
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
      backgroundColor: Pal.ivory,
      appBar: AppBar(
        backgroundColor: Pal.ivory,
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
