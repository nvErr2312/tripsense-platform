package fu.tripsense.tripservice.dto.response;

import fu.tripsense.tripservice.partner.dto.PublicHotelListingDto;
import java.util.Map;
import java.util.UUID;

public record BookableTripStaysResponse(Map<UUID, PublicHotelListingDto> items) {}
