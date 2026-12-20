import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/haptics.dart';
import '../core/widgets.dart';
import '../state/lock_service.dart';
import '../state/providers.dart';
import 'tokens.dart';

class Dest {
  const Dest(this.path, this.label, this.icon);
  final String path;
  final String label;
  final IconData icon;
}

const destinations = <Dest>[
  Dest('/home', 'Home', LucideIcons.house),
  Dest('/expenses', 'Spending', LucideIcons.wallet),
  Dest('/bills', 'Bills', LucideIcons.calendarDays),
  Dest('/groceries', 'Groceries', LucideIcons.shoppingCart),
  Dest('/more', 'More', LucideIcons.ellipsis),
];

/// Wide windows get a sidebar, phones get a floating glass tab bar.
class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.location, required this.child});
  final String location;
  final Widget child;

  static const double wideBreakpoint = 840;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final wide = MediaQuery.sizeOf(context).width >= wideBreakpoint;
    final page = Stack(
      children: [
        const Positioned.fill(child: AmbientBackdrop()),
        Positioned.fill(child: child),
      ],
    );

    if (wide) {
      return Scaffold(
        backgroundColor: p.ground,
        body: Row(
          children: [
            _Sidebar(location: location),
            Expanded(child: page),
          ],
        ),
      );
    }
    return Scaffold(
      backgroundColor: p.ground,
      extendBody: true,
      // The keyboard only ever belongs to a sheet or the Add screen above this
      // page; resizing the page behind it on every keyboard frame is wasted work.
      resizeToAvoidBottomInset: false,
      body: page,
      bottomNavigationBar: _BottomNav(
        location: location,
        blur: ref.watch(glassProvider),
      ),
    );
  }
}

/// Two faint colour glows behind every page, so the background is not flat.
/// Two faint colour glows behind a page, so the background is not flat.
class AmbientBackdrop extends StatelessWidget {
  const AmbientBackdrop({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return IgnorePointer(
      child: RepaintBoundary(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(1.0, -1.0),
              radius: 1.15,
              colors: [
                p.ambient.withValues(alpha: p.isDark ? 0.30 : 0.24),
                p.ambient.withValues(alpha: 0),
              ],
            ),
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(-1.0, 1.0),
                radius: 0.9,
                colors: [
                  p.amber.withValues(alpha: p.isDark ? 0.12 : 0.10),
                  p.amber.withValues(alpha: 0),
                ],
              ),
            ),
            child: const SizedBox.expand(),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- sidebar

class _Sidebar extends ConsumerWidget {
  const _Sidebar({required this.location});
  final String location;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lockOn = ref.watch(lockProvider.select((s) => s.enabled));
    final p = context.palette;
    return Container(
      width: 248,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color.lerp(p.surface, p.ambient, p.isDark ? 0.10 : 0.05)!,
            p.surface,
          ],
        ),
        border: Border(right: BorderSide(color: p.line)),
        boxShadow: [
          BoxShadow(
            color: p.shadow.withValues(alpha: p.isDark ? 0.35 : 0.05),
            blurRadius: 30,
            offset: const Offset(6, 0),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(16, 28, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [p.heroTop, p.heroBottom],
                    ),
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: Depth.glow(p.heroBottom, strength: 0.7),
                  ),
                  child: const Icon(
                    LucideIcons.house,
                    size: 20,
                    color: Color(0xFFFFFFFF),
                  ),
                ),
                const SizedBox(width: 12),
                Text('Home', style: context.text.titleLarge),
              ],
            ),
          ),
          const SizedBox(height: 28),
          for (final d in destinations)
            _SideItem(
              dest: d,
              selected: location.startsWith(d.path),
              onTap: () => context.go(d.path),
            ),
          const Spacer(),
          _SideItem(
            dest: Dest(
              '/more',
              lockOn ? 'Lock app' : 'Set up app lock',
              LucideIcons.lockKeyhole,
            ),
            selected: false,
            onTap: () => lockOn
                ? ref.read(lockProvider.notifier).lockNow()
                : context.go('/more'),
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: () => context.push('/add'),
            icon: const Icon(LucideIcons.plus, size: 18),
            label: const Text('Add expense'),
          ),
        ],
      ),
    );
  }
}

class _SideItem extends StatefulWidget {
  const _SideItem({
    required this.dest,
    required this.selected,
    required this.onTap,
  });
  final Dest dest;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_SideItem> createState() => _SideItemState();
}

class _SideItemState extends State<_SideItem> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final fg = widget.selected ? p.accent : p.muted;
    final bg = widget.selected
        ? p.accentSoft
        : _hover
        ? p.line.withValues(alpha: 0.55)
        : Colors.transparent;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: Motion.fast,
            curve: Curves.easeOut,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(Radii.input),
              border: Border.all(
                color: widget.selected
                    ? p.accent.withValues(alpha: 0.35)
                    : Colors.transparent,
              ),
              boxShadow: widget.selected
                  ? [
                      BoxShadow(
                        color: p.accent.withValues(alpha: 0.25),
                        blurRadius: 18,
                        spreadRadius: -4,
                        offset: const Offset(0, 6),
                      ),
                    ]
                  : null,
            ),
            child: Row(
              children: [
                Icon(widget.dest.icon, size: 20, color: fg),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    widget.dest.label,
                    style: context.text.labelLarge!.copyWith(
                      color: widget.selected ? p.accent : p.ink,
                    ),
                  ),
                ),
                AnimatedContainer(
                  duration: Motion.base,
                  curve: Motion.curve,
                  width: 4,
                  height: widget.selected ? 18 : 0,
                  decoration: BoxDecoration(
                    color: p.accent,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------- bottom nav

class _BottomNav extends ConsumerWidget {
  const _BottomNav({required this.location, required this.blur});
  final String location;
  final bool blur;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Phones show four tabs and a + button. "More" is reached from Home.
    Widget tab(Dest d) => Expanded(
      child: _TabItem(
        dest: d,
        selected: location.startsWith(d.path),
        onTap: () {
          tapFeedback(ref);
          context.go(d.path);
        },
      ),
    );

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
        child: GlassPanel(
          blur: blur,
          radius: 32,
          child: SizedBox(
            height: 70,
            child: Row(
              children: [
                tab(destinations[0]),
                tab(destinations[1]),
                Expanded(
                  child: Center(
                    child: CircleAction(
                      icon: LucideIcons.plus,
                      label: 'Add expense',
                      solid: true,
                      size: 54,
                      onTap: () {
                        tapFeedback(ref);
                        context.push('/add');
                      },
                    ),
                  ),
                ),
                tab(destinations[2]),
                tab(destinations[3]),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TabItem extends StatelessWidget {
  const _TabItem({
    required this.dest,
    required this.selected,
    required this.onTap,
  });
  final Dest dest;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final fg = selected ? p.accent : p.muted;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          AnimatedContainer(
            duration: Motion.base,
            curve: Motion.curve,
            width: selected ? 52 : 36,
            height: 30,
            decoration: BoxDecoration(
              color: selected ? p.accentSoft : Colors.transparent,
              borderRadius: BorderRadius.circular(15),
              boxShadow: selected
                  ? [
                      BoxShadow(
                        color: p.accent.withValues(alpha: 0.30),
                        blurRadius: 14,
                        spreadRadius: -3,
                        offset: const Offset(0, 4),
                      ),
                    ]
                  : null,
            ),
            child: Icon(dest.icon, size: 20, color: fg),
          ),
          const SizedBox(height: 3),
          Text(
            dest.label,
            style: context.text.labelSmall!.copyWith(
              color: fg,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
