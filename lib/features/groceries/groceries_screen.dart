import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/motion.dart';
import '../../app/tokens.dart';
import '../../core/dates.dart';
import '../../core/format.dart';
import '../../core/swipe.dart';
import '../../core/ui.dart';
import '../../core/widgets.dart';
import '../../data/db/month.dart';
import '../../data/repositories/grocery_repository.dart';
import '../../state/db_providers.dart';
import '../../state/providers.dart';
import 'grocery_forms.dart';

class GroceriesScreen extends ConsumerWidget {
  const GroceriesScreen({super.key});

  Future<void> _copyLast(BuildContext context, WidgetRef ref, Month m) async {
    final n = await ref
        .read(groceryRepositoryProvider)
        .copyFromPreviousMonth(m);
    if (!context.mounted) return;
    showSnack(
      context,
      n == 0
          ? 'Nothing to copy. No earlier month has items, or they are all here.'
          : 'Copied $n ${n == 1 ? 'item' : 'items'} from last time',
    );
  }

  Future<void> _startUsual(BuildContext context, WidgetRef ref, Month m) async {
    final n = await ref.read(groceryRepositoryProvider).fillFromUsualList(m);
    if (!context.mounted) return;
    showSnack(
      context,
      n == 0
          ? 'Your usual items are already on this list.'
          : 'Added $n usual ${n == 1 ? 'item' : 'items'} with their rates',
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(nowProvider);
    final month = ref.watch(groceryMonthProvider);
    final usual = ref.watch(_hasUsualListProvider);
    final list = ref.watch(groceryListProvider(month));

    // Four round buttons sit beside the title; slightly smaller so "Groceries"
    // stays on one line on a narrow phone.
    Widget action(IconData icon, String label, VoidCallback onTap) =>
        CircleAction(icon: icon, label: label, onTap: onTap, size: 38);

    return PageBody(
      maxWidth: 760,
      children: [
        ScreenHeader(
          subtitle: '${monthName(month)} list',
          title: 'Groceries',
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              action(
                LucideIcons.listChecks,
                'Shopping list',
                () => context.push('/groceries/shopping'),
              ),
              const SizedBox(width: 6),
              action(
                LucideIcons.tag,
                'Rate list',
                () => context.push('/groceries/rates'),
              ),
              const SizedBox(width: 6),
              action(
                LucideIcons.copy,
                "Copy last month's list",
                () => _copyLast(context, ref, month),
              ),
              const SizedBox(width: 6),
              CircleAction(
                icon: LucideIcons.plus,
                label: 'Add item',
                solid: true,
                size: 38,
                onTap: () => showAddGroceryItemSheet(context, month),
              ),
            ],
          ),
        ).reveal(context, 0),
        MonthSwitcher(
          month: month,
          now: now,
          allowFuture: true,
          onChanged: (m) => ref.read(groceryMonthProvider.notifier).set(m),
        ).reveal(context, 1),
        const SizedBox(height: 16),
        AsyncView(
          list,
          data: (l) => l == null
              ? _Empty(
                  month: month,
                  hasUsual: usual,
                  onCopy: () => _copyLast(context, ref, month),
                  onUsual: () => _startUsual(context, ref, month),
                )
              : _Lines(
                  listId: l.id,
                  month: month,
                  hasUsual: usual,
                  onCopy: () => _copyLast(context, ref, month),
                  onUsual: () => _startUsual(context, ref, month),
                ),
        ),
      ],
    );
  }
}

/// True while at least one item in the rate list has a usual quantity.
final _hasUsualListProvider = Provider<bool>(
  (ref) =>
      ref.watch(rateListProvider).value?.any((r) => r.item.usualQty != null) ??
      false,
);

class _Empty extends StatelessWidget {
  const _Empty({
    required this.month,
    required this.hasUsual,
    required this.onCopy,
    required this.onUsual,
  });
  final Month month;
  final bool hasUsual;
  final VoidCallback onCopy;
  final VoidCallback onUsual;

