import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/shell.dart' show AmbientBackdrop;
import '../../app/tokens.dart';
import '../../core/dates.dart';
import '../../core/format.dart';
import '../../core/haptics.dart';
import '../../core/icons.dart';
import '../../core/ui.dart';
import '../../core/widgets.dart';
import '../../data/db/database.dart' show Category;
import '../../state/db_providers.dart';
import '../../state/providers.dart';

/// Add an expense, or edit one when [expenseId] is given.
class AddExpenseScreen extends ConsumerStatefulWidget {
  const AddExpenseScreen({super.key, this.expenseId});
  final int? expenseId;

  @override
  ConsumerState<AddExpenseScreen> createState() => _AddExpenseScreenState();
}

class _AddExpenseScreenState extends ConsumerState<AddExpenseScreen> {
  static const _maxDigits = 9;

  final _title = TextEditingController();
  final _titleFocus = FocusNode();
  final _titleKey = GlobalKey();
  final _note = TextEditingController();
  final _noteFocus = FocusNode();
  final _noteKey = GlobalKey();
  bool _showNote = false;

  /// Holds keyboard focus while no text field does, so digits go to the amount.
  final _keys = FocusNode(debugLabel: 'amount keys');
  List<Category> _categories = const [];
  String _amount = '0';
  int? _categoryId;
  late DateTime _date;
  bool _loading = false;
  bool _saving = false;

  bool get _editing => widget.expenseId != null;
  int get _value => int.tryParse(_amount) ?? 0;

  @override
  void initState() {
    super.initState();
    _date = dayOfNow();
    if (_editing) {
      _loading = true;
      _load();
    }
  }

  DateTime dayOfNow() {
    final n = ref.read(nowProvider);
    return DateTime(n.year, n.month, n.day);
  }

  Future<void> _load() async {
    final e = await ref
        .read(expenseRepositoryProvider)
        .getById(widget.expenseId!);
    if (!mounted) return;
    if (e == null) {
      context.pop(); // deleted elsewhere
      return;
    }
    setState(() {
      _amount = '${e.amount}';
      _categoryId = e.categoryId;
      _title.text = e.title;
      _note.text = e.note ?? '';
      _showNote = (e.note ?? '').isNotEmpty;
      _date = e.date;
      _loading = false;
    });
  }

  @override
  void dispose() {
    _title.dispose();
    _titleFocus.dispose();
    _note.dispose();
    _noteFocus.dispose();
    _keys.dispose();
    super.dispose();
  }

  static final _digitKeys = <LogicalKeyboardKey, String>{
    LogicalKeyboardKey.digit0: '0',
    LogicalKeyboardKey.digit1: '1',
    LogicalKeyboardKey.digit2: '2',
    LogicalKeyboardKey.digit3: '3',
    LogicalKeyboardKey.digit4: '4',
    LogicalKeyboardKey.digit5: '5',
    LogicalKeyboardKey.digit6: '6',
    LogicalKeyboardKey.digit7: '7',
    LogicalKeyboardKey.digit8: '8',
    LogicalKeyboardKey.digit9: '9',
    LogicalKeyboardKey.numpad0: '0',
    LogicalKeyboardKey.numpad1: '1',
    LogicalKeyboardKey.numpad2: '2',
    LogicalKeyboardKey.numpad3: '3',
    LogicalKeyboardKey.numpad4: '4',
    LogicalKeyboardKey.numpad5: '5',
    LogicalKeyboardKey.numpad6: '6',
    LogicalKeyboardKey.numpad7: '7',
    LogicalKeyboardKey.numpad8: '8',
    LogicalKeyboardKey.numpad9: '9',
  };

