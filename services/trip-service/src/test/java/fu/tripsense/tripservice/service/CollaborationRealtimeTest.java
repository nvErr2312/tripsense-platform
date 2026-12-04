package fu.tripsense.tripservice.service;

import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.*;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.datatype.jsr310.JavaTimeModule;
import fu.tripsense.tripservice.dto.response.TripItemEngagementEventResponse;
import fu.tripsense.tripservice.entity.Trip;
import fu.tripsense.tripservice.enums.ItineraryEngagementEventType;
import fu.tripsense.tripservice.enums.ItineraryReactionType;
import fu.tripsense.tripservice.repository.CollaborationChangeEventRepository;
import fu.tripsense.tripservice.repository.TripMemberRepository;
import fu.tripsense.tripservice.repository.TripRepository;
import java.nio.charset.StandardCharsets;
import java.time.Instant;
import java.util.Map;
import java.util.Optional;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.data.redis.connection.DefaultMessage;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.web.servlet.mvc.method.annotation.SseEmitter;

@ExtendWith(MockitoExtension.class)
class CollaborationRealtimeTest {

  @Mock private CollaborationChangeEventRepository eventRepository;
  @Mock private TripRepository tripRepository;
  @Mock private TripMemberRepository tripMemberRepository;
  @Mock private StringRedisTemplate redis;

  private ObjectMapper objectMapper;
  private CollaborationRealtime realtime;

  @BeforeEach
  void setUp() {
    objectMapper = new ObjectMapper().registerModule(new JavaTimeModule());
    realtime =
        new CollaborationRealtime(
            eventRepository, tripRepository, tripMemberRepository, redis, objectMapper);
  }

  @Test
  @DisplayName("publishEngagementAfterCommit publishes engagement prefix onto Redis channel")
  void publishEngagementAfterCommit_PublishesPrefixedMessage() throws Exception {
    UUID tripId = UUID.randomUUID();
    UUID itemId = UUID.randomUUID();
    UUID actorId = UUID.randomUUID();
    TripItemEngagementEventResponse event =
        new TripItemEngagementEventResponse(
            UUID.randomUUID(),
            tripId,
            itemId,
            ItineraryEngagementEventType.REACTION_UPDATED,
            actorId,
            Instant.now(),
            2L,
            Map.of(ItineraryReactionType.HEART, 3L),
            null,
            null);

    realtime.publishEngagementAfterCommit(event);

    verify(redis)
        .convertAndSend(
            eq(CollaborationRealtime.CHANNEL),
            argThat(
                (String payload) ->
                    payload.startsWith(CollaborationRealtime.ENGAGEMENT_PREFIX)
                        && payload.contains(itemId.toString())));
  }

  @Test
  @DisplayName("onMessage dispatches prefixed engagement events to active trip sessions without throwing")
  void onMessage_BroadcastsEngagementToConnectedSession() throws Exception {
    UUID tripId = UUID.randomUUID();
    UUID ownerId = UUID.randomUUID();
    UUID itemId = UUID.randomUUID();

    Trip trip = Trip.builder().id(tripId).ownerUserId(ownerId).aggregateRevision(0L).build();
    when(tripRepository.findById(tripId)).thenReturn(Optional.of(trip));
    when(eventRepository.findFirstByTripIdOrderByRevisionAsc(tripId)).thenReturn(Optional.empty());

    SseEmitter emitter = realtime.connect(tripId, ownerId, 0L);

    TripItemEngagementEventResponse event =
        new TripItemEngagementEventResponse(
            UUID.randomUUID(),
            tripId,
            itemId,
            ItineraryEngagementEventType.COMMENT_ADDED,
            ownerId,
            Instant.now(),
            1L,
            Map.of(),
            null,
            null);
    byte[] payload =
        (CollaborationRealtime.ENGAGEMENT_PREFIX + objectMapper.writeValueAsString(event))
            .getBytes(StandardCharsets.UTF_8);

    realtime.onMessage(
        new DefaultMessage(
            CollaborationRealtime.CHANNEL.getBytes(StandardCharsets.UTF_8), payload),
        new byte[0]);

    // Verify it did NOT hit structural event lookup
    verify(eventRepository, never()).findById(any());
    emitter.complete();
  }
}
