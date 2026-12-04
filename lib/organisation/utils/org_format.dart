const List<String> _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];
const List<String> _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// Whole days from today (negative = in the past).
int daysFromToday(DateTime d) {
  final diff = dateOnly(d).difference(dateOnly(DateTime.now()));
  return (diff.inHours / 24).round();
}

String monthShort(DateTime d) => _months[d.month - 1];
String weekdayShort(DateTime d) => _weekdays[d.weekday - 1];
String twoDigits(int n) => n.toString().padLeft(2, '0');

/// "Dec 12, 2026"
String formatDate(DateTime d) => '${monthShort(d)} ${d.day}, ${d.year}';

/// "12 Dec"
String formatDayMonth(DateTime d) => '${d.day} ${monthShort(d)}';

/// "9:30 AM"
String formatTime(DateTime d) {
  final hour = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '$hour:${twoDigits(d.minute)} ${d.hour < 12 ? 'AM' : 'PM'}';
}

/// "Today", "Tomorrow", "In 5 days", "3 days ago"
String relativeDay(DateTime d) {
  final n = daysFromToday(d);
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
