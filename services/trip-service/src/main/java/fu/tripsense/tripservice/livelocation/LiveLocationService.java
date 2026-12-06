package fu.tripsense.tripservice.livelocation;

import fu.tripsense.tripservice.entity.Trip;
import fu.tripsense.tripservice.entity.TripMember;
import fu.tripsense.tripservice.enums.TripStatus;
import fu.tripsense.tripservice.exception.NotFoundException;
import fu.tripsense.tripservice.livelocation.LiveLocationDtos.MeetupRequest;
import fu.tripsense.tripservice.livelocation.LiveLocationDtos.MeetupResponse;
import fu.tripsense.tripservice.livelocation.LiveLocationDtos.MemberLocationResponse;
import fu.tripsense.tripservice.livelocation.LiveLocationDtos.PositionRequest;
import fu.tripsense.tripservice.livelocation.LiveLocationDtos.SelfResponse;
import fu.tripsense.tripservice.livelocation.LiveLocationDtos.SharingResponse;
import fu.tripsense.tripservice.livelocation.LiveLocationDtos.SnapshotResponse;
import fu.tripsense.tripservice.livelocation.LiveLocationDtos.TravelResponse;
import fu.tripsense.tripservice.livelocation.LiveLocationStore.Meetup;
import fu.tripsense.tripservice.livelocation.LiveLocationStore.Position;
import fu.tripsense.tripservice.livelocation.LiveLocationStore.Session;
import fu.tripsense.tripservice.repository.TripMemberRepository;
import fu.tripsense.tripservice.repository.TripRepository;
import fu.tripsense.tripservice.service.TripCollaborationService;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.UUID;
import java.util.function.Supplier;
import lombok.extern.slf4j.Slf4j;
import org.springframework.dao.DataAccessException;
import org.springframework.stereotype.Service;

/**
 * Temporary location sharing inside one trip. Everything lives in the [LiveLocationStore] with a
 * TTL. Coordinates are never logged. Members who leave a trip stop being visible immediately,
 * because every read checks the current membership against the one that started the session.
 */
@Service
@Slf4j
public class LiveLocationService {

  private static final String OWNER_KEY = "owner";

  private final LiveLocationStore store;
  private final LiveLocationProperties properties;
  private final TripRepository tripRepository;
  private final TripMemberRepository tripMemberRepository;
  private final TripCollaborationService collaborationService;
  private final RouteEtaService routeEta;
  private final Clock clock;

  public LiveLocationService(
      LiveLocationStore store,
      LiveLocationProperties properties,
      TripRepository tripRepository,
      TripMemberRepository tripMemberRepository,
      TripCollaborationService collaborationService,
      RouteEtaService routeEta,
      Clock clock) {
    this.store = store;
    this.properties = properties;
    this.tripRepository = tripRepository;
    this.tripMemberRepository = tripMemberRepository;
    this.collaborationService = collaborationService;
    this.routeEta = routeEta;
    this.clock = clock;
  }

  public SharingResponse startSharing(UUID userId, UUID tripId, Integer durationMinutes) {
    requireEnabled();
    int minutes = durationMinutes == null ? 60 : durationMinutes;
    if (!LiveLocationProperties.ALLOWED_MINUTES.contains(minutes)) {
      throw LiveLocationException.invalidDuration();
    }
    Trip trip = requireMemberTrip(userId, tripId);
    requireActive(trip);
    String key = memberKey(trip, userId);
    Instant now = clock.instant();
    Duration ttl = Duration.ofMinutes(minutes);
    Instant expiresAt = now.plus(ttl);
    guard(
        tripId,
        () -> {
          store.putSession(tripId, userId, new Session(expiresAt, key), ttl);
          store.addSharing(tripId, userId, LiveLocationProperties.SHARING_SET_TTL);
          return null;
        });
    return new SharingResponse(true, expiresAt, now);
  }

  public void stopSharing(UUID userId, UUID tripId) {
    requireEnabled();
    requireMemberTrip(userId, tripId);
    guard(
        tripId,
        () -> {
          clear(tripId, userId);
          return null;
        });
  }

  public void updatePosition(UUID userId, UUID tripId, PositionRequest request) {
    requireEnabled();
    Trip trip = requireMemberTrip(userId, tripId);
    requireActive(trip);
    validatePosition(request);
    Instant now = clock.instant();
    String key = memberKey(trip, userId);
    guard(
        tripId,
        () -> {
          Optional<Session> session = store.session(tripId, userId);
          if (session.isEmpty()
              || !session.get().expiresAt().isAfter(now)
              || !session.get().memberKey().equals(key)) {
            throw LiveLocationException.notSharing();
          }
          if (!store.tryAcquirePing(tripId, userId, LiveLocationProperties.MIN_PING_INTERVAL)) {
            throw LiveLocationException.rateLimited();
          }
          store.putPosition(
              tripId,
              userId,
              new Position(
                  request.lat(),
                  request.lng(),
                  request.accuracyM(),
                  request.speedMps(),
                  request.headingDeg(),
                  now),
              LiveLocationProperties.POSITION_TTL);
          return null;
        });
  }

