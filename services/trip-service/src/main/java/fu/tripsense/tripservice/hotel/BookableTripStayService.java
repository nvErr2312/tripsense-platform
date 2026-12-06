package fu.tripsense.tripservice.hotel;

import com.fasterxml.jackson.core.type.TypeReference;
import com.fasterxml.jackson.databind.ObjectMapper;
import fu.tripsense.tripservice.dto.response.BookableTripStaysResponse;
import fu.tripsense.tripservice.entity.ItineraryItem;
import fu.tripsense.tripservice.entity.Trip;
import fu.tripsense.tripservice.enums.ItineraryItemType;
import fu.tripsense.tripservice.enums.TripStatus;
import fu.tripsense.tripservice.exception.NotFoundException;
import fu.tripsense.tripservice.partner.dto.PublicHotelListingDto;
import fu.tripsense.tripservice.partner.service.ListingTextSearchSupport;
import fu.tripsense.tripservice.repository.ItineraryItemRepository;
import fu.tripsense.tripservice.repository.TripMemberRepository;
import fu.tripsense.tripservice.repository.TripRepository;
import java.math.BigDecimal;
import java.util.Arrays;
import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * Matches trip itinerary accommodation stops strictly against approved, active partner hotels
 * with rentable room inventory.
 */
@Slf4j
@Service
@RequiredArgsConstructor
public class BookableTripStayService {

  private static final TypeReference<Map<String, Object>> MAP_TYPE = new TypeReference<>() {};
  private static final Set<String> LODGING_STOP_WORDS =
      Set.of(
          "khach",
          "san",
          "hotel",
          "resort",
          "motel",
          "hostel",
          "homestay",
          "inn",
          "the",
          "villa",
          "suites",
          "boutique",
          "spa",
          "lodging");
  private static final List<String> LODGING_KEYWORDS =
      List.of("hotel", "khach san", "resort", "homestay", "hostel", "villa");

  private final TripRepository tripRepository;
  private final TripMemberRepository tripMemberRepository;
  private final ItineraryItemRepository itemRepository;
  private final JdbcTemplate jdbcTemplate;
  private final ObjectMapper objectMapper;

  public record BookableHotelCandidate(
      UUID businessId,
      UUID propertyId,
      String placeId,
      String displayName,
      String propertyName,
      String destination,
      String address,
      PublicHotelListingDto listing) {}

  @Transactional(readOnly = true)
  public BookableTripStaysResponse getBookableStaysForTrip(UUID userId, UUID tripId) {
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

    List<ItineraryItem> items =
        itemRepository.findByTripIdInOrderByTripIdAscSortOrderAsc(List.of(tripId));
    if (items.isEmpty()) {
      return new BookableTripStaysResponse(Collections.emptyMap());
    }

    boolean hasAnyCandidateItem =
        items.stream().anyMatch(BookableTripStayService::isCandidateAccommodationItem);
    if (!hasAnyCandidateItem) {
      return new BookableTripStaysResponse(Collections.emptyMap());
    }

    List<BookableHotelCandidate> candidates = loadActiveBookableHotelCandidates();
    if (candidates.isEmpty()) {
      return new BookableTripStaysResponse(Collections.emptyMap());
    }

    return new BookableTripStaysResponse(matchCandidates(trip, items, candidates));
  }

  public Map<UUID, PublicHotelListingDto> matchCandidates(
      Trip trip, List<ItineraryItem> items, List<BookableHotelCandidate> candidates) {
    if (items == null || items.isEmpty() || candidates == null || candidates.isEmpty()) {
      return Collections.emptyMap();
    }

    Map<UUID, PublicHotelListingDto> matched = new LinkedHashMap<>();
    for (ItineraryItem item : items) {
      if (item == null || item.getId() == null || !isCandidateAccommodationItem(item)) {
        continue;
      }
      PublicHotelListingDto hit = findBestMatch(trip, item, candidates);
      if (hit != null) {
        matched.put(item.getId(), hit);
      }
    }
    return matched;
  }

