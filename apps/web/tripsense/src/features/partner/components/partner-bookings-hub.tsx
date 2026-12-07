"use client";

import * as React from "react";
import Link from "next/link";
import {
  CalendarDays,
  Clock,
  Users,
  Utensils,
  Hotel,
  CheckCircle2,
  XCircle,
  AlertCircle,
  Loader2,
  RefreshCw,
  MessageSquare,
  Phone,
  Mail,
  Search,
  Filter,
  Check,
  X,
  Copy,
  ChevronRight,
  ExternalLink,
  Sparkles,
  ArrowUpDown,
  Compass,
  Car,
  Plus,
  Layers,
} from "lucide-react";
import { cn } from "@/lib/utils";
import { Button } from "@/components/ui/button";
import { Badge } from "@/components/ui/badge";
import { Card, CardContent } from "@/components/ui/card";
import { Input } from "@/components/ui/input";
import { Textarea } from "@/components/ui/textarea";
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogFooter,
  DialogHeader,
  DialogTitle,
} from "@/components/ui/dialog";
import { useTranslation } from "@/i18n";
import { getSafeErrorMessage } from "@/services/error-sanitizer";
import {
  getBusinessRestaurantReservations,
  decideRestaurantReservation,
} from "../services/partner-api";
import {
  getPartnerRentalBookings,
  confirmRentalBooking,
  handoverRentalBooking,
  returnRentalBooking,
  rejectRentalBooking,
} from "../services/rental-api";
import { hotelApi } from "@/features/hotels/services/hotels-api";
import { chatApi } from "@/features/chat/services/chat-api";
import type { BusinessDetailDto, RestaurantReservationDto, RentalBookingOrderDto } from "../types";
import type { HotelBooking, HotelProperty } from "@/features/hotels/types";
import type { ReservationOfferPreview } from "@/features/chat/types/chat.types";
import { CreateDirectBookingModal } from "./create-direct-booking-modal";
import { notifyBookingActivityChanged } from "@/features/reservations/services/reservations-activity-api";

export type BookingSourceType = "RESTAURANT" | "HOTEL" | "CHAT_OFFER" | "RENTAL";
export type NormalizedBookingStatus =
  | "PENDING"
  | "CONFIRMED"
  | "COMPLETED"
  | "CANCELLED"
  | "REJECTED"
  | "EXPIRED";

export interface UnifiedPartnerBooking {
  id: string;
  sourceType: BookingSourceType;
  businessId: string;
  businessName: string;
  bookingCode: string;
  customerName: string;
  customerPhone?: string | null;
  customerEmail?: string | null;
  customerId?: string | null;
  threadId?: string | null;

  startDateTime: string;
  endDateTime?: string | null;
  createdAt?: string | null;
  timeSlot?: string | null;
  durationInfo?: string | null;

  serviceTitle: string;
  adultsCount: number;
  childrenCount: number;
  specialNotes?: string | null;

  totalPrice: number;
  isFreeOrPayAtVenue: boolean;
  currency: string;

  rawStatus: string;
  normalizedStatus: NormalizedBookingStatus;
  statusLabel: string;
  version: number;

  restaurantReservation?: RestaurantReservationDto;
  hotelBooking?: HotelBooking;
  chatOffer?: ReservationOfferPreview;
  rentalBooking?: RentalBookingOrderDto;
}

interface PartnerBookingsHubProps {
  businesses: BusinessDetailDto[];
  initialBusinessId?: string;
  onRefreshBusinesses?: () => void;
}

