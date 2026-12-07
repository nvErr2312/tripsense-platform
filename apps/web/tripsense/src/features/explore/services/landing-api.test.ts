import { afterEach, describe, expect, it, vi } from "vitest";
import type { Place } from "@/features/places";
import {
  fetchLandingCommunityPosts,
  fetchLandingHotPlaces,
  getLandingPlacePhotoUrl,
  rankHotPlaces,
} from "./landing-api";

afterEach(() => {
  vi.unstubAllGlobals();
});

function makePlace(id: string, overrides: Partial<Place> = {}): Place {
  return {
    id,
    name: `Place ${id}`,
    categories: ["tourist_attraction"],
    primaryType: "tourist_attraction",
    photos: [],
    rating: 4.6,
    userRatingCount: 120,
    ...overrides,
  };
}

describe("landing-api", () => {
  it("extracts verified Cloudinary media URLs and rejects unapproved hosts", () => {
    const approved = makePlace("p1", {
      media: {
        state: "READY",
        primary: {
          assetId: "a1",
          url: "https://res.cloudinary.com/demo/image/upload/v1/danang.jpg",
          alt: "Da Nang",
          attribution: [],
        },
        gallery: [],
      },
    });
    const unapproved = makePlace("p2", {
      media: {
        state: "READY",
        primary: {
          assetId: "a2",
          url: "https://evil.example.com/photo.jpg",
          alt: "Bad host",
          attribution: [],
        },
        gallery: [],
      },
    });

    expect(getLandingPlacePhotoUrl(approved)).toBe(
      "https://res.cloudinary.com/demo/image/upload/v1/danang.jpg",
    );
    expect(getLandingPlacePhotoUrl(unapproved)).toBeNull();
  });

  it("ranks hot places prioritizing verified photos, rating, and review count", () => {
    const lowReviews = makePlace("low", {
      rating: 4.9,
      userRatingCount: 5,
      photos: ["https://res.cloudinary.com/demo/image/upload/v1/low.jpg"],
    });
    const hotWithPhoto = makePlace("hot", {
      rating: 4.8,
      userRatingCount: 2500,
      photos: ["https://res.cloudinary.com/demo/image/upload/v1/hot.jpg"],
    });
    const noPhoto = makePlace("nophoto", {
      rating: 5.0,
      userRatingCount: 5000,
      photos: [],
    });

    const ranked = rankHotPlaces([
      {
        category: "ATTRACTION",
        status: "READY",
        places: [noPhoto, lowReviews, hotWithPhoto],
      },
    ]);

    expect(ranked.map((p) => p.id)).toEqual(["hot", "low", "nophoto"]);
  });

  it("fetches local catalog places in one primary call when >= 6 places exist and skips auth headers", async () => {
    const places = ["1", "2", "3", "4", "5", "6"].map((id) => makePlace(id));
    const fetchMock = vi.fn().mockResolvedValue(
      new Response(
        JSON.stringify({
          success: true,
          data: {
            groups: [{ category: "ATTRACTION", status: "READY", places }],
          },
        }),
        { status: 200, headers: { "Content-Type": "application/json" } },
      ),
    );
    vi.stubGlobal("fetch", fetchMock);

    const result = await fetchLandingHotPlaces();

    expect(fetchMock).toHaveBeenCalledTimes(1);
    const [url, init] = fetchMock.mock.calls[0] as [string, RequestInit];
    expect(url).toBe("/api/places/recommendations/categories");
    expect(
      (init.headers as Record<string, string>)?.Authorization,
    ).toBeUndefined();
    const parsedBody = JSON.parse(String(init.body));
    expect(parsedBody.allowExternalRefresh).toBe(false);
    expect(parsedBody.mediaReadyOnly).toBe(false);
    expect(result.places).toHaveLength(6);
  });

  it("prefers Da Nang places when at least 6 Da Nang records exist", () => {
    const daNang = ["1", "2", "3", "4", "5", "6"].map((id) =>
      makePlace(`dn-${id}`, {
        city: "Đà Nẵng",
        photos: [`https://res.cloudinary.com/demo/image/upload/v1/${id}.jpg`],
      }),
    );
    const hue = makePlace("hue-1", {
      city: "Huế",
      rating: 5.0,
      userRatingCount: 99999,
      photos: ["https://res.cloudinary.com/demo/image/upload/v1/hue.jpg"],
    });

    const ranked = rankHotPlaces([
      { category: "ATTRACTION", status: "READY", places: [hue, ...daNang] },
    ]);

    expect(ranked).toHaveLength(6);
    expect(ranked.every((p) => p.city === "Đà Nẵng")).toBe(true);
  });

  it("filters only PUBLIC community posts without auth headers", async () => {
    const fetchMock = vi.fn().mockResolvedValue(
      new Response(
        JSON.stringify({
          success: true,
          data: {
            items: [
              {
                id: "post-1",
                type: "TRIP_SHARE",
                author: { id: "u1", name: "Minh Anh" },
                content: "Lịch trình Đà Nẵng 3 ngày",
                visibility: "PUBLIC",
                likeCount: 12,
                commentCount: 2,
                createdAt: "2026-11-01T00:00:00Z",
              },
              {
                id: "post-2",
                type: "STANDARD",
                author: { id: "u2", name: "Private User" },
                content: "Private",
                visibility: "PRIVATE",
                likeCount: 0,
                commentCount: 0,
                createdAt: "2026-11-01T00:00:00Z",
              },
            ],
          },
        }),
        { status: 200, headers: { "Content-Type": "application/json" } },
      ),
    );
    vi.stubGlobal("fetch", fetchMock);

    const posts = await fetchLandingCommunityPosts(6);
    expect(posts).toHaveLength(1);
    expect(posts[0].id).toBe("post-1");
  });
});

