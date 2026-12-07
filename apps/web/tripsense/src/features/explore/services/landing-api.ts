import { apiClient } from "@/services/api-client";
import type { ApiResponse } from "@/features/auth";
import type { Place } from "@/features/places";
import { normalizePlace } from "@/features/places/services/places-api";
import {
  approvedPhotoGallery,
  isApprovedMediaHost,
} from "@/features/places/utils/approved-photo";
import type {
  SocialPost,
  SocialPostPageResponse,
} from "@/features/social-post/types";
import type {
  LandingCategoryGroup,
  LandingDestinationPreset,
  LandingDiscoveryCategory,
} from "../types/landing";

export const LANDING_DESTINATION_PRESETS: LandingDestinationPreset[] = [
  {
    id: "danang",
    name: "Đà Nẵng",
    lat: 16.0544,
    lng: 108.2022,
    radiusMeters: 35000,
  },
];

const LANDING_CATEGORIES: LandingDiscoveryCategory[] = [
  "ATTRACTION",
  "FOOD",
  "CAFE",
  "STAY",
];

interface PlaceCategoryBatchResponse {
  groups?: LandingCategoryGroup[];
}

function isSafeHttpsUrl(value: string | null | undefined): value is string {
  if (!value) return false;
  try {
    const parsed = new URL(value);
    return parsed.protocol === "https:" && !parsed.username && !parsed.password;
  } catch {
    return false;
  }
}

/**
 * Extracts verified, rights-approved photo URLs from `place.media` (Cloudinary)
 * or `primaryPhoto` / `photoGallery` / `photos`. Never synthesizes stock URLs.
 */
export function getLandingPlacePhotoUrl(
  place: Partial<Place> | null | undefined,
): string | null {
  if (!place) return null;

  const mediaCandidates: string[] = [];
  if (place.media?.state === "READY") {
    if (isSafeHttpsUrl(place.media.primary?.url)) {
      mediaCandidates.push(place.media.primary.url);
    }
    for (const item of place.media.gallery ?? []) {
      if (isSafeHttpsUrl(item?.url)) {
        mediaCandidates.push(item.url);
      }
    }
  }

  for (const url of mediaCandidates) {
    try {
      const host = new URL(url).hostname;
      if (isApprovedMediaHost(host)) {
        return url;
      }
    } catch {
      // Ignore malformed candidate
    }
  }

  const gallery = approvedPhotoGallery(
    place.photoGallery,
    place.primaryPhoto,
    place.photos,
  );
  return gallery[0]?.url ?? null;
}

/**
 * Normalizes a Place snapshot so `PlaceDetailModal` / `PlacePhotoGallery`
 * also renders durable `place.media` URLs.
 */
export function hydratePlaceWithMediaPhotos(raw: Place): Place {
  const normalized = normalizePlace(raw);
  const mediaUrls: string[] = [];
  if (normalized.media?.state === "READY") {
    if (isSafeHttpsUrl(normalized.media.primary?.url)) {
      mediaUrls.push(normalized.media.primary.url);
    }
    for (const asset of normalized.media.gallery ?? []) {
      if (isSafeHttpsUrl(asset?.url)) {
        mediaUrls.push(asset.url);
      }
    }
  }

  const existingPhotos = Array.isArray(normalized.photos)
    ? normalized.photos
    : [];
  const mergedPhotos = Array.from(new Set([...mediaUrls, ...existingPhotos]));

  return {
    ...normalized,
    photos: mergedPhotos,
  };
}

function hotnessScore(place: Place): number {
  const rating = typeof place.rating === "number" ? place.rating : 0;
  const reviews =
    typeof place.userRatingCount === "number" && place.userRatingCount > 0
      ? place.userRatingCount
      : 0;
  return rating * Math.log10(reviews + 10);
}

