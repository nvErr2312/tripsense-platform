import * as React from "react";
import { act } from "react";
import { createRoot } from "react-dom/client";
import { beforeEach, describe, expect, it, vi } from "vitest";
import { ItineraryItemEngagement } from "../itinerary-item-engagement";
import { useTripItemEngagement } from "../../hooks/use-trip-item-engagement";
import { parseCollaborationEventFrame } from "../../services/collaboration-events";
import type {
  ItineraryItemComment,
  ItineraryItemEngagementSummary,
  TripItemEngagementEvent,
} from "../../types";

(globalThis as typeof globalThis & { IS_REACT_ACT_ENVIRONMENT: boolean })
  .IS_REACT_ACT_ENVIRONMENT = true;

const mockGetEngagement = vi.fn();
const mockToggleReaction = vi.fn();
const mockListComments = vi.fn();
const mockCreateComment = vi.fn();
const mockUpdateComment = vi.fn();
const mockDeleteComment = vi.fn();

vi.mock("@/i18n", () => ({
  useTranslation: () => ({
    locale: "vi",
    t: (key: string, params?: Record<string, unknown>) =>
      params ? `${key}:${JSON.stringify(params)}` : key,
  }),
}));

vi.mock("@/features/auth/store/use-auth-store", () => ({
  useAuthStore: (
    selector: (state: {
      user: { id: string; name: string; email: string; avatar: string };
      isAuthenticated: boolean;
    }) => unknown,
  ) =>
    selector({
      user: {
        id: "user-owner",
        name: "Lê Bảo",
        email: "bao@example.com",
        avatar: "",
      },
      isAuthenticated: true,
    }),
}));

vi.mock("../../services/trip-management-api", () => ({
  getTripItineraryEngagement: (...args: unknown[]) => mockGetEngagement(...args),
  upsertItineraryItemReaction: (...args: unknown[]) => mockToggleReaction(...args),
  listItineraryItemComments: (...args: unknown[]) => mockListComments(...args),
  createItineraryItemComment: (...args: unknown[]) => mockCreateComment(...args),
  updateItineraryItemComment: (...args: unknown[]) => mockUpdateComment(...args),
  deleteItineraryItemComment: (...args: unknown[]) => mockDeleteComment(...args),
}));

vi.mock("@/components/ui/popover", () => ({
  Popover: ({
    children,
    open,
  }: {
    children: React.ReactNode;
    open?: boolean;
  }) => <div data-open={String(Boolean(open))}>{children}</div>,
  PopoverTrigger: ({ children }: { children: React.ReactNode }) => (
    <div>{children}</div>
  ),
  PopoverContent: ({ children }: { children: React.ReactNode }) => (
    <div>{children}</div>
  ),
}));

function TestHarness({
  tripId = "trip-1",
  itemId = "item-1",
  isTripOwner = true,
}: {
  tripId?: string;
  itemId?: string;
  isTripOwner?: boolean;
}) {
  const engagement = useTripItemEngagement({
    tripId,
    revision: 1,
    currentUserId: "user-owner",
    isTripOwner,
    enabled: true,
  });
  const [expanded, setExpanded] = React.useState(false);

  return (
    <ItineraryItemEngagement
      itemId={itemId}
      summary={engagement.summariesByItemId[itemId]}
      thread={engagement.getThread(itemId)}
      expanded={expanded}
      onToggleExpand={() => {
        const next = !expanded;
        setExpanded(next);
        if (next) engagement.ensureCommentsLoaded(itemId);
      }}
      onToggleReaction={(type) => void engagement.toggleReaction(itemId, type)}
      onLoadMore={() => engagement.loadMoreComments(itemId)}
      onCreateComment={(content) => engagement.addComment(itemId, content)}
      onEditComment={(commentId, content) =>
        engagement.editComment(itemId, commentId, content)
      }
      onDeleteComment={(commentId) => engagement.removeComment(itemId, commentId)}
    />
  );
}

async function flush() {
  await act(async () => {
    await Promise.resolve();
    await Promise.resolve();
  });
}

