package fu.tripsense.tripservice.dto.response;

import fu.tripsense.tripservice.partner.dto.PublicRestaurantListingDto;
import fu.tripsense.tripservice.partner.dto.RestaurantMenuItemDto;
import java.math.BigDecimal;
import java.util.List;

/** Ranked bookable partner restaurant recommendation with visual menu highlights for a trip. */
public record PartnerRestaurantRecommendationDto(
    PublicRestaurantListingDto restaurant,
    List<RestaurantMenuItemDto> featuredDishes,
    BigDecimal minDishPrice,
    BigDecimal maxDishPrice,
    int matchScore,
    List<String> matchReasons
) {}
