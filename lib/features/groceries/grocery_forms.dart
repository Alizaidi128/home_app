import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/tokens.dart';
import '../../core/dates.dart';
import '../../core/format.dart';
import '../../core/ui.dart';
import '../../data/db/database.dart';
import '../../data/db/month.dart';
import '../../data/repositories/grocery_repository.dart';
import '../../state/db_providers.dart';
import '../../state/providers.dart' show nowProvider;

/// "2 kg", "1.5 L", "3" (no unit).
String qtyLabel(double qty, String unit) {
  final q = qty == qty.roundToDouble() ? '${qty.toInt()}' : '$qty';
  return unit.isEmpty ? q : '$q $unit';
}

/// A paid price this far (percent) from the rate list triggers the offer.
const _rateTolerancePercent = 5;

double? _parseQty(String s) => double.tryParse(s.trim().replaceAll(',', '.'));

final _decimal = FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'));

// ------------------------------------------------------------ add an item

Future<void> showAddGroceryItemSheet(BuildContext context, Month month) =>
    showFormSheet<void>(
      context,
      builder: (_) => AddGroceryItemForm(month: month),
    );

class AddGroceryItemForm extends ConsumerStatefulWidget {
  const AddGroceryItemForm({super.key, required this.month});
  final Month month;

  @override
  ConsumerState<AddGroceryItemForm> createState() => _AddItemState();
}

class _AddItemState extends ConsumerState<AddGroceryItemForm> {
  final _name = TextEditingController();
  final _qty = TextEditingController(text: '1');
  final _unit = TextEditingController();
  final _price = TextEditingController();
  final _newGroup = TextEditingController();
  final _nameFocus = FocusNode();
  bool _focusScheduled = false;