  @override
  Widget build(BuildContext context) => EmptyState(
    icon: LucideIcons.shoppingCart,
    title: 'No list for ${monthName(month)} yet',
    message: hasUsual
        ? 'Start from your usual list, copy last month, or add items one by one.'
        : 'Start from last time or add items one by one.',
    actions: [
      if (hasUsual)
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(150, 46)),
          onPressed: onUsual,
          child: const Text('Start from my usual list'),
        ),
      OutlinedButton(
        style: OutlinedButton.styleFrom(minimumSize: const Size(150, 46)),
        onPressed: onCopy,
        child: const Text("Copy last month's list"),
      ),
      OutlinedButton(
        style: OutlinedButton.styleFrom(minimumSize: const Size(120, 46)),
        onPressed: () => showAddGroceryItemSheet(context, month),
        child: const Text('Add item'),
      ),
    ],
  );
}

class _Lines extends ConsumerWidget {
  const _Lines({
    required this.listId,
    required this.month,
    required this.hasUsual,
    required this.onCopy,
    required this.onUsual,
  });
  final int listId;
  final Month month;
  final bool hasUsual;
  final VoidCallback onCopy;
  final VoidCallback onUsual;

  /// Swipe-to-delete, with an Undo that puts the line back as it was.
  Future<void> _deleteLine(
    BuildContext context,
    WidgetRef ref,
    GroceryLineView v,
  ) async {
    final repo = ref.read(groceryRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    final l = v.line;
    await repo.deleteLine(l.id);
    showSnackOn(
      messenger,
      'Removed ${v.item.name}',
      actionLabel: 'Undo',
      onAction: () async {
        final id = await repo.addLine(
          listId: l.listId,
          itemId: l.itemId,
          qty: l.qty,
          unit: l.unit,
          estUnitPrice: l.estUnitPrice,
          store: l.store,
          notes: l.notes,
        );
        if (l.bought) await repo.setBought(id, true, actualPaid: l.actualPaid);
      },
    );
  }

  /// Check all and Uncheck all change a whole month at once, so say which
  /// month and how many items before doing it.
  Future<void> _confirmAll(
    BuildContext context,
    WidgetRef ref, {
    required bool tick,
    required int count,
  }) async {
    final name = monthName(month, withYear: true);
    final items = count == 1 ? '1 item' : '$count items';
    final ok = await confirmDialog(
      context,
      title: tick ? 'Tick $items in $name?' : 'Untick $items in $name?',
      message: tick
          ? 'They count as bought and are added to Spending as groceries.'
          : 'Their Spending entries from groceries are removed.',
      confirmLabel: tick ? 'Check all' : 'Uncheck all',
    );
    if (!ok) return;
    await ref.read(groceryRepositoryProvider).setAllBought(listId, tick);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AsyncView(
      ref.watch(groceryLinesProvider(listId)),
      data: (lines) {
        if (lines.isEmpty) {
          return _Empty(
            month: month,
            hasUsual: hasUsual,
            onCopy: onCopy,
            onUsual: onUsual,
          );
        }

        final t = GroceryTotals.of(lines);
        final groups = <int, List<GroceryLineView>>{};
        for (final l in lines) {
          groups.putIfAbsent(l.category.id, () => []).add(l);
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${t.boughtCount} of ${t.lineCount} bought',
                          style: context.text.titleMedium,
                        ),
                      ),
                      Text(
                        '${pkr(t.actual)} / ${pkr(t.estimated)}',
                        style: context.text.bodySmall,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  AppProgress(
                    value: t.lineCount == 0 ? 0 : t.boughtCount / t.lineCount,
                  ),
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () => _confirmAll(
                        context,
                        ref,
                        tick: t.boughtCount < t.lineCount,
                        count: t.boughtCount < t.lineCount
                            ? t.lineCount - t.boughtCount
                            : t.boughtCount,
                      ),
                      icon: Icon(
                        t.boughtCount < t.lineCount
                            ? LucideIcons.checkCheck
                            : LucideIcons.undo2,
                        size: 18,
                      ),
                      label: Text(
                        t.boughtCount < t.lineCount
                            ? 'Check all'
                            : 'Uncheck all',
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            for (final entry in groups.entries) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
                child: Text(
                  entry.value.first.category.name.toUpperCase(),
                  style: context.text.labelSmall,
                ),
              ),
              AppCard(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Column(
                  children: [
                    for (final v in entry.value)
                      SwipeRow(
                        id: 'line-${v.line.id}',
                        right: SwipeAction(
                          label: v.line.bought ? 'Not bought' : 'Bought',
                          icon: v.line.bought
                              ? LucideIcons.undo2
                              : LucideIcons.check,
                          onTriggered: () => ref
                              .read(groceryRepositoryProvider)
                              .setBought(v.line.id, !v.line.bought),
                        ),
                        onDelete: () => _deleteLine(context, ref, v),
                        child: _GroceryRow(
                          view: v,
                          onToggle: () => ref
                              .read(groceryRepositoryProvider)
                              .setBought(v.line.id, !v.line.bought),
                          onEdit: () => showGroceryLineSheet(context, v),
                        ),
                      ),
                    TotalRow(
                      label: 'Subtotal',
                      hint: _boughtHint(entry.value),
                      amount: pkr(
                        entry.value.fold<int>(
                          0,
                          (a, v) => a + v.effectiveTotal,
                        ),
                      ),
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
            ],
          ],
        );
      },
    );
  }
}

class _GroceryRow extends StatelessWidget {
  const _GroceryRow({
    required this.view,
    required this.onToggle,
    required this.onEdit,
  });
  final GroceryLineView view;
  final VoidCallback onToggle;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = view.line;
    final checked = l.bought;
    final detail = [
      qtyLabel(l.qty, l.unit),
      if (l.store != null) l.store!,
    ].join('  ·  ');

    return Row(
      children: [
        Semantics(
          button: true,
          checked: checked,
          label: '${view.item.name} bought',
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
              child: AnimatedContainer(
                duration: Motion.fast,
                curve: Curves.easeOut,
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: checked ? p.accent : Colors.transparent,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: checked ? p.accent : p.line,
                    width: 2,
                  ),
                ),
                child: AnimatedScale(
                  scale: checked ? 1 : 0,
                  duration: Motion.fast,
                  curve: Curves.easeOutBack,
                  child: Icon(LucideIcons.check, size: 14, color: p.surface),
                ),
              ),
            ),
          ),
        ),
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onEdit,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(0, 10, 12, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AnimatedDefaultTextStyle(
                          duration: Motion.fast,
                          style: context.text.titleSmall!.copyWith(
                            color: checked ? p.muted : p.ink,
                            decoration: checked
                                ? TextDecoration.lineThrough
                                : TextDecoration.none,
                          ),
                          child: Text(view.item.name),
                        ),
                        Text(
                          detail,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 84,
                    child: Text(
                      pkr(view.effectiveTotal, symbol: false),
                      textAlign: TextAlign.right,
                      style: context.text.titleSmall!.copyWith(
                        // Accent once the real amount is in.
                        color: l.actualPaid != null ? p.accent : p.ink,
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
  }
}

/// "2 of 3 bought: Rs 1,380" under a group's subtotal, or null when nothing in
/// the group is bought yet.
String? _boughtHint(List<GroceryLineView> lines) {
  final bought = lines.where((l) => l.line.bought).toList();
  if (bought.isEmpty) return null;
  final sum = bought.fold<int>(0, (a, l) => a + l.effectiveTotal);
  return '${bought.length} of ${lines.length} bought: ${pkr(sum)}';
}
