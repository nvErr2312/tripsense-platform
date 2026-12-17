package fu.tripsense.tripservice.service;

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
import java.util.EnumMap;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.Set;
import java.util.UUID;
import java.util.stream.Collectors;
import lombok.RequiredArgsConstructor;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageRequest;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * Manages trip-scoped comments and emoji reactions on itinerary items and fans out live SSE
 * engagement events to active collaborators without mutating structural itinerary revisions.
 */
@Service
@RequiredArgsConstructor
public class ItineraryItemEngagementService {

  private static final int MAX_COMMENT_LENGTH = 1000;
  private static final int DEFAULT_PAGE_SIZE = 20;
  private static final int MAX_PAGE_SIZE = 50;

  private final TripRepository tripRepository;
  private final TripMemberRepository tripMemberRepository;
  private final ItineraryItemRepository itineraryItemRepository;
  private final ItineraryItemCommentRepository commentRepository;
  private final ItineraryItemReactionRepository reactionRepository;
  private final UserPublicProfileClient userPublicProfileClient;
  private final CollaborationRealtime collaborationRealtime;

  @Transactional(readOnly = true)
  public TripItineraryEngagementResponse getTripEngagement(UUID userId, UUID tripId) {
    requireReadableTrip(userId, tripId);

    Map<UUID, Long> commentCounts = new HashMap<>();
    for (ItemCommentCountProjection row : commentRepository.countGroupedByItemId(tripId)) {
      commentCounts.put(row.getItemId(), row.getCount());
    }

    Map<UUID, Map<ItineraryReactionType, Long>> reactionCountsByItem = new HashMap<>();
    for (TripReactionCountProjection row : reactionRepository.countGroupedByTripId(tripId)) {
      reactionCountsByItem
          .computeIfAbsent(row.getItemId(), ignored -> new EnumMap<>(ItineraryReactionType.class))
          .put(row.getReactionType(), row.getCount());
    }

    Map<UUID, ItineraryReactionType> viewerReactions = new HashMap<>();
    for (ItineraryItemReaction ownReaction : reactionRepository.findByTripIdAndUserId(tripId, userId)) {
      viewerReactions.put(ownReaction.getItineraryItemId(), ownReaction.getReactionType());
    }

    Map<UUID, ItineraryItemEngagementSummaryDto> summaries = new LinkedHashMap<>();
    Set<UUID> engagedItemIds = new java.util.LinkedHashSet<>();
    engagedItemIds.addAll(commentCounts.keySet());
    engagedItemIds.addAll(reactionCountsByItem.keySet());
    engagedItemIds.addAll(viewerReactions.keySet());

    for (UUID itemId : engagedItemIds) {
      summaries.put(
          itemId,
          new ItineraryItemEngagementSummaryDto(
              itemId,
              commentCounts.getOrDefault(itemId, 0L),
              viewerReactions.get(itemId),
              Map.copyOf(reactionCountsByItem.getOrDefault(itemId, Map.of()))));
    }

    return new TripItineraryEngagementResponse(Map.copyOf(summaries));
  }

  @Transactional
  public ItineraryItemEngagementSummaryDto upsertOrToggleReaction(
      UUID userId, UUID tripId, UUID itemId, UpsertItineraryReactionRequest request) {
    requireReadableTrip(userId, tripId);
    requireTripItem(tripId, itemId);
    if (request == null || request.reactionType() == null) {
      throw new ValidationException("INVALID_REACTION", "Reaction type is required");
    }

    ItineraryReactionType targetType = request.reactionType();
    ItineraryReactionType nextViewerReaction = applyReactionToggle(tripId, itemId, userId, targetType);

    ItineraryItemEngagementSummaryDto summary = summarizeItem(tripId, itemId, nextViewerReaction);
    publishEngagementEvent(
        tripId,
        itemId,
        userId,
        ItineraryEngagementEventType.REACTION_UPDATED,
        summary.commentCount(),
        summary.reactionCounts(),
        null,
        null);
    return summary;
  }

