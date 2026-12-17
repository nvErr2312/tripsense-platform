import 'notifications.dart';

/// Every method throws `AppFailure` on error.
abstract interface class NotificationsRepository {
  /// Activity, pending trip invitations, booking updates and the chat unread
  /// summary, newest first.
  Future<List<AppNotification>> load();

  /// Marks a stored notification read. Invitations and the chat summary clear
  /// by being answered or read, so they are ignored here.
  Future<void> markRead(AppNotification notification);

  Future<void> markAllRead();
}
