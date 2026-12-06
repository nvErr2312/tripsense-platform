package fu.tripsense.tripservice.dto.response;

import fu.tripsense.tripservice.partner.dto.PublicRentalListingDto;
import fu.tripsense.tripservice.partner.dto.RentalItemDto;
import java.math.BigDecimal;
import java.util.List;

/** Ranked bookable partner vehicle rental recommendation for a specific trip. */
public record PartnerRentalRecommendationDto(
    PublicRentalListingDto rental,
    RentalItemDto featuredItem,
    BigDecimal estimatedTripTotal,
    BudgetFitTier budgetFit,
    int matchScore,
    List<String> matchReasons
) {}
