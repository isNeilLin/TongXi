import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:tong_xi/config/theme.dart';
import 'package:tong_xi/core/douban_cover.dart';
import 'package:tong_xi/features/auth/application/auth_state_provider.dart';
import 'package:tong_xi/features/session/application/publish_session_controller.dart';
import 'package:tong_xi/features/session/application/session_providers.dart';
import 'package:tong_xi/features/session/data/book_search_repository.dart';
import 'package:tong_xi/features/session/data/session_model.dart';
import 'package:tong_xi/features/session/presentation/widgets/category_picker.dart';

class PublishSessionPage extends ConsumerStatefulWidget {
  const PublishSessionPage({this.editSessionId, super.key});

  final String? editSessionId;

  @override
  ConsumerState<PublishSessionPage> createState() => _PublishSessionPageState();
}

class _PublishSessionPageState extends ConsumerState<PublishSessionPage> {
  final _form = GlobalKey<FormState>();
  final _bookTitle = TextEditingController();
  final _topic = TextEditingController();
  final _desc = TextEditingController();
  final _url = TextEditingController();
  DateTime? _startAt;
  int _duration = 60;
  String? _category;
  SessionRecurrence _recurrence = SessionRecurrence.none;
  DateTime? _recurrenceEnd;
  File? _coverFile;
  String? _existingCoverUrl;
  bool _prefilled = false;

  bool get _isEdit => widget.editSessionId != null;

  @override
  void dispose() {
    _bookTitle.dispose();
    _topic.dispose();
    _desc.dispose();
    _url.dispose();
    super.dispose();
  }

  Future<void> _pickCover() async {
    final x = await ImagePicker().pickImage(
        source: ImageSource.gallery, imageQuality: 85, maxWidth: 1024);
    if (x != null) setState(() => _coverFile = File(x.path));
  }

