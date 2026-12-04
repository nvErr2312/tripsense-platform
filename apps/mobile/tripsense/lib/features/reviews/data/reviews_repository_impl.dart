import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/gateway_client.dart';
import '../../../core/network/json_read.dart';
import '../domain/community_review.dart';

final reviewsRepositoryProvider = Provider<ReviewsRepository>(
  (ref) => ReviewsRepositoryImpl(ref.watch(gatewayClientProvider)),
);

CommunityReview _review(Map<String, dynamic> json) {
  final author = readMap(json['author']);
  return CommunityReview(
    id: readString(json['id']),
    authorId: readString(author?['userId']),
    authorName: readString(author?['displayName']),
    authorAvatarUrl: readText(author?['avatarUrl']),
    rating: readInt(json['rating']) ?? 0,
    content: readString(json['content']),
    createdAt: readDate(json['createdAt']) ?? DateTime.now(),
    version: readInt(json['version']) ?? 0,
    isMine: readBool(json['ownedByCurrentUser']),
  );
}

class ReviewsRepositoryImpl implements ReviewsRepository {
  ReviewsRepositoryImpl(this._dio);

  final Dio _dio;

  String _path(String placeRef) =>
      '/api/social/places/${Uri.encodeComponent(placeRef)}/reviews';

  @override
  Future<ReviewsPage> list(String placeRef, {int size = 10}) =>
      guardApi(() async {
        final response = await _dio.get<Map<String, dynamic>>(
          _path(placeRef),
          queryParameters: {'page': 0, 'size': size},
        );
        final data = readMap(response.data?['data']) ?? const {};
        final summary = readMap(data['summary']);
        final mine = readMap(data['currentUserReview']);
        final items = [for (final r in readMaps(data['items'])) _review(r)];
        final total = readInt(data['totalElements']) ?? items.length;
        return ReviewsPage(
          items: items,
          averageRating: readDouble(summary?['averageRating']) ?? 0,
          reviewCount: readInt(summary?['reviewCount']) ?? total,
          mine: mine == null ? null : _review(mine),
          hasMore: total > items.length,
        );
      });

  @override
  Future<void> create(String placeRef, int rating, String content) => guardApi(
    () => _dio.post<Object?>(
      _path(placeRef),
      data: {'rating': rating, 'content': content.trim()},
    ),
  );

  @override
  Future<void> update(CommunityReview review, int rating, String content) =>
      guardApi(
        () => _dio.patch<Object?>(
          '/api/social/place-reviews/${Uri.encodeComponent(review.id)}',
          data: {
            'rating': rating,
            'content': content.trim(),
            'version': review.version,
          },
        ),
      );

  @override
  Future<void> delete(String reviewId) => guardApi(
    () => _dio.delete<Object?>(
      '/api/social/place-reviews/${Uri.encodeComponent(reviewId)}',
    ),
  );
}
