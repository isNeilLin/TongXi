import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tong_xi/features/auth/application/auth_state_provider.dart';
import 'package:tong_xi/features/follow/application/follow_providers.dart';
import 'package:tong_xi/features/session/presentation/widgets/session_card.dart';

/// 发现页顶部"关注的主讲人即将开场"section。
/// - 未登录：整个 section 隐藏
/// - 无关注 host / 无 upcoming：隐藏
/// - 加载 / 错误：隐藏（避免顶部抖动影响首屏）
class FollowedSessionsSection extends ConsumerWidget {
  const FollowedSessionsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final signedIn = ref.watch(isSignedInProvider);
    if (!signedIn) return const SizedBox.shrink();

    final sessionsAsync = ref.watch(followedHostsUpcomingSessionsProvider);
    return sessionsAsync.when(
      loading: () => const SizedBox.shrink(),
      error: (_, __) => const SizedBox.shrink(),
      data: (sessions) {
        if (sessions.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Text(
                '关注的主讲人即将开场',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            for (final s in sessions) SessionCard(session: s),
            const Divider(height: 24),
          ],
        );
      },
    );
  }
}
