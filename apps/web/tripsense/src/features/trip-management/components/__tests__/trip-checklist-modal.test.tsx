import * as React from "react";
import { describe, expect, it, vi, beforeEach } from "vitest";
import { renderToStaticMarkup } from "react-dom/server";
import { I18nProvider } from "@/i18n";
import { TripChecklistModal } from "../trip-checklist-modal";
import { TripReminderModal } from "../trip-reminder-modal";
import { TripSafetyGuideModal } from "../trip-safety-guide-modal";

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
    <div className={className}>{children}</div>
  ),
}));

describe("Trip utility modals (i18n & local-device transparency)", () => {
  beforeEach(() => {
    vi.clearAllMocks();
  });

  it("renders TripChecklistModal in Vietnamese with presets and local-device notice", () => {
    const html = renderToStaticMarkup(
      <I18nProvider initialLocale="vi">
        <TripChecklistModal
          open={true}
          onOpenChange={() => {}}
          tripId="trip-123"
          tripName="Chuyến đi Đà Lạt"
        />
      </I18nProvider>,
    );

    expect(html).toContain("Danh sách chuẩn bị hành lý");
    expect(html).toContain("Chuyến đi Đà Lạt");
    expect(html).toContain("Hộ chiếu / CCCD / Giấy tờ tùy thân");
    expect(html).toContain("Mẫu gợi ý");
    expect(html).toContain("Thêm đồ cần mang hoặc việc cần làm...");
    expect(html).toContain("Lưu trên thiết bị này");
  });

  it("renders TripChecklistModal in English with zero Vietnamese copy leakage", () => {
    const html = renderToStaticMarkup(
      <I18nProvider initialLocale="en">
        <TripChecklistModal
          open={true}
          onOpenChange={() => {}}
          tripId="trip-en-123"
          tripName="Da Lat Escape"
        />
      </I18nProvider>,
    );

    expect(html).toContain("Trip Packing &amp; To-Do List");
    expect(html).toContain("Passport / ID card / Travel documents");
    expect(html).toContain("Documents &amp; Tickets");
    expect(html).toContain("Saved on this device");
    expect(html).not.toContain("Hộ chiếu");
    expect(html).not.toContain("Giấy tờ &amp; Vé");
  });

  it("renders TripReminderModal and TripSafetyGuideModal fully localized in English", () => {
    const reminderHtml = renderToStaticMarkup(
      <I18nProvider initialLocale="en">
        <TripReminderModal
          open={true}
          onOpenChange={() => {}}
          tripId="trip-en-123"
          tripName="Da Lat Escape"
        />
      </I18nProvider>,
    );

    expect(reminderHtml).toContain("Trip Reminder Settings");
    expect(reminderHtml).toContain("Remind 1 day before departure");
    expect(reminderHtml).toContain("Saved on this device");
    expect(reminderHtml).not.toContain("Nhắc trước");

    const safetyHtml = renderToStaticMarkup(
      <I18nProvider initialLocale="en">
        <TripSafetyGuideModal
          open={true}
          onOpenChange={() => {}}
          destination="Da Nang"
        />
      </I18nProvider>,
    );

    expect(safetyHtml).toContain("Safety Guide &amp; Emergency Numbers");
    expect(safetyHtml).toContain("Police Emergency");
    expect(safetyHtml).toContain("Da Nang Tourist Support Center (24/7)");
    expect(safetyHtml).toContain("Protect personal belongings");
    expect(safetyHtml).not.toContain("Cảnh sát phản ứng nhanh");
  });
});
