package fu.tripsense.tripservice.controller;

import fu.tripsense.tripservice.dto.request.CreateItineraryCommentRequest;
import fu.tripsense.tripservice.dto.request.UpdateItineraryCommentRequest;
import fu.tripsense.tripservice.dto.request.UpsertItineraryReactionRequest;
import fu.tripsense.tripservice.dto.response.ApiResponse;
import fu.tripsense.tripservice.dto.response.ItineraryItemCommentPageResponse;
import fu.tripsense.tripservice.dto.response.ItineraryItemCommentResponse;
import fu.tripsense.tripservice.dto.response.ItineraryItemEngagementSummaryDto;
import fu.tripsense.tripservice.dto.response.TripItineraryEngagementResponse;
import fu.tripsense.tripservice.security.CurrentUserProvider;
import fu.tripsense.tripservice.service.ItineraryItemEngagementService;
import jakarta.validation.Valid;
import java.util.UUID;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/trips/{tripId}/itinerary")
@RequiredArgsConstructor
public class ItineraryItemEngagementController {

  private final ItineraryItemEngagementService engagementService;
  private final CurrentUserProvider currentUserProvider;

  @GetMapping("/engagement")
  public ApiResponse<TripItineraryEngagementResponse> getTripEngagement(@PathVariable UUID tripId) {
    return ApiResponse.success(
        engagementService.getTripEngagement(currentUserProvider.userId(), tripId));
  }

  @PutMapping("/items/{itemId}/reaction")
  public ApiResponse<ItineraryItemEngagementSummaryDto> upsertReaction(
      @PathVariable UUID tripId,
      @PathVariable UUID itemId,
      @Valid @RequestBody UpsertItineraryReactionRequest request) {
    return ApiResponse.success(
        engagementService.upsertOrToggleReaction(
            currentUserProvider.userId(), tripId, itemId, request));
  }

  @GetMapping("/items/{itemId}/comments")
  public ApiResponse<ItineraryItemCommentPageResponse> listComments(
      @PathVariable UUID tripId,
      @PathVariable UUID itemId,
      @RequestParam(defaultValue = "0") int page,
      @RequestParam(defaultValue = "20") int size) {
    return ApiResponse.success(
        engagementService.listComments(
            currentUserProvider.userId(), tripId, itemId, page, size));
  }

  @PostMapping("/items/{itemId}/comments")
  public ResponseEntity<ApiResponse<ItineraryItemCommentResponse>> createComment(
      @PathVariable UUID tripId,
      @PathVariable UUID itemId,
      @Valid @RequestBody CreateItineraryCommentRequest request) {
    ItineraryItemCommentResponse created =
        engagementService.createComment(currentUserProvider.userId(), tripId, itemId, request);
    return ResponseEntity.status(HttpStatus.CREATED)
        .body(ApiResponse.success("Comment created", created));
  }

  @PatchMapping("/items/{itemId}/comments/{commentId}")
  public ApiResponse<ItineraryItemCommentResponse> updateComment(
      @PathVariable UUID tripId,
      @PathVariable UUID itemId,
      @PathVariable UUID commentId,
      @Valid @RequestBody UpdateItineraryCommentRequest request) {
    return ApiResponse.success(
        "Comment updated",
        engagementService.updateComment(
            currentUserProvider.userId(), tripId, itemId, commentId, request));
  }

  @DeleteMapping("/items/{itemId}/comments/{commentId}")
  @ResponseStatus(HttpStatus.NO_CONTENT)
  public void deleteComment(
      @PathVariable UUID tripId, @PathVariable UUID itemId, @PathVariable UUID commentId) {
    engagementService.deleteComment(currentUserProvider.userId(), tripId, itemId, commentId);
  }
}
