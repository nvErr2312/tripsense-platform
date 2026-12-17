package fu.tripsense.socialservice.notification;

import static fu.tripsense.socialservice.notification.NotificationDtos.iso;

import com.fasterxml.jackson.core.type.TypeReference;
import com.fasterxml.jackson.databind.ObjectMapper;
import fu.tripsense.socialservice.client.PublicProfileClientResponse;
import fu.tripsense.socialservice.client.UserPublicProfileClient;
import fu.tripsense.socialservice.exception.SocialException;
import fu.tripsense.socialservice.notification.NotificationDtos.Actor;
import fu.tripsense.socialservice.notification.NotificationDtos.DeviceRegistration;
import fu.tripsense.socialservice.notification.NotificationDtos.Item;
import fu.tripsense.socialservice.notification.NotificationDtos.Page;
import fu.tripsense.socialservice.notification.NotificationDtos.Preferences;
import fu.tripsense.socialservice.notification.NotificationDtos.Target;
import fu.tripsense.socialservice.security.AuthenticatedUser;
import jakarta.annotation.PreDestroy;
import java.nio.charset.StandardCharsets;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.sql.Timestamp;
import java.time.Instant;
import java.util.*;
import java.util.concurrent.*;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.support.TransactionSynchronization;
import org.springframework.transaction.support.TransactionSynchronizationManager;

/** The notification inbox: stores events, then raises the in-app banner and the push. */
@Service
@RequiredArgsConstructor
@Slf4j
public class NotificationService {
  private static final int MAX_FOLLOWER_FAN_OUT = 5000;
  private static final int MAX_PAGE_SIZE = 50;

  private record Stored(UUID id, int actorCount, boolean push) {}

  private record Row(
      UUID id,
      String type,
      String category,
      UUID actorId,
      int actorCount,
      String targetKind,
      UUID targetId,
      Map<String, String> params,
      Instant readAt,
      Instant createdAt) {}

  private final JdbcTemplate db;
  private final ObjectMapper json;
  private final UserPublicProfileClient profiles;
  private final NotificationRealtime realtime;
  private final PushSender push;

  // Profile lookups, Redis and FCM are network calls: they stay off the request thread.
  private final ExecutorService dispatcher =
      new ThreadPoolExecutor(
          2,
          2,
          60,
          TimeUnit.SECONDS,
          new LinkedBlockingQueue<>(10_000),
          new ThreadPoolExecutor.DiscardPolicy());

  @PreDestroy
  void shutdown() {
    dispatcher.shutdown();
  }

  /**
   * Joins the caller's transaction, so a rolled-back like or comment leaves no notification. A
   * failure here is rolled back to a savepoint and never fails the like or comment itself.
   */
  public void notify(NotificationCommand command) {
    boolean inTransaction = TransactionSynchronizationManager.isActualTransactionActive();
    if (inTransaction) db.execute("SAVEPOINT app_notification");
    try {
      deliverAll(command);
      if (inTransaction) db.execute("RELEASE SAVEPOINT app_notification");
    } catch (RuntimeException e) {
      if (inTransaction) db.execute("ROLLBACK TO SAVEPOINT app_notification");
      log.warn("Notification not recorded type={} cause={}", command.type(), e.getClass().getSimpleName());
    }
  }

  private void deliverAll(NotificationCommand command) {
    Set<UUID> recipients = new LinkedHashSet<>(command.recipientIds());
    for (String email : command.recipientEmails()) {
      recipients.addAll(
          db.queryForList(
              "SELECT user_id FROM notification_user_emails WHERE email = ?",
              UUID.class,
              email.trim().toLowerCase(Locale.ROOT)));
    }
    if (command.actorId() != null) recipients.remove(command.actorId());
    for (UUID recipient : recipients) {
      if (command.actorId() != null && blocked(recipient, command.actorId())) continue;
      deliver(command, recipient);
    }
  }

