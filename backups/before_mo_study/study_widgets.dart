import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;

import '../home/party_style.dart';
import '../l10n/l10n.dart';
import '../organisation/data/org_repository.dart';
import '../organisation/utils/org_format.dart';
import 'study_models.dart';
import 'study_store.dart';

String studyLanguage(String code) => switch (code) {
      'en' => 'English',
      'ml' => 'Malayalam',
      _ => 'Other',
    };

String studySize(int? bytes) {
  if (bytes == null || bytes <= 0) return '';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).round()} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

/// The Study Centre's own tones: a deep oxblood for the masthead and main
/// actions, gold foil for the one fine accent, and a cloth colour per
/// section for the book covers.
class StudyTone {
  StudyTone._();

  static const Color oxblood = Color(0xFF4A0A0F);
  static const Color oxbloodSoft = Color(0xFF6B1218);
  static const Color foil = Color(0xFFC29A52);
  static const Color foilLight = Color(0xFFE6CB8F);
  static const Color rule = Color(0xFFE6D8CC);
  static const double gutter = 22;

  static Color cloth(StudySection s) => switch (s) {
        StudySection.books => const Color(0xFF6B1218),
        StudySection.news => const Color(0xFF1E3550),
        StudySection.learning => const Color(0xFF3F2A4E),
        StudySection.history => const Color(0xFF4F3A22),
      };

  /// Secondary text joined plainly, with commas.
  static String meta(Iterable<String> parts) => parts.where((p) => p.isNotEmpty).join(', ');
}

/// A cloth-bound book: the section's cloth, a darker spine, a fine gold
/// frame and the title stamped in gold. Small covers carry the first letter.
class StudyCover extends StatelessWidget {
  const StudyCover({super.key, required this.item, this.width = 52, this.height = 70});

  final StudyItem item;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final cloth = StudyTone.cloth(item.section);
    final spine = width * 0.11;
    final big = width >= 72;
    final initial = item.title.trim().isEmpty ? '' : item.title.trim().characters.first.toUpperCase();
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: cloth,
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(2),
          bottomLeft: Radius.circular(2),
          topRight: Radius.circular(5),
          bottomRight: Radius.circular(5),
        ),
        boxShadow: [
          BoxShadow(color: const Color(0xFF2A1208).withValues(alpha: 0.22), blurRadius: width * 0.16, offset: Offset(0, width * 0.07)),
          BoxShadow(color: const Color(0xFF2A1208).withValues(alpha: 0.10), blurRadius: 2, offset: const Offset(0, 1)),
        ],
      ),
      child: Stack(
        children: [
          // Spine and hinge.
          Positioned(left: 0, top: 0, bottom: 0, width: spine, child: ColoredBox(color: Colors.black.withValues(alpha: 0.24))),
          Positioned(left: spine, top: 0, bottom: 0, width: 0.8, child: ColoredBox(color: Colors.white.withValues(alpha: 0.14))),
          // Gold frame.
          Positioned(
            left: spine + width * 0.07,
            right: width * 0.08,
            top: height * 0.06,
            bottom: height * 0.06,
            child: Container(
              decoration: BoxDecoration(border: Border.all(color: StudyTone.foil.withValues(alpha: 0.75), width: big ? 0.9 : 0.7)),
              padding: EdgeInsets.symmetric(horizontal: width * 0.05, vertical: height * 0.07),
              child: big
                  ? Column(
                      children: [
                        Expanded(
                          child: Center(
                            child: m.Text(
                              item.title,
                              maxLines: 5,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: Pal.serif(size: width * 0.1, color: StudyTone.foilLight, weight: FontWeight.w600, height: 1.2)
                                  .copyWith(letterSpacing: 0),
                            ),
                          ),
                        ),
                        PartyStar(size: width * 0.08, color: StudyTone.foil),
                      ],
                    )
                  : Center(
                      child: m.Text(
                        initial,
                        style: Pal.serif(size: width * 0.36, color: StudyTone.foilLight, weight: FontWeight.w600, height: 1),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The section a thing belongs to: a small cloth mark and its name.
class SectionPill extends StatelessWidget {
  const SectionPill({super.key, required this.section, this.short = true});

  final StudySection section;
  final bool short;

  @override
  Widget build(BuildContext context) {
    final c = StudyTone.cloth(section);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 6, height: 9, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(1.5))),
        const SizedBox(width: 6),
        Text(short ? section.short : section.label,
            style: TextStyle(color: Color.lerp(c, Pal.muted, 0.25), fontSize: 11.5, fontWeight: FontWeight.w600)),
      ],
    );
  }
}

class StatusPill extends StatelessWidget {
  const StatusPill({super.key, required this.status});

  final StudyStatus status;

  @override
  Widget build(BuildContext context) {
    final (color, icon) = switch (status) {
      StudyStatus.pending => (Pal.gold, Icons.schedule_rounded),
      StudyStatus.approved => (const Color(0xFF1E8E4E), Icons.verified_rounded),
      StudyStatus.returned => (Pal.red, Icons.undo_rounded),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(99)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 4),
          Text(status.label, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }
}

/// "PDF", "Web link", ... as quiet text.
class FormatTag extends StatelessWidget {
  const FormatTag({super.key, required this.text, this.color = Pal.muted});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) =>
      Text(text, style: const TextStyle(color: Pal.muted, fontSize: 12, fontWeight: FontWeight.w500));
}

/// A section heading in the Study Centre: a serif title and, on the right,
/// an optional text action.
class StudyHeading extends StatelessWidget {
  const StudyHeading(this.title, {super.key, this.action, this.onAction});

  final String title;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Expanded(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: Pal.serif(size: 21, weight: FontWeight.w500))),
        if (action != null)
          GestureDetector(
            onTap: onAction,
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 0, 6),
              child: Text(action!, style: const TextStyle(color: StudyTone.oxbloodSoft, fontWeight: FontWeight.w600, fontSize: 13)),
            ),
          ),
      ],
    );
  }
}

