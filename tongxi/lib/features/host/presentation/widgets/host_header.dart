import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:tong_xi/features/auth/application/auth_state_provider.dart';
import 'package:tong_xi/features/follow/application/follow_providers.dart';
import 'package:tong_xi/features/follow/presentation/widgets/follow_button.dart';
import 'package:tong_xi/features/profile/data/user_model.dart';
import 'package:tong_xi/features/rating/application/rating_providers.dart';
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
    final followingCountAsync = ref.watch(followingCountProvider(host.id));
    final sessionsAsync = ref.watch(sessionsByHostProvider(host.id));
    final ratingAsync = ref.watch(hostAggregateRatingProvider(host.id));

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
                // 粉丝列表仅本人可查看
                onTap: isSelf
                    ? () => context.push('/host/${host.id}/followers')
                    : null,
              ),
              const SizedBox(width: 24),
              _Stat(
                label: '关注',
                value: followingCountAsync.when(
                  data: (n) => '$n',
                  loading: () => '…',
                  error: (_, __) => '-',
                ),
                onTap: () => context.push('/host/${host.id}/following'),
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
              _Stat(
                label: '评分',
                value: ratingAsync.when(
                  data: (v) => v == null ? '暂无' : v.toStringAsFixed(1),
                  loading: () => '…',
                  error: (_, __) => '-',
                ),
              ),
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
  const _Stat({required this.label, required this.value, this.onTap});

  final String label;
  final String value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(value, style: Theme.of(context).textTheme.titleMedium),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
    if (onTap == null) return content;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(4),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 2),
        child: content,
      ),
    );
  }
}