  static boolean isCandidateAccommodationItem(ItineraryItem item) {
    if (item == null || item.getType() == null) {
      return false;
    }
    if (item.getType() == ItineraryItemType.HOTEL) {
      return true;
    }
    if (item.getType() != ItineraryItemType.PLACE) {
      return false;
    }
    if (item.getPlaceId() != null
        || (item.getPlaceRef() != null && !item.getPlaceRef().isBlank())) {
      return true;
    }
    return hasLodgingKeyword(item.getPlaceNameSnapshot()) || hasLodgingKeyword(item.getTitle());
  }

  private static boolean hasLodgingKeyword(String raw) {
    String folded = ListingTextSearchSupport.fold(raw);
    if (folded.isEmpty()) {
      return false;
    }
    for (String keyword : LODGING_KEYWORDS) {
      if (folded.contains(keyword)) {
        return true;
      }
    }
    return false;
  }

  private PublicHotelListingDto findBestMatch(
      Trip trip, ItineraryItem item, List<BookableHotelCandidate> candidates) {
    String itemPlaceId = item.getPlaceId() != null ? item.getPlaceId().toString() : null;
    String itemPlaceRef = trimToNull(item.getPlaceRef());

    // Tier 1: Exact ID match against partner placeId, hotel_property.id, or partner_business.id
    for (BookableHotelCandidate candidate : candidates) {
      if (matchesAnyId(itemPlaceId, itemPlaceRef, candidate)) {
        return candidate.listing();
      }
    }

    // Tier 2: Strict lodging name + destination guard (never match generic PLACE without lodging context)
    boolean explicitLodgingItem =
        item.getType() == ItineraryItemType.HOTEL
            || hasLodgingKeyword(item.getPlaceNameSnapshot())
            || hasLodgingKeyword(item.getTitle());
    if (!explicitLodgingItem) {
      return null;
    }

    for (BookableHotelCandidate candidate : candidates) {
      if (matchesByNameAndLocation(trip, item, candidate)) {
        return candidate.listing();
      }
    }
    return null;
  }

  private static boolean matchesAnyId(
      String itemPlaceId, String itemPlaceRef, BookableHotelCandidate candidate) {
    return equalsIgnoreCaseNonBlank(itemPlaceId, candidate.placeId())
        || equalsIgnoreCaseNonBlank(itemPlaceRef, candidate.placeId())
        || equalsIgnoreCaseNonBlank(
            itemPlaceId, candidate.propertyId() != null ? candidate.propertyId().toString() : null)
        || equalsIgnoreCaseNonBlank(
            itemPlaceRef, candidate.propertyId() != null ? candidate.propertyId().toString() : null)
        || equalsIgnoreCaseNonBlank(
            itemPlaceId, candidate.businessId() != null ? candidate.businessId().toString() : null)
        || equalsIgnoreCaseNonBlank(
            itemPlaceRef,
            candidate.businessId() != null ? candidate.businessId().toString() : null);
  }

