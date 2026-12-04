package fu.tripsense.tripservice.dto.response;

import fu.tripsense.tripservice.enums.ItineraryReactionType;
import java.util.Map;
import java.util.UUID;

public record ItineraryItemEngagementSummaryDto(
    UUID itemId,
    long commentCount,
    ItineraryReactionType viewerReaction,
    Map<ItineraryReactionType, Long> reactionCounts) {}
