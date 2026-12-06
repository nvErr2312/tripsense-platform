package fu.tripsense.tripservice.livelocation;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.contains;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.datatype.jsr310.JavaTimeModule;
import java.time.Duration;
import java.time.Instant;
import java.util.Set;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.data.redis.core.SetOperations;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.data.redis.core.ValueOperations;

class RedisLiveLocationStoreTest {

  private final UUID tripId = UUID.randomUUID();
  private final UUID userId = UUID.randomUUID();

  private StringRedisTemplate redis;
  private ValueOperations<String, String> values;
  private SetOperations<String, String> sets;
  private RedisLiveLocationStore store;

  @SuppressWarnings("unchecked")
  @BeforeEach
  void setUp() {
    redis = mock(StringRedisTemplate.class);
    values = mock(ValueOperations.class);
    sets = mock(SetOperations.class);
    when(redis.opsForValue()).thenReturn(values);
    when(redis.opsForSet()).thenReturn(sets);
    store =
        new RedisLiveLocationStore(redis, new ObjectMapper().registerModule(new JavaTimeModule()));
  }

  @Test
  @DisplayName("keys follow the documented layout and always carry a TTL")
  void keysAndTtl() {
    Duration ttl = Duration.ofSeconds(90);
    store.putPosition(
        tripId, userId, new LiveLocationStore.Position(16.0, 108.0, null, null, null, Instant.EPOCH), ttl);
    verify(values).set(eq("trip:" + tripId + ":live:pos:" + userId), contains("16.0"), eq(ttl));

    store.putSession(
        tripId, userId, new LiveLocationStore.Session(Instant.EPOCH, "owner"), Duration.ofMinutes(15));
    verify(values)
        .set(
            eq("trip:" + tripId + ":live:session:" + userId),
            contains("owner"),
            eq(Duration.ofMinutes(15)));

    store.addSharing(tripId, userId, Duration.ofMinutes(60));
    verify(sets).add("trip:" + tripId + ":live:members", userId.toString());
    verify(redis).expire("trip:" + tripId + ":live:members", Duration.ofMinutes(60));

    store.putMeetup(
        tripId,
        new LiveLocationStore.Meetup(UUID.randomUUID(), 16.0, 108.0, null, "moto", userId, Instant.EPOCH),
        Duration.ofHours(2));
    verify(values).set(eq("trip:" + tripId + ":live:meetup"), anyString(), eq(Duration.ofHours(2)));
  }

  @Test
  @DisplayName("values round-trip through JSON")
  void roundTrip() {
    LiveLocationStore.Position position =
        new LiveLocationStore.Position(16.05, 108.2, 12.5, 1.3, 215.0, Instant.parse("2026-12-06T10:00:00Z"));
    org.mockito.ArgumentCaptor<String> json = org.mockito.ArgumentCaptor.forClass(String.class);
    store.putPosition(tripId, userId, position, Duration.ofSeconds(90));
    verify(values).set(anyString(), json.capture(), eq(Duration.ofSeconds(90)));

    when(values.get("trip:" + tripId + ":live:pos:" + userId)).thenReturn(json.getValue());
    assertThat(store.position(tripId, userId)).contains(position);
  }

  @Test
  @DisplayName("a missing or unreadable value is treated as absent")
  void unreadableIsAbsent() {
    assertThat(store.session(tripId, userId)).isEmpty();
    when(values.get("trip:" + tripId + ":live:session:" + userId)).thenReturn("{not json");
    assertThat(store.session(tripId, userId)).isEmpty();
  }

  @Test
  @DisplayName("the sharing set skips malformed entries")
  void sharingSkipsMalformed() {
    UUID other = UUID.randomUUID();
    when(sets.members("trip:" + tripId + ":live:members"))
        .thenReturn(Set.of(userId.toString(), "not-a-uuid", other.toString()));
    assertThat(store.sharing(tripId)).containsExactlyInAnyOrder(userId, other);

    when(sets.members("trip:" + tripId + ":live:members")).thenReturn(null);
    assertThat(store.sharing(tripId)).isEmpty();
  }

  @Test
  @DisplayName("the ping window is a set-if-absent with the window as TTL")
  void pingWindow() {
    String key = "trip:" + tripId + ":live:rl:" + userId;
    Duration window = Duration.ofSeconds(2);
    when(values.setIfAbsent(key, "1", window)).thenReturn(true, false);
    assertThat(store.tryAcquirePing(tripId, userId, window)).isTrue();
    assertThat(store.tryAcquirePing(tripId, userId, window)).isFalse();

    when(values.setIfAbsent(key, "1", window)).thenReturn(null);
    assertThat(store.tryAcquirePing(tripId, userId, window)).isFalse();
  }

  @Test
  @DisplayName("deletes remove the exact keys")
  void deletes() {
    store.deleteSession(tripId, userId);
    store.deletePosition(tripId, userId);
    store.deleteMeetup(tripId);
    store.removeSharing(tripId, userId);
    verify(redis).delete("trip:" + tripId + ":live:session:" + userId);
    verify(redis).delete("trip:" + tripId + ":live:pos:" + userId);
    verify(redis).delete("trip:" + tripId + ":live:meetup");
    verify(sets).remove("trip:" + tripId + ":live:members", userId.toString());
  }

  @Test
  @DisplayName("route data and its refresh lock use their own short-lived keys")
  void etaKeys() {
    Duration keep = Duration.ofSeconds(60);
    UUID meetupId = UUID.randomUUID();
    LiveLocationStore.Eta eta =
        new LiveLocationStore.Eta(
            meetupId,
            "moto",
            Instant.parse("2026-12-06T10:00:00Z"),
            java.util.List.of(new LiveLocationStore.EtaMember(userId, 1500.5, 204.9)));
    org.mockito.ArgumentCaptor<String> json = org.mockito.ArgumentCaptor.forClass(String.class);
    store.putEta(tripId, eta, keep);
    verify(values).set(eq("trip:" + tripId + ":live:eta"), json.capture(), eq(keep));

    when(values.get("trip:" + tripId + ":live:eta")).thenReturn(json.getValue());
    assertThat(store.eta(tripId)).contains(eta);

    Duration window = Duration.ofSeconds(15);
    when(values.setIfAbsent("trip:" + tripId + ":live:etalock", "1", window)).thenReturn(true, false);
    assertThat(store.tryAcquireEtaRefresh(tripId, window)).isTrue();
    assertThat(store.tryAcquireEtaRefresh(tripId, window)).isFalse();
  }
}
