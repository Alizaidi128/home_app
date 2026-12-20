import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

/// The reports on offer. `name` is the route segment: `/reports/monthly`.
enum ReportKind {
  monthly(
    'Monthly summary',
    'Budget, spending by day and category, biggest expenses, and how it compares with last month.',
    LucideIcons.calendarRange,
  ),
  statement(
    'Expense statement',
    'Every expense between two dates, for all or some categories, with a total.',
    LucideIcons.scrollText,
  ),
  groceries(
    'Groceries report',
    'What the month\'s list cost against the plan, group by group, item by item.',
    LucideIcons.shoppingBasket,
  ),
  budget(
    'Budget and savings',
    'Budget against spending for each month, and what was saved overall.',
    LucideIcons.piggyBank,
  ),
  prices(
    'Item price history',
    'How the rate-list prices of chosen items moved over time.',
    LucideIcons.trendingUp,
  );

  const ReportKind(this.title, this.blurb, this.icon);
  final String title;
  final String blurb;
  final IconData icon;

  static ReportKind? byName(String? n) {
    for (final k in values) {
      if (k.name == n) return k;
    }
    return null;
  }
}
