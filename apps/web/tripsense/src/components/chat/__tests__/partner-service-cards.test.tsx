import * as React from "react";
import { act } from "react";
import { createRoot } from "react-dom/client";
import { beforeEach, describe, expect, it, vi } from "vitest";
import { I18nProvider } from "@/i18n";
import { PartnerServiceCards } from "../partner-service-cards";

const mockGetItinerary = vi.fn();
const mockCreateItineraryItem = vi.fn();
const mockUpdateItineraryItem = vi.fn();

vi.mock("@/features/trip-management/services/trip-management-api", () => ({
  getItinerary: (...args: unknown[]) => mockGetItinerary(...args),
  createItineraryItem: (...args: unknown[]) => mockCreateItineraryItem(...args),
  updateItineraryItem: (...args: unknown[]) => mockUpdateItineraryItem(...args),
  isUuid: (val: string) => /^[0-9a-f-]{36}$/i.test(val),
}));

vi.mock("@/features/partner/components/hotel-reservation-dialog", () => ({
  HotelReservationDialog: ({
    hotel,
    defaultCheckIn,
    defaultCheckOut,
    open,
  }: {
    hotel: { displayName: string };
    defaultCheckIn?: string;
    defaultCheckOut?: string;
    open: boolean;
  }) =>
    open ? (
      <div
        data-testid="chat-hotel-booking-modal"
        data-checkin={defaultCheckIn || ""}
        data-checkout={defaultCheckOut || ""}
      >
        {hotel.displayName}
      </div>
    ) : null,
}));

vi.mock("@/features/partner/components/rental-reservation-dialog", () => ({
  RentalReservationDialog: ({
    rentalItem,
    defaultPickupAt,
    open,
  }: {
    rentalItem: { name: string };
    defaultPickupAt?: string;
    open: boolean;
  }) =>
    open ? (
      <div
        data-testid="chat-rental-booking-modal"
        data-pickup={defaultPickupAt || ""}
      >
        {rentalItem.name}
      </div>
    ) : null,
}));

vi.mock("@/features/partner/components/restaurant-reservation-dialog", () => ({
  RestaurantReservationDialog: ({
    businessId,
    restaurantName,
    defaultDate,
    defaultTime,
    defaultPartySize,
    menu,
    open,
  }: {
    businessId: string;
    restaurantName: string;
    defaultDate?: string | null;
    defaultTime?: string | null;
    defaultPartySize?: number | null;
    menu?: unknown[];
    open: boolean;
  }) =>
    open ? (
      <div
        data-testid="chat-restaurant-booking-modal"
        data-business-id={businessId}
        data-date={defaultDate || ""}
        data-time={defaultTime || ""}
        data-party-size={String(defaultPartySize ?? "")}
        data-menu-count={String(menu?.length ?? 0)}
      >
        {restaurantName}
      </div>
    ) : null,
}));

