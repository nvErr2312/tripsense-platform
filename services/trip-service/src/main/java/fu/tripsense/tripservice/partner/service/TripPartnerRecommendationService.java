package fu.tripsense.tripservice.partner.service;

import fu.tripsense.tripservice.dto.response.BudgetFitTier;
import fu.tripsense.tripservice.dto.response.PartnerHotelRecommendationDto;
import fu.tripsense.tripservice.dto.response.PartnerRentalRecommendationDto;
import fu.tripsense.tripservice.dto.response.PartnerRestaurantRecommendationDto;
import fu.tripsense.tripservice.dto.response.TripPartnerRecommendationsResponse;
import fu.tripsense.tripservice.entity.ItineraryItem;
import fu.tripsense.tripservice.entity.Trip;
import fu.tripsense.tripservice.enums.ItineraryItemType;
import fu.tripsense.tripservice.enums.TripStatus;
import fu.tripsense.tripservice.exception.NotFoundException;
import fu.tripsense.tripservice.hotel.PublicHotelService;
import fu.tripsense.tripservice.partner.dto.PublicHotelListingDto;
import fu.tripsense.tripservice.partner.dto.PublicRentalListingDto;
import fu.tripsense.tripservice.partner.dto.PublicRestaurantListingDto;
import fu.tripsense.tripservice.partner.dto.RentalItemDto;
import fu.tripsense.tripservice.partner.dto.RestaurantMenuItemDto;
import fu.tripsense.tripservice.repository.ItineraryItemRepository;
import fu.tripsense.tripservice.repository.TripMemberRepository;
import fu.tripsense.tripservice.repository.TripRepository;
import java.math.BigDecimal;
import java.time.LocalDate;
import java.time.temporal.ChronoUnit;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Collections;
import java.util.Comparator;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import java.util.UUID;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * Deterministic recommendation engine surfacing eligible TripSense partner hotels and vehicle
 * rentals tailored to a specific trip's destination, dates, and budget.
 */
@Slf4j
@Service
@RequiredArgsConstructor
public class TripPartnerRecommendationService {

  private static final BigDecimal STAY_BUDGET_SHARE = new BigDecimal("0.45");
  private static final BigDecimal MOBILITY_BUDGET_SHARE = new BigDecimal("0.25");
  private static final BigDecimal VALUE_THRESHOLD = new BigDecimal("0.75");
  private static final BigDecimal WITHIN_THRESHOLD = new BigDecimal("1.15");
  private static final BigDecimal HOTEL_MAX_MULTIPLIER = new BigDecimal("1.60");
  private static final BigDecimal RENTAL_MAX_MULTIPLIER = new BigDecimal("2.00");
  private static final List<String> DINING_KEYWORDS =
      List.of("nha hang", "quan an", "hai san", "bbq", "buffet", "bistro", "restaurant", "dining");
  private static final Set<String> DINING_STOP_WORDS =
      Set.of("nha", "hang", "quan", "an", "restaurant", "bistro", "dining", "kitchen", "eatery");

  private final TripRepository tripRepository;
  private final TripMemberRepository tripMemberRepository;
  private final ItineraryItemRepository itineraryItemRepository;
  private final PublicHotelService publicHotelService;
  private final PublicRentalService publicRentalService;
  private final RestaurantService restaurantService;
  private final JdbcTemplate jdbcTemplate;

  @Transactional(readOnly = true)
  public TripPartnerRecommendationsResponse getRecommendationsForTrip(
      UUID userId, UUID tripId, int maxHotels, int maxRentals) {
    return getRecommendationsForTrip(userId, tripId, maxHotels, maxRentals, 4);
  }

