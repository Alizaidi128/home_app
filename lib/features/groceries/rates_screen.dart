import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/motion.dart';
import '../../app/tokens.dart';
import '../../core/format.dart';
import '../../core/ui.dart';
import '../../core/widgets.dart';
import '../../data/repositories/grocery_repository.dart';
import '../../state/db_providers.dart';
import '../../state/providers.dart';
import 'grocery_forms.dart' show qtyLabel;
import 'rate_forms.dart';

enum _Filter { all, needsPrice, old }

/// The rate list: what each grocery item usually costs, kept in one place and
/// used to fill in estimates when an item goes on a month's list.
class RatesScreen extends ConsumerStatefulWidget {
  const RatesScreen({super.key});

  @override
  ConsumerState<RatesScreen> createState() => _RatesScreenState();
}

class _RatesScreenState extends ConsumerState<RatesScreen> {
  final _search = TextEditingController();
  _Filter _filter = _Filter.all;

  /// Show only this group (null = every group).
  int? _group;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  String get _query => _search.text.trim();

  bool _matchesQuery(RateRow r) {
    final q = _query.toLowerCase();
    return q.isEmpty ||
        r.item.name.toLowerCase().contains(q) ||
        r.category.name.toLowerCase().contains(q);
  }

  bool _matchesFilter(RateRow r, DateTime now) => switch (_filter) {
    _Filter.all => true,
    _Filter.needsPrice => !r.hasRate,
    _Filter.old => r.hasRate && r.isStale(now),
  };

  Future<void> _quickPrice(RateRow r) async {
    final price = await showAmountDialog(
      context,
      title: r.item.name,
      initial: r.item.rate,
      helper: r.item.defaultUnit.isEmpty
          ? 'Price (add a unit from the item details)'
          : 'Price per ${r.item.defaultUnit}',
    );
    if (price == null || !mounted) return;
    await ref
        .read(groceryRepositoryProvider)
        .setRate(r.item.id, price: price, on: ref.read(nowProvider));
    if (!mounted) return;
    showSnack(context, '${r.item.name}: ${pkr(price)}');
  }

  @override
  Widget build(BuildContext context) {
    final now = ref.watch(nowProvider);
    final async = ref.watch(rateListProvider);

    Widget circle(
      IconData icon,
      String label,
      VoidCallback onTap, {
      bool solid = false,
    }) => CircleAction(icon: icon, label: label, onTap: onTap, solid: solid);

    return PageBody(
      maxWidth: 760,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: Space.lg),
          child: Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () =>
                  context.canPop() ? context.pop() : context.go('/groceries'),
              icon: const Icon(LucideIcons.arrowLeft, size: 18),
              label: const Text('Groceries'),
            ),
          ),
        ),
        ScreenHeader(
          subtitle: 'Grocery',
          title: 'Rate list',
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              circle(
                LucideIcons.folderCog,
                'Manage groups',
                () => showManageGroupsSheet(context),
              ),
              const SizedBox(width: 10),
              circle(
                LucideIcons.plus,
                'Add item',
                () => showRateItemSheet(
                  context,
                  presetName: _query.isEmpty ? null : _query,
                ),
                solid: true,
              ),
            ],
          ),
        ).reveal(context, 0),
        AsyncView(
          async,
          data: (all) {
            if (all.isEmpty) {
              return EmptyState(
                icon: LucideIcons.tag,
                title: 'No items yet',
                message: 'Add the things you buy, with what they usually cost.',
                actions: [
                  FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(140, 46),
                    ),
                    onPressed: () => showRateItemSheet(context),
                    child: const Text('Add item'),
                  ),
                ],
              );
            }
            final needs = all.where((r) => !r.hasRate).length;
            final old = all.where((r) => r.hasRate && r.isStale(now)).length;
            // Groups in list order, with how many items each holds.
            final groupCounts = <int, (String, int)>{};
            for (final r in all) {
              final c = groupCounts[r.category.id];
              groupCounts[r.category.id] = (r.category.name, (c?.$2 ?? 0) + 1);
            }
            // A group that no longer exists (deleted) means "all".
            final group = groupCounts.containsKey(_group) ? _group : null;
            final shown = [
              for (final r in all)
                if (_matchesQuery(r) &&
                    _matchesFilter(r, now) &&
                    (group == null || r.category.id == group))
                  r,
            ];
            final groups = <int, List<RateRow>>{};
            for (final r in shown) {
              groups.putIfAbsent(r.category.id, () => []).add(r);
            }

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: _search,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: 'Search items',
                    prefixIcon: const Icon(LucideIcons.search, size: 18),
                    suffixIcon: _query.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Clear search',
                            onPressed: () => setState(_search.clear),
                            icon: const Icon(LucideIcons.x, size: 18),
                          ),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    SelectChip(
                      label: 'All ${all.length}',
                      selected: _filter == _Filter.all,
                      onTap: () => setState(() => _filter = _Filter.all),
                    ),
                    SelectChip(
                      label: 'Needs price $needs',
                      selected: _filter == _Filter.needsPrice,
                      onTap: () => setState(() => _filter = _Filter.needsPrice),
                    ),
                    SelectChip(
                      label: 'Old prices $old',
                      selected: _filter == _Filter.old,
                      onTap: () => setState(() => _filter = _Filter.old),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      SelectChip(
                        label: 'All groups',
                        icon: LucideIcons.layoutGrid,
                        selected: group == null,
                        onTap: () => setState(() => _group = null),
                      ),
                      for (final e in groupCounts.entries) ...[
                        const SizedBox(width: 8),
                        SelectChip(
                          label: '${e.value.$1} ${e.value.$2}',
                          selected: group == e.key,
                          onTap: () => setState(
                            () => _group = group == e.key ? null : e.key,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Tap a price to change it. Tap a name for details and history.',
                  style: context.text.bodySmall,
                ),
                const SizedBox(height: 8),
                if (shown.isEmpty)
                  _NothingFound(
                    query: _query,
                    filter: _filter,
                    onAdd: () => showRateItemSheet(context, presetName: _query),
                  )
                else
                  for (final entry in groups.entries) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
                      child: Text(
                        '${entry.value.first.category.name.toUpperCase()}  ·  ${entry.value.length}',
                        style: context.text.labelSmall,
                      ),
                    ),
                    AppCard(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      child: Column(
                        children: [
                          for (final r in entry.value)
                            _RateTile(
                              row: r,
                              now: now,
                              onEdit: () => showRateItemSheet(context, row: r),
                              onPrice: () => _quickPrice(r),
                            ),
                        ],
                      ),
                    ),
                  ],
              ],
            );
          },
        ),
      ],
    );
  }
}

