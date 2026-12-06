package fu.tripsense.tripservice.service;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anySet;
import static org.mockito.Mockito.*;

import fu.tripsense.tripservice.client.UserPublicProfileClient;
import fu.tripsense.tripservice.client.UserPublicProfileClient.PublicProfileSummary;
import fu.tripsense.tripservice.dto.request.CreateItineraryCommentRequest;
import fu.tripsense.tripservice.dto.request.UpdateItineraryCommentRequest;
import fu.tripsense.tripservice.dto.request.UpsertItineraryReactionRequest;
import fu.tripsense.tripservice.dto.response.ItineraryItemCommentPageResponse;
import fu.tripsense.tripservice.dto.response.ItineraryItemCommentResponse;
import fu.tripsense.tripservice.dto.response.ItineraryItemEngagementSummaryDto;
import fu.tripsense.tripservice.dto.response.TripItemEngagementEventResponse;
import fu.tripsense.tripservice.dto.response.TripItineraryEngagementResponse;
import fu.tripsense.tripservice.entity.ItineraryItem;
import fu.tripsense.tripservice.entity.ItineraryItemComment;
import fu.tripsense.tripservice.entity.ItineraryItemReaction;
import fu.tripsense.tripservice.entity.Trip;
import fu.tripsense.tripservice.entity.TripMember;
import fu.tripsense.tripservice.enums.ItineraryEngagementEventType;
import fu.tripsense.tripservice.enums.ItineraryReactionType;
import fu.tripsense.tripservice.enums.TripMemberRole;
import fu.tripsense.tripservice.enums.TripStatus;
import fu.tripsense.tripservice.exception.ForbiddenException;
import fu.tripsense.tripservice.exception.NotFoundException;
import fu.tripsense.tripservice.exception.ValidationException;
import fu.tripsense.tripservice.repository.ItineraryItemCommentRepository;
import fu.tripsense.tripservice.repository.ItineraryItemCommentRepository.ItemCommentCountProjection;
import fu.tripsense.tripservice.repository.ItineraryItemReactionRepository;
import fu.tripsense.tripservice.repository.ItineraryItemReactionRepository.ItemReactionCountProjection;
import fu.tripsense.tripservice.repository.ItineraryItemReactionRepository.TripReactionCountProjection;
import fu.tripsense.tripservice.repository.ItineraryItemRepository;
import fu.tripsense.tripservice.repository.TripMemberRepository;
import fu.tripsense.tripservice.repository.TripRepository;
import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.ArgumentCaptor;
import org.mockito.InjectMocks;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.data.domain.PageImpl;
import org.springframework.data.domain.Pageable;

@ExtendWith(MockitoExtension.class)
class ItineraryItemEngagementServiceTest {

  @Mock private TripRepository tripRepository;
  @Mock private TripMemberRepository tripMemberRepository;
  @Mock private ItineraryItemRepository itineraryItemRepository;
  @Mock private ItineraryItemCommentRepository commentRepository;
  @Mock private ItineraryItemReactionRepository reactionRepository;
  @Mock private UserPublicProfileClient userPublicProfileClient;
  @Mock private CollaborationRealtime collaborationRealtime;

  @InjectMocks private ItineraryItemEngagementService service;

  private UUID tripId;
  private UUID ownerId;
  private UUID viewerId;
  private UUID strangerId;
  private UUID itemId;
  private Trip activeTrip;
  private ItineraryItem item;

  @BeforeEach
  void setUp() {
    tripId = UUID.randomUUID();
    ownerId = UUID.randomUUID();
    viewerId = UUID.randomUUID();
    strangerId = UUID.randomUUID();
    itemId = UUID.randomUUID();

    activeTrip =
        Trip.builder().id(tripId).ownerUserId(ownerId).status(TripStatus.DRAFT).build();
    item = ItineraryItem.builder().id(itemId).tripId(tripId).title("Bà Nà Hills").build();
  }

