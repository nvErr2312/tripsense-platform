package fu.tripsense.tripservice.controller;

import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.doNothing;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import fu.tripsense.tripservice.dto.response.ItineraryItemCommentPageResponse;
import fu.tripsense.tripservice.dto.response.ItineraryItemCommentResponse;
import fu.tripsense.tripservice.dto.response.ItineraryItemEngagementSummaryDto;
import fu.tripsense.tripservice.dto.response.TripItineraryEngagementResponse;
import fu.tripsense.tripservice.enums.ItineraryReactionType;
import fu.tripsense.tripservice.exception.ForbiddenException;
import fu.tripsense.tripservice.exception.GlobalExceptionHandler;
import fu.tripsense.tripservice.security.CurrentUserProvider;
import fu.tripsense.tripservice.service.ItineraryItemEngagementService;
import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.validation.beanvalidation.LocalValidatorFactoryBean;

@ExtendWith(MockitoExtension.class)
class ItineraryItemEngagementControllerTest {

  @Mock private ItineraryItemEngagementService engagementService;
  @Mock private CurrentUserProvider currentUserProvider;

  private MockMvc mockMvc;
  private UUID userId;
  private UUID tripId;
  private UUID itemId;

  @BeforeEach
  void setUp() {
    userId = UUID.randomUUID();
    tripId = UUID.randomUUID();
    itemId = UUID.randomUUID();

    LocalValidatorFactoryBean validator = new LocalValidatorFactoryBean();
    validator.afterPropertiesSet();

    mockMvc =
        MockMvcBuilders.standaloneSetup(
                new ItineraryItemEngagementController(engagementService, currentUserProvider))
            .setControllerAdvice(new GlobalExceptionHandler())
            .setValidator(validator)
            .build();
  }

  @Test
  @DisplayName("GET /engagement and PUT /reaction return summary DTO")
  void engagementEndpoints_WorkAsSpecified() throws Exception {
    when(currentUserProvider.userId()).thenReturn(userId);
    ItineraryItemEngagementSummaryDto summary =
        new ItineraryItemEngagementSummaryDto(
            itemId, 2L, ItineraryReactionType.HEART, Map.of(ItineraryReactionType.HEART, 1L));
    when(engagementService.getTripEngagement(userId, tripId))
        .thenReturn(new TripItineraryEngagementResponse(Map.of(itemId, summary)));
    when(engagementService.upsertOrToggleReaction(eq(userId), eq(tripId), eq(itemId), any()))
        .thenReturn(summary);

    mockMvc
        .perform(get("/api/trips/{tripId}/itinerary/engagement", tripId))
        .andExpect(status().isOk())
        .andExpect(jsonPath("$.success").value(true))
        .andExpect(jsonPath("$.data.items['" + itemId + "'].commentCount").value(2));

    mockMvc
        .perform(
            put("/api/trips/{tripId}/itinerary/items/{itemId}/reaction", tripId, itemId)
                .contentType(MediaType.APPLICATION_JSON)
                .content("{\"reactionType\":\"HEART\"}"))
        .andExpect(status().isOk())
        .andExpect(jsonPath("$.data.viewerReaction").value("HEART"));
  }

  @Test
  @DisplayName("Comment CRUD validates payload and propagates ForbiddenException cleanly")
  void commentCrud_ValidatesAndEnforcesPermissions() throws Exception {
    when(currentUserProvider.userId()).thenReturn(userId);
    UUID commentId = UUID.randomUUID();
    Instant now = Instant.now();

    mockMvc
        .perform(
            post("/api/trips/{tripId}/itinerary/items/{itemId}/comments", tripId, itemId)
                .contentType(MediaType.APPLICATION_JSON)
                .content("{\"content\":\"   \"}"))
        .andExpect(status().isBadRequest())
        .andExpect(jsonPath("$.code").value("VALIDATION_FAILED"));

    ItineraryItemCommentResponse created =
        new ItineraryItemCommentResponse(
            commentId, tripId, itemId, userId, "Lê Bảo", null, "Hay lắm", true, true, null, now, now);
    when(engagementService.createComment(eq(userId), eq(tripId), eq(itemId), any()))
        .thenReturn(created);
    when(engagementService.listComments(userId, tripId, itemId, 0, 20))
        .thenReturn(new ItineraryItemCommentPageResponse(List.of(created), 1, 1, 20, 0));

    mockMvc
        .perform(
            post("/api/trips/{tripId}/itinerary/items/{itemId}/comments", tripId, itemId)
                .contentType(MediaType.APPLICATION_JSON)
                .content("{\"content\":\"Hay lắm\"}"))
        .andExpect(status().isCreated())
        .andExpect(jsonPath("$.data.authorDisplayName").value("Lê Bảo"));

    mockMvc
        .perform(get("/api/trips/{tripId}/itinerary/items/{itemId}/comments", tripId, itemId))
        .andExpect(status().isOk())
        .andExpect(jsonPath("$.data.content[0].content").value("Hay lắm"));

    when(engagementService.updateComment(eq(userId), eq(tripId), eq(itemId), eq(commentId), any()))
        .thenThrow(new ForbiddenException("COMMENT_EDIT_FORBIDDEN", "Forbidden"));

    mockMvc
        .perform(
            patch(
                    "/api/trips/{tripId}/itinerary/items/{itemId}/comments/{commentId}",
                    tripId,
                    itemId,
                    commentId)
                .contentType(MediaType.APPLICATION_JSON)
                .content("{\"content\":\"Edit attempt\"}"))
        .andExpect(status().isForbidden())
        .andExpect(jsonPath("$.code").value("COMMENT_EDIT_FORBIDDEN"));

    doNothing().when(engagementService).deleteComment(userId, tripId, itemId, commentId);
    mockMvc
        .perform(
            delete(
                "/api/trips/{tripId}/itinerary/items/{itemId}/comments/{commentId}",
                tripId,
                itemId,
                commentId))
        .andExpect(status().isNoContent());
  }
}
