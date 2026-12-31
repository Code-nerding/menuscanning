import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'core/app_exception.dart';
import 'features/account/account_page.dart';
import 'features/account/auth_page.dart';
import 'features/account/new_password_page.dart';
import 'features/account/notifications_page.dart';
import 'features/console/console_home_page.dart';
import 'features/console/restaurant_shell.dart';
import 'features/diner/cart_page.dart';
import 'features/diner/home_page.dart';
import 'features/diner/menu_page.dart';
import 'features/diner/order_page.dart';
import 'features/diner/orders_page.dart';
import 'features/diner/scan_page.dart';
import 'features/diner/table_page.dart';
import 'state/session.dart';
import 'widgets/async_view.dart';
import 'widgets/diner_shell.dart';

GoRouter buildRouter(Session session, {String? initialLocation}) => GoRouter(
  initialLocation: initialLocation,
  refreshListenable: session,
  redirect: (context, state) {
    final path = state.uri.path;
    if (session.isRecoveringPassword && path != '/new-password') {
      return '/new-password';
    }
    if (!session.isRecoveringPassword && path == '/new-password') {
      return '/account';
    }
    if (path.startsWith('/console') && !session.hasAccount) {
      return Uri(path: '/auth', queryParameters: {'next': path}).toString();
    }
    if (path == '/auth' && session.hasAccount) {
      return safeNext(state.uri.queryParameters['next']);
    }
    return null;
  },
  errorBuilder: (context, state) => Scaffold(
    body: ErrorView(
      error: AppException.notFound,
      onRetry: () => context.go('/'),
    ),
  ),
  routes: [
    StatefulShellRoute.indexedStack(
      builder: (_, _, shell) => DinerShell(shell: shell),
      branches: [
        StatefulShellBranch(
          routes: [GoRoute(path: '/', builder: (_, _) => const HomePage())],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(path: '/orders', builder: (_, _) => const OrdersPage()),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(path: '/account', builder: (_, _) => const AccountPage()),
          ],
        ),
      ],
    ),
    GoRoute(path: '/scan', builder: (_, _) => const ScanPage()),
    GoRoute(
      path: '/t/:token',
      builder: (_, state) => TablePage(token: state.pathParameters['token']!),
    ),
    GoRoute(
      path: '/r/:slug',
      builder: (_, state) => MenuPage(slug: state.pathParameters['slug']!),
    ),
    GoRoute(path: '/cart', builder: (_, _) => const CartPage()),
    GoRoute(
      path: '/orders/:id',
      builder: (_, state) => OrderPage(orderId: state.pathParameters['id']!),
    ),
    GoRoute(
      path: '/notifications',
      builder: (_, _) => const NotificationsPage(),
    ),
    GoRoute(path: '/auth', builder: (_, _) => const AuthPage()),
    GoRoute(path: '/new-password', builder: (_, _) => const NewPasswordPage()),
    GoRoute(path: '/console', builder: (_, _) => const ConsoleHomePage()),
    GoRoute(
      path: '/console/:id',
      redirect: (_, state) => state.uri.pathSegments.length == 2
          ? '${state.uri.path}/orders'
          : null,
      routes: [
        GoRoute(
          path: ':section',
          pageBuilder: (_, state) => NoTransitionPage(
            child: RestaurantShell(
              restaurantId: state.pathParameters['id']!,
              section: state.pathParameters['section']!,
            ),
          ),
        ),
      ],
    ),
  ],
);

/// Where to go after signing in. Only in-app paths are honoured, so a crafted
/// link cannot send someone elsewhere.
String safeNext(String? next) =>
    next != null && next.startsWith('/') && !next.startsWith('//')
    ? next
    : '/account';
