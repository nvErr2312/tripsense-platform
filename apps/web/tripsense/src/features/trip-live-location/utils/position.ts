import { isValidCoordinate } from "./geo";
import type { PositionPayload } from "../types";

interface CoordsLike {
  latitude: number;
  longitude: number;
  accuracy?: number | null;
  speed?: number | null;
  heading?: number | null;
}

function finiteOrUndefined(value: number | null | undefined, min: number, max: number) {
  return typeof value === "number" && Number.isFinite(value) && value >= min && value <= max
    ? value
    : undefined;
}

/**
 * Browser coordinates to the API payload. Speed and heading are often null or NaN (a desktop
 * browser, or standing still), so anything unusable is simply left out.
 */
export function toPositionPayload(coords: CoordsLike): PositionPayload | null {
  if (!isValidCoordinate(coords.latitude, coords.longitude)) return null;
  const payload: PositionPayload = { lat: coords.latitude, lng: coords.longitude };
  const accuracy = finiteOrUndefined(coords.accuracy, 0, 5000);
  const speed = finiteOrUndefined(coords.speed, 0, 100);
  const heading = finiteOrUndefined(coords.heading, 0, 360);
  if (accuracy !== undefined) payload.accuracyM = accuracy;
  if (speed !== undefined) payload.speedMps = speed;
  if (heading !== undefined) payload.headingDeg = heading;
  return payload;
}
