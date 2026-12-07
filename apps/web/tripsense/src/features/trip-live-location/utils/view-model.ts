import { ageSeconds, haversineMeters } from "./geo";
import {
  assignMemberColors,
  hasArrived,
  initialOf,
  movementOf,
  trendToFlag,
  type History,
  type Movement,
  type Trend,
} from "./members";
import type { LiveRoute, LiveSnapshot, PositionPayload } from "../types";

export interface MemberIdentity {
  userId: string;
  displayName?: string | null;
  email?: string | null;
  avatarUrl?: string | null;
}

export interface MemberView {
  userId: string;
  name: string;
  initial: string;
  color: string;
  avatarUrl: string | null;
  isSelf: boolean;
  lat: number;
  lng: number;
  accuracyM: number | null;
  headingDeg: number | null;
  stale: boolean;
  /** Seconds since the last position, by the server's clock. */
  ageSeconds: number;
  movement: Movement;
  speedMps: number | null;
  trend: Trend;
  trendMeters: number;
  arrived: boolean;
  distanceM: number | null;
  durationS: number | null;
  /** ROUTE (road) or ESTIMATE (straight line); null when there is no flag. */
  distanceSource: "ROUTE" | "ESTIMATE" | null;
}

/** The name user-service invents for someone who has not entered one yet. */
const GENERATED_NAME = /^TripSense traveler [0-9A-F]{8}$/i;

/** The name a member typed in their profile, or null when they have none (or only a made-up one). */
export function chosenName(displayName: string | null | undefined): string | null {
  const name = displayName?.trim();
  return name && !GENERATED_NAME.test(name) ? name : null;
}

function nameOf(identity: MemberIdentity | undefined, fallback: string, userId: string): string {
  const display = chosenName(identity?.displayName);
  if (display) return display;
  const local = identity?.email?.split("@")[0]?.trim();
  if (local) return local;
  // Nothing typed and no email: use the account's generated name so people can still be told
  // apart, else a short id.
  const generated = identity?.displayName?.trim();
  return generated || `${fallback} ${userId.replace(/-/g, "").slice(0, 4).toUpperCase()}`;
}

/**
 * Everything the list and the map need about each sharing member. Yourself comes first, the rest
 * keep the server's order. [identities] should list every trip member so colours stay stable
 * even for people who are not sharing right now.
 */
export function buildMemberViews(args: {
  snapshot: LiveSnapshot;
  identities: readonly MemberIdentity[];
  selfId: string | null | undefined;
  history: History;
  fallbackName: string;
  /**
   * Routes being drawn. A road route's distance and time replace the snapshot's figures for that
   * member, so the number in the list always matches the line on the map.
   */
  routes?: readonly LiveRoute[];
  /** This device's latest fix: your own dot follows it without waiting for the server. */
  selfPosition?: PositionPayload | null;
}): MemberView[] {
  const { snapshot, identities, selfId, history, fallbackName } = args;
  const drawn = new Map(
    (args.routes ?? []).filter((r) => r.source === "ROUTE" && r.path).map((r) => [r.userId, r]),
  );
  const byId = new Map(identities.map((m) => [m.userId, m]));
  const colors = assignMemberColors([
    ...identities.map((m) => m.userId),
    ...snapshot.members.map((m) => m.userId),
  ]);
  const travel = new Map((snapshot.travel?.members ?? []).map((t) => [t.userId, t]));

  const views = snapshot.members.map<MemberView>((member) => {
    const identity = byId.get(member.userId);
    const name = nameOf(identity, fallbackName, member.userId);
    const samples = history.get(member.userId) ?? [];
    const local = member.userId === selfId ? args.selfPosition : null;
    const lat = local?.lat ?? member.lat;
    const lng = local?.lng ?? member.lng;
    const movement = movementOf(
      local?.speedMps !== null && local?.speedMps !== undefined
        ? { ...member, speedMps: local.speedMps }
        : member,
      samples,
    );
    const heading =
      local?.headingDeg ?? samples[samples.length - 1]?.headingDeg ?? member.headingDeg;
    const trend = trendToFlag(samples, snapshot.meetup);
    const route = drawn.get(member.userId) ?? travel.get(member.userId);
    const straight = snapshot.meetup
      ? haversineMeters(lat, lng, snapshot.meetup.lat, snapshot.meetup.lng)
      : null;
    return {
      userId: member.userId,
      name,
      initial: initialOf(name),
      color: colors.get(member.userId) ?? "#868E96",
      avatarUrl: identity?.avatarUrl ?? null,
      isSelf: member.userId === selfId,
      lat,
      lng,
      accuracyM: member.accuracyM,
      headingDeg: heading,
      stale: member.stale,
      ageSeconds: ageSeconds(member.updatedAt, snapshot.serverTime),
      movement: movement.state,
      speedMps: movement.speedMps,
      trend: trend.trend,
      trendMeters: trend.deltaMeters,
      arrived: hasArrived({ lat, lng }, snapshot.meetup),
      distanceM: route ? route.distanceM : straight,
      durationS: route ? route.durationS : null,
      distanceSource: snapshot.meetup ? (route ? route.source : "ESTIMATE") : null,
    };
  });

  return views.sort((a, b) => Number(b.isSelf) - Number(a.isSelf));
}
