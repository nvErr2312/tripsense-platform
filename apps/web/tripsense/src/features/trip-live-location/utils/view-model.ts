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
import type { LiveSnapshot } from "../types";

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

function nameOf(identity: MemberIdentity | undefined, fallback: string): string {
  const display = identity?.displayName?.trim();
  if (display) return display;
  const local = identity?.email?.split("@")[0]?.trim();
  return local || fallback;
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
}): MemberView[] {
  const { snapshot, identities, selfId, history, fallbackName } = args;
  const byId = new Map(identities.map((m) => [m.userId, m]));
  const colors = assignMemberColors([
    ...identities.map((m) => m.userId),
    ...snapshot.members.map((m) => m.userId),
  ]);
  const travel = new Map((snapshot.travel?.members ?? []).map((t) => [t.userId, t]));

  const views = snapshot.members.map<MemberView>((member) => {
    const identity = byId.get(member.userId);
    const name = nameOf(identity, fallbackName);
    const samples = history.get(member.userId) ?? [];
    const movement = movementOf(member, samples);
    const trend = trendToFlag(samples, snapshot.meetup);
    const route = travel.get(member.userId);
    const straight = snapshot.meetup
      ? haversineMeters(member.lat, member.lng, snapshot.meetup.lat, snapshot.meetup.lng)
      : null;
    return {
      userId: member.userId,
      name,
      initial: initialOf(name),
      color: colors.get(member.userId) ?? "#868E96",
      avatarUrl: identity?.avatarUrl ?? null,
      isSelf: member.userId === selfId,
      lat: member.lat,
      lng: member.lng,
      accuracyM: member.accuracyM,
      headingDeg: member.headingDeg,
      stale: member.stale,
      ageSeconds: ageSeconds(member.updatedAt, snapshot.serverTime),
      movement: movement.state,
      speedMps: movement.speedMps,
      trend: trend.trend,
      trendMeters: trend.deltaMeters,
      arrived: hasArrived(member, snapshot.meetup),
      distanceM: route ? route.distanceM : straight,
      durationS: route ? route.durationS : null,
      distanceSource: snapshot.meetup ? (route ? route.source : "ESTIMATE") : null,
    };
  });

  return views.sort((a, b) => Number(b.isSelf) - Number(a.isSelf));
}
