import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tong_xi/core/widgets/error_view.dart';
import 'package:tong_xi/features/host/presentation/widgets/host_header.dart';
import 'package:tong_xi/features/profile/data/profile_repository.dart';
import 'package:tong_xi/features/session/application/session_providers.dart';
import 'package:tong_xi/features/session/data/session_model.dart';
import 'package:tong_xi/features/session/presentation/widgets/session_card.dart';

class HostProfilePage extends ConsumerWidget {
  const HostProfilePage({required this.hostId, super.key});

  final String hostId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(profileByIdProvider(hostId));
    final sessionsAsync = ref.watch(sessionsByHostProvider(hostId));

    return Scaffold(
      appBar: AppBar(title: const Text('主讲人主页')),
      body: profileAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorView(
          error: e,
          onRetry: () {
            ref.invalidate(profileByIdProvider(hostId));
            ref.invalidate(sessionsByHostProvider(hostId));
          },
        ),
        data: (host) {
          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(profileByIdProvider(hostId));
              ref.invalidate(sessionsByHostProvider(hostId));
            },
            child: sessionsAsync.when(
              loading: () => ListView(children: [HostHeader(host: host)]),
              error: (e, _) => ListView(children: [
                HostHeader(host: host),
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text('场次加载失败：$e'),
                ),
              ]),
              data: (all) {
                final now = DateTime.now();
                final upcoming = all
                    .where((s) =>
                        s.status == SessionStatus.scheduled &&
                        s.startAt.isAfter(now))
                    .toList()
                  ..sort((a, b) => a.startAt.compareTo(b.startAt));
                final ended = all
                    .where((s) => s.status == SessionStatus.ended)
                    .toList()
                  ..sort((a, b) => b.startAt.compareTo(a.startAt));

                return ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    HostHeader(host: host),
                    _SectionTitle(title: '即将举办（${upcoming.length}）'),
                    if (upcoming.isEmpty)
                      const _EmptyHint(text: '暂无即将举办的场次'),
                    for (final s in upcoming) SessionCard(session: s),
                    _SectionTitle(title: '已结束（${ended.length}）'),
                    if (ended.isEmpty) const _EmptyHint(text: '暂无历史场次'),
                    for (final s in ended) SessionCard(session: s),
                    const SizedBox(height: 32),
                  ],
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 24, 0, 8),
      child: Text(title, style: Theme.of(context).textTheme.titleMedium),
    );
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
