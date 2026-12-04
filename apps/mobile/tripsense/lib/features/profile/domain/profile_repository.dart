import 'profile.dart';

/// All methods throw `AppFailure` (never raw Dio errors).
abstract interface class ProfileRepository {
  Future<UserProfile> load(String userId);

  Future<UserProfile> update(ProfileUpdate update);
}
