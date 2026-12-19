import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/tokens.dart';
import '../../core/dates.dart';
import '../../core/icons.dart';
import '../../core/ui.dart';
import '../../core/widgets.dart';
import '../../data/db/database.dart';
import '../../data/db/tables.dart';
import '../../data/repositories/bill_repository.dart';
import '../../state/db_providers.dart';
import '../../state/providers.dart';

/// Opens the add/edit bill sheet. Pass [bill] to edit it.
Future<void> showBillSheet(BuildContext context, {Bill? bill}) =>
    showFormSheet<void>(context, builder: (_) => BillForm(bill: bill));

class BillForm extends ConsumerStatefulWidget {
  const BillForm({super.key, this.bill});
  final Bill? bill;

  @override
  ConsumerState<BillForm> createState() => _BillFormState();
}

class _BillFormState extends ConsumerState<BillForm> {
  late final _name = TextEditingController(text: widget.bill?.name);
  late final _amount = TextEditingController(
    text: widget.bill == null ? '' : '${widget.bill!.amount}',
  );
  late DateTime _due;
  late BillRepeat _repeat;
  late String _icon;
  int? _categoryId;
  bool _saving = false;

  bool get _editing => widget.bill != null;

  @override
  void initState() {
    super.initState();
    final b = widget.bill;
    final now = ref.read(nowProvider);
    _due = b?.dueDate ?? DateTime(now.year, now.month, now.day);
    _repeat = b?.repeatMode ?? BillRepeat.monthly;
    _icon = b?.icon ?? 'receipt';
    _categoryId = b?.categoryId;
  }

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    super.dispose();
  }

  int get _value => int.tryParse(_amount.text.trim()) ?? 0;

  Future<void> _pickDate() async {
    final now = ref.read(nowProvider);
    final picked = await showDatePicker(
      context: context,
      initialDate: _due,
      builder: glassPickerBuilder(context),
      firstDate: DateTime(now.year - 2),
      lastDate: DateTime(now.year + 3),
    );
    if (picked != null) setState(() => _due = picked);
  }

  Future<void> _save(int categoryId) async {
    if (_saving) return;
    setState(() => _saving = true);
    final repo = ref.read(billRepositoryProvider);
    if (_editing) {
      await repo.edit(
        widget.bill!.id,
        name: _name.text,
        amount: _value,
        categoryId: categoryId,
        dueDate: _due,
        icon: _icon,
        repeat: _repeat,
      );
    } else {
      await repo.add(
        name: _name.text,
        amount: _value,
        categoryId: categoryId,
        dueDate: _due,
        icon: _icon,
        repeat: _repeat,
      );
    }
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    final ok = await confirmDialog(
      context,
      title: 'Delete ${widget.bill!.name}?',
      message: 'Payments already recorded stay in your spending.',
    );
    if (!ok || !mounted) return;
    await ref.read(billRepositoryProvider).delete(widget.bill!.id);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final categories =
        ref.watch(categoriesProvider).value ?? const <Category>[];
    // New bills default to Utilities (most bills are), else the first category.
    final categoryId =
        _categoryId ??
        (categories.isEmpty
            ? null
            : categories
                  .firstWhere(
                    (c) => c.name == 'Utilities',
                    orElse: () => categories.first,
                  )
                  .id);
    final canSave =
        _name.text.trim().isNotEmpty && _value > 0 && categoryId != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _editing ? 'Edit bill' : 'Add bill',
          style: context.text.titleLarge,
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _name,
          textCapitalization: TextCapitalization.sentences,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(labelText: 'Name'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _amount,
          keyboardType: TextInputType.number,
          inputFormatters: rupeeInput,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            labelText: 'Usual amount',
            prefixText: 'Rs ',
          ),
        ),
        const SizedBox(height: 16),
        Text('Due', style: context.text.labelSmall),
        const SizedBox(height: 8),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Pressable(
              onTap: _pickDate,
              child: Container(
                height: 46,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: p.surface,
                  borderRadius: BorderRadius.circular(Radii.input),
                  border: Border.all(color: p.line),
                ),
                child: Row(
                  children: [
                    Icon(LucideIcons.calendar, size: 16, color: p.muted),
                    const SizedBox(width: 8),
                    Text(
                      '${shortDate(_due)} ${_due.year}',
                      style: context.text.labelLarge,
                    ),
                  ],
                ),
              ),
            ),
            SelectChip(
              label: 'Every month',
              selected: _repeat == BillRepeat.monthly,
              onTap: () => setState(() => _repeat = BillRepeat.monthly),
            ),
            SelectChip(
              label: 'Once',
              selected: _repeat == BillRepeat.none,
              onTap: () => setState(() => _repeat = BillRepeat.none),
            ),
          ],
        ),
        if (_repeat == BillRepeat.monthly)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              'Repeats on day ${_due.day} of each month'
              '${_due.day > 28 ? ' (or the last day of shorter months)' : ''}.',
              style: context.text.bodySmall,
            ),
          ),
        const SizedBox(height: 16),
        Text('Counts as', style: context.text.labelSmall),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final c in categories)
              SelectChip(
                label: c.name,
                icon: iconFor(c.icon),
                selected: categoryId == c.id,
                onTap: () => setState(() => _categoryId = c.id),
              ),
          ],
        ),
        const SizedBox(height: 16),
        Text('Icon', style: context.text.labelSmall),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final key in billIconKeys)
              Semantics(
                button: true,
                selected: _icon == key,
                label: 'Icon $key',
                child: Pressable(
                  onTap: () => setState(() => _icon = key),
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: _icon == key ? p.accentSoft : p.surface,
                      borderRadius: BorderRadius.circular(Radii.input),
                      border: Border.all(
                        color: _icon == key ? p.accent : p.line,
                      ),
                    ),
                    child: Icon(
                      iconFor(key),
                      size: 20,
                      color: _icon == key ? p.accent : p.muted,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: canSave && !_saving ? () => _save(categoryId) : null,
          child: Text(_editing ? 'Save changes' : 'Add bill'),
        ),
        if (_editing) ...[
          const SizedBox(height: 4),
          Center(
            child: TextButton.icon(
              onPressed: _delete,
              icon: const Icon(LucideIcons.trash2, size: 16),
              label: const Text('Delete bill'),
            ),
          ),
        ],
      ],
    );
  }
}
