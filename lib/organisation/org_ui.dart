export 'widgets/skeleton.dart';
export 'widgets/refresh_list.dart';
import 'widgets/member_photo.dart' show MemberPhotoImage;
import 'package:flutter/material.dart' hide Text;

import '../home/public_content.dart' show PublicContent, PublicImage;
import 'data/org_models.dart';
import 'widgets/luxe.dart';
import 'widgets/top_toast.dart';
import '../l10n/l10n.dart';

/// Colours matched to the home screen.
class OrgColors {
  OrgColors._();

  static const Color brandRed = Color(0xFFB3121B);
  static const Color deepRed = Color(0xFF7E0A0F);
  /// The page behind everything.
  static const Color background = Color(0xFFFFFFFF);
  static const Color cardTop = Color(0xFFFFFFFF);
  static const Color card = Color(0xFFFFFFFF);

  /// The fine edge that lifts a white card off the white page.
  static const Color cardEdge = Color(0xFFEFE8E4);

  /// Boxes inside a card.
  static const Color fill = Color(0xFFF7F3F1);
  static const Color line = Color(0xFFEBDDD2);
  static const Color text = Color(0xFF17110F);
  static const Color muted = Color(0xFF6F625B);
  static const Color success = Color(0xFF1E8E4E);
  static const Color warning = Color(0xFFC77700);
  static const Color info = Color(0xFF2563A8);

  static const LinearGradient header = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    // Deep party red, as on the committee card.
    colors: [Color(0xFF6E070C), Color(0xFF960C13), Color(0xFFC21A22)],
  );
}

extension OrgLevelStyle on OrgLevel {
  Color get color => switch (this) {
        OrgLevel.state => const Color(0xFF7A0404),
        OrgLevel.district => const Color(0xFFB80A0A),
        OrgLevel.area => const Color(0xFFCF5215),
        OrgLevel.local => const Color(0xFF9E2F6E),
        OrgLevel.branch => const Color(0xFF2D6A8F),
      };

  IconData get icon => switch (this) {
        OrgLevel.state => Icons.account_balance_rounded,
        OrgLevel.district => Icons.location_city_rounded,
        OrgLevel.area => Icons.apartment_rounded,
        OrgLevel.local => Icons.groups_rounded,
        OrgLevel.branch => Icons.home_rounded,
      };
}

extension ActionStatusStyle on ActionStatus {
  Color get color => switch (this) {
        ActionStatus.open => OrgColors.warning,
        ActionStatus.inProgress => OrgColors.info,
        ActionStatus.done => OrgColors.success,
      };

  IconData get icon => switch (this) {
        ActionStatus.open => Icons.radio_button_unchecked_rounded,
        ActionStatus.inProgress => Icons.timelapse_rounded,
        ActionStatus.done => Icons.check_circle_rounded,
      };
}

/// The app's text field look: soft off-white fill, rounded, a muted icon
/// that turns red with the label when the field is in use.
InputDecoration orgInput(String label, {String? hint, IconData? icon}) {
  OutlineInputBorder border(Color color, double width) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: color, width: width),
      );
  Color stateColor(Set<WidgetState> states, Color normal) {
    if (states.contains(WidgetState.error)) return OrgColors.brandRed;
    if (states.contains(WidgetState.focused)) return OrgColors.brandRed;
    return normal;
  }

  return InputDecoration(
    labelText: tr(label),
    hintText: trn(hint),
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
    labelStyle: const TextStyle(color: OrgColors.muted, fontSize: 14.5),
    floatingLabelStyle: WidgetStateTextStyle.resolveWith(
      (states) => TextStyle(
        color: stateColor(states, OrgColors.muted),
        fontSize: 13,
        fontWeight: FontWeight.w600,
      ),
    ),
    hintStyle: const TextStyle(color: Color(0xFFA89A9A), fontSize: 14),
    errorStyle: const TextStyle(color: OrgColors.brandRed, fontSize: 12),
    prefixIcon: icon == null ? null : Icon(icon, size: 21),
    prefixIconColor: WidgetStateColor.resolveWith(
      (states) => stateColor(states, const Color(0xFF8A7B7C)),
    ),
    prefixIconConstraints: const BoxConstraints(minWidth: 46, minHeight: 46),
    filled: true,
    fillColor: const Color(0xFFFFFFFF),
    border: border(OrgColors.line, 1),
    enabledBorder: border(OrgColors.line, 1),
    focusedBorder: border(OrgColors.brandRed, 1.6),
    errorBorder: border(OrgColors.brandRed, 1.2),
    focusedErrorBorder: border(OrgColors.brandRed, 1.6),
  );
}