describe("PartnerServiceCards (AI Chat Carousel)", () => {
  beforeEach(() => {
    vi.clearAllMocks();
    mockGetItinerary.mockResolvedValue({
      tripId: "trip-1",
      revision: 2,
      days: [{ id: "day-1", dayNumber: 1, date: "2026-12-10", version: 1, items: [] }],
    });
    mockCreateItineraryItem.mockResolvedValue({});
  });

  it("renders hotel & rental carousels, pre-fills dates from tripPreferences, and adds stay to trip", async () => {
    const container = document.createElement("div");
    const root = createRoot(container);

    await act(async () => {
      root.render(
        <I18nProvider initialLocale="vi">
          <PartnerServiceCards
            activeTrip={{ id: "trip-1", name: "Chuyến đi Đà Nẵng" }}
            tripPreferences={{
              when: {
                type: "dates",
                startDate: "2026-12-10",
                endDate: "2026-12-12",
              },
              who: { adults: 2, children: 0, infants: 0, pets: 0 },
            }}
            data={{
              destination: "Đà Nẵng",
              nightsCount: 2,
              rentalDaysCount: 3,
              hotels: [
                {
                  hotel: {
                    id: "h-1",
                    ownerUserId: "o-1",
                    displayName: "M Hotel Đà Nẵng",
                    address: "Mỹ Khê, Đà Nẵng",
                    destination: "Đà Nẵng",
                    verifiedPartner: true,
                    acceptingNew: true,
                    hasDirectInventory: true,
                    minPricePerNight: 1100000,
                  },
                  photoUrl: "https://res.cloudinary.com/demo/m-hotel.jpg",
                  estimatedTripTotal: 2200000,
                },
              ],
              rentals: [
                {
                  rental: {
                    id: "r-1",
                    ownerUserId: "o-2",
                    displayName: "Da Nang Scooter Fleet",
                    address: "Hải Châu",
                    destination: "Đà Nẵng",
                    verifiedPartner: true,
                    acceptingNew: true,
                    hasDirectInventory: true,
                    minPricePerDay: 130000,
                    items: [],
                  },
                  featuredItem: {
                    id: "ri-1",
                    businessId: "r-1",
                    name: "Honda Lead",
                    category: "MOTORBIKE_SCOOTER",
                    images: [],
                    pricePerDay: 130000,
                    depositAmount: 500000,
                    totalInventory: 4,
                    deliveryAvailable: true,
                    pickupOption: "BOTH",
                    specifications: {},
                    active: true,
                    createdAt: "2026-12-01T00:00:00Z",
                    updatedAt: "2026-12-01T00:00:00Z",
                  },
                  estimatedTripTotal: 390000,
                },
              ],
            }}
          />
        </I18nProvider>,
      );
    });

    expect(
      container.querySelector('[data-testid="chat-partner-hotel-h-1"]'),
    ).not.toBeNull();
    expect(
      container.querySelector('[data-testid="chat-partner-rental-ri-1"]'),
    ).not.toBeNull();

    // Add hotel to Day 1
    await act(async () => {
      (
        container.querySelector(
          '[data-testid="chat-partner-hotel-select-h-1"]',
        ) as HTMLButtonElement | null
      )?.click();
    });
    expect(mockCreateItineraryItem).toHaveBeenCalledTimes(1);

    // Open hotel booking modal pre-filled with trip dates
    await act(async () => {
      (
        container.querySelector(
          '[data-testid="chat-partner-hotel-book-h-1"]',
        ) as HTMLButtonElement | null
      )?.click();
    });
    const hotelModal = container.querySelector(
      '[data-testid="chat-hotel-booking-modal"]',
    );
    expect(hotelModal?.getAttribute("data-checkin")).toBe("2026-12-10");
    expect(hotelModal?.getAttribute("data-checkout")).toBe("2026-12-12");

    await act(async () => {
      root.unmount();
    });
  });

  it("renders nothing when both hotels and rentals are empty", async () => {
    const container = document.createElement("div");
    const root = createRoot(container);

    await act(async () => {
      root.render(
        <I18nProvider initialLocale="vi">
          <PartnerServiceCards
            data={{ destination: "Sapa", hotels: [], rentals: [] }}
          />
        </I18nProvider>,
      );
    });

    expect(container.innerHTML).toBe("");

    await act(async () => {
      root.unmount();
    });
  });

  it("renders visual dish-strip partner restaurant carousel, adds meal to itinerary, and pre-fills reservation dialog", async () => {
    const container = document.createElement("div");
    const root = createRoot(container);

    await act(async () => {
      root.render(
        <I18nProvider initialLocale="vi">
          <PartnerServiceCards
            activeTrip={{ id: "trip-1", name: "Chuyến đi Đà Nẵng" }}
            tripPreferences={{
              when: {
                type: "dates",
                startDate: "2026-12-10",
                endDate: "2026-12-12",
              },
              who: { adults: 2, children: 1, infants: 0, pets: 0 },
            }}
            data={{
              destination: "Đà Nẵng",
              kind: "RESTAURANT",
              restaurants: [
                {
                  restaurant: {
                    id: "rest-1",
                    ownerUserId: "o-rest-1",
                    displayName: "Bếp Biển Mỹ Khê",
                    address: "Võ Nguyên Giáp, Đà Nẵng",
                    destination: "Đà Nẵng",
                    openingHours: "10:00 - 22:00",
                    cuisineTags: ["Hải sản", "Đặc sản miền Trung"],
                    verifiedPartner: true,
                    acceptingNew: true,
                    menu: [
                      {
                        id: "d-1",
                        name: "Gỏi cá trích",
                        price: 145000,
                        imageUrl: "https://res.cloudinary.com/demo/goi-ca.jpg",
                        available: true,
                        displayOrder: 1,
                      },
                    ],
                  },
                  featuredDishes: [
                    {
                      id: "d-1",
                      name: "Gỏi cá trích",
                      price: 145000,
                      imageUrl: "https://res.cloudinary.com/demo/goi-ca.jpg",
                      available: true,
                      displayOrder: 1,
                    },
                  ],
                  minDishPrice: 145000,
                  maxDishPrice: 320000,
                },
              ],
            }}
          />
        </I18nProvider>,
      );
    });

    const card = container.querySelector(
      '[data-testid="chat-partner-restaurant-rest-1"]',
    );
    expect(card).not.toBeNull();
    expect(card?.innerHTML).toContain("goi-ca.jpg");

    await act(async () => {
      (
        container.querySelector(
          '[data-testid="chat-partner-restaurant-add-rest-1"]',
        ) as HTMLButtonElement | null
      )?.click();
    });
    expect(mockCreateItineraryItem).toHaveBeenCalledTimes(1);
    expect(mockCreateItineraryItem.mock.calls[0][2]).toMatchObject({
      type: "MEAL",
      title: "Bếp Biển Mỹ Khê",
      startTime: "19:00",
    });

    await act(async () => {
      (
        container.querySelector(
          '[data-testid="chat-partner-restaurant-book-rest-1"]',
        ) as HTMLButtonElement | null
      )?.click();
    });
    const modal = container.querySelector(
      '[data-testid="chat-restaurant-booking-modal"]',
    );
    expect(modal?.getAttribute("data-business-id")).toBe("rest-1");
    expect(modal?.getAttribute("data-date")).toBe("2026-12-10");
    expect(modal?.getAttribute("data-time")).toBe("19:00");
    expect(modal?.getAttribute("data-party-size")).toBe("3");
    expect(modal?.getAttribute("data-menu-count")).toBe("1");

    await act(async () => {
      root.unmount();
    });
  });
});
