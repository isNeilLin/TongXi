import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:tong_xi/features/auth/application/auth_state_provider.dart';
import 'package:tong_xi/features/auth/presentation/login_page.dart';
import 'package:tong_xi/features/auth/presentation/otp_verify_page.dart';
import 'package:tong_xi/features/host/presentation/host_follow_list_page.dart';
import 'package:tong_xi/features/host/presentation/host_profile_page.dart';
import 'package:tong_xi/features/messages/presentation/messages_page.dart';
import 'package:tong_xi/features/profile/presentation/my_profile_page.dart';
import 'package:tong_xi/features/profile/presentation/profile_edit_page.dart';
import 'package:tong_xi/features/profile/presentation/profile_onboarding_page.dart';
import 'package:tong_xi/features/replay/presentation/replay_upload_page.dart';
import 'package:tong_xi/features/session/presentation/category_browse_page.dart';
import 'package:tong_xi/features/session/presentation/discover_page.dart';
import 'package:tong_xi/features/session/presentation/publish_session_page.dart';
import 'package:tong_xi/features/session/presentation/search_page.dart';
import 'package:tong_xi/features/session/presentation/session_detail_page.dart';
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
  static String session(String id) => '/session/$id';
  static String sessionReplayUpload(String id) => '/session/$id/replay/upload';
  static String category(String name) =>
      '/category/${Uri.encodeComponent(name)}';
  static String publishEdit(String id) => '/publish/$id';
  static String host(String id) => '/host/$id';
}

final appRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: AppRoutes.discover,
    refreshListenable: _AuthNotifier(ref),
    redirect: (context, state) {
      final signedIn = ref.read(isSignedInProvider);
      final loc = state.matchedLocation;
      final onAuthPage =
          loc == AppRoutes.login || loc == AppRoutes.loginVerify;

      // Unauthenticated users land on /login by default.
      if (!signedIn && !onAuthPage) return AppRoutes.login;
      // Already-signed-in users should not see the auth pages.
      if (signedIn && onAuthPage) return AppRoutes.discover;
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
      GoRoute(
        path: '/session/:id',
        builder: (_, s) =>
            SessionDetailPage(sessionId: s.pathParameters['id']!),
        routes: [
          GoRoute(
            path: 'replay/upload',
            builder: (_, s) =>
                ReplayUploadPage(sessionId: s.pathParameters['id']!),
          ),
        ],
      ),
      GoRoute(
        path: '/category/:name',
        // go_router 已经把 path params 自动 decode 过一次，这里再 decode 会把 UTF-8 字节对再次拆开导致 Illegal percent encoding
        builder: (_, s) =>
            CategoryBrowsePage(category: s.pathParameters['name']!),
      ),
      GoRoute(
        path: '/publish/:id',
        builder: (_, s) =>
            PublishSessionPage(editSessionId: s.pathParameters['id']),
      ),
      GoRoute(
        path: '/host/:id',
        builder: (_, s) =>
            HostProfilePage(hostId: s.pathParameters['id']!),
        routes: [
          GoRoute(
            path: 'followers',
            builder: (_, s) => HostFollowListPage(
              userId: s.pathParameters['id']!,
              mode: FollowListMode.followers,
            ),
          ),
          GoRoute(
            path: 'following',
            builder: (_, s) => HostFollowListPage(
              userId: s.pathParameters['id']!,
              mode: FollowListMode.following,
            ),
          ),
        ],
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navShell) {
          return ShellScaffold(
            currentIndex: navShell.currentIndex,
            onTap: (i) => navShell.goBranch(i,
                initialLocation: i == navShell.currentIndex),
            child: navShell,
          );
        },
        branches: [
          StatefulShellBranch(routes: [
            GoRoute(
                path: AppRoutes.discover,
                builder: (_, __) => const DiscoverPage()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
                path: AppRoutes.search,
                builder: (_, __) => const SearchPage()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
                path: AppRoutes.publish,
                builder: (_, __) => const PublishSessionPage()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
                path: AppRoutes.messages,
                builder: (_, __) => const MessagesPage()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
                path: AppRoutes.me,
                builder: (_, __) => const MyProfilePage()),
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
