package fu.tripsense.tripservice.dto.response;

import java.util.List;

public record ItineraryItemCommentPageResponse(
    List<ItineraryItemCommentResponse> content,
    long totalElements,
    int totalPages,
    int size,
    int page) {}
