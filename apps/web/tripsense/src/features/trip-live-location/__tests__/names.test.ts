import { describe, expect, it } from "vitest";
import { buildMemberViews, chosenName } from "../utils/view-model";
import type { LiveSnapshot } from "../types";

describe("chosenName", () => {
  it("keeps the name the member typed, trimmed", () => {
    expect(chosenName("  Nhicute ")).toBe("Nhicute");
    expect(chosenName("Huyngocnghech")).toBe("Huyngocnghech");
  });

  it("treats a missing, blank or made-up name as no name", () => {
    expect(chosenName(null)).toBeNull();
    expect(chosenName(undefined)).toBeNull();
    expect(chosenName("   ")).toBeNull();
    expect(chosenName("TripSense traveler 1A2B3C4D")).toBeNull();
    expect(chosenName("tripsense traveler 1a2b3c4d")).toBeNull();
  });

  it("does not mistake a real name that starts the same way", () => {
    expect(chosenName("TripSense traveler Minh")).toBe("TripSense traveler Minh");
  });
});

describe("member names in the list and on the map", () => {
  const snapshot: LiveSnapshot = {
    serverTime: "2026-12-06T10:00:10Z",
    members: ["a", "b"].map((userId) => ({
      userId,
      lat: 16.07,
      lng: 108.22,
      accuracyM: 10,
      speedMps: null,
      headingDeg: null,
      updatedAt: "2026-12-06T10:00:05Z",
      sharingUntil: "2026-12-06T11:00:00Z",
      stale: false,
    })),
    self: { sharing: true, sharingUntil: "2026-12-06T11:00:00Z" },
    meetup: null,
    travel: null,
  };

  it("shows the profile name of others and keeps people apart when they only have a made-up one", () => {
    const views = buildMemberViews({
      snapshot,
      identities: [
        { userId: "a", displayName: "Nhicute" },
        { userId: "b", displayName: "TripSense traveler 1A2B3C4D" },
      ],
      selfId: "a",
      history: new Map(),
      fallbackName: "Thành viên",
    });
    const byId = Object.fromEntries(views.map((v) => [v.userId, v]));
    expect(byId.a).toMatchObject({ name: "Nhicute", initial: "N", isSelf: true });
    expect(byId.b).toMatchObject({ name: "TripSense traveler 1A2B3C4D", isSelf: false });
  });
});
