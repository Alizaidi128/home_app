import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/tokens.dart';
import '../../core/dates.dart';
import '../../core/ui.dart';
import '../../core/widgets.dart';
import '../../data/backup/backup_storage.dart';
import '../../state/backup_service.dart';

String _when(DateTime t) {
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  final m = t.minute.toString().padLeft(2, '0');
  return '${shortDate(t)} ${t.year}, $h:$m ${t.hour < 12 ? 'am' : 'pm'}';
}

String _size(int bytes) => bytes >= 1048576
    ? '${(bytes / 1048576).toStringAsFixed(1)} MB'
    : '${(bytes / 1024).ceil()} KB';

/// More > Backups: how often a copy of the data is saved (monthly unless
/// changed), a button to make one now, and one to bring a backup back.
class BackupCard extends ConsumerStatefulWidget {
  const BackupCard({super.key});

  @override
  ConsumerState<BackupCard> createState() => _BackupCardState();
}

class _BackupCardState extends ConsumerState<BackupCard> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(backupProvider.notifier).refresh());
  }

  Future<void> _restore() async {
    final storage = ref.read(backupStorageProvider)!;
    final service = ref.read(backupProvider.notifier);
    final messenger = ScaffoldMessenger.of(context);
    File? file;
    String label;
    if (storage.canPick) {
      file = await storage.pick();
      label = 'the file you chose';
    } else {
      await service.refresh();
      if (!mounted) return;
      final files = ref.read(backupProvider).files;
      if (files.isEmpty) {
        showSnackOn(messenger, 'No backups in ${storage.where} yet.');
        return;
      }
      final chosen = await showGlassDialog<BackupFile>(
        context,
        builder: (ctx) => SimpleDialog(
          title: const Text('Restore which backup?'),
          children: [
            for (final f in files)
              SimpleDialogOption(
                onPressed: () => Navigator.of(ctx).pop(f),
                child: Row(
                  children: [
                    Expanded(child: Text(_when(f.modified))),
                    Text(
                      _size(f.size),
                      style: Theme.of(ctx).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
          ],
        ),
      );
      if (chosen == null) return;
      file = await storage.open(chosen);
      label = 'the backup from ${_when(chosen.modified)}';
    }
    if (file == null || !mounted) return;
    final ok = await confirmDialog(
      context,
      title: 'Restore $label?',
      message:
          'Everything in it is brought back, here and on your other devices. '
          'Nothing you added since is removed. A copy of what you have now is '
          'saved first.',
      confirmLabel: 'Restore',
    );
    if (!ok) return;
    final said = await service.restore(file);
    showSnackOn(messenger, said);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = ref.watch(backupProvider);
    final service = ref.read(backupProvider.notifier);
    final storage = ref.watch(backupStorageProvider);
    if (storage == null) return const SizedBox.shrink();

    final headline = s.last == null
        ? 'No backup yet'
        : 'Last backup ${_when(s.last!)}';
    final detail = s.message ?? 'Saved in ${storage.where}';

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CategoryBadge(icon: LucideIcons.databaseBackup, color: p.accent),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Backups', style: context.text.titleSmall),
                    Text(headline, style: context.text.bodyMedium),
                  ],
                ),
              ),
              if (s.files.isNotEmpty)
                Pill('${s.files.length} kept', bg: p.accentSoft, fg: p.accent),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            detail,
            style: context.text.bodySmall!.copyWith(
              color: s.isError ? p.warnInk : p.muted,
            ),
          ),
          const SizedBox(height: 12),
          Text('Back up automatically', style: context.text.labelLarge),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final f in BackupFrequency.values)
                SelectChip(
                  label: switch (f) {
                    BackupFrequency.off => 'Off',
                    BackupFrequency.daily => 'Daily',
                    BackupFrequency.weekly => 'Weekly',
                    BackupFrequency.monthly => 'Monthly',
                  },
                  selected: s.frequency == f,
                  onTap: () => service.setFrequency(f),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(96, 44)),
                onPressed: s.busy ? null : () => service.backupNow(),
                child: Text(s.busy ? 'Working…' : 'Back up now'),
              ),
              TextButton.icon(
                onPressed: s.busy ? null : _restore,
                icon: const Icon(LucideIcons.archiveRestore, size: 16),
                label: const Text('Restore…'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
