import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/tokens.dart';
import '../../core/ui.dart';
import '../../core/widgets.dart';
import '../../state/lock_service.dart';

/// The App lock card in More: turn the lock on with a PIN and a recovery
/// password, switch fingerprint or face unlock on a phone, change the PIN,
/// lock right now, or turn it off.
class LockCard extends ConsumerWidget {
  const LockCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final lock = ref.watch(lockProvider);
    final bioAvailable = ref.watch(_bioAvailableProvider).value ?? false;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CategoryBadge(icon: LucideIcons.lockKeyhole, color: p.accent),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('App lock', style: context.text.titleSmall),
                    Text(
                      lock.enabled
                          ? 'On. Asks for your PIN when the app opens.'
                          : 'Ask for a PIN when the app opens.',
                      style: context.text.bodySmall,
                    ),
                  ],
                ),
              ),
              if (lock.enabled) Pill('On', bg: p.accentSoft, fg: p.accent),
            ],
          ),
          if (lock.enabled && bioAvailable) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Fingerprint or face',
                        style: context.text.titleSmall,
                      ),
                      Text(
                        'Uses what your phone has set up.',
                        style: context.text.bodySmall,
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: lock.biometrics,
                  onChanged: (v) => _toggleBiometrics(context, ref, v),
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              if (!lock.enabled)
                FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(96, 44),
                  ),
                  onPressed: () => showFormSheet<void>(
                    context,
                    builder: (_) => const LockSetupForm(),
                  ),
                  child: const Text('Turn on'),
                )
              else ...[
                TextButton.icon(
                  onPressed: () => ref.read(lockProvider.notifier).lockNow(),
                  icon: const Icon(LucideIcons.lock, size: 16),
                  label: const Text('Lock now'),
                ),
                TextButton(
                  onPressed: () => _pinDialog(context, ref, change: true),
                  child: const Text('Change PIN'),
                ),
                TextButton(
                  onPressed: () => _pinDialog(context, ref, change: false),
                  child: const Text('Turn off'),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _toggleBiometrics(
    BuildContext context,
    WidgetRef ref,
    bool on,
  ) async {
    final lock = ref.read(lockProvider.notifier);
    if (!on) return lock.setBiometrics(false);
    final ok = await ref
        .read(biometricProvider)
        .authenticate('Confirm to use it for Home');
    if (ok) {
      lock.setBiometrics(true);
    } else if (context.mounted) {
      showSnack(context, 'Not confirmed, so it stays off.');
    }
  }

  Future<void> _pinDialog(
    BuildContext context,
    WidgetRef ref, {
    required bool change,
  }) => showGlassDialog<void>(
    context,
    builder: (_) => _PinDialog(change: change),
  );
}

final _bioAvailableProvider = FutureProvider<bool>(
  (ref) => ref.watch(biometricProvider).available(),
);

/// Asks for the current PIN, then changes it or turns the lock off.
class _PinDialog extends ConsumerStatefulWidget {
  const _PinDialog({required this.change});
  final bool change;

  @override
  ConsumerState<_PinDialog> createState() => _PinDialogState();
}

class _PinDialogState extends ConsumerState<_PinDialog> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    super.dispose();
  }

  void _go() {
    final lock = ref.read(lockProvider.notifier);
    final bool ok;
    if (widget.change) {
      if (_next.text.length != LockService.pinLength) {
        setState(
          () => _error = 'The new PIN is ${LockService.pinLength} digits.',
        );
        return;
      }
      ok = lock.changePin(_current.text, _next.text);
    } else {
      ok = lock.disable(_current.text);
    }
    if (ok) {
      Navigator.of(context).pop();
      showSnack(context, widget.change ? 'PIN changed' : 'App lock is off');
    } else {
      setState(() => _error = 'That PIN is not right.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final digits = [FilteringTextInputFormatter.digitsOnly];
    return AlertDialog(
      title: Text(widget.change ? 'Change PIN' : 'Turn off app lock'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _current,
            obscureText: true,
            autofocus: true,
            keyboardType: TextInputType.number,
            maxLength: LockService.pinLength,
            inputFormatters: digits,
            onChanged: (_) => setState(() => _error = null),
            onSubmitted: (_) => widget.change ? null : _go(),
            decoration: const InputDecoration(
              labelText: 'Current PIN',
              counterText: '',
            ),
          ),
          if (widget.change) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _next,
              obscureText: true,
              keyboardType: TextInputType.number,
              maxLength: LockService.pinLength,
              inputFormatters: digits,
              onSubmitted: (_) => _go(),
              decoration: const InputDecoration(
                labelText: 'New PIN',
                counterText: '',
              ),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(
              _error!,
              style: context.text.bodySmall!.copyWith(color: p.warnInk),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(96, 44)),
          onPressed: _go,
          child: Text(widget.change ? 'Change' : 'Turn off'),
        ),
      ],
    );
  }
}