/// A thin rule between rows.
class StudyRule extends StatelessWidget {
  const StudyRule({super.key, this.indent = 0});

  final double indent;

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(left: indent),
        child: const SizedBox(height: 1, width: double.infinity, child: ColoredBox(color: StudyTone.rule)),
      );
}

/// Books side by side on a shelf, scrolling sideways: cover, title and one
/// line under it, with an optional reading-progress line.
class StudyShelf extends StatelessWidget {
  const StudyShelf({super.key, required this.items, required this.onTap, this.caption, this.progress, this.gutter = StudyTone.gutter, this.coverWidth = 100});

  final List<StudyItem> items;
  final void Function(StudyItem) onTap;
  final String Function(StudyItem)? caption;
  final double? Function(StudyItem)? progress;

  /// Side margin before the first book and after the last.
  final double gutter;

  /// Width of each cover; the height follows a book's proportions.
  final double coverWidth;

  @override
  Widget build(BuildContext context) {
    final w = coverWidth;
    final h = (w * 1.38).roundToDouble();
    return SizedBox(
      height: h + 98,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.symmetric(horizontal: gutter),
        clipBehavior: Clip.none,
        itemCount: items.length,
        separatorBuilder: (_, __) => SizedBox(width: w < 95 ? 14 : 18),
        itemBuilder: (context, k) {
          final i = items[k];
          final p = progress?.call(i);
          final cap = caption?.call(i);
          return GestureDetector(
            onTap: () => onTap(i),
            behavior: HitTestBehavior.opaque,
            child: SizedBox(
              width: w,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  StudyCover(item: i, width: w, height: h),
                  if (p != null) ...[
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(1),
                      child: LinearProgressIndicator(value: p, minHeight: 2, backgroundColor: StudyTone.rule, color: StudyTone.oxbloodSoft),
                    ),
                  ],
                  const SizedBox(height: 9),
                  m.Text(i.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Pal.ink, fontSize: 12.5, fontWeight: FontWeight.w600, height: 1.3)),
                  if (cap != null && cap.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    m.Text(cap, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Pal.muted, fontSize: 11.5)),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// One item in a list: cover, title, who wrote it, and what it is, with a
/// bookmark (or its review status for the person who added it).
class StudyRow extends StatelessWidget {
  const StudyRow({super.key, required this.item, required this.onTap, this.showSection = false, this.showStatus = false});

  final StudyItem item;
  final VoidCallback onTap;
  final bool showSection;
  final bool showStatus;

  @override
  Widget build(BuildContext context) {
    final store = StudyStore.instance;
    final saved = store.isSaved(item.id);
    final sub = item.section.subtypeLabel(item.subtype);
    final what = StudyTone.meta([
      if (sub.isNotEmpty) tr(sub) else tr(item.kind.label),
      tr(studyLanguage(item.language)),
      if (item.year != null) '${item.year}',
      if (item.pageCount != null) tr('${item.pageCount} pages'),
    ]);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            StudyCover(item: item, width: 50, height: 68),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (showSection) ...[SectionPill(section: item.section), const SizedBox(height: 5)],
                  m.Text(item.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Pal.serif(size: 16, weight: FontWeight.w600, height: 1.28).copyWith(letterSpacing: -0.1)),
                  if (item.author.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    m.Text(item.author, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Pal.inkSoft, fontSize: 12.5)),
                  ],
                  const SizedBox(height: 3),
                  m.Text(what, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Pal.muted, fontSize: 12)),
                  if (showStatus) ...[const SizedBox(height: 7), StatusPill(status: item.status)],
                ],
              ),
            ),
            if (!showStatus)
              IconButton(
                tooltip: tr(saved ? 'Saved' : 'Save'),
                visualDensity: VisualDensity.compact,
                onPressed: () => store.toggleSave(item),
                icon: Icon(saved ? Icons.bookmark_rounded : Icons.bookmark_outline_rounded,
                    size: 21, color: saved ? StudyTone.oxbloodSoft : Pal.muted.withValues(alpha: 0.7)),
              ),
          ],
        ),
      ),
    );
  }
}

/// Rows with thin rules between them.
class StudyRows extends StatelessWidget {
  const StudyRows({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var k = 0; k < children.length; k++) ...[
            if (k > 0) const StudyRule(indent: 66),
            children[k],
          ],
        ],
      );
}

/// Where an item came from: the committee and when.
String studyFrom(StudyItem i) {
  final repo = OrgRepository.instance;
  final unit = repo.hasUnit(i.unitId) ? repo.unit(i.unitId).name : '';
  final who = i.submittedBy != null && repo.hasMember(i.submittedBy!) ? repo.member(i.submittedBy!).name : '';
  return StudyTone.meta([who, unit, relativeDay(i.createdAt)]);
}

class StudyEmpty extends StatelessWidget {
  const StudyEmpty({super.key, required this.icon, required this.title, this.message});

  final IconData icon;
  final String title;
  final String? message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 36, 28, 20),
      child: Column(
        children: [
          Icon(icon, color: StudyTone.foil, size: 30),
          const SizedBox(height: 14),
          Text(title, textAlign: TextAlign.center, style: Pal.serif(size: 20, weight: FontWeight.w500)),
          if (message != null) ...[
            const SizedBox(height: 6),
            Text(message!, textAlign: TextAlign.center, style: const TextStyle(color: Pal.muted, fontSize: 13, height: 1.4)),
          ],
        ],
      ),
    );
  }
}
