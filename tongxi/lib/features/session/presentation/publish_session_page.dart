import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:tong_xi/config/theme.dart';
import 'package:tong_xi/features/auth/application/auth_state_provider.dart';
import 'package:tong_xi/features/session/application/publish_session_controller.dart';
import 'package:tong_xi/features/session/application/session_providers.dart';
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
            topic: _topic.text.trim(),
            description:
                _desc.text.trim().isEmpty ? null : _desc.text.trim(),
            startAt: _startAt!,
            durationMin: _duration,
            externalUrl: _url.text.trim(),
            category: _category!,
          )
        : await ctrl.createSession(
            hostId: me.id,
            bookTitle: _bookTitle.text.trim(),
            coverFile: _coverFile,
            topic: _topic.text.trim(),
            description:
                _desc.text.trim().isEmpty ? null : _desc.text.trim(),
            startAt: _startAt!,
            durationMin: _duration,
            externalUrl: _url.text.trim(),
            category: _category!,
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
          padding: const EdgeInsets.all(20),
          children: [
            GestureDetector(
              onTap: _pickCover,
              child: Container(
                height: 140,
                decoration: BoxDecoration(
                  color: AppColors.paper2,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: AppColors.rule,
                    style: BorderStyle.solid,
                  ),
                ),
                child: _coverFile != null
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.file(_coverFile!,
                            fit: BoxFit.cover, width: double.infinity),
                      )
                    : _existingCoverUrl != null
                        ? ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Image.network(_existingCoverUrl!,
                                fit: BoxFit.cover, width: double.infinity),
                          )
                        : Center(
                            child: Text(
                              '选择书封面（可选）',
                              style: GoogleFonts.newsreader(
                                fontSize: 14,
                                color: AppColors.ink3,
                              ),
                            ),
                          ),
              ),
            ),
            const SizedBox(height: 20),
            const _Label('书名'),
            _UnderlineInput(
              controller: _bookTitle,
              hint: '书名',
              maxLength: 80,
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? '请填写书名' : null,
            ),
            const SizedBox(height: 20),
            const _Label('主题 / 分享要点'),
            _UnderlineInput(
              controller: _topic,
              hint: '一句话说清你要讲什么',
              maxLength: 80,
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? '请填写主题' : null,
            ),
            const SizedBox(height: 20),
            const _Label('简介（可选）'),
            _UnderlineInput(
              controller: _desc,
              hint: '展开介绍，支持简单 Markdown',
              maxLength: 500,
              maxLines: 4,
            ),
            const SizedBox(height: 24),
            const _Label('开始时间'),
            const SizedBox(height: 4),
            InkWell(
              onTap: _pickDateTime,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  children: [
                    const Icon(Icons.schedule,
                        size: 18, color: AppColors.ink3),
                    const SizedBox(width: 10),
                    Text(
                      _startAt == null
                          ? '选择日期与时间'
                          : _startAt!.toString().substring(0, 16),
                      style: GoogleFonts.fraunces(
                        fontSize: 16,
                        color: AppColors.ink,
                      ),
                    ),
                    const Spacer(),
                    const Icon(Icons.chevron_right, color: AppColors.ink4),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            const _Label('时长（分钟）'),
            Row(
              children: [
                Expanded(
                  child: Slider(
                    value: _duration.toDouble(),
                    min: 15,
                    max: 240,
                    divisions: (240 - 15) ~/ 15,
                    activeColor: AppColors.terracotta,
                    label: '$_duration 分钟',
                    onChanged: (v) =>
                        setState(() => _duration = v.round()),
                  ),
                ),
                SizedBox(
                  width: 56,
                  child: Text(
                    '$_duration',
                    textAlign: TextAlign.right,
                    style: GoogleFonts.fraunces(
                      fontSize: 16,
                      color: AppColors.ink,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const _Label('外部会议链接'),
            _UnderlineInput(
              controller: _url,
              hint: 'https://meeting.tencent.com/...',
              keyboardType: TextInputType.url,
              validator: _validateUrl,
            ),
            const SizedBox(height: 28),
            const _Label('分类'),
            const SizedBox(height: 12),
            CategoryPicker(
              value: _category,
              onChanged: (c) => setState(() => _category = c),
            ),
            const SizedBox(height: 32),
            Material(
              color: AppColors.terracotta,
              borderRadius: BorderRadius.circular(999),
              child: InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: async.isLoading ? null : _submit,
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  alignment: Alignment.center,
                  child: async.isLoading
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor:
                                AlwaysStoppedAnimation(AppColors.cream),
                          ),
                        )
                      : Text(
                          _isEdit ? '保存修改' : '发布场次',
                          style: GoogleFonts.fraunces(
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                            color: AppColors.cream,
                          ),
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Text(
        text,
        style: GoogleFonts.ibmPlexMono(
          fontSize: 10,
          letterSpacing: 2,
          color: AppColors.ink3,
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
