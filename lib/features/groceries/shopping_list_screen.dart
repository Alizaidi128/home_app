import 'package:flutter/services.dart';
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
import '../../data/export/pdf_delivery.dart';
import '../../data/export/shopping_pdf.dart';
import '../../data/repositories/grocery_repository.dart';
import '../../state/db_providers.dart';
import '../../state/providers.dart';
import 'grocery_forms.dart' show qtyLabel;

/// What is still to buy this month, grouped like the list, with no prices:
/// a page to hold in the shop, or to save and send as a PDF.
class ShoppingListScreen extends ConsumerStatefulWidget {
  const ShoppingListScreen({super.key});

  @override
  ConsumerState<ShoppingListScreen> createState() => _ShoppingListScreenState();
}

class _ShoppingListScreenState extends ConsumerState<ShoppingListScreen> {
  bool _showBought = false;
  bool _busy = false;

  Future<void> _savePdf(ShoppingDoc doc, Month month) async {
    if (_busy) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      ByteData? font;
      try {
        font = await rootBundle.load('assets/fonts/Manrope.ttf');
      } catch (_) {
        font = null;
      }
      final bytes = await buildShoppingPdf(doc, fallbackFont: font);
      final name =
          'Groceries-${month.year}-${month.month.toString().padLeft(2, '0')}.pdf';
      final said = await ref.read(pdfDeliveryProvider).deliver(bytes, name);
      showSnackOn(messenger, said);
    } catch (e) {
      showSnackOn(messenger, 'Could not make the PDF: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final month = ref.watch(groceryMonthProvider);
    final list = ref.watch(groceryListProvider(month));
    final lines = list.value == null
        ? null
        : ref.watch(groceryLinesProvider(list.value!.id));
    final doc = lines?.value == null
        ? null
        : shoppingDocFor(lines!.value!, month, includeBought: _showBought);
    final empty = doc == null || doc.count == 0;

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
          subtitle: 'What is left to buy',
          title: 'Shopping list',
          trailing: CircleAction(
            icon: LucideIcons.fileDown,
            label: 'Save as PDF',
            solid: true,
            onTap: () {
              if (!empty) _savePdf(doc, month);
            },
          ),
        ).reveal(context, 0),
        MonthSwitcher(
          month: month,
          now: ref.watch(nowProvider),
          allowFuture: true,
          onChanged: (m) => ref.read(groceryMonthProvider.notifier).set(m),
        ).reveal(context, 1),
        const SizedBox(height: 8),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Show items already bought'),
          value: _showBought,
          onChanged: (v) => setState(() => _showBought = v),
        ),
        const SizedBox(height: 8),
        if (list.isLoading || (lines?.isLoading ?? false))
          const Center(child: CircularProgressIndicator())
        else if (empty)
          EmptyState(
            icon: LucideIcons.shoppingBasket,
            title: _showBought || (lines?.value?.isEmpty ?? true)
                ? 'Nothing on the list'
                : 'Everything is bought',
            message: _showBought || (lines?.value?.isEmpty ?? true)
                ? 'Add items on the Groceries page and they show up here.'
                : 'Switch on "Show items already bought" to see the whole list.',
          )
        else
          for (var i = 0; i < doc.sections.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.lg),
              child: _Section(doc.sections[i]),
            ).reveal(context, 2 + i.clamp(0, 6)),
      ],
    );
  }
}

/// The list for [month]: unbought lines unless [includeBought], grouped in
/// the same order as the Groceries page.
ShoppingDoc shoppingDocFor(
  List<GroceryLineView> lines,
  Month month, {
  required bool includeBought,
}) {
  final groups = <int, (String, List<ShoppingEntry>)>{};
  for (final l in lines) {
    if (l.line.bought && !includeBought) continue;
    groups
        .putIfAbsent(l.category.id, () => (l.category.name, []))
        .$2
        .add(
          ShoppingEntry(
            l.item.name,
            qtyLabel(l.line.qty, l.line.unit),
            bought: l.line.bought,
          ),
        );
  }
  return ShoppingDoc(
    title: 'Groceries',
    subtitle: monthName(month, withYear: true),
    sections: [for (final g in groups.values) ShoppingSection(g.$1, g.$2)],
  );
}

class _Section extends StatelessWidget {
  const _Section(this.section);
  final ShoppingSection section;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionTitle(section.title),
        const SizedBox(height: 8),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Column(
            children: [
              for (var i = 0; i < section.entries.length; i++) ...[
                if (i > 0) Divider(height: 1, color: p.line),
                _Row(section.entries[i]),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.entry);
  final ShoppingEntry entry;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final muted = entry.bought;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(7),
              border: Border.all(color: muted ? p.accent : p.muted, width: 1.6),
              color: muted ? p.accent.withValues(alpha: 0.14) : null,
            ),
            child: muted
                ? Icon(LucideIcons.check, size: 14, color: p.accent)
                : null,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              entry.name,
              style: context.text.titleSmall!.copyWith(
                color: muted ? p.muted : null,
                decoration: muted ? TextDecoration.lineThrough : null,
              ),
            ),
          ),
          Text(
            entry.quantity,
            style: context.text.titleSmall!.copyWith(
              color: muted ? p.muted : null,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}