  @Transactional(readOnly = true)
  public TripPartnerRecommendationsResponse getRecommendationsForTrip(
      UUID userId, UUID tripId, int maxHotels, int maxRentals, int maxRestaurants) {
    Trip trip =
        tripRepository
            .findById(tripId)
            .orElseThrow(() -> new NotFoundException("TRIP_NOT_FOUND", "Trip not found"));
    if (trip.getStatus() == TripStatus.ARCHIVED || trip.getArchivedAt() != null) {
      throw new NotFoundException("TRIP_NOT_FOUND", "Trip not found");
    }
    if (!trip.getOwnerUserId().equals(userId)
        && !tripMemberRepository.existsByTripIdAndUserId(tripId, userId)) {
      throw new NotFoundException("TRIP_NOT_FOUND", "Trip not found");
    }

    int clampedMaxHotels = Math.max(1, Math.min(8, maxHotels));
    int clampedMaxRentals = Math.max(1, Math.min(8, maxRentals));
    int clampedMaxRestaurants = Math.max(1, Math.min(8, maxRestaurants));
    int nightsCount = computeNightsCount(trip.getStartDate(), trip.getEndDate());
    int rentalDaysCount = computeRentalDaysCount(trip.getStartDate(), trip.getEndDate());
    String destination = trip.getDestinationName() != null ? trip.getDestinationName().trim() : "";

    if (destination.isEmpty()) {
      return new TripPartnerRecommendationsResponse(
          tripId, "", nightsCount, rentalDaysCount, List.of(), List.of(), List.of(), Map.of());
    }

    List<PublicHotelListingDto> rawHotels = safeSearchHotels(destination);
    Set<UUID> dateAvailablePropertyIds = loadDateAvailablePropertyIds(rawHotels, trip);
    List<PartnerHotelRecommendationDto> rankedHotels =
        rankHotels(trip, nightsCount, rawHotels, dateAvailablePropertyIds, clampedMaxHotels);

    List<PublicRentalListingDto> rawRentals = safeSearchRentals(destination);
    List<PartnerRentalRecommendationDto> rankedRentals =
        rankRentals(trip, rentalDaysCount, rawRentals, clampedMaxRentals);

    List<PublicRestaurantListingDto> rawRestaurants = safeSearchRestaurants(destination);
    List<PartnerRestaurantRecommendationDto> rankedRestaurants =
        rankRestaurants(trip, rawRestaurants, clampedMaxRestaurants);

    List<ItineraryItem> itineraryItems =
        itineraryItemRepository.findByTripIdInOrderByTripIdAscSortOrderAsc(List.of(tripId));
    Map<UUID, PublicRestaurantListingDto> bookableRestaurantsByItemId =
        matchBookableRestaurants(trip, itineraryItems, rawRestaurants);

    return new TripPartnerRecommendationsResponse(
        tripId,
        destination,
        nightsCount,
        rentalDaysCount,
        rankedHotels,
        rankedRentals,
        rankedRestaurants,
        bookableRestaurantsByItemId);
  }

