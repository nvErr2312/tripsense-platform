package fu.tripsense.socialservice.notification;

import fu.tripsense.socialservice.exception.SocialException;
import fu.tripsense.socialservice.security.InternalServiceAuthorizer;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;

/** Entry point for other services. Not routed by the gateway; guarded by the service key. */
@RestController
@RequestMapping("/internal/notifications")
@RequiredArgsConstructor
public class InternalNotificationController {
  private final NotificationService notifications;
  private final InternalServiceAuthorizer authorizer;

  @PostMapping
  public ResponseEntity<Void> create(
      @RequestHeader(value = "X-TripSense-Service-Auth", required = false) String serviceKey,
      @RequestBody NotificationCommand command) {
    authorizer.requireAuthorized(serviceKey);
    if (command.type() == null
        || command.category() == null
        || command.targetKind() == null
        || command.dedupeKey() == null
        || command.dedupeKey().length() > 255) {
      throw new SocialException(
          HttpStatus.BAD_REQUEST,
          "INVALID_NOTIFICATION",
          "type, category, targetKind and dedupeKey are required");
    }
    notifications.notify(command);
    return ResponseEntity.accepted().build();
  }
}