  private static boolean matchesByNameAndLocation(
      Trip trip, ItineraryItem item, BookableHotelCandidate candidate) {
    String itemTitle = normalizeAlphaNum(item.getTitle());
    String itemPlaceName = normalizeAlphaNum(item.getPlaceNameSnapshot());
    String candDisplayName = normalizeAlphaNum(candidate.displayName());
    String candPropertyName = normalizeAlphaNum(candidate.propertyName());

    boolean exactFullMatch =
        equalsNonBlank(itemTitle, candDisplayName)
            || equalsNonBlank(itemTitle, candPropertyName)
            || equalsNonBlank(itemPlaceName, candDisplayName)
            || equalsNonBlank(itemPlaceName, candPropertyName);

    boolean coreMatch =
        matchesCoreName(itemTitle, candDisplayName)
            || matchesCoreName(itemTitle, candPropertyName)
            || matchesCoreName(itemPlaceName, candDisplayName)
            || matchesCoreName(itemPlaceName, candPropertyName);

    if (!exactFullMatch && !coreMatch) {
      return false;
    }

    String candidateLocation =
        normalizeAlphaNum(
            (candidate.destination() != null ? candidate.destination() : "")
                + " "
                + (candidate.address() != null ? candidate.address() : ""));
    if (candidateLocation.isEmpty()) {
      return exactFullMatch;
    }

    String tripDestination = normalizeAlphaNum(trip != null ? trip.getDestinationName() : null);
    String itemAddress = normalizeAlphaNum(item.getPlaceAddressSnapshot());

    if (!tripDestination.isEmpty()) {
      boolean destMatches =
          candidateLocation.contains(tripDestination)
              || containsAnySignificantToken(tripDestination, candidateLocation);
      if (!destMatches) {
        return false;
      }
    }

    if (!exactFullMatch && !itemAddress.isEmpty()) {
      return containsAnySignificantToken(itemAddress, candidateLocation);
    }

    return true;
  }

  private static boolean matchesCoreName(String normItemName, String normCandName) {
    if (normItemName.isEmpty() || normCandName.isEmpty()) {
      return false;
    }
    String coreItem = stripLodgingStopWords(normItemName);
    String coreCand = stripLodgingStopWords(normCandName);
    if (coreItem.length() < 2 || coreCand.length() < 2) {
      return false;
    }
    if (coreItem.equals(coreCand)) {
      return true;
    }
    return coreItem.length() >= 5
        && coreCand.length() >= 5
        && (coreItem.contains(coreCand) || coreCand.contains(coreItem));
  }

  private static String stripLodgingStopWords(String normalized) {
    return Arrays.stream(normalized.split(" "))
        .filter(token -> !token.isEmpty() && !LODGING_STOP_WORDS.contains(token))
        .reduce((a, b) -> a + " " + b)
        .orElse("");
  }

  private static boolean containsAnySignificantToken(String source, String target) {
    for (String token : source.split(" ")) {
      if (token.length() >= 3 && target.contains(token)) {
        return true;
      }
    }
    return false;
  }

  private static String normalizeAlphaNum(String raw) {
    String folded = ListingTextSearchSupport.fold(raw);
    if (folded.isEmpty()) {
      return "";
    }
    return folded.replaceAll("[^a-z0-9\\s]", " ").replaceAll("\\s+", " ").trim();
  }

  private static boolean equalsNonBlank(String a, String b) {
    return a != null && !a.isEmpty() && a.equals(b);
  }

  private static boolean equalsIgnoreCaseNonBlank(String a, String b) {
    return a != null && b != null && !a.isBlank() && !b.isBlank() && a.trim().equalsIgnoreCase(b.trim());
  }

  private static String trimToNull(String value) {
    if (value == null) return null;
    String trimmed = value.trim();
    return trimmed.isEmpty() ? null : trimmed;
  }

