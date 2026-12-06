package fu.tripsense.tripservice.livelocation;

import java.time.Instant;
import java.util.List;
import java.util.UUID;

/** Request and response shapes of the group live-location API. */
public final class LiveLocationDtos {

  private LiveLocationDtos() {}

  public record SharingRequest(Integer durationMinutes) {}

  public record SharingResponse(boolean sharing, Instant expiresAt, Instant serverTime) {}

  public record PositionRequest(
      Double lat, Double lng, Double accuracyM, Double speedMps, Double headingDeg) {}

  public record MeetupRequest(Double lat, Double lng, String label, String travelMode) {}

  public record MeetupResponse(
      UUID id,
      double lat,
      double lng,
      String label,
      String travelMode,
      UUID setByUserId,
      Instant setAt,
      Instant expiresAt) {}

  public record MemberLocationResponse(
      UUID userId,
      double lat,
      double lng,
      Double accuracyM,
      Double speedMps,
      Double headingDeg,
      Instant updatedAt,
      Instant sharingUntil,
      boolean stale) {}

  public record SelfResponse(boolean sharing, Instant sharingUntil) {}

  /** Distance and time to the meetup; [source] is ROUTE (road) or ESTIMATE (straight line). */
  public record TravelMember(UUID userId, double distanceM, double durationS, String source) {}

  public record TravelResponse(String mode, Instant computedAt, List<TravelMember> members) {}

  public record SnapshotResponse(
      Instant serverTime,
      List<MemberLocationResponse> members,
      SelfResponse self,
      MeetupResponse meetup,
      TravelResponse travel) {}
}
