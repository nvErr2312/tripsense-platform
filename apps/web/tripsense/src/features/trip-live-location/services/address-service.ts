import { apiClient } from "@/services/api-client";
import type { ApiResponse } from "@/features/trip-management/types";
import type { AddressSuggestion, ResolvedAddress } from "../types";

const base = "/api/places/address";

export interface NearPoint {
  lat: number;
  lng: number;
}

/**
 * Address search for placing the meeting flag (place-service, MapVina behind it). Both calls need
 * a signed-in user; the key never reaches the browser.
 */
export const addressService = {
  async suggest(query: string, near: NearPoint | null): Promise<AddressSuggestion[]> {
    const params = new URLSearchParams({ q: query });
    if (near) {
      params.set("lat", String(near.lat));
      params.set("lng", String(near.lng));
    }
    const response = await apiClient<ApiResponse<AddressSuggestion[]>>(
      `${base}/suggestions?${params.toString()}`,
    );
    return Array.isArray(response.data) ? response.data : [];
  },

  async resolve(placeId: string): Promise<ResolvedAddress> {
    const params = new URLSearchParams({ placeId });
    const response = await apiClient<ApiResponse<ResolvedAddress>>(
      `${base}/resolve?${params.toString()}`,
    );
    return response.data;
  },
};
