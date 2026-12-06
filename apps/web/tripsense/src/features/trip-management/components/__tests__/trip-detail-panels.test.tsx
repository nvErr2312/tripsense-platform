import * as React from "react";
import { act } from "react";
import { createRoot } from "react-dom/client";
import { describe, expect, it, vi } from "vitest";
import { I18nProvider } from "@/i18n";
import {
  TripBookingsPanel,
  TripIdeasPanel,
  TripLinkedChatsPanel,
  TripMediaGalleryPanel,
  TripPreferencesPanel,
  collectTripMediaPhotos,
  countConfiguredTripPreferences,
  stripFlexibleMetadataFromNotes,
} from "../panels";
import { formatShortRange } from "../../utils/format";
import type { ItineraryResponse, TripResponse } from "../../types";
import type { TripPlace } from "@/features/place-actions/types";

vi.mock("@/components/ui/dialog", () => ({
  Dialog: ({
    children,
    open,
  }: {
    children: React.ReactNode;
    open?: boolean;
  }) => (open ? <div data-testid="mock-lightbox-dialog">{children}</div> : null),
  DialogContent: ({ children }: { children: React.ReactNode }) => (
    <div>{children}</div>
  ),
  DialogHeader: ({ children }: { children: React.ReactNode }) => (
    <div>{children}</div>
  ),
  DialogTitle: ({ children }: { children: React.ReactNode }) => (
    <h2>{children}</h2>
  ),
  DialogDescription: ({ children }: { children: React.ReactNode }) => (
    <p>{children}</p>
  ),
}));

const sampleTrip = {
  id: "trip-1",
  name: "Da Nang Beach Retreat",
  destinationName: "Da Nang",
  startDate: "2026-12-10",
  endDate: "2026-12-12",
  travelerCount: 2,
  budgetAmount: 5000000,
  budgetCurrency: "VND",
  notes: "[FLEXIBLE_DATES:3:december] Sunset seafood by My Khe Beach",
  visibility: "PRIVATE",
  coverImageUrl: "https://cdn.example.com/cover.jpg",
} as unknown as TripResponse;

const sampleItinerary: ItineraryResponse = {
  tripId: "trip-1",
  revision: 2,
  days: [
    {
      id: "day-1",
      dayNumber: 1,
      date: "2026-12-10",
      version: 1,
      items: [
        {
          id: "item-morning",
          dayId: "day-1",
          placeId: null,
          placeRef: "ref-1",
          sourceItemKey: null,
          type: "PLACE",
          title: "Linh Ung Pagoda",
          startTime: "08:30:00",
          endTime: "10:00:00",
          durationMinutes: 90,
          notes: null,
          status: "PLANNED",
          sortOrder: 100,
          placeNameSnapshot: "Linh Ung Pagoda",
          placeAddressSnapshot: "Son Tra, Da Nang",
          latSnapshot: 16.1,
          lngSnapshot: 108.27,
          version: 1,
          warnings: [],
        },
        {
          id: "item-evening",
          dayId: "day-1",
          placeId: null,
          placeRef: "ref-2",
          sourceItemKey: null,
          type: "MEAL",
          title: "My Khe Seafood",
          startTime: "19:00:00",
          endTime: "20:30:00",
          durationMinutes: 90,
          notes: null,
          status: "PLANNED",
          sortOrder: 200,
          placeNameSnapshot: "My Khe Seafood",
          placeAddressSnapshot: "Vo Nguyen Giap, Da Nang",
          latSnapshot: 16.06,
          lngSnapshot: 108.24,
          version: 1,
          warnings: [],
        },
      ],
    },
  ],
};

const sampleIdeas: TripPlace[] = [
  {
    id: "idea-1",
    tripId: "trip-1",
    placeRef: "ref-idea-1",
    placeNameSnapshot: "Dragon Bridge",
    placeAddressSnapshot: "Hai Chau, Da Nang",
    addedAt: "2026-12-01T00:00:00Z",
    version: 1,
  },
];

