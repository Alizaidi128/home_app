import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/motion.dart';
import '../../app/tokens.dart';
import '../../core/dates.dart';
import '../../core/format.dart';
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
    final n = await ref.read(groceryRepositoryProvider).copyFromPreviousMonth(m);
    if (!context.mounted) return;
    showSnack(
      context,
      n == 0
          ? 'Nothing to copy. No earlier month has items, or they are all here.'
          : 'Copied $n ${n == 1 ? 'item' : 'items'} from last time',
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(nowProvider);
    final month = ref.watch(groceryMonthProvider);
    final list = ref.watch(groceryListProvider(month));

    Widget action(IconData icon, String label, VoidCallback onTap) => Semantics(
      button: true,
      label: label,
      child: Pressable(
        onTap: onTap,
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: context.palette.surface,
            shape: BoxShape.circle,
            border: Border.all(color: context.palette.line),
          ),
          child: Icon(icon, size: 20, color: context.palette.ink),
        ),
      ),
    );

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
                LucideIcons.copy,
                "Copy last month's list",
                () => _copyLast(context, ref, month),
              ),
              const SizedBox(width: 10),
              Semantics(
                button: true,
                label: 'Add item',
                child: Pressable(
                  onTap: () => showAddGroceryItemSheet(context, month),
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: context.palette.accent,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      LucideIcons.plus,
                      size: 22,
                      color: context.palette.surface,
                    ),
                  ),
                ),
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
              ? _Empty(month: month, onCopy: () => _copyLast(context, ref, month))
              : _Lines(
                  listId: l.id,
                  month: month,
                  onCopy: () => _copyLast(context, ref, month),
                ),
        ),
      ],
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.month, required this.onCopy});
  final Month month;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) => EmptyState(
    icon: LucideIcons.shoppingCart,
    title: 'No list for ${monthName(month)} yet',
    message: 'Start from last time or add items one by one.',
    actions: [
      OutlinedButton(
        style: OutlinedButton.styleFrom(minimumSize: const Size(150, 46)),
        onPressed: onCopy,
        child: const Text("Copy last month's list"),
      ),
      FilledButton(
        style: FilledButton.styleFrom(minimumSize: const Size(120, 46)),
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
    required this.onCopy,
  });
  final int listId;
  final Month month;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AsyncView(
      ref.watch(groceryLinesProvider(listId)),
      data: (lines) {
        if (lines.isEmpty) return _Empty(month: month, onCopy: onCopy);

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
                      _GroceryRow(
                        view: v,
                        onToggle: () => ref
                            .read(groceryRepositoryProvider)
                            .setBought(v.line.id, !v.line.bought),
                        onEdit: () => showGroceryLineSheet(context, v),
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
