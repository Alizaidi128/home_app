import 'package:material_ui/material_ui.dart';

import '../../app/motion.dart';
import '../../app/tokens.dart';
import '../../core/widgets.dart';
import '../../data/sample.dart';
import '../home/home_screen.dart' show ExpenseRow;

class ExpensesScreen extends StatefulWidget {
  const ExpensesScreen({super.key});

  @override
  State<ExpensesScreen> createState() => _ExpensesScreenState();
}

class _ExpensesScreenState extends State<ExpensesScreen> {
  String? _filter;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final shown = _filter == null
        ? expenses
        : expenses.where((e) => e.category == _filter).toList();

    return PageBody(
      maxWidth: 760,
      children: [
        const ScreenHeader(
          subtitle: 'This month',
          title: 'Spending',
        ).reveal(context, 0),
        SizedBox(
          height: 40,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              _FilterChip(
                label: 'All',
                selected: _filter == null,
                onTap: () => setState(() => _filter = null),
              ),
              for (final c in categories)
                _FilterChip(
                  label: c.name,
                  selected: _filter == c.name,
                  onTap: () => setState(() => _filter = c.name),
                ),
            ],
          ),
        ).reveal(context, 1),
        const SizedBox(height: 16),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: AnimatedSize(
            duration: Motion.base,
            curve: Motion.curve,
            alignment: Alignment.topCenter,
            child: AnimatedSwitcher(
              duration: Motion.base,
              child: Column(
                key: ValueKey(_filter),
                children: shown.isEmpty
                    ? [
                        Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            'Nothing here yet',
                            style: TextStyle(color: p.muted),
                          ),
                        ),
                      ]
                    : [for (final e in shown) ExpenseRow(expense: e)],
              ),
            ),
          ),
        ).reveal(context, 2),
      ],
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Pressable(
        onTap: onTap,
        child: AnimatedContainer(
          duration: Motion.fast,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? p.accent : p.surface,
            borderRadius: BorderRadius.circular(Radii.pill),
            border: Border.all(color: selected ? p.accent : p.line),
          ),
          child: Text(
            label,
            style: context.text.labelLarge!.copyWith(
              color: selected ? p.surface : p.ink,
            ),
          ),
        ),
      ),
    );
  }
}
