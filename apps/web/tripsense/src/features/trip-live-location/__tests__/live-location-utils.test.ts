import { describe, expect, it } from "vitest";
import {
  ARRIVED_METERS,
  ageSeconds,
  formatDistance,
  formatDuration,
  haversineMeters,
  isValidCoordinate,
} from "../utils/geo";
import {
  MEMBER_COLORS,
  assignMemberColors,
  hasArrived,
  initialOf,
  movementOf,
  recordSamples,
  shouldAnnounceMeetup,
  trendToFlag,
  type Sample,
} from "../utils/members";
import { toPositionPayload } from "../utils/position";
import { buildMemberViews } from "../utils/view-model";
import type { LiveMember, LiveSnapshot } from "../types";

const member = (over: Partial<LiveMember> = {}): LiveMember => ({
  userId: "u1",
  lat: 16.0544,
  lng: 108.2022,
  accuracyM: 10,
  speedMps: null,
  headingDeg: null,
  updatedAt: "2026-12-06T10:00:00Z",
  sharingUntil: "2026-12-06T11:00:00Z",
  stale: false,
  ...over,
});

describe("geo", () => {
  it("measures the distance between two points", () => {
    // 0.01 degrees of latitude is about 1,112 m.
    expect(haversineMeters(16.0, 108.0, 16.01, 108.0)).toBeGreaterThan(1100);
    expect(haversineMeters(16.0, 108.0, 16.01, 108.0)).toBeLessThan(1125);
    expect(haversineMeters(16.0, 108.0, 16.0, 108.0)).toBe(0);
  });

  it("formats metres below 1 km and kilometres from 1 km", () => {
    expect(formatDistance(850.4)).toBe("850 m");
    expect(formatDistance(999.6)).toBe("1000 m");
    expect(formatDistance(1500)).toBe("1.5 km");
    expect(formatDistance(1500, "vi")).toBe("1,5 km");
    expect(formatDistance(-1)).toBe("");
    expect(formatDistance(Number.NaN)).toBe("");
  });

  it("formats durations in minutes and hours", () => {
    expect(formatDuration(10)).toBe("1 min");
    expect(formatDuration(204.9)).toBe("3 min");
    expect(formatDuration(59 * 60)).toBe("59 min");
    expect(formatDuration(3600)).toBe("1 h");
    expect(formatDuration(3900)).toBe("1 h 05");
    expect(formatDuration(3900, "vi")).toBe("1 giờ 05");
    expect(formatDuration(204.9, "vi")).toBe("3 phút");
    expect(formatDuration(-5)).toBe("");
  });

  it("computes ages from ISO instants and never goes negative", () => {
    expect(ageSeconds("2026-12-06T10:00:00Z", "2026-12-06T10:00:08Z")).toBe(8);
    expect(ageSeconds("2026-12-06T10:00:08Z", "2026-12-06T10:00:00Z")).toBe(0);
    expect(ageSeconds("nope", "2026-12-06T10:00:00Z")).toBe(0);
  });

  it("validates coordinates", () => {
    expect(isValidCoordinate(16, 108)).toBe(true);
    expect(isValidCoordinate(91, 108)).toBe(false);
    expect(isValidCoordinate(16, -181)).toBe(false);
    expect(isValidCoordinate(Number.NaN, 108)).toBe(false);
  });
});

describe("member colours and names", () => {
  it("gives every member the same colour on every device and different colours to different members", () => {
    const a = assignMemberColors(["c", "a", "b"]);
    const b = assignMemberColors(["b", "c", "a", "a"]);
    expect([...a.entries()].sort()).toEqual([...b.entries()].sort());
    expect(new Set(a.values()).size).toBe(3);
    expect(a.get("a")).toBe(MEMBER_COLORS[0]);
    expect(a.get("c")).toBe(MEMBER_COLORS[2]);
  });

  it("reuses the palette after 12 members", () => {
    const ids = Array.from({ length: 13 }, (_, i) => `id-${String(i).padStart(2, "0")}`);
    const colors = assignMemberColors(ids);
    expect(colors.get("id-12")).toBe(colors.get("id-00"));
    expect(new Set(MEMBER_COLORS).size).toBe(12);
  });

  it("takes the first letter, upper-cased, and copes with empty names", () => {
    expect(initialOf("nhi")).toBe("N");
    expect(initialOf("  đạt")).toBe("Đ");
    expect(initialOf("")).toBe("?");
    expect(initialOf(null)).toBe("?");
  });
});

