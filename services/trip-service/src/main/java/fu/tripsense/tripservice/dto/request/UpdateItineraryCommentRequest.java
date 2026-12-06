package fu.tripsense.tripservice.dto.request;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

public record UpdateItineraryCommentRequest(
    @NotBlank(message = "Comment content is required")
        @Size(max = 1000, message = "Comment content must be at most 1000 characters")
        String content) {}
