import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:tong_xi/features/auth/application/auth_controller.dart';

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _phoneCtrl = TextEditingController(text: '+86');
  final _formKey = GlobalKey<FormState>();

  @override
  void dispose() {
    _phoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final phone = _phoneCtrl.text.trim();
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
      appBar: AppBar(title: const Text('登录 同席 (TongXi)')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 16),
              TextFormField(
                controller: _phoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: '手机号（含国家码）',
                  hintText: '+8613812345678',
                  border: OutlineInputBorder(),
                ),
                validator: (v) {
                  if (v == null || v.isEmpty) return '请输入手机号';
                  if (!v.startsWith('+')) return '请以 + 开头，如 +86';
                  if (v.length < 8) return '手机号太短';
                  return null;
                },
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: async.isLoading ? null : _submit,
                child: async.isLoading
                    ? const SizedBox(
                        width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Text('获取验证码'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