  public SnapshotResponse snapshot(UUID userId, UUID tripId) {
    requireEnabled();
    Trip trip = requireMemberTrip(userId, tripId);
    Instant now = clock.instant();
    Map<UUID, String> currentKeys = currentMemberKeys(trip);
    return guard(
        tripId,
        () -> {
          List<MemberLocationResponse> members = new ArrayList<>();
          for (UUID sharer : store.sharing(tripId)) {
            toVisibleMember(tripId, sharer, currentKeys, now).ifPresent(members::add);
          }
          members.sort(Comparator.comparing(m -> m.userId().toString()));
          SelfResponse self = selfState(tripId, userId, currentKeys, now);
          Optional<Meetup> meetup = store.meetup(tripId);
          TravelResponse travel =
              meetup.isPresent() && !members.isEmpty()
                  ? routeEta.travelFor(tripId, meetup.get(), members)
                  : null;
          return new SnapshotResponse(
              now, members, self, meetup.map(this::toResponse).orElse(null), travel);
        });
  }

  /** Who is sharing right now and where the flag is, without any route lookup. */
  public record SharingView(Instant serverTime, List<MemberLocationResponse> members, Meetup meetup) {}

  public SharingView sharingView(UUID userId, UUID tripId) {
    requireEnabled();
    Trip trip = requireMemberTrip(userId, tripId);
    Instant now = clock.instant();
    Map<UUID, String> currentKeys = currentMemberKeys(trip);
    return guard(
        tripId,
        () -> {
          List<MemberLocationResponse> members = new ArrayList<>();
          for (UUID sharer : store.sharing(tripId)) {
            toVisibleMember(tripId, sharer, currentKeys, now).ifPresent(members::add);
          }
          members.sort(Comparator.comparing(m -> m.userId().toString()));
          return new SharingView(now, members, store.meetup(tripId).orElse(null));
        });
  }

  public MeetupResponse setMeetup(UUID userId, UUID tripId, MeetupRequest request) {
    requireEnabled();
    Trip trip = requireMemberTrip(userId, tripId);
    requireActive(trip);
    validateCoordinates(request.lat(), request.lng());
    String mode = normaliseTravelMode(request.travelMode());
    Meetup meetup =
        new Meetup(
            UUID.randomUUID(),
            request.lat(),
            request.lng(),
            cleanLabel(request.label()),
            mode,
            userId,
            clock.instant());
    guard(
        tripId,
        () -> {
          store.putMeetup(tripId, meetup, LiveLocationProperties.MEETUP_TTL);
          return null;
        });
    return toResponse(meetup);
  }

  public void clearMeetup(UUID userId, UUID tripId) {
    requireEnabled();
    requireMemberTrip(userId, tripId);
    guard(
        tripId,
        () -> {
          store.deleteMeetup(tripId);
          return null;
        });
  }

  // ---------------------------------------------------------------- helpers

  private Optional<MemberLocationResponse> toVisibleMember(
      UUID tripId, UUID sharer, Map<UUID, String> currentKeys, Instant now) {
    Optional<Session> session = store.session(tripId, sharer);
    if (session.isEmpty() || !session.get().expiresAt().isAfter(now)) {
      clear(tripId, sharer);
      return Optional.empty();
    }
    String expected = currentKeys.get(sharer);
    if (expected == null || !expected.equals(session.get().memberKey())) {
      // Left the trip, was removed, or rejoined since this session started: stop showing them.
      clear(tripId, sharer);
      return Optional.empty();
    }
    Optional<Position> position = store.position(tripId, sharer);
    if (position.isEmpty()) {
      return Optional.empty();
    }
    Position p = position.get();
    boolean stale =
        Duration.between(p.updatedAt(), now).compareTo(LiveLocationProperties.STALE_AFTER) > 0;
    return Optional.of(
        new MemberLocationResponse(
            sharer,
            p.lat(),
            p.lng(),
            p.accuracyM(),
            p.speedMps(),
            p.headingDeg(),
            p.updatedAt(),
            session.get().expiresAt(),
            stale));
  }

