package fu.tripsense.tripservice.livelocation;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.contains;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.datatype.jsr310.JavaTimeModule;
import fu.tripsense.tripservice.livelocation.RoutePathStore.StoredRoute;
import java.time.Duration;
import java.time.Instant;
import java.util.List;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.data.redis.core.ValueOperations;

class RedisRoutePathStoreTest {

  private final UUID tripId = UUID.randomUUID();
  private final UUID userId = UUID.randomUUID();

  private StringRedisTemplate redis;
  private ValueOperations<String, String> values;
  private RedisRoutePathStore store;

  @SuppressWarnings("unchecked")
  @BeforeEach
  void setUp() {
    redis = mock(StringRedisTemplate.class);
    values = mock(ValueOperations.class);
    when(redis.opsForValue()).thenReturn(values);
    store = new RedisRoutePathStore(redis, new ObjectMapper().registerModule(new JavaTimeModule()));
  }

  private StoredRoute sample(List<List<Double>> path) {
    return new StoredRoute(
        UUID.randomUUID(), "moto", 16.07, 108.22, 1234.0, 321.0, path, Instant.parse("2026-12-06T10:00:00Z"));
  }

  @Test
  @DisplayName("keys follow the documented layout and every write carries a TTL")
  void keysAndTtl() {
    store.put(
        tripId,
        userId,
        sample(List.of(List.of(108.22, 16.07), List.of(108.22, 16.06))),
        Duration.ofSeconds(120));
    verify(values)
        .set(
            eq("trip:" + tripId + ":live:route:" + userId),
            contains("108.22"),
            eq(Duration.ofSeconds(120)));

    store.startBackoff(tripId, Duration.ofSeconds(15));
    verify(values).set("trip:" + tripId + ":live:routebackoff", "1", Duration.ofSeconds(15));

    when(values.setIfAbsent("trip:" + tripId + ":live:routelock:" + userId, "1", Duration.ofSeconds(10)))
        .thenReturn(true);
    assertThat(store.tryAcquireMemberLock(tripId, userId, Duration.ofSeconds(10))).isTrue();
  }

  @Test
  @DisplayName("a stored route reads back, including the missing-path estimate marker")
  void roundTrip() {
    StoredRoute withPath = sample(List.of(List.of(108.22, 16.07), List.of(108.22, 16.06)));
    StoredRoute withoutPath = sample(null);
    ObjectMapper mapper = new ObjectMapper().registerModule(new JavaTimeModule());
    try {
      when(values.get("trip:" + tripId + ":live:route:" + userId))
          .thenReturn(mapper.writeValueAsString(withPath), mapper.writeValueAsString(withoutPath));
    } catch (Exception e) {
      throw new IllegalStateException(e);
    }
    assertThat(store.get(tripId, userId)).contains(withPath);
    assertThat(store.get(tripId, userId)).hasValueSatisfying(r -> assertThat(r.path()).isNull());
  }

  @Test
  @DisplayName("an unreadable value counts as absent")
  void garbageIsAbsent() {
    when(values.get("trip:" + tripId + ":live:route:" + userId)).thenReturn("{not json");
    assertThat(store.get(tripId, userId)).isEmpty();
    when(values.get("trip:" + tripId + ":live:route:" + userId)).thenReturn(null);
    assertThat(store.get(tripId, userId)).isEmpty();
  }

  @Test
  @DisplayName("the budget counts per minute, sets its expiry once, and stops at the limit")
  void budget() {
    String key = "trip:" + tripId + ":live:routebudget:100";
    when(values.increment(key)).thenReturn(1L, 2L, 3L);
    assertThat(store.tryConsumeBudget(tripId, 100, 2, Duration.ofSeconds(90))).isTrue();
    verify(redis).expire(key, Duration.ofSeconds(90));
    assertThat(store.tryConsumeBudget(tripId, 100, 2, Duration.ofSeconds(90))).isTrue();
    assertThat(store.tryConsumeBudget(tripId, 100, 2, Duration.ofSeconds(90))).isFalse();
    verify(redis, never()).expire(key, Duration.ofSeconds(1));
  }

  @Test
  @DisplayName("backoff reads the key")
  void backoff() {
    when(redis.hasKey("trip:" + tripId + ":live:routebackoff")).thenReturn(true, false);
    assertThat(store.inBackoff(tripId)).isTrue();
    assertThat(store.inBackoff(tripId)).isFalse();
  }
}
