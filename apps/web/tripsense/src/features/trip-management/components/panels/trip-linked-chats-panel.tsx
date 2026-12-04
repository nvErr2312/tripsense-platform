"use client";

import * as React from "react";
import Link from "next/link";
import { ChevronRight, Loader2, MessageSquare, Sparkles } from "lucide-react";
import { Button } from "@/components/ui/button";
import { useTranslation } from "@/i18n";
import { cn } from "@/lib/utils";

export interface LinkedTripChatSession {
  id: string;
  title?: string | null;
  createdAt?: string | null;
  updatedAt?: string | null;
}

export interface TripLinkedChatsPanelProps {
  tripId: string;
  sessions: LinkedTripChatSession[];
  loading?: boolean;
  initialLimit?: number;
  showStartButton?: boolean;
  className?: string;
}

function formatChatDate(iso: string | null | undefined, locale: string): string {
  if (!iso) return "";
  const date = new Date(iso);
  if (Number.isNaN(date.getTime())) return "";
  return date.toLocaleDateString(locale === "vi" ? "vi-VN" : "en-US", {
    month: "short",
    day: "numeric",
  });
}

export function TripLinkedChatsPanel({
  tripId,
  sessions,
  loading = false,
  initialLimit = 5,
  showStartButton = false,
  className,
}: TripLinkedChatsPanelProps) {
  const { locale, t } = useTranslation();
  const [showAll, setShowAll] = React.useState(false);

  const visible = React.useMemo(
    () => (showAll ? sessions : sessions.slice(0, initialLimit)),
    [sessions, showAll, initialLimit],
  );

  return (
    <div
      className={cn("space-y-3", className)}
      data-testid="trip-linked-chats-panel"
    >
      <div className="flex items-center justify-between gap-2">
        <h3 className="text-sm font-bold text-foreground">
          {t("trip.chats")}
          <span className="font-normal text-muted-foreground ml-1.5 tabular-nums">
            {sessions.length}
          </span>
        </h3>
        <div className="flex items-center gap-2">
          {sessions.length > initialLimit && (
            <button
              type="button"
              onClick={() => setShowAll((prev) => !prev)}
              className="text-xs font-medium text-muted-foreground hover:text-foreground transition-colors cursor-pointer"
            >
              {showAll
                ? t("trip.showLessChats")
                : t("trip.showAllChats", { count: sessions.length })}
            </button>
          )}
          {showStartButton && (
            <Button
              asChild
              variant="outline"
              size="sm"
              className="h-7 rounded-full px-3 text-xs font-semibold gap-1"
            >
              <Link href={`/ai-planner?tripId=${tripId}`}>
                <Sparkles className="size-3 text-primary" />
                <span>{t("trip.panels.newAiChat")}</span>
              </Link>
            </Button>
          )}
        </div>
      </div>

      {loading ? (
        <div className="flex items-center justify-center py-6">
          <Loader2 className="size-4 animate-spin text-muted-foreground" />
        </div>
      ) : sessions.length === 0 ? (
        <div className="rounded-2xl border border-dashed border-border/80 bg-card/40 p-5 text-center space-y-2">
          <MessageSquare className="size-5 mx-auto text-muted-foreground" />
          <p className="text-xs font-semibold text-foreground">
            {t("trip.noChatsYet")}
          </p>
          <p className="text-xs text-muted-foreground">
            {t("trip.noChatsDesc")}
          </p>
          {showStartButton && (
            <Button
              asChild
              size="sm"
              className="h-8 rounded-full px-4 text-xs font-semibold mt-1"
            >
              <Link href={`/ai-planner?tripId=${tripId}`}>
                {t("trip.panels.newAiChat")}
              </Link>
            </Button>
          )}
        </div>
      ) : (
        <div className="space-y-2.5">
          {visible.map((session) => (
            <Link
              key={session.id}
              href={`/ai-planner/${session.id}?tripId=${tripId}`}
              className="group flex items-center justify-between gap-3 rounded-2xl border border-border/80 bg-card px-4 py-3.5 transition-all hover:bg-accent/40 hover:border-border cursor-pointer"
            >
              <div className="min-w-0 flex-1">
                <h4 className="text-sm font-semibold text-foreground truncate">
                  {session.title || t("trip.untitledChat")}
                </h4>
                <p className="mt-0.5 text-xs text-muted-foreground">
                  {formatChatDate(session.updatedAt || session.createdAt, locale)}
                </p>
              </div>
              <ChevronRight className="size-4 shrink-0 text-muted-foreground group-hover:text-foreground group-hover:translate-x-0.5 transition-all" />
            </Link>
          ))}
        </div>
      )}
    </div>
  );
}
