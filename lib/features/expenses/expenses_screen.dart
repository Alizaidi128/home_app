import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/motion.dart';
import '../../app/tokens.dart';
import '../../core/format.dart';
import '../../core/icons.dart';
import '../../core/swipe.dart';
import '../../core/ui.dart';
import '../../data/repositories/expense_repository.dart';
import '../../core/dates.dart';
import '../../core/widgets.dart';
import '../../data/db/month.dart';
import '../../state/db_providers.dart';
import '../../state/providers.dart';
import 'expense_row.dart';

class ExpensesScreen extends ConsumerStatefulWidget {
  const ExpensesScreen({super.key});

  @override
  ConsumerState<ExpensesScreen> createState() => _ExpensesScreenState();
}

class _ExpensesScreenState extends ConsumerState<ExpensesScreen> {
  int? _categoryId; // null = all
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// Swipe-to-delete, with an Undo that puts the expense back.
  Future<void> _delete(BuildContext context, ExpenseWithCategory e) async {
    final repo = ref.read(expenseRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    final x = e.expense;
    await repo.delete(x.id);
    showSnackOn(
      messenger,
      'Deleted ${x.title}',
      actionLabel: 'Undo',
      onAction: () => repo.add(
        title: x.title,
        categoryId: x.categoryId,
        amount: x.amount,
        date: x.date,
        note: x.note,
      ),
    );
  }

  /// The rows to draw for [list]. With "All" and no search, every ticked
  /// grocery line folds into one "Groceries" row with their total (the
  /// Groceries tab keeps the full list; choosing the Groceries category here
  /// shows each line). Everything else is a swipeable row.
  List<Widget> _rowsFor(
    BuildContext context,
    List<ExpenseWithCategory> list,
    DateTime now,
  ) {
    final fold = _categoryId == null && _search.text.trim().isEmpty;
    final lines = fold
        ? [
            for (final e in list)
              if (e.expense.groceryLineId != null) e,
          ]
        : const <ExpenseWithCategory>[];
    final out = <Widget>[];
    var placed = false;
    for (final e in list) {
      if (lines.isNotEmpty && e.expense.groceryLineId != null) {
        // Folded: one row, where the newest ticked line sits.
        if (placed) continue;
        placed = true;
        out.add(
          _FoldedGroceriesRow(
            lines: lines,
            now: now,
            onTap: () => setState(() => _categoryId = lines.first.category.id),
          ),
        );
        continue;
      }
      out.add(
        SwipeRow(
          id: 'expense-${e.expense.id}',
          onDelete: () => _delete(context, e),
          child: ExpenseRow(
            item: e,
            now: now,
            onTap: () => context.push('/expense/${e.expense.id}'),
          ),
        ),
      );
    }
    return out;
  }

  /// What the category chip and the search box leave in.
  List<ExpenseWithCategory> _filter(List<ExpenseWithCategory> all) {
    final q = _search.text.trim().toLowerCase();
    return [
      for (final e in all)
        if ((_categoryId == null || e.category.id == _categoryId) &&
            (q.isEmpty ||
                e.expense.title.toLowerCase().contains(q) ||
                e.category.name.toLowerCase().contains(q) ||
                (e.expense.note ?? '').toLowerCase().contains(q)))
          e,
    ];
  }

  /// Every month at once: a total, then one card per month, newest first.
  /// Each card is its own list child, so long histories still build lazily.
  List<Widget> _allTimeChildren(
    BuildContext context,
    AsyncValue<List<ExpenseWithCategory>> data,
    DateTime now,
  ) {
    final p = context.palette;
    if (data.hasError) {
      return [
        AppCard(
          child: Text(
            'Could not read the data: ${data.error}',
            style: context.text.bodyMedium!.copyWith(color: p.muted),
          ),
        ),
      ];
    }
    final all = data.value;
    if (all == null) return const [];
    final shown = _filter(all);
    final q = _search.text.trim();

    if (shown.isEmpty) {
      return [
        AppCard(
          child: EmptyState(
            icon: LucideIcons.wallet,
            title: all.isEmpty
                ? 'No expenses yet'
                : q.isNotEmpty
                ? 'No match for "$q"'
                : 'Nothing in this category',
            message: all.isEmpty
                ? 'Add what you spend and it shows up here.'
                : 'Pick another category or search again.',
          ),
        ),
      ];
    }

    // The list is newest first, so each month's expenses sit together.
    final groups = <Month, List<ExpenseWithCategory>>{};
    for (final e in shown) {
      groups.putIfAbsent(Month.fromDate(e.expense.date), () => []).add(e);
    }
    final total = shown.fold<int>(0, (a, e) => a + e.expense.amount);

    return [
      AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('All time', style: context.text.bodySmall),
            const SizedBox(height: 4),
            Text(pkr(total), style: context.text.headlineSmall),
            const SizedBox(height: 4),
            Text(
              '${shown.length} ${shown.length == 1 ? 'expense' : 'expenses'} '
              'in ${groups.length} ${groups.length == 1 ? 'month' : 'months'}',
              style: context.text.bodySmall,
            ),
          ],
        ),
      ).reveal(context, 3),
      const SizedBox(height: 16),
      for (final g in groups.entries) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 6, 4, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  monthName(g.key, withYear: true).toUpperCase(),
                  style: context.text.labelSmall,
                ),
              ),
              Text(
                pkr(g.value.fold<int>(0, (a, e) => a + e.expense.amount)),
                style: context.text.labelMedium,
              ),
            ],
          ),
        ),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          child: Column(children: [..._rowsFor(context, g.value, now)]),
        ),
        const SizedBox(height: 12),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final now = ref.watch(nowProvider);
    final month = ref.watch(spendingMonthProvider);
    final allTime = ref.watch(spendingAllTimeProvider);
    final categories = ref.watch(categoriesProvider).value ?? const [];
    final expenses = allTime
        ? ref.watch(allExpensesProvider)
        : ref.watch(expensesInMonthProvider(month));

    return PageBody(
      maxWidth: 760,
      children: [
        ScreenHeader(
          title: 'Spending',
          trailing: _AddButton(onTap: () => context.push('/add')),
        ).reveal(context, 0),
        Row(
          children: [
            Expanded(
              child: AnimatedOpacity(
                duration: Motion.fast,
                opacity: allTime ? 0.35 : 1,
                child: IgnorePointer(
                  ignoring: allTime,
                  child: MonthSwitcher(
                    month: month,
                    now: now,
                    onChanged: (m) =>
                        ref.read(spendingMonthProvider.notifier).set(m),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            SelectChip(
              label: 'All time',
              icon: LucideIcons.calendarRange,
              selected: allTime,
              onTap: () =>
                  ref.read(spendingAllTimeProvider.notifier).set(!allTime),
            ),
          ],
        ).reveal(context, 1),
        const SizedBox(height: 16),
        TextField(
          controller: _search,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            hintText: 'Search title, category or note',
            prefixIcon: const Icon(LucideIcons.search, size: 18),
            suffixIcon: _search.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear search',
                    onPressed: () => setState(_search.clear),
                    icon: const Icon(LucideIcons.x, size: 18),
                  ),
          ),
        ).reveal(context, 2),
        const SizedBox(height: 12),
        SizedBox(
          height: 40,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              _FilterChip(
                label: 'All',
                selected: _categoryId == null,
                onTap: () => setState(() => _categoryId = null),
              ),
              for (final c in categories)
                _FilterChip(
                  label: c.name,
                  selected: _categoryId == c.id,
                  onTap: () => setState(() => _categoryId = c.id),
                ),
            ],
          ),
        ).reveal(context, 2),
        const SizedBox(height: 16),
        if (allTime)
          ..._allTimeChildren(context, expenses, now)
        else
          AsyncView(
            expenses,
            data: (all) {
              final q = _search.text.trim().toLowerCase();
              final shown = _filter(all);
              final total = shown.fold<int>(0, (a, e) => a + e.expense.amount);
              return AppCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 12,
                ),
                child: AnimatedSize(
                  duration: Motion.base,
                  curve: Motion.curve,
                  alignment: Alignment.topCenter,
                  child: AnimatedSwitcher(
                    duration: Motion.base,
                    child: Column(
                      key: ValueKey((month, _categoryId, _search.text.trim())),
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: shown.isEmpty
                          ? [
                              EmptyState(
                                icon: LucideIcons.wallet,
                                title: all.isEmpty
                                    ? 'No expenses yet'
                                    : q.isNotEmpty
                                    ? 'No match for "$q"'
                                    : 'Nothing in this category',
                                message: all.isEmpty
                                    ? 'Add what you spend and it shows up here.'
                                    : 'Pick another category or add an expense.',
                                actions: [
                                  FilledButton(
                                    style: FilledButton.styleFrom(
                                      minimumSize: const Size(160, 46),
                                    ),
                                    onPressed: () => context.push('/add'),
                                    child: const Text('Add expense'),
                                  ),
                                ],
                              ),
                            ]
                          : [
                              ..._rowsFor(context, shown, now),
                              if (shown.length > 1)
                                TotalRow(
                                  label: _categoryId == null
                                      ? 'Total'
                                      : 'Total \u00B7 ${shown.first.category.name}',
                                  hint: '${shown.length} expenses',
                                  amount: pkr(total),
                                ),
                            ],
                    ),
                  ),
                ),
              );
            },
          ).reveal(context, 3),
      ],
    );
  }
}