describe("movement and trend", () => {
  const at = (s: number, lat: number, lng = 108.2): Sample => ({ at: s * 1000, lat, lng });

  it("uses the device speed when it is given", () => {
    expect(movementOf(member({ speedMps: 1.3 }), [])).toEqual({ state: "moving", speedMps: 1.3 });
    expect(movementOf(member({ speedMps: 0.2 }), []).state).toBe("still");
    expect(movementOf(member({ speedMps: 0.7 }), []).state).toBe("moving");
  });

  it("derives the speed from two samples when the device gives none", () => {
    const moving = movementOf(member(), [at(0, 16.0), at(10, 16.0005)]);
    expect(moving.state).toBe("moving");
    expect(moving.speedMps).toBeGreaterThan(0.7);
    expect(movementOf(member(), [at(0, 16.0), at(10, 16.0)]).state).toBe("still");
    expect(movementOf(member(), [at(0, 16.0)])).toEqual({ state: "still", speedMps: null });
  });

  it("says closer, farther or steady only with two samples 10 s apart", () => {
    const flag = { lat: 16.0678, lng: 108.2 };
    expect(trendToFlag([at(0, 16.0), at(5, 16.001)], flag).trend).toBe("unknown");
    expect(trendToFlag([at(0, 16.0), at(30, 16.001)], flag).trend).toBe("closer");
    expect(trendToFlag([at(0, 16.001), at(30, 16.0)], flag).trend).toBe("farther");
    expect(trendToFlag([at(0, 16.0), at(30, 16.00002)], flag).trend).toBe("steady");
    expect(trendToFlag([at(0, 16.0), at(30, 16.001)], null).trend).toBe("unknown");
  });

  it("keeps a rolling 60 s history per member", () => {
    let history = recordSamples(new Map(), [member({ updatedAt: "2026-12-06T10:00:00Z" })], Date.parse("2026-12-06T10:00:00Z"));
    history = recordSamples(history, [member({ updatedAt: "2026-12-06T10:00:30Z" })], Date.parse("2026-12-06T10:00:30Z"));
    history = recordSamples(history, [member({ updatedAt: "2026-12-06T10:00:30Z" })], Date.parse("2026-12-06T10:00:31Z"));
    expect(history.get("u1")).toHaveLength(2);
    history = recordSamples(history, [member({ updatedAt: "2026-12-06T10:01:40Z" })], Date.parse("2026-12-06T10:01:40Z"));
    expect(history.get("u1")).toHaveLength(1);
  });

  it("counts someone within 50 m as arrived", () => {
    const flag = { lat: 16.0678, lng: 108.2247 };
    expect(ARRIVED_METERS).toBe(50);
    expect(hasArrived({ lat: 16.0679, lng: 108.2247 }, flag)).toBe(true);
    expect(hasArrived({ lat: 16.07, lng: 108.2247 }, flag)).toBe(false);
    expect(hasArrived({ lat: 16.0679, lng: 108.2247 }, null)).toBe(false);
  });
});

describe("announcing a new flag", () => {
  const flag = { id: "m2", setByUserId: "other" };

  it("announces a new flag planted by someone else", () => {
    expect(shouldAnnounceMeetup(flag, "m1", "me", false)).toBe(true);
    expect(shouldAnnounceMeetup(flag, null, "me", false)).toBe(true);
  });

  it("stays quiet for the first look, a flag already seen, your own flag, or no flag", () => {
    expect(shouldAnnounceMeetup(flag, null, "me", true)).toBe(false);
    expect(shouldAnnounceMeetup(flag, "m2", "me", false)).toBe(false);
    expect(shouldAnnounceMeetup({ ...flag, setByUserId: "me" }, "m1", "me", false)).toBe(false);
    expect(shouldAnnounceMeetup(null, "m1", "me", false)).toBe(false);
  });
});