  @Transactional(readOnly = true)
  public ItineraryItemCommentPageResponse listComments(
      UUID userId, UUID tripId, UUID itemId, int page, int size) {
    TripAccess access = requireReadableTrip(userId, tripId);
    requireTripItem(tripId, itemId);

    int safePage = Math.max(0, page);
    int safeSize = Math.min(MAX_PAGE_SIZE, size <= 0 ? DEFAULT_PAGE_SIZE : size);

    Page<ItineraryItemComment> commentsPage =
        commentRepository.findByTripIdAndItineraryItemIdOrderByCreatedAtAscIdAsc(
            tripId, itemId, PageRequest.of(safePage, safeSize));

    Map<UUID, PublicProfileSummary> profiles =
        loadProfiles(
            commentsPage.getContent().stream()
                .map(ItineraryItemComment::getAuthorUserId)
                .collect(Collectors.toSet()));

    List<ItineraryItemCommentResponse> items =
        commentsPage.getContent().stream()
            .map(comment -> toCommentResponse(comment, profiles, userId, access.isOwner()))
            .toList();

    return new ItineraryItemCommentPageResponse(
        items,
        commentsPage.getTotalElements(),
        commentsPage.getTotalPages(),
        commentsPage.getSize(),
        commentsPage.getNumber());
  }

  @org.springframework.beans.factory.annotation.Autowired(required = false)
  private fu.tripsense.tripservice.notification.TripNotifications notifications;

  @Transactional
  public ItineraryItemCommentResponse createComment(
      UUID userId, UUID tripId, UUID itemId, CreateItineraryCommentRequest request) {
    TripAccess access = requireReadableTrip(userId, tripId);
    requireTripItem(tripId, itemId);

    String content = normalizeCommentContent(request == null ? null : request.content());
    Instant now = Instant.now();
    ItineraryItemComment saved =
        commentRepository.save(
            ItineraryItemComment.builder()
                .id(UUID.randomUUID())
                .tripId(tripId)
                .itineraryItemId(itemId)
                .authorUserId(userId)
                .content(content)
                .createdAt(now)
                .updatedAt(now)
                .build());

    if (notifications != null) {
      notifications.tripActivity(
          "TRIP_ITEM_COMMENTED", tripId, userId, "item-comment:" + saved.getId());
    }

    Map<UUID, PublicProfileSummary> profiles = loadProfiles(Set.of(userId));
    ItineraryItemCommentResponse response =
        toCommentResponse(saved, profiles, userId, access.isOwner());
    long commentCount = commentRepository.countByTripIdAndItineraryItemId(tripId, itemId);
    Map<ItineraryReactionType, Long> reactionCounts = loadItemReactionCounts(tripId, itemId);

    publishEngagementEvent(
        tripId,
        itemId,
        userId,
        ItineraryEngagementEventType.COMMENT_ADDED,
        commentCount,
        reactionCounts,
        toBroadcastComment(saved, profiles),
        null);
    return response;
  }

  @Transactional
  public ItineraryItemCommentResponse updateComment(
      UUID userId, UUID tripId, UUID itemId, UUID commentId, UpdateItineraryCommentRequest request) {
    TripAccess access = requireReadableTrip(userId, tripId);
    requireTripItem(tripId, itemId);

    ItineraryItemComment comment = requireComment(tripId, itemId, commentId);
    if (!comment.getAuthorUserId().equals(userId)) {
      throw new ForbiddenException(
          "COMMENT_EDIT_FORBIDDEN", "Only the comment author can edit this comment");
    }

    String content = normalizeCommentContent(request == null ? null : request.content());
    Instant now = Instant.now();
    comment.setContent(content);
    comment.setEditedAt(now);
    comment.setUpdatedAt(now);
    ItineraryItemComment saved = commentRepository.save(comment);

    Map<UUID, PublicProfileSummary> profiles = loadProfiles(Set.of(saved.getAuthorUserId()));
    ItineraryItemCommentResponse response =
        toCommentResponse(saved, profiles, userId, access.isOwner());
    long commentCount = commentRepository.countByTripIdAndItineraryItemId(tripId, itemId);
    Map<ItineraryReactionType, Long> reactionCounts = loadItemReactionCounts(tripId, itemId);

    publishEngagementEvent(
        tripId,
        itemId,
        userId,
        ItineraryEngagementEventType.COMMENT_UPDATED,
        commentCount,
        reactionCounts,
        toBroadcastComment(saved, profiles),
        null);
    return response;
  }

