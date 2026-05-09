import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:tong_xi/config/theme.dart';
import 'package:tong_xi/features/session/application/session_providers.dart';
import 'package:tong_xi/features/session/presentation/widgets/session_card.dart';

class CategoryBrowsePage extends ConsumerWidget {
  const CategoryBrowsePage({required this.category, super.key});

  final String category;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(sessionsByCategoryProvider(category));
    return Scaffold(
      appBar: AppBar(
        title: Text(
          category,
          style: GoogleFonts.fraunces(
            fontSize: 20,
            fontWeight: FontWeight.w500,
            color: AppColors.ink,
          ),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: () async =>
            ref.invalidate(sessionsByCategoryProvider(category)),
        child: async.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('加载失败：$e')),
          data: (list) => list.isEmpty
              ? Center(
                  child: Text(
                    '该分类暂无场次',
                    style: GoogleFonts.newsreader(
                      fontSize: 14,
                      color: AppColors.ink3,
                    ),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children:
                      list.map((s) => SessionCard(session: s)).toList(),
                ),
        ),
      ),
    );
  }
}