describe("browser position to payload", () => {
  it("keeps usable numbers and leaves out null or NaN ones", () => {
    expect(
      toPositionPayload({ latitude: 16.05, longitude: 108.2, accuracy: 12, speed: 1.3, heading: 90 }),
    ).toEqual({ lat: 16.05, lng: 108.2, accuracyM: 12, speedMps: 1.3, headingDeg: 90 });
    expect(
      toPositionPayload({ latitude: 16.05, longitude: 108.2, accuracy: 12, speed: null, heading: Number.NaN }),
    ).toEqual({ lat: 16.05, lng: 108.2, accuracyM: 12 });
  });

  it("drops out-of-range extras and refuses invalid coordinates", () => {
    expect(
      toPositionPayload({ latitude: 16.05, longitude: 108.2, accuracy: 9000, speed: -1, heading: 400 }),
    ).toEqual({ lat: 16.05, lng: 108.2 });
    expect(toPositionPayload({ latitude: 95, longitude: 108.2 })).toBeNull();
    expect(toPositionPayload({ latitude: Number.NaN, longitude: 108.2 })).toBeNull();
  });
});

describe("member views", () => {
  const snapshot: LiveSnapshot = {
    serverTime: "2026-12-06T10:00:08Z",
    members: [
      member({ userId: "b", lat: 16.0544, lng: 108.2022 }),
      member({ userId: "a", lat: 16.0678, lng: 108.2247, speedMps: 1.4, headingDeg: 90 }),
    ],
    self: { sharing: true, sharingUntil: "2026-12-06T11:00:00Z" },
    meetup: {
      id: "m1",
      lat: 16.0678,
      lng: 108.2247,
      label: "Cho Han",
      travelMode: "moto",
      setByUserId: "a",
      setAt: "2026-12-06T10:00:00Z",
      expiresAt: "2026-12-06T12:00:00Z",
    },
    travel: {
      mode: "moto",
      computedAt: "2026-12-06T10:00:00Z",
      members: [{ userId: "b", distanceM: 4200, durationS: 600, source: "ROUTE" }],
    },
  };
  const identities = [
    { userId: "a", displayName: "Alice" },
    { userId: "b", displayName: null, email: "bob@example.com" },
  ];

  it("puts yourself first and names, colours and measures everyone", () => {
    const views = buildMemberViews({ snapshot, identities, selfId: "b", history: new Map(), fallbackName: "Member" });

    expect(views.map((v) => v.userId)).toEqual(["b", "a"]);
    expect(views[0]).toMatchObject({ name: "bob", initial: "B", isSelf: true, distanceM: 4200, durationS: 600, distanceSource: "ROUTE", arrived: false });
    expect(views[1]).toMatchObject({ name: "Alice", initial: "A", isSelf: false, arrived: true, movement: "moving", headingDeg: 90 });
    expect(views[0].color).not.toBe(views[1].color);
    expect(views[0].ageSeconds).toBe(8);
  });

  it("falls back to a straight-line estimate when the server has no route data, and to a generic name", () => {
    const noTravel = { ...snapshot, travel: null };
    const views = buildMemberViews({ snapshot: noTravel, identities: [], selfId: "x", history: new Map(), fallbackName: "Member" });
    const b = views.find((v) => v.userId === "b")!;
    expect(b.name).toBe("Member B");
    expect(b.distanceSource).toBe("ESTIMATE");
    expect(b.distanceM).toBeGreaterThan(1000);
    expect(b.durationS).toBeNull();
  });

  it("has no distance when there is no flag", () => {
    const views = buildMemberViews({ snapshot: { ...snapshot, meetup: null, travel: null }, identities, selfId: "a", history: new Map(), fallbackName: "Member" });
    expect(views.every((v) => v.distanceM === null && v.distanceSource === null && !v.arrived)).toBe(true);
  });
});
