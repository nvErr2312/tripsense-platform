import 'package:flutter/widgets.dart';

import '../../../app/routes.dart';
import '../../../core/ui/app_icons.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../domain/notifications.dart';

final _uuid = RegExp(
  r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
);

/// Where a tap on a notification goes. Built from a known target kind and a
/// validated id, never from a URL supplied by the server or a push payload.
String notificationLocation({String? type, String? targetKind, String? targetId}) {
  final id = targetId != null && _uuid.hasMatch(targetId) ? targetId : null;
  return switch ((targetKind, id)) {
    ('CONVERSATION', final String id) => Routes.chatThread(id),
    ('CONVERSATION', null) => Routes.chat,
    ('POST', final String id) => Routes.communityPost(id),
    ('USER', final String id) => Routes.communityUser(id),
    ('TRIP', final String id)
        when type == 'TRIP_EXPENSE_ADDED' || type == 'TRIP_EXPENSE_COMMENTED' =>
      Routes.tripBudget(id),
    ('TRIP', final String id) => Routes.trip(id),
    ('HOTEL_BOOKING' || 'PARTNER_BOOKING', _) => Routes.reservations,
    _ => Routes.notifications,
  };
}

String locationOf(AppNotification n) => switch (n.kind) {
  NotificationKind.chat => Routes.chat,
  NotificationKind.tripInvitation => Routes.notifications,
  NotificationKind.partner => Routes.reservations,
  NotificationKind.hotel =>
    (n.eventType ?? '').startsWith('BOOKING_') &&
            n.targetId != null &&
            _uuid.hasMatch(n.targetId!)
        ? Routes.hotelBooking(n.targetId!)
        : Routes.reservations,
  NotificationKind.activity => notificationLocation(
    type: n.eventType,
    targetKind: n.targetKind,
    targetId: n.targetId,
  ),
};

/// The sentence shown for an activity notification.
String activityText(AppLocalizations l10n, AppNotification n) {
  final name = n.actorName ?? l10n.notifWhoUnknown;
  final who = n.actorCount > 1
      ? l10n.notifWhoOthers(name, n.actorCount - 1)
      : name;
  final trip = n.params['tripName'] ?? l10n.notifYourTrip;
  return switch (n.eventType) {
    'POST_LIKED' => l10n.notifPostLiked(who),
    'POST_COMMENTED' => l10n.notifPostCommented(who),
    'COMMENT_REPLIED' => l10n.notifCommentReplied(who),
    'COMMENT_LIKED' => l10n.notifCommentLiked(who),
    'USER_FOLLOWED' => l10n.notifUserFollowed(who),
    'FOLLOWED_USER_POSTED' => l10n.notifFollowedPosted(who),
    'TRIP_INVITED' => l10n.notifTripInvited(trip),
    'TRIP_MEMBER_JOINED' => l10n.notifTripJoined(who, trip),
    'TRIP_ITINERARY_CHANGED' => l10n.notifTripItinerary(who, trip),
    'TRIP_ITEM_COMMENTED' => l10n.notifTripItemComment(who, trip),
    'TRIP_EXPENSE_ADDED' => l10n.notifTripExpense(who, trip),
    'TRIP_EXPENSE_COMMENTED' => l10n.notifTripExpenseComment(who, trip),
    'BOOKING_UPDATED' => l10n.notifBookingUpdated,
    _ => l10n.notifGeneric,
  };
}

IconData activityIcon(AppNotification n) => switch (n.category) {
  'MESSAGES' => AppIcons.chatCircle,
  'COMMUNITY' => AppIcons.heart,
  'TRIPS' => AppIcons.suitcaseRolling,
  'BOOKINGS' => AppIcons.buildings,
  _ => AppIcons.bell,
};