class _NothingFound extends StatelessWidget {
  const _NothingFound({
    required this.query,
    required this.filter,
    required this.onAdd,
  });
  final String query;
  final _Filter filter;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    if (query.isNotEmpty) {
      return EmptyState(
        icon: LucideIcons.search,
        title: 'Nothing called "$query"',
        message: 'Add it to the rate list with its price.',
        actions: [
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(140, 46)),
            onPressed: onAdd,
            child: Text('Add "$query"'),
          ),
        ],
      );
    }
    return EmptyState(
      icon: LucideIcons.listChecks,
      title: filter == _Filter.needsPrice
          ? 'Every item has a price'
          : 'No old prices',
      message: filter == _Filter.needsPrice
          ? 'Nice. Nothing is waiting for a rate.'
          : 'Everything was priced in the last $staleAfterDays days.',
    );
  }
}

String _ageLabel(int days) {
  if (days <= 0) return 'today';
  if (days == 1) return 'yesterday';
  if (days < 30) return '$days days ago';
  final months = days ~/ 30;
  return months == 1 ? 'a month ago' : '$months months ago';
}

class _RateTile extends StatelessWidget {
  const _RateTile({
    required this.row,
    required this.now,
    required this.onEdit,
    required this.onPrice,
  });
  final RateRow row;
  final DateTime now;
  final VoidCallback onEdit;
  final VoidCallback onPrice;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final item = row.item;
    final age = row.ageInDays(now);
    final stale = row.hasRate && row.isStale(now);
    final detail = [
      if (item.usualQty != null)
        'Usually ${qtyLabel(item.usualQty!, item.defaultUnit)}',
      if (age != null) 'Updated ${_ageLabel(age)}',
      if (!row.hasRate && item.usualQty == null) 'No price yet',
    ].join('  ·  ');

    final priceText = row.hasRate
        ? '${pkr(item.rate!)}${item.defaultUnit.isEmpty ? '' : ' / ${item.defaultUnit}'}'
        : 'Add price';

    return Row(
      children: [
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onEdit,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(item.name, style: context.text.titleSmall),
                  if (detail.isNotEmpty)
                    Text(
                      detail,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.bodySmall,
                    ),
                ],
              ),
            ),
          ),
        ),
        Semantics(
          button: true,
          label: row.hasRate
              ? 'Change price of ${item.name}, now $priceText'
              : 'Add a price for ${item.name}',
          child: Pressable(
            onTap: onPrice,
            child: Container(
              margin: const EdgeInsets.only(right: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: !row.hasRate
                    ? Colors.transparent
                    : stale
                    ? p.warnBg
                    : p.accentSoft,
                borderRadius: BorderRadius.circular(Radii.pill),
                border: row.hasRate ? null : Border.all(color: p.line),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!row.hasRate) ...[
                    Icon(LucideIcons.plus, size: 14, color: p.muted),
                    const SizedBox(width: 4),
                  ],
                  Text(
                    priceText,
                    style: context.text.labelLarge!.copyWith(
                      color: !row.hasRate
                          ? p.muted
                          : stale
                          ? p.warnInk
                          : p.accent,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
