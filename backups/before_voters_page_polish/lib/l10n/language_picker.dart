import 'package:flutter/material.dart' hide Text;

import 'l10n.dart';

const Color _red = Color(0xFFB3121B);

/// Bottom sheet to choose English or Malayalam.
Future<void> showLanguagePicker(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: const Color(0xFFFFFFFF),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (context) => const _LanguageSheet(),
  );
}

class _LanguageSheet extends StatelessWidget {
  const _LanguageSheet();

  @override
  Widget build(BuildContext context) {
    final current = AppLanguage.instance.lang;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: const Color(0xFFD9CDBB),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            // Shown in both languages so anyone can find it.
            const Text(
              'Language · ഭാഷ',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 14),
            for (final lang in AppLang.values) ...[
              _Option(
                lang: lang,
                selected: lang == current,
                onTap: () {
                  Navigator.of(context).pop();
                  AppLanguage.instance.set(lang);
                },
              ),
              const SizedBox(height: 10),
            ],
          ],
        ),
      ),
    );
  }
}

class _Option extends StatelessWidget {
  const _Option({required this.lang, required this.selected, required this.onTap});

  final AppLang lang;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final sample = lang == AppLang.ml ? 'ആപ്പ് മലയാളത്തിൽ' : 'Use the app in English';
    return Material(
      color: selected ? _red.withValues(alpha: 0.08) : Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? _red : const Color(0xFFE7D3D3),
              width: selected ? 1.6 : 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selected ? _red : const Color(0xFFF3E6E6),
                ),
                child: Text(
                  lang == AppLang.ml ? 'അ' : 'A',
                  style: TextStyle(
                    color: selected ? Colors.white : _red,
                    fontWeight: FontWeight.w800,
                    fontSize: 17,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      lang.label,
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                    ),
                    Text(
                      sample,
                      style: const TextStyle(color: Color(0xFF6E6565), fontSize: 12.5),
                    ),
                  ],
                ),
              ),
              Icon(
                selected ? Icons.check_circle_rounded : Icons.circle_outlined,
                color: selected ? _red : const Color(0xFFCDB8B8),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Small glassy chip that shows the current language and opens the picker.
class LanguageChip extends StatelessWidget {
  const LanguageChip({super.key, this.fontSize = 9, this.onLight = false});

  final double fontSize;

  /// White with dark text, for the white pages.
  final bool onLight;

  @override
  Widget build(BuildContext context) {
    LanguageScope.watch(context);
    final ink = onLight ? const Color(0xFF17110F) : Colors.white;
    return GestureDetector(
      onTap: () => showLanguagePicker(context),
      child: Container(
        padding: onLight
            ? const EdgeInsets.symmetric(horizontal: 13, vertical: 10)
            : const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: onLight ? 0.96 : 0.10),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: onLight ? const Color(0xFFEFE8E4) : Colors.white.withValues(alpha: 0.75)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.translate_rounded, color: ink, size: fontSize + 3),
            const SizedBox(width: 4),
            Text(
              AppLanguage.instance.lang.label,
              style: TextStyle(
                color: ink,
                fontSize: fontSize,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(width: 2),
            Icon(Icons.keyboard_arrow_down_rounded, color: ink, size: fontSize + 4),
          ],
        ),
      ),
    );
  }
}
