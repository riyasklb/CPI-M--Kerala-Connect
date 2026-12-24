// App language: English or Malayalam.
//
// Every file imports Flutter's material library with `hide Text` and gets
// the [Text] below instead, which shows the Malayalam version of its
// string when Malayalam is on. Strings that are not shown through a Text
// widget (input labels, snack bars, tooltips) go through [tr].

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;
import 'package:shared_preferences/shared_preferences.dart';

import 'ml_notices.dart';
import 'ml_strings.dart';

enum AppLang {
  en('English', Locale('en', 'IN')),
  ml('മലയാളം', Locale('ml', 'IN'));

  const AppLang(this.label, this.locale);

  /// The language's own name, as shown on the switch.
  final String label;
  final Locale locale;
}

/// The chosen language. Saved on the phone so the app opens in it next time.
class AppLanguage extends ChangeNotifier {
  AppLanguage._();

  static final AppLanguage instance = AppLanguage._();
  static const String _prefKey = 'app_language';

  AppLang _lang = AppLang.en;

  AppLang get lang => _lang;
  bool get isMalayalam => _lang == AppLang.ml;
  Locale get locale => _lang.locale;

  /// The other language, for a one-tap switch ("മലയാളം" / "English").
  AppLang get other => isMalayalam ? AppLang.en : AppLang.ml;

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefKey);
      final match = AppLang.values.where((l) => l.name == saved);
      if (match.isNotEmpty && match.first != _lang) {
        _lang = match.first;
        notifyListeners();
      }
    } catch (_) {
      // Storage not available yet (plugin needs a full rebuild); use English.
    }
  }

  Future<void> set(AppLang lang) async {
    if (lang == _lang) return;
    _lang = lang;
    notifyListeners();
    _rebuildEverything();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKey, lang.name);
    } catch (_) {
      // Not saved; the choice still applies until the app is closed.
    }
  }

  void toggle() => set(other);
}

/// Dates, names and labels are often worked out by a parent widget and
/// passed down, so a switch rebuilds the whole app once (state is kept).
void _rebuildEverything() {
  void mark(Element e) {
    e.markNeedsBuild();
    e.visitChildren(mark);
  }

  WidgetsBinding.instance.rootElement?.visitChildren(mark);
}

/// Malayalam version of [text] when Malayalam is on, otherwise [text].
String tr(String text) =>
    AppLanguage.instance.isMalayalam ? translateToMalayalam(text) : text;

/// [tr] for a word that means different things on different screens: "Open"
/// is a button on a house, but a poll that is still running on the polls
/// page. [meaning] picks the Malayalam from [mlByMeaning]; English is the
/// same everywhere.
String trAs(String text, String meaning) =>
    AppLanguage.instance.isMalayalam ? (mlByMeaning['$text|$meaning'] ?? translateToMalayalam(text)) : text;

/// A line of a notification, which the server writes in English. What a
/// person typed in it stays as typed.
String trNotice(String text) => AppLanguage.instance.isMalayalam ? noticeInMalayalam(text) : text;

/// [tr] for optional strings (error texts and the like).
String? trn(String? text) => text == null ? null : tr(text);

/// Puts [AppLanguage] in the tree so every [Text] rebuilds on a switch.
class LanguageScope extends InheritedNotifier<AppLanguage> {
  LanguageScope({super.key, required super.child})
      : super(notifier: AppLanguage.instance);

  static void watch(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LanguageScope>();
}

/// Drop-in replacement for Flutter's Text that translates its string.
class Text extends StatelessWidget {
  const Text(
    String this.data, {
    super.key,
    this.style,
    this.strutStyle,
    this.textAlign,
    this.textDirection,
    this.locale,
    this.softWrap,
    this.overflow,
    this.textScaler,
    this.maxLines,
    this.semanticsLabel,
    this.textWidthBasis,
    this.textHeightBehavior,
    this.selectionColor,
  }) : textSpan = null;

  const Text.rich(
    InlineSpan this.textSpan, {
    super.key,
    this.style,
    this.strutStyle,
    this.textAlign,
    this.textDirection,
    this.locale,
    this.softWrap,
    this.overflow,
    this.textScaler,
    this.maxLines,
    this.semanticsLabel,
    this.textWidthBasis,
    this.textHeightBehavior,
    this.selectionColor,
  }) : data = null;

  final String? data;
  final InlineSpan? textSpan;
  final TextStyle? style;
  final StrutStyle? strutStyle;
  final TextAlign? textAlign;
  final TextDirection? textDirection;
  final Locale? locale;
  final bool? softWrap;
  final TextOverflow? overflow;
  final TextScaler? textScaler;
  final int? maxLines;
  final String? semanticsLabel;
  final TextWidthBasis? textWidthBasis;
  final TextHeightBehavior? textHeightBehavior;
  final Color? selectionColor;

  @override
  Widget build(BuildContext context) {
    LanguageScope.watch(context);
    final span = textSpan;
    if (span != null) {
      return m.Text.rich(
        span,
        style: style,
        strutStyle: strutStyle,
        textAlign: textAlign,
        textDirection: textDirection,
        locale: locale,
        softWrap: softWrap,
        overflow: overflow,
        textScaler: textScaler,
        maxLines: maxLines,
        semanticsLabel: semanticsLabel,
        textWidthBasis: textWidthBasis,
        textHeightBehavior: textHeightBehavior,
        selectionColor: selectionColor,
      );
    }
    return m.Text(
      tr(data!),
      style: style,
      strutStyle: strutStyle,
      textAlign: textAlign,
      textDirection: textDirection,
      locale: locale,
      softWrap: softWrap,
      overflow: overflow,
      textScaler: textScaler,
      maxLines: maxLines,
      semanticsLabel: semanticsLabel == null ? null : tr(semanticsLabel!),
      textWidthBasis: textWidthBasis,
      textHeightBehavior: textHeightBehavior,
      selectionColor: selectionColor,
    );
  }

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties.add(StringProperty('data', data, showName: false));
  }
}