  Future<void> _pickDateTime() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _startAt ?? now.add(const Duration(days: 1)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 90)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(
          _startAt ?? now.add(const Duration(hours: 1))),
    );
    if (time == null) return;
    setState(() {
      _startAt =
          DateTime(date.year, date.month, date.day, time.hour, time.minute);
    });
  }

  String? _validateUrl(String? v) {
    if (v == null || v.trim().isEmpty) return '请填写会议链接';
    final uri = Uri.tryParse(v.trim());
    if (uri == null ||
        !uri.hasScheme ||
        !(uri.isScheme('https') || uri.isScheme('http'))) {
      return '请输入有效的 http/https 链接';
    }
    return null;
  }

  Future<void> _openBookSearch() async {
    FocusScope.of(context).unfocus();
    final picked = await showModalBottomSheet<BookResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.paper,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => _BookSearchSheet(initialQuery: _bookTitle.text.trim()),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _bookTitle.text = picked.title;
      // 豆瓣搜索返回的出版信息只在搜索结果卡里展示，不写入场次简介
      if (picked.thumbnailUrl != null) {
        _existingCoverUrl = picked.thumbnailUrl;
        _coverFile = null;
      }
    });
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    if (_startAt == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('请选择开始时间')));
      return;
    }
    if (_startAt!.isBefore(DateTime.now())) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('开始时间必须在未来')));
      return;
    }
    if (_category == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('请选择分类')));
      return;
    }
    final me = ref.read(currentAuthUserProvider);
    if (me == null) return;

    final ctrl = ref.read(publishSessionControllerProvider.notifier);
    final result = _isEdit
        ? await ctrl.updateSession(
            id: widget.editSessionId!,
            hostId: me.id,
            bookTitle: _bookTitle.text.trim(),
            coverFile: _coverFile,
            bookCoverUrl: _coverFile == null ? _existingCoverUrl : null,
            topic: _topic.text.trim(),
            description:
                _desc.text.trim().isEmpty ? null : _desc.text.trim(),
            startAt: _startAt!,
            durationMin: _duration,
            externalUrl: _url.text.trim(),
            category: _category!,
            recurrence: _recurrence,
            recurrenceEnd:
                _recurrence == SessionRecurrence.none ? null : _recurrenceEnd,
          )
        : await ctrl.createSession(
            hostId: me.id,
            bookTitle: _bookTitle.text.trim(),
            coverFile: _coverFile,
            bookCoverUrl: _coverFile == null ? _existingCoverUrl : null,
            topic: _topic.text.trim(),
            description:
                _desc.text.trim().isEmpty ? null : _desc.text.trim(),
            startAt: _startAt!,
            durationMin: _duration,
            externalUrl: _url.text.trim(),
            category: _category!,
            recurrence: _recurrence,
            recurrenceEnd:
                _recurrence == SessionRecurrence.none ? null : _recurrenceEnd,
          );

    if (!mounted) return;
    if (result != null) {
      context.go('/session/${result.id}');
    } else {
      final err = ref.read(publishSessionControllerProvider).error;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('提交失败：$err')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(publishSessionControllerProvider);

    // 编辑模式：pre-fill
    if (_isEdit && !_prefilled) {
      final sAsync = ref.watch(sessionByIdProvider(widget.editSessionId!));
      if (sAsync.hasValue && sAsync.value != null) {
        final s = sAsync.value!;
        _bookTitle.text = s.bookTitle;
        _topic.text = s.topic;
        _desc.text = s.description ?? '';
        _url.text = s.externalUrl ?? '';
        _startAt = s.startAt;
        _duration = s.durationMin;
        _category = s.category;
        _recurrence = s.recurrence;
        _recurrenceEnd = s.recurrenceEnd;
        _existingCoverUrl = s.bookCoverUrl;
        _prefilled = true;
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _isEdit ? '编辑场次' : '发布场次',
          style: GoogleFonts.fraunces(
            fontSize: 18,
            fontWeight: FontWeight.w500,
            color: AppColors.ink,
          ),
        ),
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
          children: [
            // ── 书籍 ──
            const _Kicker('书籍'),
            const SizedBox(height: 6),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: _HeroInput(
                    controller: _bookTitle,
                    hint: '书名',
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? '请填写书名'
                        : null,
                  ),
                ),
                const SizedBox(width: 10),
                _SearchBookButton(onTap: _openBookSearch),
              ],
            ),
            const SizedBox(height: 18),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: _UnderlineInput(
                      controller: _desc,
                      hint: '简介（可选）',
                      maxLength: 500,
                      maxLines: 5,
                    ),
                  ),
                  const SizedBox(width: 14),
                  _CoverPicker(
                    coverFile: _coverFile,
                    existingUrl: _existingCoverUrl,
                    onTap: _pickCover,
                  ),
                ],
              ),
            ),

            const SizedBox(height: 36),
            // ── 场次 ──
            const _Kicker('场次'),
            const SizedBox(height: 6),
            _UnderlineInput(
              controller: _topic,
              hint: '主题，一句话说清你要讲什么',
              maxLength: 80,
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? '请填写主题' : null,
            ),
            const SizedBox(height: 16),
            CategoryPicker(
              value: _category,
              onChanged: (c) => setState(() => _category = c),
            ),

            const SizedBox(height: 36),
            // ── 时间 ──
            const _Kicker('时间'),
            const SizedBox(height: 10),
            _DatelineDisplay(startAt: _startAt, onTap: _pickDateTime),
            const SizedBox(height: 14),
            _DurationChips(
              value: _duration,
              onChanged: (v) => setState(() => _duration = v),
            ),
            const SizedBox(height: 14),
            _RecurrenceChips(
              value: _recurrence,
              onChanged: (v) {
                setState(() {
                  _recurrence = v;
                  if (v == SessionRecurrence.none) _recurrenceEnd = null;
                });
              },
            ),
            if (_recurrence != SessionRecurrence.none) ...[
              const SizedBox(height: 10),
              _RecurrenceEndPicker(
                startAt: _startAt,
                value: _recurrenceEnd,
                onChanged: (d) => setState(() => _recurrenceEnd = d),
              ),
            ],

            const SizedBox(height: 36),
            // ── 会议 ──
            const _Kicker('会议链接'),
            const SizedBox(height: 6),
            _UnderlineInput(
              controller: _url,
              hint: 'https://meeting.tencent.com/…',
              keyboardType: TextInputType.url,
              validator: _validateUrl,
              maxLength: 300,
            ),

            const SizedBox(height: 44),
            _SubmitCta(
              label: _isEdit ? '保存修改' : '发布场次',
              loading: async.isLoading,
              onPressed: _submit,
            ),
          ],
        ),
      ),
    );
  }
}

