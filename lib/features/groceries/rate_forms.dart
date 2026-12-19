import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/tokens.dart';
import '../../core/dates.dart';
import '../../core/format.dart';
import '../../core/ui.dart';
import '../../data/db/database.dart';
import '../../data/repositories/grocery_repository.dart';
import '../../state/db_providers.dart';
import '../../state/providers.dart' show nowProvider;
import 'grocery_forms.dart' show qtyLabel;

const _commonUnits = ['kg', 'L', 'pcs', 'dozen', 'pack'];

double? _parseQty(String s) => double.tryParse(s.trim().replaceAll(',', '.'));

final _decimal = FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'));

// ------------------------------------------------------- add / edit an item

/// Opens the item sheet: pass [row] to edit an item, or leave it out to add
/// one ([presetName] pre-fills the name, e.g. from a failed search).
Future<void> showRateItemSheet(
  BuildContext context, {
  RateRow? row,
  String? presetName,
}) => showFormSheet<void>(
  context,
  builder: (_) => RateItemForm(row: row, presetName: presetName),
);

class RateItemForm extends ConsumerStatefulWidget {
  const RateItemForm({super.key, this.row, this.presetName});
  final RateRow? row;
  final String? presetName;

  @override
  ConsumerState<RateItemForm> createState() => _RateItemState();
}

class _RateItemState extends ConsumerState<RateItemForm> {
  late final GroceryItem? _item = widget.row?.item;
  late final _name = TextEditingController(
    text: _item?.name ?? widget.presetName ?? '',
  );
  late final _unit = TextEditingController(text: _item?.defaultUnit ?? '');
  late final _rate = TextEditingController(
    text: _item?.rate == null ? '' : '${_item!.rate}',
  );
  late final _qty = TextEditingController(
    text: _item?.usualQty == null ? '' : qtyLabel(_item!.usualQty!, ''),
  );
  final _newGroup = TextEditingController();

  int? _groupId;
  bool _creatingGroup = false;
  bool _saving = false;
  String? _error;

  bool get _editing => _item != null;

  @override
  void dispose() {
    for (final c in [_name, _unit, _rate, _qty, _newGroup]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save(List<GroceryCategory> groups) async {
    final name = _name.text.trim();
    if (name.isEmpty || _saving) return;
    final qtyText = _qty.text.trim();
    final usual = qtyText.isEmpty ? null : _parseQty(qtyText);
    if (qtyText.isNotEmpty && (usual == null || usual <= 0)) {
      setState(() => _error = 'Usual quantity must be a number above zero.');
      return;
    }
    if (_creatingGroup && _newGroup.text.trim().isEmpty) {
      setState(() => _error = 'Type a name for the new group.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final repo = ref.read(groceryRepositoryProvider);
    final now = ref.read(nowProvider);
    try {
      final groupId = _creatingGroup
          ? await repo.findOrCreateCategory(_newGroup.text)
          : _groupId ?? _item?.categoryId ?? groups.first.id;
      final unit = _unit.text.trim();
      final price = int.tryParse(_rate.text.trim());

      final int itemId;
      if (_editing) {
        itemId = _item!.id;
      } else {
        final existing = await repo.searchItems(name, limit: 50);
        if (existing.any((i) => i.name.toLowerCase() == name.toLowerCase())) {
          throw ArgumentError('"$name" is already in the rate list');
        }
        itemId = (await repo.findOrCreateItem(
          name: name,
          categoryId: groupId,
          defaultUnit: unit,
        )).id;
      }
      await repo.updateItem(
        itemId,
        name: name,
        categoryId: groupId,
        unit: unit,
        usualQty: usual,
      );
      if (price != null) {
        await repo.setRate(itemId, price: price, on: now, unit: unit);
      } else if (_item?.rate != null) {
        await repo.setRate(itemId, price: null, on: now, unit: unit);
      }
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop();
      showSnackOn(messenger, _editing ? 'Saved $name' : 'Added $name');
    } on ArgumentError catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = '${e.message}';
      });
    }
  }

  Future<void> _remove() async {
    final item = _item!;
    final ok = await confirmDialog(
      context,
      title: 'Remove ${item.name}?',
      message: 'It leaves your rate list. Past months keep it in their lists.',
      confirmLabel: 'Remove',
    );
    if (!ok || !mounted) return;
    final repo = ref.read(groceryRepositoryProvider);
    final deleted = await repo.removeItem(item.id);
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop();
    showSnackOn(
      messenger,
      deleted
          ? 'Removed ${item.name}'
          : '${item.name} is hidden. Past lists still use it.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final groups = ref.watch(groceryCategoriesProvider).value ?? const [];
    final selected = _groupId ?? _item?.categoryId ?? groups.firstOrNull?.id;
    final unit = _unit.text.trim();
    final canSave =
        _name.text.trim().isNotEmpty && !_saving && groups.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _editing ? 'Edit item' : 'Add item',
          style: context.text.titleLarge,
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _name,
          autofocus: !_editing,
          textCapitalization: TextCapitalization.sentences,
          onChanged: (_) => setState(() => _error = null),
          decoration: const InputDecoration(labelText: 'Name'),
        ),
        const SizedBox(height: 16),
        Text('Group', style: context.text.labelSmall),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final g in groups)
              SelectChip(
                label: g.name,
                selected: !_creatingGroup && selected == g.id,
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
            decoration: const InputDecoration(labelText: 'New group name'),
          ),
        ],
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _unit,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Unit',
                  hintText: 'kg, L, pcs',
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _rate,
                keyboardType: TextInputType.number,
                inputFormatters: rupeeInput,
                decoration: InputDecoration(
                  labelText: unit.isEmpty ? 'Rate' : 'Rate per $unit',
                  prefixText: 'Rs ',
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final u in _commonUnits)
              SelectChip(
                label: u,
                selected: unit == u,
                onTap: () => setState(() => _unit.text = u),
              ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _qty,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [_decimal],
          decoration: InputDecoration(
            labelText: 'Usual monthly quantity (optional)',
            helperText: 'Used by "Start from my usual list"',
            suffixText: unit,
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(
            _error!,
            style: context.text.bodySmall!.copyWith(color: p.warnInk),
          ),
        ],
        if (_editing) _History(itemId: _item!.id),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: canSave ? () => _save(groups) : null,
          child: Text(_editing ? 'Save changes' : 'Add to rate list'),
        ),
        if (_editing) ...[
          const SizedBox(height: 4),
          Center(
            child: TextButton.icon(
              onPressed: _remove,
              icon: const Icon(LucideIcons.trash2, size: 16),
              label: const Text('Remove item'),
            ),
          ),
        ],
      ],
    );
  }
}

