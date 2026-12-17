package fu.tripsense.socialservice.notification;

import java.util.Locale;
import java.util.Map;

/** Lock-screen wording of each notification type, in Vietnamese or English. */
final class PushText {
  private PushText() {}

  static String body(
      String type, String locale, String actor, int actorCount, Map<String, String> params) {
    boolean en = locale != null && locale.toLowerCase(Locale.ROOT).startsWith("en");
    String who = actor == null || actor.isBlank() ? (en ? "Someone" : "Ai đó") : actor;
    if (actorCount > 1) {
      int others = actorCount - 1;
      who +=
          en
              ? " and " + others + (others == 1 ? " other" : " others")
              : " và " + others + " người khác";
    }
    String trip = params.getOrDefault("tripName", en ? "your trip" : "chuyến đi của bạn");
    return switch (type) {
      case "POST_LIKED" -> who + (en ? " liked your post" : " đã thích bài viết của bạn");
      case "POST_COMMENTED" ->
          who + (en ? " commented on your post" : " đã bình luận bài viết của bạn");
      case "COMMENT_REPLIED" ->
          who + (en ? " replied to your comment" : " đã trả lời bình luận của bạn");
      case "COMMENT_LIKED" -> who + (en ? " liked your comment" : " đã thích bình luận của bạn");
      case "USER_FOLLOWED" -> who + (en ? " started following you" : " đã bắt đầu theo dõi bạn");
      case "FOLLOWED_USER_POSTED" -> who + (en ? " shared a new post" : " vừa đăng bài mới");
      case "TRIP_INVITED" -> (en ? "You are invited to " : "Bạn được mời tham gia ") + trip;
      case "TRIP_MEMBER_JOINED" -> who + (en ? " joined " : " đã tham gia ") + trip;
      case "TRIP_ITINERARY_CHANGED" ->
          who + (en ? " updated the itinerary of " : " đã cập nhật lịch trình ") + trip;
      case "TRIP_ITEM_COMMENTED" ->
          who + (en ? " commented on the itinerary of " : " đã bình luận trong lịch trình ") + trip;
      case "TRIP_EXPENSE_ADDED" ->
          who + (en ? " added an expense to " : " đã thêm khoản chi vào ") + trip;
      case "TRIP_EXPENSE_COMMENTED" ->
          who + (en ? " commented on an expense in " : " đã bình luận khoản chi trong ") + trip;
      case "BOOKING_UPDATED" ->
          en ? "One of your bookings has an update" : "Đơn đặt chỗ của bạn có cập nhật mới";
      default -> en ? "You have a new notification" : "Bạn có thông báo mới";
    };
  }
}
