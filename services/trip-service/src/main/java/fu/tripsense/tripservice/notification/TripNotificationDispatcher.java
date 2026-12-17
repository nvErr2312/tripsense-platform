package fu.tripsense.tripservice.notification;

import java.time.Duration;
import java.util.List;
import java.util.UUID;
import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.MediaType;
import org.springframework.http.client.SimpleClientHttpRequestFactory;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;
import org.springframework.web.client.RestClient;

/** Delivers outbox rows to social-service, with backoff. Idle until the service key is set. */
@Component
@Slf4j
public class TripNotificationDispatcher {
  private static final int MIN_KEY_LENGTH = 32;
  private static final int MAX_ATTEMPTS = 8;

  private record Pending(UUID id, String payload) {}

  private final JdbcTemplate db;
  private final RestClient client;
  private final String serviceKey;

  public TripNotificationDispatcher(
      JdbcTemplate db,
      @Value("${social-service.url:http://localhost:8086}") String socialServiceUrl,
      @Value("${social-service.import-internal-key:}") String serviceKey) {
    this.db = db;
    this.serviceKey = serviceKey;
    var factory = new SimpleClientHttpRequestFactory();
    factory.setConnectTimeout(Duration.ofSeconds(2));
    factory.setReadTimeout(Duration.ofSeconds(5));
    this.client = RestClient.builder().baseUrl(socialServiceUrl).requestFactory(factory).build();
  }

  @Scheduled(fixedDelayString = "${trip-notifications.dispatch-delay-ms:2000}")
  public void dispatch() {
    if (serviceKey == null || serviceKey.length() < MIN_KEY_LENGTH) return;
    List<Pending> batch;
    try {
      // The lease on next_attempt keeps a second instance off these rows while HTTP runs.
      batch =
          db.query(
              """
              UPDATE trip_notification_outbox SET next_attempt = now() + interval '1 minute'
              WHERE id IN (
                SELECT id FROM trip_notification_outbox
                WHERE next_attempt <= now() ORDER BY next_attempt LIMIT 20
                FOR UPDATE SKIP LOCKED)
              RETURNING id, payload::text
              """,
              (rs, n) -> new Pending(rs.getObject(1, UUID.class), rs.getString(2)));
    } catch (RuntimeException e) {
      log.warn("Notification outbox unavailable type={}", e.getClass().getSimpleName());
      return;
    }
    for (Pending row : batch) {
      try {
        client
            .post()
            .uri("/internal/notifications")
            .header("X-TripSense-Service-Auth", serviceKey)
            .contentType(MediaType.APPLICATION_JSON)
            .body(row.payload())
            .retrieve()
            .toBodilessEntity();
        db.update("DELETE FROM trip_notification_outbox WHERE id = ?", row.id());
      } catch (RuntimeException e) {
        log.warn("Notification delivery failed id={} type={}", row.id(), e.getClass().getSimpleName());
        db.update(
            """
            UPDATE trip_notification_outbox
            SET attempts = attempts + 1,
                next_attempt = now() + least(3600, power(2, attempts + 1) * 15) * interval '1 second'
            WHERE id = ?
            """,
            row.id());
        db.update(
            "DELETE FROM trip_notification_outbox WHERE id = ? AND attempts >= ?",
            row.id(),
            MAX_ATTEMPTS);
      }
    }
  }
}
