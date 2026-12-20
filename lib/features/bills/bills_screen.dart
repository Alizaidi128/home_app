import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/motion.dart';
import '../../app/tokens.dart';
import '../../core/dates.dart';
import '../../core/format.dart';
import '../../core/icons.dart';
import '../../core/swipe.dart';
import '../../core/ui.dart';
import '../../core/widgets.dart';
import '../../data/db/database.dart';
import '../../data/db/month.dart';
import '../../data/db/tables.dart';
import '../../data/repositories/bill_repository.dart';
import '../../state/db_providers.dart';
import '../../state/providers.dart';
import 'bill_form.dart';

class BillsScreen extends ConsumerStatefulWidget {
  const BillsScreen({super.key});

  @override
  ConsumerState<BillsScreen> createState() => _BillsScreenState();
}

class _BillsScreenState extends ConsumerState<BillsScreen> {
  bool _paid = false;

  Future<void> _markPaid(Bill bill) async {
    final amount = await showAmountDialog(
      context,
      title: 'Pay ${bill.name}',
      initial: bill.amount,
      helper: 'Change it if this month\'s bill is different',
      confirmLabel: 'Mark paid',
    );
    if (amount == null || amount <= 0 || !mounted) return;
    await ref
        .read(billRepositoryProvider)
        .markPaid(bill.id, amount: amount, paidOn: ref.read(nowProvider));
    if (!mounted) return;
    showSnack(context, '${bill.name} paid  ·  ${pkr(amount)}');
  }

  @override
  Widget build(BuildContext context) {
    final now = ref.watch(nowProvider);
    final month = ref.watch(currentMonthProvider);

    return PageBody(
      maxWidth: 760,
      children: [
        ScreenHeader(
          subtitle: _paid ? 'Paid this month' : 'Still to pay',
          title: 'Bills',
          trailing: CircleAction(
            icon: LucideIcons.plus,
            label: 'Add bill',
            solid: true,
            onTap: () => showBillSheet(context),
          ),
        ).reveal(context, 0),
        _Segmented(
          paid: _paid,
          onChanged: (v) => setState(() => _paid = v),
        ).reveal(context, 1),
        const SizedBox(height: 16),
        AnimatedSwitcher(
          duration: Motion.base,
          child: KeyedSubtree(
            key: ValueKey(_paid),
            child: _paid
                ? _PaidList(month: month, now: now)
                : _UpcomingList(now: now, onPay: _markPaid),
          ),
        ),
      ],
    );
  }
}