  @Test
  @DisplayName("getTripEngagement rejects non-member and archived trips with 404 NotFoundException")
  void getTripEngagement_RejectsNonMemberAndArchived() {
    when(tripRepository.findById(tripId)).thenReturn(Optional.of(activeTrip));
    when(tripMemberRepository.findByTripIdAndUserId(tripId, strangerId))
        .thenReturn(Optional.empty());

    assertThrows(NotFoundException.class, () -> service.getTripEngagement(strangerId, tripId));

    activeTrip.setStatus(TripStatus.ARCHIVED);
    assertThrows(NotFoundException.class, () -> service.getTripEngagement(ownerId, tripId));
  }

  @Test
  @DisplayName("getTripEngagement aggregates batched counts and viewer reaction for members")
  void getTripEngagement_ReturnsBatchedSummary() {
    when(tripRepository.findById(tripId)).thenReturn(Optional.of(activeTrip));
    when(tripMemberRepository.findByTripIdAndUserId(tripId, viewerId))
        .thenReturn(
            Optional.of(TripMember.builder().trip(activeTrip).userId(viewerId).role(TripMemberRole.VIEWER).build()));

    when(commentRepository.countGroupedByItemId(tripId))
        .thenReturn(
            List.of(
                new ItemCommentCountProjection() {
                  @Override
                  public UUID getItemId() {
                    return itemId;
                  }

                  @Override
                  public long getCount() {
                    return 3L;
                  }
                }));

    when(reactionRepository.countGroupedByTripId(tripId))
        .thenReturn(
            List.of(
                new TripReactionCountProjection() {
                  @Override
                  public UUID getItemId() {
                    return itemId;
                  }

                  @Override
                  public ItineraryReactionType getReactionType() {
                    return ItineraryReactionType.HEART;
                  }

                  @Override
                  public long getCount() {
                    return 2L;
                  }
                }));

    when(reactionRepository.findByTripIdAndUserId(tripId, viewerId))
        .thenReturn(
            List.of(
                ItineraryItemReaction.builder()
                    .itineraryItemId(itemId)
                    .userId(viewerId)
                    .reactionType(ItineraryReactionType.HEART)
                    .build()));

    TripItineraryEngagementResponse response = service.getTripEngagement(viewerId, tripId);
    assertNotNull(response.items().get(itemId));
    assertEquals(3L, response.items().get(itemId).commentCount());
    assertEquals(ItineraryReactionType.HEART, response.items().get(itemId).viewerReaction());
    assertEquals(2L, response.items().get(itemId).reactionCounts().get(ItineraryReactionType.HEART));
  }

  @Test
  @DisplayName("upsertOrToggleReaction inserts, switches, toggles off, and broadcasts SSE event")
  void upsertOrToggleReaction_Lifecycle() {
    when(tripRepository.findById(tripId)).thenReturn(Optional.of(activeTrip));
    when(itineraryItemRepository.findByIdAndTripId(itemId, tripId)).thenReturn(Optional.of(item));
    when(commentRepository.countByTripIdAndItineraryItemId(tripId, itemId)).thenReturn(0L);

    // 1. Insert HEART
    when(reactionRepository.findByItineraryItemIdAndUserId(itemId, ownerId))
        .thenReturn(Optional.empty());
    when(reactionRepository.saveAndFlush(any(ItineraryItemReaction.class)))
        .thenAnswer(inv -> inv.getArgument(0));
    when(reactionRepository.countGroupedByItemId(tripId, itemId))
        .thenReturn(
            List.of(
                new ItemReactionCountProjection() {
                  @Override
                  public ItineraryReactionType getReactionType() {
                    return ItineraryReactionType.HEART;
                  }

                  @Override
                  public long getCount() {
                    return 1L;
                  }
                }));

    ItineraryItemEngagementSummaryDto added =
        service.upsertOrToggleReaction(
            ownerId, tripId, itemId, new UpsertItineraryReactionRequest(ItineraryReactionType.HEART));
    assertEquals(ItineraryReactionType.HEART, added.viewerReaction());
    assertEquals(1L, added.reactionCounts().get(ItineraryReactionType.HEART));

    // 2. Toggle off HEART when clicked again
    ItineraryItemReaction existingHeart =
        ItineraryItemReaction.builder()
            .id(UUID.randomUUID())
            .tripId(tripId)
            .itineraryItemId(itemId)
            .userId(ownerId)
            .reactionType(ItineraryReactionType.HEART)
            .build();
    when(reactionRepository.findByItineraryItemIdAndUserId(itemId, ownerId))
        .thenReturn(Optional.of(existingHeart));
    when(reactionRepository.countGroupedByItemId(tripId, itemId)).thenReturn(List.of());

    ItineraryItemEngagementSummaryDto toggledOff =
        service.upsertOrToggleReaction(
            ownerId, tripId, itemId, new UpsertItineraryReactionRequest(ItineraryReactionType.HEART));
    assertNull(toggledOff.viewerReaction());
    assertTrue(toggledOff.reactionCounts().isEmpty());
    verify(reactionRepository).delete(existingHeart);

    // Verify SSE event published twice
    ArgumentCaptor<TripItemEngagementEventResponse> captor =
        ArgumentCaptor.forClass(TripItemEngagementEventResponse.class);
    verify(collaborationRealtime, times(2)).publishEngagementAfterCommit(captor.capture());
    assertEquals(ItineraryEngagementEventType.REACTION_UPDATED, captor.getValue().kind());
  }

