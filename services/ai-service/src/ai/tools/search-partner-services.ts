import { tool } from "ai";
import { z } from "zod";
import { config } from "../../config.js";

export interface PublicHotelListing {
  id: string;
  ownerUserId: string;
  displayName: string;
  address?: string | null;
  destination?: string | null;
  placeId?: string | null;
  checkInTime?: string | null;
  checkOutTime?: string | null;
  publicEmail?: string | null;
  publicPhone?: string | null;
  verifiedPartner: boolean;
  acceptingNew: boolean;
  badgeLabel?: string | null;
  propertyId?: string | null;
  hasDirectInventory: boolean;
  minPricePerNight?: number | null;
}

export interface RentalItemListing {
  id: string;
  businessId: string;
  name: string;
  category: string;
  subcategory?: string | null;
  description?: string | null;
  thumbnailUrl?: string | null;
  images?: string[] | null;
  pricePerDay: number;
  pricePerHour?: number | null;
  depositAmount?: number | null;
  depositPolicy?: string | null;
  totalInventory: number;
  deliveryAvailable: boolean;
  deliveryFee?: number | null;
  pickupOption?: string | null;
  active: boolean;
}

export interface PublicRentalListing {
  id: string;
  ownerUserId: string;
  displayName: string;
  address?: string | null;
  destination?: string | null;
  openingHours?: string | null;
  placeId?: string | null;
  publicEmail?: string | null;
  publicPhone?: string | null;
  verifiedPartner: boolean;
  acceptingNew: boolean;
  badgeLabel?: string | null;
  hasDirectInventory: boolean;
  minPricePerDay?: number | null;
  items?: RentalItemListing[] | null;
}

export interface RestaurantMenuItemListing {
  id?: string;
  name: string;
  category?: string | null;
  description?: string | null;
  imagePublicId?: string | null;
  imageUrl?: string | null;
  price: number;
  currency?: string | null;
  tags?: string[] | null;
  available: boolean;
  displayOrder: number;
}

export interface PublicRestaurantListing {
  id: string;
  ownerUserId?: string;
  displayName: string;
  address?: string | null;
  destination?: string | null;
  openingHours?: string | null;
  placeId?: string | null;
  cuisineTags?: string[] | null;
  menu?: RestaurantMenuItemListing[] | null;
  publicEmail?: string | null;
  publicPhone?: string | null;
  verifiedPartner?: boolean;
  acceptingNew?: boolean;
  badgeLabel?: string | null;
}

export interface PartnerStayCardItem {
  hotel: PublicHotelListing;
  photoUrl: string | null;
  estimatedTripTotal: number | null;
}

export interface PartnerRentalCardItem {
  rental: PublicRentalListing;
  featuredItem: RentalItemListing;
  estimatedTripTotal: number | null;
}

export interface PartnerRestaurantCardItem {
  restaurant: PublicRestaurantListing;
  featuredDishes: RestaurantMenuItemListing[];
  minDishPrice: number | null;
  maxDishPrice: number | null;
}

export interface SearchPartnerServicesOutput {
  destination: string;
  kind: "HOTEL" | "RENTAL" | "RESTAURANT" | "BOTH" | "ALL";
  nightsCount: number;
  rentalDaysCount: number;
  hotels: PartnerStayCardItem[];
  rentals: PartnerRentalCardItem[];
  restaurants: PartnerRestaurantCardItem[];
}

export function foldVietnameseText(raw?: string | null): string {
  if (!raw) return "";
  return raw
    .normalize("NFD")
    .replace(/[\u0300-\u036f]/g, "")
    .replace(/đ/g, "d")
    .replace(/Đ/g, "d")
    .toLowerCase()
    .trim();
}

export function matchesPartnerDestination(
  requestedDestination: string,
  listingDestination?: string | null,
  listingAddress?: string | null,
  listingName?: string | null
): boolean {
  const foldedTarget = foldVietnameseText(requestedDestination);
  if (foldedTarget.length < 2) return false;
  const foldedDest = foldVietnameseText(listingDestination);
  if (
    foldedDest &&
    (foldedDest.includes(foldedTarget) || foldedTarget.includes(foldedDest))
  ) {
    return true;
  }
  if (foldVietnameseText(listingAddress).includes(foldedTarget)) {
    return true;
  }
  return foldVietnameseText(listingName).includes(foldedTarget);
}

