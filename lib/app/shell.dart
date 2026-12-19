import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/widgets.dart';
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

/// Wide windows get a sidebar, phones get a bottom bar.
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.location, required this.child});
  final String location;
  final Widget child;

  static const double wideBreakpoint = 840;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final wide = MediaQuery.sizeOf(context).width >= wideBreakpoint;

    if (wide) {
      return Scaffold(
        backgroundColor: p.ground,
        body: Row(
          children: [
            _Sidebar(location: location),
            Expanded(child: child),
          ],
        ),
      );
    }
    return Scaffold(
      backgroundColor: p.ground,
      body: child,
      bottomNavigationBar: _BottomNav(location: location),
    );
  }
}

// ---------------------------------------------------------------- sidebar

class _Sidebar extends StatelessWidget {
  const _Sidebar({required this.location});
  final String location;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      width: 248,
      decoration: BoxDecoration(
        color: p.surface,
        border: Border(right: BorderSide(color: p.line)),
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
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: p.accent,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(LucideIcons.house, size: 20, color: p.surface),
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
            ),
            child: Row(
              children: [
                Icon(widget.dest.icon, size: 20, color: fg),
                const SizedBox(width: 12),
                Text(
                  widget.dest.label,
                  style: context.text.labelLarge!.copyWith(
                    color: widget.selected ? p.accent : p.ink,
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

class _BottomNav extends StatelessWidget {
  const _BottomNav({required this.location});
  final String location;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    // Phones show four tabs and a raised + button. "More" is reached from Home.
    final tabs = [
      destinations[0],
      destinations[1],
      destinations[2],
      destinations[3],
    ];
    Widget tab(Dest d) => Expanded(
      child: _TabItem(
        dest: d,
        selected: location.startsWith(d.path),
        onTap: () => context.go(d.path),
      ),
    );

    return Container(
      decoration: BoxDecoration(
        color: p.surface,
        border: Border(top: BorderSide(color: p.line)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 66,
          child: Row(
            children: [
              tab(tabs[0]),
              tab(tabs[1]),
              Expanded(
                child: Center(
                  child: Transform.translate(
                    offset: const Offset(0, -14),
                    child: Pressable(
                      onTap: () => context.push('/add'),
                      child: Container(
                        width: 58,
                        height: 58,
                        decoration: BoxDecoration(
                          color: p.accent,
                          shape: BoxShape.circle,
                          border: Border.all(color: p.ground, width: 4),
                        ),
                        child: Icon(
                          LucideIcons.plus,
                          color: p.surface,
                          size: 26,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              tab(tabs[2]),
              tab(tabs[3]),
            ],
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
