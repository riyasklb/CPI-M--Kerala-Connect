import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../organisation/org_ui.dart';
import '../organisation/utils/org_format.dart';
import '../l10n/l10n.dart';
import 'home_pages.dart';
import 'public_content.dart';
import 'public_post_forms.dart';
import 'party_style.dart' show Pal;

/// Which tab [PublicUpdatesScreen] opens on.
enum UpdatesTab { news, programmes, photos }

/// Opens News · Programmes · Photos. Secretaries also post from here.
void openPublicUpdates(BuildContext context, [UpdatesTab tab = UpdatesTab.news]) {
  Navigator.of(context).push(MaterialPageRoute<void>(
    settings: const RouteSettings(name: 'updates'),
    builder: (_) => PublicUpdatesScreen(initialTab: tab),
  ));
}

/// News, public programmes and the photo gallery in three tabs. Everyone
/// can read; the secretary of a committee gets an "add" button and can
/// edit their committee's items (hidden ones are marked).
class PublicUpdatesScreen extends StatefulWidget {
  const PublicUpdatesScreen({super.key, this.initialTab = UpdatesTab.news});

  final UpdatesTab initialTab;

  @override
  State<PublicUpdatesScreen> createState() => _PublicUpdatesScreenState();
}

class _PublicUpdatesScreenState extends State<PublicUpdatesScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(
    length: UpdatesTab.values.length,
    vsync: this,
    initialIndex: widget.initialTab.index,
  )..addListener(() => setState(() {}));

  PublicContent get _content => PublicContent.instance;

  @override
  void initState() {
    super.initState();
    if (!_content.hasLoaded && !_content.isLoading) _content.load();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    switch (UpdatesTab.values[_tabs.index]) {
      case UpdatesTab.news:
        await Navigator.of(context)
            .push(MaterialPageRoute<void>(builder: (_) => const NewsPostForm()));
      case UpdatesTab.programmes:
        await Navigator.of(context)
            .push(MaterialPageRoute<void>(builder: (_) => const PublicEventForm()));
      case UpdatesTab.photos:
        final photos = await pickManyPhotos(context);
        if (photos.isEmpty || !mounted) return;
        await Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => AddPhotosScreen(photos: photos)),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final addLabel = switch (UpdatesTab.values[_tabs.index]) {
      UpdatesTab.news => 'Post news',
      UpdatesTab.programmes => 'Add programme',
      UpdatesTab.photos => 'Add photos',
    };
    return Scaffold(
      backgroundColor: OrgColors.background,
      appBar: AppBar(
        backgroundColor: OrgColors.background,
        surfaceTintColor: Colors.transparent,
        title: const Text('News & programmes', style: TextStyle(fontWeight: FontWeight.w600)),
        bottom: TabBar(
          controller: _tabs,
          labelColor: OrgColors.brandRed,
          unselectedLabelColor: OrgColors.muted,
          indicatorColor: OrgColors.brandRed,
          labelStyle: const TextStyle(fontWeight: FontWeight.w600),
          tabs: const [
            Tab(child: Text('News')),
            Tab(child: Text('Programmes')),
            Tab(child: Text('Photos')),
          ],
        ),
      ),
      floatingActionButton: ListenableBuilder(
        listenable: _content,
        builder: (context, _) => _content.canPost
            ? FloatingActionButton.extended(
                onPressed: _add,
                backgroundColor: OrgColors.brandRed,
                foregroundColor: Colors.white,
                icon: const Icon(Icons.add_rounded),
                label: Text(addLabel),
              )
            : const SizedBox.shrink(),
      ),
      body: ListenableBuilder(
        listenable: _content,
        builder: (context, _) => TabBarView(
          controller: _tabs,
          children: const [_NewsTab(), _ProgrammesTab(), _PhotosTab()],
        ),
      ),
    );
  }
}

/// Spinner, error with retry, or an empty note while there is nothing to show.
Widget? publicLoadState(String emptyMessage, {required bool isEmpty, IconData? icon}) {
  final c = PublicContent.instance;
  if (!isEmpty) return null;
  if (c.isLoading || !c.hasLoaded && !c.failed) {
    return const Padding(
      padding: EdgeInsets.all(40),
      child: SkeletonList(),
    );
  }
  if (c.failed) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          const EmptyHint(
            icon: Icons.wifi_off_rounded,
            message: 'Could not load. Check your connection.',
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: c.load,
            style: orgOutlinedButton,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Try again'),
          ),
        ],
      ),
    );
  }
  return Padding(
    padding: const EdgeInsets.all(24),
    child: EmptyHint(icon: icon ?? Icons.inbox_outlined, message: emptyMessage),
  );
}

