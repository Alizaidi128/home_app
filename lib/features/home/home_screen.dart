import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/motion.dart';
import '../../app/tokens.dart';
import '../../core/format.dart';
import '../../core/widgets.dart';
import '../../data/sample.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 840;
    final now = DateTime.now();

    final hero = _HeroCard(now: now).reveal(context, 1);
    final where = const _WhereItWent().reveal(context, 2);
    final due = const _DueSoon().reveal(context, 3);
    final recent = const _Recent().reveal(context, 4);

    return PageBody(
      children: [
        ScreenHeader(
          subtitle: _greeting(now),
          title: userName,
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

class _HeroCard extends StatelessWidget {
  const _HeroCard({required this.now});
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final left = monthlyBudget - totalSpent;
    final daysInMonth = DateTime(now.year, now.month + 1, 0).day;
    final daysLeft = daysInMonth - now.day + 1;
    final perDay = left / daysLeft;

    return AppCard(
      color: p.accent,
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Left this month',
            style: context.text.labelLarge!.copyWith(
              color: p.surface.withValues(alpha: 0.78),
            ),
          ),
          const SizedBox(height: 6),
          CountUp(
            value: left,
            format: (v) => pkr(v),
            style: context.text.displaySmall!.copyWith(color: p.surface),
          ),
          const SizedBox(height: 18),
          _ProgressOnAccent(value: totalSpent / monthlyBudget),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  '${pkr(totalSpent)} of ${pkr(monthlyBudget)}',
                  style: context.text.bodyMedium!.copyWith(
                    color: p.surface.withValues(alpha: 0.85),
                  ),
                ),
              ),
              Text(
                '${pkr(perDay)} / day',
                style: context.text.labelLarge!.copyWith(color: p.surface),
              ),
            ],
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

class _DueSoon extends StatelessWidget {
  const _DueSoon();

  @override
  Widget build(BuildContext context) {
    final upcoming = bills.where((b) => !b.paid).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionTitle(
          'Due soon',
          trailing: GestureDetector(
            onTap: () => context.go('/bills'),
            child: Text(
              'See all',
              style: context.text.labelMedium!.copyWith(
                color: context.palette.accent,
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (MediaQuery.sizeOf(context).width >= 840)
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [for (final b in upcoming) _BillChip(bill: b)],
          )
        else
          SizedBox(
            height: 132,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              itemCount: upcoming.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (_, i) => _BillChip(bill: upcoming[i]),
            ),
          ),
      ],
    );
  }
}

class _BillChip extends StatelessWidget {
  const _BillChip({required this.bill});
  final Bill bill;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final soon = bill.dueInDays <= 3;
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
                Icon(bill.icon, size: 18, color: p.muted),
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
              dueLabel(bill.dueInDays),
              bg: soon ? p.warnBg : p.accentSoft,
              fg: soon ? p.warnInk : p.accent,
            ),
          ],
        ),
      ),
    );
  }
}

class _WhereItWent extends StatelessWidget {
  const _WhereItWent();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final entries = spentByCategory.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final max = entries.first.value;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionTitle('Where it went'),
          const SizedBox(height: 16),
          for (var i = 0; i < entries.length; i++) ...[
            Row(
              children: [
                Icon(
                  catByName(entries[i].key).icon,
                  size: 16,
                  color: p.categories[catByName(entries[i].key).colorIndex],
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(entries[i].key, style: context.text.titleSmall),
                ),
                Text(pkr(entries[i].value), style: context.text.titleSmall),
              ],
            ),
            const SizedBox(height: 8),
            AppProgress(
              value: entries[i].value / max,
              color: p.categories[catByName(entries[i].key).colorIndex],
              height: 6,
            ),
            if (i != entries.length - 1) const SizedBox(height: 16),
          ],
        ],
      ),
    );
  }
}

class _Recent extends StatelessWidget {
  const _Recent();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionTitle(
            'Recent',
            trailing: GestureDetector(
              onTap: () => context.go('/expenses'),
              child: Text(
                'See all',
                style: context.text.labelMedium!.copyWith(color: p.accent),
              ),
            ),
          ),
          const SizedBox(height: 8),
          for (final e in expenses.take(4)) ExpenseRow(expense: e),
        ],
      ),
    );
  }
}

class ExpenseRow extends StatelessWidget {
  const ExpenseRow({super.key, required this.expense});
  final Expense expense;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final cat = catByName(expense.category);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          CategoryBadge(icon: cat.icon, color: p.categories[cat.colorIndex]),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  expense.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.titleSmall,
                ),
                Text(
                  '${expense.category}  ·  ${expense.when}',
                  style: context.text.bodySmall,
                ),
              ],
            ),
          ),
          Text('-${pkr(expense.amount)}', style: context.text.titleSmall),
        ],
      ),
    );
  }
}
