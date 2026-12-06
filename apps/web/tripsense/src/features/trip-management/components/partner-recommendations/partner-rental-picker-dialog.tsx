"use client";

import * as React from "react";
import {
  Bike,
  Car,
  MapPin,
  ShieldCheck,
  Truck,
} from "lucide-react";
import { Badge } from "@/components/ui/badge";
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
import type { PublicRentalListingDto, RentalItemDto } from "@/features/partner/types";
import type { PartnerRentalRecommendationDto } from "../../types";
import { formatVndPrice } from "./partner-hotel-alternatives-dialog";

export type RentalFilterTab = "ALL" | "MOTORBIKE" | "CAR";

export interface PartnerRentalPickerDialogProps {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  destination: string;
  rentalDaysCount: number;
  rentals: PartnerRentalRecommendationDto[];
  onBookRental: (rental: PublicRentalListingDto, item: RentalItemDto) => void;
}

export function classifyRentalFilter(category?: string): RentalFilterTab {
  if (!category) return "ALL";
  const upper = category.toUpperCase();
  if (upper.includes("MOTORBIKE") || upper === "BICYCLE") return "MOTORBIKE";
  if (upper.includes("CAR") || upper === "VEHICLE") return "CAR";
  return "ALL";
}

interface FlattenedRentalOption {
  rental: PublicRentalListingDto;
  item: RentalItemDto;
  estimatedTotal: number;
}