  @Test
  @DisplayName("upsertOrToggleReaction recovers cleanly from concurrent insert conflict")
  void upsertOrToggleReaction_HandlesConcurrentInsertConflict() {
    when(tripRepository.findById(tripId)).thenReturn(Optional.of(activeTrip));
    when(itineraryItemRepository.findByIdAndTripId(itemId, tripId)).thenReturn(Optional.of(item));

    ItineraryItemReaction concurrentRow =
        ItineraryItemReaction.builder()
            .id(UUID.randomUUID())
            .tripId(tripId)
            .itineraryItemId(itemId)
            .userId(ownerId)
            .reactionType(ItineraryReactionType.HAHA)
            .build();

    when(reactionRepository.findByItineraryItemIdAndUserId(itemId, ownerId))
        .thenReturn(Optional.empty())
        .thenReturn(Optional.of(concurrentRow));
    when(reactionRepository.saveAndFlush(any(ItineraryItemReaction.class)))
        .thenThrow(new DataIntegrityViolationException("duplicate"))
        .thenAnswer(inv -> inv.getArgument(0));
    when(reactionRepository.countGroupedByItemId(tripId, itemId)).thenReturn(List.of());

    ItineraryItemEngagementSummaryDto summary =
        service.upsertOrToggleReaction(
            ownerId, tripId, itemId, new UpsertItineraryReactionRequest(ItineraryReactionType.LIKE));
    assertEquals(ItineraryReactionType.LIKE, summary.viewerReaction());
  }

