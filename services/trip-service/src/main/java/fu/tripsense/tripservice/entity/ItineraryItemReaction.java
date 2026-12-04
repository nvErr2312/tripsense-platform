package fu.tripsense.tripservice.entity;

import fu.tripsense.tripservice.enums.ItineraryReactionType;
import jakarta.persistence.*;
import java.time.Instant;
import java.util.UUID;
import lombok.*;

@Entity
@Table(
    name = "itinerary_item_reactions",
    uniqueConstraints = {
      @UniqueConstraint(
          name = "uq_itinerary_item_reactions_item_user",
          columnNames = {"itinerary_item_id", "user_id"})
    })
@Getter
@Setter
@NoArgsConstructor
@AllArgsConstructor
@Builder
public class ItineraryItemReaction {

  @Id
  private UUID id;

  @Column(name = "trip_id", nullable = false)
  private UUID tripId;

  @Column(name = "itinerary_item_id", nullable = false)
  private UUID itineraryItemId;

  @Column(name = "user_id", nullable = false)
  private UUID userId;

  @Enumerated(EnumType.STRING)
  @Column(name = "reaction_type", nullable = false, length = 24)
  private ItineraryReactionType reactionType;

  @Column(name = "created_at", nullable = false, updatable = false)
  private Instant createdAt;

  @Column(name = "updated_at", nullable = false)
  private Instant updatedAt;

  @PrePersist
  void prePersist() {
    if (id == null) {
      id = UUID.randomUUID();
    }
    Instant now = Instant.now();
    if (createdAt == null) {
      createdAt = now;
    }
    if (updatedAt == null) {
      updatedAt = now;
    }
  }
}
