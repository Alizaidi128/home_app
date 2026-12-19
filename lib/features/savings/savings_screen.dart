import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/motion.dart';
import '../../app/tokens.dart';
import '../../core/dates.dart';
import '../../core/format.dart';
import '../../core/ui.dart';
import '../../core/widgets.dart';
import '../../data/repositories/savings.dart';
import '../../state/db_providers.dart';
import '../home/home_screen.dart' show editBudget;

/// How much was saved each month: the budget minus what was spent.
class SavingsScreen extends ConsumerWidget {
  const SavingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PageBody(
      maxWidth: 760,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: Space.lg),
          child: Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () =>
                  context.canPop() ? context.pop() : context.go('/more'),
              icon: const Icon(LucideIcons.arrowLeft, size: 18),
              label: const Text('More'),
            ),
          ),
        ),
        const ScreenHeader(
          subtitle: 'Budget minus spent',
          title: 'Savings',
        ).reveal(context, 0),
        AsyncView(
          ref.watch(savingsProvider),
          data: (s) {
            if (s.months.isEmpty) {
              return EmptyState(
                icon: LucideIcons.piggyBank,
                title: 'No savings to show yet',
                message:
                    'Set a monthly budget and each month shows how much of it '
                    'was left.',
                actions: [
                  FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(160, 46),
                    ),
                    onPressed: () => editBudget(context, ref, current: null),
                    child: const Text('Set budget'),
                  ),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Total(summary: s).reveal(context, 1),
                const SizedBox(height: 22),
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
                  child: Text('EACH MONTH', style: context.text.labelSmall),
                ),
                for (final (i, m) in s.months.indexed) ...[
                  _MonthCard(saving: m).reveal(context, 2 + i.clamp(0, 6)),
                  const SizedBox(height: 12),
                ],
              ],
            );
          },
        ),
      ],
    );
  }
}

class _Total extends StatelessWidget {
  const _Total({required this.summary});
  final SavingsSummary summary;

  @override
  Widget build(BuildContext context) {
    const white = Color(0xFFFFFFFF);
    final onAccent = white.withValues(alpha: 0.82);
    final finished = summary.finished.length;
    final total = summary.finishedSaved;
    final cur = summary.current;

    return HeroCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            finished == 0
                ? 'Saved so far'
                : total < 0
                ? 'Overspent in total by'
                : 'Saved in total',
            style: context.text.labelLarge!.copyWith(color: onAccent),
          ),
          const SizedBox(height: 6),
          CountUp(
            value: total.abs(),
            format: (v) => pkr(v),
            style: context.text.displaySmall!.copyWith(
              color: white,
              fontSize: 48,
              shadows: [
                Shadow(
                  color: const Color(0xFF000000).withValues(alpha: 0.25),
                  blurRadius: 18,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Text(
            finished == 0
                ? 'No month has finished yet. The first one counts when it ends.'
                : 'Over $finished finished ${finished == 1 ? 'month' : 'months'}'
                      '${summary.overCount > 0 ? ', ${summary.overCount} over budget' : ''}',
            style: context.text.bodyMedium!.copyWith(color: onAccent),
          ),
          if (cur != null) ...[
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: white.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(Radii.input),
                border: Border.all(color: white.withValues(alpha: 0.14)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${monthName(cur.month)} so far',
                      style: context.text.labelLarge!.copyWith(color: white),
                    ),
                  ),
                  Text(
                    cur.over
                        ? 'Over by ${pkr(cur.saved.abs())}'
                        : '${pkr(cur.saved)} left',
                    style: context.text.titleSmall!.copyWith(color: white),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _MonthCard extends StatelessWidget {
  const _MonthCard({required this.saving});
  final MonthSaving saving;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = saving;
    final ratio = s.budget <= 0
        ? (s.spent > 0 ? 1.0 : 0.0)
        : s.spent / s.budget;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        monthName(s.month, withYear: true),
                        style: context.text.titleMedium,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (s.isCurrent) ...[
                      const SizedBox(width: 8),
                      Pill('So far', bg: p.accentSoft, fg: p.accent),
                    ],
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    s.over ? pkr(s.saved.abs()) : pkr(s.saved),
                    style: context.text.titleMedium!.copyWith(
                      color: s.over ? p.warnInk : p.accent,
                    ),
                  ),
                  Text(
                    s.over ? 'over budget' : 'saved',
                    style: context.text.bodySmall,
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          AppProgress(
            value: ratio,
            color: s.over ? p.amber : p.accent,
            height: 8,
          ),
          const SizedBox(height: 10),
          Text(
            'Spent ${pkr(s.spent)} of ${pkr(s.budget)}',
            style: context.text.bodySmall,
          ),
        ],
      ),
    );
  }
}
