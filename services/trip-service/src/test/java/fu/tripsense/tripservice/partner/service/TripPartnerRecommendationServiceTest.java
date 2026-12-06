package fu.tripsense.tripservice.partner.service;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.*;

import fu.tripsense.tripservice.dto.response.BudgetFitTier;
import fu.tripsense.tripservice.dto.response.TripPartnerRecommendationsResponse;
import fu.tripsense.tripservice.entity.ItineraryItem;
import fu.tripsense.tripservice.entity.Trip;
import fu.tripsense.tripservice.enums.ItineraryItemStatus;
import fu.tripsense.tripservice.enums.ItineraryItemType;
import fu.tripsense.tripservice.enums.TripStatus;
import fu.tripsense.tripservice.exception.NotFoundException;
import fu.tripsense.tripservice.hotel.PublicHotelService;
import fu.tripsense.tripservice.partner.dto.PublicHotelListingDto;
import fu.tripsense.tripservice.partner.dto.PublicRentalListingDto;
import fu.tripsense.tripservice.partner.dto.PublicRestaurantListingDto;
import fu.tripsense.tripservice.partner.dto.RentalItemDto;
import fu.tripsense.tripservice.partner.dto.RestaurantMenuItemDto;
import fu.tripsense.tripservice.partner.enums.PickupOption;
import fu.tripsense.tripservice.partner.enums.RentalCategory;
import fu.tripsense.tripservice.repository.ItineraryItemRepository;
import fu.tripsense.tripservice.repository.TripMemberRepository;
import fu.tripsense.tripservice.repository.TripRepository;
import java.math.BigDecimal;
import java.time.Instant;
import java.time.LocalDate;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.core.RowMapper;

class TripPartnerRecommendationServiceTest {

  private TripRepository tripRepository;
  private TripMemberRepository tripMemberRepository;
  private ItineraryItemRepository itineraryItemRepository;
  private PublicHotelService publicHotelService;
  private PublicRentalService publicRentalService;
  private RestaurantService restaurantService;
  private JdbcTemplate jdbcTemplate;
  private TripPartnerRecommendationService service;

  private UUID ownerId;
  private UUID memberId;
  private UUID strangerId;
  private UUID tripId;
  private Trip daNangTrip;

  @BeforeEach
  void setUp() {
    tripRepository = mock(TripRepository.class);
    tripMemberRepository = mock(TripMemberRepository.class);
    itineraryItemRepository = mock(ItineraryItemRepository.class);
    publicHotelService = mock(PublicHotelService.class);
    publicRentalService = mock(PublicRentalService.class);
    restaurantService = mock(RestaurantService.class);
    jdbcTemplate = mock(JdbcTemplate.class);
    service =
        new TripPartnerRecommendationService(
            tripRepository,
            tripMemberRepository,
            itineraryItemRepository,
            publicHotelService,
            publicRentalService,
            restaurantService,
            jdbcTemplate);

    when(itineraryItemRepository.findByTripIdInOrderByTripIdAscSortOrderAsc(any()))
        .thenReturn(List.of());
    when(restaurantService.searchPublicRestaurants(any())).thenReturn(List.of());

    ownerId = UUID.randomUUID();
    memberId = UUID.randomUUID();
    strangerId = UUID.randomUUID();
    tripId = UUID.randomUUID();
    daNangTrip =
        Trip.builder()
            .id(tripId)
            .ownerUserId(ownerId)
            .name("Chuyến đi Đà Nẵng")
            .destinationName("Đà Nẵng")
            .startDate(LocalDate.of(2026, 12, 10))
            .endDate(LocalDate.of(2026, 12, 12))
            .budgetAmount(new BigDecimal("6000000"))
            .budgetCurrency("VND")
            .status(TripStatus.DRAFT)
            .build();
  }

  private PublicHotelListingDto hotel(
      UUID propId,
      String name,
      String destination,
      String address,
      boolean verified,
      boolean accepting,
      boolean hasInventory,
      String nightlyPrice) {
    return PublicHotelListingDto.builder()
        .id(UUID.randomUUID())
        .ownerUserId(UUID.randomUUID())
        .displayName(name)
        .destination(destination)
        .address(address)
        .propertyId(propId)
        .verifiedPartner(verified)
        .acceptingNew(accepting)
        .hasDirectInventory(hasInventory)
        .minPricePerNight(nightlyPrice != null ? new BigDecimal(nightlyPrice) : null)
        .build();
  }

