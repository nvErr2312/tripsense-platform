import * as React from "react";
import { act } from "react";
import { createRoot } from "react-dom/client";
import { describe, expect, it, vi, beforeEach } from "vitest";
import { renderToStaticMarkup } from "react-dom/server";
import { I18nProvider } from "@/i18n";
import { RestaurantReservationDialog } from "../components/restaurant-reservation-dialog";
import { PartnerBusinessCard } from "../components/partner-business-card";
import { isReservationExpired } from "../components/restaurant-reservations-tab";
import type { BusinessDetailDto, RestaurantReservationDto } from "../types";

const mockApiClient = vi.fn();

vi.mock("@/services/api-client", () => ({
  apiClient: (...args: unknown[]) => mockApiClient(...args),
}));

vi.mock("@/components/ui/dialog", () => ({
  Dialog: ({ children, open }: { children: React.ReactNode; open?: boolean }) => (open !== false ? <div>{children}</div> : null),
  DialogContent: ({ children, className }: { children: React.ReactNode; className?: string }) => (
    <div className={className}>{children}</div>
  ),
  DialogHeader: ({ children, className }: { children: React.ReactNode; className?: string }) => (
    <div className={className}>{children}</div>
  ),
  DialogTitle: ({ children, className }: { children: React.ReactNode; className?: string }) => (
    <h2 className={className}>{children}</h2>
  ),
  DialogDescription: ({ children, className }: { children: React.ReactNode; className?: string }) => (
    <p className={className}>{children}</p>
  ),
  DialogFooter: ({ children, className }: { children: React.ReactNode; className?: string }) => (
    <div className={children ? className : undefined}>{children}</div>
  ),
}));

