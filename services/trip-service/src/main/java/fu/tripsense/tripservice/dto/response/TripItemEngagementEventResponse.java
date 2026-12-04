package fu.tripsense.tripservice.dto.response;

import fu.tripsense.tripservice.enums.ItineraryEngagementEventType;
import fu.tripsense.tripservice.enums.ItineraryReactionType;
import java.time.Instant;
import java.util.Map;
import java.util.UUID;

public record TripItemEngagementEventResponse(
    UUID eventId,
    UUID tripId,
    UUID itemId,
    ItineraryEngagementEventType kind,
    UUID actorUserId,
    Instant occurredAt,
    long commentCount,
    Map<ItineraryReactionType, Long> reactionCounts,
    ItineraryItemCommentResponse comment,
    UUID deletedCommentId) {}
