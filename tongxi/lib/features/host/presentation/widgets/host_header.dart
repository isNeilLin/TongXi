import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:tong_xi/features/auth/application/auth_state_provider.dart';
import 'package:tong_xi/features/follow/application/follow_providers.dart';
import 'package:tong_xi/features/follow/presentation/widgets/follow_button.dart';
import 'package:tong_xi/features/profile/data/user_model.dart';
import 'package:tong_xi/features/session/application/session_providers.dart';

/// 主讲人主页顶部信息块。
class HostHeader extends ConsumerWidget {
  const HostHeader({required this.host, super.key});

  final UserModel host;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(currentAuthUserProvider);
    final isSelf = me?.id == host.id;
    final followerCountAsync = ref.watch(followerCountProvider(host.id));
    final sessionsAsync = ref.watch(sessionsByHostProvider(host.id));

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 36,
                backgroundImage: host.avatarUrl != null
                    ? NetworkImage(host.avatarUrl!)
                    : null,
                child: host.avatarUrl == null
                    ? const Icon(Icons.person, size: 36)
                    : null,
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(host.nickname,
                        style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: 4),
                    if (host.bio != null && host.bio!.isNotEmpty)
                      Text(host.bio!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodyMedium),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              _Stat(
                label: '粉丝',
                value: followerCountAsync.when(
                  data: (n) => '$n',
                  loading: () => '…',
                  error: (_, __) => '-',
                ),
              ),
              const SizedBox(width: 24),
              _Stat(
                label: '场次',
                value: sessionsAsync.when(
                  data: (list) => '${list.length}',
                  loading: () => '…',
                  error: (_, __) => '-',
                ),
              ),
              const SizedBox(width: 24),
              const _Stat(label: '评分', value: '暂无评分'),
            ],
          ),
          const SizedBox(height: 16),
          if (isSelf)
            OutlinedButton(
              onPressed: () => context.push('/me/edit'),
              child: const Text('编辑资料'),
            )
          else
            FollowButton(hostId: host.id),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(value, style: Theme.of(context).textTheme.titleMedium),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}
