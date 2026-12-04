package fu.tripsense.tripservice.hotel;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.Mockito.*;

import com.fasterxml.jackson.databind.ObjectMapper;
import fu.tripsense.tripservice.dto.response.BookableTripStaysResponse;
import fu.tripsense.tripservice.entity.ItineraryItem;
import fu.tripsense.tripservice.entity.Trip;
import fu.tripsense.tripservice.enums.ItineraryItemStatus;
import fu.tripsense.tripservice.enums.ItineraryItemType;
import fu.tripsense.tripservice.enums.TripStatus;
import fu.tripsense.tripservice.exception.NotFoundException;
import fu.tripsense.tripservice.hotel.BookableTripStayService.BookableHotelCandidate;
import fu.tripsense.tripservice.partner.dto.PublicHotelListingDto;
import fu.tripsense.tripservice.repository.ItineraryItemRepository;
import fu.tripsense.tripservice.repository.TripMemberRepository;
import fu.tripsense.tripservice.repository.TripRepository;
import java.math.BigDecimal;
import java.time.Instant;
import java.time.LocalDate;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.jdbc.core.JdbcTemplate;

class BookableTripStayServiceTest {

  private TripRepository tripRepository;
  private TripMemberRepository tripMemberRepository;
  private ItineraryItemRepository itemRepository;
  private JdbcTemplate jdbcTemplate;
  private BookableTripStayService service;

  private UUID ownerId;
  private UUID strangerId;
  private UUID tripId;
  private Trip daNangTrip;

  @BeforeEach
  void setUp() {
    tripRepository = mock(TripRepository.class);
    tripMemberRepository = mock(TripMemberRepository.class);
    itemRepository = mock(ItineraryItemRepository.class);
    jdbcTemplate = mock(JdbcTemplate.class);
    service =
        new BookableTripStayService(
            tripRepository, tripMemberRepository, itemRepository, jdbcTemplate, new ObjectMapper());

    ownerId = UUID.randomUUID();
    strangerId = UUID.randomUUID();
    tripId = UUID.randomUUID();
    daNangTrip =
        Trip.builder()
            .id(tripId)
            .ownerUserId(ownerId)
            .name("Trip to Đà Nẵng")
            .destinationName("Đà Nẵng")
            .startDate(LocalDate.of(2026, 12, 9))
            .endDate(LocalDate.of(2026, 12, 12))
            .status(TripStatus.DRAFT)
            .build();
  }

  private BookableHotelCandidate candidate(
      String displayName, String destination, String address, String placeId) {
    UUID bizId = UUID.randomUUID();
    UUID propId = UUID.randomUUID();
    PublicHotelListingDto dto =
        PublicHotelListingDto.builder()
            .id(bizId)
            .ownerUserId(UUID.randomUUID())
            .displayName(displayName)
            .destination(destination)
            .address(address)
            .placeId(placeId)
            .propertyId(propId)
            .acceptingNew(true)
            .hasDirectInventory(true)
            .minPricePerNight(new BigDecimal("1200000"))
            .build();
    return new BookableHotelCandidate(
        bizId, propId, placeId, displayName, displayName, destination, address, dto);
  }

  private ItineraryItem item(
      ItineraryItemType type, String title, UUID placeId, String placeRef, String address) {
    return ItineraryItem.builder()
        .id(UUID.randomUUID())
        .tripId(tripId)
        .dayId(UUID.randomUUID())
        .type(type)
        .title(title)
        .placeNameSnapshot(title)
        .placeId(placeId)
        .placeRef(placeRef)
        .placeAddressSnapshot(address)
        .sortOrder(100)
        .status(ItineraryItemStatus.PLANNED)
        .build();
  }

