import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/motion.dart';
import '../../app/tokens.dart';
import '../../core/haptics.dart';
import '../../core/ui.dart';
import '../../core/widgets.dart';
import '../../state/lock_service.dart';
import 'lock_scene.dart';

/// Puts the lock screen over the whole app while the app is locked. The app
/// underneath stays alive (so it opens exactly where you left it).
///
/// Opening is a short scene rather than a cut: the lock screen swells and
/// fades away while the app settles in from slightly behind. Locking again
/// plays it backwards.
class LockGate extends ConsumerStatefulWidget {
  const LockGate({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<LockGate> createState() => _LockGateState();
}

class _LockGateState extends ConsumerState<LockGate>
    with SingleTickerProviderStateMixin {
  /// 0 = the lock screen fills the window, 1 = the app does.
  late final AnimationController _open = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 750),
    value: ref.read(lockProvider).locked ? 0 : 1,
  );

  @override
  void dispose() {
    _open.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(lockProvider.select((s) => s.locked), (was, locked) {
      if (reduceMotion(context)) {
        _open.value = locked ? 0 : 1;
      } else if (locked) {
        _open.reverse();
      } else {
        _open.forward();
      }
    });
    final locked = ref.watch(lockProvider.select((s) => s.locked));
    final appIn = CurvedAnimation(
      parent: _open,
      curve: const Interval(0.25, 1, curve: Curves.easeOutCubic),
    );
    final lockOut = CurvedAnimation(
      parent: _open,
      curve: const Interval(0, 0.7, curve: Curves.easeInCubic),
    );
    return AnimatedBuilder(
      animation: _open,
      child: widget.child,
      builder: (context, child) {
        final t = _open.value;
        return Stack(
          fit: StackFit.expand,
          children: [
            Offstage(
              offstage: t == 0,
              child: IgnorePointer(
                ignoring: locked,
                child: Opacity(
                  opacity: appIn.value,
                  child: Transform.scale(
                    scale: 0.94 + 0.06 * appIn.value,
                    child: child,
                  ),
                ),
              ),
            ),
            // Its own Navigator: this sits above the app's router, and the
            // "Forgot PIN?" dialog needs a navigator to open in.
            if (t < 1)
              IgnorePointer(
                ignoring: !locked,
                child: Opacity(
                  opacity: 1 - lockOut.value,
                  child: Transform.scale(
                    scale: 1 + 0.14 * lockOut.value,
                    child: Navigator(
                      onGenerateRoute: (_) => PageRouteBuilder<void>(
                        pageBuilder: (_, _, _) => const LockScreen(),
                        transitionDuration: Duration.zero,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class LockScreen extends ConsumerStatefulWidget {
  const LockScreen({super.key});

  @override
  ConsumerState<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends ConsumerState<LockScreen>
    with SingleTickerProviderStateMixin {
  final _pointer = ValueNotifier<Offset>(Offset.zero);
  late final AnimationController _shake = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );
  Timer? _tick;

  String _pin = '';
  String? _message;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onHardwareKey);
    // Ask for the fingerprint or face straight away when it is switched on.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && ref.read(lockProvider).biometrics) _biometric();
    });
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _waitLeft() != null) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    _shake.dispose();
    HardwareKeyboard.instance.removeHandler(_onHardwareKey);
    _pointer.dispose();
    super.dispose();
  }

  /// Seconds until the next try is allowed, or null.
  int? _waitLeft() {
    final until = ref.read(lockProvider).waitUntil;
    if (until == null) return null;
    final left = until.difference(ref.read(lockClockProvider)()).inSeconds + 1;
    return left > 0 ? left : null;
  }

  Future<void> _biometric() async {
    if (_busy) return;
    _busy = true;
    await ref.read(lockProvider.notifier).unlockWithBiometrics();
    _busy = false;
  }

  void _digit(String d) {
    if (_waitLeft() != null) return;
    if (_pin.length >= LockService.pinLength) return;
    setState(() {
      _pin += d;
      _message = null;
    });
    if (_pin.length == LockService.pinLength) _submit();
  }

  void _back() {
    if (_pin.isEmpty) return;
    setState(() => _pin = _pin.substring(0, _pin.length - 1));
  }

  void _submit() {
    final result = ref.read(lockProvider.notifier).verifyPin(_pin);
    if (result == PinResult.ok) return; // the gate removes this screen
    if (!reduceMotion(context)) _shake.forward(from: 0);
    buzz();
    setState(() {
      _pin = '';
      _message = result == PinResult.waiting ? null : 'Wrong PIN. Try again.';
    });
  }

  bool _dialogOpen = false; // ignore: prefer_final_fields

  /// Keys are read straight from the keyboard instead of through focus, so
  /// typing the PIN works the moment the screen shows, wherever focus was.
  bool _onHardwareKey(KeyEvent event) {
    if (_dialogOpen || event is KeyUpEvent || !mounted) return false;
    if (!ref.read(lockProvider).locked) return false;
    final key = event.logicalKey;
    final digit = _digitOf(key);
    if (digit != null) {
      if (event is KeyDownEvent) _digit(digit);
      return true;
    }
    if (key == LogicalKeyboardKey.backspace) {
      _back();
      return true;
    }
    if (key == LogicalKeyboardKey.escape) {
      setState(() => _pin = '');
      return true;
    }
    return false;
  }

  static String? _digitOf(LogicalKeyboardKey key) {
    const row = [
      LogicalKeyboardKey.digit0,
      LogicalKeyboardKey.digit1,
      LogicalKeyboardKey.digit2,
      LogicalKeyboardKey.digit3,
      LogicalKeyboardKey.digit4,
      LogicalKeyboardKey.digit5,
      LogicalKeyboardKey.digit6,
      LogicalKeyboardKey.digit7,
      LogicalKeyboardKey.digit8,
      LogicalKeyboardKey.digit9,
    ];
    const pad = [
      LogicalKeyboardKey.numpad0,
      LogicalKeyboardKey.numpad1,
      LogicalKeyboardKey.numpad2,
      LogicalKeyboardKey.numpad3,
      LogicalKeyboardKey.numpad4,
      LogicalKeyboardKey.numpad5,
      LogicalKeyboardKey.numpad6,
      LogicalKeyboardKey.numpad7,
      LogicalKeyboardKey.numpad8,
      LogicalKeyboardKey.numpad9,
    ];
    final i = row.indexOf(key);
    if (i >= 0) return '$i';
    final j = pad.indexOf(key);
    return j >= 0 ? '$j' : null;
  }

  void _look(Offset position, Size size) {
    final c = Offset(size.width / 2, size.height * 0.3);
    _pointer.value = Offset(
      ((position.dx - c.dx) / (size.width / 2)).clamp(-1.0, 1.0),
      ((position.dy - c.dy) / (size.height / 2)).clamp(-1.0, 1.0),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final state = ref.watch(lockProvider);
    final wait = _waitLeft();
    final size = MediaQuery.sizeOf(context);
    final wide = size.width >= 700;
    final tileSize = wide ? 150.0 : 116.0;
    final keySize = wide ? 72.0 : 70.0;

    final subtitle = wait != null
        ? 'Too many tries. Wait $wait s.'
        : _message ?? 'Enter your PIN';

    final content = SizedBox(
      width: 330,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          LockMedallion(
            size: tileSize,
            pointer: _pointer,
            open: !state.locked,
          ).reveal(context, 0),
          const SizedBox(height: 4),
          Text('Home', style: context.text.headlineMedium).reveal(context, 1),
          const SizedBox(height: 6),
          AnimatedSwitcher(
            duration: Motion.base,
            child: Text(
              subtitle,
              key: ValueKey(subtitle),
              style: context.text.bodyMedium!.copyWith(
                color: _message != null || wait != null ? p.warnInk : p.muted,
              ),
            ),
          ),
          const SizedBox(height: 22),
          AnimatedBuilder(
            animation: _shake,
            builder: (context, child) => Transform.translate(
              offset: Offset(
                math.sin(_shake.value * math.pi * 6) * 12 * (1 - _shake.value),
                0,
              ),
              child: child,
            ),
            child: _Beads(filled: _pin.length),
          ),
          const SizedBox(height: 26),
          _Keypad(
            keySize: keySize,
            onDigit: _digit,
            onBack: _back,
            onBiometric: state.biometrics ? _biometric : null,
          ),
          const SizedBox(height: 10),
          TextButton(
            onPressed: () => _forgot(context),
            child: const Text('Forgot PIN?'),
          ),
        ],
      ),
    );

    return PopScope(
      canPop: false,
      child: Listener(
        onPointerHover: (e) => _look(e.localPosition, size),
        onPointerMove: (e) => _look(e.localPosition, size),
        onPointerUp: (_) => _pointer.value = Offset.zero,
        child: Material(
          color: p.ground,
          child: Stack(
            fit: StackFit.expand,
            children: [
              const LockBackdrop(),
              SafeArea(
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: content,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _forgot(BuildContext context) async {
    _dialogOpen = true;
    await showGlassDialog<void>(context, builder: (_) => const _ForgotDialog());
    _dialogOpen = false;
  }
}

/// The PIN as four glass beads that light up one by one.
class _Beads extends StatelessWidget {
  const _Beads({required this.filled});
  final int filled;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < LockService.pinLength; i++)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 9),
            // The pop is a separate scale: a springy curve on the decoration
            // would push the shadow blur below zero (which throws).
            child: AnimatedScale(
              scale: i < filled ? 1.0 : 0.82,
              duration: Motion.fast,
              curve: Curves.easeOutBack,
              child: AnimatedContainer(
                duration: Motion.fast,
                curve: Curves.easeOutCubic,
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: i < filled
                      ? LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            Color.lerp(p.accent, Colors.white, 0.35)!,
                            p.accent,
                          ],
                        )
                      : null,
                  color: i < filled
                      ? null
                      : (p.isDark
                            ? Colors.white.withValues(alpha: 0.06)
                            : Colors.black.withValues(alpha: 0.06)),
                  border: Border.all(
                    color: i < filled
                        ? Colors.white.withValues(alpha: 0.5)
                        : p.line,
                  ),
                  boxShadow: i < filled
                      ? [
                          BoxShadow(
                            color: p.accent.withValues(alpha: 0.65),
                            blurRadius: 14,
                            spreadRadius: -1,
                          ),
                        ]
                      : null,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _Keypad extends StatelessWidget {
  const _Keypad({
    required this.keySize,
    required this.onDigit,
    required this.onBack,
    required this.onBiometric,
  });
  final double keySize;
  final void Function(String) onDigit;
  final VoidCallback onBack;
  final VoidCallback? onBiometric;

  @override
  Widget build(BuildContext context) {
    Widget row(List<Widget> keys) => Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: keys,
      ),
    );
    Widget d(String n) =>
        _Key(size: keySize, label: n, onTap: () => onDigit(n));
    Widget gap() => SizedBox(width: keySize, height: keySize);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        row([d('1'), d('2'), d('3')]),
        row([d('4'), d('5'), d('6')]),
        row([d('7'), d('8'), d('9')]),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            onBiometric == null
                ? gap()
                : _Key(
                    size: keySize,
                    icon: LucideIcons.fingerprintPattern,
                    accent: true,
                    onTap: onBiometric,
                  ),
            d('0'),
            _Key(size: keySize, icon: LucideIcons.delete, onTap: onBack),
          ],
        ),
      ],
    );
  }
}

/// A raised round key. It stands on a darker edge and sinks when pressed.
class _Key extends ConsumerWidget {
  const _Key({
    required this.size,
    this.label,
    this.icon,
    this.accent = false,
    required this.onTap,
  });
  final double size;
  final String? label;
  final IconData? icon;
  final bool accent;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final depth = size * 0.075;
    final edge = p.isDark ? const Color(0xFF050B09) : const Color(0xFFB9CBC4);
    final top = p.isDark ? const Color(0xFF2A3F38) : Colors.white;
    final bottom = p.isDark ? const Color(0xFF16231F) : const Color(0xFFE9F0ED);
    return PressBuilder(
      onTap: onTap == null
          ? null
          : () {
              tapFeedback(ref);
              onTap!();
            },
      builder: (context, down) => SizedBox(
        width: size,
        height: size + depth,
        child: Stack(
          children: [
            // The edge the key stands on.
            Positioned(
              left: 0,
              right: 0,
              top: depth,
              height: size,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: edge,
                  boxShadow: [
                    BoxShadow(
                      color: p.shadow.withValues(alpha: p.isDark ? 0.6 : 0.22),
                      blurRadius: size * 0.28,
                      offset: Offset(0, size * 0.14),
                      spreadRadius: -size * 0.08,
                    ),
                  ],
                ),
              ),
            ),
            AnimatedPositioned(
              duration: const Duration(milliseconds: 70),
              left: 0,
              right: 0,
              top: down ? depth * 0.85 : 0,
              height: size,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: accent && down
                        ? [p.accent, p.accent]
                        : [top, bottom],
                  ),
                  border: Border.all(
                    color: Colors.white.withValues(
                      alpha: p.isDark ? 0.14 : 0.9,
                    ),
                  ),
                ),
                child: Center(
                  child: label != null
                      ? Text(
                          label!,
                          style: context.text.headlineSmall!.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        )
                      : Icon(
                          icon,
                          size: size * 0.34,
                          color: accent ? p.accent : p.muted,
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Forgot PIN?": the recovery password lets you choose a new PIN.
class _ForgotDialog extends ConsumerStatefulWidget {
  const _ForgotDialog();

  @override
  ConsumerState<_ForgotDialog> createState() => _ForgotDialogState();
}

class _ForgotDialogState extends ConsumerState<_ForgotDialog> {
  final _recovery = TextEditingController();
  final _pin = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _recovery.dispose();
    _pin.dispose();
    super.dispose();
  }

  void _reset() {
    final ok = ref
        .read(lockProvider.notifier)
        .resetPin(_recovery.text, _pin.text);
    if (ok) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        _error = _pin.text.length != LockService.pinLength
            ? 'The new PIN is ${LockService.pinLength} digits.'
            : 'That recovery password is not right.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AlertDialog(
      title: const Text('Reset your PIN'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _recovery,
            obscureText: true,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Recovery password'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _pin,
            obscureText: true,
            keyboardType: TextInputType.number,
            maxLength: LockService.pinLength,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            onSubmitted: (_) => _reset(),
            decoration: const InputDecoration(
              labelText: 'New PIN',
              counterText: '',
            ),
          ),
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
          onPressed: _reset,
          child: const Text('Reset PIN'),
        ),
      ],
    );
  }
}