export function PartnerBookingsHub({
  businesses,
  initialBusinessId,
  onRefreshBusinesses,
}: PartnerBookingsHubProps) {
  const { t, locale } = useTranslation();
  const numberLocale = locale === "vi" ? "vi-VN" : "en-US";

  const [bookings, setBookings] = React.useState<UnifiedPartnerBooking[]>([]);
  const [loading, setLoading] = React.useState(true);
  const [busyId, setBusyId] = React.useState<string | null>(null);
  const [error, setError] = React.useState<string | null>(null);
  const [actionSuccess, setActionSuccess] = React.useState<string | null>(null);

  // Pagination
  const [currentPage, setCurrentPage] = React.useState<number>(1);
  const PAGE_SIZE = 8;

  // Filters
  const [selectedBusinessId, setSelectedBusinessId] = React.useState<string>(
    initialBusinessId && businesses.some((b) => b.id === initialBusinessId)
      ? initialBusinessId
      : "ALL",
  );
  const [selectedServiceType, setSelectedServiceType] = React.useState<string>("ALL");
  const [selectedStatus, setSelectedStatus] = React.useState<string>("ALL");
  const hasAutoFocusedFilterRef = React.useRef(false);
  const hasUserPickedFilterRef = React.useRef(false);
  const [searchQuery, setSearchQuery] = React.useState<string>("");
  const [copiedCode, setCopiedCode] = React.useState<string | null>(null);
  const [directBookingOpen, setDirectBookingOpen] = React.useState(false);

  // Reject Modal State
  const [rejectModalOpen, setRejectModalOpen] = React.useState(false);
  const [targetBooking, setTargetBooking] = React.useState<UnifiedPartnerBooking | null>(null);
  const [rejectReason, setRejectReason] = React.useState("");

  const loadAllBookings = React.useCallback(async () => {
    try {
      setLoading(true);
      setError(null);

      const unifiedList: UnifiedPartnerBooking[] = [];

      // 1. Fetch Restaurant Table Reservations
      const restaurantBizs = businesses.filter((b) => b.kind === "RESTAURANT");
      const restaurantPromises = restaurantBizs.map(async (biz) => {
        try {
          const res = await getBusinessRestaurantReservations(biz.id, undefined, 0, 100);
          (res.content || []).forEach((item) => {
            const contactMatch = item.notes?.match(/\[Khách đặt:\s*([^|]+)\|\s*SĐT:\s*([^\]]+)\]/);
            const guestName = contactMatch ? contactMatch[1].trim() : item.customerName;
            const guestPhone = contactMatch ? contactMatch[2].trim() : null;
            const displayNotes = contactMatch
              ? item.notes?.replace(contactMatch[0], "").replace(/^\s*-\s*(Ghi chú:\s*)?/, "").trim()
              : item.notes;

            const isExpired = item.state === "REQUESTED" && (
              item.startAt ? new Date(item.startAt).getTime() < Date.now() : false
            );

            let normStatus: NormalizedBookingStatus = isExpired ? "EXPIRED" : "PENDING";
            let statusLabel = isExpired
              ? t("partner.bookings.statusExpired")
              : t("partner.bookings.statusPendingConfirm");
            if (item.state === "CONFIRMED") {
              normStatus = "CONFIRMED";
              statusLabel = t("partner.bookings.statusTableConfirmed");
            } else if (item.state === "REJECTED") {
              normStatus = "REJECTED";
              statusLabel = t("partner.bookings.statusRejected");
            } else if (item.state === "CANCELLED") {
              normStatus = "CANCELLED";
              statusLabel = t("partner.bookings.statusCancelled");
            }

            unifiedList.push({
              id: item.id,
              sourceType: "RESTAURANT",
              businessId: biz.id,
              businessName: biz.displayName,
              bookingCode: `#TS-RES-${item.id.slice(0, 8).toUpperCase()}`,
              customerName: guestName || t("partner.bookings.guestTableFallback"),
              customerPhone: guestPhone,
              customerEmail: item.customerEmail,
              customerId: item.customerId,
              startDateTime: item.startAt,
              createdAt: item.createdAt || item.startAt,
              serviceTitle: t("partner.bookings.tableServiceTitle", {
                guests: item.adults + item.children,
              }),
              adultsCount: item.adults,
              childrenCount: item.children,
              specialNotes: displayNotes,
              totalPrice: 0,
              isFreeOrPayAtVenue: true,
              currency: "VND",
              rawStatus: item.state,
              normalizedStatus: normStatus,
              statusLabel,
              version: item.version,
              restaurantReservation: item,
            });
          });
        } catch {
          // silently continue for other businesses
        }
      });

      // 2. Fetch Hotel Bookings
      const hotelBizs = businesses.filter((b) => b.kind === "HOTEL");
      const hotelPromises = (async () => {
        if (hotelBizs.length === 0) return;
        try {
          const properties = await hotelApi<HotelProperty[]>("/properties").catch(() => []);
          for (const biz of hotelBizs) {
            const prop = properties.find((p) => p.business_id === biz.id);
            if (!prop) continue;
            try {
              const bookingsRes = await hotelApi<HotelBooking[]>(`/properties/${prop.id}/bookings`);
              (bookingsRes || []).forEach((b) => {
                const isHeldExpired = (b.status === "HELD" || b.status === "PENDING") && (
                  b.expires_at
                    ? new Date(b.expires_at).getTime() < Date.now()
                    : b.check_in
                    ? new Date(b.check_in).getTime() < Date.now()
                    : false
                );

                let normStatus: NormalizedBookingStatus = isHeldExpired ? "EXPIRED" : "PENDING";
                let statusLabel = isHeldExpired
                  ? t("partner.bookings.statusExpired")
                  : t("partner.bookings.statusPendingConfirm");
                if (b.status === "CONFIRMED") {
                  normStatus = "CONFIRMED";
                  statusLabel = t("partner.bookings.statusConfirmed");
                } else if (b.status === "CHECKED_IN") {
                  normStatus = "COMPLETED";
                  statusLabel = t("partner.bookings.statusCheckedIn");
                } else if (b.status === "CHECKED_OUT") {
                  normStatus = "COMPLETED";
                  statusLabel = t("partner.bookings.statusCheckedOut");
                } else if (["CANCELLED", "NO_SHOW"].includes(b.status)) {
                  normStatus = "CANCELLED";
                  statusLabel =
                    b.status === "NO_SHOW"
                      ? t("partner.bookings.statusNoShow")
                      : t("partner.bookings.statusCancelled");
                } else if (b.status === "EXPIRED") {
                  normStatus = "EXPIRED";
                  statusLabel = t("partner.bookings.statusExpired");
                }

                unifiedList.push({
                  id: b.id,
                  sourceType: "HOTEL",
                  businessId: biz.id,
                  businessName: biz.displayName || b.property_name,
                  bookingCode: `#TS-HTL-${b.id.slice(0, 8).toUpperCase()}`,
                  customerName: t("partner.bookings.guestRoomFallback"),
                  customerPhone: null,
                  customerEmail: null,
                  customerId: null,
                  startDateTime: b.check_in,
                  endDateTime: b.check_out,
                  createdAt: b.created_at || b.check_in,
                  serviceTitle: t("partner.bookings.roomServiceTitle", {
                    room: b.room_name,
                    count: b.quantity,
                  }),
                  adultsCount: b.guests,
                  childrenCount: 0,
                  totalPrice: b.total,
                  isFreeOrPayAtVenue: false,
                  currency: b.currency || "VND",
                  rawStatus: b.status,
                  normalizedStatus: normStatus,
                  statusLabel,
                  version: b.version,
                  hotelBooking: b,
                });
              });
            } catch {
              // continue
            }
          }
        } catch {
          // continue
        }
      })();

      // 3. Fetch In-Chat Offers
      const offersPromise = (async () => {
        try {
          const offers = await chatApi.myOffers().catch(() => []);
          (offers || []).forEach((offer) => {
            // Only include if belonging to this partner's businesses
            const matchedBiz = businesses.find((b) => b.id === offer.businessId);
            const bizName = matchedBiz?.displayName || offer.businessName;

            const isOfferExpired = offer.status === "PENDING" && (
              offer.expiresAt ? new Date(offer.expiresAt).getTime() < Date.now() : false
            );

            let normStatus: NormalizedBookingStatus = isOfferExpired ? "EXPIRED" : "PENDING";
            let statusLabel = isOfferExpired
              ? t("partner.bookings.statusExpired")
              : t("partner.bookings.statusWaitingGuest");
            if (offer.status === "ACCEPTED") {
              normStatus = "CONFIRMED";
              statusLabel = t("partner.bookings.statusOfferAccepted");
            } else if (offer.status === "DECLINED") {
              normStatus = "REJECTED";
              statusLabel = t("partner.bookings.statusOfferDeclined");
            } else if (offer.status === "CANCELLED") {
              normStatus = "CANCELLED";
              statusLabel = t("partner.bookings.statusCancelled");
            } else if (offer.status === "EXPIRED") {
              normStatus = "EXPIRED";
              statusLabel = t("partner.bookings.statusOfferExpired");
            }

            unifiedList.push({
              id: offer.id,
              sourceType: "CHAT_OFFER",
              businessId: offer.businessId,
              businessName: bizName,
              bookingCode: offer.bookingCode || `#TS-CHAT-${offer.id.slice(0, 8).toUpperCase()}`,
              customerName: t("partner.bookings.guestChatFallback"),
              customerId: offer.recipientId,
              threadId: offer.conversationId,
              startDateTime: offer.checkInDate,
              endDateTime: offer.checkOutDate,
              createdAt: offer.createdAt || offer.checkInDate,
              timeSlot: offer.reservationTime,
              serviceTitle: offer.itemTitle,
              adultsCount: offer.adultsCount,
              childrenCount: offer.childrenCount,
              specialNotes: offer.inclusions,
              totalPrice: offer.totalPrice,
              isFreeOrPayAtVenue: offer.totalPrice === 0,
              currency: offer.currency || "VND",
              rawStatus: offer.status,
              normalizedStatus: normStatus,
              statusLabel,
              version: 1,
              chatOffer: offer,
            });
          });
        } catch {
          // continue
        }
      })();

      // 4. Fetch Rental Bookings
      const rentalBizs = businesses.filter((b) => b.kind === "RENTAL_SERVICE");
      const rentalPromises = rentalBizs.map(async (biz) => {
        try {
          const rentalBookings = await getPartnerRentalBookings(biz.id);
          const rentalList = Array.isArray(rentalBookings)
            ? rentalBookings
            : ((rentalBookings as unknown as { content?: RentalBookingOrderDto[] })?.content || []);
          rentalList.forEach((r) => {
            const isPendingExpired =
              r.status === "PENDING" &&
              (r.pickupAt ? new Date(r.pickupAt).getTime() < Date.now() : false);

            let normStatus: NormalizedBookingStatus = isPendingExpired ? "EXPIRED" : "PENDING";
            let statusLabel = isPendingExpired
              ? t("partner.bookings.statusExpired")
              : t("partner.bookings.statusPendingConfirm");

            if (r.status === "CONFIRMED") {
              normStatus = "CONFIRMED";
              statusLabel = t("partner.bookings.statusRentalConfirmed");
            } else if (r.status === "IN_USE") {
              normStatus = "CONFIRMED";
              statusLabel = t("partner.bookings.statusRentalInUse");
            } else if (r.status === "RETURNED") {
              normStatus = "COMPLETED";
              statusLabel = t("partner.bookings.statusRentalReturned");
            } else if (r.status === "CANCELLED") {
              normStatus = "CANCELLED";
              statusLabel = t("partner.bookings.statusCancelled");
            } else if (r.status === "REJECTED") {
              normStatus = "REJECTED";
              statusLabel = t("partner.bookings.statusRejected");
            }

            unifiedList.push({
              id: r.id,
              sourceType: "RENTAL",
              businessId: biz.id,
              businessName: biz.displayName,
              bookingCode: r.bookingCode,
              customerName: r.customerName || t("partner.bookings.guestRentalFallback"),
              customerPhone: r.customerPhone,
              customerEmail: r.customerEmail,
              customerId: r.customerUserId,
              startDateTime: r.pickupAt,
              endDateTime: r.returnAt,
              createdAt: r.createdAt || r.pickupAt,
              serviceTitle: `${r.rentalItemName} (x${r.quantity})`,
              adultsCount: r.quantity,
              childrenCount: 0,
              specialNotes: r.deliveryAddress
                ? `${t("partner.bookings.rentalDeliveryNote", { address: r.deliveryAddress })}${r.specialRequests ? ` · ${r.specialRequests}` : ""}`
                : r.specialRequests,
              totalPrice: r.totalAmount,
              isFreeOrPayAtVenue: false,
              currency: "VND",
              rawStatus: r.status,
              normalizedStatus: normStatus,
              statusLabel,
              version: 1,
              rentalBooking: r,
            });
          });
        } catch {
          // continue
        }
      });

      await Promise.all([
        Promise.all(restaurantPromises),
        hotelPromises,
        offersPromise,
        Promise.all(rentalPromises),
      ]);

      // Sort by newest first: prioritize creation time, then start date
      unifiedList.sort((a, b) => {
        const cA = a.createdAt ? new Date(a.createdAt).getTime() : 0;
        const cB = b.createdAt ? new Date(b.createdAt).getTime() : 0;
        if (cB !== cA) return cB - cA;
        const tA = new Date(a.startDateTime).getTime();
        const tB = new Date(b.startDateTime).getTime();
        return tB - tA;
      });

      setBookings(unifiedList);

      if (!hasAutoFocusedFilterRef.current && !hasUserPickedFilterRef.current) {
        hasAutoFocusedFilterRef.current = true;
        const kinds = Array.from(new Set(businesses.map((b) => b.kind)));
        let autoCategory: string = "ALL";
        if (kinds.length === 1) {
          if (kinds[0] === "RENTAL_SERVICE") autoCategory = "RENTAL";
          else if (kinds[0] === "HOTEL") autoCategory = "HOTEL";
          else if (kinds[0] === "RESTAURANT") autoCategory = "RESTAURANT";
        }

        const scoped =
          selectedBusinessId !== "ALL"
            ? unifiedList.filter((b) => b.businessId === selectedBusinessId)
            : unifiedList;
        const initialPendingCount = scoped.filter((b) => b.normalizedStatus === "PENDING").length;
        if (initialPendingCount > 0) {
          const pendingSources = Array.from(
            new Set(scoped.filter((b) => b.normalizedStatus === "PENDING").map((b) => b.sourceType)),
          );
          if (pendingSources.length === 1) {
            autoCategory = pendingSources[0];
          }
          setSelectedStatus("PENDING");
        }

        if (autoCategory !== "ALL") {
          setSelectedServiceType(autoCategory);
        }
      }
    } catch (err) {
      setError(getSafeErrorMessage(err, t("partner.bookings.loadError")));
    } finally {
      setLoading(false);
    }
  }, [businesses, t]);

  React.useEffect(() => {
    loadAllBookings();
  }, [loadAllBookings]);

  // Action: Confirm Restaurant Reservation
  const handleConfirmRestaurant = async (item: UnifiedPartnerBooking) => {
    const raw = item.restaurantReservation;
    if (!raw) return;
    try {
      setBusyId(item.id);
      setError(null);
      setActionSuccess(null);

      const updated = await decideRestaurantReservation(item.businessId, item.id, {
        expectedVersion: raw.version,
        decision: "CONFIRM",
      });

      setBookings((prev) => {
        const next = prev.map((b) =>
          b.id === item.id
            ? {
                ...b,
                rawStatus: updated.state,
                normalizedStatus: "CONFIRMED" as const,
                statusLabel: t("partner.bookings.statusTableConfirmed"),
                version: updated.version,
              }
            : b,
        );
        if (selectedStatus === "PENDING" && !next.some((b) => b.normalizedStatus === "PENDING")) {
          setSelectedStatus("ALL");
        }
        return next;
      });

      setActionSuccess(t("partner.bookings.confirmRestaurantSuccess", { code: item.bookingCode }));

      // Send chat confirmation if customerId exists
      if (raw.customerId) {
        const timeStr = new Date(raw.startAt).toLocaleString(numberLocale);
        const confirmMsg = t("partner.bookings.confirmRestaurantChatMsg", {
          businessName: item.businessName,
          time: timeStr,
          guests: raw.adults + raw.children,
          code: item.bookingCode,
        });
        void chatApi.sendDirectMessage(raw.customerId, confirmMsg).catch(() => undefined);
      }

      notifyBookingActivityChanged();
    } catch (err) {
      setError(getSafeErrorMessage(err, t("partner.bookings.confirmRestaurantError")));
    } finally {
      setBusyId(null);
    }
  };

  // Action: Open Reject Modal
  const handleOpenReject = (item: UnifiedPartnerBooking) => {
    setTargetBooking(item);
    setRejectReason("");
    setRejectModalOpen(true);
  };

  // Action: Confirm Reject
  const handleRejectSubmit = async () => {
    if (!targetBooking) return;
    try {
      setBusyId(targetBooking.id);
      setError(null);
      setActionSuccess(null);

      if (targetBooking.sourceType === "RESTAURANT" && targetBooking.restaurantReservation) {
        const raw = targetBooking.restaurantReservation;
        const updated = await decideRestaurantReservation(targetBooking.businessId, targetBooking.id, {
          expectedVersion: raw.version,
          decision: "REJECT",
          reason: rejectReason.trim() || undefined,
        });

        setBookings((prev) =>
          prev.map((b) =>
            b.id === targetBooking.id
              ? {
                  ...b,
                  rawStatus: updated.state,
                  normalizedStatus: "REJECTED",
                  statusLabel: t("partner.bookings.statusRejected"),
                  version: updated.version,
                }
              : b,
          ),
        );

        setActionSuccess(t("partner.bookings.rejectRestaurantSuccess", { code: targetBooking.bookingCode }));

        if (raw.customerId) {
          const reasonPart = rejectReason.trim()
            ? t("partner.bookings.rejectRestaurantChatReason", { reason: rejectReason.trim() })
            : "";
          const rejectMsg = t("partner.bookings.rejectRestaurantChatMsg", {
            businessName: targetBooking.businessName,
            code: targetBooking.bookingCode,
            reasonPart,
          });
          void chatApi.sendDirectMessage(raw.customerId, rejectMsg).catch(() => undefined);
        }
      } else if (targetBooking.sourceType === "HOTEL" && targetBooking.hotelBooking) {
        const raw = targetBooking.hotelBooking;
        await hotelApi(`/bookings/${raw.id}/cancel`, "POST", {
          expectedVersion: raw.version,
          reason: rejectReason.trim() || t("partner.bookings.defaultHotelRejectReason"),
        });

        setBookings((prev) =>
          prev.map((b) =>
            b.id === targetBooking.id
              ? {
                  ...b,
                  rawStatus: "CANCELLED",
                  normalizedStatus: "CANCELLED",
                  statusLabel: t("partner.bookings.statusCancelledByBusiness"),
                }
              : b,
          ),
        );
        setActionSuccess(t("partner.bookings.rejectHotelSuccess", { code: targetBooking.bookingCode }));
      } else if (targetBooking.sourceType === "RENTAL") {
        await rejectRentalBooking(
          targetBooking.businessId,
          targetBooking.id,
          rejectReason.trim() || undefined
        );

        setBookings((prev) =>
          prev.map((b) =>
            b.id === targetBooking.id
              ? {
                  ...b,
                  rawStatus: "REJECTED",
                  normalizedStatus: "REJECTED",
                  statusLabel: t("partner.bookings.statusRejected"),
                }
              : b,
          ),
        );
        setActionSuccess(t("partner.bookings.rejectRentalSuccess", { code: targetBooking.bookingCode }));
      }

      setRejectModalOpen(false);
      if (selectedStatus === "PENDING") {
        setBookings((prev) => {
          if (!prev.some((b) => b.normalizedStatus === "PENDING")) {
            setSelectedStatus("ALL");
          }
          return prev;
        });
      }
      notifyBookingActivityChanged();
    } catch (err) {
      setError(getSafeErrorMessage(err, t("partner.bookings.rejectError")));
    } finally {
      setBusyId(null);
    }
  };

  // Action: Confirm Hotel Booking
  const handleConfirmHotel = async (item: UnifiedPartnerBooking) => {
    const raw = item.hotelBooking;
    if (!raw) return;
    try {
      setBusyId(item.id);
      setError(null);
      setActionSuccess(null);

      await hotelApi(`/bookings/${raw.id}/confirm`, "POST");
      setBookings((prev) => {
        const next = prev.map((b) =>
          b.id === item.id
            ? {
                ...b,
                rawStatus: "CONFIRMED",
                normalizedStatus: "CONFIRMED" as const,
                statusLabel: t("partner.bookings.statusConfirmed"),
              }
            : b,
        );
        if (selectedStatus === "PENDING" && !next.some((b) => b.normalizedStatus === "PENDING")) {
          setSelectedStatus("ALL");
        }
        return next;
      });
      setActionSuccess(
        t("partner.bookings.confirmHotelSuccess", {
          code: item.bookingCode,
          service: item.serviceTitle,
        }),
      );
      notifyBookingActivityChanged();
    } catch (err) {
      setError(getSafeErrorMessage(err, t("partner.bookings.confirmHotelError")));
    } finally {
      setBusyId(null);
    }
  };

  // Action: Hotel Check-In / Check-Out
  const handleHotelOperationalAction = async (
    item: UnifiedPartnerBooking,
    action: "check-in" | "check-out" | "no-show",
  ) => {
    const raw = item.hotelBooking;
    if (!raw) return;
    try {
      setBusyId(item.id);
      setError(null);
      setActionSuccess(null);

      await hotelApi(`/bookings/${raw.id}/${action}`, "POST", {
        expectedVersion: raw.version,
      });

      const nextStatus: NormalizedBookingStatus =
        action === "check-in" ? "COMPLETED" : action === "check-out" ? "COMPLETED" : "CANCELLED";
      const nextLabel =
        action === "check-in"
          ? t("partner.bookings.statusCheckedInFull")
          : action === "check-out"
          ? t("partner.bookings.statusCheckedOutFull")
          : t("partner.bookings.statusNoShowFull");

      setBookings((prev) =>
        prev.map((b) =>
          b.id === item.id
            ? {
                ...b,
                rawStatus: action.toUpperCase(),
                normalizedStatus: nextStatus,
                statusLabel: nextLabel,
              }
            : b,
        ),
      );

      setActionSuccess(
        t("partner.bookings.hotelStatusUpdateSuccess", {
          status: nextLabel,
          code: item.bookingCode,
        }),
      );
      notifyBookingActivityChanged();
    } catch (err) {
      setError(getSafeErrorMessage(err, t("partner.bookings.hotelStatusUpdateError")));
    } finally {
      setBusyId(null);
    }
  };

  // Action: Rental Confirm
  const handleConfirmRental = async (item: UnifiedPartnerBooking) => {
    try {
      setBusyId(item.id);
      setError(null);
      setActionSuccess(null);

      await confirmRentalBooking(item.businessId, item.id);
      setBookings((prev) => {
        const next = prev.map((b) =>
          b.id === item.id
            ? {
                ...b,
                rawStatus: "CONFIRMED",
                normalizedStatus: "CONFIRMED" as const,
                statusLabel: t("partner.bookings.statusRentalConfirmed"),
              }
            : b,
        );
        if (selectedStatus === "PENDING" && !next.some((b) => b.normalizedStatus === "PENDING")) {
          setSelectedStatus("ALL");
        }
        return next;
      });
      setActionSuccess(t("partner.bookings.confirmRentalSuccess", { code: item.bookingCode }));
      notifyBookingActivityChanged();
    } catch (err) {
      setError(getSafeErrorMessage(err, t("partner.bookings.confirmRentalError")));
    } finally {
      setBusyId(null);
    }
  };

  // Action: Rental Handover
  const handleHandoverRental = async (item: UnifiedPartnerBooking) => {
    try {
      setBusyId(item.id);
      setError(null);
      setActionSuccess(null);

      await handoverRentalBooking(item.businessId, item.id);
      setBookings((prev) =>
        prev.map((b) =>
          b.id === item.id
            ? {
                ...b,
                rawStatus: "IN_USE",
                normalizedStatus: "CONFIRMED",
                statusLabel: t("partner.bookings.statusRentalInUse"),
              }
            : b,
        ),
      );
      setActionSuccess(t("partner.bookings.handoverRentalSuccess", { code: item.bookingCode }));
      notifyBookingActivityChanged();
    } catch (err) {
      setError(getSafeErrorMessage(err, t("partner.bookings.handoverRentalError")));
    } finally {
      setBusyId(null);
    }
  };

  // Action: Rental Return
  const handleReturnRental = async (item: UnifiedPartnerBooking) => {
    try {
      setBusyId(item.id);
      setError(null);
      setActionSuccess(null);

      await returnRentalBooking(item.businessId, item.id);
      setBookings((prev) =>
        prev.map((b) =>
          b.id === item.id
            ? {
                ...b,
                rawStatus: "RETURNED",
                normalizedStatus: "COMPLETED",
                statusLabel: t("partner.bookings.statusRentalReturnedDone"),
              }
            : b,
        ),
      );
      setActionSuccess(t("partner.bookings.returnRentalSuccess", { code: item.bookingCode }));
      notifyBookingActivityChanged();
    } catch (err) {
      setError(getSafeErrorMessage(err, t("partner.bookings.returnRentalError")));
    } finally {
      setBusyId(null);
    }
  };

  const handleCopyCode = (code: string) => {
    if (typeof navigator !== "undefined" && navigator.clipboard) {
      navigator.clipboard.writeText(code);
      setCopiedCode(code);
      setTimeout(() => setCopiedCode(null), 2000);
    }
  };

  // Quick preset reasons for reject
  const presetRejectReasons = [
    t("partner.bookings.rejectPreset1"),
    t("partner.bookings.rejectPreset2"),
    t("partner.bookings.rejectPreset3"),
    t("partner.bookings.rejectPreset4"),
  ];

  // Filtering Logic
  const filteredBookings = React.useMemo(() => {
    return bookings.filter((b) => {
      // Business filter
      if (selectedBusinessId !== "ALL" && b.businessId !== selectedBusinessId) {
        return false;
      }
      // Service type filter
      if (selectedServiceType !== "ALL" && b.sourceType !== selectedServiceType) {
        return false;
      }
      // Status filter
      if (selectedStatus !== "ALL") {
        if (selectedStatus === "IN_USE") {
          if (b.rawStatus !== "IN_USE") return false;
        } else if (selectedStatus === "RETURNED") {
          if (b.rawStatus !== "RETURNED") return false;
        } else if (selectedStatus === "CHECKED_IN") {
          if (b.rawStatus !== "CHECKED_IN") return false;
        } else if (selectedStatus === "CHECKED_OUT") {
          if (b.rawStatus !== "CHECKED_OUT") return false;
        } else if (b.normalizedStatus !== selectedStatus && b.rawStatus !== selectedStatus) {
          return false;
        }
      }
      // Search query filter
      if (searchQuery.trim()) {
        const q = searchQuery.toLowerCase().trim();
        const matchCode = b.bookingCode.toLowerCase().includes(q);
        const matchName = b.customerName.toLowerCase().includes(q);
        const matchPhone = b.customerPhone ? b.customerPhone.includes(q) : false;
        const matchBiz = b.businessName.toLowerCase().includes(q);
        const matchService = b.serviceTitle.toLowerCase().includes(q);
        if (!matchCode && !matchName && !matchPhone && !matchBiz && !matchService) {
          return false;
        }
      }
      return true;
    });
  }, [bookings, selectedBusinessId, selectedServiceType, selectedStatus, searchQuery]);

  // Relevant businesses tailored to active category
  const relevantBusinesses = React.useMemo(() => {
    if (selectedServiceType === "RENTAL") {
      return businesses.filter((b) => b.kind === "RENTAL_SERVICE");
    }
    if (selectedServiceType === "HOTEL") {
      return businesses.filter((b) => b.kind === "HOTEL");
    }
    if (selectedServiceType === "RESTAURANT") {
      return businesses.filter((b) => b.kind === "RESTAURANT");
    }
    if (selectedServiceType === "CHAT_OFFER") {
      const chatBizIds = new Set(
        bookings.filter((b) => b.sourceType === "CHAT_OFFER").map((b) => b.businessId),
      );
      const filtered = businesses.filter((b) => chatBizIds.has(b.id));
      return filtered.length > 0 ? filtered : businesses;
    }
    return businesses;
  }, [businesses, bookings, selectedServiceType]);

  const handleSelectCategory = (catId: string) => {
    hasUserPickedFilterRef.current = true;
    setSelectedServiceType(catId);
    setSelectedStatus("ALL");
    setCurrentPage(1);

    // Contextual business alignment
    if (catId === "RENTAL") {
      const match = businesses.filter((b) => b.kind === "RENTAL_SERVICE");
      if (match.length === 1) setSelectedBusinessId(match[0].id);
      else if (!match.some((b) => b.id === selectedBusinessId)) setSelectedBusinessId("ALL");
    } else if (catId === "HOTEL") {
      const match = businesses.filter((b) => b.kind === "HOTEL");
      if (match.length === 1) setSelectedBusinessId(match[0].id);
      else if (!match.some((b) => b.id === selectedBusinessId)) setSelectedBusinessId("ALL");
    } else if (catId === "RESTAURANT") {
      const match = businesses.filter((b) => b.kind === "RESTAURANT");
      if (match.length === 1) setSelectedBusinessId(match[0].id);
      else if (!match.some((b) => b.id === selectedBusinessId)) setSelectedBusinessId("ALL");
    } else {
      setSelectedBusinessId("ALL");
    }
  };

  // Metric counts (scoped to selected business & service type for accurate chip numbers)
  const scopedBookingsForStatus = React.useMemo(
    () =>
      bookings.filter(
        (b) =>
          (selectedBusinessId === "ALL" || b.businessId === selectedBusinessId) &&
          (selectedServiceType === "ALL" || b.sourceType === selectedServiceType),
      ),
    [bookings, selectedBusinessId, selectedServiceType],
  );

  const pendingByBusiness = React.useMemo(() => {
    const map = new Map<string, number>();
    for (const b of bookings) {
      if (b.normalizedStatus === "PENDING") {
        map.set(b.businessId, (map.get(b.businessId) ?? 0) + 1);
      }
    }
    return map;
  }, [bookings]);

  const serviceTypeCounts = React.useMemo(() => {
    const bizScoped =
      selectedBusinessId === "ALL"
        ? bookings
        : bookings.filter((b) => b.businessId === selectedBusinessId);
    const counts: Record<string, { total: number; pending: number }> = {
      ALL: { total: bizScoped.length, pending: 0 },
      RENTAL: { total: 0, pending: 0 },
      HOTEL: { total: 0, pending: 0 },
      RESTAURANT: { total: 0, pending: 0 },
      CHAT_OFFER: { total: 0, pending: 0 },
    };
    for (const b of bizScoped) {
      const entry = counts[b.sourceType];
      if (entry) {
        entry.total += 1;
        if (b.normalizedStatus === "PENDING") entry.pending += 1;
      }
      if (b.normalizedStatus === "PENDING") counts.ALL.pending += 1;
    }
    return counts;
  }, [bookings, selectedBusinessId]);

  const totalCount = scopedBookingsForStatus.length;
  const pendingCount = scopedBookingsForStatus.filter((b) => b.normalizedStatus === "PENDING").length;
  const confirmedCount = scopedBookingsForStatus.filter((b) => b.normalizedStatus === "CONFIRMED").length;
  const expiredCount = scopedBookingsForStatus.filter((b) => b.normalizedStatus === "EXPIRED").length;
  const completedCount = scopedBookingsForStatus.filter((b) => b.normalizedStatus === "COMPLETED").length;
  const cancelledCount = scopedBookingsForStatus.filter(
    (b) => b.normalizedStatus === "CANCELLED" || b.normalizedStatus === "REJECTED",
  ).length;

  const categoryMetrics = React.useMemo(() => {
    if (selectedServiceType === "RENTAL") {
      return {
        totalLabel: t("partner.bookings.metricRentalTotal"),
        totalIcon: Car,
        pendingLabel: t("partner.bookings.statusPendingConfirm"),
        confirmedLabel: t("partner.bookings.metricRentalConfirmed"),
        completedLabel: t("partner.bookings.metricRentalCompleted"),
      };
    }
    if (selectedServiceType === "HOTEL") {
      return {
        totalLabel: t("partner.bookings.metricHotelTotal"),
        totalIcon: Hotel,
        pendingLabel: t("partner.bookings.statusPendingConfirm"),
        confirmedLabel: t("partner.bookings.metricHotelConfirmed"),
        completedLabel: t("partner.bookings.metricHotelCompleted"),
      };
    }
    if (selectedServiceType === "RESTAURANT") {
      return {
        totalLabel: t("partner.bookings.metricRestaurantTotal"),
        totalIcon: Utensils,
        pendingLabel: t("partner.bookings.statusPendingConfirm"),
        confirmedLabel: t("partner.bookings.metricRestaurantConfirmed"),
        completedLabel: t("partner.bookings.metricRestaurantCompleted"),
      };
    }
    if (selectedServiceType === "CHAT_OFFER") {
      return {
        totalLabel: t("partner.bookings.metricChatTotal"),
        totalIcon: MessageSquare,
        pendingLabel: t("partner.bookings.statusWaitingGuest"),
        confirmedLabel: t("partner.bookings.metricChatConfirmed"),
        completedLabel: t("partner.bookings.metricChatCompleted"),
      };
    }
    return {
      totalLabel: t("partner.bookings.metricAllTotal"),
      totalIcon: CalendarDays,
      pendingLabel: t("partner.bookings.statusPendingConfirm"),
      confirmedLabel: t("partner.bookings.metricAllConfirmed"),
      completedLabel: t("partner.bookings.metricAllCompleted"),
    };
  }, [selectedServiceType, t]);

  const categoryStatusTabs = React.useMemo(() => {
    if (selectedServiceType === "RENTAL") {
      const inUseCount = scopedBookingsForStatus.filter((b) => b.rawStatus === "IN_USE").length;
      const returnedCount = scopedBookingsForStatus.filter((b) => b.rawStatus === "RETURNED").length;
      const waitingCount = scopedBookingsForStatus.filter((b) => b.rawStatus === "CONFIRMED").length;
      return [
        { id: "ALL", label: t("partner.bookings.tabAll", { count: totalCount }) },
        {
          id: "PENDING",
          label: t("partner.bookings.tabPending", { count: pendingCount }),
          highlight: pendingCount > 0,
        },
        { id: "CONFIRMED", label: t("partner.bookings.tabRentalWaiting", { count: waitingCount }) },
        { id: "IN_USE", label: t("partner.bookings.tabRentalInUse", { count: inUseCount }) },
        { id: "RETURNED", label: t("partner.bookings.tabRentalReturned", { count: returnedCount }) },
        {
          id: "CANCELLED",
          label: t("partner.bookings.tabCancelledRejected", { count: cancelledCount }),
        },
      ];
    }
    if (selectedServiceType === "HOTEL") {
      const stayingCount = scopedBookingsForStatus.filter((b) => b.rawStatus === "CHECKED_IN").length;
      return [
        { id: "ALL", label: t("partner.bookings.tabAll", { count: totalCount }) },
        {
          id: "PENDING",
          label: t("partner.bookings.tabPending", { count: pendingCount }),
          highlight: pendingCount > 0,
        },
        { id: "CONFIRMED", label: t("partner.bookings.tabHotelConfirmed", { count: confirmedCount }) },
        { id: "CHECKED_IN", label: t("partner.bookings.tabHotelStaying", { count: stayingCount }) },
        { id: "EXPIRED", label: t("partner.bookings.tabExpired", { count: expiredCount }) },
        { id: "CANCELLED", label: t("partner.bookings.tabHotelCancelled", { count: cancelledCount }) },
      ];
    }
    if (selectedServiceType === "RESTAURANT") {
      return [
        { id: "ALL", label: t("partner.bookings.tabAll", { count: totalCount }) },
        {
          id: "PENDING",
          label: t("partner.bookings.tabPending", { count: pendingCount }),
          highlight: pendingCount > 0,
        },
        {
          id: "CONFIRMED",
          label: t("partner.bookings.tabRestaurantConfirmed", { count: confirmedCount }),
        },
        {
          id: "EXPIRED",
          label: t("partner.bookings.tabRestaurantExpired", { count: expiredCount }),
        },
        {
          id: "CANCELLED",
          label: t("partner.bookings.tabCancelledRejected", { count: cancelledCount }),
        },
      ];
    }
    if (selectedServiceType === "CHAT_OFFER") {
      return [
        { id: "ALL", label: t("partner.bookings.tabAll", { count: totalCount }) },
        {
          id: "PENDING",
          label: t("partner.bookings.tabChatPending", { count: pendingCount }),
          highlight: pendingCount > 0,
        },
        { id: "CONFIRMED", label: t("partner.bookings.tabChatConfirmed", { count: confirmedCount }) },
        { id: "EXPIRED", label: t("partner.bookings.tabChatExpired", { count: expiredCount }) },
        {
          id: "CANCELLED",
          label: t("partner.bookings.tabCancelledRejected", { count: cancelledCount }),
        },
      ];
    }
    return [
      { id: "ALL", label: t("partner.bookings.tabAll", { count: totalCount }) },
      {
        id: "PENDING",
        label: t("partner.bookings.tabPending", { count: pendingCount }),
        highlight: pendingCount > 0,
      },
      { id: "CONFIRMED", label: t("partner.bookings.tabConfirmed", { count: confirmedCount }) },
      { id: "EXPIRED", label: t("partner.bookings.tabExpired", { count: expiredCount }) },
      { id: "COMPLETED", label: t("partner.bookings.tabCompleted", { count: completedCount }) },
      {
        id: "CANCELLED",
        label: t("partner.bookings.tabCancelledRejected", { count: cancelledCount }),
      },
    ];
  }, [
    selectedServiceType,
    scopedBookingsForStatus,
    totalCount,
    pendingCount,
    confirmedCount,
    expiredCount,
    completedCount,
    cancelledCount,
    t,
  ]);

  const CATEGORY_TABS = [
    {
      id: "RENTAL",
      label: t("partner.bookings.catRentalLabel"),
      subtitle: t("partner.bookings.catRentalSub"),
      icon: Car,
    },
    {
      id: "HOTEL",
      label: t("partner.bookings.catHotelLabel"),
      subtitle: t("partner.bookings.catHotelSub"),
      icon: Hotel,
    },
    {
      id: "RESTAURANT",
      label: t("partner.bookings.catRestaurantLabel"),
      subtitle: t("partner.bookings.catRestaurantSub"),
      icon: Utensils,
    },
    {
      id: "CHAT_OFFER",
      label: t("partner.bookings.catChatLabel"),
      subtitle: t("partner.bookings.catChatSub"),
      icon: MessageSquare,
    },
    {
      id: "ALL",
      label: t("partner.bookings.catAllLabel"),
      subtitle: t("partner.bookings.catAllSub"),
      icon: Layers,
    },
  ];

  const totalPages = Math.max(1, Math.ceil(filteredBookings.length / PAGE_SIZE));
  const safePage = Math.min(currentPage, totalPages);
  const paginatedBookings = React.useMemo(() => {
    const start = (safePage - 1) * PAGE_SIZE;
    return filteredBookings.slice(start, start + PAGE_SIZE);
  }, [filteredBookings, safePage]);

  const formatSchedule = (item: UnifiedPartnerBooking) => {
    try {
      if (item.sourceType === "RESTAURANT") {
        const date = new Date(item.startDateTime);
        const timeStr = date.toLocaleTimeString(numberLocale, { hour: "2-digit", minute: "2-digit" });
        const dateStr = date.toLocaleDateString(numberLocale, {
          weekday: "short",
          day: "2-digit",
          month: "2-digit",
          year: "numeric",
        });
        return `${timeStr} · ${dateStr}`;
      } else if (item.sourceType === "HOTEL") {
        return t("partner.bookings.scheduleHotelRange", {
          start: item.startDateTime,
          end: item.endDateTime || "—",
        });
      } else if (item.sourceType === "RENTAL") {
        const pDate = new Date(item.startDateTime).toLocaleDateString(numberLocale);
        const rDate = item.endDateTime ? new Date(item.endDateTime).toLocaleDateString(numberLocale) : "";
        return t("partner.bookings.scheduleRentalRange", {
          start: pDate,
          end: rDate || "—",
        });
      } else {
        const timePrefix = item.timeSlot ? `${item.timeSlot} · ` : "";
        return `${timePrefix}${item.startDateTime}${item.endDateTime ? ` → ${item.endDateTime}` : ""}`;
      }
    } catch {
      return item.startDateTime;
    }
  };

  const getEmptyStateDetails = () => {
    if (selectedServiceType === "RENTAL") {
      return {
        icon: Car,
        title: t("partner.bookings.emptyRentalTitle"),
        description:
          searchQuery || selectedBusinessId !== "ALL" || selectedStatus !== "ALL"
            ? t("partner.bookings.emptyFilteredDesc")
            : t("partner.bookings.emptyRentalDesc"),
      };
    }
    if (selectedServiceType === "HOTEL") {
      return {
        icon: Hotel,
        title: t("partner.bookings.emptyHotelTitle"),
        description:
          searchQuery || selectedBusinessId !== "ALL" || selectedStatus !== "ALL"
            ? t("partner.bookings.emptyFilteredDesc")
            : t("partner.bookings.emptyHotelDesc"),
      };
    }
    if (selectedServiceType === "RESTAURANT") {
      return {
        icon: Utensils,
        title: t("partner.bookings.emptyRestaurantTitle"),
        description:
          searchQuery || selectedBusinessId !== "ALL" || selectedStatus !== "ALL"
            ? t("partner.bookings.emptyFilteredDesc")
            : t("partner.bookings.emptyRestaurantDesc"),
      };
    }
    if (selectedServiceType === "CHAT_OFFER") {
      return {
        icon: MessageSquare,
        title: t("partner.bookings.emptyChatTitle"),
        description:
          searchQuery || selectedBusinessId !== "ALL" || selectedStatus !== "ALL"
            ? t("partner.bookings.emptyFilteredDesc")
            : t("partner.bookings.emptyChatDesc"),
      };
    }
    return {
      icon: CalendarDays,
      title: t("partner.bookings.emptyAllTitle"),
      description:
        searchQuery || selectedBusinessId !== "ALL" || selectedStatus !== "ALL"
          ? t("partner.bookings.emptyAllFilteredDesc")
          : t("partner.bookings.emptyAllDesc"),
    };
  };

  const emptyState = getEmptyStateDetails();
  const EmptyIcon = emptyState.icon;
  const MetricTotalIcon = categoryMetrics.totalIcon;

  return (
    <div className="space-y-6">
      {/* Top Category Workspaces */}
      <div className="space-y-2.5">
        <div className="flex items-center justify-between">
          <div className="flex items-center gap-2">
            <span className="text-xs font-bold uppercase tracking-wider text-muted-foreground">
              {t("partner.bookings.servicesHeading")}
            </span>
            <span className="text-xs text-muted-foreground hidden sm:inline">
              {t("partner.bookings.servicesHint")}
            </span>
          </div>
        </div>

        <div className="grid grid-cols-2 sm:grid-cols-5 gap-2.5">
          {CATEGORY_TABS.map((cat) => {
            const Icon = cat.icon;
            const isSelected = selectedServiceType === cat.id;
            const stCount = serviceTypeCounts[cat.id] ?? { total: 0, pending: 0 };
            return (
              <button
                key={cat.id}
                type="button"
                onClick={() => handleSelectCategory(cat.id)}
                className={cn(
                  "relative flex flex-col items-start p-3 sm:p-3.5 rounded-2xl border text-left transition-all cursor-pointer group",
                  isSelected
                    ? "border-primary bg-primary/5 shadow-2xs ring-1 ring-primary/20"
                    : "border-border/70 bg-card hover:bg-muted/40 hover:border-border",
                )}
              >
                <div className="flex items-center justify-between w-full mb-2">
                  <div
                    className={cn(
                      "h-8 w-8 rounded-xl flex items-center justify-center shrink-0 transition-colors",
                      isSelected
                        ? "bg-primary text-primary-foreground shadow-2xs"
                        : "bg-muted text-muted-foreground group-hover:text-foreground",
                    )}
                  >
                    <Icon className="h-4 w-4" />
                  </div>

                  {stCount.pending > 0 ? (
                    <span className="inline-flex items-center justify-center min-w-[20px] h-5 px-1.5 rounded-full bg-rose-500 text-white text-[11px] font-bold shadow-2xs animate-pulse">
                      {stCount.pending}
                    </span>
                  ) : stCount.total > 0 ? (
                    <span className="text-xs font-semibold text-muted-foreground bg-muted/70 px-2 py-0.5 rounded-full">
                      {stCount.total}
                    </span>
                  ) : (
                    <span className="text-xs text-muted-foreground/60">0</span>
                  )}
                </div>

                <span
                  className={cn(
                    "text-xs sm:text-sm font-bold truncate w-full",
                    isSelected
                      ? "text-foreground"
                      : "text-muted-foreground group-hover:text-foreground",
                  )}
                >
                  {cat.label}
                </span>
                <span className="text-[11px] text-muted-foreground line-clamp-1 mt-0.5 hidden sm:block">
                  {cat.subtitle}
                </span>
              </button>
            );
          })}
        </div>
      </div>

      {/* Metrics Banner */}
      <div className="grid grid-cols-2 sm:grid-cols-4 gap-3 sm:gap-4">
        <div className="rounded-xl border border-border/70 bg-card p-3.5 shadow-2xs">
          <div className="flex items-center justify-between text-muted-foreground">
            <span className="text-xs font-medium">{categoryMetrics.totalLabel}</span>
            <MetricTotalIcon className="h-4 w-4" />
          </div>
          <p className="text-2xl font-bold text-foreground mt-1.5">{totalCount}</p>
        </div>

        <div className="rounded-xl border border-amber-500/30 bg-amber-500/5 p-3.5 shadow-2xs">
          <div className="flex items-center justify-between text-amber-600 dark:text-amber-400">
            <span className="text-xs font-medium flex items-center gap-1.5">
              <span className="relative flex h-2 w-2">
                {pendingCount > 0 && (
                  <span className="animate-ping absolute inline-flex h-full w-full rounded-full bg-amber-400 opacity-75" />
                )}
                <span className="relative inline-flex rounded-full h-2 w-2 bg-amber-500" />
              </span>
              {categoryMetrics.pendingLabel}
            </span>
            <Clock className="h-4 w-4" />
          </div>
          <p className="text-2xl font-bold text-amber-700 dark:text-amber-300 mt-1.5">
            {pendingCount}
          </p>
        </div>

        <div className="rounded-xl border border-emerald-500/30 bg-emerald-500/5 p-3.5 shadow-2xs">
          <div className="flex items-center justify-between text-emerald-600 dark:text-emerald-400">
            <span className="text-xs font-medium">{categoryMetrics.confirmedLabel}</span>
            <CheckCircle2 className="h-4 w-4" />
          </div>
          <p className="text-2xl font-bold text-emerald-700 dark:text-emerald-300 mt-1.5">
            {confirmedCount}
          </p>
        </div>

        <div className="rounded-xl border border-blue-500/30 bg-blue-500/5 p-3.5 shadow-2xs">
          <div className="flex items-center justify-between text-blue-600 dark:text-blue-400">
            <span className="text-xs font-medium">{categoryMetrics.completedLabel}</span>
            <Users className="h-4 w-4" />
          </div>
          <p className="text-2xl font-bold text-blue-700 dark:text-blue-300 mt-1.5">
            {completedCount}
          </p>
        </div>
      </div>

      {/* Control / Filter Bar */}
      <div className="rounded-2xl border border-border/70 bg-card p-4 sm:p-5 space-y-4 shadow-2xs">
        {/* Top Row: Search + Primary Actions */}
        <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
          <div className="relative flex-1 max-w-md">
            <Search className="absolute left-3 top-1/2 -translate-y-1/2 h-3.5 w-3.5 text-muted-foreground" />
            <Input
              type="text"
              placeholder={t("partner.bookings.searchPlaceholder")}
              value={searchQuery}
              onChange={(e) => {
                setSearchQuery(e.target.value);
                setCurrentPage(1);
              }}
              className="h-9 pl-8 pr-8 text-xs bg-muted/30"
            />
            {searchQuery && (
              <button
                type="button"
                onClick={() => {
                  setSearchQuery("");
                  setCurrentPage(1);
                }}
                className="absolute right-2.5 top-1/2 -translate-y-1/2 text-muted-foreground hover:text-foreground"
              >
                <X className="h-3.5 w-3.5" />
              </button>
            )}
          </div>

          <div className="flex items-center gap-2 shrink-0 self-end sm:self-auto">
            <Button
              size="sm"
              onClick={() => setDirectBookingOpen(true)}
              className="h-9 text-xs gap-1.5 shadow-xs"
            >
              <Plus className="h-3.5 w-3.5" />
              <span>
                {selectedServiceType === "RENTAL"
                  ? t("partner.bookings.createDirectRental")
                  : t("partner.bookings.createDirectBooking")}
              </span>
            </Button>

            <Button
              variant="outline"
              size="sm"
              onClick={loadAllBookings}
              disabled={loading}
              className="h-9 text-xs gap-1.5"
            >
              <RefreshCw className={`h-3.5 w-3.5 ${loading ? "animate-spin" : ""}`} />
              {t("common.refresh")}
            </Button>
          </div>
        </div>

        {/* Business Filter Row */}
        {relevantBusinesses.length > 1 ? (
          <div className="flex items-center gap-2 flex-wrap pt-3 border-t border-border/50">
            <span className="text-xs font-semibold text-muted-foreground shrink-0">
              {t("partner.bookings.businessFilterLabel")}
            </span>
            <div className="flex items-center gap-1.5 flex-wrap">
              <Button
                variant={selectedBusinessId === "ALL" ? "default" : "outline"}
                size="sm"
                onClick={() => {
                  hasUserPickedFilterRef.current = true;
                  setSelectedBusinessId("ALL");
                  setCurrentPage(1);
                }}
                className="h-8 text-xs font-medium gap-1.5 rounded-full px-3"
              >
                <span>{t("partner.bookings.tabAll", { count: relevantBusinesses.length })}</span>
                {bookings.filter(
                  (b) =>
                    (selectedServiceType === "ALL" || b.sourceType === selectedServiceType) &&
                    b.normalizedStatus === "PENDING",
                ).length > 0 && (
                  <span className="inline-flex items-center justify-center min-w-[18px] h-4 px-1 rounded-full bg-rose-500 text-white text-micro font-bold leading-none">
                    {
                      bookings.filter(
                        (b) =>
                          (selectedServiceType === "ALL" || b.sourceType === selectedServiceType) &&
                          b.normalizedStatus === "PENDING",
                      ).length
                    }
                  </span>
                )}
              </Button>
              {relevantBusinesses.map((biz) => {
                const isSelected = selectedBusinessId === biz.id;
                const bizPending = pendingByBusiness.get(biz.id) ?? 0;
                return (
                  <Button
                    key={biz.id}
                    variant={isSelected ? "default" : "outline"}
                    size="sm"
                    onClick={() => {
                      hasUserPickedFilterRef.current = true;
                      setSelectedBusinessId(biz.id);
                      setCurrentPage(1);
                    }}
                    className="h-8 text-xs font-medium gap-1.5 rounded-full px-3"
                  >
                    {biz.kind === "RESTAURANT" ? (
                      <Utensils className="h-3 w-3 shrink-0" />
                    ) : biz.kind === "HOTEL" ? (
                      <Hotel className="h-3 w-3 shrink-0" />
                    ) : biz.kind === "RENTAL_SERVICE" ? (
                      <Car className="h-3 w-3 text-teal-500 shrink-0" />
                    ) : (
                      <Compass className="h-3 w-3 shrink-0" />
                    )}
                    <span className="truncate max-w-[160px]">{biz.displayName}</span>
                    {bizPending > 0 && (
                      <span className="inline-flex items-center justify-center min-w-[18px] h-4 px-1 rounded-full bg-rose-500 text-white text-micro font-bold leading-none">
                        {bizPending}
                      </span>
                    )}
                  </Button>
                );
              })}
            </div>
          </div>
        ) : relevantBusinesses.length === 1 ? (
          <div className="flex items-center gap-2 pt-3 border-t border-border/50 text-xs">
            <span className="font-semibold text-muted-foreground shrink-0">
              {t("partner.bookings.businessFilterLabel")}
            </span>
            <span className="inline-flex items-center gap-1.5 bg-primary/10 text-primary font-semibold px-3 py-1 rounded-full">
              {relevantBusinesses[0].kind === "RENTAL_SERVICE" ? (
                <Car className="h-3.5 w-3.5" />
              ) : relevantBusinesses[0].kind === "HOTEL" ? (
                <Hotel className="h-3.5 w-3.5" />
              ) : relevantBusinesses[0].kind === "RESTAURANT" ? (
                <Utensils className="h-3.5 w-3.5" />
              ) : (
                <Compass className="h-3.5 w-3.5" />
              )}
              <span>{relevantBusinesses[0].displayName}</span>
            </span>
          </div>
        ) : null}

        {/* Status Tabs Row */}
        <div className="flex items-center gap-1.5 overflow-x-auto pb-1 sm:pb-0 scrollbar-none pt-3 border-t border-border/50">
          {categoryStatusTabs.map((tab) => (
            <Button
              key={tab.id}
              variant={selectedStatus === tab.id ? "default" : "ghost"}
              size="sm"
              onClick={() => {
                hasUserPickedFilterRef.current = true;
                setSelectedStatus(tab.id);
                setCurrentPage(1);
              }}
              className={`h-7 text-xs font-medium shrink-0 ${
                tab.highlight && selectedStatus !== tab.id
                  ? "text-amber-700 bg-amber-500/10 hover:bg-amber-500/20"
                  : ""
              }`}
            >
              {tab.label}
            </Button>
          ))}
        </div>
      </div>

      {/* Notifications */}
      {error && (
        <div className="rounded-xl border border-destructive/20 bg-destructive/10 p-3.5 text-xs text-destructive flex items-center gap-2">
          <AlertCircle className="h-4 w-4 shrink-0" />
          <span>{error}</span>
        </div>
      )}

      {actionSuccess && (
        <div className="rounded-xl border border-emerald-500/20 bg-emerald-500/10 p-3.5 text-xs text-emerald-600 dark:text-emerald-400 flex items-center gap-2">
          <CheckCircle2 className="h-4 w-4 shrink-0" />
          <span>{actionSuccess}</span>
        </div>
      )}

      {/* Content List */}
      {loading ? (
        <div className="space-y-3">
          {[1, 2, 3].map((i) => (
            <div key={i} className="h-32 animate-pulse rounded-2xl bg-muted/40 border border-border" />
          ))}
        </div>
      ) : filteredBookings.length === 0 ? (
        <div className="flex flex-col items-center justify-center rounded-2xl border border-dashed border-border/80 p-12 text-center bg-card/40 space-y-2">
          <EmptyIcon className="h-10 w-10 text-muted-foreground/40 mb-1" />
          <h3 className="text-base font-semibold text-foreground">{emptyState.title}</h3>
          <p className="text-xs text-muted-foreground max-w-md">{emptyState.description}</p>
          {(searchQuery ||
            selectedBusinessId !== "ALL" ||
            selectedServiceType !== "ALL" ||
            selectedStatus !== "ALL") && (
            <Button
              variant="outline"
              size="sm"
              onClick={() => {
                hasUserPickedFilterRef.current = true;
                setSelectedBusinessId("ALL");
                setSelectedServiceType("ALL");
                setSelectedStatus("ALL");
                setSearchQuery("");
                setCurrentPage(1);
              }}
              className="mt-2 text-xs h-8"
            >
              {t("partner.bookings.resetFilters")}
            </Button>
          )}
        </div>
      ) : (
        <div className="grid gap-3.5">
          {paginatedBookings.map((item) => {
            const isPending = item.normalizedStatus === "PENDING";
            const isConfirmed = item.normalizedStatus === "CONFIRMED";
            const isCompleted = item.normalizedStatus === "COMPLETED";
            const isCancelled = item.normalizedStatus === "CANCELLED" || item.normalizedStatus === "REJECTED";
            const isExpired = item.normalizedStatus === "EXPIRED";

            return (
              <Card
                key={`${item.sourceType}-${item.id}`}
                className="overflow-hidden border-border/80 shadow-2xs hover:border-primary/40 transition-colors"
              >
                <CardContent className="p-4 sm:p-5 space-y-3.5">
                  {/* Top Bar: Service tag, Business name, Booking code & Status */}
                  <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-2 border-b border-border/50 pb-3">
                    <div className="flex items-center gap-2 flex-wrap">
                      <Badge
                        variant="outline"
                        className={`text-micro font-semibold gap-1 ${
                          item.sourceType === "RESTAURANT"
                            ? "border-amber-500/30 bg-amber-500/10 text-amber-700 dark:text-amber-400"
                            : item.sourceType === "HOTEL"
                            ? "border-blue-500/30 bg-blue-500/10 text-blue-700 dark:text-blue-400"
                            : item.sourceType === "RENTAL"
                            ? "border-teal-500/30 bg-teal-500/10 text-teal-700 dark:text-teal-400"
                            : "border-purple-500/30 bg-purple-500/10 text-purple-700 dark:text-purple-400"
                        }`}
                      >
                        {item.sourceType === "RESTAURANT" ? (
                          <>
                            <Utensils className="h-3 w-3" /> {t("partner.hub.kindRestaurant")}
                          </>
                        ) : item.sourceType === "HOTEL" ? (
                          <>
                            <Hotel className="h-3 w-3" /> {t("partner.hub.kindHotel")}
                          </>
                        ) : item.sourceType === "RENTAL" ? (
                          <>
                            <Car className="h-3 w-3" /> {t("partner.hub.kindRentalService")}
                          </>
                        ) : (
                          <>
                            <MessageSquare className="h-3 w-3" /> {t("partner.bookings.sourceChatOffer")}
                          </>
                        )}
                      </Badge>

                      <span className="text-xs font-semibold text-foreground">
                        {item.businessName}
                      </span>

                      <button
                        onClick={() => handleCopyCode(item.bookingCode)}
                        className="inline-flex items-center gap-1 font-mono text-micro text-muted-foreground hover:text-foreground bg-muted/40 px-2 py-0.5 rounded transition-colors"
                        title={t("partner.bookings.copyCodeTitle")}
                      >
                        <span>{item.bookingCode}</span>
                        <Copy className="h-3 w-3" />
                        {copiedCode === item.bookingCode && (
                          <span className="text-emerald-600 text-micro">{t("partner.bookings.copiedShort")}</span>
                        )}
                      </button>
                    </div>

                    <div className="flex items-center gap-2">
                      <Badge
                        variant="outline"
                        className={`text-micro font-semibold uppercase ${
                          isPending
                            ? "border-amber-500/40 bg-amber-500/10 text-amber-600 dark:text-amber-400"
                            : isConfirmed
                            ? "border-emerald-600/30 bg-emerald-600/15 text-emerald-700 dark:text-emerald-400"
                            : isCompleted
                            ? "border-blue-500/30 bg-blue-500/10 text-blue-600 dark:text-blue-400"
                            : isExpired
                            ? "border-muted-foreground/30 bg-muted/40 text-muted-foreground"
                            : "border-destructive/30 bg-destructive/10 text-destructive"
                        }`}
                      >
                        {item.statusLabel}
                      </Badge>
                    </div>
                  </div>

                  {/* Main Grid: Customer info, Time & Service details */}
                  <div className="grid grid-cols-1 md:grid-cols-3 gap-4">
                    {/* Col 1: Customer Contact */}
                    <div className="space-y-1.5">
                      <span className="text-micro font-medium text-muted-foreground block">
                        {t("partner.bookings.colGuestInfo")}
                      </span>
                      <div className="flex items-center gap-2">
                        <span className="font-semibold text-sm text-foreground">
                          {item.customerName}
                        </span>
                      </div>
                      <div className="flex flex-wrap items-center gap-2 pt-0.5">
                        {item.customerPhone ? (
                          <a
                            href={`tel:${item.customerPhone}`}
                            className="inline-flex items-center gap-1 text-xs text-primary font-medium hover:underline bg-primary/10 px-2 py-0.5 rounded-full"
                          >
                            <Phone className="h-3 w-3" />
                            <span>{item.customerPhone}</span>
                          </a>
                        ) : (
                          <span className="text-xs text-muted-foreground italic">
                            {t("partner.bookings.noPhone")}
                          </span>
                        )}
                        {item.customerEmail && (
                          <span className="text-xs text-muted-foreground block truncate">
                            {item.customerEmail}
                          </span>
                        )}
                      </div>
                    </div>

                    {/* Col 2: Schedule & Party Size */}
                    <div className="space-y-1.5">
                      <span className="text-micro font-medium text-muted-foreground block">
                        {t("partner.bookings.colScheduleQty")}
                      </span>
                      <div className="flex items-center gap-1.5 text-xs font-semibold text-foreground">
                        <Clock className="h-3.5 w-3.5 text-primary shrink-0" />
                        <span>{formatSchedule(item)}</span>
                      </div>
                      <div className="flex items-center gap-1.5 text-xs text-muted-foreground">
                        {item.sourceType === "RENTAL" ? (
                          <>
                            <Car className="h-3.5 w-3.5 text-teal-600 shrink-0" />
                            <span>
                              {t("partner.bookings.rentalQtyDelivery", {
                                count: item.adultsCount,
                                method:
                                  item.rentalBooking?.pickupOption === "DOOR_DELIVERY" ||
                                  item.rentalBooking?.pickupOption === "DELIVERY_TO_LOCATION"
                                    ? t("partner.bookings.deliveryMethodDoor")
                                    : t("partner.bookings.deliveryMethodStore"),
                              })}
                            </span>
                          </>
                        ) : (
                          <>
                            <Users className="h-3.5 w-3.5 text-muted-foreground shrink-0" />
                            <span>
                              {t("partner.bookings.partyAdults", { count: item.adultsCount })}
                              {item.childrenCount > 0
                                ? `, ${t("partner.bookings.partyChildren", { count: item.childrenCount })}`
                                : ""}
                            </span>
                          </>
                        )}
                      </div>
                      <div className="text-xs text-foreground font-medium">
                        {item.serviceTitle}
                      </div>
                    </div>

                    {/* Col 3: Price & Notes */}
                    <div className="space-y-1.5">
                      <span className="text-micro font-medium text-muted-foreground block">
                        {t("partner.bookings.colPriceNotes")}
                      </span>
                      <div className="text-sm font-bold text-foreground">
                        {item.isFreeOrPayAtVenue ? (
                          <span className="text-emerald-600 dark:text-emerald-400">
                            {t("partner.bookings.freeTableNote")}
                          </span>
                        ) : (
                          <span>
                            {new Intl.NumberFormat(numberLocale).format(item.totalPrice)}{" "}
                            {item.currency}
                          </span>
                        )}
                      </div>
                      {item.specialNotes && (
                        <div className="rounded-md bg-muted/40 p-2 text-xs text-muted-foreground border border-border/40 line-clamp-2">
                          <span className="font-semibold text-foreground">{t("partner.bookings.notesPrefix")}</span>{" "}
                          {item.specialNotes}
                        </div>
                      )}
                    </div>
                  </div>

                  {/* Action Bar */}
                  <div className="flex flex-wrap items-center justify-between gap-2 pt-3 border-t border-border/50">
                    <div className="flex items-center gap-2">
                      {/* Direct Chat Button */}
                      {(item.customerId || item.threadId) && (
                        <Button
                          asChild
                          variant="outline"
                          size="sm"
                          className="h-8 text-xs font-medium border-primary/30 text-primary hover:bg-primary/5"
                        >
                          <Link
                            href={
                              item.threadId
                                ? `/chat?t=${item.threadId}`
                                : `/chat?userId=${item.customerId}`
                            }
                          >
                            <MessageSquare className="mr-1.5 h-3.5 w-3.5 text-primary" />
                            {t("partner.bookings.messageGuest")}
                          </Link>
                        </Button>
                      )}

                      {/* Direct Call Button */}
                      {item.customerPhone && (
                        <Button
                          asChild
                          variant="ghost"
                          size="sm"
                          className="h-8 text-xs font-medium text-muted-foreground hover:text-foreground"
                        >
                          <a href={`tel:${item.customerPhone}`}>
                            <Phone className="mr-1.5 h-3.5 w-3.5" />
                            {t("partner.bookings.callGuest")}
                          </a>
                        </Button>
                      )}
                    </div>

                    <div className="flex items-center gap-2 ml-auto">
                      {isExpired && (
                        <div className="flex items-center gap-1.5 text-xs text-muted-foreground bg-muted/40 px-3 py-1.5 rounded-md border border-border/40">
                          <Clock className="h-3.5 w-3.5 text-muted-foreground" />
                          <span>{t("partner.bookings.expiredNotice")}</span>
                        </div>
                      )}

                      {/* Restaurant Reservation Decisions */}
                      {item.sourceType === "RESTAURANT" && isPending && (
                        <>
                          <Button
                            size="sm"
                            disabled={busyId === item.id}
                            onClick={() => handleConfirmRestaurant(item)}
                            className="h-8 text-xs bg-emerald-600 hover:bg-emerald-700 text-white font-semibold gap-1.5 shadow-2xs"
                          >
                            {busyId === item.id ? (
                              <Loader2 className="h-3.5 w-3.5 animate-spin" />
                            ) : (
                              <Check className="h-3.5 w-3.5" />
                            )}
                            {t("partner.bookings.actionConfirmTable")}
                          </Button>
                          <Button
                            size="sm"
                            variant="outline"
                            disabled={busyId === item.id}
                            onClick={() => handleOpenReject(item)}
                            className="h-8 text-xs text-destructive hover:bg-destructive/10 border-destructive/30 gap-1"
                          >
                            <X className="h-3.5 w-3.5" />
                            {t("partner.bookings.actionReject")}
                          </Button>
                        </>
                      )}

                      {/* Hotel Booking Actions */}
                      {item.sourceType === "HOTEL" && (
                        <>
                          {isPending && (
                            <>
                              <Button
                                size="sm"
                                disabled={busyId === item.id}
                                onClick={() => handleConfirmHotel(item)}
                                className="h-8 text-xs bg-emerald-600 hover:bg-emerald-700 text-white font-semibold gap-1.5 shadow-2xs"
                              >
                                {busyId === item.id ? (
                                  <Loader2 className="h-3.5 w-3.5 animate-spin" />
                                ) : (
                                  <Check className="h-3.5 w-3.5" />
                                )}
                                {t("partner.bookings.actionConfirmRoom")}
                              </Button>
                              <Button
                                size="sm"
                                variant="outline"
                                disabled={busyId === item.id}
                                onClick={() => handleOpenReject(item)}
                                className="h-8 text-xs text-destructive hover:bg-destructive/10 border-destructive/30 gap-1"
                              >
                                <X className="h-3.5 w-3.5" />
                                {t("partner.bookings.actionReject")}
                              </Button>
                            </>
                          )}

                          {isConfirmed && (
                            <>
                              <Button
                                size="sm"
                                disabled={busyId === item.id}
                                onClick={() => handleHotelOperationalAction(item, "check-in")}
                                className="h-8 text-xs bg-blue-600 hover:bg-blue-700 text-white font-semibold gap-1.5 shadow-2xs"
                              >
                                {busyId === item.id ? (
                                  <Loader2 className="h-3.5 w-3.5 animate-spin" />
                                ) : (
                                  <CheckCircle2 className="h-3.5 w-3.5" />
                                )}
                                {t("partner.bookings.actionCheckIn")}
                              </Button>
                              <Button
                                size="sm"
                                variant="outline"
                                disabled={busyId === item.id}
                                onClick={() => handleHotelOperationalAction(item, "no-show")}
                                className="h-8 text-xs text-muted-foreground gap-1"
                              >
                                {t("partner.bookings.actionNoShow")}
                              </Button>
                            </>
                          )}

                          {item.rawStatus === "CHECKED_IN" && (
                            <Button
                              size="sm"
                              disabled={busyId === item.id}
                              onClick={() => handleHotelOperationalAction(item, "check-out")}
                              className="h-8 text-xs font-semibold gap-1.5"
                            >
                              {busyId === item.id ? (
                                <Loader2 className="h-3.5 w-3.5 animate-spin" />
                              ) : (
                                <Clock className="h-3.5 w-3.5" />
                              )}
                              {t("partner.bookings.actionCheckOut")}
                            </Button>
                          )}
                        </>
                      )}

                      {/* Rental Booking Actions */}
                      {item.sourceType === "RENTAL" && (
                        <>
                          {isPending && (
                            <>
                              <Button
                                size="sm"
                                disabled={busyId === item.id}
                                onClick={() => handleConfirmRental(item)}
                                className="h-8 text-xs bg-emerald-600 hover:bg-emerald-700 text-white font-semibold gap-1.5 shadow-2xs"
                              >
                                {busyId === item.id ? (
                                  <Loader2 className="h-3.5 w-3.5 animate-spin" />
                                ) : (
                                  <Check className="h-3.5 w-3.5" />
                                )}
                                {t("partner.bookings.actionConfirmRental")}
                              </Button>
                              <Button
                                size="sm"
                                variant="outline"
                                disabled={busyId === item.id}
                                onClick={() => handleOpenReject(item)}
                                className="h-8 text-xs text-destructive hover:bg-destructive/10 border-destructive/30 gap-1"
                              >
                                <X className="h-3.5 w-3.5" />
                                {t("partner.bookings.actionReject")}
                              </Button>
                            </>
                          )}

                          {item.rawStatus === "CONFIRMED" && (
                            <Button
                              size="sm"
                              disabled={busyId === item.id}
                              onClick={() => handleHandoverRental(item)}
                              className="h-8 text-xs bg-teal-600 hover:bg-teal-700 text-white font-semibold gap-1.5 shadow-2xs"
                            >
                              {busyId === item.id ? (
                                <Loader2 className="h-3.5 w-3.5 animate-spin" />
                              ) : (
                                <Car className="h-3.5 w-3.5" />
                              )}
                              {t("partner.bookings.actionHandoverRental")}
                            </Button>
                          )}

                          {item.rawStatus === "IN_USE" && (
                            <Button
                              size="sm"
                              disabled={busyId === item.id}
                              onClick={() => handleReturnRental(item)}
                              className="h-8 text-xs bg-blue-600 hover:bg-blue-700 text-white font-semibold gap-1.5 shadow-2xs"
                            >
                              {busyId === item.id ? (
                                <Loader2 className="h-3.5 w-3.5 animate-spin" />
                              ) : (
                                <CheckCircle2 className="h-3.5 w-3.5" />
                              )}
                              {t("partner.bookings.actionReturnRental")}
                            </Button>
                          )}
                        </>
                      )}

                      {/* Chat Offer details link */}
                      {item.sourceType === "CHAT_OFFER" && item.threadId && (
                        <Button asChild size="sm" className="h-8 text-xs font-semibold">
                          <Link href={`/chat?t=${item.threadId}`}>
                            {t("partner.bookings.viewInChat")}
                            <ChevronRight className="ml-1 h-3.5 w-3.5" />
                          </Link>
                        </Button>
                      )}
                    </div>
                  </div>
                </CardContent>
              </Card>
            );
          })}
        </div>
      )}

      {/* Pagination Controls */}
      {totalPages > 1 && (
        <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3 border-t border-border/60 pt-4 px-1">
          <span className="text-xs text-muted-foreground">
            {t("partner.bookings.paginationSummary", {
              page: safePage,
              total: totalPages,
              count: filteredBookings.length,
            })}
          </span>
          <div className="flex items-center gap-1.5 self-center sm:self-auto">
            <Button
              variant="outline"
              size="sm"
              onClick={() => setCurrentPage((p) => Math.max(1, p - 1))}
              disabled={safePage <= 1}
              className="h-8 text-xs font-medium"
            >
              &larr; {t("common.previous")}
            </Button>
            {Array.from({ length: totalPages }).map((_, idx) => {
              const pNum = idx + 1;
              if (totalPages > 6 && Math.abs(pNum - safePage) > 2 && pNum !== 1 && pNum !== totalPages) {
                if (Math.abs(pNum - safePage) === 3) {
                  return <span key={pNum} className="text-xs text-muted-foreground px-1">...</span>;
                }
                return null;
              }
              return (
                <Button
                  key={pNum}
                  variant={safePage === pNum ? "default" : "outline"}
                  size="sm"
                  onClick={() => setCurrentPage(pNum)}
                  className="h-8 w-8 text-xs font-medium p-0"
                >
                  {pNum}
                </Button>
              );
            })}
            <Button
              variant="outline"
              size="sm"
              onClick={() => setCurrentPage((p) => Math.min(totalPages, p + 1))}
              disabled={safePage >= totalPages}
              className="h-8 text-xs font-medium"
            >
              {t("common.next")} &rarr;
            </Button>
          </div>
        </div>
      )}

      {/* Reject Modal */}
      <Dialog open={rejectModalOpen} onOpenChange={setRejectModalOpen}>
        <DialogContent className="max-w-md">
          <DialogHeader>
            <DialogTitle className="text-base font-bold text-destructive flex items-center gap-2">
              <XCircle className="h-5 w-5" />
              {t("partner.bookings.rejectModalTitle", { code: targetBooking?.bookingCode ?? "" })}
            </DialogTitle>
            <DialogDescription className="text-xs text-muted-foreground">
              {t("partner.bookings.rejectModalDesc")}
            </DialogDescription>
          </DialogHeader>

          <div className="space-y-3 py-2">
            <div>
              <span className="text-micro font-medium text-muted-foreground block mb-1.5">
                {t("partner.bookings.rejectPresetsLabel")}
              </span>
              <div className="flex flex-wrap gap-1.5">
                {presetRejectReasons.map((preset) => (
                  <button
                    key={preset}
                    type="button"
                    onClick={() => setRejectReason(preset)}
                    className="text-micro px-2 py-1 rounded-md bg-muted/60 hover:bg-muted text-foreground border border-border/60 transition-colors"
                  >
                    {preset}
                  </button>
                ))}
              </div>
            </div>

            <Textarea
              rows={3}
              placeholder={t("partner.bookings.rejectReasonPlaceholder")}
              value={rejectReason}
              onChange={(e) => setRejectReason(e.target.value)}
              className="text-xs"
            />
          </div>

          <DialogFooter className="gap-2 sm:gap-0">
            <Button
              variant="outline"
              size="sm"
              onClick={() => setRejectModalOpen(false)}
              className="h-8 text-xs"
            >
              {t("common.cancel")}
            </Button>
            <Button
              variant="destructive"
              size="sm"
              onClick={handleRejectSubmit}
              disabled={busyId === targetBooking?.id}
              className="h-8 text-xs font-medium"
            >
              {busyId === targetBooking?.id ? (
                <Loader2 className="h-3.5 w-3.5 animate-spin mr-1.5" />
              ) : null}
              {t("partner.bookings.confirmRejectButton")}
            </Button>
          </DialogFooter>
        </DialogContent>
      </Dialog>

      <CreateDirectBookingModal
        open={directBookingOpen}
        onOpenChange={setDirectBookingOpen}
        businesses={businesses}
        initialBusinessId={selectedBusinessId !== "ALL" ? selectedBusinessId : undefined}
        onSuccess={loadAllBookings}
      />
    </div>
  );
}

