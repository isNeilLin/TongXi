import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:tong_xi/features/follow/application/follow_providers.dart';
import 'package:tong_xi/features/profile/data/profile_repository.dart';

/// "我关注的"横滑条。头像 + 昵称，点头像跳 /host/:id。
class FollowedHostsStrip extends ConsumerWidget {
  const FollowedHostsStrip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final idsAsync = ref.watch(hostsIFollowProvider);
    return idsAsync.when(
      loading: () => const SizedBox(
        height: 96,
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => Padding(
        padding: const EdgeInsets.all(16),
        child: Text('加载失败：$e'),
      ),
      data: (ids) {
        if (ids.isEmpty) {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: Text('还没关注任何主讲人'),
          );
        }
        return SizedBox(
          height: 104,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: ids.length,
            separatorBuilder: (_, __) => const SizedBox(width: 16),
            itemBuilder: (context, i) => _HostAvatarTile(hostId: ids[i]),
          ),
        );
      },
    );
  }
}

class _HostAvatarTile extends ConsumerWidget {
  const _HostAvatarTile({required this.hostId});

  final String hostId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(profileByIdProvider(hostId));
    return profileAsync.when(
      loading: () => const SizedBox(
        width: 64,
        child: Center(
          child: SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      ),
      error: (_, __) => const SizedBox(width: 64),
      data: (u) => GestureDetector(
        onTap: () => context.push('/host/${u.id}'),
        child: SizedBox(
          width: 64,
          child: Column(
            children: [
              CircleAvatar(
                radius: 28,
                backgroundImage:
                    u.avatarUrl != null ? NetworkImage(u.avatarUrl!) : null,
                child: u.avatarUrl == null ? const Icon(Icons.person) : null,
              ),
              const SizedBox(height: 6),
              Text(
                u.nickname,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
