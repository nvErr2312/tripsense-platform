"use client";

import * as React from "react";
import {
  ArrowLeftRight,
  BedDouble,
  CheckCircle2,
  Clock,
  Loader2,
  MapPin,
  Plus,
  ShieldCheck,
  Sparkles,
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
import { cn } from "@/lib/utils";
import type { PublicHotelListingDto } from "@/features/partner/types";
import type { BudgetFitTier, PartnerHotelRecommendationDto } from "../../types";

export interface PartnerHotelAlternativesDialogProps {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  destination: string;
  nightsCount: number;
  currentStayTitle?: string | null;
  hotels: PartnerHotelRecommendationDto[];
  hotelPhotoUrls?: Record<string, string>;
  canEdit?: boolean;
  swappingHotelId?: string | null;
  onSwapOrAddHotel?: (hotel: PublicHotelListingDto) => Promise<void> | void;
  onBookHotel: (hotel: PublicHotelListingDto) => void;
}

export function formatVndPrice(amount: number, locale: string): string {
  const formatted = Math.round(amount).toLocaleString(
    locale === "vi" ? "vi-VN" : "en-US",
  );
  return `${formatted}₫`;
}

export function getBudgetFitBadge(
  fit: BudgetFitTier,
  t: (key: string) => string,
): { label: string; tone: string } | null {
  switch (fit) {
    case "VALUE_PICK":
      return {
        label: t("trip.partnerRecs.fitValuePick"),
        tone: "bg-emerald-500/10 text-emerald-700 dark:text-emerald-400 border-emerald-500/20",
      };
    case "WITHIN_BUDGET":
      return {
        label: t("trip.partnerRecs.fitWithinBudget"),
        tone: "bg-primary/10 text-primary border-primary/20",
      };
    case "UPGRADE_OPTION":
      return {
        label: t("trip.partnerRecs.fitUpgrade"),
        tone: "bg-amber-500/10 text-amber-700 dark:text-amber-400 border-amber-500/20",
      };
    default:
      return null;
  }
}

export function PartnerHotelAlternativesDialog({
  open,
  onOpenChange,
  destination,
  nightsCount,
  currentStayTitle,
  hotels,
  hotelPhotoUrls = {},
  canEdit = true,
  swappingHotelId = null,
  onSwapOrAddHotel,
  onBookHotel,
}: PartnerHotelAlternativesDialogProps) {
  const { locale, t } = useTranslation();
  const isSwapMode = Boolean(currentStayTitle);

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent
        className="max-w-xl rounded-3xl p-5 sm:p-6 max-h-[85vh] flex flex-col"
        data-testid="partner-hotel-alternatives-dialog"
      >
        <DialogHeader className="pb-3 border-b border-border/60">
          <div className="flex items-center gap-2">
            <div className="flex size-8 items-center justify-center rounded-xl bg-primary/10 text-primary shrink-0">
              <BedDouble className="size-4" />
            </div>
            <DialogTitle className="text-base sm:text-lg font-bold">
              {isSwapMode
                ? t("trip.partnerRecs.hotelAlternativesTitle")
                : t("trip.partnerRecs.hotelSuggestionsTitle", { destination })}
            </DialogTitle>
          </div>
          <DialogDescription className="text-xs leading-relaxed">
            {isSwapMode
              ? t("trip.partnerRecs.hotelAlternativesDesc", {
                  name: currentStayTitle || "",
                })
              : t("trip.partnerRecs.hotelSuggestionsDesc", { destination })}
          </DialogDescription>
        </DialogHeader>

        <div className="flex-1 overflow-y-auto space-y-3 py-3 pr-0.5">
          {hotels.map((entry) => {
            const { hotel } = entry;
            const photoUrl = hotelPhotoUrls[hotel.id];
            const fitBadge = getBudgetFitBadge(entry.budgetFit, t);
            const isSwapping = swappingHotelId === hotel.id;

            return (
              <div
                key={hotel.id}
                data-testid={`partner-hotel-alt-card-${hotel.id}`}
                className="rounded-2xl border border-border/75 bg-card p-3.5 shadow-2xs transition-colors hover:border-border space-y-3"
              >
                <div className="flex items-start gap-3">
                  <div className="size-16 sm:size-20 rounded-xl overflow-hidden bg-muted border border-border/50 shrink-0 flex items-center justify-center">
                    {photoUrl ? (
                      // eslint-disable-next-line @next/next/no-img-element
                      <img
                        src={photoUrl}
                        alt={hotel.displayName}
                        loading="lazy"
                        className="h-full w-full object-cover"
                      />
                    ) : (
                      <BedDouble className="size-6 text-muted-foreground/60" />
                    )}
                  </div>

                  <div className="min-w-0 flex-1 space-y-1">
                    <div className="flex items-start justify-between gap-2">
                      <h4 className="text-sm font-bold text-foreground leading-snug line-clamp-1">
                        {hotel.displayName}
                      </h4>
                      {hotel.verifiedPartner && (
                        <Badge
                          variant="outline"
                          className="shrink-0 rounded-full text-micro font-semibold gap-1 border-emerald-500/25 bg-emerald-500/10 text-emerald-700 dark:text-emerald-400"
                        >
                          <ShieldCheck className="size-3" />
                          <span>{t("trip.partnerRecs.verifiedPartner")}</span>
                        </Badge>
                      )}
                    </div>

                    {hotel.address && (
                      <p className="flex items-center gap-1 text-xs text-muted-foreground line-clamp-1">
                        <MapPin className="size-3 shrink-0" />
                        <span className="truncate">{hotel.address}</span>
                      </p>
                    )}

                    <div className="flex flex-wrap items-center gap-1.5 pt-0.5">
                      {fitBadge && (
                        <span
                          className={cn(
                            "inline-flex items-center gap-1 rounded-full border px-2 py-0.5 text-micro font-medium",
                            fitBadge.tone,
                          )}
                        >
                          <Sparkles className="size-2.5" />
                          {fitBadge.label}
                        </span>
                      )}
                      {entry.availableForTripDates && (
                        <span className="inline-flex items-center gap-1 rounded-full border border-emerald-500/20 bg-emerald-500/5 px-2 py-0.5 text-micro font-medium text-emerald-700 dark:text-emerald-400">
                          <CheckCircle2 className="size-2.5" />
                          {t("trip.partnerRecs.roomsAvailable")}
                        </span>
                      )}
                      {hotel.checkInTime && (
                        <span className="inline-flex items-center gap-1 text-micro text-muted-foreground">
                          <Clock className="size-3" />
                          {hotel.checkInTime} – {hotel.checkOutTime || "12:00"}
                        </span>
                      )}
                    </div>
                  </div>
                </div>

                <div className="flex flex-wrap items-center justify-between gap-2 pt-2.5 border-t border-border/50">
                  <div>
                    {hotel.minPricePerNight ? (
                      <>
                        <p className="text-sm font-bold text-foreground tabular-nums">
                          {t("trip.partnerRecs.priceFromPerNight", {
                            price: formatVndPrice(hotel.minPricePerNight, locale),
                          })}
                        </p>
                        {nightsCount > 1 && entry.estimatedTripTotal > 0 && (
                          <p className="text-micro text-muted-foreground tabular-nums">
                            {t("trip.partnerRecs.estimatedNightsTotal", {
                              nights: nightsCount,
                              total: formatVndPrice(entry.estimatedTripTotal, locale),
                            })}
                          </p>
                        )}
                      </>
                    ) : null}
                  </div>

                  <div className="flex items-center gap-2">
                    {canEdit && onSwapOrAddHotel && (
                      <Button
                        type="button"
                        variant="outline"
                        size="sm"
                        disabled={Boolean(swappingHotelId)}
                        data-testid={`partner-hotel-swap-btn-${hotel.id}`}
                        onClick={() => void onSwapOrAddHotel(hotel)}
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
                            ? t("trip.partnerRecs.swapIntoItinerary")
                            : t("trip.partnerRecs.addToDayOne")}
                        </span>
                      </Button>
                    )}

                    <Button
                      type="button"
                      size="sm"
                      data-testid={`partner-hotel-book-btn-${hotel.id}`}
                      onClick={() => {
                        onOpenChange(false);
                        onBookHotel(hotel);
                      }}
                      className="h-8 rounded-full px-3.5 text-xs font-semibold cursor-pointer"
                    >
                      {t("trip.bookAction")}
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
