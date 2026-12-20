import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/bills/bills_screen.dart';
import '../features/expenses/add_expense_screen.dart';
import '../features/expenses/expenses_screen.dart';
import '../features/groceries/groceries_screen.dart';
import '../features/groceries/rates_screen.dart';
import '../features/groceries/shopping_list_screen.dart';
import '../features/reports/report_setup_screen.dart';
import '../features/reports/report_kinds.dart';
import '../features/reports/report_view_screen.dart';
import '../features/reports/reports_screen.dart';
import '../data/reports/report_doc.dart';
import '../features/home/home_screen.dart';
import '../features/more/more_screen.dart';
import '../features/savings/savings_screen.dart';
import 'motion.dart';
import 'shell.dart';
import 'tokens.dart';

CustomTransitionPage<void> _fade(GoRouterState s, Widget child) {
  return CustomTransitionPage<void>(
    key: s.pageKey,
    child: child,
    transitionDuration: const Duration(milliseconds: 380),
    reverseTransitionDuration: const Duration(milliseconds: 260),
    transitionsBuilder: (context, anim, secondary, child) {
      if (reduceMotion(context)) return child;
      // The page arriving rises and settles from a touch smaller; the page
      // leaving drifts back and fades, so the change has depth.
      final inC = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
      final outC = CurvedAnimation(
        parent: secondary,
        curve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: Tween(begin: 1.0, end: 0.0).animate(outC),
        child: ScaleTransition(
          scale: Tween(begin: 1.0, end: 1.025).animate(outC),
          child: FadeTransition(
            opacity: CurvedAnimation(
              parent: anim,
              curve: const Interval(0, 0.7),
            ),
            child: SlideTransition(
              position: Tween(
                begin: const Offset(0, 0.03),
                end: Offset.zero,
              ).animate(inC),
              child: ScaleTransition(
                scale: Tween(begin: 0.965, end: 1.0).animate(inC),
                child: child,
              ),
            ),
          ),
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
          path: '/groceries/shopping',
          pageBuilder: (c, s) => _fade(s, const ShoppingListScreen()),
        ),
        GoRoute(
          path: '/more',
          pageBuilder: (c, s) => _fade(s, const MoreScreen()),
        ),
        GoRoute(
          path: '/more/savings',
          pageBuilder: (c, s) => _fade(s, const SavingsScreen()),
        ),
        GoRoute(
          path: '/more/reports',
          pageBuilder: (c, s) => _fade(s, const ReportsScreen()),
          routes: [
            GoRoute(
              path: 'view',
              pageBuilder: (c, s) => _fade(
                s,
                ReportViewScreen(
                  doc: s.extra is ReportDoc ? s.extra as ReportDoc : null,
                ),
              ),
            ),
            GoRoute(
              path: ':kind',
              pageBuilder: (c, s) {
                final k = ReportKind.byName(s.pathParameters['kind']);
                return _fade(
                  s,
                  k == null
                      ? const ReportsScreen()
                      : ReportSetupScreen(kind: k),
                );
              },
            ),
          ],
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
