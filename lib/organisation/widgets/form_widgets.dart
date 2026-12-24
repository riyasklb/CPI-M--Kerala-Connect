import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../org_ui.dart';
import '../../l10n/l10n.dart';
import '../../home/party_style.dart' show Pal;

// Building blocks for the longer public forms (membership, volunteering):
// a titled card around a group of fields, a tap-to-choose field, a consent
// tick box and the main send button.

/// White rounded card with a small icon, a title and an optional line
/// under it, holding a group of fields.
class FormCard extends StatelessWidget {
  const FormCard({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    required this.children,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: OrgColors.line.withValues(alpha: 0.8)),
        boxShadow: [
          BoxShadow(
            color: OrgColors.deepRed.withValues(alpha: 0.05),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: OrgColors.brandRed.withValues(alpha: 0.09),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 18, color: OrgColors.brandRed),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: OrgColors.text,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle!,
                        style: const TextStyle(color: OrgColors.muted, fontSize: 12, height: 1.3),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    );
  }
}

/// A field you tap to choose from a list (a branch, say). Shows the choice
/// with a tick once made.
class ChoiceField extends StatelessWidget {
  const ChoiceField({
    super.key,
    required this.icon,
    required this.label,
    required this.placeholder,
    required this.value,
    this.detail,
    this.error,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String placeholder;

  /// The chosen item, or null when nothing is chosen yet.
  final String? value;

  /// A second line under the choice (where it sits, say).
  final String? detail;
  final String? error;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final chosen = value != null;
    final borderColor = error != null
        ? OrgColors.brandRed
        : chosen
            ? OrgColors.success.withValues(alpha: 0.5)
            : OrgColors.line;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Material(
          color: chosen ? OrgColors.success.withValues(alpha: 0.05) : const Color(0xFFFCF8F8),
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(16),
            splashColor: OrgColors.brandRed.withValues(alpha: 0.06),
            highlightColor: Colors.transparent,
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: borderColor, width: 1.2),
              ),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: chosen
                          ? OrgColors.success.withValues(alpha: 0.12)
                          : OrgColors.brandRed.withValues(alpha: 0.08),
                    ),
                    child: Icon(
                      chosen ? Icons.check_rounded : icon,
                      size: 20,
                      color: chosen ? OrgColors.success : OrgColors.brandRed,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          style: const TextStyle(
                            color: OrgColors.muted,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          value ?? placeholder,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: chosen ? OrgColors.text : OrgColors.brandRed,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (detail != null && detail!.isNotEmpty)
                          Text(
                            detail!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: OrgColors.muted, fontSize: 12),
                          ),
                      ],
                    ),
                  ),
                  Text(
                    chosen ? 'Change' : '',
                    style: const TextStyle(
                      color: OrgColors.brandRed,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded, color: OrgColors.muted),
                ],
              ),
            ),
          ),
        ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(left: 14, top: 6),
            child: Text(
              error!,
              style: const TextStyle(color: OrgColors.brandRed, fontSize: 12),
            ),
          ),
      ],
    );
  }
}

/// A statement the person ticks to agree with: the whole card is the tap
/// target, and it turns red-tinted with a filled tick when agreed.
class ConsentTile extends StatelessWidget {
  const ConsentTile({
    super.key,
    required this.value,
    required this.text,
    required this.onChanged,
    this.error,
  });

  final bool value;
  final String text;
  final String? error;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final hasError = error != null && !value;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () {
            HapticFeedback.selectionClick();
            onChanged(!value);
          },
          borderRadius: BorderRadius.circular(16),
          // The tick and tint are the feedback; no grey or red wash.
          splashColor: Colors.transparent,
          highlightColor: Colors.transparent,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
            decoration: BoxDecoration(
              color: value ? OrgColors.brandRed.withValues(alpha: 0.05) : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: hasError
                    ? OrgColors.brandRed
                    : value
                        ? OrgColors.brandRed.withValues(alpha: 0.45)
                        : OrgColors.line,
                width: value || hasError ? 1.4 : 1,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: 24,
                  height: 24,
                  margin: const EdgeInsets.only(top: 1),
                  decoration: BoxDecoration(
                    color: value ? OrgColors.brandRed : Colors.white,
                    borderRadius: BorderRadius.circular(7),
                    border: Border.all(
                      color: value
                          ? OrgColors.brandRed
                          : hasError
                              ? OrgColors.brandRed
                              : const Color(0xFFC9B8B8),
                      width: 1.6,
                    ),
                  ),
                  child: AnimatedScale(
                    scale: value ? 1 : 0,
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOutBack,
                    child: const Icon(Icons.check_rounded, size: 17, color: Colors.white),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        text,
                        style: const TextStyle(color: OrgColors.text, fontSize: 13, height: 1.45),
                      ),
                      if (hasError)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            error!,
                            style: const TextStyle(color: OrgColors.brandRed, fontSize: 12),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The main send button: red gradient pill with a soft glow, an icon and
/// a short label. Fades a little until [ready].
class SendButton extends StatelessWidget {
  const SendButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon = Icons.send_rounded,
    this.ready = true,
  });

