import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../app/tokens.dart';
import '../data/db/month.dart';
import '../state/providers.dart' show glassProvider;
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
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
      child: Column(
        children: [
          RaisedTile(icon: icon, size: 74),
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
            boxShadow: Depth.card(p),
          ),
          child: Icon(icon, size: 18, color: onTap == null ? p.line : p.ink),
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
    final on = p.isDark ? p.ground : Colors.white;
    final fg = selected ? on : p.ink;
    const depth = 3.0;
    // Raised like a key: an edge underneath the face, which sinks when pressed.
    // The edge sits inside the chip's own size, so rows and lists keep their
    // layout.
    return PressBuilder(
      onTap: onTap,
      builder: (context, down) => AnimatedContainer(
        duration: Motion.fast,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(Radii.pill),
          color: selected
              ? edgeOf(p.accent, amount: 0.42)
              : edgeOf(p.surface, amount: p.isDark ? 0.55 : 0.12),
          boxShadow: [
            BoxShadow(
              color: selected
                  ? p.accent.withValues(alpha: down ? 0.12 : 0.30)
                  : p.shadow.withValues(alpha: p.isDark ? 0.4 : 0.10),
              blurRadius: 12,
              spreadRadius: -3,
              offset: const Offset(0, 7),
            ),
          ],
        ),
        padding: const EdgeInsets.only(bottom: depth),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 70),
          transform: Matrix4.translationValues(0, down ? depth - 1 : 0, 0),
          padding: EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 10 - depth / 2,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(Radii.pill),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: selected
                  ? [Color.lerp(p.accent, Colors.white, 0.22)!, p.accent]
                  : [
                      Color.lerp(
                        p.surface,
                        Colors.white,
                        p.isDark ? 0.07 : 0.7,
                      )!,
                      p.surface,
                    ],
            ),
            border: Border.all(
              color: selected
                  ? Colors.white.withValues(alpha: 0.3)
                  : Colors.white.withValues(alpha: p.isDark ? 0.08 : 0.8),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 16, color: selected ? on : p.muted),
                const SizedBox(width: 6),
              ],
              Text(label, style: context.text.labelLarge!.copyWith(color: fg)),
            ],
          ),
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

/// A dialog whose page softly blurs behind it when glass effects are on.
Future<T?> showGlassDialog<T>(
  BuildContext context, {
  required WidgetBuilder builder,
}) {
  final glass = ProviderScope.containerOf(context).read(glassProvider);
  return showDialog<T>(
    context: context,
    barrierColor: glass ? const Color(0x47000000) : null,
    builder: glass ? (ctx) => _BlurBehind(child: builder(ctx)) : builder,
  );
}

/// For pickers that take a `builder` (such as showDatePicker): the same blur.
TransitionBuilder glassPickerBuilder(BuildContext context) {
  final glass = ProviderScope.containerOf(context).read(glassProvider);
  return (ctx, child) => glass ? _BlurBehind(child: child!) : child!;
}

/// Blurs everything painted below it (the page and the dimmed barrier), then
/// shows [child] on top. Taps pass through the blur to the barrier.
class _BlurBehind extends StatelessWidget {
  const _BlurBehind({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned.fill(
        child: IgnorePointer(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
            child: const ColoredBox(color: Color(0x00000000)),
          ),
        ),
      ),
      child,
    ],
  );
}

/// Asks for a whole-rupee amount. Returns null when cancelled or empty.
Future<int?> showAmountDialog(
  BuildContext context, {
  required String title,
  int? initial,
  String? helper,
  String confirmLabel = 'Save',
}) => showGlassDialog<int>(
  context,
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

  void _submit() =>
      Navigator.of(context).pop(int.tryParse(_controller.text.trim()));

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
  final ok = await showGlassDialog<bool>(
    context,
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
}) {
  final blur = ProviderScope.containerOf(context).read(glassProvider);
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    // Lighter dimming with glass on, so the page shows through the sheet.
    barrierColor: blur ? const Color(0x38000000) : null,
    useSafeArea: true,
    useRootNavigator: true,
    showDragHandle: false,
    backgroundColor: Colors.transparent,
    elevation: 0,
    constraints: const BoxConstraints(maxWidth: 520),
    builder: (ctx) => _SheetSurface(
      blur: blur,
      child: Padding(
        // Above the keyboard, or above the phone's own navigation bar when
        // there is no keyboard (the buttons at the foot were hidden behind it).
        padding: EdgeInsets.only(
          bottom: math.max(
            MediaQuery.viewInsetsOf(ctx).bottom,
            MediaQuery.viewPaddingOf(ctx).bottom,
          ),
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: builder(ctx),
        ),
      ),
    ),
  );
}

/// The look of every bottom sheet: rounded top, frosted when [blur] is on,
/// with a drag handle.
class _SheetSurface extends StatelessWidget {
  const _SheetSurface({required this.blur, required this.child});
  final bool blur;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    const radius = BorderRadius.vertical(top: Radius.circular(30));
    Widget body = DecoratedBox(
      decoration: BoxDecoration(
        color: p.surface.withValues(alpha: blur ? (p.isDark ? 0.70 : 0.78) : 1),
        borderRadius: radius,
        border: Border.all(
          color: p.isDark
              ? const Color(0xFFFFFFFF).withValues(alpha: 0.10)
              : p.line,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 40,
            height: 4,
            margin: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              color: p.line,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          Flexible(child: child),
        ],
      ),
    );
    if (blur) {
      body = ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
          child: body,
        ),
      );
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: Depth.floating(p),
      ),
      child: body,
    );
  }
}

void showSnack(
  BuildContext context,
  String message, {
  String? actionLabel,
  VoidCallback? onAction,
}) => showSnackOn(
  ScaffoldMessenger.of(context),
  message,
  actionLabel: actionLabel,
  onAction: onAction,
);

/// Like [showSnack] for a messenger fetched earlier, so it still works after
/// the sheet or screen that asked for it has closed.
void showSnackOn(
  ScaffoldMessengerState m,
  String message, {
  String? actionLabel,
  VoidCallback? onAction,
}) {
  m.hideCurrentSnackBar();
  m.showSnackBar(
    SnackBar(
      content: Text(message),
      duration: onAction == null
          ? const Duration(seconds: 4)
          : const Duration(seconds: 8),
      action: actionLabel == null || onAction == null
          ? null
          : SnackBarAction(label: actionLabel, onPressed: onAction),
    ),
  );
}
