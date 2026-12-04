import { describe, expect, it } from "vitest";
import {
  getDisplayInitials,
  resolveFirstName,
  resolveUserDisplayName,
} from "./user-display";

describe("user-display helpers", () => {
  it("prefers profile displayName over auth name", () => {
    expect(
      resolveUserDisplayName(
        { displayName: "Lê Bảo", name: "Le Bao Auth" },
        "Khách"
      )
    ).toBe("Lê Bảo");
  });

  it("falls back to auth name when profile displayName is absent", () => {
    expect(
      resolveUserDisplayName({ displayName: "  ", name: "Nguyen An" }, "Guest")
    ).toBe("Nguyen An");
  });

  it("never exposes email-like strings or UUIDs as display name", () => {
    expect(
      resolveUserDisplayName(
        { displayName: "lebao@gmail.com", name: "user@example.com" },
        "Traveler"
      )
    ).toBe("Traveler");

    expect(
      resolveUserDisplayName(
        { name: "123e4567-e89b-12d3-a456-426614174000" },
        "Traveler"
      )
    ).toBe("Traveler");
  });

  it("resolves first name from multi-word names and falls back cleanly", () => {
    expect(resolveFirstName({ displayName: "Nguyễn Lê Bảo" }, "bạn")).toBe("Bảo");
    expect(resolveFirstName({ name: "user@gmail.com" }, "traveler")).toBe(
      "traveler"
    );
  });

  it("computes initials from resolved display names and defaults to TS", () => {
    expect(getDisplayInitials({ displayName: "Nguyễn Lê Bảo" })).toBe("NB");
    expect(getDisplayInitials({ name: "Bảo" })).toBe("BẢ");
    expect(getDisplayInitials({ name: "user@gmail.com" }, "TS")).toBe("TS");
    expect(getDisplayInitials(null, "U")).toBe("U");
  });
});
