import { describe, expect, it } from "vitest";
import { glideAt, glideTowards, type Glide } from "../utils/glide";
import { recordSamples } from "../utils/members";
import { buildRouteLines, metersFromPath } from "../utils/route-lines";
import type { LiveMember, LiveRoute, LiveSnapshot } from "../types";
import { buildMemberViews } from "../utils/view-model";

const member = (userId: string, lng: number, updatedAt = "2026-12-07T10:00:00Z"): LiveMember => ({
  userId,
  lat: 16.05,
  lng,
  accuracyM: 10,
  speedMps: null,
  headingDeg: null,
  updatedAt,
  sharingUntil: "2026-12-07T11:00:00Z",
  stale: false,
});

const snapshot = (members: LiveMember[]): LiveSnapshot => ({
  serverTime: "2026-12-07T10:00:08Z",
  members,
  self: { sharing: true, sharingUntil: "2026-12-07T11:00:00Z" },
  meetup: {
    id: "m1",
    lat: 16.06,
    lng: 108.23,
    label: null,
    travelMode: "moto",
    setByUserId: "a",
    setAt: "2026-12-07T10:00:00Z",
    expiresAt: "2026-12-07T12:00:00Z",
  },
  travel: null,
});

const route = (userId: string): LiveRoute => ({
  userId,
  source: "ROUTE",
  distanceM: 2000,
  durationS: 300,
  computedAt: "2026-12-07T10:00:00Z",
  originLat: 16.05,
  originLng: 108.2,
  path: [
    [108.2, 16.05],
    [108.23, 16.05],
  ],
});

const views = (members: LiveMember[], selfPosition?: { lat: number; lng: number; headingDeg?: number }) =>
  buildMemberViews({
    snapshot: snapshot(members),
    identities: [],
    selfId: "a",
    history: new Map(),
    fallbackName: "Member",
    selfPosition,
  });

describe("live motion", () => {
  it("draws your own dot from this device, not the server echo", () => {
    const [self] = views([member("a", 108.2)], { lat: 16.051, lng: 108.201, headingDeg: 90 });
    expect([self.lat, self.lng, self.headingDeg]).toEqual([16.051, 108.201, 90]);
  });

  it("takes the heading from the last step when the device gives none", () => {
    const first = recordSamples(new Map(), [member("b", 108.2)], 0);
    const second = recordSamples(first, [member("b", 108.2001, "2026-12-07T10:00:02Z")], Date.parse("2026-12-07T10:00:02Z"));
    expect(second.get("b")?.at(-1)?.headingDeg).toBeCloseTo(90, 0);
  });

  it("runs lines to the same flag side by side", () => {
    const lines = buildRouteLines({
      routes: [route("b"), route("a")],
      members: views([member("a", 108.2), member("b", 108.2)]),
      meetup: snapshot([]).meetup,
      selectedUserId: null,
      showAll: true,
    });
    expect(Object.fromEntries(lines.features.map((f) => [f.properties.userId, f.properties.offset]))).toEqual({
      a: -3,
      b: 3,
    });
  });

  it("measures how far someone is from their route", () => {
    expect(metersFromPath(route("a").path!, 16.05, 108.215)).toBeLessThan(1);
    expect(metersFromPath(route("a").path!, 16.051, 108.215)).toBeGreaterThan(100);
  });

  it("slides a marker, and jumps when the new place is far", () => {
    const start: Glide = { from: { lat: 16, lng: 108 }, to: { lat: 16, lng: 108 }, start: 0, length: 0 };
    const glide = glideTowards(start, { lat: 16.001, lng: 108 }, 1000, 1000);
    expect(glideAt(glide, 1500).lat).toBeCloseTo(16.0005, 7);
    expect(glideAt(glide, 2000).lat).toBeCloseTo(16.001, 7);
    expect(glideAt(glideTowards(glide, { lat: 16.1, lng: 108 }, 2000, 1000), 2000).lat).toBe(16.1);
  });
});