  @Transactional
  public void deleteComment(UUID userId, UUID tripId, UUID itemId, UUID commentId) {
    TripAccess access = requireReadableTrip(userId, tripId);
    requireTripItem(tripId, itemId);

    ItineraryItemComment comment = requireComment(tripId, itemId, commentId);
    if (!access.isOwner() && !comment.getAuthorUserId().equals(userId)) {
      throw new ForbiddenException(
          "COMMENT_DELETE_FORBIDDEN", "Only the comment author or trip owner can delete this comment");
    }

    commentRepository.delete(comment);
    commentRepository.flush();

    long commentCount = commentRepository.countByTripIdAndItineraryItemId(tripId, itemId);
    Map<ItineraryReactionType, Long> reactionCounts = loadItemReactionCounts(tripId, itemId);

    publishEngagementEvent(
        tripId,
        itemId,
        userId,
        ItineraryEngagementEventType.COMMENT_DELETED,
        commentCount,
        reactionCounts,
        null,
        commentId);
  }

  private ItineraryReactionType applyReactionToggle(
      UUID tripId, UUID itemId, UUID userId, ItineraryReactionType targetType) {
    Optional<ItineraryItemReaction> existingOpt =
        reactionRepository.findByItineraryItemIdAndUserId(itemId, userId);

    if (existingOpt.isPresent()) {
      ItineraryItemReaction existing = existingOpt.get();
      if (existing.getReactionType() == targetType) {
        reactionRepository.delete(existing);
        reactionRepository.flush();
        return null;
      }
      existing.setReactionType(targetType);
      existing.setUpdatedAt(Instant.now());
      reactionRepository.saveAndFlush(existing);
      return targetType;
    }

    Instant now = Instant.now();
    try {
      reactionRepository.saveAndFlush(
          ItineraryItemReaction.builder()
              .id(UUID.randomUUID())
              .tripId(tripId)
              .itineraryItemId(itemId)
              .userId(userId)
              .reactionType(targetType)
              .createdAt(now)
              .updatedAt(now)
              .build());
      return targetType;
    } catch (DataIntegrityViolationException conflict) {
      // Handle rapid concurrent first-click race by retrying against the persisted row.
      ItineraryItemReaction persisted =
          reactionRepository
              .findByItineraryItemIdAndUserId(itemId, userId)
              .orElseThrow(() -> conflict);
      if (persisted.getReactionType() == targetType) {
        reactionRepository.delete(persisted);
        reactionRepository.flush();
        return null;
      }
      persisted.setReactionType(targetType);
      persisted.setUpdatedAt(Instant.now());
      reactionRepository.saveAndFlush(persisted);
      return targetType;
    }
  }

  private ItineraryItemEngagementSummaryDto summarizeItem(
      UUID tripId, UUID itemId, ItineraryReactionType viewerReaction) {
    long commentCount = commentRepository.countByTripIdAndItineraryItemId(tripId, itemId);
    Map<ItineraryReactionType, Long> reactionCounts = loadItemReactionCounts(tripId, itemId);
    return new ItineraryItemEngagementSummaryDto(
        itemId, commentCount, viewerReaction, reactionCounts);
  }

  private Map<ItineraryReactionType, Long> loadItemReactionCounts(UUID tripId, UUID itemId) {
    Map<ItineraryReactionType, Long> counts = new EnumMap<>(ItineraryReactionType.class);
    for (ItemReactionCountProjection row : reactionRepository.countGroupedByItemId(tripId, itemId)) {
      counts.put(row.getReactionType(), row.getCount());
    }
    return Map.copyOf(counts);
  }

