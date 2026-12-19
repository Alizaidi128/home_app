import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/bills/bills_screen.dart';
import '../features/expenses/add_expense_screen.dart';
import '../features/expenses/expenses_screen.dart';
import '../features/groceries/groceries_screen.dart';
import '../features/groceries/rates_screen.dart';
import '../features/home/home_screen.dart';
import '../features/more/more_screen.dart';
import '../features/savings/savings_screen.dart';
import 'shell.dart';
import 'tokens.dart';

CustomTransitionPage<void> _fade(GoRouterState s, Widget child) {
  return CustomTransitionPage<void>(
    key: s.pageKey,
    child: child,
    transitionDuration: Motion.base,
    reverseTransitionDuration: Motion.fast,
    transitionsBuilder: (context, anim, secondary, child) {
      final curved = CurvedAnimation(parent: anim, curve: Curves.easeOut);
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween(
            begin: const Offset(0, 0.012),
            end: Offset.zero,
          ).animate(CurvedAnimation(parent: anim, curve: Motion.curve)),
          child: child,
        ),
      );
    },
  );
}

CustomTransitionPage<void> _slideUp(GoRouterState s, Widget child) {
  return CustomTransitionPage<void>(
    key: s.pageKey,
    child: child,
    transitionDuration: Motion.slow,
    reverseTransitionDuration: Motion.base,
    transitionsBuilder: (context, anim, secondary, child) {
      final curved = CurvedAnimation(parent: anim, curve: Motion.curve);
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween(
            begin: const Offset(0, 0.06),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      );
    },
  );
}

/// One router per running app (and per test), disposed with its scope.
final routerProvider = Provider<GoRouter>((ref) {
  final router = _buildRouter();
  ref.onDispose(router.dispose);
  return router;
});

GoRouter _buildRouter() => GoRouter(
  initialLocation: '/home',
  routes: [
    ShellRoute(
      builder: (context, state, child) =>
          AppShell(location: state.uri.path, child: child),
      routes: [
        GoRoute(
          path: '/home',
          pageBuilder: (c, s) => _fade(s, const HomeScreen()),
        ),
        GoRoute(
          path: '/expenses',
          pageBuilder: (c, s) => _fade(s, const ExpensesScreen()),
        ),
        GoRoute(
          path: '/bills',
          pageBuilder: (c, s) => _fade(s, const BillsScreen()),
        ),
        GoRoute(
          path: '/groceries',
          pageBuilder: (c, s) => _fade(s, const GroceriesScreen()),
        ),
        GoRoute(
          path: '/groceries/rates',
          pageBuilder: (c, s) => _fade(s, const RatesScreen()),
        ),
        GoRoute(
          path: '/more',
          pageBuilder: (c, s) => _fade(s, const MoreScreen()),
        ),
        GoRoute(
          path: '/more/savings',
          pageBuilder: (c, s) => _fade(s, const SavingsScreen()),
        ),
      ],
    ),
    GoRoute(
      path: '/add',
      pageBuilder: (c, s) => _slideUp(s, const AddExpenseScreen()),
    ),
    GoRoute(
      path: '/expense/:id',
      pageBuilder: (c, s) => _slideUp(
        s,
        AddExpenseScreen(expenseId: int.parse(s.pathParameters['id']!)),
      ),
    ),
  ],
);