function isDaNangPlace(place: Place): boolean {
  const cityAndAddress = `${place.city ?? ""} ${place.address ?? ""}`.toLowerCase();
  const addressOnly = (place.address ?? "").toLowerCase();
  const isDaNang =
    cityAndAddress.includes("đà nẵng") || cityAndAddress.includes("da nang");
  const isOtherCityAddress =
    addressOnly.includes("hội an") ||
    addressOnly.includes("hoi an") ||
    addressOnly.includes("quảng nam") ||
    addressOnly.includes("quang nam") ||
    addressOnly.includes("huế") ||
    addressOnly.includes("thừa thiên");
  return isDaNang && !isOtherCityAddress;
}

export function rankHotPlaces(groups: LandingCategoryGroup[]): Place[] {
  const byId = new Map<string, Place>();

  for (const group of groups) {
    for (const rawPlace of group.places ?? []) {
      const place = hydratePlaceWithMediaPhotos(rawPlace);
      if (!place.id || byId.has(place.id)) continue;
      byId.set(place.id, place);
    }
  }

  const all = Array.from(byId.values());
  const daNangOnly = all.filter(isDaNangPlace);
  const candidates = daNangOnly.length >= 6 ? daNangOnly : all;

  return candidates.sort((a, b) => {
    const photoA = getLandingPlacePhotoUrl(a) ? 1 : 0;
    const photoB = getLandingPlacePhotoUrl(b) ? 1 : 0;
    if (photoA !== photoB) return photoB - photoA;

    const scoreDiff = hotnessScore(b) - hotnessScore(a);
    if (Math.abs(scoreDiff) > 1e-6) return scoreDiff;

    const countA = typeof a.userRatingCount === "number" ? a.userRatingCount : 0;
    const countB = typeof b.userRatingCount === "number" ? b.userRatingCount : 0;
    return countB - countA;
  });
}

async function queryCategoryBatch(
  preset: LandingDestinationPreset,
  mediaReadyOnly: boolean,
  signal?: AbortSignal,
): Promise<LandingCategoryGroup[]> {
  const response = await apiClient<ApiResponse<PlaceCategoryBatchResponse>>(
    "/api/places/recommendations/categories",
    {
      method: "POST",
      skipAuth: true,
      signal,
      body: JSON.stringify({
        lat: preset.lat,
        lng: preset.lng,
        radiusMeters: preset.radiusMeters,
        categories: LANDING_CATEGORIES,
        targetPerCategory: 6,
        allowExternalRefresh: false,
        mediaReadyOnly,
      }),
    },
  );

  return Array.isArray(response?.data?.groups) ? response.data.groups : [];
}

/**
 * Fetches hot places from TripSense's local MongoDB catalog (`place-service`)
 * centered on Đà Nẵng without external provider refresh (`allowExternalRefresh: false`).
 */
export async function fetchLandingHotPlaces(
  signal?: AbortSignal,
): Promise<{ places: Place[]; groups: LandingCategoryGroup[] }> {
  const groups: LandingCategoryGroup[] = await queryCategoryBatch(
    LANDING_DESTINATION_PRESETS[0],
    false,
    signal,
  );

  return {
    places: rankHotPlaces(groups),
    groups: groups.map((g) => ({
      ...g,
      places: (g.places ?? []).map(hydratePlaceWithMediaPhotos),
    })),
  };
}

/**
 * Fetches public community posts / shared trips from `social-service`.
 */
export async function fetchLandingCommunityPosts(
  size = 6,
  signal?: AbortSignal,
): Promise<SocialPost[]> {
  const response = await apiClient<ApiResponse<SocialPostPageResponse>>(
    `/api/social/posts?type=ALL&page=0&size=${size}`,
    {
      method: "GET",
      skipAuth: true,
      signal,
    },
  );

  const items = response?.data?.items;
  return Array.isArray(items)
    ? items.filter((post) => !post.visibility || post.visibility === "PUBLIC")
    : [];
}

export function pickSafeDisplayImageUrl(
  url: string | null | undefined,
): string | null {
  if (!isSafeHttpsUrl(url)) return null;
  try {
    const parsed = new URL(url);
    if (
      isApprovedMediaHost(parsed.hostname) ||
      parsed.hostname === "images.unsplash.com"
    ) {
      return parsed.toString();
    }
    return null;
  } catch {
    return null;
  }
}

