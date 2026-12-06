"use client";

import * as React from "react";
import {
  ArrowLeftRight,
  Clock,
  Loader2,
  MapPin,
  Plus,
  ShieldCheck,
  Utensils,
} from "lucide-react";
import { Button } from "@/components/ui/button";
import { Badge } from "@/components/ui/badge";
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogHeader,
  DialogTitle,
} from "@/components/ui/dialog";
import { useTranslation } from "@/i18n";
import type {
  PublicRestaurantListingDto,
  RestaurantMenuItemDto,
} from "@/features/partner/types";
import type { PartnerRestaurantRecommendationDto } from "../../types";
import { formatVndPrice } from "./partner-hotel-alternatives-dialog";

export interface PartnerRestaurantPickerDialogProps {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  destination: string;
  currentMealTitle?: string | null;
  restaurants: PartnerRestaurantRecommendationDto[];
  canEdit?: boolean;
  swappingRestaurantId?: string | null;
  onSwapOrAddRestaurant?: (
    restaurant: PublicRestaurantListingDto,
  ) => Promise<void> | void;
  onBookRestaurant: (restaurant: PublicRestaurantListingDto) => void;
}

export function formatRestaurantPriceRange(
  minPrice?: number | null,
  maxPrice?: number | null,
  locale: string = "vi",
): string | null {
  if (typeof minPrice !== "number" || minPrice <= 0) return null;
  if (typeof maxPrice === "number" && maxPrice > minPrice) {
    return `${formatVndPrice(minPrice, locale)} – ${formatVndPrice(maxPrice, locale)}`;
  }
  return formatVndPrice(minPrice, locale);
}

export function RestaurantDishPhotoStrip({
  dishes,
  restaurantName,
  size = "md",
}: {
  dishes?: RestaurantMenuItemDto[];
  restaurantName: string;
  size?: "sm" | "md";
}) {
  const photos = (dishes ?? []).filter(
    (d): d is RestaurantMenuItemDto & { imageUrl: string } =>
      Boolean(d.imageUrl && d.imageUrl.trim()),
  );

  if (photos.length === 0) {
    return (
      <div
        className={
          size === "sm"
            ? "size-12 rounded-xl bg-amber-500/10 border border-amber-500/20 flex items-center justify-center shrink-0"
            : "h-24 w-full rounded-xl bg-amber-500/5 border border-border/50 flex flex-col items-center justify-center gap-1 text-muted-foreground"
        }
      >
        <Utensils className={size === "sm" ? "size-4 text-amber-600 dark:text-amber-400" : "size-5 text-amber-600/80 dark:text-amber-400/80"} />
      </div>
    );
  }

  if (size === "sm") {
    if (photos.length === 1) {
      return (
        <div className="size-12 rounded-xl overflow-hidden bg-muted border border-border/50 shrink-0">
          {/* eslint-disable-next-line @next/next/no-img-element */}
          <img
            src={photos[0].imageUrl}
            alt={photos[0].name || restaurantName}
            loading="lazy"
            className="size-full object-cover"
          />
        </div>
      );
    }

    return (
      <div className="flex items-center gap-1 shrink-0">
        {photos.slice(0, 2).map((dish, idx) => (
          <div
            key={dish.id || `${dish.name}-${idx}`}
            className="size-12 rounded-xl overflow-hidden bg-muted border border-border/50 shrink-0"
          >
            {/* eslint-disable-next-line @next/next/no-img-element */}
            <img
              src={dish.imageUrl}
              alt={dish.name || restaurantName}
              loading="lazy"
              className="size-full object-cover"
            />
          </div>
        ))}
      </div>
    );
  }

  const displayPhotos = photos.slice(0, 3);
  const gridCols =
    displayPhotos.length === 1
      ? "grid-cols-1"
      : displayPhotos.length === 2
        ? "grid-cols-2"
        : "grid-cols-3";

  return (
    <div className={`grid ${gridCols} gap-1.5 overflow-hidden rounded-xl`}>
      {displayPhotos.map((dish, idx) => (
        <div
          key={dish.id || `${dish.name}-${idx}`}
          className="relative h-24 overflow-hidden rounded-xl bg-muted border border-border/40"
        >
          {/* eslint-disable-next-line @next/next/no-img-element */}
          <img
            src={dish.imageUrl}
            alt={dish.name || restaurantName}
            loading="lazy"
            className="h-full w-full object-cover"
          />
          <div className="absolute inset-x-0 bottom-0 bg-gradient-to-t from-black/75 via-black/30 to-transparent px-2 py-1">
            <p className="truncate text-micro font-medium text-white">
              {dish.name}
            </p>
          </div>
        </div>
      ))}
    </div>
  );
}

