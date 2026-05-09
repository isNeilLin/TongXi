import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:tong_xi/core/calendar.dart';
import 'package:tong_xi/features/auth/application/auth_state_provider.dart';
import 'package:tong_xi/features/rsvp/application/rsvp_controller.dart';
import 'package:tong_xi/features/rsvp/application/rsvp_providers.dart';
import 'package:tong_xi/features/session/application/session_providers.dart';

class RsvpButton extends ConsumerWidget {
  const RsvpButton({required this.sessionId, super.key});

  final String sessionId;

  Future<void> _askAddCalendar(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('加入系统日历？'),
        content: const Text('帮你在开场前 15 分钟收到日历提醒。'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('不用')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('加入')),
        ],
      ),
    );
    if (ok != true) return;
    final session = await ref.read(sessionByIdProvider(sessionId).future);
    if (session == null) return;
    await addSessionToCalendar(session);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final signedIn = ref.watch(isSignedInProvider);
    final isReservedAsync = ref.watch(isReservedProvider(sessionId));
    final controller = ref.watch(rsvpControllerProvider);

    if (!signedIn) {
      return FilledButton(
        onPressed: () => context.push('/login'),
        child: const Text('登录后预约'),
      );
    }

    return isReservedAsync.when(
      loading: () => const FilledButton(onPressed: null, child: Text('…')),
      error: (e, _) => FilledButton(onPressed: null, child: Text('加载失败：$e')),
      data: (reserved) {
        if (reserved) {
          return OutlinedButton.icon(
            onPressed: controller.isLoading
                ? null
                : () async {
                    await ref.read(rsvpControllerProvider.notifier).cancel(sessionId);
                  },
            icon: const Icon(Icons.check),
            label: const Text('已预约'),
          );
        }
        return FilledButton(
          onPressed: controller.isLoading
              ? null
              : () async {
                  final ok = await ref
                      .read(rsvpControllerProvider.notifier)
                      .reserve(sessionId);
                  if (!context.mounted) return;
                  if (ok) {
                    await _askAddCalendar(context, ref);
                  } else {
                    final err = ref.read(rsvpControllerProvider).error;
                    ScaffoldMessenger.of(context)
                        .showSnackBar(SnackBar(content: Text('预约失败：$err')));
                  }
                },
          child: const Text('预约'),
        );
      },
    );
  }
}