  List<GroceryItem> _suggestions = const [];
  int _searchId = 0;
  int? _groupId;
  bool _creatingGroup = false;
  bool _saving = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_focusScheduled) return;
    _focusScheduled = true;
    // Open the keyboard once the sheet has finished sliding in. Doing both at
    // once makes the slide stutter.
    final anim = ModalRoute.of(context)?.animation;
    void focus() {
      if (mounted) _nameFocus.requestFocus();
    }

    if (anim == null || anim.isCompleted) {
      WidgetsBinding.instance.addPostFrameCallback((_) => focus());
    } else {
      void onStatus(AnimationStatus s) {
        if (s != AnimationStatus.completed) return;
        anim.removeStatusListener(onStatus);
        focus();
      }

      anim.addStatusListener(onStatus);
    }
  }

  @override
  void dispose() {
    for (final c in [_name, _qty, _unit, _price, _newGroup]) {
      c.dispose();
    }
    _nameFocus.dispose();
    super.dispose();
  }

  String get _typed => _name.text.trim();

  /// The catalogue item whose name matches what is typed, if any.
  GroceryItem? get _match {
    final t = _typed.toLowerCase();
    if (t.isEmpty) return null;
    for (final s in _suggestions) {
      if (s.name.toLowerCase() == t) return s;
    }
    return null;
  }

  Future<void> _search(String text) async {
    final id = ++_searchId;
    final t = text.trim();
    final found = t.isEmpty
        ? const <GroceryItem>[]
        : await ref.read(groceryRepositoryProvider).searchItems(t, limit: 6);
    if (!mounted || id != _searchId) return; // a newer keystroke won
    setState(() => _suggestions = found);
  }

  /// Picking a known item fills in everything the rate list knows about it.
  void _pick(GroceryItem item) {
    setState(() {
      _name.text = item.name;
      _name.selection = TextSelection.collapsed(offset: item.name.length);
      _groupId = item.categoryId;
      _unit.text = item.defaultUnit;
      _price.text = item.rate == null ? '' : '${item.rate}';
      if (item.usualQty != null) _qty.text = qtyLabel(item.usualQty!, '');
    });
  }

  Future<void> _save(List<GroceryCategory> groups) async {
    if (_saving) return;
    final qty = _parseQty(_qty.text);
    if (_typed.isEmpty || qty == null || qty <= 0) return;
    setState(() => _saving = true);
    final repo = ref.read(groceryRepositoryProvider);

    final int groupId;
    final match = _match;
    if (match != null) {
      groupId = match.categoryId;
    } else if (_creatingGroup) {
      if (_newGroup.text.trim().isEmpty) {
        setState(() => _saving = false);
        return;
      }
      groupId = await repo.findOrCreateCategory(_newGroup.text);
    } else {
      groupId = _groupId ?? groups.first.id;
    }

    final item = await repo.findOrCreateItem(
      name: _typed,
      categoryId: groupId,
      defaultUnit: _unit.text,
    );
    final price = int.tryParse(_price.text.trim());
    // A price typed for an item with no rate yet becomes its rate, so the
    // rate list fills itself in as you shop.
    if (price != null && item.rate == null) {
      await repo.setRate(
        item.id,
        price: price,
        on: ref.read(nowProvider),
        unit: _unit.text,
      );
    }
    final list = await repo.getOrCreateList(widget.month);
    await repo.addLine(
      listId: list.id,
      itemId: item.id,
      qty: qty,
      unit: _unit.text.trim(),
      estUnitPrice: price,
    );
    if (!mounted) return;
    Navigator.of(context).pop();
    showSnack(context, 'Added ${item.name}');
  }

  @override
  Widget build(BuildContext context) {
    final groups = ref.watch(groceryCategoriesProvider).value ?? const [];
    final match = _match;
    final matchGroup = match == null
        ? null
        : groups.where((g) => g.id == match.categoryId).firstOrNull;
    final selectedGroup = _groupId ?? (groups.isEmpty ? null : groups.first.id);
    final qty = _parseQty(_qty.text);
    final canSave = _typed.isNotEmpty && qty != null && qty > 0 && !_saving;
    final showSuggestions =
        _suggestions.isNotEmpty && !(_suggestions.length == 1 && match != null);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Add item', style: context.text.titleLarge),
        const SizedBox(height: 16),
        TextField(
          controller: _name,
          focusNode: _nameFocus,
          textCapitalization: TextCapitalization.sentences,
          onChanged: (v) {
            setState(() {});
            _search(v);
          },
          decoration: const InputDecoration(
            labelText: 'Item',
            hintText: 'Search, or type a new one',
          ),
        ),
        if (showSuggestions) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final s in _suggestions)
                SelectChip(
                  label: s.name,
                  selected: match?.id == s.id,
                  onTap: () => _pick(s),
                ),
            ],
          ),
        ],
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _qty,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [_decimal],
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(labelText: 'Quantity'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _unit,
                decoration: const InputDecoration(
                  labelText: 'Unit',
                  hintText: 'kg, L, pack',
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _price,
          keyboardType: TextInputType.number,
          inputFormatters: rupeeInput,
          decoration: const InputDecoration(
            labelText: 'Estimated price per unit',
            prefixText: 'Rs ',
          ),
        ),
        const SizedBox(height: 16),
        if (match != null && matchGroup != null)
          Text(
            'Group: ${matchGroup.name}'
            '${match.rate == null ? '' : '  ·  Rate list: ${pkr(match.rate!)}${match.defaultUnit.isEmpty ? '' : ' per ${match.defaultUnit}'}'}',
            style: context.text.bodySmall,
          )
        else if (_typed.isNotEmpty) ...[
          Text('New item. Which group?', style: context.text.labelSmall),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final g in groups)
                SelectChip(
                  label: g.name,
                  selected: !_creatingGroup && selectedGroup == g.id,
                  onTap: () => setState(() {
                    _creatingGroup = false;
                    _groupId = g.id;
                  }),
                ),
              SelectChip(
                label: 'New group',
                icon: LucideIcons.plus,
                selected: _creatingGroup,
                onTap: () => setState(() => _creatingGroup = true),
              ),
            ],
          ),
          if (_creatingGroup) ...[
            const SizedBox(height: 10),
            TextField(
              controller: _newGroup,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Group name'),
            ),
          ],
        ],
        const SizedBox(height: 20),
        FilledButton(
          onPressed: canSave ? () => _save(groups) : null,
          child: Text('Add to ${monthName(widget.month)} list'),
        ),
      ],
    );
  }
}

// ------------------------------------------------------- edit a list line

Future<void> showGroceryLineSheet(BuildContext context, GroceryLineView view) =>
    showFormSheet<void>(context, builder: (_) => GroceryLineForm(view: view));

