package fu.tripsense.tripservice.repository;

import fu.tripsense.tripservice.entity.ItineraryItemComment;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

public interface ItineraryItemCommentRepository extends JpaRepository<ItineraryItemComment, UUID> {

  interface ItemCommentCountProjection {
    UUID getItemId();

    long getCount();
  }

  Page<ItineraryItemComment> findByTripIdAndItineraryItemIdOrderByCreatedAtAscIdAsc(
      UUID tripId, UUID itineraryItemId, Pageable pageable);

  Optional<ItineraryItemComment> findByIdAndTripIdAndItineraryItemId(
      UUID id, UUID tripId, UUID itineraryItemId);

  long countByTripIdAndItineraryItemId(UUID tripId, UUID itineraryItemId);

  @Query(
      "select c.itineraryItemId as itemId, count(c) as count from ItineraryItemComment c"
          + " where c.tripId = :tripId group by c.itineraryItemId")
  List<ItemCommentCountProjection> countGroupedByItemId(@Param("tripId") UUID tripId);
}
