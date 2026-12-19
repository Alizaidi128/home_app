/// A calendar month. Used to scope lists, totals and budgets.
class Month implements Comparable<Month> {
  const Month(this.year, this.month)
    : assert(month >= 1 && month <= 12, 'month must be 1-12');

  factory Month.fromDate(DateTime d) => Month(d.year, d.month);
  factory Month.now() => Month.fromDate(DateTime.now());

  final int year;
  final int month;

  /// First instant of the month (local time).
  DateTime get start => DateTime(year, month);

  /// First instant of the next month; ranges are `start <= x < end`.
  DateTime get end => DateTime(year, month + 1);

  Month get previous =>
      month == 1 ? Month(year - 1, 12) : Month(year, month - 1);
  Month get next => month == 12 ? Month(year + 1, 1) : Month(year, month + 1);

  int get daysInMonth => DateTime(year, month + 1, 0).day;

  @override
  int compareTo(Month other) => year != other.year
      ? year.compareTo(other.year)
      : month.compareTo(other.month);

  @override
  bool operator ==(Object other) =>
      other is Month && other.year == year && other.month == month;

  @override
  int get hashCode => Object.hash(year, month);

  @override
  String toString() => '$year-${month.toString().padLeft(2, '0')}';
}

/// Local midnight of [d].
DateTime dayOf(DateTime d) => DateTime(d.year, d.month, d.day);

/// The date of [day] in [m], clamped to the month's last day (31 -> 28 in Feb).
DateTime dateInMonth(Month m, int day) =>
    DateTime(m.year, m.month, day > m.daysInMonth ? m.daysInMonth : day);
