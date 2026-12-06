"use client";

import * as React from "react";
import {
  BedDouble,
  Bike,
  Car,
  Clock,
  MapPin,
  Plus,
  ShieldCheck,
  Sparkles,
  Trash2,
  Truck,
} from "lucide-react";
import { Button } from "@/components/ui/button";
import { Popover, PopoverContent, PopoverTrigger } from "@/components/ui/popover";
import { useTranslation } from "@/i18n";
import { cn } from "@/lib/utils";
import { trackEvent } from "@/lib/analytics";
import { HotelReservationDialog } from "@/features/partner/components/hotel-reservation-dialog";
import { RentalReservationDialog } from "@/features/partner/components/rental-reservation-dialog";
import { RestaurantReservationDialog } from "@/features/partner/components/restaurant-reservation-dialog";
import type {
  PublicHotelListingDto,
  PublicRentalListingDto,
  PublicRestaurantListingDto,
  RentalItemDto,
} from "@/features/partner/types";
import type { TripPlace } from "@/features/place-actions/types";
import type {
  ItineraryDayResponse,
  PartnerHotelRecommendationDto,
  PartnerRentalRecommendationDto,
  PartnerRestaurantRecommendationDto,
  TripResponse,
} from "../../types";
import {
  RestaurantDishPhotoStrip,
  classifyRentalFilter,
  formatRestaurantPriceRange,
  formatVndPrice,
  getBudgetFitBadge,
} from "../partner-recommendations";

export interface TripIdeasPanelProps {
  trip?: TripResponse | null;
  ideas: TripPlace[];
  ideaPhotoUrls: Record<string, string>;
  days: ItineraryDayResponse[];
  submitting?: boolean;
  canEdit?: boolean;
  partnerHotels?: PartnerHotelRecommendationDto[];
  partnerRentals?: PartnerRentalRecommendationDto[];
  partnerRestaurants?: PartnerRestaurantRecommendationDto[];
  partnerHotelPhotoUrls?: Record<string, string>;
  nightsCount?: number;
  rentalDaysCount?: number;
  onPromoteIdeaToDay?: (
    idea: TripPlace,
    day: ItineraryDayResponse,
  ) => Promise<void> | void;
  onAddPartnerHotelToDay?: (
    day: ItineraryDayResponse,
    hotel: PublicHotelListingDto,
  ) => Promise<void> | void;
  onAddPartnerRestaurantToDay?: (
    day: ItineraryDayResponse,
    restaurant: PublicRestaurantListingDto,
  ) => Promise<void> | void;
  onRemoveIdea?: (idea: TripPlace) => Promise<void> | void;
  onOpenIdeaDetail?: (idea: TripPlace, knownPhotoUrl?: string) => void;
  onAskAiForIdeas?: () => void;
  className?: string;
}

