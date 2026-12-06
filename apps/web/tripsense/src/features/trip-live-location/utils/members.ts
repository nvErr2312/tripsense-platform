import { ARRIVED_METERS, haversineMeters } from "./geo";
import type { LiveMember, LiveMeetup } from "../types";

/**
 * One colour per member, the same on every device: members are ordered by user id and take the
 * palette in turn. The mobile app uses the same list in the same order.
 */
export const MEMBER_COLORS = [
  "#E8590C",
  "#1C7ED6",
  "#2F9E44",
  "#AE3EC9",
  "#F08C00",
  "#0CA678",
  "#D6336C",
  "#4263EB",
  "#9C5B21",
  "#1098AD",
  "#C92A2A",
  "#5F3DC4",
] as const;

export function assignMemberColors(userIds: readonly string[]): Map<string, string> {
  const sorted = [...new Set(userIds)].sort((a, b) =>
    a < b ? -1 : a > b ? 1 : 0,
  );
  const colors = new Map<string, string>();
  sorted.forEach((id, index) => {
    colors.set(id, MEMBER_COLORS[index % MEMBER_COLORS.length]);
  });
  return colors;
}

/** First letter of the display name, upper-cased; "?" when there is none. */
export function initialOf(name: string | null | undefined): string {
  const first = Array.from((name ?? "").trim())[0];
  return first ? first.toLocaleUpperCase() : "?";
}

/** At or above this a member counts as walking/driving rather than standing still. */
export const MOVING_SPEED_MPS = 0.7;

/** Position samples older than this are dropped from the history. */
const HISTORY_WINDOW_MS = 60_000;

/** A trend needs two samples at least this far apart. */
const TREND_MIN_GAP_MS = 10_000;

/** Distance change (metres) below which someone is neither closer nor farther. */
const TREND_STEADY_METERS = 10;

export interface Sample {
  at: number;
  lat: number;
  lng: number;
}

export type History = Map<string, Sample[]>;

/** Adds the latest positions to the history and forgets samples past the window. */
export function recordSamples(
  history: History,
  members: readonly LiveMember[],
  now: number,
): History {
  const next: History = new Map();
  for (const member of members) {
    const samples = [...(history.get(member.userId) ?? [])];
    const last = samples[samples.length - 1];
    const at = Date.parse(member.updatedAt);
    const stamp = Number.isNaN(at) ? now : at;
    if (!last || last.at !== stamp) {
      samples.push({ at: stamp, lat: member.lat, lng: member.lng });
    }
    next.set(
      member.userId,
      samples.filter((s) => now - s.at <= HISTORY_WINDOW_MS),
    );
  }
  return next;
}

export type Movement = "moving" | "still";

/**
 * Speed reported by the device wins; without it, speed comes from the two latest samples.
 * Returns the speed used (m/s) so the UI can show "~4 km/h".
 */
export function movementOf(
  member: LiveMember,
  samples: readonly Sample[],
): { state: Movement; speedMps: number | null } {
  if (member.speedMps !== null && member.speedMps !== undefined) {
    return {
      state: member.speedMps >= MOVING_SPEED_MPS ? "moving" : "still",
      speedMps: member.speedMps,
    };
  }
  if (samples.length >= 2) {
    const a = samples[samples.length - 2];
    const b = samples[samples.length - 1];
    const seconds = (b.at - a.at) / 1000;
    if (seconds >= 1) {
      const speed = haversineMeters(a.lat, a.lng, b.lat, b.lng) / seconds;
      return { state: speed >= MOVING_SPEED_MPS ? "moving" : "still", speedMps: speed };
    }
  }
  return { state: "still", speedMps: null };
}

export type Trend = "closer" | "farther" | "steady" | "unknown";

/** Compares the current distance to the flag with the oldest sample at least 10 s back. */
export function trendToFlag(
  samples: readonly Sample[],
  meetup: Pick<LiveMeetup, "lat" | "lng"> | null,
): { trend: Trend; deltaMeters: number } {
  if (!meetup || samples.length < 2) return { trend: "unknown", deltaMeters: 0 };
  const latest = samples[samples.length - 1];
  const reference = [...samples]
    .reverse()
    .find((s) => latest.at - s.at >= TREND_MIN_GAP_MS);
  if (!reference) return { trend: "unknown", deltaMeters: 0 };
  const now = haversineMeters(latest.lat, latest.lng, meetup.lat, meetup.lng);
  const before = haversineMeters(reference.lat, reference.lng, meetup.lat, meetup.lng);
  const delta = now - before;
  if (delta <= -TREND_STEADY_METERS) return { trend: "closer", deltaMeters: delta };
  if (delta >= TREND_STEADY_METERS) return { trend: "farther", deltaMeters: delta };
  return { trend: "steady", deltaMeters: delta };
}

/** True only for someone who is sharing and within [ARRIVED_METERS] of the flag. */
export function hasArrived(
  member: Pick<LiveMember, "lat" | "lng">,
  meetup: Pick<LiveMeetup, "lat" | "lng"> | null,
): boolean {
  if (!meetup) return false;
  return haversineMeters(member.lat, member.lng, meetup.lat, meetup.lng) <= ARRIVED_METERS;
}

/**
 * Whether to announce the flag: it must be new on this device (different id from the last one
 * seen) and not planted by the viewer. The very first look only records the id.
 */
export function shouldAnnounceMeetup(
  meetup: Pick<LiveMeetup, "id" | "setByUserId"> | null,
  lastSeenId: string | null | undefined,
  selfId: string | null | undefined,
  isFirstLook: boolean,
): boolean {
  if (!meetup || isFirstLook) return false;
  if (meetup.id === lastSeenId) return false;
  return meetup.setByUserId !== selfId;
}
