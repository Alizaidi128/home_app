import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/tokens.dart';
import '../../core/format.dart';
import '../../core/widgets.dart';
import '../../data/sample.dart';

class AddExpenseScreen extends StatefulWidget {
  const AddExpenseScreen({super.key});

  @override
  State<AddExpenseScreen> createState() => _AddExpenseScreenState();
}

class _AddExpenseScreenState extends State<AddExpenseScreen> {
  String _amount = '0';
  int _cat = 1;

  void _press(String k) {
    setState(() {
      if (k == 'del') {
        _amount = _amount.length <= 1
            ? '0'
            : _amount.substring(0, _amount.length - 1);
      } else if (k == '.') {
        if (!_amount.contains('.')) _amount = '$_amount.';
      } else if (_amount.length < 9) {
        _amount = _amount == '0' ? k : '$_amount$k';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final value = double.tryParse(_amount) ?? 0;
    final whole = _amount.contains('.')
        ? pkr(double.parse(_amount.split('.').first), symbol: false)
        : pkr(value, symbol: false);
    final shown = _amount.contains('.')
        ? '$whole.${_amount.split('.').last}'
        : whole;

    return Scaffold(
      backgroundColor: p.ground,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: Column(
                children: [
                  Row(
                    children: [
                      IconButton(
                        onPressed: () => context.pop(),
                        icon: Icon(LucideIcons.x, color: p.ink),
                      ),
                      const SizedBox(width: 4),
                      Text('Add expense', style: context.text.titleLarge),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Text('Amount', style: context.text.bodySmall),
                  const SizedBox(height: 4),
                  FittedBox(
                    child: Text('Rs $shown', style: context.text.displaySmall),
                  ),
                  const SizedBox(height: 24),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: [
                      for (var i = 0; i < categories.length; i++)
                        Pressable(
                          onTap: () => setState(() => _cat = i),
                          child: AnimatedContainer(
                            duration: Motion.fast,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: _cat == i ? p.accentSoft : p.surface,
                              borderRadius: BorderRadius.circular(Radii.pill),
                              border: Border.all(
                                color: _cat == i ? p.accent : p.line,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  categories[i].icon,
                                  size: 16,
                                  color: _cat == i ? p.accent : p.muted,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  categories[i].name,
                                  style: context.text.labelLarge!.copyWith(
                                    color: _cat == i ? p.accent : p.ink,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                  const Spacer(),
                  GridView.count(
                    crossAxisCount: 3,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    childAspectRatio: 2.1,
                    children: [
                      for (final k in const [
                        '1',
                        '2',
                        '3',
                        '4',
                        '5',
                        '6',
                        '7',
                        '8',
                        '9',
                        '.',
                        '0',
                        'del',
                      ])
                        Pressable(
                          onTap: () => _press(k),
                          child: Center(
                            child: k == 'del'
                                ? Icon(LucideIcons.delete, color: p.ink)
                                : Text(k, style: context.text.headlineSmall),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: value > 0 ? () => context.pop() : null,
                    child: const Text('Save expense'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