  List<PartnerHotelRecommendationDto> rankHotels(
      Trip trip,
      int nightsCount,
      List<PublicHotelListingDto> candidates,
      Set<UUID> dateAvailablePropertyIds,
      int limit) {
    if (candidates == null || candidates.isEmpty() || limit <= 0) {
      return List.of();
    }
    String tripDest = trip.getDestinationName();
    BigDecimal stayBudgetCeiling = computeShareCeiling(trip.getBudgetAmount(), STAY_BUDGET_SHARE);

    List<PartnerHotelRecommendationDto> scored = new ArrayList<>();
    for (PublicHotelListingDto hotel : candidates) {
      if (hotel == null
          || !hotel.acceptingNew()
          || !hotel.hasDirectInventory()
          || hotel.minPricePerNight() == null
          || hotel.minPricePerNight().compareTo(BigDecimal.ZERO) <= 0) {
        continue;
      }
      if (!matchesDestination(tripDest, hotel.destination(), hotel.address(), hotel.displayName())) {
        continue;
      }

      BigDecimal estimatedTotal =
          hotel.minPricePerNight().multiply(BigDecimal.valueOf(Math.max(1, nightsCount)));
      BudgetFitTier budgetFit =
          classifyBudgetFit(estimatedTotal, stayBudgetCeiling, HOTEL_MAX_MULTIPLIER);
      if (budgetFit == null) {
        // Exceeds reasonable budget cap — do not recommend unaffordable stay
        continue;
      }

      boolean availableForDates =
          hotel.propertyId() != null && dateAvailablePropertyIds.contains(hotel.propertyId());

      int score = 35; // Destination match
      List<String> reasons = new ArrayList<>();
      reasons.add("DESTINATION_MATCH");

      if (availableForDates) {
        score += 25;
        reasons.add("AVAILABLE_FOR_TRIP_DATES");
      }

      if (budgetFit == BudgetFitTier.VALUE_PICK) {
        score += 25;
        reasons.add("VALUE_PICK");
      } else if (budgetFit == BudgetFitTier.WITHIN_BUDGET) {
        score += 25;
        reasons.add("WITHIN_BUDGET");
      } else if (budgetFit == BudgetFitTier.FLEXIBLE) {
        score += 18;
      } else if (budgetFit == BudgetFitTier.UPGRADE_OPTION) {
        score += 10;
        reasons.add("UPGRADE_OPTION");
      }

      if (hotel.verifiedPartner()) {
        score += 15;
        reasons.add("VERIFIED_PARTNER");
      }

      scored.add(
          new PartnerHotelRecommendationDto(
              hotel, estimatedTotal, budgetFit, availableForDates, score, List.copyOf(reasons)));
    }

    scored.sort(
        Comparator.comparingInt(PartnerHotelRecommendationDto::matchScore)
            .reversed()
            .thenComparing(
                PartnerHotelRecommendationDto::estimatedTripTotal,
                Comparator.nullsLast(Comparator.naturalOrder()))
            .thenComparing(
                dto -> dto.hotel().displayName() != null ? dto.hotel().displayName() : "",
                String.CASE_INSENSITIVE_ORDER));

    return scored.size() > limit ? List.copyOf(scored.subList(0, limit)) : List.copyOf(scored);
  }

  List<PartnerRentalRecommendationDto> rankRentals(
      Trip trip, int rentalDaysCount, List<PublicRentalListingDto> candidates, int limit) {
    if (candidates == null || candidates.isEmpty() || limit <= 0) {
      return List.of();
    }
    String tripDest = trip.getDestinationName();
    BigDecimal mobilityCeiling = computeShareCeiling(trip.getBudgetAmount(), MOBILITY_BUDGET_SHARE);

    List<PartnerRentalRecommendationDto> scored = new ArrayList<>();
    for (PublicRentalListingDto rental : candidates) {
      if (rental == null || !rental.acceptingNew() || !rental.hasDirectInventory()) {
        continue;
      }
      if (!matchesDestination(
          tripDest, rental.destination(), rental.address(), rental.displayName())) {
        continue;
      }

      RentalItemDto featuredItem = selectFeaturedRentalItem(rental.items());
      if (featuredItem == null) {
        continue;
      }

      BigDecimal estimatedTotal =
          featuredItem.pricePerDay().multiply(BigDecimal.valueOf(Math.max(1, rentalDaysCount)));
      BudgetFitTier budgetFit =
          classifyBudgetFit(estimatedTotal, mobilityCeiling, RENTAL_MAX_MULTIPLIER);
      if (budgetFit == null) {
        continue;
      }

      int score = 35; // Destination match
      List<String> reasons = new ArrayList<>();
      reasons.add("DESTINATION_MATCH");

      if (featuredItem.deliveryAvailable()) {
        score += 25;
        reasons.add("DELIVERY_AVAILABLE");
      } else {
        score += 12;
      }

      if (budgetFit == BudgetFitTier.VALUE_PICK) {
        score += 25;
        reasons.add("VALUE_PICK");
      } else if (budgetFit == BudgetFitTier.WITHIN_BUDGET) {
        score += 25;
        reasons.add("WITHIN_BUDGET");
      } else if (budgetFit == BudgetFitTier.FLEXIBLE) {
        score += 18;
      } else if (budgetFit == BudgetFitTier.UPGRADE_OPTION) {
        score += 10;
        reasons.add("UPGRADE_OPTION");
      }

      if (rental.verifiedPartner()) {
        score += 15;
        reasons.add("VERIFIED_PARTNER");
      }

      scored.add(
          new PartnerRentalRecommendationDto(
              rental, featuredItem, estimatedTotal, budgetFit, score, List.copyOf(reasons)));
    }

    scored.sort(
        Comparator.comparingInt(PartnerRentalRecommendationDto::matchScore)
            .reversed()
            .thenComparing(
                PartnerRentalRecommendationDto::estimatedTripTotal,
                Comparator.nullsLast(Comparator.naturalOrder()))
            .thenComparing(
                dto -> dto.rental().displayName() != null ? dto.rental().displayName() : "",
                String.CASE_INSENSITIVE_ORDER));

    return scored.size() > limit ? List.copyOf(scored.subList(0, limit)) : List.copyOf(scored);
  }