/// Small all-caps mono label used before each field group.
class _Kicker extends StatelessWidget {
  const _Kicker(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: GoogleFonts.ibmPlexMono(
        fontSize: 10,
        letterSpacing: 2.2,
        color: AppColors.ink3,
      ),
    );
  }
}

/// Large serif underlined input used for book title (hero field).
class _HeroInput extends StatelessWidget {
  const _HeroInput({
    required this.controller,
    required this.hint,
    this.validator,
  });

  final TextEditingController controller;
  final String hint;
  final String? Function(String?)? validator;

  @override
  Widget build(BuildContext context) {
    final style = GoogleFonts.fraunces(
      fontSize: 22,
      fontWeight: FontWeight.w500,
      letterSpacing: -0.2,
      color: AppColors.ink,
    );
    return Container(
      padding: const EdgeInsets.only(top: 8, bottom: 8),
      decoration: const BoxDecoration(
        border: Border(
          bottom: BorderSide(color: AppColors.ink, width: 1.5),
        ),
      ),
      child: TextFormField(
        controller: controller,
        style: style,
        cursorColor: AppColors.terracotta,
        validator: validator,
        decoration: InputDecoration(
          isCollapsed: true,
          counterText: '',
          border: InputBorder.none,
          focusedBorder: InputBorder.none,
          enabledBorder: InputBorder.none,
          errorBorder: InputBorder.none,
          focusedErrorBorder: InputBorder.none,
          hintText: hint,
          hintStyle: style.copyWith(
            color: AppColors.ink4,
            fontWeight: FontWeight.w300,
          ),
          contentPadding: EdgeInsets.zero,
        ),
      ),
    );
  }
}

/// Dramatic serif dateline à la magazine masthead.
class _DatelineDisplay extends StatelessWidget {
  const _DatelineDisplay({required this.startAt, required this.onTap});

  final DateTime? startAt;
  final VoidCallback onTap;

  static const _cnWeekdays = ['星期一', '星期二', '星期三', '星期四', '星期五', '星期六', '星期日'];

  String _fmtTime(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '$h : $m';
  }

  @override
  Widget build(BuildContext context) {
    final empty = startAt == null;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
        decoration: BoxDecoration(
          color: AppColors.paper2,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: AppColors.rule),
        ),
        child: empty
            ? Row(
                children: [
                  const Icon(Icons.edit_calendar_outlined,
                      size: 20, color: AppColors.ink3),
                  const SizedBox(width: 12),
                  Text(
                    '轻触选择日期与时间',
                    style: GoogleFonts.newsreader(
                      fontSize: 15,
                      color: AppColors.ink3,
                    ),
                  ),
                ],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${startAt!.year} · ${startAt!.month.toString().padLeft(2, '0')} · ${startAt!.day.toString().padLeft(2, '0')}',
                          style: GoogleFonts.fraunces(
                            fontSize: 20,
                            fontWeight: FontWeight.w500,
                            color: AppColors.ink,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _cnWeekdays[startAt!.weekday - 1],
                          style: GoogleFonts.ibmPlexMono(
                            fontSize: 10,
                            letterSpacing: 1.8,
                            color: AppColors.ink3,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    width: 1,
                    height: 36,
                    margin: const EdgeInsets.symmetric(horizontal: 16),
                    color: AppColors.rule,
                  ),
                  Text(
                    _fmtTime(startAt!),
                    style: GoogleFonts.fraunces(
                      fontSize: 26,
                      fontWeight: FontWeight.w400,
                      color: AppColors.terracotta,
                      letterSpacing: 1,
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Icon(Icons.edit_outlined,
                      size: 16, color: AppColors.ink4),
                ],
              ),
      ),
    );
  }
}

/// Pill row of curated duration presets + an "other" opener for custom values.
class _DurationChips extends StatelessWidget {
  const _DurationChips({required this.value, required this.onChanged});

  final int value;
  final ValueChanged<int> onChanged;

  static const _presets = [30, 45, 60, 90, 120];

