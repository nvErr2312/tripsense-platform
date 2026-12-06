import * as React from "react";
import { act } from "react";
import { createRoot } from "react-dom/client";
import { beforeEach, describe, expect, it, vi } from "vitest";
import {
  resolveInstantPhoto,
  resolveItemPlaceKey,
  TripDetailPanel,
} from "../trip-detail-panel";
import type { ItineraryResponse, TripResponse } from "@/features/trip-management/types";

const mockGetItinerary = vi.fn();
const mockGetBookableTripStays = vi.fn();
const mockGetTripPartnerRecommendations = vi.fn();
const mockGetTripItineraryEngagement = vi.fn();
const mockReorderItineraryItems = vi.fn();
const mockUpdateItineraryItem = vi.fn();
const mockCreateItineraryItem = vi.fn();
const mockGetPlaceBatchSnapshots = vi.fn();
const mockSearchPlaces = vi.fn();
const mockFetchTripAiChats = vi.fn();
const mockHotelApi = vi.fn();
const mockGetMyRestaurantReservations = vi.fn();
const mockGetMyRentalBookings = vi.fn();
const mockDeleteTrip = vi.fn();

vi.mock("@/i18n", () => ({
  useTranslation: () => ({
    locale: "vi",
    t: (key: string) => key,
  }),
}));

vi.mock("@/features/trip-management/components/trip-members-dialog", () => ({
  TripMembersDialog: () => null,
}));

vi.mock("@/features/trip-management/services/collaboration-events", () => ({
  streamCollaborationEvents: vi.fn().mockResolvedValue(undefined),
}));

vi.mock("@/features/trip-management/services/trip-management-api", () => ({
  getItinerary: (...args: unknown[]) => mockGetItinerary(...args),
  getBookableTripStays: (...args: unknown[]) => mockGetBookableTripStays(...args),
  getTripPartnerRecommendations: (...args: unknown[]) =>
    mockGetTripPartnerRecommendations(...args),
  getTripItineraryEngagement: (...args: unknown[]) =>
    mockGetTripItineraryEngagement(...args),
  updateTrip: vi.fn(),
  deleteTrip: (...args: unknown[]) => mockDeleteTrip(...args),
  deleteItineraryItem: vi.fn(),
  createItineraryItem: (...args: unknown[]) => mockCreateItineraryItem(...args),
  updateItineraryItem: (...args: unknown[]) => mockUpdateItineraryItem(...args),
  reorderItineraryItems: (...args: unknown[]) => mockReorderItineraryItems(...args),
}));

vi.mock("@/hooks/use-ai-chats", () => ({
  fetchTripAiChatsQueryFn: (...args: unknown[]) => mockFetchTripAiChats(...args),
}));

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

vi.mock("@/features/auth/store/use-auth-store", () => {
  const fn = (selector: (state: { isAuthenticated: boolean }) => unknown) =>
    selector({ isAuthenticated: true });
  return {
    useAuthStore: Object.assign(fn, {
      subscribe: () => () => {},
      getState: () => ({ isAuthenticated: true }),
    }),
  };
});

vi.mock("@/features/places/services/places-api", () => ({
  getPlaceBatchSnapshots: (...args: unknown[]) => mockGetPlaceBatchSnapshots(...args),
  searchPlaces: (...args: unknown[]) => mockSearchPlaces(...args),
}));

const sampleTrip: TripResponse = {
  id: "trip-1",
  name: "Chuyến đi Đà Nẵng",
  destinationName: "Đà Nẵng",
  startDate: "2026-12-16",
  endDate: "2026-12-18",
  travelerCount: 1,
  budgetAmount: null,
  budgetCurrency: null,
  notes: null,
  status: "DRAFT",
  visibility: "PRIVATE",
  ownerId: "user-1",
  createdAt: "2026-11-14T00:00:00Z",
  updatedAt: "2026-11-14T00:00:00Z",
} as unknown as TripResponse;

