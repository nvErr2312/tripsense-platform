"use client";

import * as React from "react";
import type { PublicHotelListingDto } from "@/features/partner/types";
import { getBookableTripStays } from "../services/trip-management-api";

export interface UseBookableTripStaysOptions {
  tripId?: string | null;
  revision?: number | null;
  enabled?: boolean;
}

const EMPTY_BOOKABLE_STAYS: Record<string, PublicHotelListingDto> = {};

/**
 * Resolves itinerary items mapped to verified, active partner hotels with bookable inventory.
 * Fails closed to an empty map so third-party / unverified accommodations never show a booking CTA.
 */
export function useBookableTripStays({
  tripId,
  revision,
  enabled = true,
}: UseBookableTripStaysOptions): Record<string, PublicHotelListingDto> {
  const activeKey =
    tripId && enabled ? `${tripId}:${revision ?? "init"}` : null;
  const [resolvedState, setResolvedState] = React.useState<{
    key: string;
    items: Record<string, PublicHotelListingDto>;
  } | null>(null);
  const [refreshTick, setRefreshTick] = React.useState(0);

  React.useEffect(() => {
    if (!tripId || typeof window === "undefined") return;
    const handleUpdate = (event: Event) => {
      const detail = (event as CustomEvent<{ tripId?: string }>).detail;
      if (!detail?.tripId || detail.tripId === tripId) {
        setRefreshTick((n) => n + 1);
      }
    };
    window.addEventListener("tripsense:itinerary-updated", handleUpdate);
    return () => {
      window.removeEventListener("tripsense:itinerary-updated", handleUpdate);
    };
  }, [tripId]);

  React.useEffect(() => {
    if (
      !tripId ||
      !activeKey ||
      typeof getBookableTripStays !== "function"
    ) {
      return;
    }

    let cancelled = false;
    Promise.resolve(getBookableTripStays(tripId))
      .then((result) => {
        if (!cancelled) {
          setResolvedState({
            key: activeKey,
            items: result ?? EMPTY_BOOKABLE_STAYS,
          });
        }
      })
      .catch(() => {
        if (!cancelled) {
          setResolvedState({
            key: activeKey,
            items: EMPTY_BOOKABLE_STAYS,
          });
        }
      });

    return () => {
      cancelled = true;
    };
  }, [tripId, activeKey, refreshTick]);

  if (!activeKey || resolvedState?.key !== activeKey) {
    return EMPTY_BOOKABLE_STAYS;
  }

  return resolvedState.items;
}