  Future<void> _pickCustom(BuildContext context) async {
    final controller = TextEditingController(text: value.toString());
    final picked = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.paper,
        title: Text('自定义时长', style: GoogleFonts.fraunces(fontSize: 18)),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          autofocus: true,
          style: GoogleFonts.fraunces(fontSize: 22, color: AppColors.ink),
          cursorColor: AppColors.terracotta,
          decoration: const InputDecoration(
            suffixText: '分钟',
            border: UnderlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () {
              final v = int.tryParse(controller.text.trim());
              if (v != null && v >= 15 && v <= 300) Navigator.pop(ctx, v);
            },
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.terracotta,
              foregroundColor: AppColors.cream,
            ),
            child: const Text('确认'),
          ),
        ],
      ),
    );
    if (picked != null) onChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    final chips = <Widget>[];
    for (final m in _presets) {
      chips.add(_chip(
        label: '$m′',
        selected: m == value,
        onTap: () => onChanged(m),
      ));
    }
    final isCustom = !_presets.contains(value);
    chips.add(_chip(
      label: isCustom ? '$value′' : '自定义…',
      selected: isCustom,
      onTap: () => _pickCustom(context),
    ));
    return Wrap(spacing: 8, runSpacing: 8, children: chips);
  }

  Widget _chip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.terracotta : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? AppColors.terracotta : AppColors.rule,
          ),
        ),
        child: Text(
          label,
          style: GoogleFonts.fraunces(
            fontSize: 14,
            fontWeight: selected ? FontWeight.w500 : FontWeight.w400,
            color: selected ? AppColors.cream : AppColors.ink2,
          ),
        ),
      ),
    );
  }
}

class _SubmitCta extends StatelessWidget {
  const _SubmitCta({
    required this.label,
    required this.loading,
    required this.onPressed,
  });

  final String label;
  final bool loading;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.terracotta,
      borderRadius: BorderRadius.circular(999),
      elevation: 0,
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: loading ? null : onPressed,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 16),
          alignment: Alignment.center,
          child: loading
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation(AppColors.cream),
                  ),
                )
              : Text(
                  label,
                  style: GoogleFonts.fraunces(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    color: AppColors.cream,
                    letterSpacing: 0.4,
                  ),
                ),
        ),
      ),
    );
  }
}

class _UnderlineInput extends StatelessWidget {
  const _UnderlineInput({
    required this.controller,
    required this.hint,
    this.maxLength = 80,
    this.maxLines = 1,
    this.keyboardType,
    this.validator,
  });

  final TextEditingController controller;
  final String hint;
  final int maxLength;
  final int maxLines;
  final TextInputType? keyboardType;
  final String? Function(String?)? validator;

  @override
  Widget build(BuildContext context) {
    final style = GoogleFonts.fraunces(
      fontSize: 17,
      color: AppColors.ink,
    );
    return Container(
      padding: const EdgeInsets.only(top: 8, bottom: 6),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.ink, width: 1.5)),
      ),
      child: TextFormField(
        controller: controller,
        maxLength: maxLength,
        maxLines: maxLines,
        keyboardType: keyboardType,
        style: style,
        cursorColor: AppColors.terracotta,
        validator: validator,
        decoration: InputDecoration(
          isCollapsed: true,
          counterText: '',
          border: InputBorder.none,
          focusedBorder: InputBorder.none,
          enabledBorder: InputBorder.none,
          errorBorder: InputBorder.none,
          focusedErrorBorder: InputBorder.none,
          hintText: hint,
          hintStyle: style.copyWith(color: AppColors.ink4),
          contentPadding: EdgeInsets.zero,
        ),
      ),
    );
  }
}

class _BookSearchSheet extends ConsumerStatefulWidget {
  const _BookSearchSheet({required this.initialQuery});
  final String initialQuery;

  @override
  ConsumerState<_BookSearchSheet> createState() => _BookSearchSheetState();
}