export function PartnerRentalPickerDialog({
  open,
  onOpenChange,
  destination,
  rentalDaysCount,
  rentals,
  onBookRental,
}: PartnerRentalPickerDialogProps) {
  const { locale, t } = useTranslation();
  const [filter, setFilter] = React.useState<RentalFilterTab>("ALL");

  const allOptions = React.useMemo<FlattenedRentalOption[]>(() => {
    const list: FlattenedRentalOption[] = [];
    const seen = new Set<string>();

    for (const entry of rentals) {
      const items =
        entry.rental.items && entry.rental.items.length > 0
          ? entry.rental.items.filter(
              (item) => item.active && item.totalInventory > 0 && item.pricePerDay > 0,
            )
          : entry.featuredItem
            ? [entry.featuredItem]
            : [];

      for (const item of items) {
        if (seen.has(item.id)) continue;
        seen.add(item.id);
        list.push({
          rental: entry.rental,
          item,
          estimatedTotal: item.pricePerDay * Math.max(1, rentalDaysCount),
        });
      }
    }

    return list.sort((a, b) => a.item.pricePerDay - b.item.pricePerDay);
  }, [rentals, rentalDaysCount]);

  const hasMotorbikes = React.useMemo(
    () => allOptions.some((o) => classifyRentalFilter(o.item.category) === "MOTORBIKE"),
    [allOptions],
  );
  const hasCars = React.useMemo(
    () => allOptions.some((o) => classifyRentalFilter(o.item.category) === "CAR"),
    [allOptions],
  );

  const visibleOptions = React.useMemo(() => {
    if (filter === "ALL") return allOptions;
    return allOptions.filter((o) => classifyRentalFilter(o.item.category) === filter);
  }, [allOptions, filter]);

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent
        className="max-w-xl rounded-3xl p-5 sm:p-6 max-h-[85vh] flex flex-col"
        data-testid="partner-rental-picker-dialog"
      >
        <DialogHeader className="pb-3 border-b border-border/60">
          <div className="flex items-center gap-2">
            <div className="flex size-8 items-center justify-center rounded-xl bg-emerald-500/10 text-emerald-600 dark:text-emerald-400 shrink-0">
              <Car className="size-4" />
            </div>
            <DialogTitle className="text-base sm:text-lg font-bold">
              {t("trip.partnerRecs.rentalPickerTitle", { destination })}
            </DialogTitle>
          </div>
          <DialogDescription className="text-xs leading-relaxed">
            {t("trip.partnerRecs.rentalPickerDesc", { days: rentalDaysCount })}
          </DialogDescription>

          {(hasMotorbikes || hasCars) && (
            <div className="flex items-center gap-1.5 pt-2">
              {(
                [
                  { id: "ALL", label: t("trip.partnerRecs.filterAll"), show: true },
                  {
                    id: "MOTORBIKE",
                    label: t("trip.partnerRecs.filterMotorbike"),
                    show: hasMotorbikes,
                  },
                  { id: "CAR", label: t("trip.partnerRecs.filterCar"), show: hasCars },
                ] as const
              )
                .filter((tab) => tab.show)
                .map((tab) => (
                  <button
                    key={tab.id}
                    type="button"
                    onClick={() => setFilter(tab.id)}
                    className={cn(
                      "h-7 rounded-full px-3 text-xs font-semibold transition-colors cursor-pointer",
                      filter === tab.id
                        ? "bg-foreground text-background"
                        : "bg-muted/70 text-muted-foreground hover:text-foreground",
                    )}
                  >
                    {tab.label}
                  </button>
                ))}
            </div>
          )}
        </DialogHeader>

        <div className="flex-1 overflow-y-auto space-y-3 py-3 pr-0.5">
          {visibleOptions.map(({ rental, item, estimatedTotal }) => {
            const thumb = item.thumbnailUrl || item.images?.[0];
            const isMotorbike = classifyRentalFilter(item.category) === "MOTORBIKE";

            return (
              <div
                key={item.id}
                data-testid={`partner-rental-card-${item.id}`}
                className="rounded-2xl border border-border/75 bg-card p-3.5 shadow-2xs transition-colors hover:border-border flex flex-col gap-3"
              >
                <div className="flex items-start gap-3">
                  <div className="size-16 sm:size-20 rounded-xl overflow-hidden bg-muted border border-border/50 shrink-0 flex items-center justify-center">
                    {thumb ? (
                      // eslint-disable-next-line @next/next/no-img-element
                      <img
                        src={thumb}
                        alt={item.name}
                        loading="lazy"
                        className="h-full w-full object-cover"
                      />
                    ) : isMotorbike ? (
                      <Bike className="size-6 text-muted-foreground/60" />
                    ) : (
                      <Car className="size-6 text-muted-foreground/60" />
                    )}
                  </div>

                  <div className="min-w-0 flex-1 space-y-1">
                    <div className="flex items-start justify-between gap-2">
                      <h4 className="text-sm font-bold text-foreground leading-snug line-clamp-1">
                        {item.name}
                      </h4>
                      {rental.verifiedPartner && (
                        <Badge
                          variant="outline"
                          className="shrink-0 rounded-full text-micro font-semibold gap-1 border-emerald-500/25 bg-emerald-500/10 text-emerald-700 dark:text-emerald-400"
                        >
                          <ShieldCheck className="size-3" />
                          <span>{t("trip.partnerRecs.verifiedPartner")}</span>
                        </Badge>
                      )}
                    </div>

                    <p className="text-xs font-medium text-muted-foreground truncate">
                      {rental.displayName}
                    </p>

                    <div className="flex flex-wrap items-center gap-1.5 pt-0.5">
                      {item.deliveryAvailable && (
                        <span className="inline-flex items-center gap-1 rounded-full border border-emerald-500/20 bg-emerald-500/5 px-2 py-0.5 text-micro font-medium text-emerald-700 dark:text-emerald-400">
                          <Truck className="size-2.5" />
                          {t("trip.partnerRecs.deliveryAvailable")}
                        </span>
                      )}
                      {rental.address && (
                        <span className="inline-flex items-center gap-1 text-micro text-muted-foreground truncate max-w-[240px]">
                          <MapPin className="size-3 shrink-0" />
                          <span className="truncate">{rental.address}</span>
                        </span>
                      )}
                    </div>
                  </div>
                </div>

                <div className="flex flex-wrap items-center justify-between gap-2 pt-2.5 border-t border-border/50">
                  <div>
                    <p className="text-sm font-bold text-foreground tabular-nums">
                      {t("trip.partnerRecs.pricePerDay", {
                        price: formatVndPrice(item.pricePerDay, locale),
                      })}
                    </p>
                    {rentalDaysCount > 1 && (
                      <p className="text-micro text-muted-foreground tabular-nums">
                        {t("trip.partnerRecs.estimatedDaysTotal", {
                          days: rentalDaysCount,
                          total: formatVndPrice(estimatedTotal, locale),
                        })}
                      </p>
                    )}
                  </div>

                  <Button
                    type="button"
                    size="sm"
                    data-testid={`partner-rental-book-btn-${item.id}`}
                    onClick={() => {
                      onOpenChange(false);
                      onBookRental(rental, item);
                    }}
                    className="h-8 rounded-full px-3.5 text-xs font-semibold cursor-pointer"
                  >
                    {t("trip.partnerRecs.bookVehicle")}
                  </Button>
                </div>
              </div>
            );
          })}
        </div>
      </DialogContent>
    </Dialog>
  );
}
