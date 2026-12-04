"use client";

import * as React from "react";
import { toast } from "sonner";
import { getSafeErrorMessage } from "@/services/error-sanitizer";
import {
  createItineraryItemComment,
  deleteItineraryItemComment,
  getTripItineraryEngagement,
  listItineraryItemComments,
  updateItineraryItemComment,
  upsertItineraryItemReaction,
} from "../services/trip-management-api";
import type {
  ItineraryItemComment,
  ItineraryItemEngagementSummary,
  ItineraryReactionType,
  TripItemEngagementEvent,
} from "../types";

export interface CommentThreadState {
  items: ItineraryItemComment[];
  page: number;
  totalPages: number;
  totalElements: number;
  loading: boolean;
  loaded: boolean;
  loadingMore: boolean;
  error: string | null;
}

export interface UseTripItemEngagementOptions {
  tripId?: string | null;
  revision?: number | null;
  currentUserId?: string | null;
  isTripOwner?: boolean;
  enabled?: boolean;
}

const EMPTY_SUMMARIES: Record<string, ItineraryItemEngagementSummary> = {};

function createDefaultSummary(itemId: string): ItineraryItemEngagementSummary {
  return {
    itemId,
    commentCount: 0,
    viewerReaction: null,
    reactionCounts: {},
  };
}

function createEmptyThread(): CommentThreadState {
  return {
    items: [],
    page: 0,
    totalPages: 0,
    totalElements: 0,
    loading: false,
    loaded: false,
    loadingMore: false,
    error: null,
  };
}

function computeOptimisticReactionSummary(
  current: ItineraryItemEngagementSummary,
  targetReaction: ItineraryReactionType,
): ItineraryItemEngagementSummary {
  const counts: Partial<Record<ItineraryReactionType, number>> = {
    ...current.reactionCounts,
  };
  const previous = current.viewerReaction;

  if (previous) {
    const prevCount = counts[previous] ?? 0;
    if (prevCount <= 1) {
      delete counts[previous];
    } else {
      counts[previous] = prevCount - 1;
    }
  }

  if (previous === targetReaction) {
    return {
      ...current,
      viewerReaction: null,
      reactionCounts: counts,
    };
  }

  counts[targetReaction] = (counts[targetReaction] ?? 0) + 1;
  return {
    ...current,
    viewerReaction: targetReaction,
    reactionCounts: counts,
  };
}

function dedupeCommentsById(
  comments: ItineraryItemComment[],
): ItineraryItemComment[] {
  const seen = new Set<string>();
  const result: ItineraryItemComment[] = [];
  for (const comment of comments) {
    if (!seen.has(comment.id)) {
      seen.add(comment.id);
      result.push(comment);
    }
  }
  return result;
}

function withResolvedPermissions(
  comment: ItineraryItemComment,
  currentUserId?: string | null,
  isTripOwner?: boolean,
): ItineraryItemComment {
  const isAuthor = Boolean(currentUserId && comment.authorUserId === currentUserId);
  return {
    ...comment,
    canEdit: comment.canEdit || isAuthor,
    canDelete: comment.canDelete || isAuthor || Boolean(isTripOwner),
  };
}

/**
 * Manages batched engagement summaries (reaction counts + comment counts),
 * lazy-loaded comment threads per item, optimistic reactions, and live SSE updates.
 */