  final String label;
  final IconData icon;
  final VoidCallback onPressed;

  /// Everything needed is filled in. The button still works when false
  /// (it points out what is missing), it just looks less inviting.
  final bool ready;

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 200),
      opacity: ready ? 1 : 0.6,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(30),
          boxShadow: [
            if (ready)
              BoxShadow(
                color: OrgColors.brandRed.withValues(alpha: 0.35),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
          ],
        ),
        child: Material(
          type: MaterialType.transparency,
          borderRadius: BorderRadius.circular(30),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () {
              HapticFeedback.lightImpact();
              onPressed();
            },
            child: Ink(
              height: 54,
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFFD41616), Color(0xFFA80A0A)],
                ),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        label,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white.withValues(alpha: 0.2),
                    ),
                    child: Icon(icon, color: Colors.white, size: 16),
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

/// Red band at the top of a public form: the party emblem (or an icon), a
/// short title and what happens with the form.
class FormIntroBand extends StatelessWidget {
  const FormIntroBand({super.key, required this.title, required this.text, this.icon});

  final String title;
  final String text;

  /// Shown instead of the party emblem.
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFC81212), Color(0xFF6E0303)],
        ),
        boxShadow: [
          BoxShadow(
            color: OrgColors.deepRed.withValues(alpha: 0.22),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned(
            right: -24,
            bottom: -30,
            child: Opacity(
              opacity: 0.10,
              child: Image.asset('assets/images/cpim_emblem.png', width: 130),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withValues(alpha: 0.15),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.4)),
                  ),
                  child: icon != null
                      ? Icon(icon, color: Colors.white, size: 24)
                      : Image.asset('assets/images/cpim_emblem.png', fit: BoxFit.contain),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(fontFamily: Pal.serifFont, fontFamilyFallback: Pal.serifFallback, letterSpacing: -0.3, color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        text,
                        style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 12.5, height: 1.4),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A tile to pick (one of several, or several of several): icon, label and
/// an optional line under it. Selected tiles turn red-tinted with a tick.
class SelectTile extends StatelessWidget {
  const SelectTile({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.subtitle,
    this.compact = false,
  });

  final IconData icon;
  final String label;
  final String? subtitle;
  final bool selected;
  final VoidCallback onTap;

  /// Icon beside the label (for 2-column grids) instead of above it.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final iconBox = AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      width: compact ? 34 : 40,
      height: compact ? 34 : 40,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: selected ? OrgColors.brandRed : OrgColors.brandRed.withValues(alpha: 0.08),
      ),
      child: Icon(icon, size: compact ? 17 : 20, color: selected ? Colors.white : OrgColors.brandRed),
    );
    final text = Column(
      crossAxisAlignment: compact ? CrossAxisAlignment.start : CrossAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!compact && subtitle == null)
          // Single short label under the icon: shrink rather than break.
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              maxLines: 1,
              style: TextStyle(
                color: selected ? OrgColors.brandRed : OrgColors.text,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          )
        else
          Text(
            label,
            textAlign: compact ? TextAlign.start : TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: selected ? OrgColors.brandRed : OrgColors.text,
              fontSize: 13,
              fontWeight: FontWeight.w600,
              height: 1.2,
            ),
          ),
        if (subtitle != null) ...[
          const SizedBox(height: 2),
          Text(
            subtitle!,
            textAlign: compact ? TextAlign.start : TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: OrgColors.muted, fontSize: 11, height: 1.25),
          ),
        ],
      ],
    );
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        borderRadius: BorderRadius.circular(16),
        splashColor: Colors.transparent,
        highlightColor: Colors.transparent,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: compact ? const EdgeInsets.fromLTRB(10, 10, 8, 10) : const EdgeInsets.fromLTRB(8, 14, 8, 12),
          decoration: BoxDecoration(
            color: selected ? OrgColors.brandRed.withValues(alpha: 0.05) : const Color(0xFFFCF8F8),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? OrgColors.brandRed.withValues(alpha: 0.6) : OrgColors.line,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              if (compact)
                Row(children: [iconBox, const SizedBox(width: 10), Expanded(child: text)])
              else
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [iconBox, const SizedBox(height: 8), text],
                ),
              Positioned(
                right: compact ? -2 : -2,
                top: compact ? -2 : -6,
                child: AnimatedScale(
                  scale: selected ? 1 : 0,
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutBack,
                  child: const Icon(Icons.check_circle_rounded, size: 18, color: OrgColors.brandRed),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Rounded pills to pick one option from a short list.
class PillChoice extends StatelessWidget {
  const PillChoice({super.key, required this.options, required this.value, required this.onChanged});

  final List<String> options;
  final String? value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final o in options)
          GestureDetector(
            onTap: () {
              HapticFeedback.selectionClick();
              onChanged(o);
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              decoration: BoxDecoration(
                color: o == value ? OrgColors.brandRed : const Color(0xFFFCF8F8),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: o == value ? OrgColors.brandRed : OrgColors.line),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (o == value) ...[
                    const Icon(Icons.check_rounded, size: 15, color: Colors.white),
                    const SizedBox(width: 5),
                  ],
                  Text(
                    o,
                    style: TextStyle(
                      color: o == value ? Colors.white : OrgColors.text,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Small grey line under a group of fields (who sees the details, say).
class FormNote extends StatelessWidget {
  const FormNote({super.key, required this.text, this.icon = Icons.lock_outline_rounded});

  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 14, color: OrgColors.muted),
          const SizedBox(width: 6),
          Expanded(
            child: Text(text, style: const TextStyle(color: OrgColors.muted, fontSize: 11.5, height: 1.4)),
          ),
        ],
      ),
    );
  }
}

/// "Sent" page after a public form: a big tick, a thank-you, what happens
/// next and a summary of what was sent.
class FormSuccessScreen extends StatelessWidget {
  const FormSuccessScreen({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.tags = const [],
    this.steps = const [],
  });

  final IconData icon;
  final String title;
  final String message;
  final List<String> tags;

  /// "What happens next", in order.
  final List<String> steps;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: OrgColors.background,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 40, 24, 20),
          children: [
            Center(
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0.4, end: 1),
                duration: const Duration(milliseconds: 650),
                curve: Curves.elasticOut,
                builder: (context, v, child) => Transform.scale(scale: v, child: child),
                child: Container(
                  width: 104,
                  height: 104,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFFD41616), Color(0xFF6E0303)],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: OrgColors.brandRed.withValues(alpha: 0.35),
                        blurRadius: 26,
                        offset: const Offset(0, 12),
                      ),
                    ],
                  ),
                  child: Icon(icon, color: Colors.white, size: 48),
                ),
              ),
            ),
            const SizedBox(height: 22),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontFamily: Pal.serifFont, fontFamilyFallback: Pal.serifFallback, letterSpacing: -0.3, color: OrgColors.text, fontSize: 24, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: OrgColors.muted, fontSize: 14, height: 1.5),
            ),
            if (tags.isNotEmpty) ...[
              const SizedBox(height: 16),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 6,
                runSpacing: 6,
                children: [for (final t in tags) TextPill(text: t, color: OrgColors.brandRed)],
              ),
            ],
            if (steps.isNotEmpty) ...[
              const SizedBox(height: 24),
              FormCard(
                icon: Icons.route_rounded,
                title: 'What happens next',
                children: [
                  for (final (i, s) in steps.indexed)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 24,
                            height: 24,
                            alignment: Alignment.center,
                            decoration: const BoxDecoration(shape: BoxShape.circle, color: OrgColors.brandRed),
                            child: Text(
                              '${i + 1}',
                              style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(s, style: const TextStyle(color: OrgColors.text, fontSize: 13, height: 1.4)),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            SendButton(
              label: trAs('Done', 'button'),
              icon: Icons.check_rounded,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    );
  }
}