export function PartnerRestaurantPickerDialog({
  open,
  onOpenChange,
  destination,
  currentMealTitle,
  restaurants,
  canEdit = true,
  swappingRestaurantId = null,
  onSwapOrAddRestaurant,
  onBookRestaurant,
}: PartnerRestaurantPickerDialogProps) {
  const { locale, t } = useTranslation();
  const isSwapMode = Boolean(currentMealTitle);

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent
        className="max-w-xl rounded-3xl p-5 sm:p-6 max-h-[85vh] flex flex-col"
        data-testid="partner-restaurant-picker-dialog"
      >
        <DialogHeader className="pb-3 border-b border-border/60">
          <div className="flex items-center gap-2">
            <div className="flex size-8 items-center justify-center rounded-xl bg-amber-500/10 text-amber-600 dark:text-amber-400 shrink-0">
              <Utensils className="size-4" />
            </div>
            <DialogTitle className="text-base sm:text-lg font-bold">
              {isSwapMode
                ? t("trip.partnerRecs.restaurantPickerTitle")
                : t("trip.partnerRecs.restaurantSuggestionsTitle", {
                    destination,
                  })}
            </DialogTitle>
          </div>
          <DialogDescription className="text-xs leading-relaxed">
            {isSwapMode
              ? t("trip.partnerRecs.restaurantPickerDesc", {
                  name: currentMealTitle || "",
                })
              : t("trip.partnerRecs.restaurantSuggestionsDesc", {
                  destination,
                })}
          </DialogDescription>
        </DialogHeader>

        <div className="flex-1 overflow-y-auto space-y-3 py-3 pr-0.5">
          {restaurants.map((entry) => {
            const { restaurant, featuredDishes } = entry;
            const isSwapping = swappingRestaurantId === restaurant.id;
            const priceRange = formatRestaurantPriceRange(
              entry.minDishPrice,
              entry.maxDishPrice,
              locale,
            );
            const dishPreviewNames = (featuredDishes ?? [])
              .slice(0, 3)
              .map((d) => d.name)
              .filter(Boolean)
              .join(" · ");

            return (
              <div
                key={restaurant.id}
                data-testid={`partner-restaurant-card-${restaurant.id}`}
                className="rounded-2xl border border-border/75 bg-card p-3.5 shadow-2xs transition-colors hover:border-border space-y-3"
              >
                <RestaurantDishPhotoStrip
                  dishes={featuredDishes}
                  restaurantName={restaurant.displayName}
                  size="md"
                />

                <div className="space-y-1.5">
                  <div className="flex items-start justify-between gap-2">
                    <h4 className="text-sm font-bold text-foreground leading-snug line-clamp-1">
                      {restaurant.displayName}
                    </h4>
                    {restaurant.verifiedPartner && (
                      <Badge
                        variant="outline"
                        className="shrink-0 rounded-full text-micro font-semibold gap-1 border-emerald-500/25 bg-emerald-500/10 text-emerald-700 dark:text-emerald-400"
                      >
                        <ShieldCheck className="size-3" />
                        <span>{t("trip.partnerRecs.verifiedPartner")}</span>
                      </Badge>
                    )}
                  </div>

                  {restaurant.address && (
                    <p className="flex items-center gap-1 text-xs text-muted-foreground line-clamp-1">
                      <MapPin className="size-3 shrink-0" />
                      <span className="truncate">{restaurant.address}</span>
                    </p>
                  )}

                  <div className="flex flex-wrap items-center gap-1.5 pt-0.5">
                    {(restaurant.cuisineTags ?? []).slice(0, 3).map((tag) => (
                      <span
                        key={tag}
                        className="inline-flex items-center rounded-full border border-border/70 bg-muted/50 px-2 py-0.5 text-micro font-medium text-foreground/80"
                      >
                        {tag}
                      </span>
                    ))}
                    {restaurant.openingHours && (
                      <span className="inline-flex items-center gap-1 text-micro text-muted-foreground">
                        <Clock className="size-3" />
                        {restaurant.openingHours}
                      </span>
                    )}
                  </div>

                  {dishPreviewNames && (
                    <p className="text-micro text-muted-foreground line-clamp-1">
                      {dishPreviewNames}
                    </p>
                  )}
                </div>

                <div className="flex flex-wrap items-center justify-between gap-2 pt-2.5 border-t border-border/50">
                  <div>
                    {priceRange ? (
                      <p className="text-xs sm:text-sm font-bold text-foreground tabular-nums">
                        {t("trip.partnerRecs.dishPriceRange", {
                          range: priceRange,
                        })}
                      </p>
                    ) : (
                      <p className="text-micro text-muted-foreground">
                        {t("trip.partnerRecs.bookTableDirectly")}
                      </p>
                    )}
                  </div>

                  <div className="flex items-center gap-2">
                    {canEdit && onSwapOrAddRestaurant && (
                      <Button
                        type="button"
                        variant="outline"
                        size="sm"
                        disabled={Boolean(swappingRestaurantId)}
                        data-testid={`partner-restaurant-swap-btn-${restaurant.id}`}
                        onClick={() => void onSwapOrAddRestaurant(restaurant)}
                        className="h-8 rounded-full px-3 text-xs font-semibold gap-1.5 cursor-pointer"
                      >
                        {isSwapping ? (
                          <Loader2 className="size-3.5 animate-spin" />
                        ) : isSwapMode ? (
                          <ArrowLeftRight className="size-3.5" />
                        ) : (
                          <Plus className="size-3.5" />
                        )}
                        <span>
                          {isSwapMode
                            ? t("trip.partnerRecs.swapMealIntoItinerary")
                            : t("trip.partnerRecs.addRestaurantToDay")}
                        </span>
                      </Button>
                    )}

                    <Button
                      type="button"
                      size="sm"
                      data-testid={`partner-restaurant-book-btn-${restaurant.id}`}
                      onClick={() => {
                        onOpenChange(false);
                        onBookRestaurant(restaurant);
                      }}
                      className="h-8 rounded-full px-3.5 text-xs font-semibold cursor-pointer"
                    >
                      {t("trip.partnerRecs.viewMenuAndBookTable")}
                    </Button>
                  </div>
                </div>
              </div>
            );
          })}
        </div>
      </DialogContent>
    </Dialog>
  );
}
