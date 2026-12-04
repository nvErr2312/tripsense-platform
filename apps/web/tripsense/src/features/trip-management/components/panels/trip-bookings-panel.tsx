"use client";

import * as React from "react";
import Link from "next/link";
import {
  ArrowUpRight,
  CalendarDays,
  Car,
  Hotel,
  Loader2,
  RefreshCw,
  Utensils,
} from "lucide-react";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { useTranslation } from "@/i18n";
import { cn } from "@/lib/utils";
import type {
  TripBookingCardItem,
  TripBookingVertical,
} from "../../hooks/use-trip-bookings";

export interface TripBookingsPanelProps {
  tripBookings: TripBookingCardItem[];
  otherBookingsCount: number;
  loading?: boolean;
  error?: string | null;
  onRetry?: () => void;
  className?: string;
}

function getVerticalMeta(vertical: TripBookingVertical) {
  switch (vertical) {
    case "HOTEL":
      return {
        icon: Hotel,
        tone: "bg-primary/10 text-primary border-primary/20",
      };
    case "RESTAURANT":
      return {
        icon: Utensils,
        tone: "bg-amber-500/10 text-amber-600 dark:text-amber-400 border-amber-500/20",
      };
    case "RENTAL":
      return {
        icon: Car,
        tone: "bg-emerald-500/10 text-emerald-600 dark:text-emerald-400 border-emerald-500/20",
      };
  }
}

function getStatusBadgeTone(status: string): string {
  const normalized = (status || "").toUpperCase();
  if (
    normalized === "CONFIRMED" ||
    normalized === "COMPLETED" ||
    normalized === "CHECKED_IN" ||
    normalized === "CHECKED_OUT"
  ) {
    return "bg-emerald-500/10 text-emerald-700 dark:text-emerald-400 border-emerald-500/20";
  }
  if (
    normalized === "CANCELLED" ||
    normalized === "REJECTED" ||
    normalized === "EXPIRED" ||
    normalized === "NO_SHOW"
  ) {
    return "bg-destructive/10 text-destructive border-destructive/20";
  }
  return "bg-amber-500/10 text-amber-700 dark:text-amber-400 border-amber-500/20";
}