  List<PartnerRestaurantRecommendationDto> rankRestaurants(
      Trip trip, List<PublicRestaurantListingDto> candidates, int limit) {
    if (candidates == null || candidates.isEmpty() || limit <= 0) {
      return List.of();
    }
    String tripDest = trip.getDestinationName();
    List<PartnerRestaurantRecommendationDto> scored = new ArrayList<>();

    for (PublicRestaurantListingDto restaurant : candidates) {
      if (restaurant == null || !restaurant.acceptingNew()) {
        continue;
      }
      if (!matchesDestination(
          tripDest, restaurant.destination(), restaurant.address(), restaurant.displayName())) {
        continue;
      }

      List<RestaurantMenuItemDto> availableDishes =
          restaurant.menu() != null
              ? restaurant.menu().stream()
                  .filter(Objects::nonNull)
                  .filter(RestaurantMenuItemDto::available)
                  .toList()
              : List.of();

      List<RestaurantMenuItemDto> featuredDishes =
          availableDishes.stream()
              .sorted(
                  Comparator.comparing(
                          (RestaurantMenuItemDto d) -> hasHttpImage(d.imageUrl()),
                          Comparator.reverseOrder())
                      .thenComparingInt(RestaurantMenuItemDto::displayOrder)
                      .thenComparing(
                          RestaurantMenuItemDto::price,
                          Comparator.nullsLast(Comparator.naturalOrder()))
                      .thenComparing(
                          d -> d.name() != null ? d.name() : "", String.CASE_INSENSITIVE_ORDER))
              .limit(3)
              .toList();

      boolean hasVisualMenu = featuredDishes.stream().anyMatch(d -> hasHttpImage(d.imageUrl()));
      boolean hasMenu = !availableDishes.isEmpty();

      BigDecimal minPrice =
          availableDishes.stream()
              .map(RestaurantMenuItemDto::price)
              .filter(p -> p != null && p.compareTo(BigDecimal.ZERO) > 0)
              .min(BigDecimal::compareTo)
              .orElse(null);
      BigDecimal maxPrice =
          availableDishes.stream()
              .map(RestaurantMenuItemDto::price)
              .filter(p -> p != null && p.compareTo(BigDecimal.ZERO) > 0)
              .max(BigDecimal::compareTo)
              .orElse(null);

      int score = 35; // Destination match
      List<String> reasons = new ArrayList<>();
      reasons.add("DESTINATION_MATCH");

      if (hasVisualMenu) {
        score += 25;
        reasons.add("HAS_VISUAL_MENU");
      } else if (hasMenu) {
        score += 12;
        reasons.add("HAS_MENU");
      }

      boolean hasMetadata =
          (restaurant.cuisineTags() != null && !restaurant.cuisineTags().isEmpty())
              || (restaurant.openingHours() != null && !restaurant.openingHours().isBlank());
      if (hasMetadata) {
        score += 20;
      }

      if (restaurant.verifiedPartner()) {
        score += 20;
        reasons.add("VERIFIED_PARTNER");
      }

      scored.add(
          new PartnerRestaurantRecommendationDto(
              restaurant, featuredDishes, minPrice, maxPrice, score, List.copyOf(reasons)));
    }

    scored.sort(
        Comparator.comparingInt(PartnerRestaurantRecommendationDto::matchScore)
            .reversed()
            .thenComparing(
                dto ->
                    (int)
                        dto.featuredDishes().stream()
                            .filter(d -> hasHttpImage(d.imageUrl()))
                            .count(),
                Comparator.reverseOrder())
            .thenComparing(
                dto -> dto.restaurant().displayName() != null ? dto.restaurant().displayName() : "",
                String.CASE_INSENSITIVE_ORDER));

    return scored.size() > limit ? List.copyOf(scored.subList(0, limit)) : List.copyOf(scored);
  }

