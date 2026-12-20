import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/db/month.dart';
import '../data/reports/report_builders.dart';
import '../data/reports/report_doc.dart';
import '../data/repositories/expense_repository.dart';
import '../data/repositories/grocery_repository.dart';
import '../data/repositories/savings.dart';
import 'db_providers.dart';
import 'providers.dart' show nowProvider;

/// Reads what a report needs from the repositories (one look, no streams) and
/// hands it to the pure builders in `report_builders.dart`.
class ReportService {
  ReportService(this._ref);
  final Ref _ref;

  DateTime get _now => _ref.read(nowProvider);

  Future<List<GroceryLineView>> _groceryLines(Month m) async {
    final repo = _ref.read(groceryRepositoryProvider);
    final list = await repo.watchList(m).first;
    if (list == null) return const [];
    return repo.watchLines(list.id).first;
  }

  Future<ReportDoc> monthlySummary(Month month, {required bool compare}) async {
    final repo = _ref.read(expenseRepositoryProvider);
    final expenses = await repo.watchMonth(month).first;
    final previous = compare
        ? await repo.watchMonth(month.previous).first
        : const <ExpenseWithCategory>[];
    final budget = await _ref
        .read(budgetRepositoryProvider)
        .watchFor(month)
        .first;
    return buildMonthlySummary(
      month: month,
      expenses: expenses,
      previous: previous,
      budget: budget == null || budget <= 0 ? null : budget,
      compare: compare,
      now: _now,
    );
  }

  Future<ReportDoc> expenseStatement({
    required DateTime from,
    required DateTime to,
    required Set<int>? categoryIds,
    required bool includeNotes,
    required StatementSort sort,
    required bool groceryItems,
    String? categoriesLabel,
  }) async {
    final all = await _ref.read(expenseRepositoryProvider).watchAll().first;
    return buildExpenseStatement(
      all: all,
      from: from,
      to: to,
      categoryIds: categoryIds,
      includeNotes: includeNotes,
      sort: sort,
      groceryItems: groceryItems,
      categoriesLabel: categoriesLabel,
      now: _now,
    );
  }

  Future<ReportDoc> groceries(Month month, {required bool compare}) async {
    final lines = await _groceryLines(month);
    final previous = compare
        ? await _groceryLines(month.previous)
        : const <GroceryLineView>[];
    return buildGroceriesReport(
      month: month,
      lines: lines,
      previous: previous,
      compare: compare,
      now: _now,
    );
  }

  /// The first and last month the savings report can cover: from the first
  /// budget to the running month. Null while no budget exists.
  Future<List<MonthSaving>> savingsMonths() async {
    final budgets = await _ref.read(budgetRepositoryProvider).watchAll().first;
    final spent = await _ref
        .read(expenseRepositoryProvider)
        .watchTotalsByMonth()
        .first;
    final s = buildSavings(
      budgets: budgets,
      spentByMonth: spent,
      now: Month.fromDate(_now),
    );
    return s.months.reversed.toList(); // oldest first
  }

  Future<ReportDoc> budgetSavings(Month from, Month to) async {
    final all = await savingsMonths();
    return buildBudgetSavingsReport(
      months: [
        for (final m in all)
          if (m.month.compareTo(from) >= 0 && m.month.compareTo(to) <= 0) m,
      ],
      now: _now,
    );
  }

  Future<ReportDoc> priceHistory({
    required Set<int> itemIds,
    required DateTime from,
    required DateTime to,
  }) async {
    final repo = _ref.read(groceryRepositoryProvider);
    final rows = await repo.watchRateList().first;
    final items = <ItemPrices>[];
    for (final r in rows) {
      if (!itemIds.contains(r.item.id)) continue;
      final hist = await repo.watchPriceHistory(r.item.id).first;
      items.add(
        ItemPrices(
          name: r.item.name,
          unit: r.item.defaultUnit,
          current: r.item.rate,
          points: [for (final p in hist) (p.date, p.price)],
        ),
      );
    }
    return buildPriceHistoryReport(items: items, from: from, to: to, now: _now);
  }
}

final reportServiceProvider = Provider<ReportService>(ReportService.new);
