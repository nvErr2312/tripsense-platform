import * as React from "react";
import { describe, expect, it, vi } from "vitest";
import { renderToStaticMarkup } from "react-dom/server";
import { TripMembersDialog } from "../trip-members-dialog";

vi.mock("next/navigation", () => ({
  useRouter: () => ({ push: vi.fn(), refresh: vi.fn() }),
}));

vi.mock("@/i18n", () => ({
  useTranslation: () => ({
    locale: "vi",
    t: (key: string) =>
      key === "trip.memberFallback" ? "Thành viên" : key,
  }),
}));

vi.mock("@/components/ui/dialog", () => ({
  Dialog: ({ children, open }: { children: React.ReactNode; open?: boolean }) =>
    open ? <div>{children}</div> : null,
  DialogContent: ({ children }: { children: React.ReactNode }) => <div>{children}</div>,
  DialogHeader: ({ children }: { children: React.ReactNode }) => <div>{children}</div>,
  DialogTitle: ({ children }: { children: React.ReactNode }) => <h2>{children}</h2>,
  DialogDescription: ({ children }: { children: React.ReactNode }) => <p>{children}</p>,
}));

vi.mock("@/components/ui/tabs", () => ({
  Tabs: ({ children }: { children: React.ReactNode }) => <div>{children}</div>,
  TabsList: ({ children }: { children: React.ReactNode }) => <div>{children}</div>,
  TabsTrigger: ({ children }: { children: React.ReactNode }) => <button>{children}</button>,
  TabsContent: ({ children }: { children: React.ReactNode }) => <div>{children}</div>,
}));

vi.mock("../../hooks/use-trip-collaboration", () => ({
  useTripCollaboration: () => ({
    members: [
      {
        id: "mem-1",
        tripId: "trip-1",
        userId: "123e4567-e89b-12d3-a456-426614174000",
        displayName: "Nguyễn Bảo",
        email: "secret-owner@gmail.com",
        avatarUrl: "",
        role: "OWNER",
        status: "ACTIVE",
        joinedAt: "2026-12-01T00:00:00Z",
      },
      {
        id: "mem-2",
        tripId: "trip-1",
        userId: "999e4567-e89b-12d3-a456-426614174999",
        displayName: null,
        email: "secret-member@gmail.com",
        avatarUrl: "",
        role: "EDITOR",
        status: "ACTIVE",
        joinedAt: "2026-12-01T00:00:00Z",
      },
    ],
    pendingInvitations: [],
    currentUserRole: "OWNER",
    isOwner: true,
    canInvite: true,
    inviteMember: vi.fn(),
    isInviting: false,
    removeMember: vi.fn(),
    isRemovingMember: false,
    leaveTrip: vi.fn(),
    isLeavingTrip: false,
  }),
}));

describe("TripMembersDialog member display privacy", () => {
  it("renders displayName and safe fallback without leaking member email or UUID", () => {
    const html = renderToStaticMarkup(
      <TripMembersDialog
        open={true}
        onOpenChange={vi.fn()}
        tripId="trip-1"
        tripName="Chuyến đi Đà Nẵng"
      />,
    );

    expect(html).toContain("Nguyễn Bảo");
    expect(html).toContain("Thành viên");
    expect(html).not.toContain("secret-owner@gmail.com");
    expect(html).not.toContain("secret-member@gmail.com");
    expect(html).not.toContain("999e4567");
    expect(html).not.toContain("User (");
  });
});
