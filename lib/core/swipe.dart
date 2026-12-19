import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../app/tokens.dart';

/// What a swipe to the right does (and how it looks while dragging).
class SwipeAction {
  const SwipeAction({
    required this.label,
    required this.icon,
    required this.onTriggered,
  });
  final String label;
  final IconData icon;

  /// Runs when the swipe is completed. The row then snaps back.
  final Future<void> Function() onTriggered;
}

/// A row you can swipe: right runs [right] (and snaps back), left removes it
/// through [onDelete], which should show an Undo. Works with touch and mouse.
class SwipeRow extends StatelessWidget {
  const SwipeRow({
    super.key,
    required this.id,
    required this.child,
    this.right,
    this.onDelete,
    this.radius = 14,
  });
  final Object id;
  final Widget child;
  final SwipeAction? right;
  final Future<void> Function()? onDelete;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    if (right == null && onDelete == null) return child;

    Widget back(
      Color bg,
      Color fg,
      IconData icon,
      String label,
      bool left,
    ) => Container(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(radius),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 20),
      alignment: left ? Alignment.centerLeft : Alignment.centerRight,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!left)
            Text(label, style: context.text.labelLarge!.copyWith(color: fg)),
          if (!left) const SizedBox(width: 8),
          Icon(icon, size: 18, color: fg),
          if (left) const SizedBox(width: 8),
          if (left)
            Text(label, style: context.text.labelLarge!.copyWith(color: fg)),
        ],
      ),
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Dismissible(
        key: ValueKey(id),
        direction: right != null && onDelete != null
            ? DismissDirection.horizontal
            : right != null
            ? DismissDirection.startToEnd
            : DismissDirection.endToStart,
        // Flutter needs `background` whenever there is a `secondaryBackground`,
        // and uses it for the only direction when there is just one.
        background: right != null
            ? back(p.accentSoft, p.accent, right!.icon, right!.label, true)
            : back(p.warnBg, p.warnInk, LucideIcons.trash2, 'Delete', false),
        secondaryBackground: right != null && onDelete != null
            ? back(p.warnBg, p.warnInk, LucideIcons.trash2, 'Delete', false)
            : null,
        confirmDismiss: (dir) async {
          if (dir == DismissDirection.startToEnd) {
            await right!.onTriggered();
            return false; // stays put; the data change redraws it
          }
          return true;
        },
        onDismissed: (_) => onDelete?.call(),
        child: child,
      ),
    );
  }
}
