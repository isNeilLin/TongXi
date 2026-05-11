import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:tong_xi/features/auth/application/auth_state_provider.dart';
import 'package:tong_xi/features/follow/application/follow_providers.dart';
import 'package:tong_xi/features/profile/data/profile_repository.dart';

enum FollowListMode { followers, following }

/// /host/:id/followers | /host/:id/following —— 粉丝 / 关注列表
///
/// 粉丝列表仅本人可查看；关注列表所有人可查看。
class HostFollowListPage extends ConsumerWidget {
  const HostFollowListPage({
    required this.userId,
    required this.mode,
    super.key,
  });

  final String userId;
  final FollowListMode mode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final title = mode == FollowListMode.followers ? '粉丝' : '关注';

    if (mode == FollowListMode.followers) {
      final me = ref.watch(currentAuthUserProvider);
      if (me?.id != userId) {
        return Scaffold(
          appBar: AppBar(title: Text(title)),
          body: Center(
            child: Text(
              '仅本人可查看粉丝列表',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
        );
      }
    }

    final idsAsync = mode == FollowListMode.followers
        ? ref.watch(followersOfProvider(userId))
        : ref.watch(followingOfProvider(userId));

    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: idsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('加载失败：$e')),
        data: (ids) {
          if (ids.isEmpty) {
            return Center(
              child: Text(
                mode == FollowListMode.followers ? '暂无粉丝' : '还没关注任何主讲人',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            );
          }
          return RefreshIndicator(
            onRefresh: () async {
              if (mode == FollowListMode.followers) {
                ref.invalidate(followersOfProvider(userId));
              } else {
                ref.invalidate(followingOfProvider(userId));
              }
            },
            child: ListView.builder(
              itemCount: ids.length,
              itemBuilder: (_, i) => _UserTile(userId: ids[i]),
            ),
          );
        },
      ),
    );
  }
}

class _UserTile extends ConsumerWidget {
  const _UserTile({required this.userId});

  final String userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(profileByIdProvider(userId));
    return profileAsync.when(
      loading: () => const ListTile(
        leading: CircleAvatar(child: Icon(Icons.person)),
        title: Text('…'),
      ),
      error: (_, __) => const ListTile(
        leading: CircleAvatar(child: Icon(Icons.error_outline)),
        title: Text('加载失败'),
      ),
      data: (u) => ListTile(
        leading: CircleAvatar(
          backgroundImage:
              u.avatarUrl != null ? NetworkImage(u.avatarUrl!) : null,
          child: u.avatarUrl == null ? const Icon(Icons.person) : null,
        ),
        title: Text(u.nickname),
        subtitle: u.bio != null && u.bio!.isNotEmpty
            ? Text(u.bio!, maxLines: 1, overflow: TextOverflow.ellipsis)
            : null,
        onTap: () => context.push('/host/${u.id}'),
      ),
    );
  }
}
