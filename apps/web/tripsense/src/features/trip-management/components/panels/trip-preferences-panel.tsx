"use client";

import * as React from "react";
import {
  Calendar,
  Edit3,
  Globe,
  MapPin,
  StickyNote,
  Users,
  Wallet,
} from "lucide-react";
import { Button } from "@/components/ui/button";
import { useTranslation } from "@/i18n";
import { cn } from "@/lib/utils";
import type { TripResponse } from "../../types";
import {
  formatWhenSelection,
  parseFlexiblePreferenceFromNotes,
} from "../../utils/date";
import { formatShortRange, titleCaseDestination } from "../../utils/format";

export interface TripPreferencesPanelProps {
  trip: TripResponse;
  onEditTrip?: (trip: TripResponse) => void;
  className?: string;
}

export function stripFlexibleMetadataFromNotes(notes?: string | null): string {
  if (!notes) return "";
  return notes
    .replace(/\[FLEXIBLE_DATES:[^\]]*\]/gi, "")
    .replace(/Travel preference:\s*\d+\s*days\s*flexible(?:\s*\([^)]+\))?\.?/gi, "")
    .trim();
}

export function countConfiguredTripPreferences(trip: TripResponse): number {
  let count = 0;
  if (trip.destinationName?.trim()) count += 1;
  if ((trip.startDate && trip.endDate) || parseFlexiblePreferenceFromNotes(trip.notes)) {
    count += 1;
  }
  if (trip.travelerCount && trip.travelerCount > 0) count += 1;
  if (trip.budgetAmount && trip.budgetAmount > 0) count += 1;
  if (stripFlexibleMetadataFromNotes(trip.notes).length > 0) count += 1;
  return count;
}

export function TripPreferencesPanel({
  trip,
  onEditTrip,
  className,
}: TripPreferencesPanelProps) {
  const { locale, t } = useTranslation();
  const flexibleInfo = parseFlexiblePreferenceFromNotes(trip.notes);
  const cleanNotes = stripFlexibleMetadataFromNotes(trip.notes);

  const scheduleValue = flexibleInfo
    ? formatWhenSelection({
        type: "flexible",
        durationDays: flexibleInfo.durationDays,
        flexibleMonths: flexibleInfo.flexibleMonths,
        locale,
      })
    : trip.startDate && trip.endDate
      ? formatShortRange(trip.startDate, trip.endDate, locale)
      : t("trip.panels.notConfigured");

  const rows = [
    {
      key: "destination",
      icon: MapPin,
      label: t("trip.destination"),
      value: trip.destinationName
        ? titleCaseDestination(trip.destinationName)
        : t("trip.panels.notConfigured"),
      configured: Boolean(trip.destinationName?.trim()),
    },
    {
      key: "schedule",
      icon: Calendar,
      label: t("trip.panels.scheduleLabel"),
      value: scheduleValue,
      configured: Boolean(flexibleInfo || (trip.startDate && trip.endDate)),
    },
    {
      key: "travelers",
      icon: Users,
      label: t("trip.whoPlaceholder"),
      value: trip.travelerCount
        ? trip.travelerCount === 1
          ? t("trip.travelerCountOne")
          : t("trip.travelerCountMultiple", { count: trip.travelerCount })
        : t("trip.panels.notConfigured"),
      configured: Boolean(trip.travelerCount && trip.travelerCount > 0),
    },
    {
      key: "budget",
      icon: Wallet,
      label: t("trip.budget"),
      value: trip.budgetAmount
        ? `${trip.budgetAmount.toLocaleString(locale === "vi" ? "vi-VN" : "en-US")} ${trip.budgetCurrency || "VND"}`
        : t("aiPlanner.intake.budgetFlexible"),
      configured: true,
    },
    {
      key: "visibility",
      icon: Globe,
      label: t("trip.visibility"),
      value:
        trip.visibility === "PUBLIC"
          ? t("trip.panels.visibilityPublic")
          : t("trip.panels.visibilityPrivate"),
      configured: true,
    },
  ];

  return (
    <div
      className={cn("space-y-4", className)}
      data-testid="trip-preferences-panel"
    >
      <div className="flex items-center justify-between gap-2">
        <div>
          <h3 className="text-sm font-bold text-foreground">
            {t("trip.preferences")}
          </h3>
          <p className="text-xs text-muted-foreground">
            {t("trip.panels.preferencesSubtitle")}
          </p>
        </div>
        {onEditTrip && (
          <Button
            type="button"
            variant="outline"
            size="sm"
            onClick={() => onEditTrip(trip)}
            className="h-8 rounded-full px-3 text-xs font-semibold gap-1.5 cursor-pointer shrink-0"
          >
            <Edit3 className="size-3.5" />
            <span>{t("trip.editTrip")}</span>
          </Button>
        )}
      </div>

      <div className="grid grid-cols-1 sm:grid-cols-2 gap-2.5">
        {rows.map((row) => {
          const Icon = row.icon;
          return (
            <div
              key={row.key}
              className="flex items-start gap-3 rounded-2xl border border-border/75 bg-card p-3.5 shadow-2xs"
            >
              <div className="flex size-9 shrink-0 items-center justify-center rounded-xl bg-muted text-foreground/80">
                <Icon className="size-4" />
              </div>
              <div className="min-w-0">
                <p className="text-xs font-medium text-muted-foreground">
                  {row.label}
                </p>
                <p
                  className={cn(
                    "mt-0.5 text-sm font-semibold truncate",
                    row.configured ? "text-foreground" : "text-muted-foreground",
                  )}
                >
                  {row.value}
                </p>
              </div>
            </div>
          );
        })}
      </div>

      <div className="rounded-2xl border border-border/75 bg-card p-4 shadow-2xs space-y-1.5">
        <div className="flex items-center gap-2 text-xs font-semibold text-muted-foreground">
          <StickyNote className="size-3.5" />
          <span>{t("trip.panels.tripNotes")}</span>
        </div>
        <p className="text-xs text-foreground/90 whitespace-pre-wrap leading-relaxed">
          {cleanNotes || t("trip.panels.noNotes")}
        </p>
      </div>
    </div>
  );
}