  private void deliver(NotificationCommand command, UUID recipient) {
    boolean allowed = preferences(recipient).allows(command.category());
    Stored stored;
    if (command.persist()) {
      stored = store(command, recipient);
      if (stored == null) return;
    } else {
      if (!allowed) return;
      UUID id =
          UUID.nameUUIDFromBytes(
              (recipient + ":" + command.dedupeKey()).getBytes(StandardCharsets.UTF_8));
      stored = new Stored(id, 1, true);
    }
    boolean shouldPush = allowed && command.push() && stored.push();
    Stored result = stored;
    afterCommit(
        () -> {
          Item item =
              new Item(
                  result.id(),
                  command.type(),
                  command.category().name(),
                  actor(command.actorId(), profileMap(command.actorId())),
                  result.actorCount(),
                  new Target(command.targetKind(), command.targetId()),
                  command.params(),
                  null,
                  iso(Instant.now()));
          realtime.publish(recipient, item, !allowed);
          if (shouldPush) push.send(recipient, item);
        });
  }

  /** Returns null when this actor was already counted for this key (like, unlike, like). */
  private Stored store(NotificationCommand command, UUID recipient) {
    String actor = text(command.actorId());
    List<Stored> rows =
        db.query(
            """
            INSERT INTO app_notifications AS n
              (id, recipient_id, actor_id, actor_ids, type, category, target_kind, target_id, params, dedupe_key)
            VALUES (?, ?, ?::uuid,
                    CASE WHEN ?::uuid IS NULL THEN '{}'::uuid[] ELSE ARRAY[?::uuid] END,
                    ?, ?, ?, ?::uuid, ?::jsonb, ?)
            ON CONFLICT (recipient_id, dedupe_key) DO UPDATE
              SET actor_id = EXCLUDED.actor_id,
                  actor_ids = n.actor_ids || EXCLUDED.actor_ids,
                  params = EXCLUDED.params,
                  read_at = NULL,
                  created_at = now()
              WHERE EXCLUDED.actor_id IS NOT NULL AND NOT (EXCLUDED.actor_id = ANY(n.actor_ids))
            RETURNING id, cardinality(actor_ids) AS actors,
                      (pushed_at IS NULL OR pushed_at < now() - interval '10 minutes') AS push
            """,
            (rs, n) ->
                new Stored(
                    rs.getObject("id", UUID.class),
                    Math.max(1, rs.getInt("actors")),
                    rs.getBoolean("push")),
            UUID.randomUUID(),
            recipient,
            actor,
            actor,
            actor,
            command.type(),
            command.category().name(),
            command.targetKind(),
            text(command.targetId()),
            writeParams(command.params()),
            command.dedupeKey());
    if (rows.isEmpty()) return null;
    Stored stored = rows.getFirst();
    if (stored.push() && command.push()) {
      db.update("UPDATE app_notifications SET pushed_at = now() WHERE id = ?", stored.id());
    }
    return stored;
  }

  /** Puts a new public post in the inbox of the author's followers. In-app only, no push. */
  public void notifyFollowersOfPost(UUID authorId, UUID postId, String postType) {
    afterCommit(
        () -> {
          List<UUID> followers =
              db.queryForList(
                  "SELECT follower_user_id FROM social_user_follows WHERE followed_user_id = ? LIMIT ?",
                  UUID.class,
                  authorId,
                  MAX_FOLLOWER_FAN_OUT);
          if (followers.isEmpty()) return;
          notify(
              new NotificationCommand(
                  "FOLLOWED_USER_POSTED",
                  NotificationCategory.COMMUNITY,
                  authorId,
                  followers,
                  List.of(),
                  "POST",
                  postId,
                  Map.of("postType", postType),
                  "post:" + postId,
                  true,
                  false));
        });
  }

  /**
   * Raises the in-app banner for a chat message. Chat keeps its own unread counter and push.
   *
   * @return false when the recipient switched message notifications off
   */
  public boolean announceChatMessage(
      UUID recipient, String senderName, String preview, UUID conversationId) {
    boolean allowed = preferences(recipient).messages();
    Map<String, String> params = new HashMap<>();
    if (preview != null) params.put("preview", excerpt(preview));
    realtime.publish(
        recipient,
        new Item(
            UUID.randomUUID(),
            "CHAT_MESSAGE",
            NotificationCategory.MESSAGES.name(),
            new Actor(null, senderName, null),
            1,
            new Target("CONVERSATION", conversationId),
            params,
            null,
            iso(Instant.now())),
        !allowed);
    return allowed;
  }