  /// A click anywhere except the title field gives the keys back to the amount.
  void _onPointerDown(PointerDownEvent e) {
    for (final (focus, key) in [
      (_titleFocus, _titleKey),
      (_noteFocus, _noteKey),
    ]) {
      if (!focus.hasFocus) continue;
      final box = key.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.attached) return;
      if (!(Offset.zero & box.size).contains(box.globalToLocal(e.position))) {
        _keys.requestFocus();
      }
    }
  }

  /// Keyboard for the amount: digits and numpad type it, Backspace deletes,
  /// Enter saves, Esc closes. Ignored while the title field is being typed in.
  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent || _titleFocus.hasFocus || _noteFocus.hasFocus) {
      return KeyEventResult.ignored;
    }
    // Ctrl/Alt/Meta shortcuts (copy, paste, Alt+F4...) are not ours.
    final hk = HardwareKeyboard.instance;
    if (hk.isControlPressed || hk.isAltPressed || hk.isMetaPressed) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    final digit = _digitKeys[key];
    if (digit != null) {
      _press(digit);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.backspace ||
        key == LogicalKeyboardKey.delete) {
      _press('del');
      return KeyEventResult.handled;
    }
    if (event is KeyDownEvent) {
      if (key == LogicalKeyboardKey.enter ||
          key == LogicalKeyboardKey.numpadEnter) {
        _save(_categories);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.escape) {
        context.pop();
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  void _press(String k) {
    tapFeedback(ref);
    setState(() {
      if (k == 'del') {
        _amount = _amount.length <= 1
            ? '0'
            : _amount.substring(0, _amount.length - 1);
      } else {
        final next = _amount == '0' ? k : '$_amount$k';
        if (next.length <= _maxDigits && next != '00') _amount = next;
      }
    });
  }

  Future<void> _pickDate() async {
    final now = ref.read(nowProvider);
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      builder: glassPickerBuilder(context),
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year, now.month, now.day),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _save(List<Category> categories) async {
    final categoryId = _categoryId;
    if (_value <= 0 || categoryId == null || _saving) return;
    setState(() => _saving = true);
    final repo = ref.read(expenseRepositoryProvider);
    final typed = _title.text.trim();
    final title = typed.isNotEmpty
        ? typed
        : categories.firstWhere((c) => c.id == categoryId).name;
    if (_editing) {
      await repo.edit(
        widget.expenseId!,
        title: title,
        categoryId: categoryId,
        amount: _value,
        date: _date,
        note: _note.text,
      );
    } else {
      await repo.add(
        title: title,
        categoryId: categoryId,
        amount: _value,
        date: _date,
        note: _note.text,
      );
    }
    if (!mounted) return;
    showSnack(context, _editing ? 'Expense updated' : 'Expense saved');
    context.pop();
  }

  Future<void> _delete() async {
    final ok = await confirmDialog(
      context,
      title: 'Delete this expense?',
      message: '${_title.text.trim()}  ·  ${pkr(_value)}',
    );
    if (!ok || !mounted) return;
    await ref.read(expenseRepositoryProvider).delete(widget.expenseId!);
    if (!mounted) return;
    showSnack(context, 'Expense deleted');
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final now = ref.watch(nowProvider);
    final categories = ref.watch(categoriesProvider).value ?? const [];
    _categories = categories;
    final canSave = _value > 0 && _categoryId != null && !_saving;

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _onPointerDown,
      child: Focus(
        focusNode: _keys,
        autofocus: true,
        onKeyEvent: _onKey,
        child: Scaffold(
          backgroundColor: p.ground,
          body: Stack(
            children: [
              const Positioned.fill(child: AmbientBackdrop()),
              SafeArea(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: _loading
                        ? const SizedBox.shrink()
                        : LayoutBuilder(
                            builder: (context, box) => SingleChildScrollView(
                              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  minHeight: box.maxHeight - 24,
                                ),
                                child: IntrinsicHeight(
                                  child: Column(
                                    children: [
                                      Row(
                                        children: [
                                          IconButton(
                                            tooltip: 'Close',
                                            onPressed: () => context.pop(),
                                            icon: Icon(
                                              LucideIcons.x,
                                              color: p.ink,
                                            ),
                                          ),
                                          const SizedBox(width: 4),
                                          Expanded(
                                            child: Text(
                                              _editing
                                                  ? 'Edit expense'
                                                  : 'Add expense',
                                              style: context.text.titleLarge,
                                            ),
                                          ),
                                          if (_editing)
                                            IconButton(
                                              tooltip: 'Delete expense',
                                              onPressed: _delete,
                                              icon: Icon(
                                                LucideIcons.trash2,
                                                color: p.muted,
                                              ),
                                            ),
                                        ],
                                      ),
                                      const SizedBox(height: 20),
                                      Text(
                                        'Amount',
                                        style: context.text.bodySmall,
                                      ),
                                      const SizedBox(height: 4),
                                      FittedBox(
                                        child: Text(
                                          'Rs ${pkr(_value, symbol: false)}',
                                          style: context.text.displaySmall,
                                        ),
                                      ),
                                      const SizedBox(height: 24),
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 8,
                                        alignment: WrapAlignment.center,
                                        children: [
                                          for (final c in categories)
                                            SelectChip(
                                              label: c.name,
                                              icon: iconFor(c.icon),
                                              selected: _categoryId == c.id,
                                              onTap: () => setState(
                                                () => _categoryId = c.id,
                                              ),
                                            ),
                                        ],
                                      ),
                                      const SizedBox(height: 16),
                                      Row(
                                        children: [
                                          Expanded(
                                            child: TextField(
                                              key: _titleKey,
                                              controller: _title,
                                              focusNode: _titleFocus,
                                              textInputAction:
                                                  TextInputAction.done,
                                              // The screen-level Listener hands the
                                              // keys back on a click elsewhere.
                                              onTapOutside: (_) {},
                                              onSubmitted: (_) {
                                                _keys.requestFocus();
                                                _save(categories);
                                              },
                                              textCapitalization:
                                                  TextCapitalization.sentences,
                                              maxLength: 120,
                                              buildCounter: (
                                                _, {
                                                required currentLength,
                                                required isFocused,
                                                maxLength,
                                              }) => null,
                                              decoration: const InputDecoration(
                                                hintText: 'What was it for? (optional)',
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          Pressable(
                                            onTap: _pickDate,
                                            child: Container(
                                              height: 50,
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 14,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: p.surface,
                                                borderRadius:
                                                    BorderRadius.circular(
                                                      Radii.input,
                                                    ),
                                                border: Border.all(
                                                  color: p.line,
                                                ),
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(
                                                    LucideIcons.calendar,
                                                    size: 16,
                                                    color: p.muted,
                                                  ),
                                                  const SizedBox(width: 8),
                                                  Text(
                                                    dayLabel(_date, now),
                                                    style:
                                                        context.text.labelLarge,
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 10),
                                      _showNote
                                          ? TextField(
                                              key: _noteKey,
                                              controller: _note,
                                              focusNode: _noteFocus,
                                              autofocus: !_editing,
                                              onTapOutside: (_) {},
                                              onSubmitted: (_) =>
                                                  _keys.requestFocus(),
                                              textCapitalization:
                                                  TextCapitalization.sentences,
                                              maxLength: 300,
                                              buildCounter: (
                                                _, {
                                                required currentLength,
                                                required isFocused,
                                                maxLength,
                                              }) => null,
                                              decoration: const InputDecoration(
                                                hintText: 'Note (optional)',
                                                prefixIcon: Icon(
                                                  LucideIcons.stickyNote,
                                                  size: 18,
                                                ),
                                              ),
                                            )
                                          : Align(
                                              alignment: Alignment.centerLeft,
                                              child: GestureDetector(
                                                behavior:
                                                    HitTestBehavior.opaque,
                                                onTap: () => setState(
                                                  () => _showNote = true,
                                                ),
                                                child: Padding(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        vertical: 4,
                                                      ),
                                                  child: Row(
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    children: [
                                                      Icon(
                                                        LucideIcons.plus,
                                                        size: 14,
                                                        color: p.accent,
                                                      ),
                                                      const SizedBox(width: 6),
                                                      Text(
                                                        'Add a note',
                                                        style: context
                                                            .text
                                                            .labelMedium!
                                                            .copyWith(
                                                              color: p.accent,
                                                            ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                            ),
                                      const Spacer(),
                                      const SizedBox(height: 12),
                                      for (final row in const [
                                        ['1', '2', '3'],
                                        ['4', '5', '6'],
                                        ['7', '8', '9'],
                                        ['00', '0', 'del'],
                                      ])
                                        Row(
                                          children: [
                                            for (final k in row)
                                              Expanded(
                                                child: Pressable(
                                                  onTap: () => _press(k),
                                                  child: Container(
                                                    height: 54,
                                                    margin:
                                                        const EdgeInsets.all(5),
                                                    decoration: BoxDecoration(
                                                      color: p.surface,
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            Radii.input + 2,
                                                          ),
                                                      border: Border.all(
                                                        color: p.line,
                                                      ),
                                                      boxShadow: Depth.pressed(
                                                        p,
                                                      ),
                                                    ),
                                                    child: Center(
                                                      child: k == 'del'
                                                          ? Icon(
                                                              LucideIcons
                                                                  .delete,
                                                              color: p.ink,
                                                              semanticLabel: 'Delete digit',
                                                            )
                                                          : Text(
                                                              k,
                                                              style: context
                                                                  .text
                                                                  .headlineSmall,
                                                            ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                      const SizedBox(height: 12),
                                      FilledButton(
                                        onPressed: canSave
                                            ? () => _save(categories)
                                            : null,
                                        child: Text(
                                          _editing
                                              ? 'Save changes'
                                              : 'Save expense',
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