  private PublicRentalListingDto rental(
      String name,
      String destination,
      String address,
      boolean verified,
      boolean accepting,
      List<RentalItemDto> items) {
    BigDecimal minPrice =
        items.stream()
            .map(RentalItemDto::pricePerDay)
            .min(BigDecimal::compareTo)
            .orElse(null);
    return PublicRentalListingDto.builder()
        .id(UUID.randomUUID())
        .ownerUserId(UUID.randomUUID())
        .displayName(name)
        .destination(destination)
        .address(address)
        .verifiedPartner(verified)
        .acceptingNew(accepting)
        .hasDirectInventory(!items.isEmpty())
        .minPricePerDay(minPrice)
        .items(items)
        .build();
  }

  private RentalItemDto rentalItem(
      String name, RentalCategory category, String pricePerDay, boolean delivery, int stock) {
    return RentalItemDto.builder()
        .id(UUID.randomUUID())
        .businessId(UUID.randomUUID())
        .name(name)
        .category(category)
        .pricePerDay(new BigDecimal(pricePerDay))
        .totalInventory(stock)
        .deliveryAvailable(delivery)
        .pickupOption(delivery ? PickupOption.BOTH : PickupOption.STORE_PICKUP)
        .active(true)
        .createdAt(Instant.now())
        .updatedAt(Instant.now())
        .build();
  }

  @Test
  void getRecommendations_blocksUnauthorizedUserAndArchivedTrips() {
    when(tripRepository.findById(tripId)).thenReturn(Optional.of(daNangTrip));
    when(tripMemberRepository.existsByTripIdAndUserId(tripId, strangerId)).thenReturn(false);

    assertThatThrownBy(() -> service.getRecommendationsForTrip(strangerId, tripId, 4, 4))
        .isInstanceOf(NotFoundException.class);

    Trip archived =
        Trip.builder()
            .id(tripId)
            .ownerUserId(ownerId)
            .destinationName("Đà Nẵng")
            .startDate(LocalDate.of(2026, 12, 10))
            .endDate(LocalDate.of(2026, 12, 12))
            .status(TripStatus.ARCHIVED)
            .archivedAt(Instant.now())
            .build();
    when(tripRepository.findById(tripId)).thenReturn(Optional.of(archived));

    assertThatThrownBy(() -> service.getRecommendationsForTrip(ownerId, tripId, 4, 4))
        .isInstanceOf(NotFoundException.class);
  }

  @Test
  void getRecommendations_allowsTripMemberAndFiltersStrictlyByDestinationBudgetAndInventory() {
    when(tripRepository.findById(tripId)).thenReturn(Optional.of(daNangTrip));
    when(tripMemberRepository.existsByTripIdAndUserId(tripId, memberId)).thenReturn(true);

    UUID verifiedProp = UUID.randomUUID();
    UUID budgetProp = UUID.randomUUID();
    UUID luxuryProp = UUID.randomUUID();
    UUID hanoiProp = UUID.randomUUID();
    UUID pausedProp = UUID.randomUUID();

    // Trip budget = 6,000,000 -> stay ceiling (45%) = 2,700,000 -> max (1.6x) = 4,320,000 for 2 nights
    PublicHotelListingDto verifiedMatch =
        hotel(verifiedProp, "M Hotel Da Nang", "Da Nang", "My Khe", true, true, true, "1100000");
    PublicHotelListingDto valueMatch =
        hotel(budgetProp, "Son Tra Cozy Stay", "Đà Nẵng", "Sơn Trà", false, true, true, "800000");
    PublicHotelListingDto tooExpensive =
        hotel(luxuryProp, "Ultra Luxury Villa", "Đà Nẵng", "Bãi Bắc", true, true, true, "3500000");
    PublicHotelListingDto wrongCity =
        hotel(hanoiProp, "Hanoi Old Quarter", "Hà Nội", "Hoàn Kiếm", true, true, true, "900000");
    PublicHotelListingDto notAccepting =
        hotel(pausedProp, "Paused Hotel", "Đà Nẵng", "Hải Châu", true, false, true, "900000");

    when(publicHotelService.searchPublicHotels("Đà Nẵng"))
        .thenReturn(List.of(valueMatch, verifiedMatch, tooExpensive, wrongCity, notAccepting));

    // Only verifiedProp has explicit trip-date inventory confirmed
    when(jdbcTemplate.query(anyString(), any(RowMapper.class), any(Object[].class)))
        .thenReturn(List.of(verifiedProp));

    // Rentals: mobility ceiling (25%) = 1,500,000 -> 3 rental days
    RentalItemDto scooter =
        rentalItem("Honda Lead", RentalCategory.MOTORBIKE_SCOOTER, "130000", true, 5);
    RentalItemDto outOfStock =
        rentalItem("Vision", RentalCategory.MOTORBIKE_SCOOTER, "110000", true, 0);
    RentalItemDto sedan = rentalItem("Toyota Vios", RentalCategory.CAR_4_SEATS, "800000", false, 2);

    PublicRentalListingDto goodRental =
        rental("Da Nang Scooter Hub", "Da Nang", "Hai Chau", true, true, List.of(outOfStock, scooter));
    PublicRentalListingDto otherCityRental =
        rental("Saigon Wheels", "Ho Chi Minh", "District 1", true, true, List.of(sedan));

    when(publicRentalService.searchPublicRentals(eq("Đà Nẵng"), eq(null), eq(true)))
        .thenReturn(List.of(goodRental, otherCityRental));

    TripPartnerRecommendationsResponse res =
        service.getRecommendationsForTrip(memberId, tripId, 4, 4);

    assertThat(res.nightsCount()).isEqualTo(2);
    assertThat(res.rentalDaysCount()).isEqualTo(3);

    // Hotels: verifiedMatch (date available + verified + within budget) ranked #1; valueMatch #2;
    // tooExpensive, wrongCity, notAccepting excluded!
    assertThat(res.hotels()).hasSize(2);
    assertThat(res.hotels().get(0).hotel().displayName()).isEqualTo("M Hotel Da Nang");
    assertThat(res.hotels().get(0).availableForTripDates()).isTrue();
    assertThat(res.hotels().get(0).estimatedTripTotal()).isEqualByComparingTo("2200000");
    assertThat(res.hotels().get(0).budgetFit()).isEqualTo(BudgetFitTier.WITHIN_BUDGET);

    assertThat(res.hotels().get(1).hotel().displayName()).isEqualTo("Son Tra Cozy Stay");
    assertThat(res.hotels().get(1).budgetFit()).isEqualTo(BudgetFitTier.VALUE_PICK);

    // Rentals: only Da Nang rental matched, out-of-stock item skipped, scooter selected
    assertThat(res.rentals()).hasSize(1);
    assertThat(res.rentals().get(0).featuredItem().name()).isEqualTo("Honda Lead");
    assertThat(res.rentals().get(0).estimatedTripTotal()).isEqualByComparingTo("390000");
    assertThat(res.rentals().get(0).budgetFit()).isEqualTo(BudgetFitTier.VALUE_PICK);
    assertThat(res.rentals().get(0).matchReasons()).contains("DELIVERY_AVAILABLE", "VERIFIED_PARTNER");
  }

