import '../../l10n/l10n.dart';

const List<String> _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];
const List<String> _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

const List<String> _monthsMl = [
  'ജനു', 'ഫെബ്രു', 'മാർച്ച്', 'ഏപ്രിൽ', 'മേയ്', 'ജൂൺ',
  'ജൂലൈ', 'ഓഗ', 'സെപ്റ്റ', 'ഒക്ടോ', 'നവം', 'ഡിസം',
];
const List<String> _weekdaysMl = ['തിങ്കൾ', 'ചൊവ്വ', 'ബുധൻ', 'വ്യാഴം', 'വെള്ളി', 'ശനി', 'ഞായർ'];

bool get _ml => AppLanguage.instance.isMalayalam;

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// Whole days from today (negative = in the past).
int daysFromToday(DateTime d) {
  final diff = dateOnly(d).difference(dateOnly(DateTime.now()));
  return (diff.inHours / 24).round();
}

String monthShort(DateTime d) => (_ml ? _monthsMl : _months)[d.month - 1];
String weekdayShort(DateTime d) => (_ml ? _weekdaysMl : _weekdays)[d.weekday - 1];
String twoDigits(int n) => n.toString().padLeft(2, '0');

/// "Dec 12, 2026" ("12 ഡിസം 2026" in Malayalam)
String formatDate(DateTime d) => _ml
    ? '${d.day} ${monthShort(d)} ${d.year}'
    : '${monthShort(d)} ${d.day}, ${d.year}';

/// "12 Dec"
String formatDayMonth(DateTime d) => '${d.day} ${monthShort(d)}';

/// "9:30 AM"
String formatTime(DateTime d) {
  final hour = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final clock = '$hour:${twoDigits(d.minute)}';
  if (_ml) {
    final part = d.hour < 4
        ? 'രാത്രി'
        : d.hour < 12
            ? 'രാവിലെ'
            : d.hour < 16
                ? 'ഉച്ചയ്ക്ക്'
                : d.hour < 19
                    ? 'വൈകിട്ട്'
                    : 'രാത്രി';
    return '$part $clock';
  }
  return '$clock ${d.hour < 12 ? 'AM' : 'PM'}';
}

/// "Today", "Tomorrow", "In 5 days", "3 days ago"
String relativeDay(DateTime d) {
  final n = daysFromToday(d);
  if (_ml) {
    if (n == 0) return 'ഇന്ന്';
    if (n == 1) return 'നാളെ';
    if (n == -1) return 'ഇന്നലെ';
    return n > 1 ? 'ഇനി $n ദിവസം' : '${-n} ദിവസം മുമ്പ്';
  }
  if (n == 0) return 'Today';
  if (n == 1) return 'Tomorrow';
  if (n == -1) return 'Yesterday';
  return n > 1 ? 'In $n days' : '${-n} days ago';
}

/// Indian digit grouping: 1234567 -> "12,34,567"
String formatIndian(int n) {
  final digits = n.abs().toString();
  final sign = n < 0 ? '-' : '';
  if (digits.length <= 3) return '$sign$digits';
  final last3 = digits.substring(digits.length - 3);
  var rest = digits.substring(0, digits.length - 3);
  final groups = <String>[];
  while (rest.length > 2) {
    groups.insert(0, rest.substring(rest.length - 2));
    rest = rest.substring(0, rest.length - 2);
  }
  if (rest.isNotEmpty) groups.insert(0, rest);
  return '$sign${groups.join(',')},$last3';
}

/// Short counts for tiles, chips and headlines, Indian style:
/// 950 -> "950", 2444 -> "2.4K", 38426 -> "38.4K", 564895 -> "5.6L"
/// (lakh), 12000000 -> "1.2Cr". Use [formatIndian] where the exact
/// figure matters.
String compactCount(int n) {
  final a = n.abs();
  final sign = n < 0 ? '-' : '';
  String short(double v) {
    final t = v >= 100 ? v.round().toString() : v.toStringAsFixed(1);
    return t.endsWith('.0') ? t.substring(0, t.length - 2) : t;
  }
  if (a < 1000) return '$sign$a';
  if (AppLanguage.instance.isMalayalam) {
    // 38,426 -> "38,426", 564895 -> "5.6 ലക്ഷം", 12000000 -> "1.2 കോടി".
    if (a < 100000) return formatIndian(n);
    return a < 9995000 ? '$sign${short(a / 100000)} ലക്ഷം' : '$sign${short(a / 10000000)} കോടി';
  }
  if (a < 99950) return '$sign${short(a / 1000)}K';
  if (a < 9995000) return '$sign${short(a / 100000)}L';
  return '$sign${short(a / 10000000)}Cr';
}