export function TripIdeasPanel({
  trip,
  ideas,
  ideaPhotoUrls,
  days,
  submitting = false,
  canEdit = true,
  partnerHotels = [],
  partnerRentals = [],
  partnerRestaurants = [],
  partnerHotelPhotoUrls = {},
  nightsCount = 1,
  rentalDaysCount = 1,
  onPromoteIdeaToDay,
  onAddPartnerHotelToDay,
  onAddPartnerRestaurantToDay,
  onRemoveIdea,
  onOpenIdeaDetail,
  onAskAiForIdeas,
  className,
}: TripIdeasPanelProps) {
  const { locale, t } = useTranslation();
  const hasPartnerHotels = partnerHotels.length > 0;
  const hasPartnerRestaurants = partnerRestaurants.length > 0;
  const hasPartnerRentals = partnerRentals.length > 0;
  const availableVerticalCount =
    (hasPartnerHotels ? 1 : 0) +
    (hasPartnerRestaurants ? 1 : 0) +
    (hasPartnerRentals ? 1 : 0);
  const hasAnyPartnerRecs = availableVerticalCount > 0;

  const [partnerTab, setPartnerTab] = React.useState<
    "HOTEL" | "RESTAURANT" | "RENTAL"
  >(
    hasPartnerHotels
      ? "HOTEL"
      : hasPartnerRestaurants
        ? "RESTAURANT"
        : "RENTAL",
  );
  const [bookingHotel, setBookingHotel] =
    React.useState<PublicHotelListingDto | null>(null);
  const [bookingRental, setBookingRental] = React.useState<{
    rental: PublicRentalListingDto;
    item: RentalItemDto;
  } | null>(null);
  const [bookingRestaurant, setBookingRestaurant] =
    React.useState<PublicRestaurantListingDto | null>(null);

  const activePartnerTab: "HOTEL" | "RESTAURANT" | "RENTAL" =
    partnerTab === "HOTEL" && hasPartnerHotels
      ? "HOTEL"
      : partnerTab === "RESTAURANT" && hasPartnerRestaurants
        ? "RESTAURANT"
        : partnerTab === "RENTAL" && hasPartnerRentals
          ? "RENTAL"
          : hasPartnerHotels
            ? "HOTEL"
            : hasPartnerRestaurants
              ? "RESTAURANT"
              : "RENTAL";

  const trackedRef = React.useRef<string | null>(null);
  React.useEffect(() => {
    if (!hasAnyPartnerRecs) return;
    const key = `${trip?.id ?? "none"}:${partnerHotels.length}:${partnerRestaurants.length}:${partnerRentals.length}`;
    if (trackedRef.current !== key) {
      trackedRef.current = key;
      const vertical =
        availableVerticalCount >= 3
          ? "all"
          : hasPartnerHotels && hasPartnerRentals
            ? "both"
            : availableVerticalCount >= 2
              ? "all"
              : hasPartnerHotels
                ? "hotel"
                : hasPartnerRestaurants
                  ? "restaurant"
                  : "rental";
      trackEvent("trip_partner_rec_viewed", {
        surface: "ideas_shelf",
        vertical,
        match_count:
          partnerHotels.length +
          partnerRestaurants.length +
          partnerRentals.length,
      });
    }
  }, [
    trip?.id,
    hasAnyPartnerRecs,
    availableVerticalCount,
    hasPartnerHotels,
    hasPartnerRestaurants,
    hasPartnerRentals,
    partnerHotels.length,
    partnerRestaurants.length,
    partnerRentals.length,
  ]);

  const partnerShelf = hasAnyPartnerRecs ? (
    <div
      className="space-y-3 pt-4 border-t border-border/60"
      data-testid="trip-ideas-partner-shelf"
    >
      <div className="flex flex-wrap items-center justify-between gap-2">
        <div>
          <h4 className="text-sm font-bold text-foreground">
            {t("trip.partnerRecs.ideasShelfTitle", {
              destination: trip?.destinationName || "",
            })}
          </h4>
          <p className="text-xs text-muted-foreground">
            {t("trip.partnerRecs.ideasShelfSubtitle")}
          </p>
        </div>

        {availableVerticalCount >= 2 && (
          <div className="inline-flex flex-wrap rounded-full bg-muted/70 p-0.5 text-xs">
            {hasPartnerHotels && (
              <button
                type="button"
                data-testid="ideas-partner-tab-hotel"
                onClick={() => setPartnerTab("HOTEL")}
                className={cn(
                  "rounded-full px-3 py-1 font-semibold transition-colors cursor-pointer",
                  activePartnerTab === "HOTEL"
                    ? "bg-card text-foreground shadow-2xs"
                    : "text-muted-foreground hover:text-foreground",
                )}
              >
                {t("trip.partnerRecs.filterHotels")} ({partnerHotels.length})
              </button>
            )}
            {hasPartnerRestaurants && (
              <button
                type="button"
                data-testid="ideas-partner-tab-restaurant"
                onClick={() => setPartnerTab("RESTAURANT")}
                className={cn(
                  "rounded-full px-3 py-1 font-semibold transition-colors cursor-pointer",
                  activePartnerTab === "RESTAURANT"
                    ? "bg-card text-foreground shadow-2xs"
                    : "text-muted-foreground hover:text-foreground",
                )}
              >
                {t("trip.partnerRecs.filterRestaurants")} (
                {partnerRestaurants.length})
              </button>
            )}
            {hasPartnerRentals && (
              <button
                type="button"
                data-testid="ideas-partner-tab-rental"
                onClick={() => setPartnerTab("RENTAL")}
                className={cn(
                  "rounded-full px-3 py-1 font-semibold transition-colors cursor-pointer",
                  activePartnerTab === "RENTAL"
                    ? "bg-card text-foreground shadow-2xs"
                    : "text-muted-foreground hover:text-foreground",
                )}
              >
                {t("trip.partnerRecs.filterRentals")} ({partnerRentals.length})
              </button>
            )}
          </div>
        )}
      </div>

      {activePartnerTab === "HOTEL" && hasPartnerHotels && (
        <div className="space-y-2">
          {partnerHotels.slice(0, 4).map((entry) => {
            const { hotel } = entry;
            const photoUrl = partnerHotelPhotoUrls[hotel.id];
            const fitBadge = getBudgetFitBadge(entry.budgetFit, t);

            return (
              <div
                key={hotel.id}
                data-testid={`ideas-partner-hotel-${hotel.id}`}
                className="flex flex-wrap sm:flex-nowrap items-center justify-between gap-3 rounded-2xl border border-border/75 bg-card p-3 shadow-2xs hover:border-border transition-colors"
              >
                <div className="flex items-center gap-3 min-w-0 flex-1">
                  <div className="size-12 rounded-xl overflow-hidden bg-muted border border-border/50 shrink-0 flex items-center justify-center">
                    {photoUrl ? (
                      // eslint-disable-next-line @next/next/no-img-element
                      <img
                        src={photoUrl}
                        alt={hotel.displayName}
                        loading="lazy"
                        className="size-full object-cover"
                      />
                    ) : (
                      <BedDouble className="size-4 text-muted-foreground/60" />
                    )}
                  </div>
                  <div className="min-w-0 flex-1 space-y-0.5">
                    <div className="flex items-center gap-1.5 min-w-0">
                      <p className="text-xs sm:text-sm font-semibold text-foreground truncate">
                        {hotel.displayName}
                      </p>
                      {hotel.verifiedPartner && (
                        <ShieldCheck className="size-3.5 text-emerald-600 shrink-0" />
                      )}
                    </div>
                    <div className="flex flex-wrap items-center gap-x-2 gap-y-0.5 text-micro text-muted-foreground">
                      {hotel.minPricePerNight ? (
                        <span className="font-semibold text-foreground tabular-nums">
                          {t("trip.partnerRecs.priceFromPerNight", {
                            price: formatVndPrice(hotel.minPricePerNight, locale),
                          })}
                        </span>
                      ) : null}
                      {nightsCount > 1 && entry.estimatedTripTotal > 0 ? (
                        <span className="tabular-nums">
                          ·{" "}
                          {t("trip.partnerRecs.estimatedNightsTotal", {
                            nights: nightsCount,
                            total: formatVndPrice(entry.estimatedTripTotal, locale),
                          })}
                        </span>
                      ) : null}
                      {fitBadge && (
                        <span
                          className={cn(
                            "inline-flex items-center gap-0.5 rounded-full border px-1.5 py-0 text-micro font-medium",
                            fitBadge.tone,
                          )}
                        >
                          {fitBadge.label}
                        </span>
                      )}
                    </div>
                  </div>
                </div>

                <div className="flex items-center gap-1.5 shrink-0">
                  {canEdit && onAddPartnerHotelToDay && days[0] && (
                    <Button
                      type="button"
                      variant="outline"
                      size="sm"
                      disabled={submitting}
                      data-testid={`ideas-partner-hotel-add-${hotel.id}`}
                      onClick={() => {
                        trackEvent("trip_partner_stay_swapped", {
                          surface: "ideas_shelf",
                          action: "add_day1",
                        });
                        void onAddPartnerHotelToDay(days[0], hotel);
                      }}
                      className="h-8 rounded-full px-2.5 text-xs gap-1 cursor-pointer"
                    >
                      <Plus className="size-3.5" />
                      <span>{t("trip.partnerRecs.addToDayOne")}</span>
                    </Button>
                  )}
                  <Button
                    type="button"
                    size="sm"
                    data-testid={`ideas-partner-hotel-book-${hotel.id}`}
                    onClick={() => {
                      trackEvent("trip_partner_booking_started", {
                        surface: "ideas_shelf",
                        vertical: "hotel",
                      });
                      setBookingHotel(hotel);
                    }}
                    className="h-8 rounded-full px-3 text-xs font-semibold cursor-pointer"
                  >
                    {t("trip.bookAction")}
                  </Button>
                </div>
              </div>
            );
          })}
        </div>
      )}

      {activePartnerTab === "RESTAURANT" && hasPartnerRestaurants && (
        <div className="space-y-2.5">
          {partnerRestaurants.slice(0, 4).map((entry) => {
            const { restaurant, featuredDishes } = entry;
            const priceRange = formatRestaurantPriceRange(
              entry.minDishPrice,
              entry.maxDishPrice,
              locale,
            );
            const dishPreview = (featuredDishes ?? [])
              .slice(0, 3)
              .map((d) => d.name)
              .filter(Boolean)
              .join(" · ");

            return (
              <div
                key={restaurant.id}
                data-testid={`ideas-partner-restaurant-${restaurant.id}`}
                className="rounded-2xl border border-border/75 bg-card p-3 shadow-2xs hover:border-border transition-colors space-y-2.5"
              >
                <div className="flex items-start gap-3 min-w-0">
                  <RestaurantDishPhotoStrip
                    dishes={featuredDishes}
                    restaurantName={restaurant.displayName}
                    size="sm"
                  />
                  <div className="min-w-0 flex-1 space-y-1">
                    <div className="flex items-center gap-1.5 min-w-0">
                      <p className="text-xs sm:text-sm font-semibold text-foreground truncate">
                        {restaurant.displayName}
                      </p>
                      {restaurant.verifiedPartner && (
                        <ShieldCheck className="size-3.5 text-emerald-600 shrink-0" />
                      )}
                    </div>
                    <div className="flex flex-wrap items-center gap-x-2 gap-y-0.5 text-micro text-muted-foreground">
                      {priceRange && (
                        <span className="font-semibold text-foreground tabular-nums">
                          {priceRange}
                        </span>
                      )}
                      {(restaurant.cuisineTags ?? []).slice(0, 2).map((tag) => (
                        <span
                          key={tag}
                          className="inline-flex items-center rounded-full border border-border/60 bg-muted/40 px-1.5 py-0 text-micro"
                        >
                          {tag}
                        </span>
                      ))}
                      {restaurant.openingHours && (
                        <span className="inline-flex items-center gap-0.5">
                          <Clock className="size-3 shrink-0" />
                          {restaurant.openingHours}
                        </span>
                      )}
                    </div>
                    {dishPreview && (
                      <p className="text-micro text-muted-foreground truncate">
                        {dishPreview}
                      </p>
                    )}
                  </div>
                </div>

                <div className="flex flex-wrap items-center justify-end gap-1.5 pt-1 border-t border-border/40">
                  {canEdit && onAddPartnerRestaurantToDay && days.length > 0 && (
                    <Popover>
                      <PopoverTrigger asChild>
                        <Button
                          type="button"
                          variant="outline"
                          size="sm"
                          disabled={submitting}
                          data-testid={`ideas-partner-restaurant-add-${restaurant.id}`}
                          className="h-8 rounded-full px-2.5 text-xs gap-1 cursor-pointer"
                        >
                          <Plus className="size-3.5" />
                          <span>{t("trip.addToDay")}</span>
                        </Button>
                      </PopoverTrigger>
                      <PopoverContent
                        align="end"
                        side="bottom"
                        className="w-44 p-1.5 text-xs"
                      >
                        <div className="space-y-0.5 max-h-44 overflow-y-auto">
                          {days.map((day) => (
                            <button
                              key={day.id}
                              type="button"
                              disabled={submitting}
                              data-testid={`ideas-partner-restaurant-add-day-${restaurant.id}-${day.dayNumber}`}
                              onClick={() => {
                                trackEvent("trip_partner_stay_swapped", {
                                  surface: "ideas_shelf",
                                  action: "add_restaurant",
                                });
                                void onAddPartnerRestaurantToDay(day, restaurant);
                              }}
                              className="w-full text-left px-2.5 py-1.5 rounded-md hover:bg-muted font-medium text-foreground flex items-center justify-between cursor-pointer"
                            >
                              <span>
                                {locale === "vi"
                                  ? `Ngày ${day.dayNumber}`
                                  : `Day ${day.dayNumber}`}
                              </span>
                              <Plus className="size-3 text-muted-foreground" />
                            </button>
                          ))}
                        </div>
                      </PopoverContent>
                    </Popover>
                  )}
                  <Button
                    type="button"
                    size="sm"
                    data-testid={`ideas-partner-restaurant-book-${restaurant.id}`}
                    onClick={() => {
                      trackEvent("trip_partner_booking_started", {
                        surface: "ideas_shelf",
                        vertical: "restaurant",
                      });
                      setBookingRestaurant(restaurant);
                    }}
                    className="h-8 rounded-full px-3 text-xs font-semibold cursor-pointer"
                  >
                    {t("trip.partnerRecs.viewMenuAndBookTable")}
                  </Button>
                </div>
              </div>
            );
          })}
        </div>
      )}

      {activePartnerTab === "RENTAL" && hasPartnerRentals && (
        <div className="space-y-2">
          {partnerRentals.slice(0, 4).map((entry) => {
            const { rental, featuredItem } = entry;
            const thumb = featuredItem.thumbnailUrl || featuredItem.images?.[0];
            const isMotorbike =
              classifyRentalFilter(featuredItem.category) === "MOTORBIKE";

            return (
              <div
                key={featuredItem.id}
                data-testid={`ideas-partner-rental-${featuredItem.id}`}
                className="flex items-center justify-between gap-3 rounded-2xl border border-border/75 bg-card p-3 shadow-2xs hover:border-border transition-colors"
              >
                <div className="flex items-center gap-3 min-w-0 flex-1">
                  <div className="size-12 rounded-xl overflow-hidden bg-muted border border-border/50 shrink-0 flex items-center justify-center">
                    {thumb ? (
                      // eslint-disable-next-line @next/next/no-img-element
                      <img
                        src={thumb}
                        alt={featuredItem.name}
                        loading="lazy"
                        className="size-full object-cover"
                      />
                    ) : isMotorbike ? (
                      <Bike className="size-4 text-muted-foreground/60" />
                    ) : (
                      <Car className="size-4 text-muted-foreground/60" />
                    )}
                  </div>
                  <div className="min-w-0 flex-1 space-y-0.5">
                    <div className="flex items-center gap-1.5 min-w-0">
                      <p className="text-xs sm:text-sm font-semibold text-foreground truncate">
                        {featuredItem.name}
                      </p>
                      {rental.verifiedPartner && (
                        <ShieldCheck className="size-3.5 text-emerald-600 shrink-0" />
                      )}
                    </div>
                    <div className="flex flex-wrap items-center gap-x-2 gap-y-0.5 text-micro text-muted-foreground">
                      <span className="font-semibold text-foreground tabular-nums">
                        {t("trip.partnerRecs.pricePerDay", {
                          price: formatVndPrice(featuredItem.pricePerDay, locale),
                        })}
                      </span>
                      {rentalDaysCount > 1 && entry.estimatedTripTotal > 0 && (
                        <span className="tabular-nums">
                          ·{" "}
                          {t("trip.partnerRecs.estimatedDaysTotal", {
                            days: rentalDaysCount,
                            total: formatVndPrice(entry.estimatedTripTotal, locale),
                          })}
                        </span>
                      )}
                      {featuredItem.deliveryAvailable && (
                        <span className="inline-flex items-center gap-0.5 text-emerald-700 dark:text-emerald-400">
                          <Truck className="size-3" />
                          {t("trip.partnerRecs.deliveryAvailable")}
                        </span>
                      )}
                    </div>
                  </div>
                </div>

                <Button
                  type="button"
                  size="sm"
                  data-testid={`ideas-partner-rental-book-${featuredItem.id}`}
                  onClick={() => {
                    trackEvent("trip_partner_booking_started", {
                      surface: "ideas_shelf",
                      vertical: "rental",
                    });
                    setBookingRental({ rental, item: featuredItem });
                  }}
                  className="h-8 rounded-full px-3 text-xs font-semibold shrink-0 cursor-pointer"
                >
                  {t("trip.partnerRecs.bookVehicle")}
                </Button>
              </div>
            );
          })}
        </div>
      )}
    </div>
  ) : null;

  const dialogs = (
    <>
      {bookingHotel ? (
        <HotelReservationDialog
          key={bookingHotel.id}
          hotel={bookingHotel}
          open={true}
          onOpenChange={(nextOpen) => {
            if (!nextOpen) setBookingHotel(null);
          }}
          onSuccess={() => {
            trackEvent("trip_partner_booking_completed", {
              surface: "ideas_shelf",
              vertical: "hotel",
            });
          }}
          defaultCheckIn={trip?.startDate}
          defaultCheckOut={trip?.endDate}
          defaultGuests={Math.max(1, trip?.travelerCount || 2)}
        />
      ) : null}

      {bookingRental ? (
        <RentalReservationDialog
          key={bookingRental.item.id}
          rentalItem={bookingRental.item}
          ownerUserId={bookingRental.rental.ownerUserId}
          businessName={bookingRental.rental.displayName}
          open={true}
          onOpenChange={(nextOpen) => {
            if (!nextOpen) setBookingRental(null);
          }}
          onSuccess={() => {
            trackEvent("trip_partner_booking_completed", {
              surface: "ideas_shelf",
              vertical: "rental",
            });
          }}
          defaultPickupAt={trip?.startDate}
          defaultReturnAt={trip?.endDate}
        />
      ) : null}

      {bookingRestaurant ? (
        <RestaurantReservationDialog
          key={bookingRestaurant.id}
          businessId={bookingRestaurant.id}
          restaurantName={bookingRestaurant.displayName}
          ownerUserId={bookingRestaurant.ownerUserId}
          open={true}
          onOpenChange={(nextOpen) => {
            if (!nextOpen) setBookingRestaurant(null);
          }}
          defaultDate={trip?.startDate}
          defaultTime="19:00"
          defaultPartySize={Math.max(1, trip?.travelerCount || 2)}
          menu={bookingRestaurant.menu}
          cuisineTags={bookingRestaurant.cuisineTags}
          openingHours={bookingRestaurant.openingHours}
          onSuccess={() => {
            trackEvent("trip_partner_booking_completed", {
              surface: "ideas_shelf",
              vertical: "restaurant",
            });
          }}
        />
      ) : null}
    </>
  );

  if (ideas.length === 0) {
    return (
      <div className={cn("space-y-4", className)}>
        <div
          className="rounded-2xl border border-dashed border-border/80 bg-card/50 p-6 text-center space-y-3"
          data-testid="trip-ideas-empty"
        >
          <div className="mx-auto flex size-11 items-center justify-center rounded-2xl bg-amber-500/10 text-amber-600 dark:text-amber-400">
            <Sparkles className="size-5" />
          </div>
          <div className="space-y-1">
            <h3 className="text-sm font-bold text-foreground">
              {t("trip.ideas")}
            </h3>
            <p className="text-xs text-muted-foreground max-w-sm mx-auto leading-relaxed">
              {t("trip.askAiIdeasHint")}
            </p>
          </div>
          {onAskAiForIdeas && (
            <Button
              type="button"
              size="sm"
              onClick={onAskAiForIdeas}
              className="h-8 rounded-full px-4 text-xs font-semibold gap-1.5 cursor-pointer"
            >
              <Sparkles className="size-3.5" />
              <span>{t("trip.askAiSuggestPlaces")}</span>
            </Button>
          )}
        </div>
        {partnerShelf}
        {dialogs}
      </div>
    );
  }

  return (
    <div
      className={cn("space-y-3", className)}
      data-testid="trip-panel-ideas-list"
    >
      <div className="flex items-center justify-between gap-2">
        <h3 className="text-sm font-bold text-foreground">
          {t("trip.savedTripIdeasTitle")}
        </h3>
        <span className="text-xs text-muted-foreground tabular-nums">
          {t("trip.ideasItemCount", { count: ideas.length })}
        </span>
      </div>

      <div className="space-y-2.5">
        {ideas.map((idea) => {
          const photoUrl = ideaPhotoUrls[idea.placeRef] || null;
          return (
            <div
              key={idea.id}
              className="flex items-center gap-3 rounded-2xl border border-border/70 bg-card p-2.5 shadow-2xs hover:border-primary/40 transition-colors"
            >
              <button
                type="button"
                onClick={() => onOpenIdeaDetail?.(idea, photoUrl || undefined)}
                className="size-14 rounded-xl overflow-hidden bg-muted shrink-0 flex items-center justify-center cursor-pointer"
                aria-label={idea.placeNameSnapshot}
              >
                {photoUrl ? (
                  // eslint-disable-next-line @next/next/no-img-element
                  <img
                    src={photoUrl}
                    alt={idea.placeNameSnapshot}
                    loading="lazy"
                    className="size-full object-cover"
                  />
                ) : (
                  <MapPin className="size-5 text-muted-foreground/60" />
                )}
              </button>

              <div className="min-w-0 flex-1">
                <button
                  type="button"
                  onClick={() => onOpenIdeaDetail?.(idea, photoUrl || undefined)}
                  className="text-left text-sm font-semibold text-foreground hover:text-primary transition-colors line-clamp-1 cursor-pointer"
                >
                  {idea.placeNameSnapshot}
                </button>
                {idea.placeAddressSnapshot && (
                  <p className="mt-0.5 text-xs text-muted-foreground truncate">
                    {idea.placeAddressSnapshot}
                  </p>
                )}
              </div>

              <div className="flex items-center gap-1.5 shrink-0">
                {canEdit && onPromoteIdeaToDay && days.length > 0 && (
                  <Popover>
                    <PopoverTrigger asChild>
                      <Button
                        type="button"
                        variant="outline"
                        size="sm"
                        disabled={submitting}
                        className="h-8 rounded-full px-2.5 text-xs gap-1 cursor-pointer"
                      >
                        <Plus className="size-3.5" />
                        <span>{t("trip.addToDay")}</span>
                      </Button>
                    </PopoverTrigger>
                    <PopoverContent
                      align="end"
                      side="bottom"
                      className="w-44 p-1.5 text-xs"
                    >
                      <div className="space-y-0.5 max-h-44 overflow-y-auto">
                        {days.map((day) => (
                          <button
                            key={day.id}
                            type="button"
                            disabled={submitting}
                            onClick={() => void onPromoteIdeaToDay(idea, day)}
                            className="w-full text-left px-2.5 py-1.5 rounded-md hover:bg-muted font-medium text-foreground flex items-center justify-between cursor-pointer"
                          >
                            <span>
                              {locale === "vi"
                                ? `Ngày ${day.dayNumber}`
                                : `Day ${day.dayNumber}`}
                            </span>
                            <Plus className="size-3 text-muted-foreground" />
                          </button>
                        ))}
                      </div>
                    </PopoverContent>
                  </Popover>
                )}

                {canEdit && onRemoveIdea && (
                  <button
                    type="button"
                    disabled={submitting}
                    title={t("trip.removeIdea")}
                    aria-label={t("trip.removeIdea")}
                    onClick={() => void onRemoveIdea(idea)}
                    className="size-8 rounded-full flex items-center justify-center text-muted-foreground hover:text-destructive hover:bg-destructive/10 transition-colors cursor-pointer"
                  >
                    <Trash2 className="size-3.5" />
                  </button>
                )}
              </div>
            </div>
          );
        })}
      </div>
      {partnerShelf}
      {dialogs}
    </div>
  );
}