function matchesVehicleFilter(
  category: string | undefined,
  requested?: string
): boolean {
  if (!requested) return true;
  const actual = (category || "").toUpperCase();
  const target = requested.toUpperCase();
  if (target === "MOTORBIKE") {
    return actual.includes("MOTORBIKE") || actual === "BICYCLE";
  }
  if (target === "CAR") {
    return actual.includes("CAR") || actual === "VEHICLE";
  }
  return actual === target;
}

function matchesCuisineQuery(
  restaurant: PublicRestaurantListing,
  cuisineQuery?: string
): boolean {
  const foldedQuery = foldVietnameseText(cuisineQuery);
  if (foldedQuery.length < 2) return true;
  if (foldVietnameseText(restaurant.displayName).includes(foldedQuery)) {
    return true;
  }
  if (
    (restaurant.cuisineTags ?? []).some((tag) =>
      foldVietnameseText(tag).includes(foldedQuery)
    )
  ) {
    return true;
  }
  return (restaurant.menu ?? []).some(
    (dish) =>
      dish &&
      dish.available !== false &&
      (foldVietnameseText(dish.name).includes(foldedQuery) ||
        foldVietnameseText(dish.category).includes(foldedQuery) ||
        (dish.tags ?? []).some((tag) =>
          foldVietnameseText(tag).includes(foldedQuery)
        ))
  );
}

function hasValidDishPhoto(dish: RestaurantMenuItemListing): boolean {
  return typeof dish.imageUrl === "string" && /^https?:\/\//i.test(dish.imageUrl.trim());
}

function computeTripCounts(when?: {
  startDate?: string;
  endDate?: string;
  durationDays?: number;
}): { nightsCount: number; rentalDaysCount: number } {
  if (when?.startDate && when?.endDate) {
    const startMs = Date.parse(`${when.startDate.slice(0, 10)}T00:00:00Z`);
    const endMs = Date.parse(`${when.endDate.slice(0, 10)}T00:00:00Z`);
    if (!Number.isNaN(startMs) && !Number.isNaN(endMs) && endMs >= startMs) {
      const diffDays = Math.round((endMs - startMs) / 86400000);
      return {
        nightsCount: Math.max(1, diffDays),
        rentalDaysCount: Math.max(1, diffDays + 1),
      };
    }
  }
  if (when?.durationDays && when.durationDays > 0) {
    const days = Math.min(30, Math.max(1, Math.round(when.durationDays)));
    return {
      nightsCount: Math.max(1, days - 1),
      rentalDaysCount: days,
    };
  }
  return { nightsCount: 1, rentalDaysCount: 1 };
}

async function fetchJsonSafe<T>(
  fetchImpl: typeof fetch,
  url: string,
  init?: RequestInit,
  timeoutMs = 4000
): Promise<T | null> {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), timeoutMs);
  try {
    const res = await fetchImpl(url, { ...init, signal: controller.signal });
    if (!res.ok) return null;
    return (await res.json()) as T;
  } catch {
    return null;
  } finally {
    clearTimeout(timer);
  }
}

async function hydrateHotelPhotos(
  fetchImpl: typeof fetch,
  placeIds: string[]
): Promise<Record<string, string>> {
  const uniqueIds = Array.from(new Set(placeIds.filter(Boolean)));
  if (uniqueIds.length === 0) return {};

  const payload = await fetchJsonSafe<{
    data?: Record<string, { primaryPhoto?: { url?: string }; photoUrl?: string }>;
  }>(
    fetchImpl,
    `${config.placeServiceUrl}/api/places/batch-snapshots`,
    {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ ids: uniqueIds, includePhotos: true }),
    },
    2500
  );

  const map: Record<string, string> = {};
  const records = payload?.data;
  if (records && typeof records === "object") {
    for (const [id, place] of Object.entries(records)) {
      const url = place?.primaryPhoto?.url || place?.photoUrl;
      if (typeof url === "string" && /^https?:\/\//i.test(url)) {
        map[id] = url;
      }
    }
  }
  return map;
}