final ButtonStyle orgFilledButton = FilledButton.styleFrom(
  backgroundColor: OrgColors.brandRed,
  foregroundColor: Colors.white,
  minimumSize: const Size.fromHeight(50),
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
  textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
);

/// A short message at the top of the screen (see [showTopToast]). The kind
/// (done, problem, information) is read from the wording unless given.
void showOrgSnack(BuildContext context, String message, {ToastKind? kind, String? title}) {
  showTopToast(message, kind: kind ?? guessToastKind(message), title: title, context: context);
}

Future<T?> showOrgSheet<T>(BuildContext context, Widget child) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: OrgColors.background,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => child,
  );
}

/// Rounded card with the same soft gradient and shadow as the home screen.
class OrgCard extends StatelessWidget {
  const OrgCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(14),
    this.borderColor,
  });

  final Widget child;
  final Color? borderColor;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(18);
    // The shadow sits outside the Material: drawn inside the Ink it is cut
    // to the Material's square bounds and shows as a pale box.
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF7A3A2A).withValues(alpha: 0.08),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          splashColor: Colors.transparent,
          highlightColor: OrgColors.brandRed.withValues(alpha: 0.04),
          child: Ink(
            decoration: BoxDecoration(
              borderRadius: radius,
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [OrgColors.cardTop, OrgColors.card],
              ),
              border: Border.all(
                color: borderColor ?? OrgColors.cardEdge,
                width: borderColor == null ? 1 : 1.6,
              ),
            ),
            child: Padding(padding: padding, child: child),
          ),
        ),
      ),
    );
  }
}

class LevelBadge extends StatelessWidget {
  const LevelBadge({super.key, required this.level, this.onDark = false, this.long = false});

  final OrgLevel level;
  final bool onDark;
  final bool long;

  @override
  Widget build(BuildContext context) {
    final color = onDark ? Lux.goldLight : level.color;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: onDark
            ? Lux.gold.withValues(alpha: 0.12)
            : level.color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: onDark
              ? Lux.gold.withValues(alpha: 0.6)
              : level.color.withValues(alpha: 0.25),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(level.icon, size: 12, color: color),
          const SizedBox(width: 4),
          Text(
            long ? level.title : level.short,
            style: TextStyle(
              color: color,
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.2,
            ),
          ),
        ],
      ),
    );
  }
}

class InitialsAvatar extends StatelessWidget {
  const InitialsAvatar({super.key, required this.member, this.size = 40, this.onDark = false});

  final Member member;
  final double size;
  final bool onDark;

  static const List<Color> _palette = [
    Color(0xFFB80A0A),
    Color(0xFF7A0404),
    Color(0xFFCF5215),
    Color(0xFF9E2F6E),
    Color(0xFF2D6A8F),
    Color(0xFF3F7D3A),
    Color(0xFF6B4FA0),
  ];

  @override
  Widget build(BuildContext context) {
    final badge = _initials();
    // The member's own photo first; party leaders with a published photo
    // show that otherwise.
    final own = member.photoPath;
    if (own != null) {
      return Container(
        width: size,
        height: size,
        padding: EdgeInsets.all(size >= 40 ? 2 : 1.5),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: onDark ? Colors.white.withValues(alpha: 0.75) : Colors.white,
          boxShadow: onDark
              ? null
              : [BoxShadow(color: OrgColors.deepRed.withValues(alpha: 0.12), blurRadius: 6, offset: const Offset(0, 2))],
        ),
        child: ClipOval(
          child: MemberPhotoImage(path: own, cacheWidth: (size * 3).round(), fallback: badge),
        ),
      );
    }
    final photo = PublicContent.instance.photoForName(member.name);
    if (photo == null) return badge;
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size >= 40 ? 2 : 1.5),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: onDark ? null : const LinearGradient(colors: [Color(0xFFE02020), Color(0xFFF2B233)]),
        color: onDark ? Colors.white.withValues(alpha: 0.7) : null,
      ),
      child: ClipOval(
        child: PublicImage(
          photo,
          alignment: Alignment.topCenter,
          cacheWidth: (size * 3).round(),
          fallback: badge,
        ),
      ),
    );
  }

  Widget _initials() {
    final seed = member.name.codeUnits.fold<int>(0, (s, c) => s + c);
    final color = onDark ? Colors.white : _palette[seed % _palette.length];
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color.withValues(alpha: onDark ? 0.18 : 0.12),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        member.initials,
        style: TextStyle(
          color: color,
          fontSize: size * 0.36,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

/// "| Title" heading used across the module.
class OrgSectionTitle extends StatelessWidget {
  const OrgSectionTitle(this.title, {super.key, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 3.5,
          height: 20,
          decoration: BoxDecoration(
            color: OrgColors.brandRed,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(title, style: Lux.serif(size: 19, weight: FontWeight.w600)),
        ),
        if (trailing != null) trailing!,
      ],
    );
  }
}

class StatBox extends StatelessWidget {
  const StatBox({
    super.key,
    required this.icon,
    required this.value,
    required this.label,
    this.color = OrgColors.brandRed,
    this.onTap,
  });

  final IconData icon;
  final String value;
  final String label;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return OrgCard(
      onTap: onTap,
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color.withValues(alpha: 0.10),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    value,
                    style: Lux.serif(size: 20, weight: FontWeight.w700),
                  ),
                ),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: OrgColors.muted, fontSize: 11.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class EmptyHint extends StatelessWidget {
  const EmptyHint({super.key, required this.icon, required this.message});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 12),
      child: Column(
        children: [
          Icon(icon, size: 34, color: OrgColors.muted.withValues(alpha: 0.5)),
          const SizedBox(height: 8),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(color: OrgColors.muted, fontSize: 13),
          ),
        ],
      ),
    );
  }
}

