import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:tong_xi/features/auth/application/auth_state_provider.dart';
import 'package:tong_xi/features/follow/application/follow_controller.dart';
import 'package:tong_xi/features/follow/application/follow_providers.dart';

/// 关注按钮。未登录时点击跳 /login；登录时切换 follow/unfollow。
/// 不负责"本人主页不显示"的决策 —— 由上层容器判断是否渲染本组件。
class FollowButton extends ConsumerWidget {
  const FollowButton({required this.hostId, super.key});

  final String hostId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final signedIn = ref.watch(isSignedInProvider);
    final isFollowingAsync = ref.watch(isFollowingProvider(hostId));
    final toggleState = ref.watch(followControllerProvider);
    final busy = toggleState.isLoading;

    return isFollowingAsync.when(
      loading: () => const SizedBox(
        width: 80,
        height: 36,
        child: Center(
          child: SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      ),
      error: (e, _) => OutlinedButton(
        onPressed: () => ref.invalidate(isFollowingProvider(hostId)),
        child: const Text('重试'),
      ),
      data: (following) {
        final label = !signedIn
            ? '关注'
            : (following ? '已关注' : '关注');
        final onPressed = busy
            ? null
            : () async {
                if (!signedIn) {
                  context.push('/login');
                  return;
                }
                await ref.read(followControllerProvider.notifier).toggle(hostId);
                final err = ref.read(followControllerProvider).error;
                if (err != null && context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('操作失败：$err')),
                  );
                }
              };
        if (following && signedIn) {
          return OutlinedButton(onPressed: onPressed, child: Text(label));
        }
        return FilledButton(onPressed: onPressed, child: Text(label));
      },
    );
  }
}
