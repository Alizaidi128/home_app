import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/tokens.dart';
import '../../core/widgets.dart';
import '../../state/db_providers.dart';
import '../../state/providers.dart';
import 'home_screen.dart' show editBudget;

/// A short "Get started" checklist at the top of Home. It ticks itself off
/// from the data, goes away once everything is done, and can be hidden.
class SetupCard extends ConsumerWidget {
  const SetupCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(setupHiddenProvider)) return const SizedBox.shrink();
    final p = context.palette;
    final month = ref.watch(currentMonthProvider);
    final budget = ref.watch(budgetProvider(month));
    final bills = ref.watch(upcomingBillsProvider);
    final recent = ref.watch(recentExpensesProvider);
    // Wait for all three so the card never flashes the wrong state.
    if (budget.isLoading || bills.isLoading || recent.isLoading) {
      return const SizedBox.shrink();
    }

    final hasBudget = (budget.value ?? 0) > 0;
    final hasBills = (bills.value ?? const []).isNotEmpty;
    final hasExpense = (recent.value ?? const []).isNotEmpty;
    final done = [hasBudget, hasBills, hasExpense].where((d) => d).length;
    if (done == 3) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('Get started', style: context.text.titleMedium),
                ),
                Text('$done of 3', style: context.text.bodySmall),
                const SizedBox(width: 12),
                Semantics(
                  button: true,
                  label: 'Hide get started',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => ref
                        .read(settingsProvider.notifier)
                        .put('setupHidden', 'yes'),
                    child: Icon(LucideIcons.x, size: 18, color: p.muted),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            AppProgress(value: done / 3, height: 6),
            const SizedBox(height: 8),
            _Step(
              done: hasBudget,
              icon: LucideIcons.wallet,
              title: 'Set your monthly budget',
              hint: 'So Home can show what is left',
              onTap: () => editBudget(context, ref, current: budget.value),
            ),
            _Step(
              done: hasBills,
              icon: LucideIcons.calendarDays,
              title: 'Add your bills',
              hint: 'Rent, electricity, internet',
              onTap: () => context.go('/bills'),
            ),
            _Step(
              done: hasExpense,
              icon: LucideIcons.plus,
              title: 'Add your first expense',
              hint: 'Takes a few seconds',
              onTap: () => context.push('/add'),
            ),
          ],
        ),
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({
    required this.done,
    required this.icon,
    required this.title,
    required this.hint,
    required this.onTap,
  });
  final bool done;
  final IconData icon;
  final String title;
  final String hint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: done ? null : onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            AnimatedContainer(
              duration: Motion.base,
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: done ? p.accent : Colors.transparent,
                border: Border.all(color: done ? p.accent : p.line, width: 1.5),
              ),
              child: done
                  ? Icon(LucideIcons.check, size: 16, color: p.surface)
                  : Icon(icon, size: 14, color: p.muted),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: context.text.titleSmall!.copyWith(
                      color: done ? p.muted : p.ink,
                      decoration: done ? TextDecoration.lineThrough : null,
                    ),
                  ),
                  if (!done) Text(hint, style: context.text.bodySmall),
                ],
              ),
            ),
            if (!done) Icon(LucideIcons.chevronRight, size: 16, color: p.muted),
          ],
        ),
      ),
    );
  }
}
