import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/motion.dart';
import '../../app/tokens.dart';
import '../../core/format.dart';
import '../../core/widgets.dart';
import '../../data/sample.dart';

class BillsScreen extends StatefulWidget {
  const BillsScreen({super.key});

  @override
  State<BillsScreen> createState() => _BillsScreenState();
}

class _BillsScreenState extends State<BillsScreen> {
  bool _paid = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final list = bills.where((b) => b.paid == _paid).toList();
    final total = list.fold<int>(0, (a, b) => a + b.amount);

    return PageBody(
      maxWidth: 760,
      children: [
        ScreenHeader(
          subtitle: _paid ? 'Paid this month' : 'Still to pay',
          title: 'Bills',
        ).reveal(context, 0),
        _Segmented(
          paid: _paid,
          onChanged: (v) => setState(() => _paid = v),
        ).reveal(context, 1),
        const SizedBox(height: 16),
        AnimatedSwitcher(
          duration: Motion.base,
          child: Column(
            key: ValueKey(_paid),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  '${pkr(total)} across ${list.length} bills',
                  style: context.text.bodySmall,
                ),
              ),
              for (final b in list)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: AppCard(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        CategoryBadge(icon: b.icon, color: p.categories[2]),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(b.name, style: context.text.titleSmall),
                              Text(
                                b.paid ? 'Paid' : dueLabel(b.dueInDays),
                                style: context.text.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        Text(pkr(b.amount), style: context.text.titleSmall),
                        if (b.paid) ...[
                          const SizedBox(width: 10),
                          Icon(
                            LucideIcons.circleCheck,
                            size: 20,
                            color: p.accent,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Segmented extends StatelessWidget {
  const _Segmented({required this.paid, required this.onChanged});
  final bool paid;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget seg(String label, bool value) => Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(value),
        child: Center(
          child: AnimatedDefaultTextStyle(
            duration: Motion.fast,
            style: context.text.labelLarge!.copyWith(
              color: paid == value ? p.surface : p.ink,
            ),
            child: Text(label),
          ),
        ),
      ),
    );

    return Container(
      height: 46,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(Radii.pill),
        border: Border.all(color: p.line),
      ),
      child: Stack(
        children: [
          AnimatedAlign(
            duration: Motion.base,
            curve: Motion.curve,
            alignment: paid ? Alignment.centerRight : Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: 0.5,
              child: Container(
                decoration: BoxDecoration(
                  color: p.accent,
                  borderRadius: BorderRadius.circular(Radii.pill),
                ),
              ),
            ),
          ),
          Row(children: [seg('Upcoming', false), seg('Paid', true)]),
        ],
      ),
    );
  }
}
