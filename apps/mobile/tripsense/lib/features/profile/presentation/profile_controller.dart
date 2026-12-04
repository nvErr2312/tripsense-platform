import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../collections/presentation/collections_controller.dart';
import '../data/profile_repository_impl.dart';
import '../domain/profile.dart';

/// Full profile of the signed-in user (bio, location). Null when signed out.
final profileProvider = FutureProvider.autoDispose<UserProfile?>((ref) {
  final userId = ref.watch(signedInUserIdProvider);
  if (userId == null) return null;
  return ref.read(profileRepositoryProvider).load(userId);
});
