import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'auth_pages.dart';
import 'auth_state.dart';
import 'dashboard_page.dart';

final routerProvider = Provider<GoRouter>((ref) {
  // Notifie GoRouter à chaque changement d'état
  final refresh = ValueNotifier<int>(0);
  ref.listen<AuthStatus>(authProvider, (_, __) => refresh.value++);
  ref.onDispose(refresh.dispose);

  return GoRouter(
    initialLocation: '/login',
    refreshListenable: refresh,
    redirect: (context, state) {
      final auth = ref.read(authProvider);
      final loc = state.matchedLocation;

      switch (auth) {
        case AuthStatus.loggedOut:
          return loc == '/login' ? null : '/login';
        case AuthStatus.pendingPin:
          return loc == '/2fa' ? null : '/2fa';
        case AuthStatus.authenticated:
          return (loc == '/login' || loc == '/2fa') ? '/home' : null;
      }
    },
    routes: [
      GoRoute(path: '/login', builder: (_, __) => const LoginPage()),
      GoRoute(path: '/2fa', builder: (_, __) => const PinPage()),
      GoRoute(path: '/home', builder: (_, __) => const DashboardPage()),
    ],
  );
});