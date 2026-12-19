import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/db/database.dart';
import '../data/db/month.dart';
import '../data/repositories/bill_repository.dart';
import '../data/repositories/budget_repository.dart';
import '../data/repositories/category_repository.dart';
import '../data/repositories/expense_repository.dart';
import '../data/repositories/grocery_repository.dart';
import '../data/repositories/settings_repository.dart';
import '../data/repositories/savings.dart';
import 'providers.dart' show nowProvider;

/// The open database. `main()` overrides this; tests override it with an
/// in-memory one. Widgets never touch it directly, only repositories do.
final databaseProvider = Provider<AppDatabase>(
  (ref) => throw UnimplementedError('databaseProvider must be overridden'),
);

final categoryRepositoryProvider = Provider(
  (ref) => CategoryRepository(ref.watch(databaseProvider)),
);
final expenseRepositoryProvider = Provider(
  (ref) => ExpenseRepository(ref.watch(databaseProvider)),
);
final billRepositoryProvider = Provider(
  (ref) => BillRepository(ref.watch(databaseProvider)),
);
final groceryRepositoryProvider = Provider(
  (ref) => GroceryRepository(
    ref.watch(databaseProvider),
    clock: () => ref.read(nowProvider),
  ),
);
final settingsRepositoryProvider = Provider(
  (ref) => SettingsRepository(ref.watch(databaseProvider)),
);
final budgetRepositoryProvider = Provider(
  (ref) => BudgetRepository(ref.watch(databaseProvider)),
);

// ---- streams the screens will watch (Phase 3) ----

final categoriesProvider = StreamProvider<List<Category>>(
  (ref) => ref.watch(categoryRepositoryProvider).watchActive(),
);

/// Every category including archived ones, for name and icon lookups.
final allCategoriesProvider = StreamProvider<List<Category>>(
  (ref) => ref.watch(categoryRepositoryProvider).watchAll(),
);

final recentExpensesProvider = StreamProvider<List<ExpenseWithCategory>>(
  (ref) => ref.watch(expenseRepositoryProvider).watchRecent(),
);

final expensesInMonthProvider =
    StreamProvider.family<List<ExpenseWithCategory>, Month>(
      (ref, m) => ref.watch(expenseRepositoryProvider).watchMonth(m),
    );

final monthTotalProvider = StreamProvider.family<int, Month>(
  (ref, m) => ref.watch(expenseRepositoryProvider).watchMonthTotal(m),
);

final spentByCategoryProvider = StreamProvider.family<Map<int, int>, Month>(
  (ref, m) => ref.watch(expenseRepositoryProvider).watchTotalsByCategory(m),
);

final allExpensesProvider = StreamProvider<List<ExpenseWithCategory>>(
  (ref) => ref.watch(expenseRepositoryProvider).watchAll(),
);

final spentByMonthProvider = StreamProvider<Map<Month, int>>(
  (ref) => ref.watch(expenseRepositoryProvider).watchTotalsByMonth(),
);

final allBudgetsProvider = StreamProvider<List<Budget>>(
  (ref) => ref.watch(budgetRepositoryProvider).watchAll(),
);

/// Budget minus spent for every month since the first budget.
final savingsProvider = Provider<AsyncValue<SavingsSummary>>((ref) {
  final budgets = ref.watch(allBudgetsProvider);
  final spent = ref.watch(spentByMonthProvider);
  final now = ref.watch(nowProvider);
  if (budgets.value == null || spent.value == null) {
    return budgets.hasError
        ? AsyncError(budgets.error!, budgets.stackTrace!)
        : spent.hasError
        ? AsyncError(spent.error!, spent.stackTrace!)
        : const AsyncLoading();
  }
  return AsyncData(
    buildSavings(
      budgets: budgets.value!,
      spentByMonth: spent.value!,
      now: Month.fromDate(now),
    ),
  );
});

final upcomingBillsProvider = StreamProvider<List<Bill>>(
  (ref) => ref.watch(billRepositoryProvider).watchUpcoming(),
);

final billPaymentsProvider = StreamProvider.family<List<Expense>, Month>(
  (ref, m) => ref.watch(billRepositoryProvider).watchPaymentsInMonth(m),
);

final budgetProvider = StreamProvider.family<int?, Month>(
  (ref, m) => ref.watch(budgetRepositoryProvider).watchFor(m),
);

final groceryCategoriesProvider = StreamProvider<List<GroceryCategory>>(
  (ref) => ref.watch(groceryRepositoryProvider).watchCategories(),
);

/// The list for a month; null until something has been added to it.
final groceryListProvider = StreamProvider.family<GroceryList?, Month>(
  (ref, m) => ref.watch(groceryRepositoryProvider).watchList(m),
);

final groceryLinesProvider = StreamProvider.family<List<GroceryLineView>, int>(
  (ref, listId) => ref.watch(groceryRepositoryProvider).watchLines(listId),
);

/// Every visible item with its group and rate, for the rate list screen.
final rateListProvider = StreamProvider<List<RateRow>>(
  (ref) => ref.watch(groceryRepositoryProvider).watchRateList(),
);

/// An item's price history, newest first.
final priceHistoryProvider = StreamProvider.family<List<GroceryPrice>, int>(
  (ref, itemId) =>
      ref.watch(groceryRepositoryProvider).watchPriceHistory(itemId),
);
