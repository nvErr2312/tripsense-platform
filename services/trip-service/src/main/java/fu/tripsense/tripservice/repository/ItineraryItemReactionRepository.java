package fu.tripsense.tripservice.repository;

import fu.tripsense.tripservice.entity.ItineraryItemReaction;
import fu.tripsense.tripservice.enums.ItineraryReactionType;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

public interface ItineraryItemReactionRepository
    extends JpaRepository<ItineraryItemReaction, UUID> {

  interface TripReactionCountProjection {
    UUID getItemId();

    ItineraryReactionType getReactionType();

    long getCount();
  }

  interface ItemReactionCountProjection {
    ItineraryReactionType getReactionType();

    long getCount();
  }

  Optional<ItineraryItemReaction> findByItineraryItemIdAndUserId(UUID itineraryItemId, UUID userId);

  List<ItineraryItemReaction> findByTripIdAndUserId(UUID tripId, UUID userId);

  @Query(
      "select r.itineraryItemId as itemId, r.reactionType as reactionType, count(r) as count"
          + " from ItineraryItemReaction r where r.tripId = :tripId"
          + " group by r.itineraryItemId, r.reactionType")
  List<TripReactionCountProjection> countGroupedByTripId(@Param("tripId") UUID tripId);

  @Query(
      "select r.reactionType as reactionType, count(r) as count"
          + " from ItineraryItemReaction r where r.tripId = :tripId and r.itineraryItemId = :itemId"
          + " group by r.reactionType")
  List<ItemReactionCountProjection> countGroupedByItemId(
      @Param("tripId") UUID tripId, @Param("itemId") UUID itemId);
}