  Map<UUID, PublicRestaurantListingDto> matchBookableRestaurants(
      Trip trip, List<ItineraryItem> items, List<PublicRestaurantListingDto> candidates) {
    if (items == null || items.isEmpty() || candidates == null || candidates.isEmpty()) {
      return Collections.emptyMap();
    }
    List<PublicRestaurantListingDto> eligible =
        candidates.stream()
            .filter(Objects::nonNull)
            .filter(PublicRestaurantListingDto::acceptingNew)
            .filter(
                r ->
                    matchesDestination(
                        trip.getDestinationName(), r.destination(), r.address(), r.displayName()))
            .toList();
    if (eligible.isEmpty()) {
      return Collections.emptyMap();
    }

    Map<UUID, PublicRestaurantListingDto> matched = new LinkedHashMap<>();
    for (ItineraryItem item : items) {
      if (item == null || item.getId() == null || !isCandidateDiningItem(item)) {
        continue;
      }
      PublicRestaurantListingDto hit = findBestRestaurantMatch(item, eligible);
      if (hit != null) {
        matched.put(item.getId(), hit);
      }
    }
    return matched;
  }

  static boolean isCandidateDiningItem(ItineraryItem item) {
    if (item == null || item.getType() == null) {
      return false;
    }
    if (item.getType() == ItineraryItemType.MEAL) {
      return true;
    }
    if (item.getType() != ItineraryItemType.PLACE) {
      return false;
    }
    String foldedTitle = ListingTextSearchSupport.fold(item.getTitle());
    String foldedPlace = ListingTextSearchSupport.fold(item.getPlaceNameSnapshot());
    for (String keyword : DINING_KEYWORDS) {
      if (foldedTitle.contains(keyword) || foldedPlace.contains(keyword)) {
        return true;
      }
    }
    return false;
  }

  private static PublicRestaurantListingDto findBestRestaurantMatch(
      ItineraryItem item, List<PublicRestaurantListingDto> eligible) {
    String itemPlaceId = item.getPlaceId() != null ? item.getPlaceId().toString() : null;
    String itemPlaceRef =
        item.getPlaceRef() != null && !item.getPlaceRef().isBlank()
            ? item.getPlaceRef().trim()
            : null;

    // Priority 1: Exact placeId or partner business id match
    for (PublicRestaurantListingDto candidate : eligible) {
      String candidatePlaceId =
          candidate.placeId() != null && !candidate.placeId().isBlank()
              ? candidate.placeId().trim()
              : null;
      String candidateBizId = candidate.id() != null ? candidate.id().toString() : null;
      if (candidatePlaceId != null
          && (candidatePlaceId.equalsIgnoreCase(itemPlaceId)
              || candidatePlaceId.equalsIgnoreCase(itemPlaceRef))) {
        return candidate;
      }
      if (candidateBizId != null && candidateBizId.equalsIgnoreCase(itemPlaceRef)) {
        return candidate;
      }
    }

    // Priority 2: Strict folded core name match within the same destination
    String itemCore = extractDiningCoreName(item.getPlaceNameSnapshot(), item.getTitle());
    if (itemCore.length() < 4) {
      return null;
    }
    for (PublicRestaurantListingDto candidate : eligible) {
      String candCore = extractDiningCoreName(candidate.displayName(), null);
      if (candCore.length() < 4) {
        continue;
      }
      if (candCore.equals(itemCore) || candCore.contains(itemCore) || itemCore.contains(candCore)) {
        return candidate;
      }
    }
    return null;
  }

