import { beforeEach, describe, expect, it, vi } from "vitest";

const apiClient = vi.fn();
vi.mock("@/services/api-client", () => ({ apiClient: (...args: unknown[]) => apiClient(...args) }));

import {
  apiErrorCode,
  isFeatureDisabledError,
  liveLocationService,
} from "../services/live-location-service";

const TRIP = "trip-1";

beforeEach(() => {
  apiClient.mockReset();
});

describe("liveLocationService", () => {
  it("reads the snapshot and unwraps the envelope", async () => {
    apiClient.mockResolvedValue({ success: true, data: { members: [], meetup: null } });
    await expect(liveLocationService.getSnapshot(TRIP)).resolves.toEqual({ members: [], meetup: null });
    expect(apiClient).toHaveBeenCalledWith("/api/trips/trip-1/live-location");
  });

  it("starts sharing with the chosen duration", async () => {
    apiClient.mockResolvedValue({ success: true, data: { sharing: true } });
    await liveLocationService.startSharing(TRIP, 30);
    expect(apiClient).toHaveBeenCalledWith("/api/trips/trip-1/live-location/sharing", {
      method: "PUT",
      body: JSON.stringify({ durationMinutes: 30 }),
    });
  });

  it("stops sharing with DELETE", async () => {
    apiClient.mockResolvedValue(undefined);
    await liveLocationService.stopSharing(TRIP);
    expect(apiClient).toHaveBeenCalledWith("/api/trips/trip-1/live-location/sharing", { method: "DELETE" });
  });

  it("sends a position without any user id", async () => {
    apiClient.mockResolvedValue(undefined);
    await liveLocationService.sendPosition(TRIP, { lat: 16.05, lng: 108.2, accuracyM: 10 });
    const [url, options] = apiClient.mock.calls[0];
    expect(url).toBe("/api/trips/trip-1/live-location");
    expect(options.method).toBe("PUT");
    expect(JSON.parse(options.body)).toEqual({ lat: 16.05, lng: 108.2, accuracyM: 10 });
  });

  it("plants and removes the flag", async () => {
    apiClient.mockResolvedValue({ success: true, data: { id: "m1" } });
    await expect(
      liveLocationService.setMeetup(TRIP, { lat: 16.06, lng: 108.21, label: "Cho Han", travelMode: "walk" }),
    ).resolves.toEqual({ id: "m1" });
    expect(apiClient.mock.calls[0][0]).toBe("/api/trips/trip-1/live-location/meetup");
    expect(JSON.parse(apiClient.mock.calls[0][1].body)).toMatchObject({ travelMode: "walk" });

    apiClient.mockResolvedValue(undefined);
    await liveLocationService.clearMeetup(TRIP);
    expect(apiClient).toHaveBeenLastCalledWith("/api/trips/trip-1/live-location/meetup", { method: "DELETE" });
  });

  it("encodes the trip id in the path", async () => {
    apiClient.mockResolvedValue({ success: true, data: {} });
    await liveLocationService.getSnapshot("a/b?c");
    expect(apiClient).toHaveBeenCalledWith("/api/trips/a%2Fb%3Fc/live-location");
  });
});

describe("error helpers", () => {
  it("recognises the feature being switched off", () => {
    expect(isFeatureDisabledError({ status: 404, data: { code: "FEATURE_DISABLED" } })).toBe(true);
    expect(isFeatureDisabledError({ status: 404, data: { code: "TRIP_NOT_FOUND" } })).toBe(false);
    expect(isFeatureDisabledError({ status: 500, data: { code: "FEATURE_DISABLED" } })).toBe(false);
    expect(isFeatureDisabledError(null)).toBe(false);
    expect(isFeatureDisabledError("nope")).toBe(false);
  });

  it("reads the server code when there is one", () => {
    expect(apiErrorCode({ status: 409, data: { code: "LIVE_LOCATION_NOT_SHARING" } })).toBe("LIVE_LOCATION_NOT_SHARING");
    expect(apiErrorCode({ status: 409, data: {} })).toBeNull();
    expect(apiErrorCode(undefined)).toBeNull();
  });
});
