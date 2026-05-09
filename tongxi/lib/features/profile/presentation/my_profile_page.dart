import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:tong_xi/features/auth/application/auth_controller.dart';
import 'package:tong_xi/features/auth/application/auth_state_provider.dart';
import 'package:tong_xi/features/profile/data/profile_repository.dart';
import 'package:tong_xi/features/profile/presentation/widgets/followed_hosts_strip.dart';
import 'package:tong_xi/features/profile/presentation/widgets/my_sessions_section.dart';

class MyProfilePage extends ConsumerWidget {
  const MyProfilePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authUser = ref.watch(currentAuthUserProvider);
    if (authUser == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('我的')),
        body: Center(
          child: FilledButton(
            onPressed: () => context.push('/login'),
            child: const Text('登录 / 注册'),
          ),
        ),
      );
    }

    final profileAsync = ref.watch(profileByIdProvider(authUser.id));
    return Scaffold(
      appBar: AppBar(
        title: const Text('我的'),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => context.push('/me/edit'),
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () async {
              await ref.read(authControllerProvider.notifier).signOut();
            },
          ),
        ],
      ),
      body: profileAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('加载失败：$e')),
        data: (u) => ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Center(
              child: CircleAvatar(
                radius: 48,
                backgroundImage: u.avatarUrl != null ? NetworkImage(u.avatarUrl!) : null,
                child: u.avatarUrl == null ? const Icon(Icons.person, size: 48) : null,
              ),
            ),
            const SizedBox(height: 16),
            Center(
              child: Text(u.nickname,
                  style: Theme.of(context).textTheme.headlineSmall),
            ),
            const SizedBox(height: 8),
            if (u.bio != null)
              Center(child: Text(u.bio!, style: Theme.of(context).textTheme.bodyMedium)),
            const SizedBox(height: 24),
            const Divider(),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Text('我关注的', style: Theme.of(context).textTheme.titleMedium),
            ),
            const FollowedHostsStrip(),
            const Divider(),
            const MySessionsSection(),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }
}