  private static String extractDiningCoreName(String primary, String fallback) {
    String raw = primary != null && !primary.isBlank() ? primary : fallback;
    String folded = ListingTextSearchSupport.fold(raw).replaceAll("[^a-z0-9\\s]", " ");
    if (folded.isBlank()) {
      return "";
    }
    List<String> tokens =
        Arrays.stream(folded.split("\\s+"))
            .filter(token -> !token.isBlank() && !DINING_STOP_WORDS.contains(token))
            .toList();
    return String.join(" ", tokens);
  }

  private static boolean hasHttpImage(String url) {
    return url != null && (url.startsWith("http://") || url.startsWith("https://"));
  }

  private List<PublicRestaurantListingDto> safeSearchRestaurants(String destination) {
    try {
      List<PublicRestaurantListingDto> results = restaurantService.searchPublicRestaurants(destination);
      return results != null ? results : List.of();
    } catch (Exception ex) {
      log.warn(
          "Failed to search public restaurants for destination '{}': {}",
          destination,
          ex.getMessage());
      return List.of();
    }
  }

  static int computeNightsCount(LocalDate startDate, LocalDate endDate) {
    if (startDate == null || endDate == null) {
      return 1;
    }
    long diff = ChronoUnit.DAYS.between(startDate, endDate);
    return (int) Math.max(1L, diff);
  }

  static int computeRentalDaysCount(LocalDate startDate, LocalDate endDate) {
    if (startDate == null || endDate == null) {
      return 1;
    }
    long diff = ChronoUnit.DAYS.between(startDate, endDate) + 1;
    return (int) Math.max(1L, diff);
  }

  static boolean matchesDestination(
      String tripDestination, String listingDestination, String listingAddress, String listingName) {
    String foldedTripDest = ListingTextSearchSupport.fold(tripDestination);
    if (foldedTripDest.length() < 2) {
      return false;
    }
    String foldedListingDest = ListingTextSearchSupport.fold(listingDestination);
    if (!foldedListingDest.isEmpty()
        && (foldedListingDest.contains(foldedTripDest)
            || foldedTripDest.contains(foldedListingDest))) {
      return true;
    }
    if (ListingTextSearchSupport.containsFolded(listingAddress, foldedTripDest)) {
      return true;
    }
    return ListingTextSearchSupport.containsFolded(listingName, foldedTripDest);
  }

  static BudgetFitTier classifyBudgetFit(
      BigDecimal estimatedTotal, BigDecimal shareCeiling, BigDecimal maxMultiplier) {
    if (shareCeiling == null || shareCeiling.compareTo(BigDecimal.ZERO) <= 0) {
      return BudgetFitTier.FLEXIBLE;
    }
    if (estimatedTotal == null || estimatedTotal.compareTo(BigDecimal.ZERO) <= 0) {
      return BudgetFitTier.FLEXIBLE;
    }
    BigDecimal maxAllowed = shareCeiling.multiply(maxMultiplier);
    if (estimatedTotal.compareTo(maxAllowed) > 0) {
      return null;
    }
    if (estimatedTotal.compareTo(shareCeiling.multiply(VALUE_THRESHOLD)) <= 0) {
      return BudgetFitTier.VALUE_PICK;
    }
    if (estimatedTotal.compareTo(shareCeiling.multiply(WITHIN_THRESHOLD)) <= 0) {
      return BudgetFitTier.WITHIN_BUDGET;
    }
    return BudgetFitTier.UPGRADE_OPTION;
  }

