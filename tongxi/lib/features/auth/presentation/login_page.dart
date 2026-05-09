import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:tong_xi/config/theme.dart';
import 'package:tong_xi/features/auth/application/auth_controller.dart';

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _phoneCtrl = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  @override
  void dispose() {
    _phoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final phone = '+86${_phoneCtrl.text.trim()}';
    await ref.read(authControllerProvider.notifier).sendOtp(phone);
    final state = ref.read(authControllerProvider);
    if (!mounted) return;
    state.when(
      data: (_) => context.push('/login/verify', extra: phone),
      error: (e, _) => ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('发送失败：$e'))),
      loading: () {},
    );
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(authControllerProvider);
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(32, 72, 32, 20),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _HeroHeadline(),
                        const SizedBox(height: 40),
                        _PhoneField(controller: _phoneCtrl),
                        const SizedBox(height: 20),
                        _CtaButton(
                          loading: async.isLoading,
                          onPressed: _submit,
                        ),
                        const SizedBox(height: 28),
                        const _OrDivider(),
                        const SizedBox(height: 18),
                        const _OauthButton(
                          label: '使用 Apple 登录',
                          icon: FontAwesomeIcons.apple,
                          iconSize: 18,
                        ),
                        const SizedBox(height: 10),
                        const _OauthButton(
                          label: '使用 Google 登录',
                          icon: FontAwesomeIcons.google,
                          iconSize: 15,
                        ),
                      ],
                    ),
                  ),
                ),
                const _LegalFooter(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HeroHeadline extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '同席',
          textAlign: TextAlign.center,
          style: GoogleFonts.fraunces(
            fontSize: 48,
            height: 1.1,
            fontWeight: FontWeight.w500,
            letterSpacing: -1.2,
            color: AppColors.terracotta,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          '一个线上读书沙龙',
          textAlign: TextAlign.center,
          style: GoogleFonts.fraunces(
            fontSize: 22,
            fontWeight: FontWeight.w300,
            letterSpacing: 0,
            color: AppColors.ink2,
          ),
        ),
      ],
    );
  }
}

class _PhoneField extends StatelessWidget {
  const _PhoneField({required this.controller});

  final TextEditingController controller;

  @override
  Widget build(BuildContext context) {
    final style = GoogleFonts.fraunces(
      fontSize: 22,
      fontWeight: FontWeight.w400,
      color: AppColors.ink,
    );
    return Container(
      padding: const EdgeInsets.only(top: 14, bottom: 10),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.ink, width: 2)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Text('+86', style: style.copyWith(color: AppColors.ink3)),
          const SizedBox(width: 12),
          Expanded(
            child: TextFormField(
              controller: controller,
              keyboardType: TextInputType.phone,
              style: style,
              cursorColor: AppColors.terracotta,
              decoration: InputDecoration(
                isCollapsed: true,
                border: InputBorder.none,
                focusedBorder: InputBorder.none,
                enabledBorder: InputBorder.none,
                errorBorder: InputBorder.none,
                focusedErrorBorder: InputBorder.none,
                hintText: '138 0000 0000',
                hintStyle: style.copyWith(color: AppColors.ink4),
                contentPadding: EdgeInsets.zero,
              ),
              validator: (v) {
                if (v == null || v.trim().isEmpty) return '请输入手机号';
                if (v.trim().length < 7) return '手机号太短';
                return null;
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _CtaButton extends StatelessWidget {
  const _CtaButton({required this.loading, required this.onPressed});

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
                  '获取验证码',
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

class _OrDivider extends StatelessWidget {
  const _OrDivider();

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Expanded(child: Divider(color: AppColors.rule, height: 1)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(
            'OR',
            style: GoogleFonts.ibmPlexMono(
              fontSize: 10,
              letterSpacing: 1.8,
              color: AppColors.ink3,
            ),
          ),
        ),
        const Expanded(child: Divider(color: AppColors.rule, height: 1)),
      ],
    );
  }
}

class _OauthButton extends StatelessWidget {
  const _OauthButton({
    required this.label,
    required this.icon,
    this.iconSize = 15,
  });

  final String label;
  final IconData icon;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.paper,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: () => ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('OAuth 暂未开放，请用手机号登录')),
        ),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: AppColors.rule),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              SizedBox(
                width: 24,
                height: 20,
                child: Center(
                  child: FaIcon(icon, size: iconSize, color: AppColors.ink),
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 120,
                child: Text(
                  label,
                  textAlign: TextAlign.left,
                  style: GoogleFonts.newsreader(
                    fontSize: 14,
                    color: AppColors.ink,
                    height: 1.0,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LegalFooter extends StatelessWidget {
  const _LegalFooter();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: RichText(
        textAlign: TextAlign.center,
        text: TextSpan(
          style: GoogleFonts.newsreader(
            fontSize: 11,
            color: AppColors.ink3,
            height: 1.5,
          ),
          children: const [
            TextSpan(text: '点击登录，即表示你同意'),
            TextSpan(
              text: '用户协议',
              style: TextStyle(
                color: AppColors.ink2,
                decoration: TextDecoration.underline,
              ),
            ),
            TextSpan(text: '与'),
            TextSpan(
              text: '隐私政策',
              style: TextStyle(
                color: AppColors.ink2,
                decoration: TextDecoration.underline,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