  public Page list(UUID user, String cursor, int requestedLimit) {
    int limit = Math.max(1, Math.min(requestedLimit, MAX_PAGE_SIZE));
    Instant before = null;
    UUID beforeId = null;
    if (cursor != null && !cursor.isBlank()) {
      try {
        String[] parts =
            new String(Base64.getUrlDecoder().decode(cursor), StandardCharsets.UTF_8).split("\\|");
        before = Instant.parse(parts[0]);
        beforeId = UUID.fromString(parts[1]);
      } catch (RuntimeException e) {
        throw new SocialException(HttpStatus.BAD_REQUEST, "INVALID_CURSOR", "Invalid cursor");
      }
    }
    String select =
        "SELECT *, cardinality(actor_ids) AS actors FROM app_notifications WHERE recipient_id = ?";
    String order = " ORDER BY created_at DESC, id DESC LIMIT ?";
    List<Row> rows =
        before == null
            ? db.query(select + order, this::row, user, limit + 1)
            : db.query(
                select + " AND (created_at, id) < (?, ?)" + order,
                this::row,
                user,
                Timestamp.from(before),
                beforeId,
                limit + 1);
    boolean more = rows.size() > limit;
    if (more) rows = rows.subList(0, limit);
    Set<UUID> actorIds = new HashSet<>();
    rows.forEach(r -> Optional.ofNullable(r.actorId()).ifPresent(actorIds::add));
    Map<UUID, PublicProfileClientResponse> found =
        actorIds.isEmpty() ? Map.of() : profiles.fetchPublicProfiles(actorIds);
    List<Item> items =
        rows.stream()
            .map(
                r ->
                    new Item(
                        r.id(),
                        r.type(),
                        r.category(),
                        actor(r.actorId(), found),
                        r.actorCount(),
                        new Target(r.targetKind(), r.targetId()),
                        r.params(),
                        iso(r.readAt()),
                        iso(r.createdAt())))
            .toList();
    String next = null;
    if (more) {
      Row last = rows.getLast();
      next =
          Base64.getUrlEncoder()
              .withoutPadding()
              .encodeToString(
                  (last.createdAt() + "|" + last.id()).getBytes(StandardCharsets.UTF_8));
    }
    return new Page(items, next);
  }

  public long unreadCount(UUID user) {
    Long count =
        db.queryForObject(
            "SELECT count(*) FROM app_notifications WHERE recipient_id = ? AND read_at IS NULL",
            Long.class,
            user);
    return count == null ? 0 : count;
  }

  public void markRead(UUID user, UUID id) {
    int updated =
        db.update(
            "UPDATE app_notifications SET read_at = COALESCE(read_at, now()) WHERE id = ? AND recipient_id = ?",
            id,
            user);
    if (updated == 0) {
      throw new SocialException(
          HttpStatus.NOT_FOUND, "NOTIFICATION_NOT_FOUND", "Notification not found");
    }
  }

  public void markAllRead(UUID user) {
    db.update(
        "UPDATE app_notifications SET read_at = now() WHERE recipient_id = ? AND read_at IS NULL",
        user);
  }

  public Preferences preferences(UUID user) {
    List<Preferences> rows =
        db.query(
            "SELECT messages, community, trips, bookings FROM notification_preferences WHERE user_id = ?",
            (rs, n) ->
                new Preferences(
                    rs.getBoolean(1), rs.getBoolean(2), rs.getBoolean(3), rs.getBoolean(4)),
            user);
    return rows.isEmpty() ? Preferences.DEFAULTS : rows.getFirst();
  }

  public Preferences updatePreferences(UUID user, Preferences value) {
    db.update(
        """
        INSERT INTO notification_preferences (user_id, messages, community, trips, bookings)
        VALUES (?, ?, ?, ?, ?)
        ON CONFLICT (user_id) DO UPDATE
          SET messages = EXCLUDED.messages, community = EXCLUDED.community,
              trips = EXCLUDED.trips, bookings = EXCLUDED.bookings
        """,
        user,
        value.messages(),
        value.community(),
        value.trips(),
        value.bookings());
    return value;
  }

