import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/motion.dart';
import '../../app/tokens.dart';
import '../../core/dates.dart';
import '../../core/ui.dart';
import '../../core/widgets.dart';
import '../../data/db/month.dart';
import '../../data/reports/report_builders.dart' show StatementSort;
import '../../data/reports/report_doc.dart';
import '../../state/db_providers.dart';
import '../../state/providers.dart';
import '../../state/report_service.dart';
import 'report_kinds.dart';

/// The choices for one report (period, categories, extras) and a Generate
/// button that opens the preview.
class ReportSetupScreen extends ConsumerStatefulWidget {
  const ReportSetupScreen({super.key, required this.kind});
  final ReportKind kind;

  @override
  ConsumerState<ReportSetupScreen> createState() => _ReportSetupScreenState();
}

class _ReportSetupScreenState extends ConsumerState<ReportSetupScreen> {
  late Month _month;
  late DateTime _from;
  late DateTime _to;
  bool _compare = true;

  // statement
  Set<int>? _categoryIds; // null = all
  bool _notes = true;
  bool _groceryItems = false;
  StatementSort _sort = StatementSort.newestFirst;

  // budget and savings
  List<Month> _available = const [];
  Month? _bFrom;
  Month? _bTo;

  // price history
  Set<int>? _itemIds; // null = every item with a price

  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final now = ref.read(nowProvider);
    _month = Month.fromDate(now);
    final today = dayOf(now);
    if (widget.kind == ReportKind.prices) {
      _from = DateTime(today.year - 1, today.month, today.day);
      _to = today;
    } else {
      _from = _month.start;
      _to = today;
    }
    if (widget.kind == ReportKind.budget) {
      ref.read(reportServiceProvider).savingsMonths().then((m) {
        if (!mounted) return;
        setState(() {
          _available = [for (final s in m) s.month];
          if (_available.isNotEmpty) {
            _bFrom = _available.first;
            _bTo = _available.last;
          }
        });
      });
    }
  }

  // ---- generate

  Future<void> _generate() async {
    if (_busy) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final svc = ref.read(reportServiceProvider);
      final ReportDoc doc = switch (widget.kind) {
        ReportKind.monthly => await svc.monthlySummary(
          _month,
          compare: _compare,
        ),
        ReportKind.groceries => await svc.groceries(_month, compare: _compare),
        ReportKind.statement => await svc.expenseStatement(
          from: _from,
          to: _to,
          categoryIds: _categoryIds,
          includeNotes: _notes,
          sort: _sort,
          groceryItems: _groceryItems,
          categoriesLabel: _categoriesLabel(),
        ),
        ReportKind.budget => await svc.budgetSavings(
          _bFrom ?? _month,
          _bTo ?? _month,
        ),
        ReportKind.prices => await svc.priceHistory(
          itemIds: _itemIds ?? await _everyPricedItem(),
          from: _from,
          to: _to,
        ),
      };
      if (!mounted) return;
      await context.push('/more/reports/view', extra: doc);
    } catch (e) {
      showSnackOn(messenger, 'Could not make the report: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<Set<int>> _everyPricedItem() async {
    final rows = await ref
        .read(groceryRepositoryProvider)
        .watchRateList()
        .first;
    return {
      for (final r in rows)
        if (r.item.rate != null) r.item.id,
    };
  }

  String? _categoriesLabel() {
    final ids = _categoryIds;
    if (ids == null) return null;
    final cats = ref.read(categoriesProvider).value ?? const [];
    final names = [
      for (final c in cats)
        if (ids.contains(c.id)) c.name,
    ];
    return names.isEmpty ? null : names.join(', ');
  }

  // ---- dates

  Future<void> _pick(bool from) async {
    final now = ref.read(nowProvider);
    final picked = await showDatePicker(
      context: context,
      initialDate: from ? _from : _to,
      builder: glassPickerBuilder(context),
      firstDate: DateTime(now.year - 6),
      lastDate: DateTime(now.year + 1, 12, 31),
    );
    if (picked == null) return;
    setState(() {
      if (from) {
        _from = picked;
        if (_to.isBefore(_from)) _to = _from;
      } else {
        _to = picked;
        if (_to.isBefore(_from)) _from = _to;
      }
    });
  }

  void _preset(DateTime a, DateTime b) => setState(() {
    _from = dayOf(a);
    _to = dayOf(b);
  });

  Widget _rangeChooser(BuildContext context) {
    final now = dayOf(ref.read(nowProvider));
    final m = Month.fromDate(now);
    final presets = <(String, DateTime, DateTime)>[
      ('This month', m.start, now),
      (
        'Last month',
        m.previous.start,
        m.start.subtract(const Duration(days: 1)),
      ),
      ('Last 3 months', DateTime(now.year, now.month - 2), now),
      ('This year', DateTime(now.year), now),
      ('Last year', DateTime(now.year - 1), DateTime(now.year - 1, 12, 31)),
    ];
    Widget dateBox(String label, DateTime d, bool from) => Expanded(
      child: Pressable(
        onTap: () => _pick(from),
        child: AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              const Icon(LucideIcons.calendar, size: 16),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: context.text.bodySmall),
                    Text(
                      '${shortDate(d)} ${d.year}',
                      style: context.text.titleSmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle('Period'),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final p in presets) ...[
                SelectChip(
                  label: p.$1,
                  selected:
                      dayOf(_from) == dayOf(p.$2) && dayOf(_to) == dayOf(p.$3),
                  onTap: () => _preset(p.$2, p.$3),
                ),
                const SizedBox(width: 8),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            dateBox('From', _from, true),
            const SizedBox(width: 10),
            dateBox('To', _to, false),
          ],
        ),
      ],
    );
  }

  // ---- bits

  Widget _switch(
    String title,
    String? sub,
    bool value,
    ValueChanged<bool> on,
  ) => SwitchListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(title),
    subtitle: sub == null ? null : Text(sub),
    value: value,
    onChanged: on,
  );

  Widget _categoryChooser(BuildContext context) {
    final cats = ref.watch(categoriesProvider).value ?? const [];
    final all = _categoryIds == null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle('Categories'),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 10,
          children: [
            SelectChip(
              label: 'All',
              selected: all,
              onTap: () => setState(() => _categoryIds = null),
            ),
            for (final c in cats)
              SelectChip(
                label: c.name,
                selected: !all && _categoryIds!.contains(c.id),
                onTap: () => setState(() {
                  final cur = {...?_categoryIds};
                  cur.contains(c.id) ? cur.remove(c.id) : cur.add(c.id);
                  _categoryIds = cur.isEmpty ? null : cur;
                }),
              ),
          ],
        ),
      ],
    );
  }

  Widget _sortChooser(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const SectionTitle('Order'),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 10,
        children: [
          for (final s in const [
            (StatementSort.newestFirst, 'Newest first'),
            (StatementSort.oldestFirst, 'Oldest first'),
            (StatementSort.biggestFirst, 'Biggest first'),
          ])
            SelectChip(
              label: s.$2,
              selected: _sort == s.$1,
              onTap: () => setState(() => _sort = s.$1),
            ),
        ],
      ),
    ],
  );

  Widget _monthChooser(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const SectionTitle('Month'),
      const SizedBox(height: 8),
      MonthSwitcher(
        month: _month,
        now: ref.watch(nowProvider),
        onChanged: (m) => setState(() => _month = m),
      ),
    ],
  );

  Widget _budgetRange(BuildContext context) {
    if (_available.isEmpty) {
      return const EmptyState(
        icon: LucideIcons.piggyBank,
        title: 'No budget yet',
        message: 'Set a monthly budget on the Home screen, then savings can be reported.',
      );
    }
    final first = _available.first, last = _available.last;
    final now = Month.fromDate(ref.read(nowProvider));
    final presets = <(String, Month, Month)>[
      ('All months', first, last),
      if (_available.length > 6)
        ('Last 6 months', _available[_available.length - 6], last),
      if (_available.any((m) => m.year == now.year))
        ('This year', _available.firstWhere((m) => m.year == now.year), last),
    ];
    Widget switcher(String label, Month m, ValueChanged<Month> on) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(label, style: context.text.bodySmall),
        ),
        _BoundedMonths(month: m, from: first, to: last, onChanged: on),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle('Months'),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final p in presets) ...[
                SelectChip(
                  label: p.$1,
                  selected: _bFrom == p.$2 && _bTo == p.$3,
                  onTap: () => setState(() {
                    _bFrom = p.$2;
                    _bTo = p.$3;
                  }),
                ),
                const SizedBox(width: 8),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        switcher(
          'From',
          _bFrom ?? first,
          (m) => setState(() {
            _bFrom = m;
            if (_bTo != null && _bTo!.compareTo(m) < 0) _bTo = m;
          }),
        ),
        const SizedBox(height: 10),
        switcher(
          'To',
          _bTo ?? last,
          (m) => setState(() {
            _bTo = m;
            if (_bFrom != null && _bFrom!.compareTo(m) > 0) _bFrom = m;
          }),
        ),
      ],
    );
  }

  Widget _itemChooser(BuildContext context) {
    final rows = ref.watch(rateListProvider).value ?? const [];
    final priced = [
      for (final r in rows)
        if (r.item.rate != null) r,
    ];
    final all = _itemIds == null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle('Items'),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 10,
          children: [
            SelectChip(
              label: 'All priced items (${priced.length})',
              selected: all,
              onTap: () => setState(() => _itemIds = null),
            ),
            SelectChip(
              label: all ? 'Choose items' : 'Chosen: ${_itemIds!.length}',
              selected: !all,
              icon: LucideIcons.listChecks,
              onTap: () async {
                final picked = await showFormSheet<Set<int>>(
                  context,
                  builder: (ctx) => _ItemPicker(
                    items: [for (final r in priced) (r.item.id, r.item.name)],
                    chosen: _itemIds ?? const {},
                  ),
                );
                if (picked != null) {
                  setState(() => _itemIds = picked.isEmpty ? null : picked);
                }
              },
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final kind = widget.kind;
    final blocks = <Widget>[
      switch (kind) {
        ReportKind.monthly => _monthChooser(context),
        ReportKind.groceries => _monthChooser(context),
        ReportKind.statement => _rangeChooser(context),
        ReportKind.budget => _budgetRange(context),
        ReportKind.prices => _rangeChooser(context),
      },
      if (kind == ReportKind.statement) ...[
        _categoryChooser(context),
        _sortChooser(context),
        Column(
          children: [
            _switch(
              'Show notes',
              null,
              _notes,
              (v) => setState(() => _notes = v),
            ),
            _switch(
              'List grocery items one by one',
              'Off: ticked groceries are added up per day',
              _groceryItems,
              (v) => setState(() => _groceryItems = v),
            ),
          ],
        ),
      ],
      if (kind == ReportKind.prices) _itemChooser(context),
      if (kind == ReportKind.monthly || kind == ReportKind.groceries)
        _switch(
          'Compare with ${monthName(_month.previous)}',
          null,
          _compare,
          (v) => setState(() => _compare = v),
        ),
    ];

    return PageBody(
      maxWidth: 760,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: Space.lg),
          child: Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => context.canPop()
                  ? context.pop()
                  : context.go('/more/reports'),
              icon: const Icon(LucideIcons.arrowLeft, size: 18),
              label: const Text('Reports'),
            ),
          ),
        ),
        ScreenHeader(subtitle: 'Report', title: kind.title).reveal(context, 0),
        Text(kind.blurb, style: context.text.bodyMedium),
        const SizedBox(height: Space.xl),
        for (var i = 0; i < blocks.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.lg),
            child: blocks[i],
          ).reveal(context, 1 + i.clamp(0, 6)),
        const SizedBox(height: 4),
        FilledButton.icon(
          onPressed: _busy || (kind == ReportKind.budget && _available.isEmpty)
              ? null
              : _generate,
          icon: const Icon(LucideIcons.fileChartColumn, size: 18),
          label: Text(_busy ? 'Making the report...' : 'Generate report'),
        ),
      ],
    );
  }
}

