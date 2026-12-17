package fu.tripsense.socialservice.notification;

import fu.tripsense.socialservice.dto.response.ApiResponse;
import fu.tripsense.socialservice.notification.NotificationDtos.DeviceRegistration;
import fu.tripsense.socialservice.notification.NotificationDtos.DeviceRemoval;
import fu.tripsense.socialservice.notification.NotificationDtos.Page;
import fu.tripsense.socialservice.notification.NotificationDtos.Preferences;
import fu.tripsense.socialservice.notification.NotificationDtos.UnreadCount;
import fu.tripsense.socialservice.security.AuthenticatedUser;
import fu.tripsense.socialservice.security.CurrentUserProvider;
import java.util.UUID;
import lombok.RequiredArgsConstructor;
import org.springframework.http.CacheControl;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.servlet.mvc.method.annotation.SseEmitter;

@RestController
@RequestMapping("/api/social")
@RequiredArgsConstructor
public class NotificationController {
  private final NotificationService notifications;
  private final NotificationRealtime realtime;
  private final CurrentUserProvider current;

  @GetMapping("/notifications")
  public ApiResponse<Page> list(
      @RequestParam(required = false) String cursor, @RequestParam(defaultValue = "20") int limit) {
    return ApiResponse.success(notifications.list(current.requiredUser().id(), cursor, limit));
  }

  @GetMapping("/notifications/unread-count")
  public ApiResponse<UnreadCount> unreadCount() {
    return ApiResponse.success(
        new UnreadCount(notifications.unreadCount(current.requiredUser().id())));
  }

  @PostMapping("/notifications/{id}/read")
  public ApiResponse<Void> read(@PathVariable UUID id) {
    notifications.markRead(current.requiredUser().id(), id);
    return ApiResponse.success(null);
  }

  @PostMapping("/notifications/read-all")
  public ApiResponse<Void> readAll() {
    notifications.markAllRead(current.requiredUser().id());
    return ApiResponse.success(null);
  }

  @GetMapping(value = "/notifications/events", produces = MediaType.TEXT_EVENT_STREAM_VALUE)
  public ResponseEntity<SseEmitter> events() {
    AuthenticatedUser user = current.requiredUser();
    notifications.rememberEmail(user);
    return ResponseEntity.ok()
        .cacheControl(CacheControl.noStore())
        .header("X-Accel-Buffering", "no")
        .body(realtime.connect(user.id()));
  }

  @GetMapping("/notifications/preferences")
  public ApiResponse<Preferences> preferences() {
    return ApiResponse.success(notifications.preferences(current.requiredUser().id()));
  }

  @PutMapping("/notifications/preferences")
  public ApiResponse<Preferences> updatePreferences(@RequestBody Preferences request) {
    return ApiResponse.success(
        notifications.updatePreferences(current.requiredUser().id(), request));
  }

  @PutMapping("/devices")
  public ApiResponse<Void> registerDevice(@RequestBody DeviceRegistration request) {
    notifications.registerDevice(current.requiredUser(), request);
    return ApiResponse.success(null);
  }

  @DeleteMapping("/devices")
  public ApiResponse<Void> removeDevice(@RequestBody DeviceRemoval request) {
    notifications.removeDevice(current.requiredUser().id(), request.token());
    return ApiResponse.success(null);
  }
}
