import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tong_xi/core/supabase_client.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AuthRepository {
  const AuthRepository();

  /// 发起 OTP。Supabase 会向手机号发送 6 位验证码。
  /// 本地开发环境下 Supabase 的 send_sms hook 会把 OTP 写到 public.dev_otp_log
  /// 表，OtpVerifyPage 会自动读取并填入。
  Future<void> sendOtp(String phone) async {
    await supabase.auth.signInWithOtp(phone: phone);
  }

  /// 使用 OTP 验证并完成登录。成功时 Supabase 会在 auth.users 建用户，
  /// 触发器自动创建 public.users 行。
  Future<AuthResponse> verifyOtp({required String phone, required String token}) {
    return supabase.auth.verifyOTP(
      phone: phone,
      token: token,
      type: OtpType.sms,
    );
  }

  Future<void> signOut() => supabase.auth.signOut();

  User? get currentUser => supabase.auth.currentUser;

  Stream<AuthState> authStateChanges() => supabase.auth.onAuthStateChange;
}

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return const AuthRepository();
});
