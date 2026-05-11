import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tong_xi/features/messages/application/inbox_last_viewed.dart';

class ShellScaffold extends ConsumerWidget {
  const ShellScaffold({
    required this.currentIndex,
    required this.onTap,
    required this.child,
    super.key,
  });

  static const int _messagesTabIndex = 3;

  final int currentIndex;
  final ValueChanged<int> onTap;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref.watch(unreadInboxCountProvider);
    final messagesIcon = unread > 0
        ? Badge.count(
            count: unread,
            child: const Icon(Icons.chat_bubble_outline),
          )
        : const Icon(Icons.chat_bubble_outline);

    return Scaffold(
      body: child,
      bottomNavigationBar: NavigationBar(
        selectedIndex: currentIndex,
        onDestinationSelected: (i) {
          if (i == _messagesTabIndex) {
            // 用户切到消息 Tab，立刻清零未读角标
            ref.read(inboxLastViewedProvider.notifier).markNow();
          }
          onTap(i);
        },
        destinations: [
          const NavigationDestination(
              icon: Icon(Icons.explore_outlined), label: '发现'),
          const NavigationDestination(
              icon: Icon(Icons.search), label: '搜索'),
          const NavigationDestination(
              icon: Icon(Icons.add_circle_outline), label: '发布'),
          NavigationDestination(icon: messagesIcon, label: '消息'),
          const NavigationDestination(
              icon: Icon(Icons.person_outline), label: '我的'),
        ],
      ),
    );
  }
}