  @Test
  void getRecommendations_returnsEmptyListsSilentlyWhenDestinationHasNoEligiblePartners() {
    Trip sapaTrip =
        Trip.builder()
            .id(tripId)
            .ownerUserId(ownerId)
            .destinationName("Sapa")
            .startDate(LocalDate.of(2026, 12, 10))
            .endDate(LocalDate.of(2026, 12, 12))
            .status(TripStatus.DRAFT)
            .build();
    when(tripRepository.findById(tripId)).thenReturn(Optional.of(sapaTrip));
    when(publicHotelService.searchPublicHotels("Sapa"))
        .thenReturn(
            List.of(
                hotel(UUID.randomUUID(), "Da Nang Default", "Đà Nẵng", "Mỹ Khê", true, true, true, "900000")));
    when(publicRentalService.searchPublicRentals("Sapa", null, true)).thenReturn(List.of());

    TripPartnerRecommendationsResponse res =
        service.getRecommendationsForTrip(ownerId, tripId, 4, 4);

    assertThat(res.hotels()).isEmpty();
    assertThat(res.rentals()).isEmpty();
    assertThat(res.restaurants()).isEmpty();
    assertThat(res.bookableRestaurantsByItemId()).isEmpty();
  }

  @Test
  void getRecommendations_ranksVisualMenuRestaurantsAndStrictlyMatchesMealItems() {
    when(tripRepository.findById(tripId)).thenReturn(Optional.of(daNangTrip));
    when(publicHotelService.searchPublicHotels("Đà Nẵng")).thenReturn(List.of());
    when(publicRentalService.searchPublicRentals("Đà Nẵng", null, true)).thenReturn(List.of());

    UUID partnerPlaceId = UUID.randomUUID();
    RestaurantMenuItemDto dishWithPhoto =
        RestaurantMenuItemDto.builder()
            .id(UUID.randomUUID())
            .name("Tôm Hùm Nướng Phô Mai")
            .price(new BigDecimal("240000"))
            .currency("VND")
            .imageUrl("https://res.cloudinary.com/demo/lobster.jpg")
            .available(true)
            .displayOrder(1)
            .build();
    RestaurantMenuItemDto dishNoPhoto =
        RestaurantMenuItemDto.builder()
            .id(UUID.randomUUID())
            .name("Mì Quảng Đặc Biệt")
            .price(new BigDecimal("65000"))
            .currency("VND")
            .available(true)
            .displayOrder(2)
            .build();

    PublicRestaurantListingDto visualPartner =
        PublicRestaurantListingDto.builder()
            .id(UUID.randomUUID())
            .ownerUserId(UUID.randomUUID())
            .displayName("Hải Sản Năm Đảnh")
            .destination("Đà Nẵng")
            .address("Sơn Trà, Đà Nẵng")
            .openingHours("10:00 - 22:00")
            .placeId(partnerPlaceId.toString())
            .cuisineTags(List.of("Hải sản", "Đặc sản"))
            .menu(List.of(dishNoPhoto, dishWithPhoto))
            .verifiedPartner(true)
            .acceptingNew(true)
            .build();

    PublicRestaurantListingDto textOnlyPartner =
        PublicRestaurantListingDto.builder()
            .id(UUID.randomUUID())
            .ownerUserId(UUID.randomUUID())
            .displayName("Quán Bún Chả Cá Bà Lữ")
            .destination("Đà Nẵng")
            .address("Hải Châu, Đà Nẵng")
            .menu(List.of())
            .verifiedPartner(false)
            .acceptingNew(true)
            .build();

    PublicRestaurantListingDto pausedPartner =
        PublicRestaurantListingDto.builder()
            .id(UUID.randomUUID())
            .ownerUserId(UUID.randomUUID())
            .displayName("Paused Seafood")
            .destination("Đà Nẵng")
            .acceptingNew(false)
            .build();

    PublicRestaurantListingDto hanoiPartner =
        PublicRestaurantListingDto.builder()
            .id(UUID.randomUUID())
            .ownerUserId(UUID.randomUUID())
            .displayName("Phở Hà Nội")
            .destination("Hà Nội")
            .address("Hoàn Kiếm, Hà Nội")
            .acceptingNew(true)
            .build();

    when(restaurantService.searchPublicRestaurants("Đà Nẵng"))
        .thenReturn(List.of(textOnlyPartner, visualPartner, pausedPartner, hanoiPartner));

    UUID matchedMealId = UUID.randomUUID();
    UUID unmatchedMealId = UUID.randomUUID();
    UUID hotelItemId = UUID.randomUUID();

    ItineraryItem matchedMeal =
        ItineraryItem.builder()
            .id(matchedMealId)
            .tripId(tripId)
            .dayId(UUID.randomUUID())
            .type(ItineraryItemType.MEAL)
            .title("Hải Sản Năm Đảnh")
            .placeId(partnerPlaceId)
            .placeNameSnapshot("Hải Sản Năm Đảnh")
            .sortOrder(100)
            .status(ItineraryItemStatus.PLANNED)
            .build();
    ItineraryItem unmatchedMeal =
        ItineraryItem.builder()
            .id(unmatchedMealId)
            .tripId(tripId)
            .dayId(UUID.randomUUID())
            .type(ItineraryItemType.MEAL)
            .title("Mì Quảng Thi")
            .placeNameSnapshot("Mì Quảng Thi")
            .sortOrder(200)
            .status(ItineraryItemStatus.PLANNED)
            .build();
    ItineraryItem hotelItem =
        ItineraryItem.builder()
            .id(hotelItemId)
            .tripId(tripId)
            .dayId(UUID.randomUUID())
            .type(ItineraryItemType.HOTEL)
            .title("Hải Sản Năm Đảnh")
            .sortOrder(300)
            .status(ItineraryItemStatus.PLANNED)
            .build();

    when(itineraryItemRepository.findByTripIdInOrderByTripIdAscSortOrderAsc(List.of(tripId)))
        .thenReturn(List.of(matchedMeal, unmatchedMeal, hotelItem));

    TripPartnerRecommendationsResponse res =
        service.getRecommendationsForTrip(ownerId, tripId, 4, 4, 4);

    // Visual menu + verified partner ranked #1, photo dish prioritized first, min/max price computed
    assertThat(res.restaurants()).hasSize(2);
    assertThat(res.restaurants().get(0).restaurant().displayName()).isEqualTo("Hải Sản Năm Đảnh");
    assertThat(res.restaurants().get(0).featuredDishes().get(0).name())
        .isEqualTo("Tôm Hùm Nướng Phô Mai");
    assertThat(res.restaurants().get(0).minDishPrice()).isEqualByComparingTo("65000");
    assertThat(res.restaurants().get(0).maxDishPrice()).isEqualByComparingTo("240000");
    assertThat(res.restaurants().get(0).matchReasons()).contains("HAS_VISUAL_MENU", "VERIFIED_PARTNER");

    // Strict MEAL matching: matchedMeal matched; unmatchedMeal and HOTEL item NOT matched!
    assertThat(res.bookableRestaurantsByItemId()).containsOnlyKeys(matchedMealId);
    assertThat(res.bookableRestaurantsByItemId().get(matchedMealId).displayName())
        .isEqualTo("Hải Sản Năm Đảnh");
  }
}
