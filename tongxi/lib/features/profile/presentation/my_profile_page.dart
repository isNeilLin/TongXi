import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:tong_xi/core/widgets/error_view.dart';
import 'package:tong_xi/features/auth/application/auth_controller.dart';
import 'package:tong_xi/features/auth/application/auth_state_provider.dart';
import 'package:tong_xi/features/host/presentation/widgets/host_header.dart';
import 'package:tong_xi/features/profile/data/profile_repository.dart';
import 'package:tong_xi/features/rsvp/application/rsvp_providers.dart';
import 'package:tong_xi/features/session/application/session_providers.dart';
import 'package:tong_xi/features/session/presentation/widgets/session_card.dart';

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
    final subscribedAsync = ref.watch(myUpcomingReservedProvider);
    final publishedAsync = ref.watch(sessionsByHostProvider(authUser.id));

    return Scaffold(
      appBar: AppBar(
        title: const Text('我的'),
        actions: [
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
        error: (e, _) => ErrorView(
          error: e,
          onRetry: () => ref.invalidate(profileByIdProvider(authUser.id)),
        ),
        data: (u) => RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(profileByIdProvider(authUser.id));
            ref.invalidate(myUpcomingReservedProvider);
            ref.invalidate(sessionsByHostProvider(authUser.id));
          },
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              HostHeader(host: u),
              _SubscribedSection(async: subscribedAsync),
              _PublishedSection(async: publishedAsync),
              const SizedBox(height: 32),
            ],
          ),
        ),
      ),
    );
  }
}

class _SubscribedSection extends StatelessWidget {
  const _SubscribedSection({required this.async});

  final AsyncValue async;

  @override
  Widget build(BuildContext context) {
    return async.when(
      loading: () => const _SectionHeader(title: '我订阅的场次'),
      error: (e, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _SectionHeader(title: '我订阅的场次'),
          _EmptyHint(text: '加载失败：$e'),
        ],
      ),
      data: (list) {
        final sessions = list as List;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _SectionHeader(title: '我订阅的场次（${sessions.length}）'),
            if (sessions.isEmpty)
              const _EmptyHint(text: '暂无订阅的场次')
            else
              for (final s in sessions) SessionCard(session: s),
          ],
        );
      },
    );
  }
}

class _PublishedSection extends StatelessWidget {
  const _PublishedSection({required this.async});

  final AsyncValue async;

  @override
  Widget build(BuildContext context) {
    return async.when(
      loading: () => const _SectionHeader(title: '我发布的场次'),
      error: (e, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _SectionHeader(title: '我发布的场次'),
          _EmptyHint(text: '加载失败：$e'),
        ],
      ),
      data: (list) {
        final all = list as List;
        final sorted = [...all]
          ..sort((a, b) => (b.startAt as DateTime).compareTo(a.startAt));
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _SectionHeader(title: '我发布的场次（${sorted.length}）'),
            if (sorted.isEmpty)
              const _EmptyHint(text: '暂无发布的场次')
            else
              for (final s in sorted) SessionCard(session: s),
          ],
        );
      },
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 24, 0, 8),
      child: _SectionTitleText(title),
    );
  }
}

class _SectionTitleText extends StatelessWidget {
  const _SectionTitleText(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(text, style: Theme.of(context).textTheme.titleMedium);
  }
}

class _EmptyHint extends StatelessWidget {
  const _EmptyHint({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: Text(text, style: Theme.of(context).textTheme.bodyMedium),
      ),
    );
  }
}
