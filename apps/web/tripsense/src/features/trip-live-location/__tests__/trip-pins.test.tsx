/** @vitest-environment jsdom */
import { act } from "react";
import { createRoot } from "react-dom/client";
import { beforeEach, describe, expect, it, vi } from "vitest";
import { searchPlaces } from "@/features/places/services/places-api";
import type { ItineraryResponse } from "@/features/trip-management/types";
import { useTripPins } from "../hooks/use-trip-pins";
import { ALL_DAYS, NO_DAYS, defaultDayChoice } from "../utils/trip-pins";

vi.mock("@/features/places/services/places-api", () => ({
  getPlaceBatchSnapshots: vi.fn().mockResolvedValue({}),
  searchPlaces: vi.fn(),
}));

const item = (id: string, type: string, title: string) => ({
  id,
  type,
  title,
  startTime: "08:30:00",
  placeId: null,
  placeNameSnapshot: null,
  latSnapshot: null,
  lngSnapshot: null,
});

const itinerary = {
  tripId: "t1",
  days: [
    {
      id: "d1",
      date: "2026-12-24",
      dayNumber: 1,
      items: [item("move", "TRANSFER", "Taxi"), item("beach", "PLACE", "My Khe")],
    },
    { id: "d2", date: "2026-12-25", dayNumber: 2, items: [item("far", "MEAL", "Pho")] },
  ],
} as unknown as ItineraryResponse;

const hit = (lat: number, lng: number) => ({
  success: true,
  data: [{ id: "p", name: "p", location: { lat, lng }, photos: [], categories: [] }],
});

Object.assign(globalThis, { IS_REACT_ACT_ENVIRONMENT: true });

/** Runs the hook in a throwaway component; `result.current` is its latest answer. */
function render(choice: string) {
  const result = {} as { current: ReturnType<typeof useTripPins> };
  function Probe({ days }: { days: string }) {
    result.current = useTripPins({ itinerary, destinationName: "Da Nang", choice: days });
    return null;
  }
  const root = createRoot(document.createElement("div"));
  const rerender = (days: string) => act(() => root.render(<Probe days={days} />));
  rerender(choice);
  return { result, rerender };
}

/** Lets the lookups finish and React apply what they answered. */
const settle = () => act(() => new Promise<void>((resolve) => setTimeout(resolve, 20)));

describe("trip places on the group map", () => {
  beforeEach(() => {
    vi.mocked(searchPlaces).mockReset();
    vi.mocked(searchPlaces).mockImplementation(async ({ q }) =>
      (q.startsWith("Pho") ? hit(21.03, 105.85) : hit(16.06, 108.24)) as never,
    );
  });

  it("starts on today during the trip, otherwise on every day", () => {
    expect(defaultDayChoice(itinerary, new Date(2026, 11, 25))).toBe("d2");
    expect(defaultDayChoice(itinerary, new Date(2026, 11, 1))).toBe(ALL_DAYS);
  });

  it("looks nothing up while places are hidden", () => {
    const { result } = render(NO_DAYS);
    expect(result.current.pins).toEqual([]);
    expect(searchPlaces).not.toHaveBeenCalled();
  });

  it("pins the chosen day only and never looks up a transfer", async () => {
    const { result } = render("d1");
    await settle();
    expect(result.current.pins.map((p) => p.itemId)).toEqual(["beach"]);
    expect(searchPlaces).toHaveBeenCalledTimes(1);
  });

  it("counts a hit far from the destination as having no position", async () => {
    const { result, rerender } = render("d1");
    rerender(ALL_DAYS);
    await settle();
    expect(result.current.pending).toBe(0);
    expect(result.current.pins.map((p) => p.itemId)).toEqual(["beach"]);
    expect(result.current.unplaced).toBe(1);
  });
});
