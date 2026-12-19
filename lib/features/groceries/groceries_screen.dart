import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/motion.dart';
import '../../app/tokens.dart';
import '../../core/format.dart';
import '../../core/widgets.dart';
import '../../data/sample.dart';
import '../../state/providers.dart';

class GroceriesScreen extends ConsumerWidget {
  const GroceriesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bought = ref.watch(boughtProvider);
    final groups = <String, List<GroceryItem>>{};
    for (final i in groceryItems) {
      groups.putIfAbsent(i.group, () => []).add(i);
    }
    final estTotal = groceryItems.fold<int>(0, (a, b) => a + b.price);
    final doneTotal = groceryItems
        .where((i) => bought.contains(i.name))
        .fold<int>(0, (a, b) => a + b.price);

    return PageBody(
      maxWidth: 760,
      children: [
        const ScreenHeader(
          subtitle: 'December list',
          title: 'Groceries',
        ).reveal(context, 0),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${bought.length} of ${groceryItems.length} bought',
                      style: context.text.titleMedium,
                    ),
                  ),
                  Text(
                    '${pkr(doneTotal)} / ${pkr(estTotal)}',
                    style: context.text.bodySmall,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              AppProgress(value: bought.length / groceryItems.length),
            ],
          ),
        ).reveal(context, 1),
        const SizedBox(height: 16),
        for (final entry in groups.entries) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
            child: Text(
              entry.key.toUpperCase(),
              style: context.text.labelSmall,
            ),
          ),
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Column(
              children: [
                for (final item in entry.value)
                  _GroceryRow(
                    item: item,
                    checked: bought.contains(item.name),
                    onTap: () =>
                        ref.read(boughtProvider.notifier).toggle(item.name),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}

class _GroceryRow extends StatelessWidget {
  const _GroceryRow({
    required this.item,
    required this.checked,
    required this.onTap,
  });
  final GroceryItem item;
  final bool checked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        child: Row(
          children: [
            AnimatedContainer(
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
            const SizedBox(width: 14),
            Expanded(
              child: AnimatedDefaultTextStyle(
                duration: Motion.fast,
                style: context.text.titleSmall!.copyWith(
                  color: checked ? p.muted : p.ink,
                  decoration: checked
                      ? TextDecoration.lineThrough
                      : TextDecoration.none,
                ),
                child: Text(item.name),
              ),
            ),
            Text(item.qty, style: context.text.bodySmall),
            const SizedBox(width: 14),
            SizedBox(
              width: 72,
              child: Text(
                pkr(item.price, symbol: false),
                textAlign: TextAlign.right,
                style: context.text.titleSmall,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
