import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:tong_xi/config/env.dart';
import 'package:tong_xi/config/theme.dart';
import 'package:tong_xi/core/supabase_client.dart';
import 'package:tong_xi/features/auth/application/auth_controller.dart';
import 'package:tong_xi/features/profile/data/profile_repository.dart';

class OtpVerifyPage extends ConsumerStatefulWidget {
  const OtpVerifyPage({required this.phone, super.key});

  final String phone;

  @override
  ConsumerState<OtpVerifyPage> createState() => _OtpVerifyPageState();
}

class _OtpVerifyPageState extends ConsumerState<OtpVerifyPage> {
  final _codeCtrl = TextEditingController();
  Timer? _autoFillTimer;

  @override
  void initState() {
    super.initState();
    if (Env.isLocalDev) {
      _scheduleAutoFill();
    }
  }

  @override
  void dispose() {
    _autoFillTimer?.cancel();
    _codeCtrl.dispose();
    super.dispose();
  }

  /// In local dev, Supabase's send_sms auth hook logs each generated OTP
  /// into `public.dev_otp_log`. Poll for the freshest matching code, auto-fill
  /// the field, and auto-submit.
  void _scheduleAutoFill() {
    // Look back 60s to tolerate the hook firing before this page mounts and
    // any clock drift between the container and the host.
    final notBefore =
        DateTime.now().toUtc().subtract(const Duration(seconds: 60));
    var attempts = 0;
    _autoFillTimer = Timer.periodic(const Duration(milliseconds: 300), (t) async {
      attempts++;
      if (attempts > 30) {
        t.cancel();
        return;
      }
      try {
        // Supabase strips the leading `+` before handing the phone to hooks.
        final normalized = widget.phone.startsWith('+')
            ? widget.phone.substring(1)
            : widget.phone;
        final row = await supabase
            .from('dev_otp_log')
            .select('code, created_at')
            .eq('phone', normalized)
            .gte('created_at', notBefore.toIso8601String())
            .order('created_at', ascending: false)
            .limit(1)
            .maybeSingle();
        if (!mounted || row == null) return;
        final code = row['code'] as String?;
        if (code == null || code.length != 6 || _codeCtrl.text.isNotEmpty) return;
        t.cancel();
        setState(() => _codeCtrl.text = code);
        await _verify();
      } catch (_) {
        // RLS or network hiccup — keep polling.
      }
    });
  }

  Future<void> _verify() async {
    final code = _codeCtrl.text.trim();
    if (code.length != 6) return;
    final ok = await ref
        .read(authControllerProvider.notifier)
        .verifyOtp(phone: widget.phone, code: code);
    if (!mounted) return;
    if (!ok) {
      final err = ref.read(authControllerProvider).error;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('验证失败：$err')));
      return;
    }
    final user = supabase.auth.currentUser;
    if (user == null) {
      context.go('/discover');
      return;
    }
    try {
      final profile =
          await ref.read(profileRepositoryProvider).fetchById(user.id);
      if (!mounted) return;
      final fresh = profile.avatarUrl == null && (profile.bio ?? '').isEmpty;
      context.go(fresh ? '/onboarding' : '/discover');
    } catch (_) {
      if (!mounted) return;
      context.go('/discover');
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(authControllerProvider);
    final codeStyle = GoogleFonts.fraunces(
      fontSize: 28,
      color: AppColors.ink,
      letterSpacing: 8,
    );
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: AppColors.ink),
          onPressed: () => context.pop(),
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(32, 8, 32, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '同席',
                style: GoogleFonts.ibmPlexMono(
                  fontSize: 11,
                  letterSpacing: 2.2,
                  color: AppColors.terracotta,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                '输入验证码',
                style: GoogleFonts.fraunces(
                  fontSize: 36,
                  fontWeight: FontWeight.w300,
                  letterSpacing: -1,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 14),
              Container(width: 28, height: 1, color: AppColors.ink),
              const SizedBox(height: 14),
              Text(
                '已发送至 ${widget.phone}',
                style: GoogleFonts.newsreader(
                  fontSize: 15,
                    color: AppColors.ink2,
                ),
              ),
              const SizedBox(height: 40),
              Container(
                padding: const EdgeInsets.only(top: 14, bottom: 10),
                decoration: const BoxDecoration(
                  border: Border(bottom: BorderSide(color: AppColors.ink, width: 2)),
                ),
                child: TextField(
                  controller: _codeCtrl,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  cursorColor: AppColors.terracotta,
                  textAlign: TextAlign.center,
                  style: codeStyle,
                  decoration: InputDecoration(
                    isCollapsed: true,
                    counterText: '',
                    border: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    hintText: '· · · · · ·',
                    hintStyle: codeStyle.copyWith(color: AppColors.ink4),
                    contentPadding: EdgeInsets.zero,
                  ),
                  onChanged: (v) {
                    if (v.length == 6) _verify();
                  },
                ),
              ),
              const SizedBox(height: 24),
              Material(
                color: AppColors.terracotta,
                borderRadius: BorderRadius.circular(999),
                child: InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: async.isLoading ? null : _verify,
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    alignment: Alignment.center,
                    child: async.isLoading
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor: AlwaysStoppedAnimation(AppColors.cream),
                            ),
                          )
                        : Text(
                            '确认登录',
                            style: GoogleFonts.fraunces(
                              fontSize: 16,
                                            color: AppColors.cream,
                            ),
                          ),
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
