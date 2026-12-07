package fu.tripsense.tripservice.livelocation;

import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.HashMap;
import java.util.Map;
import java.util.Optional;
import java.util.UUID;

/** A route store in memory whose expiry follows the test clock. */
class InMemoryRoutePathStore implements RoutePathStore {

  private record Held<T>(T value, Instant expiresAt) {}

  private final Clock clock;
  private final Map<String, Held<StoredRoute>> routes = new HashMap<>();
  private final Map<String, Instant> locks = new HashMap<>();
  private final Map<String, Integer> budgets = new HashMap<>();
  private final Map<UUID, Instant> backoffs = new HashMap<>();
  private final Map<UUID, Integer> failures = new HashMap<>();
  boolean failing;

  InMemoryRoutePathStore(Clock clock) {
    this.clock = clock;
  }

  private void check() {
    if (failing) {
      throw new org.springframework.data.redis.RedisConnectionFailureException("down");
    }
  }

  @Override
  public void put(UUID tripId, UUID userId, StoredRoute route, Duration ttl) {
    check();
    routes.put(tripId + ":" + userId, new Held<>(route, clock.instant().plus(ttl)));
  }

  @Override
  public Optional<StoredRoute> get(UUID tripId, UUID userId) {
    check();
    Held<StoredRoute> held = routes.get(tripId + ":" + userId);
    if (held == null || !held.expiresAt().isAfter(clock.instant())) {
      return Optional.empty();
    }
    return Optional.of(held.value());
  }

  @Override
  public boolean tryAcquireMemberLock(UUID tripId, UUID userId, Duration window) {
    check();
    String key = tripId + ":" + userId;
    Instant until = locks.get(key);
    if (until != null && until.isAfter(clock.instant())) {
      return false;
    }
    locks.put(key, clock.instant().plus(window));
    return true;
  }

  @Override
  public boolean tryConsumeBudget(UUID tripId, long minute, int limit, Duration ttl) {
    check();
    int count = budgets.merge(tripId + ":" + minute, 1, Integer::sum);
    return count <= limit;
  }

  @Override
  public int recordFailure(UUID tripId, Duration memory) {
    check();
    return failures.merge(tripId, 1, Integer::sum);
  }

  @Override
  public void clearFailures(UUID tripId) {
    check();
    failures.remove(tripId);
  }

  @Override
  public boolean inBackoff(UUID tripId) {
    check();
    Instant until = backoffs.get(tripId);
    return until != null && until.isAfter(clock.instant());
  }

  @Override
  public void startBackoff(UUID tripId, Duration window) {
    check();
    backoffs.put(tripId, clock.instant().plus(window));
  }

  int storedCount() {
    return routes.size();
  }
}
