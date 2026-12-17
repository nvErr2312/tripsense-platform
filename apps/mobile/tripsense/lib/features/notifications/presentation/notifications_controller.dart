import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../calendar/presentation/calendar_controller.dart';
import '../../chat/presentation/chat_controller.dart';
import '../../collections/presentation/collections_controller.dart';
import '../../trips/data/trips_repository_impl.dart';
import '../../trips/presentation/trips_controller.dart';
import '../data/notifications_repository_impl.dart';
import '../domain/notifications.dart';

/// All notifications; refreshed silently when chat changes arrive.
class NotificationsController extends AsyncNotifier<List<AppNotification>> {
  @override
  Future<List<AppNotification>> build() {
    if (ref.watch(signedInUserIdProvider) == null) {
      return Future.value(const []);
    }
    ref.listen(chatChangesProvider, (_, _) => _silentRefresh());
    return ref.read(notificationsRepositoryProvider).load();
  }

  /// Reloads without showing the loading state; keeps the list on failure.
  Future<void> reloadQuietly() => _silentRefresh();

  Future<void> _silentRefresh() async {
    try {
      state = AsyncData(await ref.read(notificationsRepositoryProvider).load());
    } on Object {
      // Keep what is on screen.
    }
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () => ref.read(notificationsRepositoryProvider).load(),
    );
  }

  void _replace(List<AppNotification> Function(List<AppNotification>) change) {
    final current = state.value;
    if (current != null) state = AsyncData(change(current));
  }

  /// Accepts or declines a pending trip invitation. Throws `AppFailure`.
  Future<void> respondInvitation(
    AppNotification notification, {
    required bool accept,
  }) async {
    final id = notification.invitationId;
    if (id == null) return;
    await ref
        .read(tripsRepositoryProvider)
        .respondInvitation(id, accept: accept);
    _replace(
      (items) => [
        for (final n in items)
          if (n.id != notification.id) n,
      ],
    );
    ref.invalidate(pendingInvitationsProvider);
    if (accept) {
      ref.invalidate(tripsControllerProvider);
      ref.invalidate(calendarTripsProvider);
    }
  }

  Future<void> markRead(AppNotification notification) async {
    if (notification.read) return;
    _replace(
      (items) => [
        for (final n in items) n.id == notification.id ? n.asRead() : n,
      ],
    );
    try {
      await ref.read(notificationsRepositoryProvider).markRead(notification);
    } on Object {
      await _silentRefresh();
    }
  }

  Future<void> markAllRead() async {
    _replace(
      (items) => [
        for (final n in items)
          switch (n.kind) {
            NotificationKind.tripInvitation || NotificationKind.chat => n,
            _ => n.asRead(),
          },
      ],
    );
    try {
      await ref.read(notificationsRepositoryProvider).markAllRead();
    } on Object {
      await _silentRefresh();
    }
  }
}

final notificationsControllerProvider =
    AsyncNotifierProvider<NotificationsController, List<AppNotification>>(
      NotificationsController.new,
    );

/// Number shown on the bell.
final notificationBadgeProvider = Provider<int>((ref) {
  final items = ref.watch(notificationsControllerProvider).value;
  return items == null ? 0 : unreadBadgeCount(items);
});
