package fu.tripsense.socialservice.notification;

import com.fasterxml.jackson.annotation.JsonInclude;
import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.UUID;

public final class NotificationDtos {
  private NotificationDtos() {}

  public record Actor(UUID id, String displayName, String avatarUrl) {}

  public record Target(String kind, UUID id) {}

  @JsonInclude(JsonInclude.Include.NON_NULL)
  public record Item(
      UUID id,
      String type,
      String category,
      Actor actor,
      int actorCount,
      Target target,
      Map<String, String> params,
      // ISO-8601 text: the SSE payload is serialized outside Spring MVC's date settings.
      String readAt,
      String createdAt) {}

  public record Page(List<Item> items, String nextCursor) {}

  public record UnreadCount(long count) {}

  public record Preferences(boolean messages, boolean community, boolean trips, boolean bookings) {
    public static final Preferences DEFAULTS = new Preferences(true, true, true, true);

    boolean allows(NotificationCategory category) {
      return switch (category) {
        case MESSAGES -> messages;
        case COMMUNITY -> community;
        case TRIPS -> trips;
        case BOOKINGS -> bookings;
      };
    }
  }

  public record DeviceRegistration(String token, String platform, String locale) {}

  public record DeviceRemoval(String token) {}

  static String iso(Instant value) {
    return value == null ? null : value.toString();
  }
}
