"use client";

import * as React from "react";
import {
  Check,
  Loader2,
  MessageSquare,
  Pencil,
  Send,
  SmilePlus,
  Trash2,
  X,
} from "lucide-react";
import { Avatar, AvatarFallback, AvatarImage } from "@/components/ui/avatar";
import { Button } from "@/components/ui/button";
import { Popover, PopoverContent, PopoverTrigger } from "@/components/ui/popover";
import { Textarea } from "@/components/ui/textarea";
import { useAuthStore } from "@/features/auth/store/use-auth-store";
import {
  getDisplayInitials,
  resolveUserDisplayName,
} from "@/features/auth/utils/user-display";
import { useTranslation } from "@/i18n";
import { cn } from "@/lib/utils";
import type { CommentThreadState } from "../hooks/use-trip-item-engagement";
import type {
  ItineraryItemEngagementSummary,
  ItineraryReactionType,
} from "../types";

export const ITINERARY_REACTIONS: ReadonlyArray<{
  type: ItineraryReactionType;
  emoji: string;
}> = [
  { type: "HEART", emoji: "❤️" },
  { type: "HAHA", emoji: "😂" },
  { type: "WOW", emoji: "😮" },
  { type: "LIKE", emoji: "👍" },
  { type: "SAD", emoji: "😢" },
  { type: "FIRE", emoji: "🔥" },
];

const REACTION_ORDER = new Map<ItineraryReactionType, number>(
  ITINERARY_REACTIONS.map((item, idx) => [item.type, idx]),
);

const REACTION_EMOJI_MAP = new Map<ItineraryReactionType, string>(
  ITINERARY_REACTIONS.map((item) => [item.type, item.emoji]),
);

function formatRelativeCommentTime(
  isoDate: string,
  locale: string,
  justNowLabel: string,
): string {
  const timestamp = Date.parse(isoDate);
  if (Number.isNaN(timestamp)) return "";
  const diffSeconds = Math.max(0, Math.floor((Date.now() - timestamp) / 1000));
  if (diffSeconds < 45) return justNowLabel;
  const diffMinutes = Math.floor(diffSeconds / 60);
  if (diffMinutes < 60) {
    return locale === "vi" ? `${diffMinutes} phút` : `${diffMinutes}m`;
  }
  const diffHours = Math.floor(diffMinutes / 60);
  if (diffHours < 24) {
    return locale === "vi" ? `${diffHours} giờ` : `${diffHours}h`;
  }
  const diffDays = Math.floor(diffHours / 24);
  if (diffDays < 7) {
    return locale === "vi" ? `${diffDays} ngày` : `${diffDays}d`;
  }
  return new Date(timestamp).toLocaleDateString(
    locale === "vi" ? "vi-VN" : "en-US",
    { month: "short", day: "numeric" },
  );
}

export interface ItineraryItemEngagementProps {
  itemId: string;
  summary?: ItineraryItemEngagementSummary;
  thread: CommentThreadState;
  expanded: boolean;
  onToggleExpand: () => void;
  onToggleReaction: (reactionType: ItineraryReactionType) => void;
  onLoadMore: () => void;
  onCreateComment: (content: string) => Promise<boolean>;
  onEditComment: (commentId: string, content: string) => Promise<boolean>;
  onDeleteComment: (commentId: string) => Promise<boolean>;
  onInteractiveFocusChange?: (focused: boolean) => void;
}

