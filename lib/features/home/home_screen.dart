import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/motion.dart';
import '../../app/tokens.dart';
import '../../core/dates.dart';
import '../../core/format.dart';
import '../../core/icons.dart';
import '../../core/profile.dart';
import '../../core/ui.dart';
import '../../core/widgets.dart';
import '../../data/db/database.dart';
import '../../state/db_providers.dart';
import '../../state/providers.dart';
import '../../data/repositories/grocery_repository.dart';
import '../expenses/expense_row.dart';
import 'setup_card.dart';
import 'spend_chart.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wide = MediaQuery.sizeOf(context).width >= 840;
    final now = ref.watch(nowProvider);

    final setup = const SetupCard().reveal(context, 1);
    final hero = const _HeroCard().reveal(context, 2);
    final groceries = const _GroceryCard().reveal(context, 3);
    final savings = const _SavingsCard().reveal(context, 3);
    final where = const _WhereItWent().reveal(context, 4);
    final due = const _DueSoon().reveal(context, 5);
    final recent = const _Recent().reveal(context, 6);

    return PageBody(
      children: [
        _Header(now: now, wide: wide).reveal(context, 0),
        setup,
        const _QuickActions().reveal(context, 1),
        const SizedBox(height: 20),
        if (wide)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 6,
                child: Column(
                  children: [
                    hero,
                    const SizedBox(height: 20),
                    groceries,
                    const SizedBox(height: 20),
                    savings,
                    const SizedBox(height: 20),
                    where,
                  ],
                ),
              ),
              const SizedBox(width: 20),
              Expanded(
                flex: 5,
                child: Column(
                  children: [due, const SizedBox(height: 20), recent],
                ),
              ),
            ],
          )
        else ...[
          hero,
          const SizedBox(height: 16),
          groceries,
          const SizedBox(height: 16),
          savings,
          const SizedBox(height: 16),
          due,
          const SizedBox(height: 16),
          where,
          const SizedBox(height: 16),
          recent,
        ],
      ],
    );
  }
}

String _greeting(DateTime now) {
  final h = now.hour;
  if (h < 12) return 'Good morning';
  if (h < 18) return 'Good afternoon';
  return 'Good evening';
}

/// Avatar, greeting and name; the date on the right (a settings button on phones).
class _Header extends StatelessWidget {
  const _Header({required this.now, required this.wide});
  final DateTime now;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final initial = displayName.isEmpty ? 'H' : displayName[0].toUpperCase();
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.xl),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [p.heroTop, p.heroBottom],
              ),
              border: Border.all(
                color: const Color(0xFFFFFFFF).withValues(alpha: 0.25),
                width: 2,
              ),
              boxShadow: Depth.glow(p.heroBottom),
            ),
            child: Text(
              initial,
              style: context.text.titleLarge!.copyWith(
                color: const Color(0xFFFFFFFF),
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_greeting(now), style: context.text.bodySmall),
                Text(displayName, style: context.text.headlineMedium),
              ],
            ),
          ),
          if (wide)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              decoration: BoxDecoration(
                color: p.surface,
                borderRadius: BorderRadius.circular(Radii.pill),
                border: Border.all(color: p.line),
                boxShadow: Depth.card(p),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(LucideIcons.calendar, size: 15, color: p.accent),
                  const SizedBox(width: 8),
                  Text(
                    '${weekdayName(now)}, ${shortDate(now)}',
                    style: context.text.labelLarge,
                  ),
                ],
              ),
            )
          else
            CircleAction(
              icon: LucideIcons.settings,
              label: 'More',
              onTap: () => context.go('/more'),
            ),
        ],
      ),
    );
  }
}

/// Four big shortcuts under the greeting.
class _QuickActions extends StatelessWidget {
  const _QuickActions();

  @override
  Widget build(BuildContext context) {
    final items = [
      (LucideIcons.plus, 'Expense', () => context.push('/add')),
      (LucideIcons.calendarDays, 'Bills', () => context.go('/bills')),
      (LucideIcons.shoppingCart, 'Groceries', () => context.go('/groceries')),
      (LucideIcons.tag, 'Rates', () => context.push('/groceries/rates')),
    ];
    return Row(
      children: [
        for (final (i, it) in items.indexed) ...[
          if (i > 0) const SizedBox(width: 12),
          Expanded(
            child: _QuickTile(
              icon: it.$1,
              label: it.$2,
              onTap: it.$3,
              hot: i == 0,
            ),
          ),
        ],
      ],
    );
  }
}

