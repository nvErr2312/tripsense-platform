import type {
  ItineraryItemResponse,
  ItineraryItemType,
  ItineraryResponse,
} from "@/features/trip-management/types";

/** Which itinerary places the group map shows: a day id, every day or none. */
export const ALL_DAYS = "all";
export const NO_DAYS = "hidden";

/** One colour per day, none of them the orange of the flag. */
const DAY_COLORS = ["#1c7ed6", "#7048e8", "#0c8599", "#2b8a3e", "#c2255c", "#495057"];

export const dayColor = (dayNumber: number) => DAY_COLORS[(dayNumber - 1) % DAY_COLORS.length];

/** A search hit farther than this from the destination is somewhere else. */
const MAX_PLACE_DISTANCE_KM = 50;

/** Moves and notes are not places, so they are never looked up. */
export const hasPlace = (item: ItineraryItemResponse) =>
  item.type !== "FLIGHT" && item.type !== "TRANSFER" && item.type !== "NOTE";

/** Today's day while the trip is on, otherwise every day. */
export function defaultDayChoice(itinerary: ItineraryResponse, now: Date): string {
  const two = (value: number) => String(value).padStart(2, "0");
  const today = `${now.getFullYear()}-${two(now.getMonth() + 1)}-${two(now.getDate())}`;
  return itinerary.days.find((day) => day.date === today)?.id ?? ALL_DAYS;
}

export const chosenDays = (itinerary: ItineraryResponse, choice: string) =>
  itinerary.days.filter((day) => choice === ALL_DAYS || day.id === choice);

/** Whether a point lies near the destination centre (`[lng, lat]`). */
export function isNear(center: [number, number], point: { lat: number; lng: number }): boolean {
  const rad = Math.PI / 180;
  const x = (point.lng - center[0]) * rad * Math.cos(((point.lat + center[1]) / 2) * rad);
  const y = (point.lat - center[1]) * rad;
  return Math.sqrt(x * x + y * y) * 6371 <= MAX_PLACE_DISTANCE_KM;
}

export interface TripPin {
  itemId: string;
  dayNumber: number;
  /** Position within its day, counting only items that are places. */
  order: number;
  title: string;
  type: ItineraryItemType;
  rating: number | null;
  isCafe: boolean;
  time: string | null;
  lat: number;
  lng: number;
  photoUrl: string | null;
}
