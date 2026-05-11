import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tong_xi/core/supabase_client.dart';
import 'package:tong_xi/features/rating/data/rating_model.dart';
import 'package:tong_xi/features/rating/data/rating_repository.dart';

/// Rating 仓储。
final ratingRepositoryProvider = Provider<RatingRepository>((ref) {
  return RatingRepository(client: supabase);
});

/// 当前登录用户对某场次的评分。
final myRatingProvider =
    FutureProvider.family<Rating?, String>((ref, sessionId) async {
  final repo = ref.watch(ratingRepositoryProvider);
  return repo.myRating(sessionId);
});

/// 主讲人近 10 场加权平均评分。
final hostAggregateRatingProvider =
    FutureProvider.family<double?, String>((ref, hostId) async {
  final repo = ref.watch(ratingRepositoryProvider);
  return repo.hostAggregateRating(hostId);
});
