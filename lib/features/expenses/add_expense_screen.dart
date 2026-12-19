import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/tokens.dart';
import '../../core/dates.dart';
import '../../core/format.dart';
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
      _date = e.date;
      _loading = false;
    });
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  void _press(String k) {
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
      );
    } else {
      await repo.add(
        title: title,
        categoryId: categoryId,
        amount: _value,
        date: _date,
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
    final canSave = _value > 0 && _categoryId != null && !_saving;

    return Scaffold(
      backgroundColor: p.ground,
      body: SafeArea(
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
                                    icon: Icon(LucideIcons.x, color: p.ink),
                                  ),
                                  const SizedBox(width: 4),
                                  Expanded(
                                    child: Text(
                                      _editing ? 'Edit expense' : 'Add expense',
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
                              Text('Amount', style: context.text.bodySmall),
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
                                      onTap: () =>
                                          setState(() => _categoryId = c.id),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 16),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: _title,
                                      textCapitalization:
                                          TextCapitalization.sentences,
                                      maxLength: 120,
                                      buildCounter:
                                          (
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
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                      ),
                                      decoration: BoxDecoration(
                                        color: p.surface,
                                        borderRadius: BorderRadius.circular(
                                          Radii.input,
                                        ),
                                        border: Border.all(color: p.line),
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
                                            style: context.text.labelLarge,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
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
                                          child: SizedBox(
                                            height: 60,
                                            child: Center(
                                              child: k == 'del'
                                                  ? Icon(
                                                      LucideIcons.delete,
                                                      color: p.ink,
                                                      semanticLabel:
                                                          'Delete digit',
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
                                  _editing ? 'Save changes' : 'Save expense',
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
    );
  }
}