  private TripAccess requireReadableTrip(UUID userId, UUID tripId) {
    if (userId == null || tripId == null) {
      throw new NotFoundException("TRIP_NOT_FOUND", "Trip not found");
    }
    Trip trip =
        tripRepository
            .findById(tripId)
            .filter(t -> t.getStatus() != TripStatus.ARCHIVED && t.getArchivedAt() == null)
            .orElseThrow(() -> new NotFoundException("TRIP_NOT_FOUND", "Trip not found"));

    if (trip.getOwnerUserId().equals(userId)) {
      return new TripAccess(trip, true);
    }
    TripMember member =
        tripMemberRepository
            .findByTripIdAndUserId(tripId, userId)
            .orElseThrow(() -> new NotFoundException("TRIP_NOT_FOUND", "Trip not found"));
    return new TripAccess(trip, member.getRole() == TripMemberRole.OWNER);
  }

  private ItineraryItem requireTripItem(UUID tripId, UUID itemId) {
    return itineraryItemRepository
        .findByIdAndTripId(itemId, tripId)
        .orElseThrow(
            () -> new NotFoundException("ITINERARY_ITEM_NOT_FOUND", "Itinerary item not found"));
  }

  private ItineraryItemComment requireComment(UUID tripId, UUID itemId, UUID commentId) {
    return commentRepository
        .findByIdAndTripIdAndItineraryItemId(commentId, tripId, itemId)
        .orElseThrow(() -> new NotFoundException("COMMENT_NOT_FOUND", "Comment not found"));
  }

  private String normalizeCommentContent(String raw) {
    String trimmed = raw == null ? "" : raw.trim();
    if (trimmed.isEmpty()) {
      throw new ValidationException("COMMENT_CONTENT_REQUIRED", "Comment content is required");
    }
    if (trimmed.length() > MAX_COMMENT_LENGTH) {
      throw new ValidationException(
          "COMMENT_CONTENT_TOO_LONG",
          "Comment content must be at most " + MAX_COMMENT_LENGTH + " characters");
    }
    return trimmed;
  }

  private Map<UUID, PublicProfileSummary> loadProfiles(Set<UUID> userIds) {
    if (userIds == null || userIds.isEmpty()) {
      return Map.of();
    }
    return userPublicProfileClient.fetchPublicProfiles(userIds);
  }

  private ItineraryItemCommentResponse toCommentResponse(
      ItineraryItemComment comment,
      Map<UUID, PublicProfileSummary> profiles,
      UUID currentUserId,
      boolean isTripOwner) {
    PublicProfileSummary profile = profiles.get(comment.getAuthorUserId());
    boolean isAuthor = comment.getAuthorUserId().equals(currentUserId);
    return new ItineraryItemCommentResponse(
        comment.getId(),
        comment.getTripId(),
        comment.getItineraryItemId(),
        comment.getAuthorUserId(),
        profile != null ? profile.displayName() : null,
        profile != null ? profile.avatarUrl() : null,
        comment.getContent(),
        isAuthor,
        isAuthor || isTripOwner,
        comment.getEditedAt(),
        comment.getCreatedAt(),
        comment.getUpdatedAt());
  }

  private ItineraryItemCommentResponse toBroadcastComment(
      ItineraryItemComment comment, Map<UUID, PublicProfileSummary> profiles) {
    PublicProfileSummary profile = profiles.get(comment.getAuthorUserId());
    return new ItineraryItemCommentResponse(
        comment.getId(),
        comment.getTripId(),
        comment.getItineraryItemId(),
        comment.getAuthorUserId(),
        profile != null ? profile.displayName() : null,
        profile != null ? profile.avatarUrl() : null,
        comment.getContent(),
        false,
        false,
        comment.getEditedAt(),
        comment.getCreatedAt(),
        comment.getUpdatedAt());
  }

  private void publishEngagementEvent(
      UUID tripId,
      UUID itemId,
      UUID actorUserId,
      ItineraryEngagementEventType kind,
      long commentCount,
      Map<ItineraryReactionType, Long> reactionCounts,
      ItineraryItemCommentResponse comment,
      UUID deletedCommentId) {
    collaborationRealtime.publishEngagementAfterCommit(
        new TripItemEngagementEventResponse(
            UUID.randomUUID(),
            tripId,
            itemId,
            kind,
            actorUserId,
            Instant.now(),
            commentCount,
            reactionCounts,
            comment,
            deletedCommentId));
  }

  private record TripAccess(Trip trip, boolean isOwner) {}
}
