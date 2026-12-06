import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../backend/backend.dart';
import '../data/org_models.dart';
import '../data/org_repository.dart';
import '../data/org_session.dart';
import '../org_routes.dart';
import '../org_ui.dart';
import '../utils/org_format.dart';
import 'circular_card.dart';
import '../../l10n/l10n.dart';

// Attachments, sharing and the "new circular" banner, shared by the
// circular screens, Home and the Party dashboard.

// ------------------------------------------------------------- new circulars

/// State circulars for the signed-in secretary's committee that they have
/// not opened yet, newest first.
List<Circular> newCircularsForMe() {
  final repo = OrgRepository.instance;
  final s = OrgSession.instance;
  if (s.isGuest || !s.isSecretary || !repo.hasUnit(s.unitId)) return const [];
  return [
    for (final c in repo.allCirculars())
      if (c.fromUnitId == repo.root.id && c.targetIds.contains(s.unitId) && !circularSeenBy(c, s.unitId)) c,
  ];
}

/// "New circular from the State Committee", for Home and the dashboard.
/// Shows nothing when everything has been read.
class NewCircularBanner extends StatelessWidget {
  const NewCircularBanner({super.key, this.padding = EdgeInsets.zero});

  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([OrgRepository.instance, OrgSession.instance]),
      builder: (context, _) {
        final fresh = newCircularsForMe();
        if (fresh.isEmpty) return const SizedBox.shrink();
        final c = fresh.first;
        final more = fresh.length - 1;
        return Padding(
          padding: padding,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: () => openCircular(context, c.id),
              child: Ink(
                padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: c.isUrgent
                        ? const [Color(0xFF7A0000), Color(0xFFD41616)]
                        : const [Color(0xFF5D0000), Color(0xFFB80A0A)],
                  ),
                  boxShadow: [
                    BoxShadow(color: OrgColors.brandRed.withValues(alpha: 0.3), blurRadius: 16, offset: const Offset(0, 6)),
                  ],
                ),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withValues(alpha: 0.16),
                      ),
                      child: const Icon(Icons.mark_email_unread_rounded, color: Colors.white, size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  fresh.length == 1 ? 'NEW CIRCULAR' : '${fresh.length} NEW CIRCULARS',
                                  style: const TextStyle(
                                    color: Color(0xFFFFD27A),
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.8,
                                  ),
                                ),
                              ),
                              if (c.isUrgent) ...[
                                const SizedBox(width: 6),
                                const UrgentPill(onDark: true),
                              ],
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(
                            c.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontSize: 14.5, fontWeight: FontWeight.w800, height: 1.25),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            [
                              'State Committee',
                              if (c.refNo.isNotEmpty) c.refNo,
                              if (more > 0) '+$more more',
                            ].join(' · '),
                            style: TextStyle(color: Colors.white.withValues(alpha: 0.78), fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right_rounded, color: Colors.white),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

// --------------------------------------------------------------- attachments

IconData attachmentIcon(CircularAttachment a) =>
    a.isPdf ? Icons.picture_as_pdf_rounded : a.isImage ? Icons.image_rounded : Icons.insert_drive_file_rounded;

/// Opens an attached file: photos in the app, PDFs in the phone's viewer.
Future<void> openCircularAttachment(BuildContext context, CircularAttachment a) async {
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context);
  final url = await Backend.circularFileUrl(a.path);
  if (url == null) {
    messenger.showSnackBar(SnackBar(content: Text(tr('Could not open the file. Check your connection.'))));
    return;
  }
  if (a.isImage) {
    await navigator.push(MaterialPageRoute<void>(builder: (_) => _PhotoViewer(url: url, name: a.name)));
    return;
  }
  final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.inAppBrowserView);
  if (!ok) messenger.showSnackBar(SnackBar(content: Text(tr('Could not open the file. Check your connection.'))));
}

/// A file in a list: icon, name, size; tap to open, or remove (when
/// [onRemove] is given).
class AttachmentTile extends StatelessWidget {
  const AttachmentTile({super.key, required this.attachment, this.onTap, this.onRemove, this.uploading = false});

  final CircularAttachment attachment;
  final VoidCallback? onTap;
  final VoidCallback? onRemove;
  final bool uploading;

