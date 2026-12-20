import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/tokens.dart';
import '../../app/version.dart';
import '../../core/widgets.dart';
import '../../state/providers.dart';
import '../../state/update_service.dart';

/// More > Updates: the version, whether a newer one exists on GitHub, and the
/// buttons to check now and to download and install it.
class UpdateCard extends ConsumerWidget {
  const UpdateCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final s = ref.watch(updateProvider);
    final service = ref.read(updateProvider.notifier);
    final auto = ref.watch(
      settingsProvider.select((m) => m['update_auto'] != 'off'),
    );
    final info = s.info;
    final available =
        info != null &&
        (s.phase == UpdatePhase.available ||
            s.phase == UpdatePhase.downloading ||
            s.phase == UpdatePhase.installing);

    final String headline;
    if (available) {
      headline = 'Version ${info.version} is ready';
    } else {
      headline = switch (s.phase) {
        UpdatePhase.checking => 'Checking…',
        UpdatePhase.upToDate => 'You are up to date',
        UpdatePhase.error => 'Could not check',
        _ => 'Version $appVersion',
      };
    }
    final detail =
        s.message ??
        (available
            ? [
                'You have $appVersion.',
                if (info.size > 0)
                  '${(info.size / 1048576).toStringAsFixed(1)} MB download.',
              ].join(' ')
            : s.phase == UpdatePhase.upToDate
            ? 'This is version $appVersion, the newest one.'
            : 'Checks GitHub for a newer version.');

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CategoryBadge(icon: LucideIcons.download, color: p.accent),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Updates', style: context.text.titleSmall),
                    AnimatedSwitcher(
                      duration: Motion.fast,
                      child: Text(
                        headline,
                        key: ValueKey(headline),
                        style: context.text.bodyMedium,
                      ),
                    ),
                  ],
                ),
              ),
              if (available) Pill('New', bg: p.accentSoft, fg: p.accent),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            detail,
            style: context.text.bodySmall!.copyWith(
              color: s.phase == UpdatePhase.error ? p.warnInk : p.muted,
            ),
          ),
          if (available && info.notes.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              info.notes,
              maxLines: 6,
              overflow: TextOverflow.ellipsis,
              style: context.text.bodySmall,
            ),
          ],
          if (s.phase == UpdatePhase.downloading) ...[
            const SizedBox(height: 12),
            AppProgress(value: s.progress),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              if (available)
                FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(96, 44),
                  ),
                  onPressed: s.busy ? null : service.install,
                  child: Text(
                    s.phase == UpdatePhase.downloading
                        ? 'Downloading…'
                        : s.phase == UpdatePhase.installing
                        ? 'Installing…'
                        : 'Download and install',
                  ),
                ),
              TextButton.icon(
                onPressed: s.busy ? null : service.check,
                icon: const Icon(LucideIcons.refreshCw, size: 16),
                label: const Text('Check for updates'),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Check automatically',
                  style: context.text.bodySmall,
                ),
              ),
              Switch(value: auto, onChanged: service.setAutoCheck),
            ],
          ),
        ],
      ),
    );
  }
}