class GroceryLineForm extends ConsumerStatefulWidget {
  const GroceryLineForm({super.key, required this.view});
  final GroceryLineView view;

  @override
  ConsumerState<GroceryLineForm> createState() => _LineState();
}

class _LineState extends ConsumerState<GroceryLineForm> {
  late final GroceryLine _l = widget.view.line;
  late final _qty = TextEditingController(text: qtyLabel(_l.qty, ''));
  late final _unit = TextEditingController(text: _l.unit);
  late final _price = TextEditingController(
    text: _l.estUnitPrice == 0 ? '' : '${_l.estUnitPrice}',
  );
  late final _paid = TextEditingController(
    text: _l.actualPaid == null ? '' : '${_l.actualPaid}',
  );
  late final _store = TextEditingController(text: _l.store);
  late final _notes = TextEditingController(text: _l.notes);
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_qty, _unit, _price, _paid, _store, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final qty = _parseQty(_qty.text);
    if (qty == null || qty <= 0 || _saving) return;
    setState(() => _saving = true);
    final repo = ref.read(groceryRepositoryProvider);
    await repo.editLine(
      _l.id,
      qty: qty,
      unit: _unit.text,
      estUnitPrice: int.tryParse(_price.text.trim()) ?? 0,
      store: _store.text,
      notes: _notes.text,
    );
    final paid = int.tryParse(_paid.text.trim());
    if (paid != null && !_l.bought) {
      await repo.setBought(
        _l.id,
        true,
        actualPaid: paid,
      ); // paying implies bought
    } else {
      await repo.setActualPaid(_l.id, paid);
    }
    if (!mounted) return;

    // If what you paid per unit differs from the rate list, offer to update
    // it (never silently). Grabbed now: the sheet is about to close.
    final item = widget.view.item;
    final perUnit = paid == null ? null : (paid / qty).round();
    final rate = item.rate;
    final off =
        perUnit != null &&
        (rate == null ||
            (perUnit - rate).abs() * 100 >= rate * _rateTolerancePercent);
    final messenger = ScaffoldMessenger.of(context);
    final now = ref.read(nowProvider);
    final unit = _unit.text.trim();
    Navigator.of(context).pop();
    if (off) {
      final label = unit.isEmpty ? '' : ' per $unit';
      showSnackOn(
        messenger,
        rate == null
            ? '${item.name} cost ${pkr(perUnit)}$label. Save it as its rate?'
            : '${item.name} cost ${pkr(perUnit)}$label, rate list says ${pkr(rate)}.',
        actionLabel: rate == null ? 'Save rate' : 'Update rate',
        onAction: () =>
            repo.setRate(item.id, price: perUnit, on: now, unit: unit),
      );
    }
  }

  Future<void> _delete() async {
    final ok = await confirmDialog(
      context,
      title: 'Remove ${widget.view.item.name}?',
      message:
          'It leaves this month\'s list. The item stays in your catalogue.',
      confirmLabel: 'Remove',
    );
    if (!ok || !mounted) return;
    await ref.read(groceryRepositoryProvider).deleteLine(_l.id);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.view;
    final qty = _parseQty(_qty.text);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(v.item.name, style: context.text.titleLarge),
        Text(v.category.name, style: context.text.bodySmall),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _qty,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [_decimal],
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(labelText: 'Quantity'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _unit,
                decoration: const InputDecoration(labelText: 'Unit'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _price,
                keyboardType: TextInputType.number,
                inputFormatters: rupeeInput,
                decoration: const InputDecoration(
                  labelText: 'Estimate per unit',
                  prefixText: 'Rs ',
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _paid,
                keyboardType: TextInputType.number,
                inputFormatters: rupeeInput,
                decoration: const InputDecoration(
                  labelText: 'Actually paid',
                  prefixText: 'Rs ',
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _store,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Store (optional)'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _notes,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: 'Notes (optional)'),
        ),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: qty != null && qty > 0 && !_saving ? _save : null,
          child: const Text('Save'),
        ),
        const SizedBox(height: 4),
        Center(
          child: TextButton.icon(
            onPressed: _delete,
            icon: const Icon(LucideIcons.trash2, size: 16),
            label: const Text('Remove from list'),
          ),
        ),
      ],
    );
  }
}
