"use client";

import { X } from "lucide-react";
import { cn } from "@/lib/utils";
import { useTranslation } from "@/i18n";
import type { ItineraryResponse } from "@/features/trip-management/types";
import { ALL_DAYS, NO_DAYS, dayColor, type TripPin } from "../utils/trip-pins";

/** Chips choosing which days' places the map shows, with the place that was clicked. */
export function TripPlacesBar({
  itinerary,
  choice,
  unplaced,
  openPin,
  onChoose,
  onClosePin,
}: {
  itinerary: ItineraryResponse;
  choice: string;
  unplaced: number;
  openPin: TripPin | null;
  onChoose: (choice: string) => void;
  onClosePin: () => void;
}) {
  const { t } = useTranslation();
  const options = [
    { id: ALL_DAYS, label: t("trip.liveLocation.places.all"), color: null },
    ...itinerary.days.map((day) => ({
      id: day.id,
      label: t("trip.liveLocation.places.day", { number: day.dayNumber }),
      color: dayColor(day.dayNumber),
    })),
    { id: NO_DAYS, label: t("trip.liveLocation.places.hide"), color: null },
  ];

  return (
    // Room is left on the right for the map's own zoom buttons.
    <div className="pointer-events-none absolute left-3 right-14 top-3 space-y-2">
      <div
        role="group"
        aria-label={t("trip.liveLocation.places.label")}
        className="pointer-events-auto flex w-fit max-w-full gap-1.5 overflow-x-auto pb-1"
      >
        {options.map((option) => (
          <button
            key={option.id}
            type="button"
            aria-pressed={choice === option.id}
            onClick={() => onChoose(option.id)}
            className={cn(
              "flex h-8 shrink-0 items-center gap-1.5 rounded-full border bg-background px-3 text-xs font-semibold shadow-sm focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring",
              choice === option.id ? "border-foreground bg-foreground text-background" : "hover:bg-muted",
            )}
          >
            {option.color && (
              <span aria-hidden className="size-2.5 rounded-sm" style={{ backgroundColor: option.color }} />
            )}
            {option.label}
          </button>
        ))}
      </div>
      {unplaced > 0 && (
        <p role="status" className="w-fit rounded-full bg-background px-3 py-1 text-xs shadow-sm">
          {t("trip.liveLocation.places.unplaced", { count: unplaced })}
        </p>
      )}
      {openPin && (
        <div className="pointer-events-auto flex w-fit max-w-xs items-center gap-3 rounded-xl border bg-background p-2 shadow-md">
          {openPin.photoUrl ? (
            // eslint-disable-next-line @next/next/no-img-element
            <img src={openPin.photoUrl} alt="" className="size-14 shrink-0 rounded-lg object-cover" />
          ) : (
            <span
              className="flex size-14 shrink-0 items-center justify-center rounded-lg text-lg font-bold text-white"
              style={{ backgroundColor: dayColor(openPin.dayNumber) }}
            >
              {openPin.order}
            </span>
          )}
          <div className="min-w-0">
            <p className="line-clamp-2 text-sm font-bold leading-snug">{openPin.title}</p>
            <p className="text-xs text-muted-foreground">
              {t("trip.liveLocation.places.day", { number: openPin.dayNumber })}
              {openPin.time && `, ${openPin.time}`}
            </p>
          </div>
          <button
            type="button"
            aria-label={t("trip.liveLocation.dismiss")}
            onClick={onClosePin}
            className="self-start rounded-full p-1 hover:bg-muted"
          >
            <X className="size-3.5" />
          </button>
        </div>
      )}
    </div>
  );
}
