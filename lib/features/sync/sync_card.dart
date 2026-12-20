import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/tokens.dart';
import '../../core/ui.dart';
import '../../core/widgets.dart';
import '../../data/sync/sync_server.dart';
import '../../state/providers.dart' show nowProvider;
import '../../state/sync_service.dart';

/// The Sync card in More: connect to the home server, see when the last sync
/// happened, sync now, sign out.
class SyncCard extends ConsumerWidget {
  const SyncCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final s = ref.watch(syncProvider);
    final now = ref.watch(nowProvider);

    final (String note, bool problem) = !s.signedIn
        ? ('Not connected. Keeps your devices in step.', false)
        : s.error != null
        ? (s.error!, true)
        : s.needsChoice
        ? ('Connected. Choose how to start.', true)
        : s.syncing
        ? ('Syncing...', false)
        : s.lastSyncAt == null
        ? ('Signed in as ${s.email}', false)
        : ('Synced ${_ago(now, s.lastSyncAt!)}', false);

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CategoryBadge(icon: LucideIcons.refreshCw, color: p.accent),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Sync', style: context.text.titleSmall),
                    Text(
                      note,
                      style: context.text.bodySmall!.copyWith(
                        color: problem ? p.warnInk : null,
                      ),
                    ),
                    if (s.signedIn && (s.error != null || s.needsChoice))
                      Text(s.email, style: context.text.bodySmall),
                  ],
                ),
              ),
              if (s.syncing)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              if (!s.signedIn || s.signInAgain)
                FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(96, 44),
                  ),
                  onPressed: () => showSyncSignIn(context, ref),
                  child: Text(s.signedIn ? 'Sign in again' : 'Connect'),
                )
              else if (s.needsChoice)
                FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(96, 44),
                  ),
                  onPressed: () => chooseFirstSync(context, ref),
                  child: const Text('Choose'),
                )
              else
                TextButton.icon(
                  onPressed: s.syncing
                      ? null
                      : () => ref.read(syncProvider.notifier).syncNow(),
                  icon: const Icon(LucideIcons.refreshCw, size: 16),
                  label: const Text('Sync now'),
                ),
              if (s.signedIn)
                TextButton(
                  onPressed: () => _signOut(context, ref),
                  child: const Text('Sign out'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    final ok = await confirmDialog(
      context,
      title: 'Sign out of sync?',
      message:
          'This device keeps all its data and stops syncing. Nothing is '
          'deleted here or on the server.',
      confirmLabel: 'Sign out',
    );
    if (ok) ref.read(syncProvider.notifier).signOut();
  }
}

String _ago(DateTime now, DateTime then) {
  final d = now.difference(then);
  if (d.inSeconds < 45) return 'just now';
  if (d.inMinutes < 60) {
    return d.inMinutes <= 1 ? 'a minute ago' : '${d.inMinutes} minutes ago';
  }
  if (d.inHours < 24) {
    return d.inHours == 1 ? 'an hour ago' : '${d.inHours} hours ago';
  }
  return d.inDays == 1 ? 'yesterday' : '${d.inDays} days ago';
}

/// Asks how a new device should start when the server already has data.
Future<void> chooseFirstSync(BuildContext context, WidgetRef ref) async {
  final choice = await showGlassDialog<bool>(
    context,
    builder: (ctx) => AlertDialog(
      title: const Text('The server already has data'),
      content: const Text(
        'Use the server\'s copy: this device is replaced by what is on the '
        'server. Choose this on a new device or one with sample data.\n\n'
        'Merge: keep this device\'s data and combine it with the server\'s. '
        'Where both changed, the newer edit wins.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('Not now'),
        ),
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Merge'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('Use server copy'),
        ),
      ],
    ),
  );
  if (choice == null) return;
  await ref.read(syncProvider.notifier).firstSync(useServerCopy: choice);
}

Future<void> showSyncSignIn(BuildContext context, WidgetRef ref) async {
  final ask = await showFormSheet<bool>(
    context,
    builder: (_) => const _SignInForm(),
  );
  if (ask == true && context.mounted) await chooseFirstSync(context, ref);
}

class _SignInForm extends ConsumerStatefulWidget {
  const _SignInForm();

  @override
  ConsumerState<_SignInForm> createState() => _SignInState();
}

class _SignInState extends ConsumerState<_SignInForm> {
  late final _url = TextEditingController(text: ref.read(syncProvider).url);
  late final _email = TextEditingController(text: ref.read(syncProvider).email);
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_url, _email, _password]) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _ready =>
      _url.text.trim().isNotEmpty &&
      _email.text.trim().isNotEmpty &&
      _password.text.isNotEmpty;

  Future<void> _connect() async {
    if (!_ready || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final ask = await ref
          .read(syncProvider.notifier)
          .signIn(url: _url.text, email: _email.text, password: _password.text);
      if (!mounted) return;
      Navigator.of(context).pop(ask);
    } on SyncException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Connect to sync', style: context.text.titleLarge),
        const SizedBox(height: 4),
        Text(
          'Use the address and the login of your home server.',
          style: context.text.bodySmall,
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _url,
          keyboardType: TextInputType.url,
          autocorrect: false,
          onChanged: (_) => setState(() => _error = null),
          decoration: const InputDecoration(
            labelText: 'Server address',
            hintText: '100.x.x.x:8090',
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          autocorrect: false,
          onChanged: (_) => setState(() => _error = null),
          decoration: const InputDecoration(labelText: 'Email'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _password,
          obscureText: true,
          autocorrect: false,
          onChanged: (_) => setState(() => _error = null),
          onSubmitted: (_) => _connect(),
          decoration: const InputDecoration(labelText: 'Password'),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(
            _error!,
            style: context.text.bodySmall!.copyWith(color: p.warnInk),
          ),
        ],
        const SizedBox(height: 20),
        FilledButton(
          onPressed: _ready && !_busy ? _connect : null,
          child: Text(_busy ? 'Connecting...' : 'Connect'),
        ),
      ],
    );
  }
}