/// Small icon + text used in card footers.
class MetaText extends StatelessWidget {
  const MetaText({super.key, required this.icon, required this.text, this.color});

  final IconData icon;
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? OrgColors.muted;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: c),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: c, fontSize: 12),
          ),
        ),
      ],
    );
  }
}

class TextPill extends StatelessWidget {
  const TextPill({super.key, required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class SheetHandle extends StatelessWidget {
  const SheetHandle({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 40,
        height: 4,
        decoration: BoxDecoration(
          color: OrgColors.line,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    );
  }
}

/// Layout for the bottom-sheet forms.
class OrgSheet extends StatelessWidget {
  const OrgSheet({super.key, required this.title, this.subtitle, required this.children});

  final String title;
  final String? subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        // Clear of the phone's own bottom bar (nothing extra with the keyboard up).
        padding: EdgeInsets.fromLTRB(20, 10, 20, 24 + MediaQuery.paddingOf(context).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SheetHandle(),
            const SizedBox(height: 14),
            Text(
              title,
              style: Lux.serif(size: 22, weight: FontWeight.w700),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 2),
              Text(subtitle!, style: const TextStyle(color: OrgColors.muted, fontSize: 13)),
            ],
            const SizedBox(height: 16),
            ...children,
          ],
        ),
      ),
    );
  }
}

/// Read-only field that opens a picker when tapped.
class PickerField extends StatelessWidget {
  const PickerField({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: InputDecorator(
        decoration: orgInput(label, icon: icon),
        child: Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 14.5),
        ),
      ),
    );
  }
}

final ButtonStyle orgOutlinedButton = OutlinedButton.styleFrom(
  foregroundColor: OrgColors.brandRed,
  backgroundColor: Colors.white,
  side: const BorderSide(color: OrgColors.line),
  minimumSize: const Size.fromHeight(48),
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
  textStyle: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
);

/// Thin progress bar with a label on the right.
class ProgressLine extends StatelessWidget {
  const ProgressLine({
    super.key,
    required this.value,
    required this.label,
    this.color = OrgColors.info,
  });

  final double value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: value,
              minHeight: 5,
              color: color,
              backgroundColor: OrgColors.line,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          label,
          style: TextStyle(color: color, fontSize: 11.5, fontWeight: FontWeight.w700),
        ),
      ],
    );
  }
}

/// Fades in a red band behind the status bar once the content under it has
/// scrolled, so the clock and battery icons never sit on top of text.
class StatusBarScrim extends StatefulWidget {
  const StatusBarScrim({super.key, required this.child, this.light = false});

  final Widget child;

  /// White instead of the dark header colour (for the light module tabs).
  final bool light;

  @override
  State<StatusBarScrim> createState() => _StatusBarScrimState();
}

class _StatusBarScrimState extends State<StatusBarScrim> {
  bool _visible = false;

  bool _onScroll(ScrollNotification n) {
    if (n.depth == 0 && n.metrics.axis == Axis.vertical) {
      final show = n.metrics.pixels > 24;
      if (show != _visible) setState(() => _visible = show);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Stack(
      fit: StackFit.expand,
      children: [
        NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: widget.child,
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: top,
          child: IgnorePointer(
            child: AnimatedOpacity(
              opacity: _visible ? 1 : 0,
              duration: const Duration(milliseconds: 150),
              child: DecoratedBox(
                decoration: widget.light
                    ? const BoxDecoration(
                        color: Color(0xF2FFFFFF),
                        border: Border(bottom: BorderSide(color: Color(0xFFEDE3D3), width: 0.6)),
                      )
                    : const BoxDecoration(gradient: OrgColors.header),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
