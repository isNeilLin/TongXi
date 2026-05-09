import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tong_xi/features/profile/data/profile_repository.dart';
import 'package:tong_xi/features/profile/data/user_model.dart';

class ProfileController extends AsyncNotifier<void> {
  @override
  Future<void> build() async {}

  Future<UserModel?> save({
    required String userId,
    required String nickname,
    required String? bio,
    required File? newAvatar,
  }) async {
    state = const AsyncLoading();
    final result = await AsyncValue.guard(() async {
      final repo = ref.read(profileRepositoryProvider);
      String? avatarUrl;
      if (newAvatar != null) {
        avatarUrl = await repo.uploadAvatar(userId: userId, file: newAvatar);
      }
      return repo.updateProfile(
        id: userId,
        nickname: nickname,
        bio: bio,
        avatarUrl: avatarUrl,
      );
    });
    state = const AsyncData(null);
    if (result.hasError) {
      state = AsyncError(result.error!, result.stackTrace ?? StackTrace.current);
      return null;
    }
    ref.invalidate(profileByIdProvider(userId));
    return result.value;
  }
}

final profileControllerProvider =
    AsyncNotifierProvider<ProfileController, void>(ProfileController.new);
