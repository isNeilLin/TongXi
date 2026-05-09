import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:tong_xi/features/auth/application/auth_state_provider.dart';
import 'package:tong_xi/features/auth/presentation/login_page.dart';
import 'package:tong_xi/features/auth/presentation/otp_verify_page.dart';
import 'package:tong_xi/features/profile/presentation/my_profile_page.dart';
import 'package:tong_xi/features/profile/presentation/profile_edit_page.dart';
import 'package:tong_xi/features/profile/presentation/profile_onboarding_page.dart';
import 'package:tong_xi/features/shell/placeholder_screen.dart';
import 'package:tong_xi/features/shell/shell_scaffold.dart';

class AppRoutes {
  const AppRoutes._();
  static const discover = '/discover';
  static const search = '/search';
  static const publish = '/publish';
  static const messages = '/messages';
  static const me = '/me';
  static const login = '/login';
  static const loginVerify = '/login/verify';
  static const onboarding = '/onboarding';
  static const meEdit = '/me/edit';
}

final appRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: AppRoutes.discover,
    refreshListenable: _AuthNotifier(ref),
    redirect: (context, state) {
      final signedIn = ref.read(isSignedInProvider);
      final goingToAuthPage = state.matchedLocation == AppRoutes.login ||
          state.matchedLocation == AppRoutes.loginVerify;

      // Unauthenticated users land on /login by default.
      if (!signedIn && !goingToAuthPage) return AppRoutes.login;
      // Already-signed-in users should not see the auth pages.
      if (signedIn && goingToAuthPage) return AppRoutes.discover;
      return null;
    },
    routes: [
      GoRoute(
        path: AppRoutes.login,
        builder: (_, __) => const LoginPage(),
        routes: [
          GoRoute(
            path: 'verify',
            builder: (_, state) =>
                OtpVerifyPage(phone: state.extra as String),
          ),
        ],
      ),
      GoRoute(
        path: AppRoutes.onboarding,
        builder: (_, __) => const ProfileOnboardingPage(),
      ),
      GoRoute(
        path: AppRoutes.meEdit,
        builder: (_, __) => const ProfileEditPage(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navShell) {
          return ShellScaffold(
            currentIndex: navShell.currentIndex,
            onTap: (i) => navShell.goBranch(i, initialLocation: i == navShell.currentIndex),
            child: navShell,
          );
        },
        branches: [
          StatefulShellBranch(routes: [
            GoRoute(path: AppRoutes.discover, builder: (_, __) => const PlaceholderScreen(title: '发现')),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: AppRoutes.search, builder: (_, __) => const PlaceholderScreen(title: '搜索')),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: AppRoutes.publish, builder: (_, __) => const PlaceholderScreen(title: '发布')),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: AppRoutes.messages, builder: (_, __) => const PlaceholderScreen(title: '消息（敬请期待）')),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: AppRoutes.me, builder: (_, __) => const MyProfilePage()),
          ]),
        ],
      ),
    ],
  );
});

/// 把 Riverpod 的 auth 状态变化桥接为 go_router 的 Listenable
class _AuthNotifier extends ChangeNotifier {
  _AuthNotifier(this._ref) {
    _sub = _ref.listen(isSignedInProvider, (_, __) => notifyListeners());
  }

  final Ref _ref;
  late final ProviderSubscription<bool> _sub;

  @override
  void dispose() {
    _sub.close();
    super.dispose();
  }
}