  @Test
  @DisplayName("create/update/deleteComment enforces blank check, author edit, and owner moderation")
  void comments_PermissionsAndValidation() {
    when(tripRepository.findById(tripId)).thenReturn(Optional.of(activeTrip));
    when(tripMemberRepository.findByTripIdAndUserId(tripId, viewerId))
        .thenReturn(
            Optional.of(
                TripMember.builder()
                    .trip(activeTrip)
                    .userId(viewerId)
                    .role(TripMemberRole.VIEWER)
                    .build()));
    when(itineraryItemRepository.findByIdAndTripId(itemId, tripId)).thenReturn(Optional.of(item));

    assertThrows(
        ValidationException.class,
        () -> service.createComment(viewerId, tripId, itemId, new CreateItineraryCommentRequest("   ")));

    when(commentRepository.save(any(ItineraryItemComment.class)))
        .thenAnswer(inv -> inv.getArgument(0));
    when(userPublicProfileClient.fetchPublicProfiles(anySet()))
        .thenReturn(
            Map.of(
                viewerId,
                new PublicProfileSummary(viewerId, "Minh Anh", "https://cdn/ma.png")));
    when(commentRepository.countByTripIdAndItineraryItemId(tripId, itemId)).thenReturn(1L);
    when(reactionRepository.countGroupedByItemId(tripId, itemId)).thenReturn(List.of());

    ItineraryItemCommentResponse created =
        service.createComment(
            viewerId, tripId, itemId, new CreateItineraryCommentRequest("  Đi sáng sớm nhé!  "));
    assertEquals("Minh Anh", created.authorDisplayName());
    assertEquals("Đi sáng sớm nhé!", created.content());
    assertTrue(created.canEdit());
    assertTrue(created.canDelete());

    UUID commentId = created.id();
    ItineraryItemComment stored =
        ItineraryItemComment.builder()
            .id(commentId)
            .tripId(tripId)
            .itineraryItemId(itemId)
            .authorUserId(viewerId)
            .content("Đi sáng sớm nhé!")
            .createdAt(Instant.now())
            .updatedAt(Instant.now())
            .build();
    when(commentRepository.findByIdAndTripIdAndItineraryItemId(commentId, tripId, itemId))
        .thenReturn(Optional.of(stored));

    // Owner cannot edit viewer's comment
    assertThrows(
        ForbiddenException.class,
        () ->
            service.updateComment(
                ownerId, tripId, itemId, commentId, new UpdateItineraryCommentRequest("Edited")));

    // Author can edit own comment
    ItineraryItemCommentResponse updated =
        service.updateComment(
            viewerId, tripId, itemId, commentId, new UpdateItineraryCommentRequest("Đi 8h nhé!"));
    assertNotNull(updated.editedAt());
    assertEquals("Đi 8h nhé!", updated.content());

    // Another viewer cannot delete viewerId's comment
    UUID otherEditorId = UUID.randomUUID();
    when(tripMemberRepository.findByTripIdAndUserId(tripId, otherEditorId))
        .thenReturn(
            Optional.of(
                TripMember.builder()
                    .trip(activeTrip)
                    .userId(otherEditorId)
                    .role(TripMemberRole.EDITOR)
                    .build()));
    assertThrows(
        ForbiddenException.class,
        () -> service.deleteComment(otherEditorId, tripId, itemId, commentId));

    // Trip owner can moderate/delete viewer's comment
    service.deleteComment(ownerId, tripId, itemId, commentId);
    verify(commentRepository).delete(stored);
  }

  @Test
  @DisplayName("listComments returns paginated author profiles and sets canDelete=true for trip owner")
  void listComments_PaginatesAndSetsModerationFlags() {
    when(tripRepository.findById(tripId)).thenReturn(Optional.of(activeTrip));
    when(itineraryItemRepository.findByIdAndTripId(itemId, tripId)).thenReturn(Optional.of(item));

    ItineraryItemComment viewerComment =
        ItineraryItemComment.builder()
            .id(UUID.randomUUID())
            .tripId(tripId)
            .itineraryItemId(itemId)
            .authorUserId(viewerId)
            .content("View đẹp lắm")
            .createdAt(Instant.now())
            .updatedAt(Instant.now())
            .build();
    when(commentRepository.findByTripIdAndItineraryItemIdOrderByCreatedAtAscIdAsc(
            eq(tripId), eq(itemId), any(Pageable.class)))
        .thenReturn(new PageImpl<>(List.of(viewerComment)));
    when(userPublicProfileClient.fetchPublicProfiles(anySet()))
        .thenReturn(Map.of(viewerId, new PublicProfileSummary(viewerId, "Lan Hương", null)));

    ItineraryItemCommentPageResponse page = service.listComments(ownerId, tripId, itemId, 0, 20);
    assertEquals(1, page.content().size());
    ItineraryItemCommentResponse dto = page.content().get(0);
    assertEquals("Lan Hương", dto.authorDisplayName());
    assertFalse(dto.canEdit());
    assertTrue(dto.canDelete());
  }
}