  public void rememberEmail(AuthenticatedUser user) {
    if (user.email() == null || user.email().isBlank()) return;
    db.update(
        """
        INSERT INTO notification_user_emails (user_id, email) VALUES (?, ?)
        ON CONFLICT (user_id) DO UPDATE SET email = EXCLUDED.email
        """,
        user.id(),
        user.email().trim().toLowerCase(Locale.ROOT));
  }

  public void registerDevice(AuthenticatedUser user, DeviceRegistration request) {
    String token = request == null || request.token() == null ? "" : request.token().trim();
    String platform = request == null || request.platform() == null ? "" : request.platform();
    if (token.isEmpty()
        || token.length() > 4096
        || !(platform.equals("IOS") || platform.equals("ANDROID"))) {
      throw new SocialException(
          HttpStatus.BAD_REQUEST,
          "INVALID_DEVICE",
          "A token and platform IOS or ANDROID are required");
    }
    String locale = request.locale() != null && request.locale().startsWith("en") ? "en" : "vi";
    db.update(
        """
        INSERT INTO chat_fcm_tokens (user_id, fcm_token, device_type, locale, last_seen_at, created_at)
        VALUES (?, ?, ?, ?, now(), now())
        ON CONFLICT (fcm_token) DO UPDATE
          SET user_id = EXCLUDED.user_id, device_type = EXCLUDED.device_type,
              locale = EXCLUDED.locale, last_seen_at = now()
        """,
        user.id(),
        token,
        platform,
        locale);
    rememberEmail(user);
  }

  public void removeDevice(UUID user, String token) {
    if (token == null || token.isBlank()) return;
    db.update(
        "DELETE FROM chat_fcm_tokens WHERE user_id = ? AND fcm_token = ?", user, token.trim());
  }

  private boolean blocked(UUID a, UUID b) {
    Integer count =
        db.queryForObject(
            "SELECT count(*) FROM chat_blocks WHERE (blocker_id=? AND blocked_id=?) OR (blocker_id=? AND blocked_id=?)",
            Integer.class,
            a,
            b,
            b,
            a);
    return count != null && count > 0;
  }

  private Map<UUID, PublicProfileClientResponse> profileMap(UUID actorId) {
    return actorId == null ? Map.of() : profiles.fetchPublicProfiles(List.of(actorId));
  }

  private Actor actor(UUID id, Map<UUID, PublicProfileClientResponse> found) {
    if (id == null) return null;
    PublicProfileClientResponse profile = found.get(id);
    return profile == null
        ? new Actor(id, null, null)
        : new Actor(id, profile.displayName(), profile.avatarUrl());
  }

  private void afterCommit(Runnable action) {
    Runnable guarded =
        () -> {
          try {
            action.run();
          } catch (RuntimeException e) {
            log.warn("Notification dispatch failed type={}", e.getClass().getSimpleName());
          }
        };
    if (TransactionSynchronizationManager.isSynchronizationActive()) {
      TransactionSynchronizationManager.registerSynchronization(
          new TransactionSynchronization() {
            @Override
            public void afterCommit() {
              dispatcher.execute(guarded);
            }
          });
    } else {
      dispatcher.execute(guarded);
    }
  }

  private Row row(ResultSet rs, int n) throws SQLException {
    Timestamp read = rs.getTimestamp("read_at");
    return new Row(
        rs.getObject("id", UUID.class),
        rs.getString("type"),
        rs.getString("category"),
        rs.getObject("actor_id", UUID.class),
        Math.max(1, rs.getInt("actors")),
        rs.getString("target_kind"),
        rs.getObject("target_id", UUID.class),
        readParams(rs.getString("params")),
        read == null ? null : read.toInstant(),
        rs.getTimestamp("created_at").toInstant());
  }

  private Map<String, String> readParams(String value) {
    try {
      return json.readValue(value, new TypeReference<Map<String, String>>() {});
    } catch (Exception e) {
      return Map.of();
    }
  }

  private String writeParams(Map<String, String> value) {
    try {
      return json.writeValueAsString(value);
    } catch (Exception e) {
      return "{}";
    }
  }

  private static String text(UUID value) {
    return value == null ? null : value.toString();
  }

  public static String excerpt(String value) {
    if (value == null) return "";
    String flat = value.strip().replaceAll("\\s+", " ");
    return flat.length() <= 100 ? flat : flat.substring(0, 97) + "...";
  }
}