export function getSearchPartnerStaysAndRentalsTool({
  destinationHint,
  whenHint,
  fetchImpl = fetch,
}: {
  destinationHint?: () => string | undefined;
  whenHint?: () =>
    | { startDate?: string; endDate?: string; durationDays?: number }
    | undefined;
  fetchImpl?: typeof fetch;
}) {
  return tool({
    description:
      "Search real bookable TripSense partner hotels (stays), vehicle rentals (motorbike/car), and partner restaurants (with menu & direct table reservation) available at a destination. Never invent prices, menus, or availability; use this tool when the user asks for bookable hotels, rooms, vehicle rentals, or bookable restaurants/menus.",
    inputSchema: z.object({
      destination: z
        .string()
        .min(2)
        .describe("Destination city or area (e.g. 'Đà Nẵng', 'Hà Nội', 'Phú Quốc')"),
      kind: z
        .enum(["HOTEL", "RENTAL", "RESTAURANT", "BOTH", "ALL"])
        .default("BOTH")
        .describe(
          "Which partner verticals to search: HOTEL stays, RENTAL vehicles, RESTAURANT dining/table booking, BOTH (hotels + rentals), or ALL (hotels + rentals + restaurants)"
        ),
      maxPricePerUnit: z
        .number()
        .positive()
        .optional()
        .describe(
          "Optional maximum price per night (hotel), per day (rental), or minimum dish price (restaurant) in VND"
        ),
      vehicleCategory: z
        .enum([
          "MOTORBIKE",
          "CAR",
          "MOTORBIKE_SCOOTER",
          "MOTORBIKE_MANUAL",
          "CAR_4_SEATS",
          "CAR_7_SEATS",
          "BICYCLE",
        ])
        .optional()
        .describe("Optional vehicle category filter when searching rentals"),
      cuisineQuery: z
        .string()
        .optional()
        .describe(
          "Optional cuisine or dish keyword when searching restaurants (e.g. 'hải sản', 'lẩu', 'BBQ', 'chay')"
        ),
    }),
    execute: async (input): Promise<SearchPartnerServicesOutput> => {
      const destination = (input.destination || destinationHint?.() || "").trim();
      const { nightsCount, rentalDaysCount } = computeTripCounts(whenHint?.());

      if (destination.length < 2) {
        return {
          destination,
          kind: input.kind,
          nightsCount,
          rentalDaysCount,
          hotels: [],
          rentals: [],
          restaurants: [],
        };
      }

      const wantHotels =
        input.kind === "HOTEL" || input.kind === "BOTH" || input.kind === "ALL";
      const wantRentals =
        input.kind === "RENTAL" || input.kind === "BOTH" || input.kind === "ALL";
      const wantRestaurants =
        input.kind === "RESTAURANT" || input.kind === "ALL";

      const [hotelEnvelope, rentalEnvelope, restaurantEnvelope] = await Promise.all([
        wantHotels
          ? fetchJsonSafe<{ data?: PublicHotelListing[] }>(
              fetchImpl,
              `${config.tripServiceUrl}/api/public/hotels?query=${encodeURIComponent(destination)}`
            )
          : Promise.resolve(null),
        wantRentals
          ? fetchJsonSafe<{ data?: PublicRentalListing[] }>(
              fetchImpl,
              `${config.tripServiceUrl}/api/public/rentals?query=${encodeURIComponent(destination)}&onlyAccepting=true`
            )
          : Promise.resolve(null),
        wantRestaurants
          ? fetchJsonSafe<{ data?: PublicRestaurantListing[] }>(
              fetchImpl,
              `${config.tripServiceUrl}/api/public/restaurants?query=${encodeURIComponent(destination)}`
            )
          : Promise.resolve(null),
      ]);

      const rawHotels = Array.isArray(hotelEnvelope?.data) ? hotelEnvelope.data : [];
      const eligibleHotels = rawHotels
        .filter((h) => {
          if (!h || !h.acceptingNew || !h.hasDirectInventory) return false;
          if (typeof h.minPricePerNight !== "number" || h.minPricePerNight <= 0) {
            return false;
          }
          if (
            !matchesPartnerDestination(
              destination,
              h.destination,
              h.address,
              h.displayName
            )
          ) {
            return false;
          }
          if (
            input.maxPricePerUnit &&
            h.minPricePerNight > input.maxPricePerUnit
          ) {
            return false;
          }
          return true;
        })
        .sort((a, b) => {
          if (a.verifiedPartner !== b.verifiedPartner) {
            return a.verifiedPartner ? -1 : 1;
          }
          return (a.minPricePerNight ?? 0) - (b.minPricePerNight ?? 0);
        })
        .slice(0, 4);

      const hotelPhotoMap = await hydrateHotelPhotos(
        fetchImpl,
        eligibleHotels
          .map((h) => h.placeId?.trim() || "")
          .filter((id) => Boolean(id))
      );

      const hotels: PartnerStayCardItem[] = eligibleHotels.map((hotel) => ({
        hotel,
        photoUrl: hotel.placeId ? hotelPhotoMap[hotel.placeId.trim()] ?? null : null,
        estimatedTripTotal:
          typeof hotel.minPricePerNight === "number"
            ? Math.round(hotel.minPricePerNight * nightsCount)
            : null,
      }));

      const rawRentals = Array.isArray(rentalEnvelope?.data)
        ? rentalEnvelope.data
        : [];
      const rentals: PartnerRentalCardItem[] = [];
      for (const rental of rawRentals) {
        if (!rental || !rental.acceptingNew || !rental.hasDirectInventory) {
          continue;
        }
        if (
          !matchesPartnerDestination(
            destination,
            rental.destination,
            rental.address,
            rental.displayName
          )
        ) {
          continue;
        }
        const activeItems = (rental.items ?? [])
          .filter(
            (item) =>
              item &&
              item.active &&
              item.totalInventory > 0 &&
              typeof item.pricePerDay === "number" &&
              item.pricePerDay > 0 &&
              matchesVehicleFilter(item.category, input.vehicleCategory) &&
              (!input.maxPricePerUnit || item.pricePerDay <= input.maxPricePerUnit)
          )
          .sort((a, b) => {
            if (a.pricePerDay !== b.pricePerDay) {
              return a.pricePerDay - b.pricePerDay;
            }
            return a.deliveryAvailable === b.deliveryAvailable
              ? 0
              : a.deliveryAvailable
                ? -1
                : 1;
          });

        const featuredItem = activeItems[0];
        if (!featuredItem) continue;

        rentals.push({
          rental,
          featuredItem,
          estimatedTripTotal: Math.round(
            featuredItem.pricePerDay * rentalDaysCount
          ),
        });
      }

      rentals.sort((a, b) => {
        if (a.rental.verifiedPartner !== b.rental.verifiedPartner) {
          return a.rental.verifiedPartner ? -1 : 1;
        }
        return a.featuredItem.pricePerDay - b.featuredItem.pricePerDay;
      });

      const rawRestaurants = Array.isArray(restaurantEnvelope?.data)
        ? restaurantEnvelope.data
        : [];
      const restaurants: PartnerRestaurantCardItem[] = [];
      for (const restaurant of rawRestaurants) {
        if (!restaurant || restaurant.acceptingNew === false) continue;
        if (
          !matchesPartnerDestination(
            destination,
            restaurant.destination,
            restaurant.address,
            restaurant.displayName
          )
        ) {
          continue;
        }
        if (!matchesCuisineQuery(restaurant, input.cuisineQuery)) {
          continue;
        }
        const availableMenu = (restaurant.menu ?? []).filter(
          (dish) => dish && dish.available !== false
        );
        const positivePrices = availableMenu
          .map((dish) => dish.price)
          .filter((price): price is number => typeof price === "number" && price > 0);
        const minDishPrice =
          positivePrices.length > 0 ? Math.min(...positivePrices) : null;
        const maxDishPrice =
          positivePrices.length > 0 ? Math.max(...positivePrices) : null;

        if (
          input.maxPricePerUnit &&
          minDishPrice != null &&
          minDishPrice > input.maxPricePerUnit
        ) {
          continue;
        }

        const featuredDishes = [...availableMenu]
          .sort((a, b) => {
            const aPhoto = hasValidDishPhoto(a) ? 0 : 1;
            const bPhoto = hasValidDishPhoto(b) ? 0 : 1;
            if (aPhoto !== bPhoto) return aPhoto - bPhoto;
            return (a.displayOrder ?? 0) - (b.displayOrder ?? 0);
          })
          .slice(0, 3);

        restaurants.push({
          restaurant,
          featuredDishes,
          minDishPrice,
          maxDishPrice,
        });
      }

      restaurants.sort((a, b) => {
        const aVerified = a.restaurant.verifiedPartner ? 1 : 0;
        const bVerified = b.restaurant.verifiedPartner ? 1 : 0;
        if (aVerified !== bVerified) return bVerified - aVerified;
        const aPhotos = a.featuredDishes.filter(hasValidDishPhoto).length;
        const bPhotos = b.featuredDishes.filter(hasValidDishPhoto).length;
        if (aPhotos !== bPhotos) return bPhotos - aPhotos;
        if (a.featuredDishes.length !== b.featuredDishes.length) {
          return b.featuredDishes.length - a.featuredDishes.length;
        }
        return (a.minDishPrice ?? Number.MAX_SAFE_INTEGER) - (b.minDishPrice ?? Number.MAX_SAFE_INTEGER);
      });

      return {
        destination,
        kind: input.kind,
        nightsCount,
        rentalDaysCount,
        hotels,
        rentals: rentals.slice(0, 4),
        restaurants: restaurants.slice(0, 4),
      };
    },
  });
}
