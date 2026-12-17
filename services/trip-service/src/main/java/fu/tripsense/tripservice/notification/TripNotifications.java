package fu.tripsense.tripservice.notification;

import com.fasterxml.jackson.core.JsonProcessingException;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.util.Collection;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.transaction.support.TransactionSynchronizationManager;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Component;

/**
 * Records user-facing notifications in the outbox. Call inside the transaction that made the
 * change; {@link TripNotificationDispatcher} delivers them to social-service afterwards.
 */
@Component
@RequiredArgsConstructor
@Slf4j
public class TripNotifications {
  private final JdbcTemplate db;
  private final ObjectMapper json;

  /** Tells the owner and every member of the trip except the actor. */
  public void tripActivity(String type, UUID tripId, UUID actorId, String dedupeKey) {
    safely(type, () -> recordTripActivity(type, tripId, actorId, dedupeKey));
  }

  // A notification that cannot be recorded must not roll back the edit, expense or booking.
  private void safely(String type, Runnable action) {
    boolean inTransaction = TransactionSynchronizationManager.isActualTransactionActive();
    if (inTransaction) db.execute("SAVEPOINT trip_notification");
    try {
      action.run();
      if (inTransaction) db.execute("RELEASE SAVEPOINT trip_notification");
    } catch (RuntimeException e) {
      if (inTransaction) db.execute("ROLLBACK TO SAVEPOINT trip_notification");
      log.warn("Notification not recorded type={} cause={}", type, e.getClass().getSimpleName());
    }
  }

  private void recordTripActivity(String type, UUID tripId, UUID actorId, String dedupeKey) {
    List<UUID> recipients =
        db.queryForList(
            """
            SELECT user_id FROM trip_members WHERE trip_id = ? AND user_id <> ?
            UNION
            SELECT owner_user_id FROM trips WHERE id = ? AND owner_user_id <> ?
            """,
            UUID.class,
            tripId,
            actorId,
            tripId,
            actorId);
    if (recipients.isEmpty()) return;
    enqueue(
        type, "TRIPS", actorId, recipients, List.of(), "TRIP", tripId, tripParams(tripId),
        dedupeKey, true);
  }

  /** Invitations already appear in the invitee's pending list, so this is banner and push only. */
  public void invited(String inviteeEmail, UUID inviterId, UUID tripId, UUID invitationId) {
    safely(
        "TRIP_INVITED",
        () ->
            enqueue(
                "TRIP_INVITED", "TRIPS", inviterId, List.of(), List.of(inviteeEmail), "INVITATION",
                invitationId, tripParams(tripId), "invite:" + invitationId, false));
  }

  /** Bookings keep their own notification tables, so this is banner and push only. */
  public void booking(UUID recipientId, String targetKind, String dedupeKey) {
    safely(
        "BOOKING_UPDATED",
        () ->
            enqueue(
                "BOOKING_UPDATED", "BOOKINGS", null, List.of(recipientId), List.of(), targetKind,
                null, Map.of(), dedupeKey, false));
  }

  private Map<String, String> tripParams(UUID tripId) {
    List<String> names =
        db.queryForList("SELECT name FROM trips WHERE id = ?", String.class, tripId);
    return names.isEmpty() || names.getFirst() == null
        ? Map.of()
        : Map.of("tripName", names.getFirst());
  }

  private void enqueue(
      String type,
      String category,
      UUID actorId,
      Collection<UUID> recipientIds,
      Collection<String> recipientEmails,
      String targetKind,
      UUID targetId,
      Map<String, String> params,
      String dedupeKey,
      boolean persist) {
    Map<String, Object> payload = new HashMap<>();
    payload.put("type", type);
    payload.put("category", category);
    payload.put("actorId", actorId);
    payload.put("recipientIds", recipientIds);
    payload.put("recipientEmails", recipientEmails);
    payload.put("targetKind", targetKind);
    payload.put("targetId", targetId);
    payload.put("params", params);
    payload.put("dedupeKey", dedupeKey);
    payload.put("persist", persist);
    payload.put("push", true);
    try {
      db.update(
          """
          INSERT INTO trip_notification_outbox (id, dedupe_key, payload)
          VALUES (?, ?, ?::jsonb) ON CONFLICT (dedupe_key) DO NOTHING
          """,
          UUID.randomUUID(),
          dedupeKey,
          json.writeValueAsString(payload));
    } catch (JsonProcessingException e) {
      throw new IllegalStateException("Notification payload is not serializable", e);
    }
  }
}
