package fu.tripsense.socialservice.notification;

import com.fasterxml.jackson.databind.ObjectMapper;
import java.io.IOException;
import java.time.Duration;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import java.util.concurrent.ConcurrentHashMap;
import lombok.extern.slf4j.Slf4j;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.data.redis.connection.Message;
import org.springframework.data.redis.connection.MessageListener;
import org.springframework.data.redis.connection.RedisConnectionFactory;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.data.redis.listener.ChannelTopic;
import org.springframework.data.redis.listener.RedisMessageListenerContainer;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;
import org.springframework.web.servlet.mvc.method.annotation.SseEmitter;

/** Fans notification events out to the SSE connections of each user, across instances. */
@Component
@Slf4j
public class NotificationRealtime implements MessageListener {
  static final String CHANNEL = "tripsense:app-notifications:events";
  private static final int MAX_SESSIONS_PER_USER = 10;

  private final Map<UUID, Set<SseEmitter>> sessions = new ConcurrentHashMap<>();
  private final StringRedisTemplate redis;
  private final ObjectMapper json;

  public NotificationRealtime(StringRedisTemplate redis, ObjectMapper json) {
    this.redis = redis;
    this.json = json;
  }

  public SseEmitter connect(UUID user) {
    Set<SseEmitter> group = sessions.computeIfAbsent(user, id -> ConcurrentHashMap.newKeySet());
    while (group.size() >= MAX_SESSIONS_PER_USER) {
      SseEmitter oldest = group.iterator().next();
      group.remove(oldest);
      oldest.complete();
    }
    SseEmitter emitter = new SseEmitter(Duration.ofMinutes(5).toMillis());
    group.add(emitter);
    Runnable cleanup =
        () -> {
          group.remove(emitter);
          if (group.isEmpty()) sessions.remove(user, group);
        };
    emitter.onCompletion(cleanup);
    emitter.onTimeout(cleanup);
    emitter.onError(error -> cleanup.run());
    send(group, emitter, "notification.connected", "{}");
    return emitter;
  }

  /**
   * @param silent the user switched this category off: clients refresh counts but show no banner
   */
  public void publish(UUID recipient, NotificationDtos.Item item, boolean silent) {
    try {
      String data = json.writeValueAsString(Map.of("notification", item, "silent", silent));
      redis.convertAndSend(
          CHANNEL, json.writeValueAsString(Map.of("userId", recipient.toString(), "data", data)));
    } catch (Exception e) {
      log.warn("Notification fan-out unavailable; clients reconcile over REST");
    }
  }

  @Override
  public void onMessage(Message message, byte[] pattern) {
    try {
      var node = json.readTree(message.getBody());
      Set<SseEmitter> group = sessions.get(UUID.fromString(node.path("userId").asText()));
      if (group == null) return;
      String data = node.path("data").asText();
      group.forEach(emitter -> send(group, emitter, "notification.created", data));
    } catch (Exception e) {
      log.warn("Dropped malformed notification event");
    }
  }

  @Scheduled(fixedDelay = 25000)
  public void heartbeat() {
    sessions
        .values()
        .forEach(
            group ->
                group.forEach(emitter -> send(group, emitter, "notification.heartbeat", "{}")));
  }

  private void send(Set<SseEmitter> group, SseEmitter emitter, String name, String data) {
    try {
      emitter.send(SseEmitter.event().name(name).data(data));
    } catch (IOException | IllegalStateException e) {
      group.remove(emitter);
      emitter.complete();
    }
  }

  @Configuration
  static class Config {
    @Bean
    RedisMessageListenerContainer notificationRedisListener(
        RedisConnectionFactory connection, NotificationRealtime realtime) {
      RedisMessageListenerContainer container = new RedisMessageListenerContainer();
      container.setConnectionFactory(connection);
      container.addMessageListener(realtime, new ChannelTopic(CHANNEL));
      return container;
    }
  }
}
