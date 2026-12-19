import '../db/database.dart';
import '../db/month.dart';

/// One month's budget against what was spent.
class MonthSaving {
  const MonthSaving({
    required this.month,
    required this.budget,
    required this.spent,
    required this.isCurrent,
  });

  final Month month;
  final int budget;
  final int spent;

  /// The month still running: its figures are "so far".
  final bool isCurrent;

  /// Budget minus spent. Negative when the month went over budget.
  int get saved => budget - spent;
  bool get over => saved < 0;
}

/// Savings across every month since the first budget was set.
class SavingsSummary {
  const SavingsSummary(this.months);

  /// Newest first. Empty until a budget exists.
  final List<MonthSaving> months;

  MonthSaving? get current => months.where((m) => m.isCurrent).firstOrNull;

  /// Months that are over, so they count towards the total.
  List<MonthSaving> get finished => [
    for (final m in months)
      if (!m.isCurrent) m,
  ];

  /// Saved over finished months only: a month still running has barely begun
  /// spending, so counting it would flatter the total.
  int get finishedSaved => finished.fold(0, (a, m) => a + m.saved);

  int get overCount => finished.where((m) => m.over).length;
}

/// Builds the summary from every budget row and the spending of each month.
///
/// A month uses its own budget row, else the latest earlier one (the same
/// rule as the budget screen). Months before the first budget are left out,
/// because there is nothing to save against.
SavingsSummary buildSavings({
  required List<Budget> budgets,
  required Map<Month, int> spentByMonth,
  required Month now,
}) {
  if (budgets.isEmpty) return const SavingsSummary([]);
  final rows = [for (final b in budgets) (Month(b.year, b.month), b.amount)]
    ..sort((a, b) => a.$1.compareTo(b.$1));
  final first = rows.first.$1;
  if (first.compareTo(now) > 0) return const SavingsSummary([]);

  final months = <MonthSaving>[];
  var m = first;
  var budget = rows.first.$2;
  var next = 0; // index of the next budget row to apply
  while (m.compareTo(now) <= 0) {
    while (next < rows.length && rows[next].$1.compareTo(m) <= 0) {
      budget = rows[next].$2;
      next++;
    }
    months.add(
      MonthSaving(
        month: m,
        budget: budget,
        spent: spentByMonth[m] ?? 0,
        isCurrent: m == now,
      ),
    );
    m = m.next;
  }
  return SavingsSummary(months.reversed.toList());
}