  private static BigDecimal computeShareCeiling(BigDecimal tripBudget, BigDecimal share) {
    if (tripBudget == null || tripBudget.compareTo(BigDecimal.ZERO) <= 0) {
      return null;
    }
    return tripBudget.multiply(share);
  }

  private static RentalItemDto selectFeaturedRentalItem(List<RentalItemDto> items) {
    if (items == null || items.isEmpty()) {
      return null;
    }
    return items.stream()
        .filter(Objects::nonNull)
        .filter(RentalItemDto::active)
        .filter(item -> item.totalInventory() > 0)
        .filter(item -> item.pricePerDay() != null && item.pricePerDay().compareTo(BigDecimal.ZERO) > 0)
        .min(
            Comparator.comparing(RentalItemDto::pricePerDay)
                .thenComparing(RentalItemDto::deliveryAvailable, Comparator.reverseOrder())
                .thenComparing(
                    item -> item.name() != null ? item.name() : "", String.CASE_INSENSITIVE_ORDER))
        .orElse(null);
  }

  private List<PublicHotelListingDto> safeSearchHotels(String destination) {
    try {
      List<PublicHotelListingDto> results = publicHotelService.searchPublicHotels(destination);
      return results != null ? results : List.of();
    } catch (Exception ex) {
      log.warn("Failed to search public hotels for destination '{}': {}", destination, ex.getMessage());
      return List.of();
    }
  }

  private List<PublicRentalListingDto> safeSearchRentals(String destination) {
    try {
      List<PublicRentalListingDto> results =
          publicRentalService.searchPublicRentals(destination, null, true);
      return results != null ? results : List.of();
    } catch (Exception ex) {
      log.warn("Failed to search public rentals for destination '{}': {}", destination, ex.getMessage());
      return List.of();
    }
  }

  private Set<UUID> loadDateAvailablePropertyIds(List<PublicHotelListingDto> hotels, Trip trip) {
    if (hotels == null || hotels.isEmpty() || trip.getStartDate() == null) {
      return Collections.emptySet();
    }
    List<UUID> propertyIds =
        hotels.stream()
            .filter(Objects::nonNull)
            .map(PublicHotelListingDto::propertyId)
            .filter(Objects::nonNull)
            .distinct()
            .toList();
    if (propertyIds.isEmpty()) {
      return Collections.emptySet();
    }

    LocalDate today = LocalDate.now();
    LocalDate checkIn = trip.getStartDate().isBefore(today) ? today : trip.getStartDate();
    LocalDate checkOut =
        trip.getEndDate() != null && trip.getEndDate().isAfter(checkIn)
            ? trip.getEndDate()
            : checkIn.plusDays(1);

    String placeholders = String.join(",", Collections.nCopies(propertyIds.size(), "?"));
    String sql =
        """
        SELECT DISTINCT p.id
        FROM hotel_property p
        JOIN hotel_room_type rt ON rt.property_id = p.id
        JOIN hotel_inventory i ON i.room_type_id = rt.id
        WHERE p.id IN (%s)
          AND i.stay_date >= ?
          AND i.stay_date < ?
          AND i.stop_sell = false
          AND i.held + i.booked < i.allocation
        """
            .formatted(placeholders);

    Object[] params = new Object[propertyIds.size() + 2];
    for (int i = 0; i < propertyIds.size(); i++) {
      params[i] = propertyIds.get(i);
    }
    params[propertyIds.size()] = checkIn;
    params[propertyIds.size() + 1] = checkOut;

    try {
      List<UUID> available =
          jdbcTemplate.query(sql, (rs, rowNum) -> (UUID) rs.getObject("id"), params);
      return new HashSet<>(available);
    } catch (Exception ex) {
      log.debug("Trip date inventory availability check skipped: {}", ex.getMessage());
      return Collections.emptySet();
    }
  }
}
