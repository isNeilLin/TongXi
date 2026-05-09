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

/// Google Books API (no key required, rate-limited but generous).
/// If access to Google is blocked on the network (e.g. mainland China without
/// a VPN), search will fail — the user can still fill the form manually.
class BookSearchRepository {
  const BookSearchRepository();

  static const _base = 'https://www.googleapis.com/books/v1/volumes';

  Future<List<BookResult>> search(String query, {int limit = 10}) async {
    if (query.trim().isEmpty) return const [];
    final uri = Uri.parse(
      '$_base?q=${Uri.encodeQueryComponent(query)}'
      '&maxResults=$limit&printType=books',
    );
    final res = await http.get(uri).timeout(const Duration(seconds: 8));
    if (res.statusCode != 200) {
      throw Exception('Google Books API ${res.statusCode}');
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
