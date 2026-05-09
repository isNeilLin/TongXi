class Categories {
  const Categories._();

  static const List<String> all = [
    '小说',
    '社科',
    '商业',
    '技术',
    '人文',
    '诗歌',
    '科普',
    '其他',
  ];

  static bool isValid(String v) => all.contains(v);
}