describe("Phase 3 shared Trip Detail panels", () => {
  it("strips flexible metadata tokens and counts configured trip preferences", () => {
    expect(stripFlexibleMetadataFromNotes(sampleTrip.notes)).toBe(
      "Sunset seafood by My Khe Beach",
    );
    expect(
      stripFlexibleMetadataFromNotes(
        "Travel preference: 2 days flexible (Tháng 12). Evening walk",
      ),
    ).toBe("Evening walk");
    expect(countConfiguredTripPreferences(sampleTrip)).toBe(5);
  });

  it("formats short date ranges cleanly in both Vietnamese and English locales", () => {
    expect(formatShortRange("2026-12-03", "2026-12-04", "vi")).toBe(
      "3 – 4 thg 12",
    );
    expect(formatShortRange("2026-11-28", "2026-12-02", "vi")).toBe(
      "28 thg 11 – 2 thg 12",
    );
    expect(formatShortRange("2026-12-03", "2026-12-04", "en")).toBe(
      "Dec 3 - 4",
    );
  });

  it("collects deduplicated photos across itinerary, ideas, and trip cover", () => {
    const photos = collectTripMediaPhotos({
      trip: sampleTrip,
      itinerary: sampleItinerary,
      photoUrls: {
        "item-morning": "https://cdn.example.com/linh-ung.jpg",
        "item-evening": "https://cdn.example.com/linh-ung.jpg", // duplicate URL
      },
      ideas: sampleIdeas,
      ideaPhotoUrls: {
        "ref-idea-1": "https://cdn.example.com/dragon-bridge.jpg",
      },
      dayLabelFn: (n) => `Day ${n}`,
      ideaLabel: "Ideas",
      coverLabel: "Trip cover",
    });

    expect(photos.map((p) => p.url)).toEqual([
      "https://cdn.example.com/linh-ung.jpg",
      "https://cdn.example.com/dragon-bridge.jpg",
      "https://cdn.example.com/cover.jpg",
    ]);
  });

  it("renders TripMediaGalleryPanel mosaic and opens lightbox with item detail trigger", async () => {
    const onOpenItemDetail = vi.fn();
    const container = document.createElement("div");
    const root = createRoot(container);

    await act(async () => {
      root.render(
        <I18nProvider initialLocale="en">
          <TripMediaGalleryPanel
            trip={sampleTrip}
            itinerary={sampleItinerary}
            photoUrls={{
              "item-morning": "https://cdn.example.com/linh-ung.jpg",
            }}
            onOpenItemDetail={onOpenItemDetail}
          />
        </I18nProvider>,
      );
    });

    const thumbBtn = container.querySelector(
      '[data-testid="trip-media-tile-item:item-morning"]',
    ) as HTMLButtonElement | null;
    expect(thumbBtn).not.toBeNull();

    await act(async () => {
      thumbBtn?.click();
    });

    expect(
      container.querySelector('[data-testid="mock-lightbox-dialog"]'),
    ).not.toBeNull();

    const detailBtn = Array.from(container.querySelectorAll("button")).find(
      (btn) => /detail/i.test(btn.textContent || ""),
    );
    expect(detailBtn).toBeTruthy();

    await act(async () => {
      detailBtn?.click();
    });

    expect(onOpenItemDetail).toHaveBeenCalledTimes(1);
    expect(onOpenItemDetail).toHaveBeenCalledWith(
      sampleItinerary.days[0].items[0],
      "https://cdn.example.com/linh-ung.jpg",
    );

    await act(async () => {
      root.unmount();
    });
  });

  it("renders TripBookingsPanel matched bookings and empty state CTAs", async () => {
    const container = document.createElement("div");
    const root = createRoot(container);

    await act(async () => {
      root.render(
        <I18nProvider initialLocale="en">
          <TripBookingsPanel
            tripBookings={[
              {
                id: "hotel:1",
                vertical: "HOTEL",
                title: "M Hotel Da Nang",
                subtitle: "Ocean Deluxe",
                dateLabel: "10/12/2026 → 12/12/2026",
                status: "CONFIRMED",
                totalAmount: 3200000,
                currency: "VND",
                matchesTrip: true,
                href: "/reservations?tab=hotels",
              },
            ]}
            otherBookingsCount={2}
          />
        </I18nProvider>,
      );
    });

    expect(container.textContent).toContain("M Hotel Da Nang");
    expect(container.textContent).toContain("2 bookings from other trips");

    await act(async () => {
      root.render(
        <I18nProvider initialLocale="en">
          <TripBookingsPanel tripBookings={[]} otherBookingsCount={0} />
        </I18nProvider>,
      );
    });

    expect(container.textContent).toContain("No bookings linked to this trip yet");
    expect(container.textContent).toContain("Browse hotels");

    await act(async () => {
      root.unmount();
    });
  });

  it("renders TripPreferencesPanel without raw flexible token and wires edit CTA", async () => {
    const onEditTrip = vi.fn();
    const container = document.createElement("div");
    const root = createRoot(container);

    await act(async () => {
      root.render(
        <I18nProvider initialLocale="en">
          <TripPreferencesPanel trip={sampleTrip} onEditTrip={onEditTrip} />
        </I18nProvider>,
      );
    });

    expect(container.textContent).toContain("Sunset seafood by My Khe Beach");
    expect(container.textContent).not.toContain("[FLEXIBLE_DATES");

    const editBtn = Array.from(container.querySelectorAll("button")).find(
      (btn) => /edit/i.test(btn.textContent || ""),
    );
    expect(editBtn).toBeTruthy();

    await act(async () => {
      editBtn?.click();
    });

    expect(onEditTrip).toHaveBeenCalledWith(sampleTrip);

    await act(async () => {
      root.unmount();
    });
  });

  it("renders TripIdeasPanel and TripLinkedChatsPanel cleanly", async () => {
    const onOpenIdeaDetail = vi.fn();
    const onRemoveIdea = vi.fn();
    const container = document.createElement("div");
    const root = createRoot(container);

    await act(async () => {
      root.render(
        <I18nProvider initialLocale="en">
          <TripIdeasPanel
            ideas={sampleIdeas}
            ideaPhotoUrls={{}}
            days={sampleItinerary.days}
            onOpenIdeaDetail={onOpenIdeaDetail}
            onRemoveIdea={onRemoveIdea}
          />
          <TripLinkedChatsPanel
            tripId="trip-1"
            sessions={[
              {
                id: "chat-1",
                title: "Da Nang Beach Food Ideas",
                updatedAt: "2026-12-03T10:00:00Z",
              },
            ]}
            showStartButton
          />
        </I18nProvider>,
      );
    });

    expect(container.textContent).toContain("Dragon Bridge");
    expect(container.textContent).toContain("Da Nang Beach Food Ideas");
    expect(container.textContent).toContain("New AI chat");

    await act(async () => {
      root.unmount();
    });
  });
});
