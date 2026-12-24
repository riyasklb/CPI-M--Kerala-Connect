import 'dart:async';

import 'package:flutter/material.dart' hide Text;
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../backend/backend.dart';
import '../../l10n/l10n.dart';
import '../data/org_models.dart';
import '../data/org_repository.dart';
import '../org_ui.dart';
import 'top_toast.dart' show ToastKind;
import '../../home/party_style.dart' show Pal;

/// Member photos live in the private 'member-photos' bucket, at
/// <member id>/<random>.jpg. They are shown through short-lived signed links,
/// kept here so a photo is not fetched again while its link is good.
class MemberPhotos {
  MemberPhotos._();

  static const String bucket = 'member-photos';
  static final Map<String, ({String url, DateTime until})> _links = {};
  static final Map<String, Future<String?>> _pending = {};

  /// A link to show the photo, or null when it cannot be had (offline).
  static Future<String?> url(String path) {
    final known = _links[path];
    if (known != null && known.until.isAfter(DateTime.now())) return Future.value(known.url);
    return _pending[path] ??= () async {
      try {
        final url = await Backend.db.storage.from(bucket).createSignedUrl(path, 60 * 60 * 6);
        _links[path] = (url: url, until: DateTime.now().add(const Duration(hours: 5)));
        return url;
      } catch (_) {
        return null;
      } finally {
        _pending.remove(path);
      }
    }();
  }

  /// Picks a photo, uploads it, sets it on the member and removes the old one.
  static Future<void> pickAndSet(BuildContext context, Member member, ImageSource source) async {
    final XFile? file;
    try {
      file = await ImagePicker().pickImage(
        source: source,
        maxWidth: 900,
        maxHeight: 900,
        imageQuality: 82,
        preferredCameraDevice: CameraDevice.front,
      );
    } catch (_) {
      if (context.mounted) {
        showOrgSnack(context, tr('Could not open the camera or photos. Allow access in your phone settings.'));
      }
      return;
    }
    if (file == null) return;
    final bytes = await file.readAsBytes();
    final path = '${member.id}/${Backend.newId()}.jpg';
    if (context.mounted) showOrgSnack(context, tr('Saving your photo…'), kind: ToastKind.info);
    try {
      await Backend.db.storage.from(bucket).uploadBinary(
            path,
            bytes,
            fileOptions: const FileOptions(contentType: 'image/jpeg', upsert: false),
          );
      final old = await Backend.db.rpc('set_member_photo', params: {'p_member': member.id, 'p_path': path}) as String?;
      OrgRepository.instance.setMemberPhoto(member.id, path);
      if (old != null && old != path) {
        unawaited(Backend.db.storage.from(bucket).remove([old]).then((_) {}, onError: (_) {}));
        _links.remove(old);
      }
      if (context.mounted) showOrgSnack(context, tr('Photo saved.'));
    } on PostgrestException catch (e) {
      unawaited(Backend.db.storage.from(bucket).remove([path]).then((_) {}, onError: (_) {}));
      if (context.mounted) showOrgSnack(context, e.message);
    } catch (_) {
      if (context.mounted) showOrgSnack(context, tr('Could not save the photo. Check your connection.'));
    }
  }

  static Future<void> remove(BuildContext context, Member member) async {
    try {
      final old = await Backend.db.rpc('set_member_photo', params: {'p_member': member.id, 'p_path': null}) as String?;
      OrgRepository.instance.setMemberPhoto(member.id, null);
      if (old != null) {
        unawaited(Backend.db.storage.from(bucket).remove([old]).then((_) {}, onError: (_) {}));
        _links.remove(old);
      }
      if (context.mounted) showOrgSnack(context, tr('Photo removed.'));
    } catch (_) {
      if (context.mounted) showOrgSnack(context, tr('Could not remove the photo. Check your connection.'));
    }
  }
}

