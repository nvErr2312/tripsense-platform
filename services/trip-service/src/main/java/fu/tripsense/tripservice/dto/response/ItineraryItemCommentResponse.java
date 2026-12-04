package fu.tripsense.tripservice.dto.response;

import java.time.Instant;
import java.util.UUID;

public record ItineraryItemCommentResponse(
    UUID id,
    UUID tripId,
    UUID itemId,
    UUID authorUserId,
    String authorDisplayName,
    String authorAvatarUrl,
    String content,
    boolean canEdit,
    boolean canDelete,
    Instant editedAt,
    Instant createdAt,
    Instant updatedAt) {}