export function ItineraryItemEngagement({
  itemId,
  summary,
  thread,
  expanded,
  onToggleExpand,
  onToggleReaction,
  onLoadMore,
  onCreateComment,
  onEditComment,
  onDeleteComment,
  onInteractiveFocusChange,
}: ItineraryItemEngagementProps) {
  const { locale, t } = useTranslation();
  const currentUser = useAuthStore((state) => state.user);

  const [pickerOpen, setPickerOpen] = React.useState(false);
  const [draft, setDraft] = React.useState("");
  const [submittingNew, setSubmittingNew] = React.useState(false);

  const [editingId, setEditingId] = React.useState<string | null>(null);
  const [editDraft, setEditDraft] = React.useState("");
  const [savingEdit, setSavingEdit] = React.useState(false);

  const [confirmDeleteId, setConfirmDeleteId] = React.useState<string | null>(null);
  const [deletingId, setDeletingId] = React.useState<string | null>(null);

  const viewerReaction = summary?.viewerReaction ?? null;
  const commentCount = summary?.commentCount ?? 0;

  const activeChips = React.useMemo(() => {
    const counts = summary?.reactionCounts ?? {};
    const entries = Object.entries(counts) as Array<
      [ItineraryReactionType, number]
    >;
    return entries
      .filter(([, count]) => typeof count === "number" && count > 0)
      .sort((a, b) => {
        if (b[1] !== a[1]) return b[1] - a[1];
        return (REACTION_ORDER.get(a[0]) ?? 99) - (REACTION_ORDER.get(b[0]) ?? 99);
      });
  }, [summary?.reactionCounts]);

  const stopBubble = (e: React.SyntheticEvent) => {
    e.stopPropagation();
  };

  const handleSubmitComment = async (e?: React.FormEvent) => {
    e?.preventDefault();
    const trimmed = draft.trim();
    if (!trimmed || submittingNew) return;
    setSubmittingNew(true);
    try {
      const ok = await onCreateComment(trimmed);
      if (ok) setDraft("");
    } finally {
      setSubmittingNew(false);
    }
  };

  const handleSaveEdit = async (commentId: string) => {
    const trimmed = editDraft.trim();
    if (!trimmed || savingEdit) return;
    setSavingEdit(true);
    try {
      const ok = await onEditComment(commentId, trimmed);
      if (ok) {
        setEditingId(null);
        setEditDraft("");
      }
    } finally {
      setSavingEdit(false);
    }
  };

  const handleConfirmDelete = async (commentId: string) => {
    if (deletingId) return;
    setDeletingId(commentId);
    try {
      const ok = await onDeleteComment(commentId);
      if (ok) setConfirmDeleteId(null);
    } finally {
      setDeletingId(null);
    }
  };

  const currentUserDisplayName = resolveUserDisplayName(
    currentUser,
    t("trip.memberFallback"),
  );
  const currentUserInitials = getDisplayInitials(currentUser, "T");

  return (
    <div
      className="mt-2.5 pt-2 border-t border-border/45"
      onClick={stopBubble}
      onPointerDown={stopBubble}
    >
      {/* Compact Reaction Strip & Comment Drawer Toggle */}
      <div className="flex flex-wrap items-center justify-between gap-2">
        <div className="flex flex-wrap items-center gap-1.5">
          {activeChips.map(([type, count]) => {
            const isSelected = viewerReaction === type;
            const emoji = REACTION_EMOJI_MAP.get(type) ?? "👍";
            const label = t(`trip.reactions.${type}`);
            return (
              <button
                key={type}
                type="button"
                data-testid={`reaction-chip-${itemId}-${type}`}
                aria-label={`${label} (${count})`}
                aria-pressed={isSelected}
                onClick={() => onToggleReaction(type)}
                className={cn(
                  "inline-flex h-7 items-center gap-1 rounded-full border px-2 text-xs transition-all duration-150 cursor-pointer active:scale-95",
                  isSelected
                    ? "border-primary/35 bg-primary/10 text-primary font-semibold shadow-2xs"
                    : "border-border/65 bg-muted/55 text-foreground/85 hover:bg-muted",
                )}
              >
                <span aria-hidden="true" className="text-sm leading-none">
                  {emoji}
                </span>
                <span className="tabular-nums">{count}</span>
              </button>
            );
          })}

          <Popover open={pickerOpen} onOpenChange={setPickerOpen}>
            <PopoverTrigger asChild>
              <button
                type="button"
                data-testid={`reaction-picker-trigger-${itemId}`}
                aria-label={t("trip.reactions.add")}
                title={t("trip.reactions.add")}
                className={cn(
                  "inline-flex h-7 items-center justify-center rounded-full border border-dashed px-2 text-xs transition-colors cursor-pointer",
                  pickerOpen
                    ? "border-primary/50 bg-primary/10 text-primary"
                    : "border-border/75 bg-background text-muted-foreground hover:text-foreground hover:bg-muted/60",
                )}
              >
                <SmilePlus className="size-3.5" />
              </button>
            </PopoverTrigger>
            <PopoverContent
              align="start"
              side="top"
              sideOffset={6}
              onClick={stopBubble}
              className="w-auto rounded-full border-border bg-popover p-1 shadow-md"
            >
              <div
                className="flex items-center gap-0.5"
                role="group"
                aria-label={t("trip.reactions.add")}
              >
                {ITINERARY_REACTIONS.map(({ type, emoji }) => {
                  const isActive = viewerReaction === type;
                  const label = t(`trip.reactions.${type}`);
                  return (
                    <button
                      key={type}
                      type="button"
                      data-testid={`reaction-option-${itemId}-${type}`}
                      aria-label={label}
                      title={label}
                      aria-pressed={isActive}
                      onClick={() => {
                        onToggleReaction(type);
                        setPickerOpen(false);
                      }}
                      className={cn(
                        "flex size-8 items-center justify-center rounded-full text-base transition-transform duration-150 hover:scale-125 active:scale-95 cursor-pointer",
                        isActive
                          ? "bg-primary/15 ring-1 ring-primary/40"
                          : "hover:bg-accent",
                      )}
                    >
                      <span aria-hidden="true">{emoji}</span>
                    </button>
                  );
                })}
              </div>
            </PopoverContent>
          </Popover>
        </div>

        <button
          type="button"
          data-testid={`comment-toggle-${itemId}`}
          aria-expanded={expanded}
          aria-label={
            expanded
              ? t("trip.comments.hide")
              : commentCount === 1
                ? t("trip.comments.countOne")
                : commentCount > 1
                  ? t("trip.comments.count", { count: commentCount })
                  : t("trip.comments.add")
          }
          onClick={onToggleExpand}
          className={cn(
            "inline-flex h-7 items-center gap-1.5 rounded-full border px-2.5 text-xs font-medium transition-colors cursor-pointer shrink-0",
            expanded
              ? "border-border bg-secondary text-secondary-foreground"
              : "border-border/65 bg-background text-muted-foreground hover:text-foreground hover:bg-muted/60",
          )}
        >
          <MessageSquare className="size-3.5" />
          <span className="tabular-nums">
            {commentCount > 0 ? commentCount : t("trip.comments.add")}
          </span>
        </button>
      </div>

      {/* Collapsible Comment Thread */}
      {expanded && (
        <div
          data-testid={`comment-thread-${itemId}`}
          className="mt-2.5 rounded-xl border border-border/60 bg-muted/25 p-3 space-y-3"
        >
          {thread.loading ? (
            <div className="flex items-center justify-center py-3 text-muted-foreground">
              <Loader2 className="size-4 animate-spin" />
            </div>
          ) : thread.error ? (
            <p className="text-xs text-destructive">{thread.error}</p>
          ) : thread.items.length === 0 ? (
            <p className="text-xs text-muted-foreground text-center py-1">
              {t("trip.comments.empty")}
            </p>
          ) : (
            <div className="space-y-2.5 max-h-64 overflow-y-auto pr-1">
              {thread.items.map((comment) => {
                const authorName = resolveUserDisplayName(
                  { displayName: comment.authorDisplayName },
                  t("trip.memberFallback"),
                );
                const authorInitials = getDisplayInitials(
                  { displayName: comment.authorDisplayName },
                  "T",
                );
                const relTime = formatRelativeCommentTime(
                  comment.createdAt,
                  locale,
                  t("trip.comments.justNow"),
                );
                const isEditingThis = editingId === comment.id;
                const isConfirmingDelete = confirmDeleteId === comment.id;

                return (
                  <div
                    key={comment.id}
                    data-testid={`comment-row-${comment.id}`}
                    className="group/comment flex items-start gap-2.5"
                  >
                    <Avatar className="size-7 shrink-0 mt-0.5 ring-1 ring-border/70">
                      <AvatarImage
                        src={comment.authorAvatarUrl ?? undefined}
                        alt={authorName}
                      />
                      <AvatarFallback className="bg-primary/10 text-primary text-xs font-bold">
                        {authorInitials.charAt(0)}
                      </AvatarFallback>
                    </Avatar>

                    <div className="min-w-0 flex-1 rounded-xl border border-border/55 bg-card px-3 py-2 shadow-2xs">
                      <div className="flex items-center justify-between gap-2">
                        <div className="flex flex-wrap items-center gap-1.5 min-w-0">
                          <span className="text-xs font-semibold text-foreground truncate">
                            {authorName}
                          </span>
                          {relTime ? (
                            <span className="text-xs text-muted-foreground">
                              · {relTime}
                            </span>
                          ) : null}
                          {comment.editedAt ? (
                            <span className="text-xs text-muted-foreground">
                              ({t("trip.comments.edited")})
                            </span>
                          ) : null}
                        </div>

                        {(comment.canEdit || comment.canDelete) &&
                        !isEditingThis ? (
                          <div className="flex items-center gap-1 shrink-0">
                            {comment.canEdit && (
                              <button
                                type="button"
                                data-testid={`comment-edit-${comment.id}`}
                                aria-label={t("trip.comments.edit")}
                                title={t("trip.comments.edit")}
                                onClick={() => {
                                  setConfirmDeleteId(null);
                                  setEditingId(comment.id);
                                  setEditDraft(comment.content);
                                }}
                                className="flex size-6 items-center justify-center rounded-md text-muted-foreground hover:text-foreground hover:bg-muted transition-colors cursor-pointer"
                              >
                                <Pencil className="size-3" />
                              </button>
                            )}
                            {comment.canDelete &&
                              (isConfirmingDelete ? (
                                <span className="inline-flex items-center gap-1">
                                  <button
                                    type="button"
                                    data-testid={`comment-confirm-delete-${comment.id}`}
                                    disabled={deletingId === comment.id}
                                    onClick={() =>
                                      void handleConfirmDelete(comment.id)
                                    }
                                    className="rounded-md bg-destructive px-2 py-0.5 text-xs font-semibold text-destructive-foreground hover:bg-destructive/90 cursor-pointer"
                                  >
                                    {deletingId === comment.id ? (
                                      <Loader2 className="size-3 animate-spin" />
                                    ) : (
                                      t("trip.comments.confirmDelete")
                                    )}
                                  </button>
                                  <button
                                    type="button"
                                    aria-label={t("trip.comments.cancelEdit")}
                                    onClick={() => setConfirmDeleteId(null)}
                                    className="flex size-6 items-center justify-center rounded-md text-muted-foreground hover:text-foreground hover:bg-muted cursor-pointer"
                                  >
                                    <X className="size-3" />
                                  </button>
                                </span>
                              ) : (
                                <button
                                  type="button"
                                  data-testid={`comment-delete-${comment.id}`}
                                  aria-label={t("trip.comments.delete")}
                                  title={t("trip.comments.delete")}
                                  onClick={() => {
                                    setEditingId(null);
                                    setConfirmDeleteId(comment.id);
                                  }}
                                  className="flex size-6 items-center justify-center rounded-md text-muted-foreground hover:text-destructive hover:bg-destructive/10 transition-colors cursor-pointer"
                                >
                                  <Trash2 className="size-3" />
                                </button>
                              ))}
                          </div>
                        ) : null}
                      </div>

                      {isEditingThis ? (
                        <div className="mt-1.5 space-y-1.5">
                          <Textarea
                            value={editDraft}
                            rows={2}
                            maxLength={1000}
                            onFocus={() => onInteractiveFocusChange?.(true)}
                            onBlur={() => onInteractiveFocusChange?.(false)}
                            onChange={(e) => setEditDraft(e.target.value)}
                            className="min-h-14 text-xs bg-background rounded-lg resize-none"
                          />
                          <div className="flex items-center justify-end gap-1.5">
                            <Button
                              type="button"
                              size="sm"
                              variant="ghost"
                              className="h-7 px-2.5 text-xs"
                              onClick={() => {
                                setEditingId(null);
                                setEditDraft("");
                              }}
                            >
                              {t("trip.comments.cancelEdit")}
                            </Button>
                            <Button
                              type="button"
                              size="sm"
                              disabled={!editDraft.trim() || savingEdit}
                              onClick={() => void handleSaveEdit(comment.id)}
                              className="h-7 px-2.5 text-xs gap-1"
                            >
                              {savingEdit ? (
                                <Loader2 className="size-3 animate-spin" />
                              ) : (
                                <Check className="size-3" />
                              )}
                              <span>{t("trip.comments.saveEdit")}</span>
                            </Button>
                          </div>
                        </div>
                      ) : (
                        <p className="mt-0.5 text-xs text-foreground/90 whitespace-pre-wrap break-words leading-relaxed">
                          {comment.content}
                        </p>
                      )}
                    </div>
                  </div>
                );
              })}

              {thread.page + 1 < thread.totalPages && (
                <div className="pt-1 flex justify-center">
                  <Button
                    type="button"
                    variant="ghost"
                    size="sm"
                    disabled={thread.loadingMore}
                    onClick={onLoadMore}
                    className="h-7 text-xs text-muted-foreground hover:text-foreground"
                  >
                    {thread.loadingMore ? (
                      <Loader2 className="size-3.5 animate-spin mr-1.5" />
                    ) : null}
                    <span>{t("trip.comments.loadMore")}</span>
                  </Button>
                </div>
              )}
            </div>
          )}

          {/* Comment Composer */}
          <form
            onSubmit={(e) => void handleSubmitComment(e)}
            className="flex items-end gap-2 pt-0.5"
          >
            <Avatar className="size-7 shrink-0 mb-0.5 ring-1 ring-border/70">
              <AvatarImage
                src={currentUser?.avatar}
                alt={currentUserDisplayName}
              />
              <AvatarFallback className="bg-primary/10 text-primary text-xs font-bold">
                {currentUserInitials.charAt(0)}
              </AvatarFallback>
            </Avatar>

            <Textarea
              data-testid={`comment-input-${itemId}`}
              value={draft}
              rows={1}
              maxLength={1000}
              placeholder={t("trip.comments.placeholder")}
              aria-label={t("trip.comments.placeholder")}
              onFocus={() => onInteractiveFocusChange?.(true)}
              onBlur={() => onInteractiveFocusChange?.(false)}
              onChange={(e) => setDraft(e.target.value)}
              onKeyDown={(e) => {
                if (e.key === "Enter" && !e.shiftKey) {
                  e.preventDefault();
                  void handleSubmitComment();
                }
              }}
              className="min-h-8 max-h-24 flex-1 resize-none rounded-xl border-border/80 bg-background px-3 py-1.5 text-xs leading-relaxed"
            />

            <Button
              type="submit"
              size="icon"
              data-testid={`comment-submit-${itemId}`}
              aria-label={t("trip.comments.send")}
              title={t("trip.comments.send")}
              disabled={!draft.trim() || submittingNew}
              className="size-8 rounded-full shrink-0 cursor-pointer"
            >
              {submittingNew ? (
                <Loader2 className="size-3.5 animate-spin" />
              ) : (
                <Send className="size-3.5" />
              )}
            </Button>
          </form>
        </div>
      )}
    </div>
  );
}
