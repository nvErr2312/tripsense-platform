package fu.tripsense.tripservice.dto.response;

import java.util.Map;
import java.util.UUID;

public record TripItineraryEngagementResponse(
    Map<UUID, ItineraryItemEngagementSummaryDto> items) {}
