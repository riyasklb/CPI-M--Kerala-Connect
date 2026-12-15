import 'package:flutter/material.dart';
import 'package:skeletonizer/skeletonizer.dart';

import 'media_store.dart';

// Loading states for the Media Centre, made with skeletonizer: the real
// card and row widgets are drawn with placeholder data and turned into
// shimmering bones, so the loading screen always has the same shape as the
// screen that follows.

/// A warm shimmer in the app's ivory palette (not the package's grey).
const PaintingEffect mediaShimmer = ShimmerEffect(
  baseColor: Color(0xFFEFE2D6),
  highlightColor: Color(0xFFFBF5EF),
  duration: Duration(milliseconds: 1400),
);

/// Shows [child] (built from placeholder data) as a shimmering skeleton.
/// Nothing in it can be tapped.
class MediaSkeleton extends StatelessWidget {
  const MediaSkeleton({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Skeletonizer(effect: mediaShimmer, child: child),
    );
  }
}

/// [words] placeholder words, so text bones wrap like real text.
String fakeText(int words) => List.filled(words, 'Loading').join(' ');

/// A placeholder post with the shape of a real poster post.
MediaPost fakePost(int i) => MediaPost(
      id: 'skeleton-$i',
      unitId: '',
      unitName: fakeText(3),
      unitLevel: 'state',
      kind: MediaKind.poster,
      caption: fakeText(i.isEven ? 16 : 9),
      publishAt: DateTime.now(),
      members: 100,
      openedCount: 60,
      sharedCount: 40,
    );

/// A placeholder audience line for + Post.
MediaAudience get fakeAudience => MediaAudience(unitName: fakeText(4), level: 'local', members: 100);
