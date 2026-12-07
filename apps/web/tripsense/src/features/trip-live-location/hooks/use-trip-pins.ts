"use client";

import * as React from "react";
import { getPlaceBatchSnapshots, searchPlaces } from "@/features/places/services/places-api";
import type { Place } from "@/features/places/types";
import { getPlacePhotoUrl } from "@/features/places/utils/place-photo";
import { resolveItemPlaceKey } from "@/features/trip-management/hooks/use-itinerary-place-photos";
import type { ItineraryItemResponse, ItineraryResponse } from "@/features/trip-management/types";
import { findDestinationCenter } from "@/features/trip-management/utils/map";
import { chosenDays, hasPlace, isNear, type TripPin } from "../utils/trip-pins";

const CONCURRENCY = 3;

interface Found {
  lat: number | null;
  lng: number | null;
  photoUrl: string | null;
  rating: number | null;
  isCafe: boolean;
}

const plain = (text: string) =>
  text
    .toLowerCase()
    .normalize("NFD")
    .replace(/[̀-ͯ]/g, "")
    .replace(/đ/g, "d")
    .replace(/\s+/g, "");

/** A hit found by name is trusted only when it is in the destination. */
function isInDestination(place: Place, destination: string): boolean {
  const center = findDestinationCenter(destination);
  if (center && place.location) return isNear(center, place.location);
  const wanted = plain(destination.split(",")[0]);
  return wanted !== "" && plain(`${place.city ?? ""} ${place.address ?? ""}`).includes(wanted);
}

async function lookUp(
  item: ItineraryItemResponse,
  destination: string,
  snapshots: Record<string, Place>,
  signal: AbortSignal,
): Promise<Found> {
  const key = resolveItemPlaceKey(item);
  const place: Place | undefined = key ? snapshots[key] : undefined;
  const name = (item.placeNameSnapshot || item.title).trim();
  let hit: Place | undefined;
  // Search by name when the stored copy has no photo, as the itinerary does.
  if (!(place && getPlacePhotoUrl(place)) && name) {
    const found = (await searchPlaces({ q: `${name} ${destination}`.trim(), limit: 1, signal })).data?.[0];
    if (found && isInDestination(found, destination)) hit = found;
  }
  return {
    lat: item.latSnapshot ?? place?.location?.lat ?? hit?.location?.lat ?? null,
    lng: item.lngSnapshot ?? place?.location?.lng ?? hit?.location?.lng ?? null,
    photoUrl: (place && getPlacePhotoUrl(place)) || (hit ? getPlacePhotoUrl(hit) : null),
    rating: place?.rating ?? hit?.rating ?? null,
    isCafe: (place ?? hit)?.categories?.some((kind) => /cafe|coffee/i.test(kind)) ?? false,
  };
}

/**
 * The places of the chosen days, with how many of them have no position. Each item is looked up
 * once; a failed lookup is silent and may be tried again the next time the days are chosen.
 */
export function useTripPins({
  itinerary,
  destinationName,
  choice,
}: {
  itinerary: ItineraryResponse | null;
  destinationName: string;
  choice: string;
}) {
  const [found, setFound] = React.useState<Record<string, Found>>({});
  const done = React.useRef(new Set<string>());

  const wanted = React.useMemo(
    () =>
      itinerary
        ? chosenDays(itinerary, choice).flatMap((day) =>
            day.items.filter(hasPlace).map((item, index) => ({ item, day, order: index + 1 })),
          )
        : [],
    [itinerary, choice],
  );

  React.useEffect(() => {
    const missing = wanted.map((entry) => entry.item).filter((item) => !done.current.has(item.id));
    if (missing.length === 0) return;
    const controller = new AbortController();

    void (async () => {
      const ids = missing.map(resolveItemPlaceKey).filter((id): id is string => Boolean(id));
      const snapshots = ids.length
        ? await getPlaceBatchSnapshots(ids, true, controller.signal).catch(() => ({}))
        : {};
      for (let i = 0; i < missing.length; i += CONCURRENCY) {
        if (controller.signal.aborted) return;
        const results = await Promise.all(
          missing.slice(i, i + CONCURRENCY).map(async (item) => {
            try {
              const value = await lookUp(item, destinationName, snapshots, controller.signal);
              return [item.id, value, true] as const;
            } catch {
              const fallback = {
                lat: item.latSnapshot,
                lng: item.lngSnapshot,
                photoUrl: null,
                rating: null,
                isCafe: false,
              };
              return [item.id, fallback, false] as const;
            }
          }),
        );
        if (controller.signal.aborted) return;
        // Marked only once the answer is kept, so an aborted lookup is asked again.
        results.forEach(([id, , ok]) => ok && done.current.add(id));
        setFound((previous) => ({ ...previous, ...Object.fromEntries(results.map(([id, value]) => [id, value])) }));
      }
    })();

    return () => controller.abort();
  }, [wanted, destinationName]);

  return React.useMemo(() => {
    const pins: TripPin[] = [];
    let unplaced = 0;
    let pending = 0;
    for (const { item, day, order } of wanted) {
      const value = found[item.id];
      if (!value) {
        pending += 1;
      } else if (value.lat === null || value.lng === null) {
        unplaced += 1;
      } else {
        pins.push({
          itemId: item.id,
          dayNumber: day.dayNumber,
          order,
          title: item.title,
          type: item.type,
          rating: value.rating,
          isCafe: value.isCafe,
          time: item.startTime?.slice(0, 5) ?? null,
          lat: value.lat,
          lng: value.lng,
          photoUrl: value.photoUrl,
        });
      }
    }
    return { pins, unplaced, pending };
  }, [wanted, found]);
}
