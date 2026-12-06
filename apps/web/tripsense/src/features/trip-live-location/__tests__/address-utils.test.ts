import { beforeEach, describe, expect, it, vi } from "vitest";
import {
  MAX_FLAG_LABEL,
  cleanAddressQuery,
  flagLabelFrom,
  isSearchable,
  nearKey,
} from "../utils/address";

const apiClient = vi.fn();
vi.mock("@/services/api-client", () => ({ apiClient: (...args: unknown[]) => apiClient(...args) }));

import { addressService } from "../services/address-service";

describe("address helpers", () => {
  it("cleans control characters and squeezes spaces", () => {
    expect(cleanAddressQuery("  54\t Nguyễn   Lương\nBằng ")).toBe("54 Nguyễn Lương Bằng");
    expect(cleanAddressQuery("   ")).toBe("");
  });

  it("needs three characters that are not spaces", () => {
    expect(isSearchable("")).toBe(false);
    expect(isSearchable("ab")).toBe(false);
    expect(isSearchable("  a   b  ")).toBe(false);
    expect(isSearchable("abc")).toBe(true);
    expect(isSearchable("54 a")).toBe(true);
    expect(isSearchable("x".repeat(121))).toBe(false);
  });

  it("names the flag after the address, cut to the length the server allows", () => {
    expect(flagLabelFrom("  54 Đường Nguyễn Lương Bằng ")).toBe("54 Đường Nguyễn Lương Bằng");
    const long = flagLabelFrom("Địa chỉ rất dài ".repeat(10));
    expect(long.length).toBeLessThanOrEqual(MAX_FLAG_LABEL);
    expect(long.endsWith(" ")).toBe(false);
  });

  it("rounds the point so nearby positions share a search", () => {
    expect(nearKey(null)).toBe("-");
    expect(nearKey({ lat: 16.0678, lng: 108.2208 })).toBe(nearKey({ lat: 16.0651, lng: 108.2249 }));
    expect(nearKey({ lat: 16.0678, lng: 108.2208 })).not.toBe(nearKey({ lat: 16.2, lng: 108.2 }));
  });
});

describe("addressService", () => {
  beforeEach(() => apiClient.mockReset());

  it("asks for suggestions with the text encoded and the point when given", async () => {
    apiClient.mockResolvedValue({ success: true, data: [{ placeId: "1:a", title: "T", address: "A" }] });
    const result = await addressService.suggest("54 Nguyễn Lương Bằng", { lat: 16.07, lng: 108.22 });
    expect(result).toEqual([{ placeId: "1:a", title: "T", address: "A" }]);
    const url = apiClient.mock.calls[0][0] as string;
    expect(url.startsWith("/api/places/address/suggestions?")).toBe(true);
    expect(url).toContain("q=54+Nguy%E1%BB%85n+L%C6%B0%C6%A1ng+B%E1%BA%B1ng");
    expect(url).toContain("lat=16.07");
    expect(url).toContain("lng=108.22");
  });

  it("leaves the point out when there is none, and tolerates an odd answer", async () => {
    apiClient.mockResolvedValue({ success: true, data: null });
    await expect(addressService.suggest("chợ hàn", null)).resolves.toEqual([]);
    expect(apiClient.mock.calls[0][0]).not.toContain("lat=");
  });

  it("resolves a suggestion to coordinates, encoding the id", async () => {
    apiClient.mockResolvedValue({
      success: true,
      data: { placeId: "1:address:x y", title: "T", address: "A", lat: 16.07, lng: 108.15 },
    });
    const result = await addressService.resolve("1:address:x y");
    expect(result.lat).toBe(16.07);
    expect(apiClient.mock.calls[0][0]).toBe("/api/places/address/resolve?placeId=1%3Aaddress%3Ax+y");
  });
});
