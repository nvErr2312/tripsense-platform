/** Slides a marker to its newest position, so a dot moves instead of jumping between two fixes. */
import { haversineMeters } from "./geo";

/** Farther than this the marker jumps: sliding across a town would mislead. */
export const GLIDE_SNAP_METERS = 300;

export interface Point {
  lat: number;
  lng: number;
}

export interface Glide {
  from: Point;
  to: Point;
  start: number;
  length: number;
}

export function glideAt(glide: Glide, now: number): Point {
  const t = glide.length <= 0 ? 1 : Math.min(1, Math.max(0, (now - glide.start) / glide.length));
  return {
    lat: glide.from.lat + (glide.to.lat - glide.from.lat) * t,
    lng: glide.from.lng + (glide.to.lng - glide.from.lng) * t,
  };
}

/** A glide towards [to] starting where the marker is at [now]. */
export function glideTowards(current: Glide, to: Point, now: number, length: number): Glide {
  const here = glideAt(current, now);
  const jump = haversineMeters(here.lat, here.lng, to.lat, to.lng) > GLIDE_SNAP_METERS;
  return { from: jump ? to : here, to, start: now, length: jump ? 0 : length };
}