/// Pull-to-refresh list with room for the floating button.
Widget _refreshList(BuildContext context, List<Widget> children) {
  return RefreshIndicator(
    color: OrgColors.brandRed,
    onRefresh: PublicContent.instance.load,
    child: ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(16, 12, 16, 96 + MediaQuery.paddingOf(context).bottom),
      children: children,
    ),
  );
}

// -------------------------------------------------------------------- news

class _NewsTab extends StatelessWidget {
  const _NewsTab();

  @override
  Widget build(BuildContext context) {
    final c = PublicContent.instance;
    // The public sees published posts; a secretary also sees their hidden ones.
    final posts = [
      for (final p in c.posts)
        if (p.isPublished || c.canEdit(p.unitId)) p,
    ];
    final state = publicLoadState('No news yet.', isEmpty: posts.isEmpty, icon: Icons.article_outlined);
    return _refreshList(context, [
      if (state != null) state,
      for (final p in posts)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: NewsCard(post: p),
        ),
    ]);
  }
}

/// News post card: photo, label, headline, date. Long-press to manage.
class NewsCard extends StatelessWidget {
  const NewsCard({super.key, required this.post});

  final NewsPost post;

  @override
  Widget build(BuildContext context) {
    final mine = PublicContent.instance.canEdit(post.unitId);
    return OrgCard(
      padding: EdgeInsets.zero,
      onTap: () => openNewsPost(context, post),
      child: GestureDetector(
        onLongPress: mine ? () => showNewsActions(context, post) : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (post.imagePath != null)
              ClipRRect(
                borderRadius: const BorderRadius.vertical(top: Radius.circular(17)),
                child: AspectRatio(
                  aspectRatio: 2,
                  child: PublicImage(post.imagePath, cacheWidth: 900),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            TextPill(text: post.tag, color: OrgColors.brandRed),
                            if (!post.isPublished)
                              const TextPill(text: 'Hidden', color: OrgColors.warning),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          post.title,
                          style: const TextStyle(fontFamily: Pal.serifFont, fontFamilyFallback: Pal.serifFallback, letterSpacing: -0.3, 
                            color: OrgColors.text,
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            height: 1.25,
                          ),
                        ),
                        const SizedBox(height: 6),
                        MetaText(
                          icon: post.isWeb ? Icons.public_rounded : Icons.access_time_rounded,
                          text: post.meta,
                        ),
                      ],
                    ),
                  ),
                  if (mine)
                    IconButton(
                      tooltip: tr('More'),
                      onPressed: () => showNewsActions(context, post),
                      icon: const Icon(Icons.more_vert_rounded, color: OrgColors.muted),
                    )
                  else if (post.isWeb)
                    const Padding(
                      padding: EdgeInsets.all(8),
                      child: Icon(Icons.open_in_new_rounded, size: 18, color: OrgColors.muted),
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

// -------------------------------------------------------------- programmes

class _ProgrammesTab extends StatelessWidget {
  const _ProgrammesTab();

  @override
  Widget build(BuildContext context) {
    final c = PublicContent.instance;
    bool show(PublicEvent e) => e.isPublished || c.canEdit(e.unitId);
    final upcoming = c.upcomingEvents.where(show).toList();
    final past = c.pastEvents.where(show).toList();
    final state = publicLoadState(
      'No programmes coming up.',
      isEmpty: upcoming.isEmpty && past.isEmpty,
      icon: Icons.event_outlined,
    );
    return _refreshList(context, [
      if (state != null) state,
      if (upcoming.isEmpty && past.isNotEmpty)
        const Padding(
          padding: EdgeInsets.only(bottom: 12),
          child: EmptyHint(icon: Icons.event_outlined, message: 'No programmes coming up.'),
        ),
      for (final e in upcoming)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: EventTile(event: e),
        ),
      if (past.isNotEmpty) ...[
        const Padding(
          padding: EdgeInsets.fromLTRB(4, 12, 4, 8),
          child: Text(
            'Held recently',
            style: TextStyle(color: OrgColors.muted, fontWeight: FontWeight.w600),
          ),
        ),
        for (final e in past)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Opacity(opacity: 0.7, child: EventTile(event: e)),
          ),
      ],
    ]);
  }
}

/// One programme in a list: date block, name, time and venue.
class EventTile extends StatelessWidget {
  const EventTile({super.key, required this.event});

  final PublicEvent event;

