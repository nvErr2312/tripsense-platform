"use client";

import * as React from "react";
import { hotelApi } from "@/features/hotels/services/hotels-api";
import type { HotelBooking } from "@/features/hotels/types";
import { getMyRestaurantReservations } from "@/features/partner/services/partner-api";
import { getMyRentalBookings } from "@/features/partner/services/rental-api";
import type {
  RentalBookingOrderDto,
  RestaurantReservationDto,
} from "@/features/partner/types";
import { BOOKING_ACTIVITY_CHANGED_EVENT } from "@/features/reservations/services/reservations-activity-api";
import { useAuthStore } from "@/features/auth/store/use-auth-store";
import { getSafeErrorMessage } from "@/services/error-sanitizer";
import type { TripResponse } from "../types";
import { normalizeSearchText } from "../utils/search";

export type TripBookingVertical = "HOTEL" | "RESTAURANT" | "RENTAL";

export interface TripBookingCardItem {
  id: string;
  vertical: TripBookingVertical;
  title: string;
  subtitle?: string;
  dateLabel: string;
  startDateIso?: string;
  endDateIso?: string;
  status: string;
  totalAmount?: number | null;
  currency?: string;
  matchesTrip: boolean;
  href: string;
}

export interface UseTripBookingsResult {
  tripBookings: TripBookingCardItem[];
  otherBookings: TripBookingCardItem[];
  loading: boolean;
  error: string | null;
  refetch: () => void;
}

const DAY_MS = 24 * 60 * 60 * 1000;

function parseDateMs(value?: string | null): number | null {
  if (!value) return null;
  const isoDay = value.slice(0, 10);
  const parsed = Date.parse(`${isoDay}T00:00:00Z`);
  return Number.isNaN(parsed) ? null : parsed;
}

function formatShortIsoDate(value?: string | null): string {
  if (!value) return "";
  const isoDay = value.slice(0, 10);
  const parts = isoDay.split("-");
  if (parts.length !== 3) return isoDay;
  return `${parts[2]}/${parts[1]}/${parts[0]}`;
}

export function doesBookingMatchTrip(
  trip: Pick<TripResponse, "startDate" | "endDate" | "destinationName">,
  candidate: {
    startDate?: string | null;
    endDate?: string | null;
    searchableText?: string | null;
  },
): boolean {
  const tripStart = parseDateMs(trip.startDate);
  const tripEnd = parseDateMs(trip.endDate) ?? tripStart;
  const bookingStart = parseDateMs(candidate.startDate);
  const bookingEnd = parseDateMs(candidate.endDate) ?? bookingStart;

  if (
    tripStart !== null &&
    tripEnd !== null &&
    bookingStart !== null &&
    bookingEnd !== null
  ) {
    // Allow 1-day buffer around trip dates for check-in/pickup flexibility
    if (bookingStart <= tripEnd + DAY_MS && bookingEnd >= tripStart - DAY_MS) {
      return true;
    }
  }

  const normalizedDest = normalizeSearchText(trip.destinationName || "");
  const normalizedCandidate = normalizeSearchText(candidate.searchableText || "");
  if (normalizedDest.length >= 3 && normalizedCandidate.includes(normalizedDest)) {
    return true;
  }

  return false;
}

function mapHotelBooking(
  booking: HotelBooking,
  trip: Pick<TripResponse, "startDate" | "endDate" | "destinationName">,
): TripBookingCardItem {
  const checkIn = formatShortIsoDate(booking.check_in);
  const checkOut = formatShortIsoDate(booking.check_out);
  return {
    id: `hotel:${booking.id}`,
    vertical: "HOTEL",
    title: booking.property_name || booking.room_name || "Hotel Stay",
    subtitle: booking.room_name || undefined,
    dateLabel: checkOut ? `${checkIn} → ${checkOut}` : checkIn,
    startDateIso: booking.check_in,
    endDateIso: booking.check_out,
    status: booking.status,
    totalAmount: booking.total,
    currency: booking.currency || "VND",
    matchesTrip: doesBookingMatchTrip(trip, {
      startDate: booking.check_in,
      endDate: booking.check_out,
      searchableText: `${booking.property_name ?? ""} ${booking.room_name ?? ""}`,
    }),
    href: "/reservations?tab=hotels",
  };
}

function mapRestaurantReservation(
  reservation: RestaurantReservationDto,
  trip: Pick<TripResponse, "startDate" | "endDate" | "destinationName">,
): TripBookingCardItem {
  const datePart = formatShortIsoDate(reservation.startAt);
  const timeMatch = reservation.startAt?.match(/T(\d{2}:\d{2})/);
  const name =
    reservation.businessNameSnapshot || reservation.businessName || "Restaurant";
  const partySize = (reservation.adults || 0) + (reservation.children || 0);
  return {
    id: `restaurant:${reservation.id}`,
    vertical: "RESTAURANT",
    title: name,
    subtitle: partySize > 0 ? `${partySize}` : undefined,
    dateLabel: timeMatch ? `${datePart} · ${timeMatch[1]}` : datePart,
    startDateIso: reservation.startAt,
    endDateIso: reservation.startAt,
    status: reservation.state,
    matchesTrip: doesBookingMatchTrip(trip, {
      startDate: reservation.startAt,
      endDate: reservation.startAt,
      searchableText: `${name} ${reservation.notes ?? ""}`,
    }),
    href: "/reservations?tab=restaurants",
  };
}

