import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:tong_xi/config/theme.dart';
import 'package:tong_xi/core/widgets/empty_view.dart';
import 'package:tong_xi/core/widgets/error_view.dart';
import 'package:tong_xi/features/discover/presentation/widgets/followed_sessions_section.dart';
import 'package:tong_xi/features/session/application/session_providers.dart';
import 'package:tong_xi/features/session/data/categories.dart';
import 'package:tong_xi/features/session/data/session_model.dart';
import 'package:tong_xi/features/session/presentation/widgets/category_chip.dart';
import 'package:tong_xi/features/session/presentation/widgets/session_card.dart';

enum _Bucket { today, tomorrow, thisMonth }

_Bucket _bucketOf(DateTime startAt) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final tomorrow = today.add(const Duration(days: 1));
  final dayAfterTomorrow = today.add(const Duration(days: 2));
  final local = startAt.toLocal();
  if (local.isBefore(tomorrow)) return _Bucket.today;
  if (local.isBefore(dayAfterTomorrow)) return _Bucket.tomorrow;
  return _Bucket.thisMonth;
}

class DiscoverPage extends ConsumerWidget {
  const DiscoverPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(upcomingSessionsProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          '发现',
          style: GoogleFonts.fraunces(
            fontSize: 22,
            fontWeight: FontWeight.w500,
            color: AppColors.ink,
          ),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: () async => ref.invalidate(upcomingSessionsProvider),
        child: async.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ErrorView(
            error: e,
            onRetry: () => ref.invalidate(upcomingSessionsProvider),
          ),
          data: (list) => _body(context, list),
        ),
      ),
    );
  }

  Widget _body(BuildContext context, List<Session> list) {
    final grouped = <_Bucket, List<Session>>{};
    for (final s in list) {
      final when = s.nextOccurrence() ?? s.startAt;
      grouped.putIfAbsent(_bucketOf(when), () => []).add(s);
    }

    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      children: [
        const FollowedSessionsSection(),
        _categoryStrip(context),
        if (list.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 48),
            child: EmptyView(
              title: '近一个月暂无场次',
              message: '关注感兴趣的主讲人，新场次第一时间看到',
              icon: Icons.event_busy,
            ),
          ),
        ..._section(context, '今天', grouped[_Bucket.today] ?? []),
        ..._section(context, '明天', grouped[_Bucket.tomorrow] ?? []),
        ..._section(context, '本月', grouped[_Bucket.thisMonth] ?? []),
      ],
    );
  }

  Widget _categoryStrip(BuildContext context) {
    return SizedBox(
      height: 36,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: Categories.all.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final c = Categories.all[i];
          return Center(
            child: CategoryChip(
              label: c,
              onTap: () => context.push('/category/${Uri.encodeComponent(c)}'),
            ),
          );
        },
      ),
    );
  }

  List<Widget> _section(BuildContext context, String title, List<Session> items) {
    if (items.isEmpty) return [];
    return [
      Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 6),
        child: Text(
          title,
          style: GoogleFonts.ibmPlexMono(
            fontSize: 11,
            letterSpacing: 2,
            color: AppColors.terracotta,
          ),
        ),
      ),
      ...items.map((s) => SessionCard(session: s)),
    ];
  }
}
