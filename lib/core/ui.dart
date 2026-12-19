import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../app/tokens.dart';
import '../data/db/month.dart';
import 'dates.dart';
import 'widgets.dart';

/// Shows [data] once loaded. Nothing while loading (local data is near
/// instant, so a spinner would only flicker); a plain message on error.
class AsyncView<T> extends StatelessWidget {
  const AsyncView(this.value, {super.key, required this.data});
  final AsyncValue<T> value;
  final Widget Function(T) data;

  @override
  Widget build(BuildContext context) => value.when(
    data: data,
    loading: () => const SizedBox.shrink(),
    error: (e, _) => AppCard(
      child: Text(
        'Could not read the data: $e',
        style: context.text.bodyMedium!.copyWith(color: context.palette.muted),
      ),
    ),
  );
}

/// Friendly message for a list with nothing in it yet.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.actions = const [],
  });
  final IconData icon;
  final String title;
  final String? message;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
      child: Column(
        children: [
          CategoryBadge(icon: icon, color: p.accent, size: 56),
          const SizedBox(height: 16),
          Text(title, style: context.text.titleMedium),
          if (message != null) ...[
            const SizedBox(height: 6),
            Text(
              message!,
              textAlign: TextAlign.center,
              style: context.text.bodySmall,
            ),
          ],
          if (actions.isNotEmpty) ...[
            const SizedBox(height: 20),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.center,
              children: actions,
            ),
          ],
        ],
      ),
    );
  }
}

/// "‹  December 2026  ›". Future months are only reachable when [allowFuture].
class MonthSwitcher extends StatelessWidget {
  const MonthSwitcher({
    super.key,
    required this.month,
    required this.now,
    required this.onChanged,
    this.allowFuture = false,
  });
  final Month month;
  final DateTime now;
  final ValueChanged<Month> onChanged;
  final bool allowFuture;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final canNext = allowFuture || month.compareTo(Month.fromDate(now)) < 0;

    Widget arrow(IconData icon, String label, VoidCallback? onTap) => Semantics(
      button: true,
      label: label,
      child: Pressable(
        onTap: onTap,
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: p.surface,
            shape: BoxShape.circle,
            border: Border.all(color: p.line),
          ),
          child: Icon(
            icon,
            size: 18,
            color: onTap == null ? p.line : p.ink,
          ),
        ),
      ),
    );

    return Row(
      children: [
        arrow(
          LucideIcons.chevronLeft,
          'Previous month',
          () => onChanged(month.previous),
        ),
        Expanded(
          child: Center(
            child: AnimatedSwitcher(
              duration: Motion.fast,
              child: Text(
                monthName(month, withYear: true),
                key: ValueKey(month),
                style: context.text.titleSmall,
              ),
            ),
          ),
        ),
        arrow(
          LucideIcons.chevronRight,
          'Next month',
          canNext ? () => onChanged(month.next) : null,
        ),
      ],
    );
  }
}

/// A selectable pill, optionally with an icon.
class SelectChip extends StatelessWidget {
  const SelectChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Pressable(
      onTap: onTap,
      child: AnimatedContainer(
        duration: Motion.fast,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? p.accentSoft : p.surface,
          borderRadius: BorderRadius.circular(Radii.pill),
          border: Border.all(color: selected ? p.accent : p.line),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 16, color: selected ? p.accent : p.muted),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: context.text.labelLarge!.copyWith(
                color: selected ? p.accent : p.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Small text action, e.g. "See all".
class LinkText extends StatelessWidget {
  const LinkText(this.text, {super.key, required this.onTap});
  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: onTap,
    child: Text(
      text,
      style: context.text.labelMedium!.copyWith(color: context.palette.accent),
    ),
  );
}

final _digits = FilteringTextInputFormatter.digitsOnly;

/// Whole-rupee input formatter.
List<TextInputFormatter> get rupeeInput => [_digits];

/// Asks for a whole-rupee amount. Returns null when cancelled or empty.
Future<int?> showAmountDialog(
  BuildContext context, {
  required String title,
  int? initial,
  String? helper,
  String confirmLabel = 'Save',
}) => showDialog<int>(
  context: context,
  builder: (_) => _AmountDialog(
    title: title,
    initial: initial,
    helper: helper,
    confirmLabel: confirmLabel,
  ),
);

/// Owns its controller, so it is disposed only once the dialog has fully
/// left the screen (not while its closing animation is still drawing it).
class _AmountDialog extends StatefulWidget {
  const _AmountDialog({
    required this.title,
    required this.initial,
    required this.helper,
    required this.confirmLabel,
  });
  final String title;
  final int? initial;
  final String? helper;
  final String confirmLabel;

  @override
  State<_AmountDialog> createState() => _AmountDialogState();
}

class _AmountDialogState extends State<_AmountDialog> {
  late final _controller = TextEditingController(
    text: widget.initial == null ? '' : '${widget.initial}',
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() => Navigator.of(context).pop(int.tryParse(_controller.text.trim()));

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: TextField(
      controller: _controller,
      autofocus: true,
      keyboardType: TextInputType.number,
      inputFormatters: rupeeInput,
      onSubmitted: (_) => _submit(),
      decoration: InputDecoration(prefixText: 'Rs ', helperText: widget.helper),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      FilledButton(
        style: FilledButton.styleFrom(minimumSize: const Size(96, 44)),
        onPressed: _submit,
        child: Text(widget.confirmLabel),
      ),
    ],
  );
}

Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  String? message,
  String confirmLabel = 'Delete',
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: message == null ? null : Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(96, 44)),
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return ok ?? false;
}

/// A bottom sheet that scrolls and rises above the keyboard.
Future<T?> showFormSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  constraints: const BoxConstraints(maxWidth: 520),
  builder: (ctx) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
      child: builder(ctx),
    ),
  ),
);

void showSnack(BuildContext context, String message) {
  final m = ScaffoldMessenger.of(context);
  m.hideCurrentSnackBar();
  m.showSnackBar(SnackBar(content: Text(message)));
}
