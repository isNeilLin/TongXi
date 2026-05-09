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

/// Google Books API — no key required for public volume search. A key can be
/// supplied via `--dart-define=GOOGLE_BOOKS_KEY=...` to raise the anonymous
/// rate limit.
///
/// Endpoint docs: https://developers.google.com/books/docs/v1/using
class BookSearchRepository {
  const BookSearchRepository();

  static const _base = 'https://www.googleapis.com/books/v1/volumes';
  static const _key = String.fromEnvironment('GOOGLE_BOOKS_KEY');

  Future<List<BookResult>> search(String query, {int limit = 12}) async {
    if (query.trim().isEmpty) return const [];
    final params = <String, String>{
      'q': query.trim(),
      'maxResults': limit.toString(),
      'printType': 'books',
      if (_key.isNotEmpty) 'key': _key,
    };
    final uri = Uri.parse(_base).replace(queryParameters: params);
    final res = await http.get(
      uri,
      headers: const {'Accept': 'application/json'},
    ).timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) {
      final snippet = res.body.length > 200
          ? '${res.body.substring(0, 200)}…'
          : res.body;
      throw Exception('Google Books ${res.statusCode} — $snippet');
    }
    final json = jsonDecode(res.body) as Map<String, dynamic>;
    final items = (json['items'] as List?) ?? const [];
    return items
        .map((i) => _parse(i as Map<String, dynamic>))
        .whereType<BookResult>()
        .toList();
  }

  BookResult? _parse(Map<String, dynamic> item) {
    final vi = item['volumeInfo'];
    if (vi is! Map<String, dynamic>) return null;
    final title = vi['title'] as String?;
    if (title == null) return null;
    final authors = (vi['authors'] as List?)?.cast<String>() ?? const [];
    final description = vi['description'] as String?;
    final images = vi['imageLinks'] as Map<String, dynamic>?;
    var thumb = images?['thumbnail'] as String? ??
        images?['smallThumbnail'] as String?;
    if (thumb != null && thumb.startsWith('http://')) {
      // iOS blocks http by default; force https.
      thumb = 'https://${thumb.substring(7)}';
    }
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