  @Test
  void matchCandidates_neverMatchesMealsActivitiesOrGenericPlaces() {
    UUID registeredPlaceId = UUID.randomUUID();
    BookableHotelCandidate hotel =
        candidate("M Hotel Da Nang", "Đà Nẵng", "286 Võ Nguyên Giáp", registeredPlaceId.toString());

    ItineraryItem meal = item(ItineraryItemType.MEAL, "Mì Quảng Thi", null, "mi-quang-thi", "Đà Nẵng");
    ItineraryItem meal2 =
        item(
            ItineraryItemType.MEAL,
            "Bánh tráng cuốn thịt heo Đại Lộc",
            null,
            "banh-trang-dai-loc",
            "Đà Nẵng");
    ItineraryItem landmark =
        item(ItineraryItemType.PLACE, "Cổng Chùa Linh Ứng", null, "chua-linh-ung", "Sơn Trà");
    ItineraryItem activity =
        item(ItineraryItemType.ACTIVITY, "M Hotel Spa Tour", registeredPlaceId, null, "Đà Nẵng");

    Map<UUID, PublicHotelListingDto> result =
        service.matchCandidates(daNangTrip, List.of(meal, meal2, landmark, activity), List.of(hotel));

    assertThat(result).isEmpty();
  }

  @Test
  void matchCandidates_matchesByExactPlaceIdOrNameWithDestinationGuard() {
    UUID registeredPlaceId = UUID.randomUUID();
    BookableHotelCandidate mHotel =
        candidate("M Hotel Da Nang", "Đà Nẵng", "286 Võ Nguyên Giáp, Đà Nẵng", registeredPlaceId.toString());
    BookableHotelCandidate hanoiSunrise =
        candidate("Sunrise Hotel", "Hà Nội", "12 Hàng Bông, Hà Nội", null);

    ItineraryItem matchedById =
        item(ItineraryItemType.HOTEL, "M Hotel", registeredPlaceId, registeredPlaceId.toString(), null);
    ItineraryItem matchedByName =
        item(ItineraryItemType.HOTEL, "M Hotel Da Nang", null, "external-ref", "Đà Nẵng");
    ItineraryItem unregisteredHotel =
        item(ItineraryItemType.HOTEL, "Hilton Da Nang", null, "hilton-dn", "50 Bạch Đằng, Đà Nẵng");
    ItineraryItem wrongCityHotel =
        item(ItineraryItemType.HOTEL, "Sunrise Hotel", null, "sunrise-dn", "Đà Nẵng");

    Map<UUID, PublicHotelListingDto> result =
        service.matchCandidates(
            daNangTrip,
            List.of(matchedById, matchedByName, unregisteredHotel, wrongCityHotel),
            List.of(mHotel, hanoiSunrise));

    assertThat(result).containsOnlyKeys(matchedById.getId(), matchedByName.getId());
    assertThat(result.get(matchedById.getId()).displayName()).isEqualTo("M Hotel Da Nang");
    assertThat(result.get(matchedByName.getId()).displayName()).isEqualTo("M Hotel Da Nang");
  }

  @Test
  void getBookableStaysForTrip_rejectsNonMemberAndArchivedTrips() {
    when(tripRepository.findById(tripId)).thenReturn(Optional.of(daNangTrip));
    when(tripMemberRepository.existsByTripIdAndUserId(tripId, strangerId)).thenReturn(false);

    assertThatThrownBy(() -> service.getBookableStaysForTrip(strangerId, tripId))
        .isInstanceOf(NotFoundException.class);

    daNangTrip.setArchivedAt(Instant.now());
    assertThatThrownBy(() -> service.getBookableStaysForTrip(ownerId, tripId))
        .isInstanceOf(NotFoundException.class);
  }

  @Test
  void getBookableStaysForTrip_shortCircuitsWhenTripHasOnlyMealsOrSightseeing() {
    when(tripRepository.findById(tripId)).thenReturn(Optional.of(daNangTrip));
    ItineraryItem meal = item(ItineraryItemType.MEAL, "Mì Quảng Thi", null, "mi-quang-thi", "Đà Nẵng");
    when(itemRepository.findByTripIdInOrderByTripIdAscSortOrderAsc(List.of(tripId)))
        .thenReturn(List.of(meal));

    BookableTripStaysResponse response = service.getBookableStaysForTrip(ownerId, tripId);

    assertThat(response.items()).isEmpty();
    verifyNoInteractions(jdbcTemplate);
  }
}