const sampleItinerary: ItineraryResponse = {
  tripId: "trip-1",
  days: [
    {
      id: "day-1",
      dayNumber: 1,
      date: "2026-12-16",
      version: 1,
      items: [
        {
          id: "item-linh-ung",
          dayId: "day-1",
          placeId: null,
          placeRef: "place-linh-ung",
          sourceItemKey: "key-linh-ung",
          type: "PLACE",
          title: "Cổng Chùa Linh Ứng",
          startTime: "08:30:00",
          endTime: "11:00:00",
          durationMinutes: 150,
          notes: null,
          status: "PLANNED",
          sortOrder: 100,
          placeNameSnapshot: "Cổng Chùa Linh Ứng",
          placeAddressSnapshot: "Sơn Trà, Đà Nẵng",
          latSnapshot: null,
          lngSnapshot: null,
          version: 1,
          warnings: [],
        },
        {
          id: "item-ngu-hanh-son",
          dayId: "day-1",
          placeId: null,
          placeRef: "place-ngu-hanh-son",
          sourceItemKey: "key-nhs",
          type: "PLACE",
          title: "Ngũ Hành Sơn",
          startTime: "14:00:00",
          endTime: "16:30:00",
          durationMinutes: 150,
          notes: null,
          status: "PLANNED",
          sortOrder: 200,
          placeNameSnapshot: "Ngũ Hành Sơn",
          placeAddressSnapshot: "Ngũ Hành Sơn, Đà Nẵng",
          latSnapshot: null,
          lngSnapshot: null,
          version: 1,
          warnings: [],
        },
      ],
    },
  ],
};

async function flushEffects() {
  await act(async () => {
    await Promise.resolve();
    await new Promise((r) => setTimeout(r, 0));
  });
}