  @override
  Widget build(BuildContext context) {
    final a = attachment;
    final color = a.isPdf ? const Color(0xFFC62828) : const Color(0xFF2563A8);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: const Color(0xFFFCF8F8),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: uploading ? null : onTap,
          child: Container(
            padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: OrgColors.line),
            ),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: uploading
                      ? Padding(
                          padding: const EdgeInsets.all(10),
                          child: CircularProgressIndicator(strokeWidth: 2, color: color),
                        )
                      : Icon(attachmentIcon(a), color: color, size: 20),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        a.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: OrgColors.text, fontSize: 13.5, fontWeight: FontWeight.w700),
                      ),
                      Text(
                        uploading
                            ? tr('Uploading…')
                            : [a.isPdf ? 'PDF' : tr('Photo'), if (a.sizeText.isNotEmpty) a.sizeText].join(' · '),
                        style: const TextStyle(color: OrgColors.muted, fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
                if (onRemove != null && !uploading)
                  IconButton(
                    tooltip: tr('Remove'),
                    onPressed: onRemove,
                    icon: const Icon(Icons.close_rounded, size: 19, color: OrgColors.muted),
                  )
                else if (onTap != null && !uploading)
                  const Padding(
                    padding: EdgeInsets.only(right: 6),
                    child: Icon(Icons.open_in_new_rounded, size: 18, color: OrgColors.muted),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PhotoViewer extends StatelessWidget {
  const _PhotoViewer({required this.url, required this.name});

  final String url;
  final String name;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(name, style: const TextStyle(fontSize: 15)),
      ),
      body: Center(
        child: InteractiveViewer(
          maxScale: 5,
          child: Image.network(
            url,
            fit: BoxFit.contain,
            loadingBuilder: (context, child, progress) => progress == null
                ? child
                : const CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
            errorBuilder: (context, _, __) => const Icon(Icons.broken_image_outlined, color: Colors.white54, size: 48),
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------- sharing

/// The circular as plain text, for WhatsApp or anywhere else.
String circularShareText(Circular c) {
  final lines = [
    if (c.isSample) '[SAMPLE – made up to show the app; not a real directive]',
    'CPI(M) Kerala State Committee',
    [if (c.refNo.isNotEmpty) 'Circular ${c.refNo}', formatDate(c.issuedAt)].join(' · '),
    '',
    if (c.isUrgent) '*URGENT*',
    '*${c.title}*',
    '',
    c.body,
    '',
    'Complete by ${formatDate(c.dueBy)}.',
    if (c.attachments.isNotEmpty)
      '${c.attachments.length == 1 ? '1 attachment' : '${c.attachments.length} attachments'} in the CPI(M) Kerala Connect app.',
  ];
  return lines.join('\n');
}

/// WhatsApp, the phone's share sheet, or copy.
Future<void> shareCircular(BuildContext context, Circular c) async {
  final text = circularShareText(c);
  final messenger = ScaffoldMessenger.of(context);
  final box = context.findRenderObject() as RenderBox?;
  final origin = box == null ? null : box.localToGlobal(Offset.zero) & box.size;
  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: OrgColors.background,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (sheet) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 10),
          const SheetHandle(),
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 12, 20, 2),
            child: Text(
              'Share this circular',
              style: TextStyle(color: OrgColors.text, fontSize: 18, fontWeight: FontWeight.w800),
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text(
              'Sends the text. Attached files stay in the app.',
              style: TextStyle(color: OrgColors.muted, fontSize: 12.5),
            ),
          ),
          ListTile(
            leading: const _ShareIcon(icon: Icons.chat_rounded, color: Color(0xFF1FA855)),
            title: const Text('WhatsApp', style: TextStyle(fontWeight: FontWeight.w700)),
            subtitle: const Text('Choose a chat or group'),
            onTap: () async {
              Navigator.of(sheet).pop();
              final ok = await launchUrl(
                Uri.parse('https://wa.me/?text=${Uri.encodeComponent(text)}'),
                mode: LaunchMode.externalApplication,
              );
              if (!ok) messenger.showSnackBar(SnackBar(content: Text(tr('WhatsApp is not installed on this phone.'))));
            },
          ),
          ListTile(
            leading: const _ShareIcon(icon: Icons.ios_share_rounded, color: Color(0xFF2563A8)),
            title: const Text('Other apps', style: TextStyle(fontWeight: FontWeight.w700)),
            subtitle: const Text('Messages, email, Telegram…'),
            onTap: () async {
              Navigator.of(sheet).pop();
              await SharePlus.instance.share(
                ShareParams(text: text, subject: c.title, sharePositionOrigin: origin),
              );
            },
          ),
          ListTile(
            leading: const _ShareIcon(icon: Icons.copy_rounded, color: OrgColors.brandRed),
            title: const Text('Copy text', style: TextStyle(fontWeight: FontWeight.w700)),
            onTap: () async {
              Navigator.of(sheet).pop();
              await Clipboard.setData(ClipboardData(text: text));
              messenger.showSnackBar(SnackBar(content: Text(tr('Circular text copied.'))));
            },
          ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
}

class _ShareIcon extends StatelessWidget {
  const _ShareIcon({required this.icon, required this.color});

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(shape: BoxShape.circle, color: color.withValues(alpha: 0.12)),
      child: Icon(icon, color: color, size: 20),
    );
  }
}
