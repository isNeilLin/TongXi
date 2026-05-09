import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:tong_xi/features/auth/application/auth_state_provider.dart';
import 'package:tong_xi/features/profile/application/profile_controller.dart';
import 'package:tong_xi/features/profile/data/profile_repository.dart';
import 'package:tong_xi/features/profile/presentation/widgets/avatar_picker.dart';

class ProfileEditPage extends ConsumerStatefulWidget {
  const ProfileEditPage({super.key});

  @override
  ConsumerState<ProfileEditPage> createState() => _ProfileEditPageState();
}

class _ProfileEditPageState extends ConsumerState<ProfileEditPage> {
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

  Future<void> _save(String userId) async {
    final u = await ref.read(profileControllerProvider.notifier).save(
          userId: userId,
          nickname: _nicknameCtrl.text.trim(),
          bio: _bioCtrl.text.trim().isEmpty ? null : _bioCtrl.text.trim(),
          newAvatar: _pickedAvatar,
        );
    if (!mounted) return;
    if (u != null) {
      context.pop();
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
      loading: () => const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (e, _) => Scaffold(body: Center(child: Text('加载失败：$e'))),
      data: (u) {
        if (!_prefilled) {
          _nicknameCtrl.text = u.nickname;
          _bioCtrl.text = u.bio ?? '';
          _prefilled = true;
        }
        return Scaffold(
          appBar: AppBar(
            title: const Text('编辑资料'),
            actions: [
              TextButton(
                onPressed: async.isLoading ? null : () => _save(u.id),
                child: const Text('保存'),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Center(
                child: AvatarPicker(
                  currentUrl: u.avatarUrl,
                  pickedFile: _pickedAvatar,
                  onPicked: (f) => setState(() => _pickedAvatar = f),
                ),
              ),
              const SizedBox(height: 24),
              TextField(
                controller: _nicknameCtrl,
                maxLength: 20,
                decoration: const InputDecoration(
                  labelText: '昵称',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _bioCtrl,
                maxLength: 200,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: '简介',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
