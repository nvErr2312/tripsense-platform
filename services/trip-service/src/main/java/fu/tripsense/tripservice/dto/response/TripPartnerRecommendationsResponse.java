package fu.tripsense.tripservice.dto.response;

import fu.tripsense.tripservice.partner.dto.PublicRestaurantListingDto;
import java.util.List;
import java.util.Map;
import java.util.UUID;

/** Trip-scoped ranked recommendations for bookable partner stays, rentals, and restaurants. */
public record TripPartnerRecommendationsResponse(
    UUID tripId,
    String destination,
    int nightsCount,
    int rentalDaysCount,
    List<PartnerHotelRecommendationDto> hotels,
    List<PartnerRentalRecommendationDto> rentals,
    List<PartnerRestaurantRecommendationDto> restaurants,
    Map<UUID, PublicRestaurantListingDto> bookableRestaurantsByItemId
) {}