/// A member's photo filling its box, with [fallback] while it loads or when
/// there is none.
class MemberPhotoImage extends StatelessWidget {
  const MemberPhotoImage({super.key, required this.path, required this.fallback, this.cacheWidth, this.fit = BoxFit.cover});

  final String path;
  final Widget fallback;
  final int? cacheWidth;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String?>(
      future: MemberPhotos.url(path),
      builder: (context, snap) {
        final url = snap.data;
        if (url == null) return fallback;
        return Image.network(
          url,
          fit: fit,
          cacheWidth: cacheWidth,
          gaplessPlayback: true,
          errorBuilder: (_, __, ___) => fallback,
          loadingBuilder: (context, child, progress) => progress == null ? child : fallback,
        );
      },
    );
  }
}

/// The photo full screen, to pinch and zoom.
void showMemberPhoto(BuildContext context, Member member) {
  final path = member.photoPath;
  if (path == null) return;
  Navigator.of(context).push(PageRouteBuilder<void>(
    opaque: false,
    barrierColor: Colors.black,
    pageBuilder: (context, _, __) => _PhotoViewer(member: member, path: path),
    transitionsBuilder: (context, a, _, child) => FadeTransition(opacity: a, child: child),
  ));
}

class _PhotoViewer extends StatelessWidget {
  const _PhotoViewer({required this.member, required this.path});

  final Member member;
  final String path;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          Positioned.fill(
            child: InteractiveViewer(
              minScale: 1,
              maxScale: 5,
              child: Center(
                child: Hero(
                  tag: 'member-photo-${member.id}',
                  child: MemberPhotoImage(
                    path: path,
                    fit: BoxFit.contain,
                    fallback: const Center(child: CircularProgressIndicator(color: Colors.white)),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 8,
            right: 16,
            top: top + 6,
            child: Row(
              children: [
                IconButton(
                  tooltip: tr('Close'),
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded, color: Colors.white, size: 28),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(member.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontFamily: Pal.serifFont, fontFamilyFallback: Pal.serifFallback, letterSpacing: -0.3, color: Colors.white, fontSize: 17, fontWeight: FontWeight.w600)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Take, choose, view or remove a member's photo.
Future<void> showPhotoOptions(BuildContext context, Member member) {
  final has = member.photoPath != null;
  return showOrgSheet<void>(
    context,
    OrgSheet(
      title: has ? 'Profile photo' : 'Add a profile photo',
      subtitle: 'Seen by party members who can see this profile.',
      children: [
        _Option(
          icon: Icons.photo_camera_rounded,
          label: 'Take a photo',
          onTap: () {
            Navigator.pop(context);
            MemberPhotos.pickAndSet(context, member, ImageSource.camera);
          },
        ),
        _Option(
          icon: Icons.photo_library_rounded,
          label: 'Choose from gallery',
          onTap: () {
            Navigator.pop(context);
            MemberPhotos.pickAndSet(context, member, ImageSource.gallery);
          },
        ),
        if (has) ...[
          _Option(
            icon: Icons.fullscreen_rounded,
            label: 'View photo',
            onTap: () {
              Navigator.pop(context);
              showMemberPhoto(context, member);
            },
          ),
          _Option(
            icon: Icons.delete_outline_rounded,
            label: 'Remove photo',
            danger: true,
            onTap: () {
              Navigator.pop(context);
              MemberPhotos.remove(context, member);
            },
          ),
        ],
      ],
    ),
  );
}

class _Option extends StatelessWidget {
  const _Option({required this.icon, required this.label, required this.onTap, this.danger = false});

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final color = danger ? OrgColors.brandRed : OrgColors.text;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: OrgCard(
        onTap: onTap,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(shape: BoxShape.circle, color: OrgColors.brandRed.withValues(alpha: 0.10)),
              child: Icon(icon, color: OrgColors.brandRed, size: 20),
            ),
            const SizedBox(width: 14),
            Expanded(child: Text(label, style: TextStyle(color: color, fontSize: 15, fontWeight: FontWeight.w600))),
            const Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
          ],
        ),
      ),
    );
  }
}