class _AddButton extends StatelessWidget {
  const _AddButton({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => CircleAction(
    icon: LucideIcons.plus,
    label: 'Add expense',
    solid: true,
    onTap: onTap,
  );
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Pressable(
        onTap: onTap,
        child: AnimatedContainer(
          duration: Motion.fast,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? p.accent : p.surface,
            borderRadius: BorderRadius.circular(Radii.pill),
            border: Border.all(color: selected ? p.accent : p.line),
            boxShadow: selected ? Depth.glow(p.accent, strength: 0.5) : null,
          ),
          child: Text(
            label,
            style: context.text.labelLarge!.copyWith(
              color: selected ? p.surface : p.ink,
            ),
          ),
        ),
      ),
    );
  }
}

/// One row standing in for every ticked grocery line: "Groceries", how many
/// items, and what they came to. Tapping it shows the lines one by one.
class _FoldedGroceriesRow extends StatelessWidget {
  const _FoldedGroceriesRow({
    required this.lines,
    required this.now,
    required this.onTap,
  });
  final List<ExpenseWithCategory> lines;
  final DateTime now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final c = lines.first.category;
    final total = lines.fold<int>(0, (a, e) => a + e.expense.amount);
    final latest = lines
        .map((e) => e.expense.date)
        .reduce((a, b) => a.isAfter(b) ? a : b);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            CategoryBadge(
              icon: iconFor(c.icon),
              color: p.categories[c.colorIndex % p.categories.length],
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Groceries', style: context.text.titleSmall),
                  Text(
                    '${lines.length} ${lines.length == 1 ? 'item' : 'items'}'
                    '  ·  ${dayLabel(latest, now)}',
                    style: context.text.bodySmall,
                  ),
                ],
              ),
            ),
            Text('-${pkr(total)}', style: context.text.titleSmall),
            const SizedBox(width: 4),
            Icon(LucideIcons.chevronRight, size: 16, color: p.muted),
          ],
        ),
      ),
    );
  }
}
