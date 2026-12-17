package fu.tripsense.socialservice.notification;

import java.util.Collection;
import java.util.List;
import java.util.Map;
import java.util.UUID;

/**
 * One thing that happened and the people who should hear about it.
 *
 * @param persist false for events that already have their own list (bookings, invitations);
 *     those only raise the in-app banner and the push
 * @param push false keeps the notification in-app only
 */
public record NotificationCommand(
    String type,
    NotificationCategory category,
    UUID actorId,
    Collection<UUID> recipientIds,
    Collection<String> recipientEmails,
    String targetKind,
    UUID targetId,
    Map<String, String> params,
    String dedupeKey,
    boolean persist,
    boolean push) {

  public NotificationCommand {
    recipientIds = recipientIds == null ? List.of() : List.copyOf(recipientIds);
    recipientEmails = recipientEmails == null ? List.of() : List.copyOf(recipientEmails);
    params = params == null ? Map.of() : Map.copyOf(params);
  }

  public static NotificationCommand stored(
      String type,
      NotificationCategory category,
      UUID actorId,
      UUID recipientId,
      String targetKind,
      UUID targetId,
      Map<String, String> params,
      String dedupeKey) {
    return new NotificationCommand(
        type, category, actorId, List.of(recipientId), List.of(), targetKind, targetId, params,
        dedupeKey, true, true);
  }
}
