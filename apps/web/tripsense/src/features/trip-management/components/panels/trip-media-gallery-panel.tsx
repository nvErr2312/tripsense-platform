"use client";

import * as React from "react";
import { Eye, ImageIcon, MapPin } from "lucide-react";
import { Button } from "@/components/ui/button";
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogHeader,
  DialogTitle,
} from "@/components/ui/dialog";
import { useTranslation } from "@/i18n";
import { cn } from "@/lib/utils";
import type { TripPlace } from "@/features/place-actions/types";
import type {
  ItineraryItemResponse,
  ItineraryResponse,
  TripResponse,
} from "../../types";

export interface TripMediaPhoto {
  id: string;
  url: string;
  title: string;
  subtitle?: string;
  item?: ItineraryItemResponse;
  idea?: TripPlace;
}

export interface TripMediaGalleryPanelProps {
  trip: TripResponse;
  itinerary: ItineraryResponse | null;
  photoUrls: Record<string, string>;
  ideas?: TripPlace[];
  ideaPhotoUrls?: Record<string, string>;
  onOpenItemDetail?: (item: ItineraryItemResponse, knownPhotoUrl?: string) => void;
  onOpenIdeaDetail?: (idea: TripPlace, knownPhotoUrl?: string) => void;
  onOpenMap?: (focusItemId?: string) => void;
  className?: string;
}

export function collectTripMediaPhotos({
  trip,
  itinerary,
  photoUrls,
  ideas = [],
  ideaPhotoUrls = {},
  dayLabelFn,
  ideaLabel,
  coverLabel,
}: {
  trip: TripResponse;
  itinerary: ItineraryResponse | null;
  photoUrls: Record<string, string>;
  ideas?: TripPlace[];
  ideaPhotoUrls?: Record<string, string>;
  dayLabelFn: (dayNumber: number) => string;
  ideaLabel: string;
  coverLabel: string;
}): TripMediaPhoto[] {
  const seen = new Set<string>();
  const results: TripMediaPhoto[] = [];

  for (const day of itinerary?.days ?? []) {
    for (const item of day.items ?? []) {
      const url = photoUrls[item.id];
      if (!url || seen.has(url)) continue;
      seen.add(url);
      results.push({
        id: `item:${item.id}`,
        url,
        title: item.title,
        subtitle: dayLabelFn(day.dayNumber),
        item,
      });
    }
  }

  for (const idea of ideas) {
    const url = ideaPhotoUrls[idea.placeRef];
    if (!url || seen.has(url)) continue;
    seen.add(url);
    results.push({
      id: `idea:${idea.id}`,
      url,
      title: idea.placeNameSnapshot,
      subtitle: ideaLabel,
      idea,
    });
  }

  if (trip.coverImageUrl && !seen.has(trip.coverImageUrl)) {
    seen.add(trip.coverImageUrl);
    results.push({
      id: `cover:${trip.id}`,
      url: trip.coverImageUrl,
      title: trip.name || trip.destinationName,
      subtitle: coverLabel,
    });
  }

  return results;
}

