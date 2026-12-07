package fu.tripsense.tripservice.livelocation;

import com.fasterxml.jackson.core.JsonProcessingException;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.time.Duration;
import java.util.Optional;
import java.util.UUID;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.stereotype.Component;

/** Redis-backed [RoutePathStore]. Every key carries a TTL; none is permanent. */
@Component
public class RedisRoutePathStore implements RoutePathStore {

  private final StringRedisTemplate redis;
  private final ObjectMapper mapper;

  public RedisRoutePathStore(StringRedisTemplate redis, ObjectMapper mapper) {
    this.redis = redis;
    this.mapper = mapper;
  }

  static String routeKey(UUID tripId, UUID userId) {
    return "trip:" + tripId + ":live:route:" + userId;
  }

  static String lockKey(UUID tripId, UUID userId) {
    return "trip:" + tripId + ":live:routelock:" + userId;
  }

  static String budgetKey(UUID tripId, long minute) {
    return "trip:" + tripId + ":live:routebudget:" + minute;
  }

  static String backoffKey(UUID tripId) {
    return "trip:" + tripId + ":live:routebackoff";
  }

  @Override
  public void put(UUID tripId, UUID userId, StoredRoute route, Duration ttl) {
    try {
      redis.opsForValue().set(routeKey(tripId, userId), mapper.writeValueAsString(route), ttl);
    } catch (JsonProcessingException e) {
      throw new IllegalStateException("Cannot serialise route", e);
    }
  }

  @Override
  public Optional<StoredRoute> get(UUID tripId, UUID userId) {
    String json = redis.opsForValue().get(routeKey(tripId, userId));
    if (json == null) {
      return Optional.empty();
    }
    try {
      return Optional.of(mapper.readValue(json, StoredRoute.class));
    } catch (JsonProcessingException e) {
      // Unreadable value: treat as absent. Never log the value.
      return Optional.empty();
    }
  }

  @Override
  public boolean tryAcquireMemberLock(UUID tripId, UUID userId, Duration window) {
    return Boolean.TRUE.equals(
        redis.opsForValue().setIfAbsent(lockKey(tripId, userId), "1", window));
  }

  @Override
  public boolean tryConsumeBudget(UUID tripId, long minute, int limit, Duration ttl) {
    String key = budgetKey(tripId, minute);
    Long count = redis.opsForValue().increment(key);
    if (count == null) {
      return false;
    }
    if (count == 1L) {
      redis.expire(key, ttl);
    }
    return count <= limit;
  }

  static String failureKey(UUID tripId) {
    return "trip:" + tripId + ":live:routefailures";
  }

  @Override
  public int recordFailure(UUID tripId, Duration memory) {
    String key = failureKey(tripId);
    Long count = redis.opsForValue().increment(key);
    redis.expire(key, memory);
    return count == null ? 1 : count.intValue();
  }

  @Override
  public void clearFailures(UUID tripId) {
    redis.delete(failureKey(tripId));
  }

  @Override
  public boolean inBackoff(UUID tripId) {
    return Boolean.TRUE.equals(redis.hasKey(backoffKey(tripId)));
  }

  @Override
  public void startBackoff(UUID tripId, Duration window) {
    redis.opsForValue().set(backoffKey(tripId), "1", window);
  }
}