/// A month with arrows that stay between [from] and [to].
class _BoundedMonths extends StatelessWidget {
  const _BoundedMonths({
    required this.month,
    required this.from,
    required this.to,
    required this.onChanged,
  });
  final Month month, from, to;
  final ValueChanged<Month> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget arrow(IconData icon, String label, bool on, VoidCallback tap) =>
        Semantics(
          button: true,
          label: label,
          child: Pressable(
            onTap: on ? tap : null,
            child: Opacity(
              opacity: on ? 1 : 0.35,
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: p.surface,
                  shape: BoxShape.circle,
                  border: Border.all(color: p.line),
                ),
                child: Icon(icon, size: 18),
              ),
            ),
          ),
        );
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        arrow(
          LucideIcons.chevronLeft,
          'Earlier month',
          month.compareTo(from) > 0,
          () => onChanged(month.previous),
        ),
        Text(monthName(month, withYear: true), style: context.text.titleSmall),
        arrow(
          LucideIcons.chevronRight,
          'Later month',
          month.compareTo(to) < 0,
          () => onChanged(month.next),
        ),
      ],
    );
  }
}

/// A searchable checklist of items.
class _ItemPicker extends StatefulWidget {
  const _ItemPicker({required this.items, required this.chosen});
  final List<(int, String)> items;
  final Set<int> chosen;

