import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/motion.dart';
import '../../app/tokens.dart';
import '../../core/format.dart';
import '../../core/haptics.dart';
import '../../core/widgets.dart';
import '../../state/db_providers.dart';
import '../../state/providers.dart';
import '../home/home_screen.dart' show editBudget;
import '../backup/backup_card.dart';
import '../lock/lock_card.dart';
import '../update/update_card.dart';
import '../sync/sync_card.dart';

class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final mode = ref.watch(themeModeProvider);
    final budget = ref
        .watch(budgetProvider(ref.watch(currentMonthProvider)))
        .value;

    Widget modeBtn(String label, IconData icon, ThemeMode m) => Expanded(
      child: Pressable(
        onTap: () => ref.read(themeModeProvider.notifier).set(m),
        child: AnimatedContainer(
          duration: Motion.fast,
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            color: mode == m ? p.accentSoft : Colors.transparent,
            borderRadius: BorderRadius.circular(Radii.input),
            border: Border.all(color: mode == m ? p.accent : p.line),
          ),
          child: Column(
            children: [
              Icon(icon, size: 20, color: mode == m ? p.accent : p.muted),
              const SizedBox(height: 6),
              Text(
                label,
                style: context.text.labelMedium!.copyWith(
                  color: mode == m ? p.accent : p.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );

    Widget later(IconData icon, String title, String note) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          CategoryBadge(icon: icon, color: p.muted, size: 38),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: context.text.titleSmall),
                Text(note, style: context.text.bodySmall),
              ],
            ),
          ),
          Pill('Later', bg: p.warnBg, fg: p.warnInk),
        ],
      ),
    );

    return PageBody(
      maxWidth: 760,
      children: [
        const ScreenHeader(
          subtitle: 'Settings',
          title: 'More',
        ).reveal(context, 0),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SectionTitle('Appearance'),
              const SizedBox(height: 14),
              Row(
                children: [
                  modeBtn('System', LucideIcons.monitor, ThemeMode.system),
                  const SizedBox(width: 10),
                  modeBtn('Light', LucideIcons.sun, ThemeMode.light),
                  const SizedBox(width: 10),
                  modeBtn('Dark', LucideIcons.moon, ThemeMode.dark),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Glass effects', style: context.text.titleSmall),
                        Text(
                          'Frosted tab bar and sheets. Turn off on a slow phone.',
                          style: context.text.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  Switch(
                    value: ref.watch(glassProvider),
                    onChanged: (v) => ref
                        .read(settingsProvider.notifier)
                        .put('glass', v ? 'on' : 'off'),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Vibration', style: context.text.titleSmall),
                        Text(
                          'A small buzz on the menu and the number keypad.',
                          style: context.text.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  Switch(
                    value: ref.watch(hapticsProvider),
                    onChanged: (v) {
                      ref
                          .read(settingsProvider.notifier)
                          .put('haptics', v ? 'on' : 'off');
                      // Confirm what "on" feels like.
                      if (v) buzz();
                    },
                  ),
                ],
              ),
            ],
          ),
        ).reveal(context, 1),
        const SizedBox(height: 16),
        AppCard(
          onTap: () => editBudget(context, ref, current: budget),
          child: Row(
            children: [
              CategoryBadge(icon: LucideIcons.wallet, color: p.accent),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Monthly budget', style: context.text.titleSmall),
                    Text(
                      budget == null || budget <= 0
                          ? 'Not set yet'
                          : pkr(budget),
                      style: context.text.bodySmall,
                    ),
                  ],
                ),
              ),
              Icon(LucideIcons.pencil, size: 18, color: p.muted),
            ],
          ),
        ).reveal(context, 2),
        const SizedBox(height: 16),
        AppCard(
          onTap: () => context.push('/more/savings'),
          child: Row(
            children: [
              CategoryBadge(icon: LucideIcons.piggyBank, color: p.accent),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Savings', style: context.text.titleSmall),
                    Text(
                      'How much was left of the budget each month',
                      style: context.text.bodySmall,
                    ),
                  ],
                ),
              ),
              Icon(LucideIcons.chevronRight, size: 18, color: p.muted),
            ],
          ),
        ).reveal(context, 3),
        const SizedBox(height: 16),
        AppCard(
          onTap: () => context.push('/more/reports'),
          child: Row(
            children: [
              CategoryBadge(icon: LucideIcons.fileChartColumn, color: p.accent),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Reports', style: context.text.titleSmall),
                    Text(
                      'Monthly, statement, groceries, savings and price reports as PDF',
                      style: context.text.bodySmall,
                    ),
                  ],
                ),
              ),
              Icon(LucideIcons.chevronRight, size: 18, color: p.muted),
            ],
          ),
        ).reveal(context, 3),
        const SizedBox(height: 16),
        AppCard(
          onTap: () => context.push('/groceries/rates'),
          child: Row(
            children: [
              CategoryBadge(icon: LucideIcons.tag, color: p.accent),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Grocery rate list', style: context.text.titleSmall),
                    Text(
                      'What each item usually costs',
                      style: context.text.bodySmall,
                    ),
                  ],
                ),
              ),
              Icon(LucideIcons.chevronRight, size: 18, color: p.muted),
            ],
          ),
        ).reveal(context, 3),
        const SizedBox(height: 16),
        const SyncCard().reveal(context, 3),
        const SizedBox(height: 16),
        const LockCard().reveal(context, 3),
        const SizedBox(height: 16),
        const UpdateCard().reveal(context, 3),
        const SizedBox(height: 16),
        const BackupCard().reveal(context, 3),
        const SizedBox(height: 16),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          child: Column(
            children: [
              later(
                LucideIcons.hardDriveDownload,
                'Backup',
                'Nightly encrypted copy',
              ),
            ],
          ),
        ).reveal(context, 3),
      ],
    );
  }
}
