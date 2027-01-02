import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/widgets/ui.dart';
import '../theme/fleet_theme.dart';
import '../../features/auth/presentation/auth_controller.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/auth/presentation/welcome_screen.dart';
import '../../features/dashboard/role_shell.dart';
import '../../features/dashboard/role_page.dart';
import '../../features/profile/profile_screen.dart';
import 'role_routes.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final auth = ref.watch(authControllerProvider);
  final router = GoRouter(
    refreshListenable: auth,
    redirect: (_, state) => routeRedirect(
      uri: state.uri,
      restoring: auth.restoring,
      profile: auth.profile,
    ),
    routes: [
      GoRoute(path: '/', builder: (_, _) => const SizedBox.shrink()),
      GoRoute(
        path: '/memuat',
        builder: (_, _) => const Scaffold(body: Center(child: BusyIndicator())),
      ),
      GoRoute(
        path: '/selamat-datang',
        builder: (_, _) => const WelcomeScreen(),
      ),
      GoRoute(
        path: '/masuk',
        pageBuilder: (_, state) => CustomTransitionPage<void>(
          key: state.pageKey,
          transitionDuration: const Duration(milliseconds: 280),
          child: LoginScreen(auth: auth),
          transitionsBuilder: (_, animation, _, child) {
            final curved = CurvedAnimation(
              parent: animation,
              curve: Curves.easeOutCubic,
            );
            return FadeTransition(
              opacity: curved,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0.06, 0),
                  end: Offset.zero,
                ).animate(curved),
                child: child,
              ),
            );
          },
        ),
      ),
      GoRoute(
        path: '/profil',
        builder: (_, _) => ProfileScreen(auth: auth),
      ),
      for (final entry in secondaryRoleTabs.entries)
        for (final tab in entry.value)
          GoRoute(
            path: rolePath(entry.key, tab.segment),
            builder: (context, _) => Scaffold(
              backgroundColor: FleetColors.background,
              appBar: AppBar(
                backgroundColor: FleetColors.background,
                title: const Brand(height: 24),
                leading: BackButton(
                  onPressed: () {
                    if (context.canPop()) {
                      context.pop();
                    } else {
                      context.go(rolePath(entry.key, 'beranda'));
                    }
                  },
                ),
              ),
              body: SafeArea(
                top: false,
                child: RolePage(role: entry.key, tab: tab),
              ),
            ),
          ),
      for (final entry in roleTabs.entries)
        StatefulShellRoute.indexedStack(
          builder: (_, _, shell) => RoleShell(role: entry.key, shell: shell),
          branches: [
            for (final tab in entry.value)
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: rolePath(entry.key, tab.segment),
                    builder: (_, state) => RolePage(
                      role: entry.key,
                      tab: tab,
                      allocationId: state.uri.queryParameters['alokasi'],
                    ),
                  ),
                ],
              ),
          ],
        ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});
