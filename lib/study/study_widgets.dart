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

/// A book-like cover: the section colour with a soft sheen, a spine line
/// and the first letters of the title.
class StudyCover extends StatelessWidget {
  const StudyCover({super.key, required this.item, this.width = 52, this.height = 70});

  final StudyItem item;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = item.section.color;
    final words = item.title.replaceAll(RegExp(r'[:—\-–]'), ' ').split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    final label = words.take(2).join(' ');
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color.lerp(c, Colors.white, 0.08)!, Color.lerp(c, Colors.black, 0.35)!],
        ),
        boxShadow: [BoxShadow(color: c.withValues(alpha: 0.28), blurRadius: 8, offset: const Offset(2, 4))],
      ),
      child: Stack(
        children: [
          Positioned(left: 5, top: 0, bottom: 0, child: Container(width: 1.2, color: Colors.white.withValues(alpha: 0.25))),
          Positioned(
            left: 9,
            right: 4,
            bottom: 6,
            child: m.Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.clip,
              style: TextStyle(color: Colors.white, fontSize: width * 0.16, fontWeight: FontWeight.w800, height: 1.1),
            ),
          ),
          Positioned(
            right: 5,
            top: 6,
            child: Icon(item.kind.icon, color: Colors.white.withValues(alpha: 0.55), size: width * 0.24),
          ),
        ],
      ),
    );
  }
}

/// A small coloured label for a section.
class SectionPill extends StatelessWidget {
  const SectionPill({super.key, required this.section, this.short = true});

  final StudySection section;
  final bool short;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: section.color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        short ? section.short : section.label,
        style: TextStyle(color: section.color, fontSize: 11, fontWeight: FontWeight.w800),
      ),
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

/// "PDF", "Web link", ... as a small outlined tag.
class FormatTag extends StatelessWidget {
  const FormatTag({super.key, required this.text, this.color = Pal.red});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: color.withValues(alpha: 0.45)),
        color: color.withValues(alpha: 0.05),
      ),
      child: Text(text, style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 0.3)),
    );
  }
}

/// One item in a list: cover, title, author and language, format, and a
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
    final meta = [
      if (item.author.isNotEmpty) item.author,
      if (item.subtype != null && item.section.subtypeLabel(item.subtype).isNotEmpty) tr(item.section.subtypeLabel(item.subtype)),
      tr(studyLanguage(item.language)),
      if (item.year != null) '${item.year}',
    ].join(' · ');
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            StudyCover(item: item),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (showSection) ...[SectionPill(section: item.section), const SizedBox(height: 5)],
                  m.Text(item.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Pal.ink, fontSize: 15, fontWeight: FontWeight.w800, height: 1.3)),
                  const SizedBox(height: 3),
                  m.Text(meta, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Pal.muted, fontSize: 12)),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      FormatTag(text: tr(item.kind.label).toUpperCase(), color: item.section.color),
                      if (item.pageCount != null) ...[
                        const SizedBox(width: 8),
                        Text('${item.pageCount} pages', style: const TextStyle(color: Pal.muted, fontSize: 11)),
                      ],
                      if (showStatus) ...[const SizedBox(width: 8), StatusPill(status: item.status)],
                    ],
                  ),
                ],
              ),
            ),
            if (!showStatus)
              IconButton(
                tooltip: tr(saved ? 'Saved' : 'Save'),
                onPressed: () => store.toggleSave(item),
                icon: Icon(saved ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
                    color: saved ? Pal.red : Pal.muted),
              ),
          ],
        ),
      ),
    );
  }
}

/// Where an item came from: the committee and when.
String studyFrom(StudyItem i) {
  final repo = OrgRepository.instance;
  final unit = repo.hasUnit(i.unitId) ? repo.unit(i.unitId).name : '';
  final who = i.submittedBy != null && repo.hasMember(i.submittedBy!) ? repo.member(i.submittedBy!).name : '';
  return [if (who.isNotEmpty) who, if (unit.isNotEmpty) unit, relativeDay(i.createdAt)].join(' · ');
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
          Container(
            width: 64,
            height: 64,
            decoration: const BoxDecoration(color: Pal.cream, shape: BoxShape.circle),
            child: Icon(icon, color: Pal.muted, size: 30),
          ),
          const SizedBox(height: 14),
          Text(title, textAlign: TextAlign.center, style: Pal.serif(size: 18)),
          if (message != null) ...[
            const SizedBox(height: 6),
            Text(message!, textAlign: TextAlign.center, style: const TextStyle(color: Pal.muted, fontSize: 13, height: 1.4)),
          ],
        ],
      ),
    );
  }
}