export function TripBookingsPanel({
  tripBookings,
  otherBookingsCount,
  loading = false,
  error = null,
  onRetry,
  className,
}: TripBookingsPanelProps) {
  const { locale, t } = useTranslation();

  if (loading) {
    return (
      <div className={cn("py-12 flex items-center justify-center gap-2 text-xs text-muted-foreground", className)}>
        <Loader2 className="size-4 animate-spin text-primary" />
        <span>{t("common.loading")}</span>
      </div>
    );
  }

  return (
    <div className={cn("space-y-4", className)} data-testid="trip-bookings-panel">
      <div className="flex items-center justify-between gap-2">
        <div>
          <h3 className="text-sm font-bold text-foreground">
            {t("trip.panels.bookingsTitle")}
          </h3>
          <p className="text-xs text-muted-foreground">
            {t("trip.panels.bookingsSubtitle")}
          </p>
        </div>
        <Button
          asChild
          variant="outline"
          size="sm"
          className="h-8 rounded-full px-3 text-xs font-semibold gap-1 shrink-0"
        >
          <Link href="/reservations">
            <span>{t("trip.panels.allReservations")}</span>
            <ArrowUpRight className="size-3.5" />
          </Link>
        </Button>
      </div>

      {error && (
        <div className="flex items-center justify-between gap-2 rounded-2xl border border-destructive/25 bg-destructive/5 px-3.5 py-2.5 text-xs text-destructive">
          <span>{error}</span>
          {onRetry && (
            <Button
              type="button"
              variant="ghost"
              size="sm"
              onClick={onRetry}
              className="h-7 px-2 text-xs text-destructive hover:text-destructive"
            >
              <RefreshCw className="size-3 mr-1" />
              {t("common.retry")}
            </Button>
          )}
        </div>
      )}

      {tripBookings.length === 0 ? (
        <div className="rounded-2xl border border-dashed border-border/80 bg-card/50 p-6 text-center space-y-3">
          <div className="mx-auto flex size-11 items-center justify-center rounded-2xl bg-primary/10 text-primary">
            <Hotel className="size-5" />
          </div>
          <div className="space-y-1">
            <p className="text-sm font-semibold text-foreground">
              {t("trip.panels.bookingsEmptyTitle")}
            </p>
            <p className="text-xs text-muted-foreground max-w-sm mx-auto leading-relaxed">
              {t("trip.panels.bookingsEmptyDesc")}
            </p>
          </div>
          <div className="flex flex-wrap items-center justify-center gap-2 pt-1">
            <Button
              asChild
              size="sm"
              className="h-8 rounded-full px-4 text-xs font-semibold"
            >
              <Link href="/hotels">{t("trip.panels.browseHotels")}</Link>
            </Button>
            <Button
              asChild
              variant="outline"
              size="sm"
              className="h-8 rounded-full px-4 text-xs font-semibold"
            >
              <Link href="/services">{t("trip.panels.browseServices")}</Link>
            </Button>
          </div>
        </div>
      ) : (
        <div className="space-y-2.5">
          {tripBookings.map((booking) => {
            const meta = getVerticalMeta(booking.vertical);
            const Icon = meta.icon;
            return (
              <Link
                key={booking.id}
                href={booking.href}
                data-testid={`trip-booking-card-${booking.id}`}
                className="group flex items-center justify-between gap-3 rounded-2xl border border-border/75 bg-card p-3.5 transition-all hover:border-border hover:shadow-xs"
              >
                <div className="flex items-center gap-3 min-w-0">
                  <div
                    className={cn(
                      "flex size-10 shrink-0 items-center justify-center rounded-xl border",
                      meta.tone,
                    )}
                  >
                    <Icon className="size-4" />
                  </div>
                  <div className="min-w-0 space-y-0.5">
                    <div className="flex items-center gap-2 min-w-0">
                      <p className="text-sm font-semibold text-foreground truncate group-hover:text-primary transition-colors">
                        {booking.title}
                      </p>
                      <Badge
                        variant="outline"
                        className={cn(
                          "text-xs font-medium px-2 py-0 rounded-full shrink-0",
                          getStatusBadgeTone(booking.status),
                        )}
                      >
                        {booking.status}
                      </Badge>
                    </div>
                    <div className="flex flex-wrap items-center gap-x-2 gap-y-0.5 text-xs text-muted-foreground">
                      <span className="inline-flex items-center gap-1">
                        <CalendarDays className="size-3 shrink-0" />
                        {booking.dateLabel}
                      </span>
                      {booking.subtitle && (
                        <span className="truncate">
                          ·{" "}
                          {booking.vertical === "RESTAURANT"
                            ? t("trip.panels.bookingGuests", {
                                count: booking.subtitle,
                              })
                            : booking.subtitle}
                        </span>
                      )}
                    </div>
                  </div>
                </div>

                <div className="flex items-center gap-2 shrink-0">
                  {typeof booking.totalAmount === "number" &&
                    booking.totalAmount > 0 && (
                      <span className="text-xs font-semibold text-foreground tabular-nums hidden sm:inline">
                        {booking.totalAmount.toLocaleString(
                          locale === "vi" ? "vi-VN" : "en-US",
                        )}{" "}
                        {booking.currency || "VND"}
                      </span>
                    )}
                  <ArrowUpRight className="size-4 text-muted-foreground group-hover:text-foreground transition-colors" />
                </div>
              </Link>
            );
          })}
        </div>
      )}

      {otherBookingsCount > 0 && (
        <div className="flex items-center justify-between rounded-2xl border border-border/60 bg-muted/35 px-4 py-2.5 text-xs">
          <span className="text-muted-foreground">
            {t("trip.panels.otherBookingsNote", { count: otherBookingsCount })}
          </span>
          <Link
            href="/reservations"
            className="font-semibold text-primary hover:underline shrink-0"
          >
            {t("common.viewAll")}
          </Link>
        </div>
      )}
    </div>
  );
}