describe("RestaurantReservationDialog Component", () => {
  beforeEach(() => {
    vi.clearAllMocks();
  });

  it("renders reservation dialog with contact inputs (name, phone), datetime, and guests", () => {
    const html = renderToStaticMarkup(
      <I18nProvider initialLocale="vi">
        <RestaurantReservationDialog
          businessId="rest-123"
          restaurantName="Lantern Kitchen Hoi An"
          open={true}
          onOpenChange={() => {}}
        />
      </I18nProvider>
    );

    expect(html).toContain("Lantern Kitchen Hoi An");
    expect(html).toContain("Yêu cầu Đặt bàn");
    expect(html).toContain("Thông tin liên hệ của bạn");
    expect(html).toContain("Họ và tên người đặt");
    expect(html).toContain("Số điện thoại liên hệ");
    expect(html).toContain("Thời gian đến dùng bữa");
    expect(html).toContain("Asia/Ho_Chi_Minh");
    expect(html).toContain("Người lớn (13+)");
    expect(html).toContain("Gửi yêu cầu đặt bàn");
    expect(html).toContain("Chưa trừ tiền và chưa tính là giữ bàn tự động");
  });

  it("renders PartnerBusinessCard with direct 'Chat với khách' button linking to chat", () => {
    const mockRestaurant: BusinessDetailDto = {
      id: "rest-123",
      kind: "RESTAURANT",
      ownerUserId: "owner-1",
      displayName: "Lantern Kitchen Hoi An",
      draftProfile: {},
      draftSchemaVersion: 1,
      approvalValidity: "VALID",
      operationState: "ACTIVE",
      publicationState: "PUBLISHED",
      acceptingNew: true,
      requiresReverification: false,
      suspensionVersion: 0,
      version: 1,
      capabilities: ["RESTAURANT_LISTING", "RESTAURANT_MENU"],
      myRole: "OWNER",
      publicEligible: true,
      newIntakeEligible: true,
      createdAt: "2026-11-01T00:00:00Z",
      updatedAt: "2026-11-01T00:00:00Z",
    };

    const html = renderToStaticMarkup(
      <I18nProvider initialLocale="vi">
        <PartnerBusinessCard business={mockRestaurant} />
      </I18nProvider>
    );

    expect(html).toContain("Lantern Kitchen Hoi An");
    expect(html).toContain("Chat với khách");
    expect(html).toContain("/chat");
  });

  it("correctly identifies expired restaurant reservations without waiting for manual rejection", () => {
    const pastRequested: RestaurantReservationDto = {
      id: "res-past",
      businessId: "rest-123",
      businessName: "Lantern Kitchen",
      customerId: "cust-1",
      customerName: "Tran Van Tri",
      startAt: "2020-01-01T19:00:00Z",
      timeZone: "Asia/Ho_Chi_Minh",
      adults: 2,
      children: 0,
      state: "REQUESTED",
      version: 1,
      createdAt: "2020-01-01T10:00:00Z",
      updatedAt: "2020-01-01T10:00:00Z",
    };

    const futureRequested: RestaurantReservationDto = {
      id: "res-future",
      businessId: "rest-123",
      businessName: "Lantern Kitchen",
      customerId: "cust-2",
      customerName: "Tran Van Tri",
      startAt: "2099-01-01T19:00:00Z",
      timeZone: "Asia/Ho_Chi_Minh",
      adults: 2,
      children: 0,
      state: "REQUESTED",
      version: 1,
      createdAt: "2099-01-01T10:00:00Z",
      updatedAt: "2099-01-01T10:00:00Z",
    };

    const confirmedPast: RestaurantReservationDto = {
      ...pastRequested,
      id: "res-confirmed",
      state: "CONFIRMED",
    };

    // Past requested must be immediately expired
    expect(isReservationExpired(pastRequested)).toBe(true);
    // Future requested is active
    expect(isReservationExpired(futureRequested)).toBe(false);
    // Already confirmed reservation is not treated as expired pending
    expect(isReservationExpired(confirmedPast)).toBe(false);
  });

  it("renders featured menu preview, pre-fills trip date/time/partySize, and shows live availability slot chips", async () => {
    mockApiClient.mockResolvedValue({
      success: true,
      data: {
        businessId: "rest-123",
        date: "2099-12-10",
        timeZone: "Asia/Ho_Chi_Minh",
        partySize: 4,
        slots: [
          {
            startsAt: "2099-12-10T11:30:00Z",
            endsAt: "2099-12-10T13:00:00Z",
            available: true,
          },
          {
            startsAt: "2099-12-10T12:00:00Z",
            endsAt: "2099-12-10T13:30:00Z",
            available: false,
          },
        ],
      },
    });

    const container = document.createElement("div");
    const root = createRoot(container);

    await act(async () => {
      root.render(
        <I18nProvider initialLocale="vi">
          <RestaurantReservationDialog
            businessId="rest-123"
            restaurantName="Bếp Biển Mỹ Khê"
            open={true}
            onOpenChange={() => {}}
            defaultDate="2099-12-10"
            defaultTime="19:00"
            defaultPartySize={4}
            cuisineTags={["Hải sản", "Bữa tối"]}
            openingHours="10:00 - 22:30"
            menu={[
              {
                id: "m-1",
                name: "Gỏi cá trích",
                price: 145000,
                imageUrl: "https://res.cloudinary.com/demo/goi-ca.jpg",
                available: true,
                displayOrder: 1,
              },
            ]}
          />
        </I18nProvider>,
      );
      await Promise.resolve();
      await new Promise((r) => setTimeout(r, 0));
    });

    const menuPreview = container.querySelector(
      '[data-testid="restaurant-dialog-menu-preview"]',
    );
    expect(menuPreview).not.toBeNull();
    expect(menuPreview?.textContent).toContain("Gỏi cá trích");
    expect(menuPreview?.innerHTML).toContain("goi-ca.jpg");

    const dateTimeInput = container.querySelector(
      'input[type="datetime-local"]',
    ) as HTMLInputElement | null;
    expect(dateTimeInput?.value).toBe("2099-12-10T19:00");

    const adultsInput = container.querySelector(
      'input[type="number"]',
    ) as HTMLInputElement | null;
    expect(adultsInput?.value).toBe("4");

    // Live available slot bar renders only available slots
    const slotsBox = container.querySelector(
      '[data-testid="restaurant-availability-slots"]',
    );
    expect(slotsBox).not.toBeNull();
    const chips = slotsBox?.querySelectorAll("button") ?? [];
    expect(chips.length).toBe(1);

    await act(async () => {
      root.unmount();
    });
  });
});