/// The last few prices of an item, newest first, with how each one moved.
class _History extends ConsumerWidget {
  const _History({required this.itemId});
  final int itemId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final rows = ref.watch(priceHistoryProvider(itemId)).value ?? const [];
    if (rows.isEmpty) return const SizedBox.shrink();
    final shown = rows.take(6).toList();
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Price history', style: context.text.labelSmall),
          const SizedBox(height: 6),
          for (final (i, r) in shown.indexed)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${shortDate(r.date)} ${r.date.year}',
                      style: context.text.bodySmall,
                    ),
                  ),
                  if (i + 1 < rows.length)
                    Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: _Change(
                        now: r.price,
                        before: rows[i + 1].price,
                        p: p,
                      ),
                    ),
                  Text(
                    '${pkr(r.price)}${r.unit.isEmpty ? '' : ' / ${r.unit}'}',
                    style: context.text.titleSmall,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Change extends StatelessWidget {
  const _Change({required this.now, required this.before, required this.p});
  final int now;
  final int before;
  final AppPalette p;

  @override
  Widget build(BuildContext context) {
    final d = now - before;
    if (d == 0) return const SizedBox.shrink();
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          d > 0 ? LucideIcons.trendingUp : LucideIcons.trendingDown,
          size: 14,
          color: d > 0 ? p.warnInk : p.accent,
        ),
        const SizedBox(width: 4),
        Text(
          '${d > 0 ? '+' : '-'}${pkr(d.abs(), symbol: false)}',
          style: context.text.labelMedium!.copyWith(
            color: d > 0 ? p.warnInk : p.accent,
          ),
        ),
      ],
    );
  }
}

// ------------------------------------------------------------ manage groups

Future<void> showManageGroupsSheet(BuildContext context) =>
    showFormSheet<void>(context, builder: (_) => const ManageGroupsForm());

class ManageGroupsForm extends ConsumerStatefulWidget {
  const ManageGroupsForm({super.key});

  @override
  ConsumerState<ManageGroupsForm> createState() => _ManageGroupsState();
}

