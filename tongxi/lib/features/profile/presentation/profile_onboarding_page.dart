import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:tong_xi/config/theme.dart';
import 'package:tong_xi/features/auth/application/auth_state_provider.dart';
import 'package:tong_xi/features/profile/application/profile_controller.dart';
import 'package:tong_xi/features/profile/data/profile_repository.dart';
import 'package:tong_xi/features/profile/presentation/widgets/avatar_picker.dart';

class ProfileOnboardingPage extends ConsumerStatefulWidget {
  const ProfileOnboardingPage({super.key});

  @override
  ConsumerState<ProfileOnboardingPage> createState() =>
      _ProfileOnboardingPageState();
}

class _ProfileOnboardingPageState
    extends ConsumerState<ProfileOnboardingPage> {
  final _nicknameCtrl = TextEditingController();
  final _bioCtrl = TextEditingController();
  File? _pickedAvatar;
  bool _prefilled = false;

  @override
  void dispose() {
    _nicknameCtrl.dispose();
    _bioCtrl.dispose();
    super.dispose();
  }

  Future<void> _finish(String userId) async {
    if (_nicknameCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('昵称不能为空')));
      return;
    }
    final u = await ref.read(profileControllerProvider.notifier).save(
          userId: userId,
          nickname: _nicknameCtrl.text.trim(),
          bio: _bioCtrl.text.trim().isEmpty ? null : _bioCtrl.text.trim(),
          newAvatar: _pickedAvatar,
        );
    if (!mounted) return;
    if (u != null) {
      context.go('/discover');
    } else {
      final err = ref.read(profileControllerProvider).error;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('保存失败：$err')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final authUser = ref.watch(currentAuthUserProvider);
    if (authUser == null) {
      return const Scaffold(body: Center(child: Text('未登录')));
    }
    final profileAsync = ref.watch(profileByIdProvider(authUser.id));
    final async = ref.watch(profileControllerProvider);

    return profileAsync.when(
      loading: () => const Scaffold(
          body: Center(child: CircularProgressIndicator())),
      error: (e, _) =>
          Scaffold(body: Center(child: Text('加载失败：$e'))),
      data: (u) {
        if (!_prefilled) {
          _nicknameCtrl.text = u.nickname;
          _bioCtrl.text = u.bio ?? '';
          _prefilled = true;
        }
        return Scaffold(
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(32, 48, 32, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            '完善资料',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.fraunces(
                              fontSize: 40,
                              fontWeight: FontWeight.w500,
                              color: AppColors.terracotta,
                              letterSpacing: -1,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '给其他读友一个认识你的机会',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.fraunces(
                              fontSize: 16,
                              fontWeight: FontWeight.w300,
                              color: AppColors.ink2,
                            ),
                          ),
                          const SizedBox(height: 40),
                          Center(
                            child: AvatarPicker(
                              currentUrl: u.avatarUrl,
                              pickedFile: _pickedAvatar,
                              onPicked: (f) =>
                                  setState(() => _pickedAvatar = f),
                            ),
                          ),
                          const SizedBox(height: 32),
                          const _FieldLabel('昵称'),
                          const SizedBox(height: 6),
                          _UnderlineField(
                            controller: _nicknameCtrl,
                            hint: '你的名字',
                            maxLength: 20,
                          ),
                          const SizedBox(height: 28),
                          const _FieldLabel('一句话简介'),
                          const SizedBox(height: 6),
                          _UnderlineField(
                            controller: _bioCtrl,
                            hint: '喜欢读的书、想聊的方向……（可选）',
                            maxLength: 80,
                            maxLines: 2,
                          ),
                        ],
                      ),
                    ),
                  ),
                  _FinishButton(
                    loading: async.isLoading,
                    onPressed: () => _finish(u.id),
                  ),
                  const SizedBox(height: 12),
                  Center(
                    child: TextButton(
                      onPressed: async.isLoading
                          ? null
                          : () => context.go('/discover'),
                      child: Text(
                        '稍后再说',
                        style: GoogleFonts.newsreader(
                          fontSize: 13,
                          color: AppColors.ink3,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: GoogleFonts.ibmPlexMono(
        fontSize: 10,
        letterSpacing: 2,
        color: AppColors.ink3,
      ),
    );
  }
}

class _UnderlineField extends StatelessWidget {
  const _UnderlineField({
    required this.controller,
    required this.hint,
    this.maxLength = 20,
    this.maxLines = 1,
  });

  final TextEditingController controller;
  final String hint;
  final int maxLength;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final style = GoogleFonts.fraunces(
      fontSize: 18,
      fontWeight: FontWeight.w400,
      color: AppColors.ink,
    );
    return Container(
      padding: const EdgeInsets.only(top: 10, bottom: 8),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.ink, width: 1.5)),
      ),
      child: TextField(
        controller: controller,
        maxLength: maxLength,
        maxLines: maxLines,
        style: style,
        cursorColor: AppColors.terracotta,
        decoration: InputDecoration(
          isCollapsed: true,
          counterText: '',
          border: InputBorder.none,
          focusedBorder: InputBorder.none,
          enabledBorder: InputBorder.none,
          hintText: hint,
          hintStyle: style.copyWith(color: AppColors.ink4),
          contentPadding: EdgeInsets.zero,
        ),
      ),
    );
  }
}

class _FinishButton extends StatelessWidget {
  const _FinishButton({required this.loading, required this.onPressed});
  final bool loading;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.terracotta,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: loading ? null : onPressed,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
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
                  '开始使用',
                  style: GoogleFonts.fraunces(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    color: AppColors.cream,
                  ),
                ),
        ),
      ),
    );
  }
}