  @override
  Widget build(BuildContext context) {
    final d = event.startsAt;
    return OrgCard(
      onTap: () => openPublicEvent(context, event),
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
                    fontWeight: FontWeight.w600,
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
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                MetaText(icon: Icons.schedule_rounded, text: '${formatTime(d)} · ${event.venue}'),
                if (event.organiser.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  MetaText(icon: Icons.account_balance_rounded, text: event.organiser),
                ],
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  children: [
                    TextPill(text: relativeDay(d), color: OrgColors.info),
                    if (!event.isPublished)
                      const TextPill(text: 'Hidden', color: OrgColors.warning),
                  ],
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

void openPublicEvent(BuildContext context, PublicEvent event) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => PublicEventDetailScreen(eventId: event.id)),
  );
}

class PublicEventDetailScreen extends StatelessWidget {
  const PublicEventDetailScreen({super.key, required this.eventId});

  final String eventId;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return ListenableBuilder(
      listenable: PublicContent.instance,
      builder: (context, _) {
        final c = PublicContent.instance;
        final event = [...c.upcomingEvents, ...c.pastEvents].where((e) => e.id == eventId).firstOrNull;
        if (event == null) {
          return Scaffold(
            backgroundColor: OrgColors.background,
            appBar: AppBar(backgroundColor: OrgColors.background),
            body: const EmptyHint(
              icon: Icons.event_busy_rounded,
              message: 'This programme has been removed.',
            ),
          );
        }
        final d = event.startsAt;
        final mine = c.canEdit(event.unitId);
        final header = Padding(
          padding: EdgeInsets.fromLTRB(4, top + 2, 4, 0),
          child: Row(
            children: [
              IconButton(
                tooltip: tr('Back'),
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
              ),
              const Spacer(),
              if (mine)
                IconButton(
                  tooltip: tr('More'),
                  onPressed: () => showEventActions(context, event),
                  icon: const Icon(Icons.more_horiz_rounded, color: Colors.white),
                ),
            ],
          ),
        );
        final titleBlock = Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (event.organiser.isNotEmpty)
                Text(
                  event.organiser,
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 13),
                ),
              const SizedBox(height: 4),
              Text(
                event.title,
                style: const TextStyle(fontFamily: Pal.serifFont, fontFamilyFallback: Pal.serifFallback, letterSpacing: -0.3, 
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.w600,
                  height: 1.2,
                ),
              ),
            ],
          ),
        );
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle.light,
          child: Scaffold(
            backgroundColor: OrgColors.background,
            body: ListView(
              padding: EdgeInsets.zero,
              children: [
                ClipRRect(
                  borderRadius: const BorderRadius.vertical(bottom: Radius.circular(26)),
                  child: event.imagePath != null
                      ? Stack(
                          children: [
                            Positioned.fill(child: PublicImage(event.imagePath, cacheWidth: 1200)),
                            Positioned.fill(
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      Colors.black.withValues(alpha: 0.35),
                                      Colors.black.withValues(alpha: 0.75),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [header, const SizedBox(height: 90), titleBlock],
                            ),
                          ],
                        )
                      : DecoratedBox(
                          decoration: const BoxDecoration(gradient: OrgColors.header),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [header, titleBlock],
                          ),
                        ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (!event.isPublished)
                        const Padding(
                          padding: EdgeInsets.only(bottom: 12),
                          child: EmptyHint(
                            icon: Icons.visibility_off_rounded,
                            message: 'Hidden: only your committee’s secretary can see this.',
                          ),
                        ),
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
                      if (event.about.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        OrgCard(
                          child: Text(
                            event.about,
                            style: const TextStyle(color: OrgColors.text, fontSize: 14, height: 1.5),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

// ------------------------------------------------------------------ photos

class _PhotosTab extends StatelessWidget {
  const _PhotosTab();

  @override
  Widget build(BuildContext context) {
    final c = PublicContent.instance;
    final photos = [
      for (final p in c.photos)
        if (p.isPublished || c.canEdit(p.unitId)) p,
    ];
    final state = publicLoadState('No photos yet.', isEmpty: photos.isEmpty, icon: Icons.photo_library_outlined);
    return RefreshIndicator(
      color: OrgColors.brandRed,
      onRefresh: c.load,
      child: state != null
          ? ListView(physics: const AlwaysScrollableScrollPhysics(), children: [state])
          : GridView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(12, 12, 12, 96 + MediaQuery.paddingOf(context).bottom),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisSpacing: 6,
                crossAxisSpacing: 6,
              ),
              itemCount: photos.length,
              itemBuilder: (context, i) => GestureDetector(
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => GalleryViewer(photos: photos, initialIndex: i),
                )),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: PublicImage(photos[i].imagePath, cacheWidth: 360),
                ),
              ),
            ),
    );
  }
}