describe("TripDetailPanel canonical photo resolution", () => {
  beforeEach(() => {
    vi.clearAllMocks();
    mockGetItinerary.mockResolvedValue(sampleItinerary);
    mockSearchPlaces.mockResolvedValue({ success: true, data: [] });
    mockFetchTripAiChats.mockResolvedValue([
      {
        id: "chat-trip-1",
        tripId: "trip-1",
        title: "Lên lịch Đà Nẵng",
        updatedAt: "2026-12-03T10:00:00Z",
      },
    ]);
    mockHotelApi.mockResolvedValue([]);
    mockGetMyRestaurantReservations.mockResolvedValue([]);
    mockGetMyRentalBookings.mockResolvedValue([]);
    mockGetTripPartnerRecommendations.mockResolvedValue({
      tripId: "trip-1",
      destination: "Đà Nẵng",
      nightsCount: 2,
      rentalDaysCount: 3,
      hotels: [],
      rentals: [],
      restaurants: [],
      bookableRestaurantsByItemId: {},
    });
    mockDeleteTrip.mockResolvedValue(undefined);
  });

  it("prefers placeRef over null placeId and matches instant photos by placeRef or sourceItemKey", () => {
    expect(resolveItemPlaceKey({ placeId: null, placeRef: " place-ref-1 " })).toBe("place-ref-1");
    expect(resolveItemPlaceKey({ placeId: "uuid-1", placeRef: null })).toBe("uuid-1");
    expect(
      resolveInstantPhoto(
        { placeId: null, placeRef: "place-linh-ung", sourceItemKey: "k1" },
        { "place-linh-ung": "https://res.cloudinary.com/demo/linh-ung.jpg" },
      ),
    ).toBe("https://res.cloudinary.com/demo/linh-ung.jpg");
    expect(
      resolveInstantPhoto(
        { placeId: null, placeRef: null, sourceItemKey: "k1" },
        { k1: "https://res.cloudinary.com/demo/item-key.jpg" },
      ),
    ).toBe("https://res.cloudinary.com/demo/item-key.jpg");
  });

  it("uses batch-snapshots with item.placeRef (avoiding searchPlaces fallback) when placeId is null", async () => {
    mockGetPlaceBatchSnapshots.mockResolvedValue({
      "place-linh-ung": {
        id: "place-linh-ung",
        name: "Cổng Chùa Linh Ứng",
        primaryPhoto: { url: "https://res.cloudinary.com/demo/linh-ung.jpg" },
      },
      "place-ngu-hanh-son": {
        id: "place-ngu-hanh-son",
        name: "Ngũ Hành Sơn",
        primaryPhoto: { url: "https://res.cloudinary.com/demo/nhs.jpg" },
      },
    });

    const container = document.createElement("div");
    const root = createRoot(container);

    await act(async () => {
      root.render(<TripDetailPanel trip={sampleTrip} onClose={vi.fn()} />);
    });
    await flushEffects();

    expect(mockGetPlaceBatchSnapshots).toHaveBeenCalledTimes(1);
    expect(mockGetPlaceBatchSnapshots.mock.calls[0][0]).toEqual([
      "place-linh-ung",
      "place-ngu-hanh-son",
    ]);
    expect(mockGetPlaceBatchSnapshots.mock.calls[0][1]).toBe(true);
    expect(mockSearchPlaces).not.toHaveBeenCalled();

    const imgs = Array.from(container.querySelectorAll("img"));
    expect(imgs.map((img) => img.getAttribute("src"))).toEqual([
      "https://res.cloudinary.com/demo/linh-ung.jpg",
      "https://res.cloudinary.com/demo/nhs.jpg",
    ]);

    await act(async () => {
      root.unmount();
    });
  });

  it("renders knownPlacePhotos immediately at 0ms and skips redundant batch-snapshots calls", async () => {
    const container = document.createElement("div");
    const root = createRoot(container);

    await act(async () => {
      root.render(
        <TripDetailPanel
          trip={sampleTrip}
          knownPlacePhotos={{
            "place-linh-ung": "https://res.cloudinary.com/demo/chat-linh-ung.jpg",
            "key-nhs": "https://res.cloudinary.com/demo/chat-nhs.jpg",
          }}
          onClose={vi.fn()}
        />,
      );
    });
    await flushEffects();

    expect(mockGetPlaceBatchSnapshots).not.toHaveBeenCalled();
    expect(mockSearchPlaces).not.toHaveBeenCalled();

    const imgs = Array.from(container.querySelectorAll("img"));
    expect(imgs.map((img) => img.getAttribute("src"))).toEqual([
      "https://res.cloudinary.com/demo/chat-linh-ung.jpg",
      "https://res.cloudinary.com/demo/chat-nhs.jpg",
    ]);

    await act(async () => {
      root.unmount();
    });
  });

  it("switches to ZioMap when the map toggle button is clicked", async () => {
    mockGetPlaceBatchSnapshots.mockResolvedValue({});
    const onOpenMap = vi.fn();
    const container = document.createElement("div");
    const root = createRoot(container);

    await act(async () => {
      root.render(
        <TripDetailPanel
          trip={sampleTrip}
          knownPlacePhotos={{
            "place-linh-ung": "https://res.cloudinary.com/demo/chat-linh-ung.jpg",
            "key-nhs": "https://res.cloudinary.com/demo/chat-nhs.jpg",
          }}
          onOpenMap={onOpenMap}
          onClose={vi.fn()}
        />,
      );
    });
    await flushEffects();

    const mapToggleBtn = container.querySelector('[data-testid="trip-detail-map-toggle"]') as HTMLButtonElement | null;
    expect(mapToggleBtn).not.toBeNull();

    await act(async () => {
      mapToggleBtn?.click();
    });
    expect(onOpenMap).toHaveBeenCalledTimes(1);

    await act(async () => {
      root.unmount();
    });
  });

  it("opens right-side place detail drawer callback when clicking an itinerary item", async () => {
    mockGetPlaceBatchSnapshots.mockResolvedValue({});
    const onOpenPlaceDetail = vi.fn();
    const container = document.createElement("div");
    const root = createRoot(container);

    await act(async () => {
      root.render(
        <TripDetailPanel
          trip={sampleTrip}
          knownPlacePhotos={{
            "place-linh-ung": "https://res.cloudinary.com/demo/chat-linh-ung.jpg",
            "key-nhs": "https://res.cloudinary.com/demo/chat-nhs.jpg",
          }}
          onOpenPlaceDetail={onOpenPlaceDetail}
          onClose={vi.fn()}
        />,
      );
    });
    await flushEffects();

    const triggerBtn = container.querySelector(
      '[data-testid="trip-item-detail-item-linh-ung"]',
    ) as HTMLButtonElement | null;
    expect(triggerBtn).not.toBeNull();

    await act(async () => {
      triggerBtn?.click();
    });

    expect(onOpenPlaceDetail).toHaveBeenCalledTimes(1);
    expect(onOpenPlaceDetail).toHaveBeenCalledWith(
      expect.objectContaining({
        id: "item-linh-ung",
        placeRef: "place-linh-ung",
        title: "Cổng Chùa Linh Ứng",
      }),
      "https://res.cloudinary.com/demo/chat-linh-ung.jpg",
    );

    await act(async () => {
      root.unmount();
    });
  });

  it("sorts day items chronologically with preserveTimes=true inside AI Chat TripDetailPanel", async () => {
    const outOfOrderItinerary: ItineraryResponse = {
      tripId: "trip-1",
      revision: 3,
      days: [
        {
          id: "day-1",
          dayNumber: 1,
          date: "2026-12-16",
          version: 2,
          items: [
            sampleItinerary.days[0].items[1], // 14:00
            sampleItinerary.days[0].items[0], // 08:30
          ],
        },
      ],
    };
    mockGetItinerary.mockResolvedValue(outOfOrderItinerary);
    mockReorderItineraryItems.mockResolvedValue({
      ...outOfOrderItinerary.days[0],
      version: 3,
      items: [
        sampleItinerary.days[0].items[0],
        sampleItinerary.days[0].items[1],
      ],
    });

    const container = document.createElement("div");
    const root = createRoot(container);

    await act(async () => {
      root.render(
        <TripDetailPanel
          trip={sampleTrip}
          knownPlacePhotos={{
            "place-linh-ung": "https://res.cloudinary.com/demo/chat-linh-ung.jpg",
            "key-nhs": "https://res.cloudinary.com/demo/chat-nhs.jpg",
          }}
          onClose={vi.fn()}
        />,
      );
    });
    await flushEffects();

    const sortBtn = container.querySelector(
      '[data-testid="sort-day-by-time-day-1"]',
    ) as HTMLButtonElement | null;
    expect(sortBtn).not.toBeNull();

    await act(async () => {
      sortBtn?.click();
    });
    await flushEffects();

    expect(mockReorderItineraryItems).toHaveBeenCalledTimes(1);
    expect(mockReorderItineraryItems).toHaveBeenCalledWith(
      "trip-1",
      "day-1",
      expect.objectContaining({
        orderedItemIds: ["item-linh-ung", "item-ngu-hanh-son"],
        preserveTimes: true,
        version: 2,
        expectedTripRevision: 3,
      }),
    );

    await act(async () => {
      root.unmount();
    });
  });

  it("gates book CTA strictly by backend getBookableTripStays map in AI planner drawer", async () => {
    mockGetPlaceBatchSnapshots.mockResolvedValue({});
    const itineraryWithHotelAndMeal: ItineraryResponse = {
      tripId: "trip-1",
      revision: 4,
      days: [
        {
          id: "day-1",
          dayNumber: 1,
          date: "2026-12-16",
          version: 1,
          items: [
            {
              id: "item-meal-1",
              dayId: "day-1",
              placeId: null,
              placeRef: "place-mi-quang",
              sourceItemKey: "k-meal",
              type: "MEAL",
              title: "Mì Quảng Thi",
              startTime: "08:00:00",
              endTime: "09:00:00",
              durationMinutes: 60,
              notes: null,
              status: "PLANNED",
              sortOrder: 100,
              placeNameSnapshot: "Mì Quảng Thi",
              placeAddressSnapshot: "Đà Nẵng",
              latSnapshot: null,
              lngSnapshot: null,
              version: 1,
              warnings: [],
            },
            {
              id: "item-hotel-unregistered",
              dayId: "day-1",
              placeId: null,
              placeRef: "place-unregistered",
              sourceItemKey: "k-hotel-unreg",
              type: "HOTEL",
              title: "Third Party Hotel",
              startTime: "14:00:00",
              endTime: "15:00:00",
              durationMinutes: 60,
              notes: null,
              status: "PLANNED",
              sortOrder: 200,
              placeNameSnapshot: "Third Party Hotel",
              placeAddressSnapshot: "Đà Nẵng",
              latSnapshot: null,
              lngSnapshot: null,
              version: 1,
              warnings: [],
            },
            {
              id: "item-hotel-partner",
              dayId: "day-1",
              placeId: "place-partner-1",
              placeRef: "place-partner-1",
              sourceItemKey: "k-hotel-partner",
              type: "HOTEL",
              title: "Partner Hotel Da Nang",
              startTime: "16:00:00",
              endTime: "17:00:00",
              durationMinutes: 60,
              notes: null,
              status: "PLANNED",
              sortOrder: 300,
              placeNameSnapshot: "Partner Hotel Da Nang",
              placeAddressSnapshot: "Đà Nẵng",
              latSnapshot: null,
              lngSnapshot: null,
              version: 1,
              warnings: [],
            },
          ],
        },
      ],
    };
    mockGetItinerary.mockResolvedValue(itineraryWithHotelAndMeal);
    mockGetTripItineraryEngagement.mockResolvedValue({
      "item-meal-1": {
        itemId: "item-meal-1",
        commentCount: 1,
        viewerReaction: null,
        reactionCounts: { HAHA: 2 },
      },
    });
    mockGetBookableTripStays.mockResolvedValue({
      "item-hotel-partner": {
        id: "biz-1",
        ownerUserId: "owner-1",
        displayName: "Partner Hotel Da Nang",
        address: "Đà Nẵng",
        verifiedPartner: true,
        acceptingNew: true,
        hasDirectInventory: true,
      },
    });

    const container = document.createElement("div");
    const root = createRoot(container);

    await act(async () => {
      root.render(<TripDetailPanel trip={sampleTrip} onClose={vi.fn()} />);
    });
    await flushEffects();

    expect(
      container.querySelector('[data-testid="book-stay-cta-item-meal-1"]'),
    ).toBeNull();
    expect(
      container.querySelector(
        '[data-testid="book-stay-cta-item-hotel-unregistered"]',
      ),
    ).toBeNull();
    expect(
      container.querySelector(
        '[data-testid="book-stay-cta-item-hotel-partner"]',
      ),
    ).not.toBeNull();
    expect(
      container.querySelector('[data-testid="reaction-chip-item-meal-1-HAHA"]')?.textContent,
    ).toContain("2");
    expect(
      container.querySelector('[data-testid="comment-toggle-item-meal-1"]')?.textContent,
    ).toContain("1");

    await act(async () => {
      root.unmount();
    });
  });

  it("renders shared Media, Bookings, and Chats panels and omits redundant Calendar tab", async () => {
    mockGetPlaceBatchSnapshots.mockResolvedValue({});
    const container = document.createElement("div");
    const root = createRoot(container);

    await act(async () => {
      root.render(
        <TripDetailPanel
          trip={sampleTrip}
          tripPreferences={{
            where: { location: "Đà Nẵng", isRoadTrip: false },
            when: { type: "flexible", durationDays: 2 },
            budget: { mode: "FLEXIBLE" },
          }}
          knownPlacePhotos={{
            "place-linh-ung": "https://res.cloudinary.com/demo/chat-linh-ung.jpg",
          }}
          onClose={vi.fn()}
        />,
      );
    });
    await flushEffects();

    // Redundant Calendar tab must NOT exist
    expect(
      container.querySelector('[data-testid="trip-panel-tab-calendar"]'),
    ).toBeNull();

    // Synced flexible preferences from ChatHeader render cleanly inside TripDetailPanel
    expect(container.textContent).toContain("2 ngày (Linh hoạt)");
    expect(container.textContent).toContain("aiPlanner.intake.budgetFlexible");
    expect(container.textContent).not.toContain("Dec 16");

    // Media tab
    await act(async () => {
      (
        container.querySelector(
          '[data-testid="trip-panel-tab-media"]',
        ) as HTMLButtonElement | null
      )?.click();
    });
    await flushEffects();
    expect(
      container.querySelector('[data-testid="trip-media-panel"]'),
    ).not.toBeNull();

    // Bookings tab
    await act(async () => {
      (
        container.querySelector(
          '[data-testid="trip-panel-tab-bookings"]',
        ) as HTMLButtonElement | null
      )?.click();
    });
    await flushEffects();
    expect(
      container.querySelector('[data-testid="trip-bookings-panel"]'),
    ).not.toBeNull();

    // Chats tab
    await act(async () => {
      (
        container.querySelector(
          '[data-testid="trip-panel-tab-chats"]',
        ) as HTMLButtonElement | null
      )?.click();
    });
    await flushEffects();
    expect(
      container.querySelector('[data-testid="trip-linked-chats-panel"]'),
    ).not.toBeNull();
    expect(container.textContent).toContain("Lên lịch Đà Nẵng");

    await act(async () => {
      root.unmount();
    });
  });

  it("never uses native window.confirm anywhere in TripDetailPanel source", async () => {
    const fs = await import("node:fs");
    const path = await import("node:path");
    const panelSrc = fs.readFileSync(
      path.resolve(__dirname, "../trip-detail-panel.tsx"),
      "utf8",
    );
    expect(panelSrc).not.toMatch(/\bwindow\.confirm\s*\(/);
    expect(panelSrc).toContain("<ConfirmationDialog");
  });
});

