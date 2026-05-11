import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tong_xi/core/supabase_client.dart';
import 'package:tong_xi/features/auth/data/auth_repository.dart';

class FollowRepository {
  const FollowRepository();

  /// 关注某主讲人。幂等：唯一约束 (follower_id, host_id) 冲突时 swallow。
  Future<void> follow(String hostId) async {
    final me = supabase.auth.currentUser;
    if (me == null) {
      throw StateError('Must be signed in to follow');
    }
    if (me.id == hostId) {
      throw ArgumentError('Cannot follow self');
    }
    await supabase.from('follows').upsert(
      {'follower_id': me.id, 'host_id': hostId},
      onConflict: 'follower_id,host_id',
      ignoreDuplicates: true,
    );
  }

  /// 取关。幂等：不存在时也不报错。
  Future<void> unfollow(String hostId) async {
    final me = supabase.auth.currentUser;
    if (me == null) {
      throw StateError('Must be signed in to unfollow');
    }
    await supabase
        .from('follows')
        .delete()
        .eq('follower_id', me.id)
        .eq('host_id', hostId);
  }

  /// 当前用户是否关注了 hostId。未登录返回 false。
  Future<bool> isFollowing(String hostId) async {
    final me = supabase.auth.currentUser;
    if (me == null) return false;
    final rows = await supabase
        .from('follows')
        .select('id')
        .eq('follower_id', me.id)
        .eq('host_id', hostId)
        .limit(1);
    return (rows as List).isNotEmpty;
  }

  /// hostId 的粉丝数。
  Future<int> followerCount(String hostId) async {
    final res = await supabase
        .from('follows')
        .select('id')
        .eq('host_id', hostId)
        .count();
    return res.count;
  }

  /// userId 关注的人数（following count）。
  Future<int> followingCount(String userId) async {
    final res = await supabase
        .from('follows')
        .select('id')
        .eq('follower_id', userId)
        .count();
    return res.count;
  }

  /// 当前用户关注的所有 host_id。未登录返回空列表。
  Future<List<String>> hostsIFollow() async {
    final me = supabase.auth.currentUser;
    if (me == null) return const [];
    final rows = await supabase
        .from('follows')
        .select('host_id')
        .eq('follower_id', me.id);
    return [
      for (final r in rows as List) r['host_id'] as String,
    ];
  }

  /// hostId 的全部粉丝 user_id 列表。
  Future<List<String>> followersOf(String hostId) async {
    final rows = await supabase
        .from('follows')
        .select('follower_id')
        .eq('host_id', hostId)
        .order('created_at', ascending: false);
    return [
      for (final r in rows as List) r['follower_id'] as String,
    ];
  }

  /// userId 关注的全部 host_id 列表。
  Future<List<String>> followingOf(String userId) async {
    final rows = await supabase
        .from('follows')
        .select('host_id')
        .eq('follower_id', userId)
        .order('created_at', ascending: false);
    return [
      for (final r in rows as List) r['host_id'] as String,
    ];
  }
}

final followRepositoryProvider = Provider<FollowRepository>((ref) {
  // 通过 ref.watch(authRepositoryProvider) 确保 auth 层存在；repository 本身无依赖状态
  ref.watch(authRepositoryProvider);
  return const FollowRepository();
});