/// First-time setup: a PIN, a recovery password and (on a phone) whether to
/// use fingerprint or face.
class LockSetupForm extends ConsumerStatefulWidget {
  const LockSetupForm({super.key});

  @override
  ConsumerState<LockSetupForm> createState() => _LockSetupState();
}

class _LockSetupState extends ConsumerState<LockSetupForm> {
  final _pin = TextEditingController();
  final _pin2 = TextEditingController();
  final _rec = TextEditingController();
  final _rec2 = TextEditingController();
  bool _bio = true;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_pin, _pin2, _rec, _rec2]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save(bool bioAvailable) async {
    if (_busy) return;
    if (_pin.text.length != LockService.pinLength) {
      return _fail('The PIN is ${LockService.pinLength} digits.');
    }
    if (_pin.text != _pin2.text) return _fail('The two PINs are not the same.');
    if (_rec.text.length < LockService.minRecoveryLength) {
      return _fail(
        'The recovery password needs at least '
        '${LockService.minRecoveryLength} characters.',
      );
    }
    if (_rec.text != _rec2.text) {
      return _fail('The two recovery passwords are not the same.');
    }
    setState(() => _busy = true);
    var useBio = bioAvailable && _bio;
    var wasRefused = false;
    if (useBio) {
      useBio = await ref
          .read(biometricProvider)
          .authenticate('Confirm to use it for Home');
      wasRefused = !useBio;
    }
    if (!mounted) return;
    ref
        .read(lockProvider.notifier)
        .enable(pin: _pin.text, recovery: _rec.text, biometrics: useBio);
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop();
    showSnackOn(
      messenger,
      wasRefused
          ? 'App lock is on. Fingerprint or face was not confirmed, so it uses the PIN only.'
          : 'App lock is on',
    );
  }

  void _fail(String message) => setState(() => _error = message);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final bioAvailable = ref.watch(_bioAvailableProvider).value ?? false;
    final digits = [FilteringTextInputFormatter.digitsOnly];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Turn on app lock', style: context.text.titleLarge),
        const SizedBox(height: 4),
        Text(
          'Only for this device. It is separate from your Windows or phone '
          'login.',
          style: context.text.bodySmall,
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _pin,
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: LockService.pinLength,
                inputFormatters: digits,
                onChanged: (_) => setState(() => _error = null),
                decoration: InputDecoration(
                  labelText: '${LockService.pinLength}-digit PIN',
                  counterText: '',
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _pin2,
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: LockService.pinLength,
                inputFormatters: digits,
                onChanged: (_) => setState(() => _error = null),
                decoration: const InputDecoration(
                  labelText: 'Repeat PIN',
                  counterText: '',
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _rec,
          obscureText: true,
          onChanged: (_) => setState(() => _error = null),
          decoration: const InputDecoration(
            labelText: 'Recovery password',
            helperText: 'Resets the PIN if you forget it. Keep it safe.',
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _rec2,
          obscureText: true,
          onChanged: (_) => setState(() => _error = null),
          decoration: const InputDecoration(
            labelText: 'Repeat recovery password',
          ),
        ),
        if (bioAvailable) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Also unlock with fingerprint or face',
                  style: context.text.titleSmall,
                ),
              ),
              Switch(value: _bio, onChanged: (v) => setState(() => _bio = v)),
            ],
          ),
        ],
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(
            _error!,
            style: context.text.bodySmall!.copyWith(color: p.warnInk),
          ),
        ],
        const SizedBox(height: 20),
        FilledButton(
          onPressed: _busy ? null : () => _save(bioAvailable),
          child: const Text('Turn on'),
        ),
      ],
    );
  }
}
