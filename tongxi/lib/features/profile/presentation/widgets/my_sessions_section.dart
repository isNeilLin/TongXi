import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tong_xi/features/auth/application/auth_state_provider.dart';
import 'package:tong_xi/features/session/application/session_providers.dart';
import 'package:tong_xi/features/session/presentation/widgets/session_card.dart';

/// "我发布的场次" section。未做过主讲人（list 为空）时整块隐藏。
class MySessionsSection extends ConsumerWidget {
  const MySessionsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(currentAuthUserProvider);
    if (me == null) return const SizedBox.shrink();

    final sessionsAsync = ref.watch(sessionsByHostProvider(me.id));
    return sessionsAsync.when(
      loading: () => const SizedBox.shrink(),
      error: (_, __) => const SizedBox.shrink(),
      data: (list) {
        if (list.isEmpty) return const SizedBox.shrink();
        final sorted = [...list]
          ..sort((a, b) => b.startAt.compareTo(a.startAt));
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
              child: Text(
                '我发布的场次',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            for (final s in sorted) SessionCard(session: s),
          ],
        );
      },
    );
  }
}