class _QuickTile extends StatelessWidget {
  const _QuickTile({
    required this.icon,
    required this.label,
    required this.onTap,
    this.hot = false,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool hot;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
      child: Column(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: hot
                    ? [p.heroTop, p.heroBottom]
                    : [
                        p.accent.withValues(alpha: 0.30),
                        p.accent.withValues(alpha: 0.10),
                      ],
              ),
              border: Border.all(
                color: hot
                    ? const Color(0xFFFFFFFF).withValues(alpha: 0.22)
                    : p.accent.withValues(alpha: 0.30),
              ),
              boxShadow: hot ? Depth.glow(p.heroBottom, strength: 0.8) : null,
            ),
            child: Icon(
              icon,
              size: 20,
              color: hot ? const Color(0xFFFFFFFF) : p.accent,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.text.labelMedium,
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------- hero

/// Sets the monthly budget from [month] onward. Shared with the More screen.
Future<void> editBudget(
  BuildContext context,
  WidgetRef ref, {
  required int? current,
}) async {
  final month = ref.read(currentMonthProvider);
  final v = await showAmountDialog(
    context,
    title: 'Monthly budget',
    initial: current,
    helper: 'Applies from ${monthName(month)} until you change it',
  );
  if (v == null || v <= 0) return;
  await ref.read(budgetRepositoryProvider).setFor(month, v);
}

class _HeroCard extends ConsumerWidget {
  const _HeroCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(nowProvider);
    final month = ref.watch(currentMonthProvider);
    final spent = ref.watch(monthTotalProvider(month)).value ?? 0;
    final thisMonth =
        ref.watch(expensesInMonthProvider(month)).value ?? const [];
    final lastMonth =
        ref.watch(expensesInMonthProvider(month.previous)).value ?? const [];

    // Running total per day up to today, and last month's total at this day.
    final today = now.day;
    final perDay = List<int>.filled(today, 0);
    for (final e in thisMonth) {
      final d = e.expense.date.day;
      if (d >= 1 && d <= today) perDay[d - 1] += e.expense.amount;
    }
    var run = 0;
    final cumulative = [for (final v in perDay) run += v];
    final lastToDate = lastMonth
        .where((e) => e.expense.date.day <= today)
        .fold<int>(0, (a, e) => a + e.expense.amount);

    return AsyncView(
      ref.watch(budgetProvider(month)),
      data: (budget) {
        final onAccent = const Color(0xFFFFFFFF).withValues(alpha: 0.82);
        const white = Color(0xFFFFFFFF);
        final hasBudget = budget != null && budget > 0;
        final left = hasBudget ? budget - spent : 0;
        final over = hasBudget && left < 0;
        final perDayLeft = left > 0 ? left / daysLeftInMonth(now) : null;
        final diff = spent - lastToDate;

        return HeroCard(
          onTap: () => editBudget(context, ref, current: budget),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      !hasBudget
                          ? 'Spent this month'
                          : over
                          ? 'Over budget by'
                          : 'Left this month',
                      style: context.text.labelLarge!.copyWith(color: onAccent),
                    ),
                  ),
                  Icon(
                    LucideIcons.pencil,
                    size: 16,
                    color: onAccent,
                    semanticLabel: 'Edit budget',
                  ),
                ],
              ),
              const SizedBox(height: 6),
              CountUp(
                value: hasBudget ? left.abs() : spent,
                format: (v) => pkr(v),
                style: context.text.displaySmall!.copyWith(
                  color: white,
                  fontSize: 52,
                  shadows: [
                    Shadow(
                      color: const Color(0xFF000000).withValues(alpha: 0.25),
                      blurRadius: 18,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
              ),
              if (lastToDate > 0 && spent > 0) ...[
                const SizedBox(height: 10),
                _DeltaChip(diff: diff),
              ],
              if (cumulative.isNotEmpty && spent > 0) ...[
                const SizedBox(height: 14),
                SpendChart(
                  cumulative: cumulative,
                  daysInMonth: month.daysInMonth,
                  budget: hasBudget ? budget : null,
                  height: 176,
                ),
              ],
              const SizedBox(height: 16),
              if (!hasBudget)
                Text(
                  'Set a monthly budget to see what is left.',
                  style: context.text.bodyMedium!.copyWith(color: onAccent),
                )
              else ...[
                _ProgressOnAccent(value: spent / budget),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${pkr(spent)} of ${pkr(budget)}',
                        style: context.text.bodyMedium!.copyWith(
                          color: white.withValues(alpha: 0.85),
                        ),
                      ),
                    ),
                    if (perDayLeft != null)
                      Text(
                        '${pkr(perDayLeft)} / day',
                        style: context.text.labelLarge!.copyWith(color: white),
                      ),
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// "Rs 4,200 less than last month so far", on the accent card.
class _DeltaChip extends StatelessWidget {
  const _DeltaChip({required this.diff});
  final int diff;

  @override
  Widget build(BuildContext context) {
    const white = Color(0xFFFFFFFF);
    final less = diff <= 0;
    final text = diff == 0
        ? 'Same as last month so far'
        : '${pkr(diff.abs())} ${less ? 'less' : 'more'} than last month so far';
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 5, 12, 5),
      decoration: BoxDecoration(
        color: white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(Radii.pill),
        border: Border.all(color: white.withValues(alpha: 0.14)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            diff == 0
                ? LucideIcons.equal
                : less
                ? LucideIcons.trendingDown
                : LucideIcons.trendingUp,
            size: 14,
            color: white,
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              text,
              style: context.text.labelMedium!.copyWith(color: white),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProgressOnAccent extends StatelessWidget {
  const _ProgressOnAccent({required this.value});
  final double value;

  @override
  Widget build(BuildContext context) {
    const white = Color(0xFFFFFFFF);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value.clamp(0, 1).toDouble()),
      duration: reduceMotion(context)
          ? Duration.zero
          : const Duration(milliseconds: 800),
      curve: Curves.easeOutCubic,
      builder: (_, v, _) => ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Stack(
          children: [
            Container(height: 10, color: white.withValues(alpha: 0.22)),
            FractionallySizedBox(
              widthFactor: v,
              child: Container(
                height: 10,
                decoration: BoxDecoration(
                  color: white,
                  boxShadow: [
                    BoxShadow(
                      color: white.withValues(alpha: 0.5),
                      blurRadius: 8,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- groceries

/// This month's grocery list at a glance: how much is bought and what it cost
/// against the plan.
class _GroceryCard extends ConsumerWidget {
  const _GroceryCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final month = ref.watch(currentMonthProvider);
    final list = ref.watch(groceryListProvider(month)).value;
    final lines = list == null
        ? const <GroceryLineView>[]
        : ref.watch(groceryLinesProvider(list.id)).value ?? const [];
    final t = GroceryTotals.of(lines);

    return AppCard(
      onTap: () => context.go('/groceries'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CategoryBadge(
                icon: LucideIcons.shoppingCart,
                color: p.categories[1],
                size: 38,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text('Groceries', style: context.text.titleMedium),
              ),
              Icon(LucideIcons.chevronRight, size: 18, color: p.muted),
            ],
          ),
          const SizedBox(height: 14),
          if (lines.isEmpty)
            Text(
              'No list for ${monthName(month)} yet. Start from your usual list.',
              style: context.text.bodyMedium!.copyWith(color: p.muted),
            )
          else ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Text(
                    '${t.boughtCount} of ${t.lineCount} bought',
                    style: context.text.titleSmall,
                  ),
                ),
                Text(
                  '${pkr(t.actual)} of ${pkr(t.estimated)}',
                  style: context.text.bodySmall,
                ),
              ],
            ),
            const SizedBox(height: 10),
            AppProgress(
              value: t.lineCount == 0 ? 0 : t.boughtCount / t.lineCount,
              color: p.categories[1],
              height: 8,
            ),
          ],
        ],
      ),
    );
  }
}

class _SavingsCard extends ConsumerWidget {
  const _SavingsCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final s = ref.watch(savingsProvider).value;
    final cur = s?.current;
    final finished = s?.finished.length ?? 0;

    return AppCard(
      onTap: () => context.push('/more/savings'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CategoryBadge(
                icon: LucideIcons.piggyBank,
                color: p.accent,
                size: 38,
              ),
              const SizedBox(width: 12),
              Expanded(child: Text('Savings', style: context.text.titleMedium)),
              Icon(LucideIcons.chevronRight, size: 18, color: p.muted),
            ],
          ),
          const SizedBox(height: 14),
          if (s == null || s.months.isEmpty)
            Text(
              'Set a monthly budget to see how much you save each month.',
              style: context.text.bodyMedium!.copyWith(color: p.muted),
            )
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        finished == 0
                            ? 'No month finished yet'
                            : pkr(s.finishedSaved),
                        style: context.text.titleLarge!.copyWith(
                          color: s.finishedSaved < 0 ? p.warnInk : p.accent,
                        ),
                      ),
                      if (finished > 0)
                        Text(
                          'saved over $finished ${finished == 1 ? 'month' : 'months'}',
                          style: context.text.bodySmall,
                        ),
                    ],
                  ),
                ),
                if (cur != null) ...[
                  const SizedBox(width: 12),
                  Flexible(
                    child: Text(
                      cur.over
                          ? 'Over by ${pkr(cur.saved.abs())} this month'
                          : '${pkr(cur.saved)} left this month',
                      textAlign: TextAlign.right,
                      style: context.text.bodySmall,
                    ),
                  ),
                ],
              ],
            ),
        ],
      ),
    );
  }
}