function mapRentalBooking(
  rental: RentalBookingOrderDto,
  trip: Pick<TripResponse, "startDate" | "endDate" | "destinationName">,
): TripBookingCardItem {
  const pickup = formatShortIsoDate(rental.pickupAt);
  const ret = formatShortIsoDate(rental.returnAt);
  return {
    id: `rental:${rental.id}`,
    vertical: "RENTAL",
    title: rental.rentalItemName || rental.businessName || "Rental",
    subtitle: rental.businessName || undefined,
    dateLabel: ret ? `${pickup} → ${ret}` : pickup,
    startDateIso: rental.pickupAt,
    endDateIso: rental.returnAt,
    status: rental.status,
    totalAmount: rental.totalAmount,
    currency: "VND",
    matchesTrip: doesBookingMatchTrip(trip, {
      startDate: rental.pickupAt,
      endDate: rental.returnAt,
      searchableText: `${rental.rentalItemName ?? ""} ${rental.businessName ?? ""} ${rental.deliveryAddress ?? ""}`,
    }),
    href: "/reservations?tab=rentals",
  };
}

export function useTripBookings(
  trip: Pick<TripResponse, "id" | "startDate" | "endDate" | "destinationName"> | null,
  enabled = true,
): UseTripBookingsResult {
  const isAuthenticated = useAuthStore((state) => state.isAuthenticated);
  const activeKey =
    trip && enabled && isAuthenticated
      ? `${trip.id}:${trip.startDate}:${trip.endDate}:${trip.destinationName}`
      : null;

  const [state, setState] = React.useState<{
    key: string;
    items: TripBookingCardItem[];
    error: string | null;
  } | null>(null);
  const [refreshTick, setRefreshTick] = React.useState(0);

  const refetch = React.useCallback(() => {
    setRefreshTick((n) => n + 1);
  }, []);

  React.useEffect(() => {
    if (typeof window === "undefined") return;
    const handleChanged = () => setRefreshTick((n) => n + 1);
    window.addEventListener(BOOKING_ACTIVITY_CHANGED_EVENT, handleChanged);
    return () => {
      window.removeEventListener(BOOKING_ACTIVITY_CHANGED_EVENT, handleChanged);
    };
  }, []);

  React.useEffect(() => {
    if (!trip || !activeKey) return;

    let cancelled = false;
    Promise.allSettled([
      typeof hotelApi === "function"
        ? hotelApi<HotelBooking[]>("/bookings")
        : Promise.resolve([]),
      typeof getMyRestaurantReservations === "function"
        ? getMyRestaurantReservations()
        : Promise.resolve([]),
      typeof getMyRentalBookings === "function"
        ? getMyRentalBookings()
        : Promise.resolve([]),
    ]).then(([hotelsRes, restaurantsRes, rentalsRes]) => {
      if (cancelled) return;

      const allFailed =
        hotelsRes.status === "rejected" &&
        restaurantsRes.status === "rejected" &&
        rentalsRes.status === "rejected";

      if (allFailed) {
        setState({
          key: activeKey,
          items: [],
          error: getSafeErrorMessage(hotelsRes.reason),
        });
        return;
      }

      const items: TripBookingCardItem[] = [];
      if (hotelsRes.status === "fulfilled" && Array.isArray(hotelsRes.value)) {
        for (const booking of hotelsRes.value) {
          items.push(mapHotelBooking(booking, trip));
        }
      }
      if (
        restaurantsRes.status === "fulfilled" &&
        Array.isArray(restaurantsRes.value)
      ) {
        for (const res of restaurantsRes.value) {
          items.push(mapRestaurantReservation(res, trip));
        }
      }
      if (rentalsRes.status === "fulfilled" && Array.isArray(rentalsRes.value)) {
        for (const rental of rentalsRes.value) {
          items.push(mapRentalBooking(rental, trip));
        }
      }

      items.sort((a, b) => (b.startDateIso || "").localeCompare(a.startDateIso || ""));

      setState({
        key: activeKey,
        items,
        error: null,
      });
    });

    return () => {
      cancelled = true;
    };
  }, [trip, activeKey, refreshTick]);

  const loading = Boolean(activeKey && state?.key !== activeKey);
  const resolvedItems = React.useMemo(
    () => (activeKey && state?.key === activeKey ? state.items : []),
    [activeKey, state],
  );

  const tripBookings = React.useMemo(
    () => resolvedItems.filter((item) => item.matchesTrip),
    [resolvedItems],
  );
  const otherBookings = React.useMemo(
    () => resolvedItems.filter((item) => !item.matchesTrip),
    [resolvedItems],
  );

  return {
    tripBookings,
    otherBookings,
    loading,
    error: activeKey && state?.key === activeKey ? state.error : null,
    refetch,
  };
}