export function useTripItemEngagement({
  tripId,
  revision,
  currentUserId,
  isTripOwner = false,
  enabled = true,
}: UseTripItemEngagementOptions) {
  const activeKey = tripId && enabled ? `${tripId}:${revision ?? "init"}` : null;
  const [summaryState, setSummaryState] = React.useState<{
    tripId: string;
    items: Record<string, ItineraryItemEngagementSummary>;
  } | null>(null);
  const [threadsByKey, setThreadsByKey] = React.useState<
    Record<string, CommentThreadState>
  >({});
  const [resyncTick, setResyncTick] = React.useState(0);

  const threadKey = React.useCallback(
    (itemId: string) => `${tripId ?? ""}:${itemId}`,
    [tripId],
  );

  // Batch fetch reaction/comment counts once per trip load/revision/reconnect
  React.useEffect(() => {
    if (
      !tripId ||
      !activeKey ||
      typeof getTripItineraryEngagement !== "function"
    ) {
      return;
    }

    let cancelled = false;
    Promise.resolve(getTripItineraryEngagement(tripId))
      .then((items) => {
        if (!cancelled) {
          setSummaryState({
            tripId,
            items: items ?? EMPTY_SUMMARIES,
          });
        }
      })
      .catch(() => {
        // Non-blocking: preserve existing UI state or empty summaries silently
      });

    return () => {
      cancelled = true;
    };
  }, [tripId, activeKey, resyncTick]);

  // Listen to SSE events dispatched by useCollaborativeItinerarySync
  React.useEffect(() => {
    if (!tripId || typeof window === "undefined") return;

    const handleEngagement = (rawEvent: Event) => {
      const event = (rawEvent as CustomEvent<TripItemEngagementEvent>).detail;
      if (!event || event.tripId !== tripId) return;

      setSummaryState((prev) => {
        const baseItems = prev?.tripId === tripId ? prev.items : {};
        const current = baseItems[event.itemId] ?? createDefaultSummary(event.itemId);
        return {
          tripId,
          items: {
            ...baseItems,
            [event.itemId]: {
              itemId: event.itemId,
              commentCount: event.commentCount,
              reactionCounts: event.reactionCounts ?? {},
              viewerReaction:
                event.kind === "REACTION_UPDATED" && event.actorUserId !== currentUserId
                  ? current.viewerReaction
                  : current.viewerReaction,
            },
          },
        };
      });

      const key = `${tripId}:${event.itemId}`;
      if (event.kind === "COMMENT_ADDED" && event.comment) {
        const nextComment = withResolvedPermissions(
          event.comment,
          currentUserId,
          isTripOwner,
        );
        setThreadsByKey((prev) => {
          const thread = prev[key];
          if (!thread?.loaded) return prev;
          const items = dedupeCommentsById([...thread.items, nextComment]);
          return {
            ...prev,
            [key]: {
              ...thread,
              items,
              totalElements: Math.max(thread.totalElements, event.commentCount),
            },
          };
        });
      } else if (event.kind === "COMMENT_UPDATED" && event.comment) {
        const nextComment = withResolvedPermissions(
          event.comment,
          currentUserId,
          isTripOwner,
        );
        setThreadsByKey((prev) => {
          const thread = prev[key];
          if (!thread?.loaded) return prev;
          return {
            ...prev,
            [key]: {
              ...thread,
              items: thread.items.map((item) =>
                item.id === nextComment.id ? nextComment : item,
              ),
            },
          };
        });
      } else if (event.kind === "COMMENT_DELETED" && event.deletedCommentId) {
        setThreadsByKey((prev) => {
          const thread = prev[key];
          if (!thread?.loaded) return prev;
          return {
            ...prev,
            [key]: {
              ...thread,
              items: thread.items.filter(
                (item) => item.id !== event.deletedCommentId,
              ),
              totalElements: event.commentCount,
            },
          };
        });
      }
    };

    const handleResync = (rawEvent: Event) => {
      const detail = (rawEvent as CustomEvent<{ tripId?: string }>).detail;
      if (!detail?.tripId || detail.tripId === tripId) {
        setResyncTick((n) => n + 1);
      }
    };

    window.addEventListener("tripsense:trip-engagement", handleEngagement);
    window.addEventListener("tripsense:trip-engagement-resync", handleResync);
    return () => {
      window.removeEventListener("tripsense:trip-engagement", handleEngagement);
      window.removeEventListener("tripsense:trip-engagement-resync", handleResync);
    };
  }, [tripId, currentUserId, isTripOwner]);

  const summariesByItemId =
    tripId && summaryState?.tripId === tripId
      ? summaryState.items
      : EMPTY_SUMMARIES;

  const getThread = React.useCallback(
    (itemId: string): CommentThreadState =>
      threadsByKey[threadKey(itemId)] ?? createEmptyThread(),
    [threadsByKey, threadKey],
  );

  const toggleReaction = React.useCallback(
    async (itemId: string, reactionType: ItineraryReactionType) => {
      if (!tripId) return;
      const previous =
        summariesByItemId[itemId] ?? createDefaultSummary(itemId);
      const optimistic = computeOptimisticReactionSummary(previous, reactionType);

      setSummaryState((prev) => {
        const baseItems = prev?.tripId === tripId ? prev.items : {};
        return {
          tripId,
          items: {
            ...baseItems,
            [itemId]: optimistic,
          },
        };
      });

      try {
        const authoritative = await upsertItineraryItemReaction(
          tripId,
          itemId,
          reactionType,
        );
        setSummaryState((prev) => {
          const baseItems = prev?.tripId === tripId ? prev.items : {};
          return {
            tripId,
            items: {
              ...baseItems,
              [itemId]: authoritative,
            },
          };
        });
      } catch (err) {
        setSummaryState((prev) => {
          const baseItems = prev?.tripId === tripId ? prev.items : {};
          return {
            tripId,
            items: {
              ...baseItems,
              [itemId]: previous,
            },
          };
        });
        toast.error(getSafeErrorMessage(err));
      }
    },
    [tripId, summariesByItemId],
  );

  const loadComments = React.useCallback(
    async (itemId: string, page = 0, append = false) => {
      if (!tripId || typeof listItineraryItemComments !== "function") return;
      const key = threadKey(itemId);

      setThreadsByKey((prev) => {
        const existing = prev[key] ?? createEmptyThread();
        return {
          ...prev,
          [key]: {
            ...existing,
            loading: !append,
            loadingMore: append,
            error: null,
          },
        };
      });

      try {
        const pageData = await listItineraryItemComments(tripId, itemId, page, 20);
        setThreadsByKey((prev) => {
          const existing = prev[key] ?? createEmptyThread();
          const merged = append
            ? dedupeCommentsById([...existing.items, ...(pageData.content ?? [])])
            : dedupeCommentsById(pageData.content ?? []);
          return {
            ...prev,
            [key]: {
              items: merged,
              page: pageData.page ?? page,
              totalPages: pageData.totalPages ?? 1,
              totalElements: pageData.totalElements ?? merged.length,
              loading: false,
              loadingMore: false,
              loaded: true,
              error: null,
            },
          };
        });
      } catch (err) {
        setThreadsByKey((prev) => {
          const existing = prev[key] ?? createEmptyThread();
          return {
            ...prev,
            [key]: {
              ...existing,
              loading: false,
              loadingMore: false,
              error: getSafeErrorMessage(err),
            },
          };
        });
      }
    },
    [tripId, threadKey],
  );

  const ensureCommentsLoaded = React.useCallback(
    (itemId: string) => {
      const existing = threadsByKey[threadKey(itemId)];
      if (existing?.loaded || existing?.loading) return;
      void loadComments(itemId, 0, false);
    },
    [threadsByKey, threadKey, loadComments],
  );

  const loadMoreComments = React.useCallback(
    (itemId: string) => {
      const existing = threadsByKey[threadKey(itemId)];
      if (!existing || existing.loadingMore || existing.page + 1 >= existing.totalPages) {
        return;
      }
      void loadComments(itemId, existing.page + 1, true);
    },
    [threadsByKey, threadKey, loadComments],
  );

  const addComment = React.useCallback(
    async (itemId: string, content: string): Promise<boolean> => {
      if (!tripId) return false;
      const trimmed = content.trim();
      if (!trimmed) return false;

      const key = threadKey(itemId);
      try {
        const created = await createItineraryItemComment(tripId, itemId, trimmed);
        setThreadsByKey((prev) => {
          const existing = prev[key] ?? createEmptyThread();
          const nextItems = dedupeCommentsById([...existing.items, created]);
          return {
            ...prev,
            [key]: {
              ...existing,
              items: nextItems,
              loaded: true,
              totalElements: Math.max(existing.totalElements + 1, nextItems.length),
              error: null,
            },
          };
        });
        setSummaryState((prev) => {
          const baseItems = prev?.tripId === tripId ? prev.items : {};
          const current = baseItems[itemId] ?? createDefaultSummary(itemId);
          return {
            tripId,
            items: {
              ...baseItems,
              [itemId]: {
                ...current,
                commentCount: current.commentCount + 1,
              },
            },
          };
        });
        return true;
      } catch (err) {
        toast.error(getSafeErrorMessage(err));
        return false;
      }
    },
    [tripId, threadKey],
  );

  const editComment = React.useCallback(
    async (itemId: string, commentId: string, content: string): Promise<boolean> => {
      if (!tripId) return false;
      const trimmed = content.trim();
      if (!trimmed) return false;

      const key = threadKey(itemId);
      try {
        const updated = await updateItineraryItemComment(
          tripId,
          itemId,
          commentId,
          trimmed,
        );
        setThreadsByKey((prev) => {
          const existing = prev[key];
          if (!existing) return prev;
          return {
            ...prev,
            [key]: {
              ...existing,
              items: existing.items.map((item) =>
                item.id === commentId ? updated : item,
              ),
              error: null,
            },
          };
        });
        return true;
      } catch (err) {
        toast.error(getSafeErrorMessage(err));
        return false;
      }
    },
    [tripId, threadKey],
  );

  const removeComment = React.useCallback(
    async (itemId: string, commentId: string): Promise<boolean> => {
      if (!tripId) return false;
      const key = threadKey(itemId);
      try {
        await deleteItineraryItemComment(tripId, itemId, commentId);
        setThreadsByKey((prev) => {
          const existing = prev[key];
          if (!existing) return prev;
          const nextItems = existing.items.filter((item) => item.id !== commentId);
          return {
            ...prev,
            [key]: {
              ...existing,
              items: nextItems,
              totalElements: Math.max(0, existing.totalElements - 1),
            },
          };
        });
        setSummaryState((prev) => {
          const baseItems = prev?.tripId === tripId ? prev.items : {};
          const current = baseItems[itemId] ?? createDefaultSummary(itemId);
          return {
            tripId,
            items: {
              ...baseItems,
              [itemId]: {
                ...current,
                commentCount: Math.max(0, current.commentCount - 1),
              },
            },
          };
        });
        return true;
      } catch (err) {
        toast.error(getSafeErrorMessage(err));
        return false;
      }
    },
    [tripId, threadKey],
  );

  return {
    summariesByItemId,
    getThread,
    toggleReaction,
    ensureCommentsLoaded,
    loadMoreComments,
    addComment,
    editComment,
    removeComment,
  };
}
