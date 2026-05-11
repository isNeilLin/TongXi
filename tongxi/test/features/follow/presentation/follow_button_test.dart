import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:tong_xi/features/auth/application/auth_state_provider.dart';
import 'package:tong_xi/features/follow/application/follow_providers.dart';
import 'package:tong_xi/features/follow/data/follow_repository.dart';
import 'package:tong_xi/features/follow/presentation/widgets/follow_button.dart';

class _FakeRepo implements FollowRepository {
  _FakeRepo({bool following = false}) : _following = following;

  bool _following;
  int followCalls = 0;
  int unfollowCalls = 0;

  @override
  Future<void> follow(String hostId) async {
    followCalls++;
    _following = true;
  }

  @override
  Future<void> unfollow(String hostId) async {
    unfollowCalls++;
    _following = false;
  }

  @override
  Future<bool> isFollowing(String hostId) async => _following;

  @override
  Future<int> followerCount(String hostId) async => _following ? 1 : 0;

  @override
  Future<int> followingCount(String userId) async => 0;

  @override
  Future<List<String>> hostsIFollow() async =>
      _following ? const ['host-1'] : const [];

  @override
  Future<List<String>> followersOf(String hostId) async => const [];

  @override
  Future<List<String>> followingOf(String userId) async => const [];
}

Widget _wrap(Widget child, {required List<Override> overrides}) {
  final router = GoRouter(
    initialLocation: '/',
    routes: [
      GoRoute(path: '/', builder: (_, __) => Scaffold(body: child)),
      GoRoute(
        path: '/login',
        builder: (_, __) =>
            const Scaffold(body: Center(child: Text('LOGIN_PAGE'))),
      ),
    ],
  );
  return ProviderScope(
    overrides: overrides,
    child: MaterialApp.router(routerConfig: router),
  );
}

void main() {
  testWidgets('未登录时点击跳 /login', (tester) async {
    final repo = _FakeRepo();
    await tester.pumpWidget(_wrap(
      const FollowButton(hostId: 'host-1'),
      overrides: [
        followRepositoryProvider.overrideWithValue(repo),
        isSignedInProvider.overrideWith((_) => false),
        currentAuthUserProvider.overrideWith((_) => null),
        isFollowingProvider.overrideWith(
          (ref, hostId) async =>
              ref.read(followRepositoryProvider).isFollowing(hostId),
        ),
      ],
    ));
    await tester.pumpAndSettle();

    expect(find.text('关注'), findsOneWidget);
    await tester.tap(find.text('关注'));
    await tester.pumpAndSettle();

    expect(find.text('LOGIN_PAGE'), findsOneWidget);
    expect(repo.followCalls, 0);
  });

  testWidgets('已登录未关注 → 点击 toggle 为已关注', (tester) async {
    final repo = _FakeRepo();
    await tester.pumpWidget(_wrap(
      const FollowButton(hostId: 'host-1'),
      overrides: [
        followRepositoryProvider.overrideWithValue(repo),
        isSignedInProvider.overrideWith((_) => true),
        currentAuthUserProvider.overrideWith((_) => null),
        isFollowingProvider.overrideWith(
          (ref, hostId) async =>
              ref.read(followRepositoryProvider).isFollowing(hostId),
        ),
      ],
    ));
    await tester.pumpAndSettle();

    expect(find.text('关注'), findsOneWidget);
    await tester.tap(find.text('关注'));
    await tester.pumpAndSettle();

    expect(repo.followCalls, 1);
    expect(find.text('已关注'), findsOneWidget);
  });

  testWidgets('已关注 → 点击 toggle 为未关注', (tester) async {
    final repo = _FakeRepo(following: true);
    await tester.pumpWidget(_wrap(
      const FollowButton(hostId: 'host-1'),
      overrides: [
        followRepositoryProvider.overrideWithValue(repo),
        isSignedInProvider.overrideWith((_) => true),
        currentAuthUserProvider.overrideWith((_) => null),
        isFollowingProvider.overrideWith(
          (ref, hostId) async =>
              ref.read(followRepositoryProvider).isFollowing(hostId),
        ),
      ],
    ));
    await tester.pumpAndSettle();

    expect(find.text('已关注'), findsOneWidget);
    await tester.tap(find.text('已关注'));
    await tester.pumpAndSettle();

    expect(repo.unfollowCalls, 1);
    expect(find.text('关注'), findsOneWidget);
  });
}
