import 'notifications.dart';

/// Every method throws `AppFailure` on error.
abstract interface class NotificationsRepository {
  /// Pending trip invitations, hotel notifications and the chat unread
  /// summary, newest first.
  Future<List<AppNotification>> load();

  Future<void> markHotelRead(String notificationId);

  Future<void> markAllHotelRead();
}