  @override
  State<_ItemPicker> createState() => _ItemPickerState();
}

class _ItemPickerState extends State<_ItemPicker> {
  late final Set<int> _chosen = {...widget.chosen};
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final shown = [
      for (final i in widget.items)
        if (_q.isEmpty || i.$2.toLowerCase().contains(_q.toLowerCase())) i,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('Choose items', style: context.text.titleLarge),
        const SizedBox(height: 12),
        TextField(
          onChanged: (v) => setState(() => _q = v),
          decoration: const InputDecoration(
            hintText: 'Search items',
            prefixIcon: Icon(LucideIcons.search, size: 18),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            TextButton(
              onPressed: () =>
                  setState(() => _chosen.addAll([for (final i in shown) i.$1])),
              child: const Text('Tick all shown'),
            ),
            TextButton(
              onPressed: () => setState(_chosen.clear),
              child: const Text('Clear'),
            ),
          ],
        ),
        SizedBox(
          height: 320,
          child: ListView.builder(
            itemCount: shown.length,
            itemBuilder: (context, i) {
              final it = shown[i];
              return CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(it.$2),
                value: _chosen.contains(it.$1),
                onChanged: (v) => setState(
                  () => v == true ? _chosen.add(it.$1) : _chosen.remove(it.$1),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 8),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_chosen),
          child: Text('Use ${_chosen.length} items'),
        ),
      ],
    );
  }
}