  private List<BookableHotelCandidate> loadActiveBookableHotelCandidates() {
    String sql =
        """
        SELECT
            b.id AS business_id,
            b.owner_user_id,
            b.display_name,
            b.accepting_new,
            b.draft_profile_json::text AS draft_profile_json,
            pa.profile_snapshot::text AS approved_snapshot_json,
            p.id AS property_id,
            p.name AS property_name,
            p.destination AS property_destination,
            p.address AS property_address,
            p.check_in_time,
            p.check_out_time,
            MIN(i.nightly_price) AS min_price_per_night,
            EXISTS (
                SELECT 1 FROM partner_subscription s
                WHERE s.business_id = b.id
                  AND s.status = 'ACTIVE'
                  AND s.valid_to IS NOT NULL
                  AND s.valid_to > CURRENT_TIMESTAMP
            ) AS verified_partner
        FROM partner_business b
        JOIN hotel_property p ON p.business_id = b.id AND p.status = 'ACTIVE'
        JOIN hotel_room_type rt ON rt.property_id = p.id
        JOIN hotel_inventory i ON i.room_type_id = rt.id
            AND i.stay_date >= CURRENT_DATE
            AND i.stop_sell = false
            AND (i.held + i.booked) < i.allocation
        LEFT JOIN partner_application pa ON pa.id = b.approved_revision_id
        WHERE b.kind = 'HOTEL'
          AND b.approval_validity = 'VALID'
          AND b.operation_state = 'ACTIVE'
          AND b.publication_state = 'PUBLISHED'
          AND b.accepting_new = true
          AND b.requires_reverification = false
        GROUP BY
            b.id, b.owner_user_id, b.display_name, b.accepting_new,
            b.draft_profile_json, pa.profile_snapshot,
            p.id, p.name, p.destination, p.address, p.check_in_time, p.check_out_time
        """;

    return jdbcTemplate.query(
        sql,
        (rs, rowNum) -> {
          UUID businessId = (UUID) rs.getObject("business_id");
          UUID ownerUserId = (UUID) rs.getObject("owner_user_id");
          UUID propertyId = (UUID) rs.getObject("property_id");
          String displayName = rs.getString("display_name");
          String propertyName = rs.getString("property_name");
          String propDest = rs.getString("property_destination");
          String propAddr = rs.getString("property_address");
          String checkInTime = rs.getString("check_in_time");
          String checkOutTime = rs.getString("check_out_time");
          BigDecimal minPrice = rs.getBigDecimal("min_price_per_night");
          boolean verified = rs.getBoolean("verified_partner");
          boolean acceptingNew = rs.getBoolean("accepting_new");

          Map<String, Object> snapshot = parseJsonMap(rs.getString("approved_snapshot_json"));
          if (snapshot.isEmpty()) {
            snapshot = parseJsonMap(rs.getString("draft_profile_json"));
          }

          String placeId = stringVal(snapshot.get("placeId"));
          String snapshotDest = stringVal(snapshot.get("destination"));
          String snapshotAddr = stringVal(snapshot.get("address"));
          String resolvedDestination =
              snapshotDest != null ? snapshotDest : (propDest != null ? propDest : "Đà Nẵng");
          String resolvedAddress =
              snapshotAddr != null ? snapshotAddr : (propAddr != null ? propAddr : displayName);

          PublicHotelListingDto dto =
              PublicHotelListingDto.builder()
                  .id(businessId)
                  .ownerUserId(ownerUserId)
                  .displayName(displayName)
                  .address(resolvedAddress)
                  .destination(resolvedDestination)
                  .placeId(placeId)
                  .checkInTime(checkInTime != null ? checkInTime : "14:00")
                  .checkOutTime(checkOutTime != null ? checkOutTime : "11:00")
                  .verifiedPartner(verified)
                  .acceptingNew(acceptingNew)
                  .badgeLabel(verified ? "Verified Partner" : null)
                  .propertyId(propertyId)
                  .hasDirectInventory(minPrice != null)
                  .minPricePerNight(minPrice)
                  .build();

          return new BookableHotelCandidate(
              businessId,
              propertyId,
              placeId,
              displayName,
              propertyName,
              resolvedDestination,
              resolvedAddress,
              dto);
        });
  }

  private Map<String, Object> parseJsonMap(String json) {
    if (json == null || json.isBlank()) {
      return Collections.emptyMap();
    }
    try {
      Map<String, Object> parsed = objectMapper.readValue(json, MAP_TYPE);
      return parsed != null ? parsed : Collections.emptyMap();
    } catch (Exception ex) {
      log.warn("Failed to parse partner snapshot JSON: {}", ex.getMessage());
      return Collections.emptyMap();
    }
  }

  private static String stringVal(Object value) {
    if (value instanceof String s && !s.isBlank()) {
      return s.trim();
    }
    return null;
  }
}