// --------------------------------------------------------------- due soon

class _DueSoon extends ConsumerWidget {
  const _DueSoon();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(nowProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionTitle(
          'Due soon',
          trailing: LinkText('See all', onTap: () => context.go('/bills')),
        ),
        const SizedBox(height: 12),
        AsyncView(
          ref.watch(upcomingBillsProvider),
          data: (all) {
            final upcoming = all.take(6).toList();
            if (upcoming.isEmpty) {
              return AppCard(
                onTap: () => context.go('/bills'),
                child: Text(
                  'Nothing due. Add your bills to see them here.',
                  style: context.text.bodyMedium!.copyWith(
                    color: context.palette.muted,
                  ),
                ),
              );
            }
            if (MediaQuery.sizeOf(context).width >= 840) {
              return Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final b in upcoming) _BillChip(bill: b, now: now),
                ],
              );
            }
            return SizedBox(
              height: 132,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                itemCount: upcoming.length,
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (_, i) => _BillChip(bill: upcoming[i], now: now),
              ),
            );
          },
        ),
      ],
    );
  }
}

class _BillChip extends StatelessWidget {
  const _BillChip({required this.bill, required this.now});
  final Bill bill;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final days = daysUntil(bill.dueDate, now);
    final soon = days <= 3;
    return SizedBox(
      width: 156,
      height: 132,
      child: AppCard(
        padding: const EdgeInsets.all(14),
        onTap: () => context.go('/bills'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Icon(iconFor(bill.icon), size: 18, color: p.muted),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    bill.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.titleSmall,
                  ),
                ),
              ],
            ),
            Text(pkr(bill.amount), style: context.text.titleMedium),
            Pill(
              dueLabel(days),
              bg: soon ? p.warnBg : p.accentSoft,
              fg: soon ? p.warnInk : p.accent,
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------- where it went

class _WhereItWent extends ConsumerWidget {
  const _WhereItWent();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final month = ref.watch(currentMonthProvider);
    final cats = {
      for (final c in ref.watch(allCategoriesProvider).value ?? const [])
        c.id: c,
    };

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionTitle('Where it went'),
          const SizedBox(height: 16),
          AsyncView(
            ref.watch(spentByCategoryProvider(month)),
            data: (spent) {
              final entries =
                  spent.entries.where((e) => cats.containsKey(e.key)).toList()
                    ..sort((a, b) => b.value.compareTo(a.value));
              if (entries.isEmpty) {
                return Text(
                  'No spending yet this month.',
                  style: context.text.bodyMedium!.copyWith(color: p.muted),
                );
              }
              final max = entries.first.value;
              return Column(
                children: [
                  for (var i = 0; i < entries.length; i++) ...[
                    Builder(
                      builder: (context) {
                        final c = cats[entries[i].key]!;
                        final color =
                            p.categories[c.colorIndex % p.categories.length];
                        return Column(
                          children: [
                            Row(
                              children: [
                                Icon(iconFor(c.icon), size: 16, color: color),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    c.name,
                                    style: context.text.titleSmall,
                                  ),
                                ),
                                Text(
                                  pkr(entries[i].value),
                                  style: context.text.titleSmall,
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            AppProgress(
                              value: entries[i].value / max,
                              color: color,
                              height: 6,
                            ),
                          ],
                        );
                      },
                    ),
                    if (i != entries.length - 1) const SizedBox(height: 16),
                  ],
                  const SizedBox(height: 16),
                  TotalRow(
                    label: 'Total spent',
                    amount: pkr(entries.fold<int>(0, (a, e) => a + e.value)),
                    padding: const EdgeInsets.fromLTRB(0, 12, 0, 0),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ recent

class _Recent extends ConsumerWidget {
  const _Recent();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(nowProvider);
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionTitle(
            'Recent',
            trailing: LinkText('See all', onTap: () => context.go('/expenses')),
          ),
          const SizedBox(height: 8),
          AsyncView(
            ref.watch(recentExpensesProvider),
            data: (list) => list.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      'No expenses yet. Tap + to add the first one.',
                      style: context.text.bodyMedium!.copyWith(
                        color: context.palette.muted,
                      ),
                    ),
                  )
                : Column(
                    children: [
                      for (final e in list)
                        ExpenseRow(
                          item: e,
                          now: now,
                          onTap: () => context.push('/expense/${e.expense.id}'),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