class _UpcomingList extends ConsumerWidget {
  const _UpcomingList({required this.now, required this.onPay});
  final DateTime now;
  final ValueChanged<Bill> onPay;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    return AsyncView(
      ref.watch(upcomingBillsProvider),
      data: (list) {
        if (list.isEmpty) {
          return EmptyState(
            icon: LucideIcons.calendarDays,
            title: 'No bills to pay',
            message:
                'Add rent, electricity, internet and the rest, and you '
                'will see what is due and when.',
            actions: [
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(140, 46)),
                onPressed: () => showBillSheet(context),
                child: const Text('Add a bill'),
              ),
            ],
          );
        }
        final total = list.fold<int>(0, (a, b) => a + b.amount);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                '${pkr(total)} across ${list.length} '
                '${list.length == 1 ? 'bill' : 'bills'}',
                style: context.text.bodySmall,
              ),
            ),
            for (final b in list)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: SwipeRow(
                  id: 'bill-${b.id}',
                  radius: Radii.card,
                  right: SwipeAction(
                    label: 'Mark paid',
                    icon: LucideIcons.check,
                    onTriggered: () async => onPay(b),
                  ),
                  child: AppCard(
                    padding: const EdgeInsets.all(16),
                    onTap: () => showBillSheet(context, bill: b),
                    child: Row(
                      children: [
                        CategoryBadge(
                          icon: iconFor(b.icon),
                          color: p.categories[2],
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(b.name, style: context.text.titleSmall),
                              const SizedBox(height: 2),
                              Text(
                                _dueText(b, now),
                                style: context.text.bodySmall!.copyWith(
                                  color: daysUntil(b.dueDate, now) <= 3
                                      ? p.warnInk
                                      : p.muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(pkr(b.amount), style: context.text.titleSmall),
                        const SizedBox(width: 10),
                        Semantics(
                          button: true,
                          label: 'Mark ${b.name} paid',
                          child: Pressable(
                            onTap: () => onPay(b),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 9,
                              ),
                              decoration: BoxDecoration(
                                color: p.accentSoft,
                                borderRadius: BorderRadius.circular(Radii.pill),
                              ),
                              child: Text(
                                'Paid',
                                style: context.text.labelMedium!.copyWith(
                                  color: p.accent,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  static String _dueText(Bill b, DateTime now) {
    final base = dueLabel(daysUntil(b.dueDate, now));
    final repeat = b.repeatMode == BillRepeat.monthly ? '  ·  monthly' : '';
    return '$base  ·  ${shortDate(b.dueDate)}$repeat';
  }
}

class _PaidList extends ConsumerWidget {
  const _PaidList({required this.month, required this.now});
  final Month month;
  final DateTime now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    return AsyncView(
      ref.watch(billPaymentsProvider(month)),
      data: (list) {
        if (list.isEmpty) {
          return const EmptyState(
            icon: LucideIcons.circleCheck,
            title: 'Nothing paid yet this month',
            message: 'Bills you mark as paid show up here.',
          );
        }
        final total = list.fold<int>(0, (a, e) => a + e.amount);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                '${pkr(total)} across ${list.length} '
                '${list.length == 1 ? 'payment' : 'payments'}',
                style: context.text.bodySmall,
              ),
            ),
            for (final e in list)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: AppCard(
                  padding: const EdgeInsets.all(16),
                  onTap: () => context.push('/expense/${e.id}'),
                  child: Row(
                    children: [
                      CategoryBadge(
                        icon: LucideIcons.circleCheck,
                        color: p.accent,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(e.title, style: context.text.titleSmall),
                            const SizedBox(height: 2),
                            Text(
                              'Paid  ·  ${dayLabel(e.date, now)}',
                              style: context.text.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      Text(pkr(e.amount), style: context.text.titleSmall),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _Segmented extends StatelessWidget {
  const _Segmented({required this.paid, required this.onChanged});
  final bool paid;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget seg(String label, bool value) => Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(value),
        child: Center(
          child: AnimatedDefaultTextStyle(
            duration: Motion.fast,
            style: context.text.labelLarge!.copyWith(
              color: paid == value
                  ? (p.isDark ? p.ground : Colors.white)
                  : p.ink,
            ),
            child: Text(label),
          ),
        ),
      ),
    );

    return Container(
      height: 50,
      padding: const EdgeInsets.all(4),
      // A recessed track the raised thumb slides along.
      decoration: BoxDecoration(
        color: Color.lerp(p.ground, p.surface, p.isDark ? 0.25 : 0.0),
        borderRadius: BorderRadius.circular(Radii.pill),
        border: Border.all(color: p.line),
        boxShadow: [
          BoxShadow(
            color: Colors.white.withValues(alpha: p.isDark ? 0.04 : 0.8),
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Stack(
        children: [
          AnimatedAlign(
            duration: Motion.base,
            curve: Motion.curve,
            alignment: paid ? Alignment.centerRight : Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: 0.5,
              child: Container(
                margin: const EdgeInsets.only(bottom: 3),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(Radii.pill),
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color.lerp(p.accent, Colors.white, 0.22)!,
                      p.accent,
                    ],
                  ),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.3),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: edgeOf(p.accent, amount: 0.42),
                      offset: const Offset(0, 3),
                    ),
                    BoxShadow(
                      color: p.accent.withValues(alpha: 0.35),
                      blurRadius: 14,
                      spreadRadius: -3,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Row(children: [seg('Upcoming', false), seg('Paid', true)]),
        ],
      ),
    );
  }
}
