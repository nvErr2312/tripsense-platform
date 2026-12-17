package fu.tripsense.socialservice.notification;

import com.google.firebase.FirebaseApp;
import com.google.firebase.messaging.AndroidConfig;
import com.google.firebase.messaging.AndroidNotification;
import com.google.firebase.messaging.ApnsConfig;
import com.google.firebase.messaging.Aps;
import com.google.firebase.messaging.FirebaseMessaging;
import com.google.firebase.messaging.FirebaseMessagingException;
import com.google.firebase.messaging.Message;
import com.google.firebase.messaging.MessagingErrorCode;
import com.google.firebase.messaging.Notification;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.UUID;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Component;

/**
 * Sends FCM messages to the iOS and Android devices of a user. Does nothing until Firebase
 * credentials are configured. Message text and tokens are never logged.
 */
@Component
@RequiredArgsConstructor
@Slf4j
public class PushSender {
  private record Device(String token, String locale) {}

  private final JdbcTemplate db;

  public void send(UUID recipient, NotificationDtos.Item item) {
    if (FirebaseApp.getApps().isEmpty()) return;
    List<Device> devices =
        db.query(
            "SELECT fcm_token, locale FROM chat_fcm_tokens WHERE user_id = ? AND device_type IN ('IOS','ANDROID')",
            (rs, n) -> new Device(rs.getString(1), rs.getString(2)),
            recipient);
    for (Device device : devices) {
      String body =
          PushText.body(
              item.type(),
              device.locale(),
              item.actor() == null ? null : item.actor().displayName(),
              item.actorCount(),
              item.params());
      Message message =
          Message.builder()
              .setToken(device.token())
              .setNotification(Notification.builder().setTitle("TripSense").setBody(body).build())
              .putAllData(data(item))
              .setAndroidConfig(android(item.category()))
              .setApnsConfig(apns())
              .build();
      try {
        FirebaseMessaging.getInstance().send(message);
      } catch (FirebaseMessagingException e) {
        if (e.getMessagingErrorCode() == MessagingErrorCode.UNREGISTERED) {
          db.update("DELETE FROM chat_fcm_tokens WHERE fcm_token = ?", device.token());
        } else {
          log.warn("Push delivery failed code={}", e.getMessagingErrorCode());
        }
      } catch (RuntimeException e) {
        log.warn("Push delivery failed type={}", e.getClass().getSimpleName());
      }
    }
  }

  private Map<String, String> data(NotificationDtos.Item item) {
    var target = item.target();
    return Map.of(
        "type", item.type(),
        "category", item.category(),
        "targetKind", target.kind(),
        "targetId", target.id() == null ? "" : target.id().toString(),
        "notificationId", item.id().toString());
  }

  public static AndroidConfig android(String category) {
    return AndroidConfig.builder()
        .setPriority(AndroidConfig.Priority.HIGH)
        .setNotification(
            AndroidNotification.builder()
                .setChannelId("tripsense_" + category.toLowerCase(Locale.ROOT))
                .build())
        .build();
  }

  public static ApnsConfig apns() {
    return ApnsConfig.builder().setAps(Aps.builder().setSound("default").build()).build();
  }
}
