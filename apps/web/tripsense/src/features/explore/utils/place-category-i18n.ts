const PLACE_CATEGORY_KEY_MAP: Record<string, string> = {
  amusement_park: "amusementPark",
  bakery: "bakery",
  bar: "bar",
  beach: "beach",
  buddhist_temple: "buddhistTemple",
  cafe: "cafe",
  campground: "campground",
  church: "church",
  coffee_shop: "cafe",
  discovery_spot: "discoverySpot",
  establishment: "establishment",
  food: "food",
  heritage: "heritage",
  hindu_temple: "temple",
  historical_landmark: "landmark",
  homestay: "homestay",
  hotel: "hotel",
  landmark: "landmark",
  lodging: "hotel",
  market: "shopping",
  museum: "museum",
  national_park: "park",
  night_club: "bar",
  pagoda: "temple",
  park: "park",
  place_of_worship: "placeOfWorship",
  point_of_interest: "pointOfInterest",
  resort: "hotel",
  resort_hotel: "hotel",
  restaurant: "restaurant",
  shopping_mall: "shopping",
  spa: "spa",
  temple: "temple",
  tourist_attraction: "touristAttraction",
  "dia_diem_kham_pha": "discoverySpot",
};

function normalizeCategoryKey(raw: string): string {
  return raw
    .trim()
    .toLowerCase()
    .replace(/đ/g, "d")
    .normalize("NFD")
    .replace(/[\u0300-\u036f]/g, "")
    .replace(/[^a-z0-9]+/g, "_")
    .replace(/^_+|_+$/g, "");
}

/**
 * Localizes place primaryType / category tokens for display on cards while
 * preserving any custom text cleanly if no mapped key exists.
 */
export function formatPlaceCategoryLabel(
  raw: string | undefined | null,
  t: (key: string) => string,
  fallback = "",
): string {
  if (!raw || !raw.trim()) {
    return fallback;
  }

  const normalized = normalizeCategoryKey(raw);
  const mappedKey = PLACE_CATEGORY_KEY_MAP[normalized];
  if (mappedKey) {
    const fullKey = `places.categories.${mappedKey}`;
    const translated = t(fullKey);
    if (translated && translated !== fullKey) {
      return translated;
    }
  }

  return raw.replace(/_/g, " ");
}