class _ManageGroupsState extends ConsumerState<ManageGroupsForm> {
  final _add = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _add.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
      if (mounted) setState(() => _error = null);
    } on ArgumentError catch (e) {
      if (mounted) setState(() => _error = '${e.message}');
    }
  }

  Future<void> _move(List<GroceryCategory> groups, int index, int by) {
    final ids = [for (final g in groups) g.id];
    final to = index + by;
    if (to < 0 || to >= ids.length) return Future.value();
    ids.insert(to, ids.removeAt(index));
    return ref.read(groceryRepositoryProvider).reorderCategories(ids);
  }

  Future<void> _rename(GroceryCategory g) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _NameDialog(title: 'Rename group', initial: g.name),
    );
    if (name == null || name.trim().isEmpty || name.trim() == g.name) return;
    await _run(
      () => ref.read(groceryRepositoryProvider).renameCategory(g.id, name),
    );
  }

  Future<void> _delete(GroceryCategory g, int count) async {
    if (count > 0) {
      setState(
        () => _error =
            '${g.name} still has $count ${count == 1 ? 'item' : 'items'}. '
            'Move or remove them first.',
      );
      return;
    }
    final ok = await confirmDialog(context, title: 'Delete ${g.name}?');
    if (!ok || !mounted) return;
    final gone = await ref
        .read(groceryRepositoryProvider)
        .deleteCategoryIfEmpty(g.id);
    if (!mounted) return;
    setState(
      () => _error = gone
          ? null
          : '${g.name} still holds hidden items that old lists use, so it stays.',
    );
  }

  Future<void> _addGroup() async {
    final name = _add.text.trim();
    if (name.isEmpty) return;
    await _run(() async {
      await ref.read(groceryRepositoryProvider).findOrCreateCategory(name);
      _add.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final groups = ref.watch(groceryCategoriesProvider).value ?? const [];
    final rows = ref.watch(rateListProvider).value ?? const [];
    final counts = <int, int>{};
    for (final r in rows) {
      counts[r.category.id] = (counts[r.category.id] ?? 0) + 1;
    }

    Widget iconBtn(IconData icon, String tip, VoidCallback? onTap) =>
        IconButton(
          tooltip: tip,
          visualDensity: VisualDensity.compact,
          onPressed: onTap,
          icon: Icon(icon, size: 18, color: onTap == null ? p.line : p.muted),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Groups', style: context.text.titleLarge),
        const SizedBox(height: 4),
        Text(
          'The order here is the order on the rate list and your monthly list.',
          style: context.text.bodySmall,
        ),
        const SizedBox(height: 12),
        for (final (i, g) in groups.indexed)
          Row(
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(g.name, style: context.text.titleSmall),
                      Text(
                        '${counts[g.id] ?? 0} ${(counts[g.id] ?? 0) == 1 ? 'item' : 'items'}',
                        style: context.text.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
              iconBtn(
                LucideIcons.chevronUp,
                'Move ${g.name} up',
                i == 0 ? null : () => _move(groups, i, -1),
              ),
              iconBtn(
                LucideIcons.chevronDown,
                'Move ${g.name} down',
                i == groups.length - 1 ? null : () => _move(groups, i, 1),
              ),
              iconBtn(LucideIcons.pencil, 'Rename ${g.name}', () => _rename(g)),
              iconBtn(
                LucideIcons.trash2,
                'Delete ${g.name}',
                () => _delete(g, counts[g.id] ?? 0),
              ),
            ],
          ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _add,
                textCapitalization: TextCapitalization.sentences,
                onSubmitted: (_) => _addGroup(),
                decoration: const InputDecoration(labelText: 'New group'),
              ),
            ),
            const SizedBox(width: 10),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(80, 50)),
              onPressed: _addGroup,
              child: const Text('Add'),
            ),
          ],
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(
            _error!,
            style: context.text.bodySmall!.copyWith(color: p.warnInk),
          ),
        ],
      ],
    );
  }
}

class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.title, required this.initial});
  final String title;
  final String initial;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _c = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: TextField(
      controller: _c,
      autofocus: true,
      textCapitalization: TextCapitalization.sentences,
      onSubmitted: (v) => Navigator.of(context).pop(v),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      FilledButton(
        style: FilledButton.styleFrom(minimumSize: const Size(96, 44)),
        onPressed: () => Navigator.of(context).pop(_c.text),
        child: const Text('Save'),
      ),
    ],
  );
}
