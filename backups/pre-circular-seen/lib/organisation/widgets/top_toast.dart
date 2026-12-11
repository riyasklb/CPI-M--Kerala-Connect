import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../../l10n/l10n.dart';

/// What a toast is telling the person; sets its colour and icon.
enum ToastKind { success, error, info, circular }

/// The app's navigator, so a toast can appear from anywhere (background
/// saves included), above every screen and sheet.
final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

OverlayEntry? _current;
GlobalKey<_TopToastState>? _currentKey;

/// A message that drops in from the top, stays a few seconds and slides
/// away. Swipe it up to close it early; tap it to run [onAction] (or close).
/// One at a time: a new toast replaces the one on screen.
void showTopToast(
  String message, {
  String? title,
  ToastKind kind = ToastKind.success,
  IconData? icon,
  String? actionLabel,
  VoidCallback? onAction,
  Duration? duration,
  BuildContext? context,
}) {
  final overlay = appNavigatorKey.currentState?.overlay ??
      (context != null && context.mounted ? Overlay.maybeOf(context, rootOverlay: true) : null);
  if (overlay == null) return;

  // Close the one showing now, at once.
  _currentKey?.currentState?._closeNow();
  _current?.remove();

  final key = GlobalKey<_TopToastState>();
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _TopToast(
      key: key,
      message: message,
      title: title,
      kind: kind,
      icon: icon,
      actionLabel: actionLabel,
      onAction: onAction,
      duration: duration ?? Duration(milliseconds: actionLabel != null ? 6000 : 3600),
      onGone: () {
        if (identical(_current, entry)) {
          _current = null;
          _currentKey = null;
        }
        if (entry.mounted) entry.remove();
      },
    ),
  );
  _current = entry;
  _currentKey = key;
  overlay.insert(entry);
  switch (kind) {
    case ToastKind.error:
      HapticFeedback.heavyImpact();
    case ToastKind.circular:
      HapticFeedback.mediumImpact();
    case ToastKind.success:
    case ToastKind.info:
      HapticFeedback.lightImpact();
  }
}

/// Picks a kind from the wording when the caller did not say: messages
/// about something that went wrong or still needs doing are errors.
ToastKind guessToastKind(String message) {
  final m = message.toLowerCase();
  const problems = [
    'could not',
    'cannot',
    "can't",
    'please ',
    'not valid',
    'no internet',
    'check your connection',
    'larger than',
    'at most',
    'wait for',
    'not allowed',
    'only ',
    'is not ',
    'already',
    'choose ',
    'write ',
    'give ',
    'say briefly',
    'nothing has changed',
    'refused',
    'failed',
  ];
  return problems.any(m.contains) ? ToastKind.error : ToastKind.success;
}

class _TopToast extends StatefulWidget {
  const _TopToast({
    super.key,
    required this.message,
    required this.kind,
    required this.duration,
    required this.onGone,
    this.title,
    this.icon,
    this.actionLabel,
    this.onAction,
  });

  final String message;
  final String? title;
  final ToastKind kind;
  final IconData? icon;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Duration duration;
  final VoidCallback onGone;

  @override
  State<_TopToast> createState() => _TopToastState();
}

class _TopToastState extends State<_TopToast> with TickerProviderStateMixin {
  late final AnimationController _show =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 380), reverseDuration: const Duration(milliseconds: 240));
  late final AnimationController _timer = AnimationController(vsync: this, duration: widget.duration);
  double _drag = 0;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    _show.forward();
    _timer
      ..addStatusListener((s) {
        if (s == AnimationStatus.completed) _close();
      })
      ..forward();
  }

  @override
  void dispose() {
    _show.dispose();
    _timer.dispose();
    super.dispose();
  }

  Future<void> _close() async {
    if (_closing || !mounted) return;
    _closing = true;
    _timer.stop();
    await _show.reverse();
    widget.onGone();
  }

  void _closeNow() {
    _closing = true;
    _timer.stop();
  }

  ({Color accent, Color soft, IconData icon}) get _style => switch (widget.kind) {
        ToastKind.success => (accent: const Color(0xFF1E8E4E), soft: const Color(0xFFE6F4EC), icon: Icons.check_rounded),
        ToastKind.error => (accent: const Color(0xFFC81212), soft: const Color(0xFFFCE8E8), icon: Icons.error_outline_rounded),
        ToastKind.info => (accent: const Color(0xFF2563A8), soft: const Color(0xFFE7EFF8), icon: Icons.info_outline_rounded),
        ToastKind.circular => (accent: const Color(0xFFB80A0A), soft: const Color(0xFFFFF1D6), icon: Icons.mark_email_unread_rounded),
      };

  @override
  Widget build(BuildContext context) {
    final s = _style;
    final top = MediaQuery.paddingOf(context).top;
    final special = widget.kind == ToastKind.circular;
    final curve = CurvedAnimation(parent: _show, curve: Curves.easeOutBack, reverseCurve: Curves.easeIn);
    return Positioned(
      top: top + 8,
      left: 12,
      right: 12,
      child: AnimatedBuilder(
        animation: curve,
        builder: (context, child) => Transform.translate(
          offset: Offset(0, (1 - curve.value) * -(top + 110) + _drag),
          child: Opacity(opacity: _show.value.clamp(0.0, 1.0), child: child),
        ),
        child: GestureDetector(
          onVerticalDragUpdate: (d) {
            setState(() => _drag = (_drag + d.delta.dy).clamp(-140.0, 14.0));
          },
          onVerticalDragEnd: (d) {
            if (_drag < -24 || (d.primaryVelocity ?? 0) < -300) {
              _close();
            } else {
              setState(() => _drag = 0);
            }
          },
          onTap: () {
            widget.onAction?.call();
            _close();
          },
          child: Material(
            color: Colors.transparent,
            child: Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                color: special ? null : Colors.white,
                gradient: special
                    ? const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFF5D0000), Color(0xFF8E0606), Color(0xFFB80A0A)],
                      )
                    : null,
                border: special ? null : Border.all(color: s.accent.withValues(alpha: 0.18)),
                boxShadow: [
                  BoxShadow(
                    color: (special ? const Color(0xFF5D0000) : Colors.black).withValues(alpha: special ? 0.35 : 0.14),
                    blurRadius: 24,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 12, 10, 11),
                    child: Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: special ? Colors.white.withValues(alpha: 0.16) : s.soft,
                          ),
                          child: Icon(
                            widget.icon ?? s.icon,
                            size: 21,
                            color: special ? const Color(0xFFFFD27A) : s.accent,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (widget.title != null)
                                Text(
                                  widget.title!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: special ? const Color(0xFFFFD27A) : s.accent,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: special ? 0.6 : 0,
                                  ),
                                ),
                              Text(
                                widget.message,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: special ? Colors.white : const Color(0xFF1E1F22),
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  height: 1.3,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (widget.actionLabel != null) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: special ? Colors.white : s.accent,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              widget.actionLabel!,
                              style: TextStyle(
                                color: special ? const Color(0xFF8E0606) : Colors.white,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ] else
                          Padding(
                            padding: const EdgeInsets.only(left: 4),
                            child: Icon(
                              Icons.close_rounded,
                              size: 18,
                              color: special ? Colors.white70 : const Color(0xFF9A8F8F),
                            ),
                          ),
                      ],
                    ),
                  ),
                  // Time left before it goes.
                  AnimatedBuilder(
                    animation: _timer,
                    builder: (context, _) => Align(
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: 1 - _timer.value,
                        child: Container(
                          height: 3,
                          color: special ? const Color(0xFFFFD27A) : s.accent.withValues(alpha: 0.7),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
