import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

class BookResult {
  const BookResult({
    required this.title,
    required this.authors,
    required this.subtitle,
    required this.thumbnailUrl,
  });

  final String title;
  final List<String> authors;

  /// 出版信息简摘（作者 · 年份），展示在搜索结果卡片的副标题位置。
  /// 不会写入场次简介。
  final String? subtitle;
  final String? thumbnailUrl;
}

/// 豆瓣图书搜索。调用豆瓣图书自带的 subject_suggest JSON 端点：
///
/// GET https://book.douban.com/j/subject_suggest?q=<query>
///
/// 返回数组示例（实测豆瓣字段）：
/// ```json
/// [
///   {
///     "title": "三体",
///     "url": "https://book.douban.com/subject/2567698/",
///     "pic": "https://img1.doubanio.com/view/subject/s/public/s2768378.jpg",
///     "author_name": "刘慈欣",
///     "year": "2008",
///     "type": "b",
///     "id": "2567698"
///   }, ...
/// ]
/// ```
///
/// 参考实现：https://github.com/fugary/calibre-web-douban-api
/// 豆瓣对爬虫/数据中心 IP 做限流；移动端 App 的 HTTP 请求一般能通过。
class BookSearchRepository {
  const BookSearchRepository();

  static const _suggestUrl = 'https://book.douban.com/j/subject_suggest';

  // 模拟移动 Safari，避免被当作脚本流量。Referer 指向豆瓣图书主页。
  static const _headers = <String, String>{
    'User-Agent':
        'Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1',
    'Referer': 'https://book.douban.com/',
    'Accept': 'application/json, text/javascript, */*; q=0.01',
  };

  Future<List<BookResult>> search(String query, {int limit = 12}) async {
    if (query.trim().isEmpty) return const [];
    final uri = Uri.parse(_suggestUrl).replace(
      queryParameters: {'q': query.trim()},
    );
    final res = await http
        .get(uri, headers: _headers)
        .timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) {
      final snippet = res.body.length > 200
          ? '${res.body.substring(0, 200)}…'
          : res.body;
      throw Exception('豆瓣 ${res.statusCode} — $snippet');
    }
    // bodyBytes → utf8 decode，避免中文乱码
    final text = utf8.decode(res.bodyBytes);
    final dynamic decoded;
    try {
      decoded = jsonDecode(text);
    } catch (_) {
      // 豆瓣偶尔会在反爬命中时返回 HTML；给上层一个可读错误
      throw Exception('豆瓣返回非 JSON（可能被反爬拦截）');
    }
    if (decoded is! List) return const [];
    return decoded
        .take(limit)
        .map((e) => _parse(e as Map<String, dynamic>))
        .whereType<BookResult>()
        .toList();
  }

  BookResult? _parse(Map<String, dynamic> m) {
    final title = (m['title'] as String?)?.trim();
    if (title == null || title.isEmpty) return null;

    final authorName = (m['author_name'] as String?)?.trim() ?? '';
    final year = (m['year'] as String?)?.trim() ?? '';
    final authors = <String>[if (authorName.isNotEmpty) authorName];

    // 豆瓣 suggest 只返 author_name + year，拼成"作者 · 年份"做副标题
    String? subtitle;
    if (authorName.isNotEmpty && year.isNotEmpty) {
      subtitle = '$authorName · $year';
    } else if (authorName.isNotEmpty) {
      subtitle = authorName;
    } else if (year.isNotEmpty) {
      subtitle = year;
    }

    // 字段名实测是 pic，不是 img
    var cover = (m['pic'] as String?)?.trim();
    if (cover != null && cover.startsWith('http://')) {
      cover = 'https://${cover.substring(7)}';
    }
    if (cover != null && cover.isEmpty) cover = null;

    return BookResult(
      title: title,
      authors: authors,
      subtitle: subtitle,
      thumbnailUrl: cover,
    );
  }
}

final bookSearchRepositoryProvider = Provider<BookSearchRepository>((ref) {
  return const BookSearchRepository();
});

final bookSearchProvider =
    FutureProvider.family<List<BookResult>, String>((ref, query) async {
  return ref.watch(bookSearchRepositoryProvider).search(query);
});
