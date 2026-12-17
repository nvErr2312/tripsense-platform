import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_failure.dart';
import '../../../core/network/gateway_client.dart';
import '../../notifications/data/push_registrar.dart';
import '../data/auth_repository_impl.dart';
import '../domain/app_user.dart';

/// Upper bound for restoring a session before showing the login screen.
const restoreTimeout = Duration(seconds: 30);

sealed class SessionState {
  const SessionState();
}

/// App just started; restoring the session from the refresh cookie.
final class SessionChecking extends SessionState {
  const SessionChecking();
}

/// The server could not be reached while restoring: the stored session may
/// still be valid, so offer a retry instead of the login screen.
final class SessionOffline extends SessionState {
  const SessionOffline();
}

final class SessionAuthenticated extends SessionState {
  const SessionAuthenticated(this.user);
  final AppUser user;
}

final class SessionUnauthenticated extends SessionState {
  const SessionUnauthenticated({this.roleBlocked = false});

  /// Signed in with an admin/moderator/partner account (web-only roles).
  final bool roleBlocked;
}

final sessionControllerProvider =
    NotifierProvider<SessionController, SessionState>(SessionController.new);

class SessionController extends Notifier<SessionState> {
  @override
  SessionState build() {
    ref.listen(sessionExpiryProvider, (_, _) => _expire());
    unawaited(_restore());
    return const SessionChecking();
  }

  /// Never leaves the app spinning: an unreachable server ends in
  /// [SessionOffline], any other failure in the signed-out state.
  Future<void> _restore() async {
    try {
      final user = await ref
          .read(authRepositoryProvider)
          .restoreSession()
          .timeout(restoreTimeout);
      state = user == null
          ? const SessionUnauthenticated()
          : await _accept(user);
    } on TimeoutException {
      state = const SessionOffline();
    } on AppFailure catch (e) {
      state =
          e.type == AppFailureType.network || e.type == AppFailureType.timeout
          ? const SessionOffline()
          : const SessionUnauthenticated();
    } catch (_) {
      state = const SessionUnauthenticated();
    }
  }

  Future<void> retryRestore() {
    state = const SessionChecking();
    return _restore();
  }

  /// Leaves the offline screen for the login screen.
  void giveUpRestore() => state = const SessionUnauthenticated();

  /// Throws [AppFailure] on bad credentials / network problems.
  Future<void> login({required String email, required String password}) async {
    final user = await ref
        .read(authRepositoryProvider)
        .login(email: email.trim(), password: password);
    state = await _accept(user);
  }

  /// Google sheet, then the backend. False when the traveler closed the sheet.
  Future<bool> loginWithGoogle() async {
    final user = await ref.read(authRepositoryProvider).loginWithGoogle();
    if (user == null) return false;
    state = await _accept(user);
    return true;
  }

  /// Apple sheet, then the backend. False when the traveler closed the sheet.
  Future<bool> loginWithApple() async {
    final user = await ref.read(authRepositoryProvider).loginWithApple();
    if (user == null) return false;
    state = await _accept(user);
    return true;
  }

  /// Clears the onboarding gate for the signed-in user (optionally renaming).
  void onboardingCompleted({String? displayName}) {
    final current = state;
    if (current is! SessionAuthenticated) return;
    final user = current.user;
    state = SessionAuthenticated(
      user.withProfile(
        name: displayName ?? user.name,
        avatarUrl: user.avatarUrl,
        onboardingRequired: false,
      ),
    );
  }

  /// Mirrors a saved profile into the signed-in user (header, greeting).
  void profileUpdated({String? displayName, String? avatarUrl}) {
    final current = state;
    if (current is! SessionAuthenticated) return;
    final user = current.user;
    state = SessionAuthenticated(
      user.withProfile(
        name: displayName,
        avatarUrl: avatarUrl ?? user.avatarUrl,
        onboardingRequired: user.onboardingRequired,
      ),
    );
  }

  Future<void> logout() async {
    // The device token is released first: that call still needs the session.
    final push = ref.read(pushRegistrarProvider);
    state = const SessionUnauthenticated();
    await push.unregister();
    await ref.read(authRepositoryProvider).logout();
  }

  /// Signs the user out of every device; stays signed in if it fails.
  Future<void> logoutAll() async {
    await ref.read(pushRegistrarProvider).unregister();
    await ref.read(authRepositoryProvider).logoutAll();
    state = const SessionUnauthenticated();
  }

  /// Applies the traveler-only rule; blocked roles are signed out again.
  Future<SessionState> _accept(AppUser user) async {
    if (user.isTraveler) return SessionAuthenticated(user);
    await ref.read(authRepositoryProvider).logout();
    return const SessionUnauthenticated(roleBlocked: true);
  }

  void _expire() {
    if (state is SessionAuthenticated) {
      state = const SessionUnauthenticated();
      // An expired session must not keep receiving this account's pushes.
      unawaited(ref.read(pushRegistrarProvider).unregister());
    }
  }
}
