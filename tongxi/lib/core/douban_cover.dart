import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

/// 展示豆瓣（或任意带防盗链的）图片封面。
///
/// 直接用 `Image.network` 时，部分 iOS 构建下 headers 无法透传给底层 URLSession，
/// 豆瓣 CDN 无 `Referer` 会返 418（teapot）。这里改为自己用 `http.get` 拉 bytes
/// 再走 `Image.memory`，保证 Referer 一定会带上；同时做进程内 bytes 缓存避免重复拉。
class DoubanCover extends StatefulWidget {
  const DoubanCover({
    required this.url,
    this.width,
    this.height,
    this.fit,
    this.errorBuilder,
    super.key,
  });

  final String url;
  final double? width;
  final double? height;
  final BoxFit? fit;
  final WidgetBuilder? errorBuilder;

  @override
  State<DoubanCover> createState() => _DoubanCoverState();
}

class _DoubanCoverState extends State<DoubanCover> {
  static final Map<String, Uint8List> _cache = {};
  static const _headers = {
    'User-Agent':
        'Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1',
    'Referer': 'https://book.douban.com/',
  };

  Uint8List? _bytes;
  bool _error = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant DoubanCover oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _bytes = null;
      _error = false;
      _load();
    }
  }

  Future<void> _load() async {
    final cached = _cache[widget.url];
    if (cached != null) {
      setState(() => _bytes = cached);
      return;
    }
    try {
      final res = await http
          .get(Uri.parse(widget.url), headers: _headers)
          .timeout(const Duration(seconds: 10));
      if (!mounted) return;
      if (res.statusCode == 200) {
        _cache[widget.url] = res.bodyBytes;
        setState(() => _bytes = res.bodyBytes);
      } else {
        setState(() => _error = true);
      }
    } catch (_) {
      if (mounted) setState(() => _error = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_error) {
      return widget.errorBuilder?.call(context) ??
          SizedBox(width: widget.width, height: widget.height);
    }
    if (_bytes == null) {
      return SizedBox(
        width: widget.width,
        height: widget.height,
        child: const Center(
          child: SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }
    return Image.memory(
      _bytes!,
      width: widget.width,
      height: widget.height,
      fit: widget.fit,
    );
  }
}