  private SelfResponse selfState(
      UUID tripId, UUID userId, Map<UUID, String> currentKeys, Instant now) {
    Optional<Session> session = store.session(tripId, userId);
    if (session.isPresent()
        && session.get().expiresAt().isAfter(now)
        && session.get().memberKey().equals(currentKeys.get(userId))) {
      return new SelfResponse(true, session.get().expiresAt());
    }
    return new SelfResponse(false, null);
  }

  private void clear(UUID tripId, UUID userId) {
    try {
      store.deleteSession(tripId, userId);
      store.deletePosition(tripId, userId);
      store.removeSharing(tripId, userId);
    } catch (DataAccessException e) {
      // Best effort: the TTLs remove the data anyway.
      log.debug("Live location cleanup skipped for trip {}", tripId);
    }
  }

  private Trip requireMemberTrip(UUID userId, UUID tripId) {
    if (!collaborationService.hasReadAccess(userId, tripId)) {
      throw new NotFoundException("TRIP_NOT_FOUND", "Trip not found");
    }
    return tripRepository
        .findById(tripId)
        .orElseThrow(() -> new NotFoundException("TRIP_NOT_FOUND", "Trip not found"));
  }

  private void requireActive(Trip trip) {
    if (trip.getStatus() == TripStatus.CANCELLED) {
      throw LiveLocationException.tripNotActive();
    }
  }

  private String memberKey(Trip trip, UUID userId) {
    if (trip.getOwnerUserId().equals(userId)) {
      return OWNER_KEY;
    }
    return tripMemberRepository
        .findByTripIdAndUserId(trip.getId(), userId)
        .map(member -> member.getId().toString())
        .orElseThrow(() -> new NotFoundException("TRIP_NOT_FOUND", "Trip not found"));
  }

  private Map<UUID, String> currentMemberKeys(Trip trip) {
    Map<UUID, String> keys = new HashMap<>();
    keys.put(trip.getOwnerUserId(), OWNER_KEY);
    for (TripMember member : tripMemberRepository.findByTripId(trip.getId())) {
      keys.putIfAbsent(member.getUserId(), member.getId().toString());
    }
    return keys;
  }

  private void requireEnabled() {
    if (!properties.enabled()) {
      throw LiveLocationException.disabled();
    }
  }

  private void validatePosition(PositionRequest request) {
    if (request == null) {
      throw LiveLocationException.invalidCoordinates();
    }
    validateCoordinates(request.lat(), request.lng());
    requireInRange(request.accuracyM(), 0, 5000);
    requireInRange(request.speedMps(), 0, 100);
    requireInRange(request.headingDeg(), 0, 360);
  }

  private void validateCoordinates(Double lat, Double lng) {
    if (lat == null || lng == null) {
      throw LiveLocationException.invalidCoordinates();
    }
    requireInRange(lat, -90, 90);
    requireInRange(lng, -180, 180);
  }

  private void requireInRange(Double value, double min, double max) {
    if (value == null) {
      return;
    }
    if (value.isNaN() || value.isInfinite() || value < min || value > max) {
      throw LiveLocationException.invalidCoordinates();
    }
  }

  private String normaliseTravelMode(String mode) {
    if (mode == null || mode.isBlank()) {
      return LiveLocationProperties.DEFAULT_TRAVEL_MODE;
    }
    String value = mode.trim().toLowerCase(java.util.Locale.ROOT);
    if (!LiveLocationProperties.TRAVEL_MODES.contains(value)) {
      throw LiveLocationException.invalidTravelMode();
    }
    return value;
  }

  private String cleanLabel(String label) {
    if (label == null) {
      return null;
    }
    String cleaned = label.replaceAll("\\p{Cntrl}", " ").trim().replaceAll("\\s+", " ");
    if (cleaned.length() > LiveLocationProperties.MAX_LABEL_LENGTH) {
      cleaned = cleaned.substring(0, LiveLocationProperties.MAX_LABEL_LENGTH).trim();
    }
    return cleaned.isEmpty() ? null : cleaned;
  }

  private MeetupResponse toResponse(Meetup meetup) {
    return new MeetupResponse(
        meetup.id(),
        meetup.lat(),
        meetup.lng(),
        meetup.label(),
        meetup.travelMode(),
        meetup.setByUserId(),
        meetup.setAt(),
        meetup.setAt().plus(LiveLocationProperties.MEETUP_TTL));
  }

  /** Runs a store operation and turns Redis failures into one safe error. */
  private <T> T guard(UUID tripId, Supplier<T> action) {
    try {
      return action.get();
    } catch (DataAccessException e) {
      log.warn("Live location store unavailable for trip {}", tripId);
      throw LiveLocationException.unavailable();
    }
  }
}