describe("ItineraryItemEngagement & useTripItemEngagement", () => {
  beforeEach(() => {
    vi.clearAllMocks();
  });

  it("loads engagement summary, toggles emoji reaction, manages comment CRUD, and applies SSE events", async () => {
    const initialSummary: Record<string, ItineraryItemEngagementSummary> = {
      "item-1": {
        itemId: "item-1",
        commentCount: 1,
        viewerReaction: "HEART",
        reactionCounts: { HEART: 2, HAHA: 1 },
      },
    };
    const existingComment: ItineraryItemComment = {
      id: "comment-1",
      tripId: "trip-1",
      itemId: "item-1",
      authorUserId: "user-viewer",
      authorDisplayName: null,
      authorAvatarUrl: null,
      content: "Chỗ này view biển cực đẹp!",
      canEdit: false,
      canDelete: true,
      editedAt: null,
      createdAt: new Date().toISOString(),
      updatedAt: new Date().toISOString(),
    };
    const newComment: ItineraryItemComment = {
      id: "comment-2",
      tripId: "trip-1",
      itemId: "item-1",
      authorUserId: "user-owner",
      authorDisplayName: "Lê Bảo",
      authorAvatarUrl: null,
      content: "Chốt đi lúc 8h sáng nhé!",
      canEdit: true,
      canDelete: true,
      editedAt: null,
      createdAt: new Date().toISOString(),
      updatedAt: new Date().toISOString(),
    };

    mockGetEngagement.mockResolvedValue(initialSummary);
    mockToggleReaction.mockResolvedValue({
      itemId: "item-1",
      commentCount: 1,
      viewerReaction: "FIRE",
      reactionCounts: { HEART: 1, HAHA: 1, FIRE: 1 },
    });
    mockListComments.mockResolvedValue({
      content: [existingComment],
      page: 0,
      size: 20,
      totalElements: 1,
      totalPages: 1,
    });
    mockCreateComment.mockResolvedValue(newComment);
    mockUpdateComment.mockResolvedValue({
      ...newComment,
      content: "Chốt đi lúc 7h45 nhé!",
      editedAt: new Date().toISOString(),
    });
    mockDeleteComment.mockResolvedValue(undefined);

    const container = document.createElement("div");
    document.body.appendChild(container);
    const root = createRoot(container);

    await act(async () => {
      root.render(<TestHarness />);
    });
    await flush();

    // Displays active reaction chips and active viewer highlight
    const heartChip = container.querySelector(
      '[data-testid="reaction-chip-item-1-HEART"]',
    ) as HTMLButtonElement | null;
    expect(heartChip?.getAttribute("aria-pressed")).toBe("true");
    expect(heartChip?.textContent).toContain("2");

    // Click FIRE option inside picker
    const fireOption = container.querySelector(
      '[data-testid="reaction-option-item-1-FIRE"]',
    ) as HTMLButtonElement | null;
    await act(async () => {
      fireOption?.click();
    });
    await flush();

    expect(mockToggleReaction).toHaveBeenCalledWith("trip-1", "item-1", "FIRE");
    const fireChip = container.querySelector(
      '[data-testid="reaction-chip-item-1-FIRE"]',
    ) as HTMLButtonElement | null;
    expect(fireChip?.getAttribute("aria-pressed")).toBe("true");

    // Open comment drawer (lazy-loads comments)
    const commentToggle = container.querySelector(
      '[data-testid="comment-toggle-item-1"]',
    ) as HTMLButtonElement | null;
    await act(async () => {
      commentToggle?.click();
    });
    await flush();

    expect(mockListComments).toHaveBeenCalledWith("trip-1", "item-1", 0, 20);
    expect(container.textContent).toContain("Chỗ này view biển cực đẹp!");
    expect(container.textContent).toContain("trip.memberFallback");

    // Submit a new comment
    const textarea = container.querySelector(
      '[data-testid="comment-input-item-1"]',
    ) as HTMLTextAreaElement;
    const setter = Object.getOwnPropertyDescriptor(
      HTMLTextAreaElement.prototype,
      "value",
    )?.set;
    await act(async () => {
      setter?.call(textarea, "Chốt đi lúc 8h sáng nhé!");
      textarea.dispatchEvent(new Event("input", { bubbles: true }));
    });
    await act(async () => {
      const submitBtn = container.querySelector(
        '[data-testid="comment-submit-item-1"]',
      ) as HTMLButtonElement;
      expect(submitBtn.disabled).toBe(false);
      submitBtn.click();
    });
    await flush();

    expect(mockCreateComment).toHaveBeenCalledWith(
      "trip-1",
      "item-1",
      "Chốt đi lúc 8h sáng nhé!",
    );
    expect(container.textContent).toContain("Lê Bảo");
    expect(container.textContent).toContain("Chốt đi lúc 8h sáng nhé!");

    // Edit own comment-2
    await act(async () => {
      (
        container.querySelector(
          '[data-testid="comment-edit-comment-2"]',
        ) as HTMLButtonElement
      ).click();
    });
    const editArea = container.querySelector(
      '[data-testid="comment-row-comment-2"] textarea',
    ) as HTMLTextAreaElement;
    await act(async () => {
      setter?.call(editArea, "Chốt đi lúc 7h45 nhé!");
      editArea.dispatchEvent(new Event("input", { bubbles: true }));
    });
    await act(async () => {
      const saveBtn = container.querySelector(
        '[data-testid="comment-row-comment-2"] button:last-of-type',
      ) as HTMLButtonElement;
      saveBtn.click();
    });
    await flush();

    expect(mockUpdateComment).toHaveBeenCalledWith(
      "trip-1",
      "item-1",
      "comment-2",
      "Chốt đi lúc 7h45 nhé!",
    );
    expect(container.textContent).toContain("Chốt đi lúc 7h45 nhé!");

    // Receive live SSE trip-engagement event from another collaborator
    const sseEvent: TripItemEngagementEvent = {
      eventId: "evt-1",
      tripId: "trip-1",
      itemId: "item-1",
      kind: "COMMENT_ADDED",
      actorUserId: "user-viewer",
      occurredAt: new Date().toISOString(),
      commentCount: 3,
      reactionCounts: { HEART: 1, HAHA: 2, FIRE: 1 },
      comment: {
        id: "comment-3",
        tripId: "trip-1",
        itemId: "item-1",
        authorUserId: "user-viewer",
        authorDisplayName: "Minh Quân",
        authorAvatarUrl: null,
        content: "Mình cũng đồng ý nha",
        canEdit: false,
        canDelete: false,
        editedAt: null,
        createdAt: new Date().toISOString(),
        updatedAt: new Date().toISOString(),
      },
      deletedCommentId: null,
    };

    await act(async () => {
      window.dispatchEvent(
        new CustomEvent("tripsense:trip-engagement", { detail: sseEvent }),
      );
    });
    expect(container.textContent).toContain("Minh Quân");
    expect(container.textContent).toContain("Mình cũng đồng ý nha");

    // Delete comment-1 (2-step confirm)
    await act(async () => {
      (
        container.querySelector(
          '[data-testid="comment-delete-comment-1"]',
        ) as HTMLButtonElement
      ).click();
    });
    await act(async () => {
      (
        container.querySelector(
          '[data-testid="comment-confirm-delete-comment-1"]',
        ) as HTMLButtonElement
      ).click();
    });
    await flush();

    expect(mockDeleteComment).toHaveBeenCalledWith(
      "trip-1",
      "item-1",
      "comment-1",
    );
    expect(container.textContent).not.toContain("Chỗ này view biển cực đẹp!");

    await act(async () => {
      root.unmount();
    });
    container.remove();
  });

  it("parses trip-engagement SSE frames cleanly without affecting trip-change", () => {
    const onEngagementEvent = vi.fn();
    const onEvent = vi.fn();
    const sseFrame = [
      "id: evt-99",
      "event: trip-engagement",
      `data: ${JSON.stringify({
        eventId: "evt-99",
        tripId: "trip-1",
        itemId: "item-1",
        kind: "REACTION_UPDATED",
        actorUserId: "user-2",
        occurredAt: "2026-12-04T10:00:00Z",
        commentCount: 2,
        reactionCounts: { HEART: 4 },
        comment: null,
        deletedCommentId: null,
      })}`,
    ].join("\n");

    parseCollaborationEventFrame(sseFrame, {
      onEvent,
      onEngagementEvent,
      onResyncRequired: vi.fn(),
    });

    expect(onEvent).not.toHaveBeenCalled();
    expect(onEngagementEvent).toHaveBeenCalledWith(
      expect.objectContaining({
        eventId: "evt-99",
        kind: "REACTION_UPDATED",
        commentCount: 2,
      }),
    );
  });
});
