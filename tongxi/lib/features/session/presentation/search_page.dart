import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:tong_xi/config/theme.dart';
import 'package:tong_xi/core/widgets/empty_view.dart';
import 'package:tong_xi/core/widgets/error_view.dart';
import 'package:tong_xi/features/session/application/session_providers.dart';
import 'package:tong_xi/features/session/presentation/widgets/session_card.dart';

class SearchPage extends ConsumerStatefulWidget {
  const SearchPage({super.key});

  @override
  ConsumerState<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends ConsumerState<SearchPage> {
  final _ctrl = TextEditingController();
  String _debounced = '';
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  void _onChanged(String v) {
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 500), () {
      if (mounted) setState(() => _debounced = v.trim());
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: _ctrl,
          autofocus: true,
          cursorColor: AppColors.terracotta,
          style: GoogleFonts.fraunces(fontSize: 18, color: AppColors.ink),
          decoration: InputDecoration(
            hintText: '搜书名 / 主题 / 主讲人',
            hintStyle: GoogleFonts.newsreader(
              fontSize: 16,
              color: AppColors.ink4,
            ),
            border: InputBorder.none,
          ),
          onChanged: _onChanged,
        ),
      ),
      body: _debounced.isEmpty
          ? Center(
              child: Text(
                '输入关键词开始搜索',
                style: GoogleFonts.newsreader(
                  fontSize: 14,
                  color: AppColors.ink3,
                ),
              ),
            )
          : _Results(query: _debounced),
    );
  }
}

class _Results extends ConsumerWidget {
  const _Results({required this.query});

  final String query;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(sessionSearchProvider(query));
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => ErrorView(
        error: e,
        title: '搜索失败',
        onRetry: () => ref.invalidate(sessionSearchProvider(query)),
      ),
      data: (list) => list.isEmpty
          ? const EmptyView(
              title: '没有匹配的结果',
              message: '试试其他关键词',
              icon: Icons.search_off,
            )
          : ListView(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: list.map((s) => SessionCard(session: s)).toList(),
            ),
    );
  }
}
