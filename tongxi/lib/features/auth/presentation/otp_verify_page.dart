import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:tong_xi/features/auth/application/auth_controller.dart';

class OtpVerifyPage extends ConsumerStatefulWidget {
  const OtpVerifyPage({required this.phone, super.key});

  final String phone;

  @override
  ConsumerState<OtpVerifyPage> createState() => _OtpVerifyPageState();
}

class _OtpVerifyPageState extends ConsumerState<OtpVerifyPage> {
  final _codeCtrl = TextEditingController();

  @override
  void dispose() {
    _codeCtrl.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    final code = _codeCtrl.text.trim();
    if (code.length != 6) return;
    final ok = await ref
        .read(authControllerProvider.notifier)
        .verifyOtp(phone: widget.phone, code: code);
    if (!mounted) return;
    if (ok) {
      context.go('/discover');
    } else {
      final err = ref.read(authControllerProvider).error;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('验证失败：$err')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(authControllerProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('输入验证码')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('已发送至 ${widget.phone}'),
            const SizedBox(height: 24),
            TextField(
              controller: _codeCtrl,
              keyboardType: TextInputType.number,
              maxLength: 6,
              decoration: const InputDecoration(
                labelText: '6 位验证码',
                border: OutlineInputBorder(),
              ),
              onChanged: (v) {
                if (v.length == 6) _verify();
              },
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: async.isLoading ? null : _verify,
              child: async.isLoading
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('确认登录'),
            ),
          ],
        ),
      ),
    );
  }
}
