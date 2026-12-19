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
import '../expenses/expense_row.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wide = MediaQuery.sizeOf(context).width >= 840;
    final now = ref.watch(nowProvider);

    final hero = const _HeroCard().reveal(context, 1);
    final where = const _WhereItWent().reveal(context, 2);
    final due = const _DueSoon().reveal(context, 3);
    final recent = const _Recent().reveal(context, 4);

    return PageBody(
      children: [
        ScreenHeader(
          subtitle: _greeting(now),
          title: displayName,
          trailing: wide
              ? null
              : Pressable(
                  onTap: () => context.go('/more'),
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: context.palette.surface,
                      shape: BoxShape.circle,
                      border: Border.all(color: context.palette.line),
                    ),
                    child: Icon(
                      LucideIcons.settings,
                      size: 20,
                      semanticLabel: 'More',
                      color: context.palette.ink,
                    ),
                  ),
                ),
        ).reveal(context, 0),
        if (wide)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 6,
                child: Column(
                  children: [hero, const SizedBox(height: 20), where],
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
          due,
          const SizedBox(height: 16),
          where,
          const SizedBox(height: 16),
          recent,
        ],
      ],
    );
  }

  static String _greeting(DateTime now) {
    final h = now.hour;
    if (h < 12) return 'Good morning';
    if (h < 18) return 'Good afternoon';
    return 'Good evening';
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
    final p = context.palette;
    final now = ref.watch(nowProvider);
    final month = ref.watch(currentMonthProvider);
    final spent = ref.watch(monthTotalProvider(month)).value ?? 0;

    return AsyncView(
      ref.watch(budgetProvider(month)),
      data: (budget) {
        final onAccent = p.surface.withValues(alpha: 0.82);
        final hasBudget = budget != null && budget > 0;
        final left = hasBudget ? budget - spent : 0;
        final over = hasBudget && left < 0;
        final perDay = left > 0 ? left / daysLeftInMonth(now) : null;

        return AppCard(
          color: p.accent,
          padding: const EdgeInsets.all(24),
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
                style: context.text.displaySmall!.copyWith(color: p.surface),
              ),
              const SizedBox(height: 18),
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
                          color: p.surface.withValues(alpha: 0.85),
                        ),
                      ),
                    ),
                    if (perDay != null)
                      Text(
                        '${pkr(perDay)} / day',
                        style: context.text.labelLarge!.copyWith(
                          color: p.surface,
                        ),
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

class _ProgressOnAccent extends StatelessWidget {
  const _ProgressOnAccent({required this.value});
  final double value;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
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
            Container(height: 10, color: p.surface.withValues(alpha: 0.22)),
            FractionallySizedBox(
              widthFactor: v,
              child: Container(height: 10, color: p.surface),
            ),
          ],
        ),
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
