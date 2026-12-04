"use client";

import * as React from "react";
import {
  buildChatPlaceLookup,
  resolveAndHydrateChatPlace,
  toCanonicalDetailPlace,
  type OpenPlaceDetailTarget,
} from "@/components/chat/chat-place-resolver";
import type { TripPlace } from "@/features/place-actions/types";
import type { Place } from "@/features/places/types";
import type {
  ItineraryItemResponse,
  ItineraryResponse,
  TripResponse,
} from "../types";
import { getDestinationCenter } from "../utils/map";

export interface UseTripPlaceDetailResult {
  detailPlace: Place | null;
  isLoadingDetails: boolean;
  openItemDetail: (item: ItineraryItemResponse, knownPhotoUrl?: string) => void;
  openIdeaDetail: (idea: TripPlace, knownPhotoUrl?: string) => void;
  openMapPlaceDetail: (place: Place) => void;
  closeDetail: () => void;
}

/**
 * Reusable PlaceDetailOverlay controller for Trip Detail (`/trips/[tripId]`),
 * providing instant 0ms preview + cancellable background place hydration matching AI Planner.
 */
export function useTripPlaceDetail(
  trip: TripResponse | null,
  itinerary: ItineraryResponse | null,
): UseTripPlaceDetailResult {
  const [detailState, setDetailState] = React.useState<{
    place: Place;
    isLoading: boolean;
  } | null>(null);

  const abortControllerRef = React.useRef<AbortController | null>(null);
  const requestSeqRef = React.useRef(0);
  const detailsCacheRef = React.useRef<Map<string, Place>>(new Map());
  const photoCheckedAtCacheRef = React.useRef<Map<string, number>>(new Map());

  React.useEffect(() => {
    return () => {
      abortControllerRef.current?.abort();
    };
  }, []);

  const destinationName = trip?.destinationName;

  const openTarget = React.useCallback(
    async (target: OpenPlaceDetailTarget) => {
      abortControllerRef.current?.abort();
      const controller = new AbortController();
      abortControllerRef.current = controller;
      const requestSeq = ++requestSeqRef.current;

      const lookup = buildChatPlaceLookup({
        messages: [],
        itinerary,
      });

      const initialPlace = toCanonicalDetailPlace({
        ...target,
        lookup,
      });

      setDetailState({ place: initialPlace, isLoading: true });

      const destCoords = destinationName
        ? getDestinationCenter(destinationName)
        : null;

      try {
        const hydrated = await resolveAndHydrateChatPlace({
          initialPlace,
          destinationHint: destinationName,
          destinationCenter: destCoords
            ? { lat: destCoords[1], lng: destCoords[0] }
            : null,
          lookup,
          detailsCache: detailsCacheRef.current,
          photoCheckedAtCache: photoCheckedAtCacheRef.current,
          signal: controller.signal,
        });

        if (
          controller.signal.aborted ||
          requestSeqRef.current !== requestSeq
        ) {
          return;
        }

        if (hydrated) {
          setDetailState({ place: hydrated, isLoading: false });
          return;
        }
      } finally {
        if (
          !controller.signal.aborted &&
          requestSeqRef.current === requestSeq
        ) {
          setDetailState((prev) =>
            prev ? { ...prev, isLoading: false } : null,
          );
        }
      }
    },
    [itinerary, destinationName],
  );

  const openItemDetail = React.useCallback(
    (item: ItineraryItemResponse, knownPhotoUrl?: string) => {
      void openTarget({ item, knownPhotoUrl });
    },
    [openTarget],
  );

  const openIdeaDetail = React.useCallback(
    (idea: TripPlace, knownPhotoUrl?: string) => {
      void openTarget({
        placeIdHint: idea.placeRef,
        nameHint: idea.placeNameSnapshot,
        knownPhotoUrl,
      });
    },
    [openTarget],
  );

  const openMapPlaceDetail = React.useCallback(
    (place: Place) => {
      const matchingItem = itinerary?.days
        ?.flatMap((day) => day.items || [])
        .find((item) => item.id === place.id);
      if (matchingItem) {
        void openTarget({
          item: matchingItem,
          knownPhotoUrl: place.photos?.[0],
        });
        return;
      }
      void openTarget({ place, knownPhotoUrl: place.photos?.[0] });
    },
    [itinerary, openTarget],
  );

  const closeDetail = React.useCallback(() => {
    abortControllerRef.current?.abort();
    setDetailState(null);
  }, []);

  return {
    detailPlace: detailState?.place ?? null,
    isLoadingDetails: detailState?.isLoading ?? false,
    openItemDetail,
    openIdeaDetail,
    openMapPlaceDetail,
    closeDetail,
  };
}
