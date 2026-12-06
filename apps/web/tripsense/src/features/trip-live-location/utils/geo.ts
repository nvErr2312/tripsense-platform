/** Pure geometry and formatting helpers for group live location. */

/** Within this many metres of the flag a member counts as arrived. */
export const ARRIVED_METERS = 50;

const EARTH_RADIUS_M = 6_371_000;

export function haversineMeters(
  lat1: number,
  lng1: number,
  lat2: number,
  lng2: number,
): number {
  const toRad = (deg: number) => (deg * Math.PI) / 180;
  const dLat = toRad(lat2 - lat1);
  const dLng = toRad(lng2 - lng1);
  const a =
    Math.sin(dLat / 2) ** 2 +
    Math.cos(toRad(lat1)) * Math.cos(toRad(lat2)) * Math.sin(dLng / 2) ** 2;
  return EARTH_RADIUS_M * 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
}

/** Metres below 1 km ("850 m"), kilometres with one decimal from 1 km ("1.5 km"). */
export function formatDistance(meters: number, locale = "en"): string {
  if (!Number.isFinite(meters) || meters < 0) return "";
  if (meters < 1000) return `${Math.round(meters)} m`;
  const km = new Intl.NumberFormat(locale, {
    minimumFractionDigits: 1,
    maximumFractionDigits: 1,
  }).format(meters / 1000);
  return `${km} km`;
}

const DURATION_UNITS: Record<string, { min: string; hour: string }> = {
  en: { min: "min", hour: "h" },
  vi: { min: "phút", hour: "giờ" },
};

/** Whole minutes, at least 1 ("3 min"); "1 h 05" style from 60 minutes. */
export function formatDuration(seconds: number, locale = "en"): string {
  if (!Number.isFinite(seconds) || seconds < 0) return "";
  const units = DURATION_UNITS[locale] ?? DURATION_UNITS.en;
  const minutes = Math.max(1, Math.round(seconds / 60));
  if (minutes < 60) return `${minutes} ${units.min}`;
  const hours = Math.floor(minutes / 60);
  const rest = minutes % 60;
  return rest === 0
    ? `${hours} ${units.hour}`
    : `${hours} ${units.hour} ${String(rest).padStart(2, "0")}`;
}

/** Seconds between two ISO instants, never negative. */
export function ageSeconds(fromIso: string, toIso: string): number {
  const from = Date.parse(fromIso);
  const to = Date.parse(toIso);
  if (Number.isNaN(from) || Number.isNaN(to)) return 0;
  return Math.max(0, Math.round((to - from) / 1000));
}

export function isValidCoordinate(lat: number, lng: number): boolean {
  return (
    Number.isFinite(lat) &&
    Number.isFinite(lng) &&
    Math.abs(lat) <= 90 &&
    Math.abs(lng) <= 180
  );
}
