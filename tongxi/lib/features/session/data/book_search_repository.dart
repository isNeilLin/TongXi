import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

class BookResult {
  const BookResult({
    required this.title,
    required this.authors,
    required this.description,
    required this.thumbnailUrl,
  });

  final String title;
  final List<String> authors;
  final String? description;
  final String? thumbnailUrl;
}

/// Open Library search API — free, no key, no rate limit.
/// Endpoint: https://openlibrary.org/search.json?q=...
/// Covers: https://covers.openlibrary.org/b/id/{cover_i}-M.jpg
///
/// Coverage of Chinese-language titles is weaker than Google Books, but this
/// works globally and does not get rate-limited for anonymous callers.
class BookSearchRepository {
  const BookSearchRepository();

  static const _base = 'https://openlibrary.org/search.json';
  static const _coverBase = 'https://covers.openlibrary.org/b/id';

  Future<List<BookResult>> search(String query, {int limit = 12}) async {
    if (query.trim().isEmpty) return const [];
    final uri = Uri.parse(
      '$_base?q=${Uri.encodeQueryComponent(query)}'
      '&limit=$limit'
      '&fields=title,author_name,cover_i,first_publish_year,subject',
    );
    // Open Library requires a descriptive User-Agent for API access; default
    // Dart/http UA can be rejected with 422.
    final res = await http.get(
      uri,
      headers: const {
        'User-Agent': 'TongXi/1.0 (+https://github.com/tongxi/app)',
        'Accept': 'application/json',
      },
    ).timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) {
      final snippet = res.body.length > 200
          ? '${res.body.substring(0, 200)}…'
          : res.body;
      throw Exception(
          'Open Library ${res.statusCode} — $snippet — url=$uri');
    }
    final json = jsonDecode(res.body) as Map<String, dynamic>;
    final docs = (json['docs'] as List?) ?? const [];
    return docs
        .map((d) => _parse(d as Map<String, dynamic>))
        .whereType<BookResult>()
        .toList();
  }

  BookResult? _parse(Map<String, dynamic> d) {
    final title = d['title'] as String?;
    if (title == null) return null;
    final authors = (d['author_name'] as List?)?.cast<String>() ?? const [];

    final coverId = d['cover_i'];
    final thumb = coverId is int ? '$_coverBase/$coverId-M.jpg' : null;

    // Open Library's search endpoint doesn't include the book description
    // directly; synthesize a short line from year + top subjects.
    final year = d['first_publish_year'];
    final subjects = (d['subject'] as List?)?.cast<String>();
    final parts = <String>[];
    if (year != null) parts.add('首次出版 $year');
    if (subjects != null && subjects.isNotEmpty) {
      parts.add(subjects.take(3).join(' · '));
    }
    final description = parts.isEmpty ? null : parts.join(' · ');

    return BookResult(
      title: title,
      authors: authors,
      description: description,
      thumbnailUrl: thumb,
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
