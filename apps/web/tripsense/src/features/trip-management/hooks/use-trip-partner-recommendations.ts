"use client";

import * as React from "react";
import { useAuthStore } from "@/features/auth/store/use-auth-store";
import { getPlaceBatchSnapshots } from "@/features/places/services/places-api";
import { getPlacePhotoUrl } from "@/features/places/utils/place-photo";
import { BOOKING_ACTIVITY_CHANGED_EVENT } from "@/features/reservations/services/reservations-activity-api";
import { getTripPartnerRecommendations } from "../services/trip-management-api";
import type { PublicRestaurantListingDto } from "@/features/partner/types";
import type {
  PartnerHotelRecommendationDto,
  PartnerRentalRecommendationDto,
  PartnerRestaurantRecommendationDto,
  TripPartnerRecommendationsResponse,
} from "../types";

export interface UseTripPartnerRecommendationsResult {
  data: TripPartnerRecommendationsResponse | null;
  hotels: PartnerHotelRecommendationDto[];
  rentals: PartnerRentalRecommendationDto[];
  restaurants: PartnerRestaurantRecommendationDto[];
  bookableRestaurantsByItemId: Record<string, PublicRestaurantListingDto>;
  hotelPhotoUrls: Record<string, string>;
  nightsCount: number;
  rentalDaysCount: number;
  loading: boolean;
  refetch: () => void;
}

const EMPTY_HOTELS: PartnerHotelRecommendationDto[] = [];
const EMPTY_RENTALS: PartnerRentalRecommendationDto[] = [];
const EMPTY_RESTAURANTS: PartnerRestaurantRecommendationDto[] = [];
const EMPTY_BOOKABLE_RESTAURANTS: Record<string, PublicRestaurantListingDto> = {};

export function useTripPartnerRecommendations({
  tripId,
  revision,
  enabled = true,
}: {
  tripId?: string | null;
  revision?: number | null;
  enabled?: boolean;
}): UseTripPartnerRecommendationsResult {
  const isAuthenticated = useAuthStore((state) => state.isAuthenticated);
  const [refreshTick, setRefreshTick] = React.useState(0);
  const activeKey =
    tripId && enabled && isAuthenticated
      ? `${tripId}:${revision ?? 0}:${refreshTick}`
      : null;

  const [state, setState] = React.useState<{
    key: string;
    data: TripPartnerRecommendationsResponse | null;
    hotelPhotoUrls: Record<string, string>;
  } | null>(null);

  const refetch = React.useCallback(() => {
    setRefreshTick((n) => n + 1);
  }, []);

  React.useEffect(() => {
    if (typeof window === "undefined") return;
    const handleChanged = () => setRefreshTick((n) => n + 1);
    window.addEventListener(BOOKING_ACTIVITY_CHANGED_EVENT, handleChanged);
    return () => {
      window.removeEventListener(BOOKING_ACTIVITY_CHANGED_EVENT, handleChanged);
    };
  }, []);

  React.useEffect(() => {
    if (!tripId || !activeKey) return;
    if (typeof getTripPartnerRecommendations !== "function") return;

    let cancelled = false;
    const controller = new AbortController();

    Promise.resolve(getTripPartnerRecommendations(tripId))
      .then(async (res) => {
        if (cancelled) return;
        const photoUrls: Record<string, string> = {};
        const placeIds = Array.from(
          new Set(
            (res?.hotels ?? [])
              .map((h) => h.hotel.placeId?.trim())
              .filter((id): id is string => Boolean(id)),
          ),
        );

        if (placeIds.length > 0 && typeof getPlaceBatchSnapshots === "function") {
          try {
            const snapshots = await getPlaceBatchSnapshots(
              placeIds,
              true,
              controller.signal,
            );
            for (const entry of res?.hotels ?? []) {
              const pid = entry.hotel.placeId?.trim();
              if (!pid) continue;
              const snap = snapshots[pid];
              const url = snap ? getPlacePhotoUrl(snap) : null;
              if (url) {
                photoUrls[entry.hotel.id] = url;
              }
            }
          } catch {
            // Non-critical photo hydration failure; cards render clean fallback icon
          }
        }

        if (!cancelled) {
          setState({ key: activeKey, data: res ?? null, hotelPhotoUrls: photoUrls });
        }
      })
      .catch(() => {
        if (!cancelled) {
          setState({ key: activeKey, data: null, hotelPhotoUrls: {} });
        }
      });

    return () => {
      cancelled = true;
      controller.abort();
    };
  }, [tripId, activeKey]);

  const isCurrent = Boolean(activeKey && state?.key === activeKey);
  const data = isCurrent ? (state?.data ?? null) : null;

  return {
    data,
    hotels: data?.hotels ?? EMPTY_HOTELS,
    rentals: data?.rentals ?? EMPTY_RENTALS,
    restaurants: data?.restaurants ?? EMPTY_RESTAURANTS,
    bookableRestaurantsByItemId:
      data?.bookableRestaurantsByItemId ?? EMPTY_BOOKABLE_RESTAURANTS,
    hotelPhotoUrls: isCurrent ? (state?.hotelPhotoUrls ?? {}) : {},
    nightsCount: data?.nightsCount ?? 1,
    rentalDaysCount: data?.rentalDaysCount ?? 1,
    loading: Boolean(activeKey && !isCurrent),
    refetch,
  };
}
