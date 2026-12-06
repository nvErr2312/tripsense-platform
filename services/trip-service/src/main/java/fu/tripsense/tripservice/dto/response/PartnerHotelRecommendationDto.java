package fu.tripsense.tripservice.dto.response;

import fu.tripsense.tripservice.partner.dto.PublicHotelListingDto;
import java.math.BigDecimal;
import java.util.List;

/** Ranked bookable partner hotel recommendation for a specific trip. */
public record PartnerHotelRecommendationDto(
    PublicHotelListingDto hotel,
    BigDecimal estimatedTripTotal,
    BudgetFitTier budgetFit,
    boolean availableForTripDates,
    int matchScore,
    List<String> matchReasons
) {}
