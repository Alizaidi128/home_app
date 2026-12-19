import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/motion.dart';
import '../../app/tokens.dart';
import '../../core/format.dart';
import '../../core/swipe.dart';
import '../../core/ui.dart';
import '../../data/repositories/expense_repository.dart';
import '../../core/widgets.dart';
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

  @override
  Widget build(BuildContext context) {
    final now = ref.watch(nowProvider);
    final month = ref.watch(spendingMonthProvider);
    final categories = ref.watch(categoriesProvider).value ?? const [];
    final expenses = ref.watch(expensesInMonthProvider(month));

    return PageBody(
      maxWidth: 760,
      children: [
        ScreenHeader(
          title: 'Spending',
          trailing: _AddButton(onTap: () => context.push('/add')),
        ).reveal(context, 0),
        MonthSwitcher(
          month: month,
          now: now,
          onChanged: (m) => ref.read(spendingMonthProvider.notifier).set(m),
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
        AsyncView(
          expenses,
          data: (all) {
            final q = _search.text.trim().toLowerCase();
            final shown = [
              for (final e in all)
                if ((_categoryId == null || e.category.id == _categoryId) &&
                    (q.isEmpty ||
                        e.expense.title.toLowerCase().contains(q) ||
                        e.category.name.toLowerCase().contains(q) ||
                        (e.expense.note ?? '').toLowerCase().contains(q)))
                  e,
            ];
            final total = shown.fold<int>(0, (a, e) => a + e.expense.amount);
            return AppCard(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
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
                            Padding(
                              padding: const EdgeInsets.only(top: 4, bottom: 4),
                              child: Text(
                                '${pkr(total)} across ${shown.length} '
                                '${shown.length == 1 ? 'expense' : 'expenses'}',
                                style: context.text.bodySmall,
                              ),
                            ),
                            for (final e in shown)
                              SwipeRow(
                                id: 'expense-${e.expense.id}',
                                onDelete: () => _delete(context, e),
                                child: ExpenseRow(
                                  item: e,
                                  now: now,
                                  onTap: () =>
                                      context.push('/expense/${e.expense.id}'),
                                ),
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
