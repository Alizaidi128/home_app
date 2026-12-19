import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/tokens.dart';
import '../../core/dates.dart';
import '../../core/format.dart';
import '../../core/icons.dart';
import '../../core/widgets.dart';
import '../../data/repositories/expense_repository.dart';

/// One expense in a list: category badge, title, "Category · day", amount.
class ExpenseRow extends StatelessWidget {
  const ExpenseRow({
    super.key,
    required this.item,
    required this.now,
    this.onTap,
  });
  final ExpenseWithCategory item;
  final DateTime now;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final e = item.expense;
    final c = item.category;
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          CategoryBadge(
            icon: iconFor(c.icon),
            color: p.categories[c.colorIndex % p.categories.length],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  e.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.titleSmall,
                ),
                Text(
                  '${c.name}  ·  ${dayLabel(e.date, now)}',
                  style: context.text.bodySmall,
                ),
                if (e.note != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Row(
                      children: [
                        Icon(LucideIcons.stickyNote, size: 12, color: p.muted),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            e.note!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.bodySmall,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          Text('-${pkr(e.amount)}', style: context.text.titleSmall),
        ],
      ),
    );
    return onTap == null
        ? row
        : GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: row,
          );
  }
}