export function TripMediaGalleryPanel({
  trip,
  itinerary,
  photoUrls,
  ideas = [],
  ideaPhotoUrls = {},
  onOpenItemDetail,
  onOpenIdeaDetail,
  onOpenMap,
  className,
}: TripMediaGalleryPanelProps) {
  const { t } = useTranslation();
  const [failedUrls, setFailedUrls] = React.useState<Record<string, boolean>>({});
  const [activePhoto, setActivePhoto] = React.useState<TripMediaPhoto | null>(
    null,
  );

  const photos = React.useMemo(
    () =>
      collectTripMediaPhotos({
        trip,
        itinerary,
        photoUrls,
        ideas,
        ideaPhotoUrls,
        dayLabelFn: (dayNumber) => t("trip.day", { number: dayNumber }),
        ideaLabel: t("trip.ideas"),
        coverLabel: t("trip.panels.coverPhoto"),
      }).filter((photo) => !failedUrls[photo.url]),
    [trip, itinerary, photoUrls, ideas, ideaPhotoUrls, failedUrls, t],
  );

  if (photos.length === 0) {
    return (
      <div
        className={cn(
          "rounded-2xl border border-dashed border-border/80 bg-card/50 p-6 text-center space-y-2",
          className,
        )}
        data-testid="trip-media-empty"
      >
        <div className="mx-auto flex size-11 items-center justify-center rounded-2xl bg-muted text-muted-foreground">
          <ImageIcon className="size-5" />
        </div>
        <p className="text-sm font-semibold text-foreground">
          {t("trip.panels.mediaEmptyTitle")}
        </p>
        <p className="text-xs text-muted-foreground max-w-sm mx-auto">
          {t("trip.panels.mediaEmptyDesc")}
        </p>
      </div>
    );
  }

  return (
    <div className={cn("space-y-4", className)} data-testid="trip-media-panel">
      <div className="flex items-baseline justify-between gap-2">
        <h3 className="text-sm font-bold text-foreground">
          {t("trip.panels.mediaTitle")}
        </h3>
        <span className="text-xs text-muted-foreground tabular-nums">
          {t("trip.panels.mediaCount", { count: photos.length })}
        </span>
      </div>

      <div className="grid grid-cols-2 sm:grid-cols-3 gap-3">
        {photos.map((photo) => (
          <button
            key={photo.id}
            type="button"
            data-testid={`trip-media-tile-${photo.id}`}
            onClick={() => setActivePhoto(photo)}
            className="group relative aspect-[4/3] overflow-hidden rounded-2xl border border-border/70 bg-muted text-left shadow-2xs transition-all hover:border-border hover:shadow-sm cursor-pointer"
          >
            {/* eslint-disable-next-line @next/next/no-img-element */}
            <img
              src={photo.url}
              alt={photo.title}
              loading="lazy"
              onError={() =>
                setFailedUrls((prev) => ({ ...prev, [photo.url]: true }))
              }
              className="h-full w-full object-cover transition-transform duration-300 group-hover:scale-105"
            />
            <div className="absolute inset-x-0 bottom-0 bg-gradient-to-t from-black/75 via-black/35 to-transparent p-2.5 pt-7">
              <p className="text-xs font-semibold text-white line-clamp-1">
                {photo.title}
              </p>
              {photo.subtitle && (
                <p className="text-xs text-white/80 line-clamp-1">
                  {photo.subtitle}
                </p>
              )}
            </div>
          </button>
        ))}
      </div>

      <Dialog
        open={Boolean(activePhoto)}
        onOpenChange={(open) => {
          if (!open) setActivePhoto(null);
        }}
      >
        <DialogContent className="max-w-2xl rounded-3xl p-4 sm:p-5 overflow-hidden">
          {activePhoto && (
            <div className="space-y-3">
              <DialogHeader>
                <DialogTitle className="text-base font-bold pr-6">
                  {activePhoto.title}
                </DialogTitle>
                {activePhoto.subtitle && (
                  <DialogDescription className="text-xs">
                    {activePhoto.subtitle}
                  </DialogDescription>
                )}
              </DialogHeader>

              <div className="relative overflow-hidden rounded-2xl bg-muted max-h-[60vh]">
                {/* eslint-disable-next-line @next/next/no-img-element */}
                <img
                  src={activePhoto.url}
                  alt={activePhoto.title}
                  className="w-full h-full max-h-[60vh] object-contain mx-auto"
                />
              </div>

              <div className="flex flex-wrap items-center justify-end gap-2 pt-1">
                {activePhoto.item && onOpenMap && (
                  <Button
                    type="button"
                    variant="outline"
                    size="sm"
                    onClick={() => {
                      const targetId = activePhoto.item!.id;
                      setActivePhoto(null);
                      onOpenMap(targetId);
                    }}
                    className="h-8 rounded-full px-3.5 text-xs gap-1.5 cursor-pointer"
                  >
                    <MapPin className="size-3.5 text-primary" />
                    <span>{t("aiPlanner.locateOnMap")}</span>
                  </Button>
                )}
                {activePhoto.item && onOpenItemDetail && (
                  <Button
                    type="button"
                    size="sm"
                    onClick={() => {
                      const item = activePhoto.item!;
                      const url = activePhoto.url;
                      setActivePhoto(null);
                      onOpenItemDetail(item, url);
                    }}
                    className="h-8 rounded-full px-3.5 text-xs gap-1.5 cursor-pointer"
                  >
                    <Eye className="size-3.5" />
                    <span>{t("aiPlanner.viewPlaceDetails")}</span>
                  </Button>
                )}
                {activePhoto.idea && onOpenIdeaDetail && (
                  <Button
                    type="button"
                    size="sm"
                    onClick={() => {
                      const idea = activePhoto.idea!;
                      const url = activePhoto.url;
                      setActivePhoto(null);
                      onOpenIdeaDetail(idea, url);
                    }}
                    className="h-8 rounded-full px-3.5 text-xs gap-1.5 cursor-pointer"
                  >
                    <Eye className="size-3.5" />
                    <span>{t("aiPlanner.viewPlaceDetails")}</span>
                  </Button>
                )}
              </div>
            </div>
          )}
        </DialogContent>
      </Dialog>
    </div>
  );
}
