import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tong_xi/core/supabase_client.dart';
import 'package:tong_xi/features/profile/data/user_model.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class ProfileRepository {
  const ProfileRepository();

  Future<UserModel> fetchById(String id) async {
    final row = await supabase.from('users').select().eq('id', id).single();
    return UserModel.fromMap(row);
  }

  Future<UserModel> updateProfile({
    required String id,
    String? nickname,
    String? bio,
    String? avatarUrl,
  }) async {
    final patch = <String, dynamic>{};
    if (nickname != null) patch['nickname'] = nickname;
    if (bio != null) patch['bio'] = bio;
    if (avatarUrl != null) patch['avatar_url'] = avatarUrl;

    final row = await supabase
        .from('users')
        .update(patch)
        .eq('id', id)
        .select()
        .single();
    return UserModel.fromMap(row);
  }

  /// 上传头像到 avatars/{user_id}/avatar.jpg。返回 public URL。
  Future<String> uploadAvatar({required String userId, required File file}) async {
    final path = '$userId/avatar.jpg';
    await supabase.storage.from('avatars').uploadBinary(
          path,
          await file.readAsBytes(),
          fileOptions: const FileOptions(upsert: true, contentType: 'image/jpeg'),
        );
    return supabase.storage.from('avatars').getPublicUrl(path);
  }
}

final profileRepositoryProvider = Provider<ProfileRepository>((ref) {
  return const ProfileRepository();
});

final profileByIdProvider =
    FutureProvider.family<UserModel, String>((ref, id) async {
  return ref.watch(profileRepositoryProvider).fetchById(id);
});
