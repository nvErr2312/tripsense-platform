package fu.tripsense.tripservice.dto.request;

import fu.tripsense.tripservice.enums.ItineraryReactionType;
import jakarta.validation.constraints.NotNull;

public record UpsertItineraryReactionRequest(@NotNull ItineraryReactionType reactionType) {}
