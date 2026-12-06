import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../org_ui.dart';
import '../../l10n/l10n.dart';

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
                        fontWeight: FontWeight.w700,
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
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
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
                      fontWeight: FontWeight.w700,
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
                        style: const TextStyle(color: OrgColors.text, fontSize: 13.5, height: 1.45),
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
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16.5,
                      fontWeight: FontWeight.w700,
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