class _BookSearchSheetState extends ConsumerState<_BookSearchSheet> {
  late final TextEditingController _ctrl;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.initialQuery);
    _query = widget.initialQuery.trim();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.of(context).viewInsets;
    return Padding(
      padding: EdgeInsets.only(bottom: insets.bottom),
      child: FractionallySizedBox(
        heightFactor: 0.85,
        child: Column(
          children: [
            const SizedBox(height: 12),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.rule,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.only(top: 8, bottom: 6),
                      decoration: const BoxDecoration(
                        border: Border(
                          bottom: BorderSide(
                              color: AppColors.ink, width: 1.5),
                        ),
                      ),
                      child: TextField(
                        controller: _ctrl,
                        autofocus: true,
                        cursorColor: AppColors.terracotta,
                        style: GoogleFonts.fraunces(
                            fontSize: 17, color: AppColors.ink),
                        decoration: InputDecoration(
                          isCollapsed: true,
                          border: InputBorder.none,
                          hintText: '搜书名 / 作者',
                          hintStyle: GoogleFonts.fraunces(
                              fontSize: 17, color: AppColors.ink4),
                          contentPadding: EdgeInsets.zero,
                        ),
                        textInputAction: TextInputAction.search,
                        onChanged: (v) {
                          // 输入变动时清空旧结果，等用户回车/点"搜索"再拉新
                          if (v.trim() != _query && _query.isNotEmpty) {
                            setState(() => _query = '');
                          }
                        },
                        onSubmitted: (v) =>
                            setState(() => _query = v.trim()),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  TextButton(
                    onPressed: () =>
                        setState(() => _query = _ctrl.text.trim()),
                    child: Text(
                      '搜索',
                      style: GoogleFonts.newsreader(
                        fontSize: 14,
                        color: AppColors.terracotta,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _query.isEmpty
                  ? Center(
                      child: Text(
                        '输入书名开始搜索',
                        style: GoogleFonts.newsreader(
                            fontSize: 13, color: AppColors.ink3),
                      ),
                    )
                  : _BookResults(query: _query),
            ),
          ],
        ),
      ),
    );
  }
}

class _BookResults extends ConsumerWidget {
  const _BookResults({required this.query});
  final String query;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(bookSearchProvider(query));
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Padding(
        padding: const EdgeInsets.all(24),
        child: Center(
          child: Text(
            '搜索失败：$e',
            textAlign: TextAlign.center,
            style: GoogleFonts.newsreader(
                fontSize: 13, color: AppColors.ink3, height: 1.5),
          ),
        ),
      ),
      data: (list) => list.isEmpty
          ? Center(
              child: Text(
                '没有匹配的书',
                style: GoogleFonts.newsreader(
                    fontSize: 13, color: AppColors.ink3),
              ),
            )
          : ListView.builder(
              itemCount: list.length,
              itemBuilder: (_, i) => _BookRow(book: list[i]),
            ),
    );
  }
}

class _BookRow extends StatelessWidget {
  const _BookRow({required this.book});
  final BookResult book;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => Navigator.of(context).pop(book),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: book.thumbnailUrl != null
                  ? DoubanCover(
                      url: book.thumbnailUrl!,
                      width: 48,
                      height: 68,
                      fit: BoxFit.cover,
                      errorBuilder: (_) => Container(
                        width: 48,
                        height: 68,
                        color: AppColors.paper2,
                        child: const Icon(Icons.menu_book_outlined,
                            size: 20, color: AppColors.ink4),
                      ),
                    )
                  : Container(
                      width: 48,
                      height: 68,
                      color: AppColors.paper2,
                      child: const Icon(Icons.menu_book_outlined,
                          size: 20, color: AppColors.ink4),
                    ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    book.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.fraunces(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: AppColors.ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    book.authors.isEmpty ? '—' : book.authors.join('、'),
                    style: GoogleFonts.newsreader(
                        fontSize: 12, color: AppColors.ink3),
                  ),
                  if (book.subtitle != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      book.subtitle!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.newsreader(
                          fontSize: 12,
                          color: AppColors.ink3,
                          height: 1.4),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SearchBookButton extends StatelessWidget {
  const _SearchBookButton({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.terracotta,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.search, size: 16, color: AppColors.cream),
              const SizedBox(width: 6),
              Text(
                '搜索',
                style: GoogleFonts.fraunces(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: AppColors.cream,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CoverPicker extends StatelessWidget {
  const _CoverPicker({
    required this.coverFile,
    required this.existingUrl,
    required this.onTap,
  });

  final File? coverFile;
  final String? existingUrl;
  final VoidCallback onTap;

  static const double _width = 96;
  static const double _height = 144; // 2:3 portrait

  @override
  Widget build(BuildContext context) {
    Widget body;
    if (coverFile != null) {
      body = Image.file(coverFile!, fit: BoxFit.cover);
    } else if (existingUrl != null) {
      body = DoubanCover(
        url: existingUrl!,
        fit: BoxFit.cover,
        errorBuilder: (_) => _placeholder(),
      );
    } else {
      body = _placeholder();
    }
    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: _width,
        height: _height,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: Container(
            decoration: BoxDecoration(
              color: AppColors.paper2,
              border: Border.all(color: AppColors.rule),
              borderRadius: BorderRadius.circular(4),
            ),
            child: body,
          ),
        ),
      ),
    );
  }

  Widget _placeholder() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.add_photo_alternate_outlined,
              size: 22, color: AppColors.ink4),
          const SizedBox(height: 6),
          Text(
            '封面',
            style: GoogleFonts.ibmPlexMono(
              fontSize: 9,
              letterSpacing: 1.5,
              color: AppColors.ink4,
            ),
          ),
        ],
      ),
    );
  }
}

