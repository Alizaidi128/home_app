import '../data/db/month.dart';

const _short = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec', //
];
const _long = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December', //
];

/// "16 Dec".
String shortDate(DateTime d) => '${d.day} ${_short[d.month - 1]}';

/// "Today", "Yesterday", else "16 Dec" (with the year if it is not this year).
String dayLabel(DateTime d, DateTime now) {
  final days = daysUntil(d, now);
  if (days == 0) return 'Today';
  if (days == -1) return 'Yesterday';
  return d.year == now.year ? shortDate(d) : '${shortDate(d)} ${d.year}';
}

/// Whole calendar days from [now] to [d]; negative when [d] is in the past.
/// Computed on UTC dates so a daylight-saving change never shifts the count.
int daysUntil(DateTime d, DateTime now) => DateTime.utc(
  d.year,
  d.month,
  d.day,
).difference(DateTime.utc(now.year, now.month, now.day)).inDays;

/// "December" or "December 2026".
String monthName(Month m, {bool withYear = false}) =>
    withYear ? '${_long[m.month - 1]} ${m.year}' : _long[m.month - 1];

/// Days left in the month including today.
int daysLeftInMonth(DateTime now) =>
    Month.fromDate(now).daysInMonth - now.day + 1;

const _weekdays = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday', //
];

/// "Saturday".
String weekdayName(DateTime d) => _weekdays[d.weekday - 1];
