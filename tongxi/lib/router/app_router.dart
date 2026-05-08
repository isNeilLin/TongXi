import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mighty_rabbit/features/shell/placeholder_screen.dart';
import 'package:mighty_rabbit/features/shell/shell_scaffold.dart';

class AppRoutes {
  const AppRoutes._();
  static const discover = '/discover';
  static const search = '/search';
  static const publish = '/publish';
  static const messages = '/messages';
  static const me = '/me';
}

final appRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: AppRoutes.discover,
    routes: [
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
            GoRoute(
              path: AppRoutes.discover,
              builder: (_, __) => const PlaceholderScreen(title: '发现'),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: AppRoutes.search,
              builder: (_, __) => const PlaceholderScreen(title: '搜索'),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: AppRoutes.publish,
              builder: (_, __) => const PlaceholderScreen(title: '发布'),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: AppRoutes.messages,
              builder: (_, __) => const PlaceholderScreen(title: '消息（敬请期待）'),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: AppRoutes.me,
              builder: (_, __) => const PlaceholderScreen(title: '我的'),
            ),
          ]),
        ],
      ),
    ],
  );
});
