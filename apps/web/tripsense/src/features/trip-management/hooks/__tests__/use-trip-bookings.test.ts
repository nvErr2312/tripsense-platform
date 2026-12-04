import * as React from "react";
import { act } from "react";
import { createRoot } from "react-dom/client";
import { beforeEach, describe, expect, it, vi } from "vitest";
import {
  doesBookingMatchTrip,
  useTripBookings,
  type UseTripBookingsResult,
} from "../use-trip-bookings";
import type { TripResponse } from "../../types";

const mockHotelApi = vi.fn();
const mockGetMyRestaurantReservations = vi.fn();
const mockGetMyRentalBookings = vi.fn();
let mockIsAuthenticated = true;

vi.mock("@/features/hotels/services/hotels-api", () => ({
  hotelApi: (...args: unknown[]) => mockHotelApi(...args),
}));

vi.mock("@/features/partner/services/partner-api", () => ({
  getMyRestaurantReservations: (...args: unknown[]) =>
    mockGetMyRestaurantReservations(...args),
}));

vi.mock("@/features/partner/services/rental-api", () => ({
  getMyRentalBookings: (...args: unknown[]) =>
    mockGetMyRentalBookings(...args),
}));

vi.mock("@/features/auth/store/use-auth-store", () => ({
  useAuthStore: (selector: (state: { isAuthenticated: boolean }) => unknown) =>
    selector({ isAuthenticated: mockIsAuthenticated }),
}));

const sampleTrip = {
  id: "trip-dn-1",
  name: "Da Nang Getaway",
  destinationName: "Đà Nẵng",
  startDate: "2026-12-10",
  endDate: "2026-12-13",
} as TripResponse;

async function flushEffects() {
  await act(async () => {
    await Promise.resolve();
    await new Promise((r) => setTimeout(r, 0));
  });
}

describe("doesBookingMatchTrip", () => {
  it("matches bookings overlapping trip dates with 1-day tolerance", () => {
    expect(
      doesBookingMatchTrip(sampleTrip, {
        startDate: "2026-12-09",
        endDate: "2026-12-10",
        searchableText: "Unrelated Hotel",
      }),
    ).toBe(true);

    expect(
      doesBookingMatchTrip(sampleTrip, {
        startDate: "2026-12-14",
        endDate: "2026-12-15",
        searchableText: "Unrelated Hotel",
      }),
    ).toBe(true);
  });

  it("matches bookings by destination text even without overlapping dates", () => {
    expect(
      doesBookingMatchTrip(sampleTrip, {
        startDate: "2027-01-20",
        endDate: "2027-01-22",
        searchableText: "My Khe Ocean Hotel Da Nang",
      }),
    ).toBe(true);
  });

  it("does not match bookings with unrelated dates and destination", () => {
    expect(
      doesBookingMatchTrip(sampleTrip, {
        startDate: "2027-02-01",
        endDate: "2027-02-03",
        searchableText: "Saigon Central Boutique Hotel",
      }),
    ).toBe(false);
  });
});

describe("useTripBookings", () => {
  beforeEach(() => {
    vi.clearAllMocks();
    mockIsAuthenticated = true;
  });

  it("aggregates bookings across hotel, restaurant, and rental APIs and tolerates partial failure", async () => {
    mockHotelApi.mockResolvedValue([
      {
        id: "hb-1",
        property_name: "M Hotel Da Nang",
        room_name: "Ocean Deluxe",
        check_in: "2026-12-10",
        check_out: "2026-12-12",
        status: "CONFIRMED",
        total: 3200000,
        currency: "VND",
      },
      {
        id: "hb-other",
        property_name: "Hanoi Old Quarter Stay",
        room_name: "Standard",
        check_in: "2027-03-01",
        check_out: "2027-03-03",
        status: "CONFIRMED",
        total: 1500000,
        currency: "VND",
      },
    ]);
    mockGetMyRestaurantReservations.mockRejectedValue(
      new Error("Partner service temporarily unavailable"),
    );
    mockGetMyRentalBookings.mockResolvedValue([
      {
        id: "rb-1",
        businessName: "Da Nang Scooter Fleet",
        rentalItemName: "Honda Lead",
        pickupAt: "2026-12-11T08:00:00Z",
        returnAt: "2026-12-12T18:00:00Z",
        status: "PENDING",
        totalAmount: 300000,
      },
    ]);

    let latest: UseTripBookingsResult | null = null;
    function Harness() {
      latest = useTripBookings(sampleTrip, true);
      return null;
    }

    const container = document.createElement("div");
    const root = createRoot(container);

    await act(async () => {
      root.render(React.createElement(Harness));
    });
    await flushEffects();

    expect(latest).not.toBeNull();
    expect(latest!.loading).toBe(false);
    expect(latest!.error).toBeNull();
    expect(latest!.tripBookings.map((b) => b.id)).toEqual([
      "rental:rb-1",
      "hotel:hb-1",
    ]);
    expect(latest!.otherBookings.map((b) => b.id)).toEqual(["hotel:hb-other"]);

    await act(async () => {
      root.unmount();
    });
  });

  it("surfaces a sanitized error when all three booking sources fail", async () => {
    mockHotelApi.mockRejectedValue(new Error("SQLSTATE 500 internal error"));
    mockGetMyRestaurantReservations.mockRejectedValue(
      new Error("ECONNREFUSED"),
    );
    mockGetMyRentalBookings.mockRejectedValue(new Error("timeout"));

    let latest: UseTripBookingsResult | null = null;
    function Harness() {
      latest = useTripBookings(sampleTrip, true);
      return null;
    }

    const container = document.createElement("div");
    const root = createRoot(container);

    await act(async () => {
      root.render(React.createElement(Harness));
    });
    await flushEffects();

    expect(latest!.loading).toBe(false);
    expect(latest!.tripBookings).toEqual([]);
    expect(latest!.error).toBeTruthy();
    expect(latest!.error).not.toContain("SQLSTATE");

    await act(async () => {
      root.unmount();
    });
  });
});