class _RecurrenceChips extends StatelessWidget {
  const _RecurrenceChips({required this.value, required this.onChanged});

  final SessionRecurrence value;
  final ValueChanged<SessionRecurrence> onChanged;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: SessionRecurrence.values.map((r) {
        final selected = r == value;
        return InkWell(
          onTap: () => onChanged(r),
          borderRadius: BorderRadius.circular(999),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: selected ? AppColors.terracotta : Colors.transparent,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: selected ? AppColors.terracotta : AppColors.rule,
              ),
            ),
            child: Text(
              r.chineseLabel,
              style: GoogleFonts.fraunces(
                fontSize: 14,
                fontWeight: selected ? FontWeight.w500 : FontWeight.w400,
                color: selected ? AppColors.cream : AppColors.ink2,
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}

class _RecurrenceEndPicker extends StatelessWidget {
  const _RecurrenceEndPicker({
    required this.startAt,
    required this.value,
    required this.onChanged,
  });

  final DateTime? startAt;
  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;

  Future<void> _pick(BuildContext context) async {
    final base = startAt ?? DateTime.now();
    final firstDate = base.add(const Duration(days: 1));
    final initial = value ?? base.add(const Duration(days: 30));
    final picked = await showDatePicker(
      context: context,
      initialDate: initial.isBefore(firstDate) ? firstDate : initial,
      firstDate: firstDate,
      lastDate: base.add(const Duration(days: 365 * 2)),
    );
    if (picked != null) onChanged(picked);
  }

  String _fmt(DateTime d) {
    return '${d.year}年${d.month}月${d.day}日';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.paper2,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AppColors.rule),
      ),
      child: Row(
        children: [
          const Icon(Icons.event_busy_outlined,
              size: 16, color: AppColors.ink3),
          const SizedBox(width: 10),
          Text(
            '截止日期',
            style: GoogleFonts.ibmPlexMono(
              fontSize: 10,
              letterSpacing: 1.6,
              color: AppColors.ink3,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: InkWell(
              onTap: () => _pick(context),
              child: Text(
                value == null ? '不限' : _fmt(value!),
                style: GoogleFonts.fraunces(
                  fontSize: 15,
                  color: value == null ? AppColors.ink4 : AppColors.ink,
                ),
              ),
            ),
          ),
          if (value != null)
            InkWell(
              onTap: () => onChanged(null),
              borderRadius: BorderRadius.circular(999),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Text(
                  '清除',
                  style: GoogleFonts.ibmPlexMono(
                    fontSize: 10,
                    letterSpacing: 1.4,
                    color: AppColors.terracotta,
                  ),
                ),
              ),
            )
          else
            InkWell(
              onTap: () => _pick(context),
              borderRadius: BorderRadius.circular(999),
              child: const Padding(
                padding: EdgeInsets.all(4),
                child: Icon(Icons.chevron_right, color: AppColors.ink4),
              ),
            ),
        ],
      ),
    );
  }
}
