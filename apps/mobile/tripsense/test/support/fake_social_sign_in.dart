import 'package:trip/features/auth/data/social_sign_in.dart';

/// Scripted native sheets: null means "the traveler closed it".
class FakeSocialSignIn implements SocialSignIn {
  String? google = 'google-id-token';
  AppleSignInResult? appleResult = const AppleSignInResult(
    identityToken: 'apple-token',
    nonce: 'raw-nonce',
    givenName: 'Alex',
    familyName: 'Traveler',
  );
  Object? error;

  @override
  bool appleAvailable = true;

  @override
  Future<String?> googleIdToken() async {
    if (error != null) throw error!;
    return google;
  }

  @override
  Future<AppleSignInResult?> apple() async {
    if (error != null) throw error!;
    return appleResult;
  }
}
