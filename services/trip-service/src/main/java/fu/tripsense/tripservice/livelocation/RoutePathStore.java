package fu.tripsense.tripservice.livelocation;

import java.time.Duration;
import java.time.Instant;
import java.util.List;
import java.util.Optional;
import java.util.UUID;

/**
 * Short-lived storage for the route of each member to the meetup flag. Nothing here outlives the
 * TTLs the caller passes in.
 */
public interface RoutePathStore {

  /**
   * One member's last route. [path] holds {@code [lng, lat]} pairs and is null when no road route
   * exists for that member (the caller then falls back to a straight-line estimate).
   */
  record StoredRoute(
      UUID meetupId,
      String mode,
      double originLat,
      double originLng,
      double distanceM,
      double durationS,
      List<List<Double>> path,
      Instant computedAt) {}

  void put(UUID tripId, UUID userId, StoredRoute route, Duration ttl);

  Optional<StoredRoute> get(UUID tripId, UUID userId);

  /** True for the one caller allowed to compute this member's route within [window]. */
  boolean tryAcquireMemberLock(UUID tripId, UUID userId, Duration window);

  /** Counts one lookup in the given minute; true while the count stays within [limit]. */
  boolean tryConsumeBudget(UUID tripId, long minute, int limit, Duration ttl);

  /** Counts a failed lookup; returns how many there were in a row within [memory]. */
  int recordFailure(UUID tripId, Duration memory);

  void clearFailures(UUID tripId);

  boolean inBackoff(UUID tripId);

  void startBackoff(UUID tripId, Duration window);
}
