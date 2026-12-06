import * as React from "react";
import { describe, expect, it, vi } from "vitest";
import { renderToStaticMarkup } from "react-dom/server";
import { UserMenu } from "../user-menu";

const mockUseUserProfile = vi.fn();

vi.mock("@/i18n", () => ({
  useTranslation: () => ({
    locale: "vi",
    t: (key: string) =>
      key === "common.guestUser" ? "Khách" : key,
  }),
}));

vi.mock("@/features/auth", () => ({
  UserRole: { USER: "USER", ADMIN: "ADMIN", PARTNER: "PARTNER" },
  LogoutModal: () => null,
  isUserAdmin: () => false,
  isUserPartner: () => false,
  useAuth: () => ({
    user: {
      id: "user-1",
      email: "baoltde180379@gmail.com",
      name: "Auth Full Name",
      avatar: "",
      role: "USER",
    },
  }),
}));

vi.mock("@/features/profile", () => ({
  useUserProfile: (...args: unknown[]) => mockUseUserProfile(...args),
}));

vi.mock("@/components/ui/dropdown-menu", () => ({
  DropdownMenu: ({ children }: { children: React.ReactNode }) => <div>{children}</div>,
  DropdownMenuTrigger: ({ children }: { children: React.ReactNode }) => <div>{children}</div>,
  DropdownMenuContent: ({ children }: { children: React.ReactNode }) => <div>{children}</div>,
  DropdownMenuGroup: ({ children }: { children: React.ReactNode }) => <div>{children}</div>,
  DropdownMenuItem: ({ children }: { children: React.ReactNode }) => <div>{children}</div>,
  DropdownMenuLabel: ({ children }: { children: React.ReactNode }) => <div>{children}</div>,
  DropdownMenuSeparator: () => <hr />,
}));

vi.mock("@/components/ui/avatar", () => ({
  Avatar: ({ children }: { children: React.ReactNode }) => <div>{children}</div>,
  AvatarImage: ({ alt }: { alt?: string }) => <span data-alt={alt} />,
  AvatarFallback: ({ children }: { children: React.ReactNode }) => <span>{children}</span>,
}));

describe("UserMenu display name resolution", () => {
  it("renders userProfile.displayName rather than Gmail local-part", () => {
    mockUseUserProfile.mockReturnValue({
      data: {
        userId: "user-1",
        email: "baoltde180379@gmail.com",
        displayName: "Lê Bảo",
      },
    });

    const html = renderToStaticMarkup(<UserMenu />);
    expect(html).toContain("Lê Bảo");
    expect(html).toContain("LB");
    expect(html).not.toContain(">baoltde180379<");
  });

  it("falls back to localized guestUser instead of email prefix when no display name exists", () => {
    mockUseUserProfile.mockReturnValue({
      data: {
        userId: "user-1",
        email: "baoltde180379@gmail.com",
        displayName: "  ",
      },
    });

    const html = renderToStaticMarkup(
      <UserMenu
        user={{
          name: "",
          email: "baoltde180379@gmail.com",
        }}
      />,
    );

    expect(html).toContain("Khách");
    expect(html).not.toContain(">baoltde180379<");
  });
});
