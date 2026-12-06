import test from "node:test";
import assert from "node:assert/strict";
import {
  getSearchPartnerStaysAndRentalsTool,
  matchesPartnerDestination,
} from "./search-partner-services.js";

test("matchesPartnerDestination matches Vietnamese diacritics and rejects other cities", () => {
  assert.equal(matchesPartnerDestination("Đà Nẵng", "Da Nang", "My Khe", "M Hotel"), true);
  assert.equal(matchesPartnerDestination("Sapa", "Đà Nẵng", "Mỹ Khê", "M Hotel"), false);
});

test("searchPartnerStaysAndRentals filters strictly by destination, inventory, budget, and vehicle category", async () => {
  const mockFetch = (async (input: string | URL) => {
    const url = String(input);
    if (url.includes("/api/public/hotels")) {
      return new Response(
        JSON.stringify({
          success: true,
          data: [
            {
              id: "h-1",
              ownerUserId: "u-1",
              displayName: "M Hotel Da Nang",
              destination: "Da Nang",
              address: "My Khe",
              placeId: "place-m-hotel",
              verifiedPartner: true,
              acceptingNew: true,
              hasDirectInventory: true,
              minPricePerNight: 1100000,
            },
            {
              id: "h-expensive",
              ownerUserId: "u-2",
              displayName: "Luxury Villa Da Nang",
              destination: "Da Nang",
              address: "Son Tra",
              verifiedPartner: true,
              acceptingNew: true,
              hasDirectInventory: true,
              minPricePerNight: 4500000,
            },
            {
              id: "h-paused",
              ownerUserId: "u-3",
              displayName: "Paused Da Nang Hotel",
              destination: "Da Nang",
              address: "Hai Chau",
              verifiedPartner: true,
              acceptingNew: false,
              hasDirectInventory: true,
              minPricePerNight: 800000,
            },
            {
              id: "h-hanoi",
              ownerUserId: "u-4",
              displayName: "Hanoi Central",
              destination: "Hà Nội",
              address: "Hoàn Kiếm",
              verifiedPartner: true,
              acceptingNew: true,
              hasDirectInventory: true,
              minPricePerNight: 900000,
            },
          ],
        }),
        { status: 200, headers: { "Content-Type": "application/json" } }
      );
    }
    if (url.includes("/api/public/rentals")) {
      return new Response(
        JSON.stringify({
          success: true,
          data: [
            {
              id: "r-1",
              ownerUserId: "u-5",
              displayName: "Da Nang Scooter Fleet",
              destination: "Đà Nẵng",
              address: "Hải Châu",
              verifiedPartner: true,
              acceptingNew: true,
              hasDirectInventory: true,
              minPricePerDay: 130000,
              items: [
                {
                  id: "ri-zero",
                  businessId: "r-1",
                  name: "Sold Out Scooter",
                  category: "MOTORBIKE_SCOOTER",
                  pricePerDay: 100000,
                  totalInventory: 0,
                  deliveryAvailable: true,
                  active: true,
                },
                {
                  id: "ri-lead",
                  businessId: "r-1",
                  name: "Honda Lead",
                  category: "MOTORBIKE_SCOOTER",
                  pricePerDay: 130000,
                  totalInventory: 4,
                  deliveryAvailable: true,
                  active: true,
                },
                {
                  id: "ri-car",
                  businessId: "r-1",
                  name: "Toyota Vios",
                  category: "CAR_4_SEATS",
                  pricePerDay: 750000,
                  totalInventory: 2,
                  deliveryAvailable: false,
                  active: true,
                },
              ],
            },
          ],
        }),
        { status: 200, headers: { "Content-Type": "application/json" } }
      );
    }
    if (url.includes("/api/places/batch-snapshots")) {
      return new Response(
        JSON.stringify({
          data: {
            "place-m-hotel": {
              primaryPhoto: { url: "https://res.cloudinary.com/demo/m-hotel.jpg" },
            },
          },
        }),
        { status: 200, headers: { "Content-Type": "application/json" } }
      );
    }
    return new Response("Not Found", { status: 404 });
  }) as typeof fetch;

  const toolDef = getSearchPartnerStaysAndRentalsTool({
    destinationHint: () => "Đà Nẵng",
    whenHint: () => ({ startDate: "2026-12-10", endDate: "2026-12-12" }),
    fetchImpl: mockFetch,
  });

  const out = await (toolDef as any).execute({
    destination: "Đà Nẵng",
    kind: "BOTH",
    maxPricePerUnit: 1500000,
    vehicleCategory: "MOTORBIKE",
  });

  assert.equal(out.nightsCount, 2);
  assert.equal(out.rentalDaysCount, 3);
  assert.equal(out.hotels.length, 1);
  assert.equal(out.hotels[0].hotel.id, "h-1");
  assert.equal(out.hotels[0].photoUrl, "https://res.cloudinary.com/demo/m-hotel.jpg");
  assert.equal(out.hotels[0].estimatedTripTotal, 2200000);

  assert.equal(out.rentals.length, 1);
  assert.equal(out.rentals[0].featuredItem.id, "ri-lead");
  assert.equal(out.rentals[0].estimatedTripTotal, 390000);
});

test("searchPartnerStaysAndRentals degrades gracefully when trip-service fails", async () => {
  const failingFetch = (async () => {
    throw new Error("ECONNREFUSED");
  }) as unknown as typeof fetch;

  const toolDef = getSearchPartnerStaysAndRentalsTool({ fetchImpl: failingFetch });
  const out = await (toolDef as any).execute({
    destination: "Sapa",
    kind: "BOTH",
  });

  assert.deepEqual(out.hotels, []);
  assert.deepEqual(out.rentals, []);
  assert.deepEqual(out.restaurants, []);
});

test("searchPartnerStaysAndRentals filters partner restaurants by destination, cuisineQuery, and prioritizes visual menu dishes", async () => {
  const mockFetch = (async (input: string | URL) => {
    const url = String(input);
    if (url.includes("/api/public/restaurants")) {
      return new Response(
        JSON.stringify({
          success: true,
          data: [
            {
              id: "rest-no-photo",
              ownerUserId: "u-10",
              displayName: "Quán Hải Sản Biển Xanh",
              destination: "Đà Nẵng",
              address: "Sơn Trà, Đà Nẵng",
              openingHours: "10:00 - 22:00",
              cuisineTags: ["Hải sản"],
              verifiedPartner: true,
              acceptingNew: true,
              menu: [
                {
                  id: "m-1",
                  name: "Nghêu hấp sả",
                  price: 90000,
                  available: true,
                  displayOrder: 1,
                },
              ],
            },
            {
              id: "rest-visual",
              ownerUserId: "u-11",
              displayName: "Bếp Biển Mỹ Khê",
              destination: "Da Nang",
              address: "Võ Nguyên Giáp, Đà Nẵng",
              openingHours: "11:00 - 23:00",
              cuisineTags: ["Hải sản", "Bữa tối gia đình"],
              verifiedPartner: true,
              acceptingNew: true,
              menu: [
                {
                  id: "m-2",
                  name: "Lẩu hải sản đặc biệt",
                  price: 320000,
                  imageUrl: "https://res.cloudinary.com/demo/lau-hai-san.jpg",
                  available: true,
                  displayOrder: 2,
                },
                {
                  id: "m-3",
                  name: "Gỏi cá trích",
                  price: 145000,
                  imageUrl: "https://res.cloudinary.com/demo/goi-ca.jpg",
                  available: true,
                  displayOrder: 1,
                },
                {
                  id: "m-sold-out",
                  name: "Tôm hùm (hết)",
                  price: 950000,
                  imageUrl: "https://res.cloudinary.com/demo/lobster.jpg",
                  available: false,
                  displayOrder: 0,
                },
              ],
            },
            {
              id: "rest-paused",
              ownerUserId: "u-12",
              displayName: "Hải Sản Tạm Nghỉ",
              destination: "Đà Nẵng",
              address: "Hải Châu, Đà Nẵng",
              cuisineTags: ["Hải sản"],
              verifiedPartner: true,
              acceptingNew: false,
              menu: [],
            },
            {
              id: "rest-hanoi",
              ownerUserId: "u-13",
              displayName: "Hải Sản Phố Cổ",
              destination: "Hà Nội",
              address: "Hoàn Kiếm, Hà Nội",
              cuisineTags: ["Hải sản"],
              verifiedPartner: true,
              acceptingNew: true,
              menu: [],
            },
            {
              id: "rest-vegan",
              ownerUserId: "u-14",
              displayName: "Chay An Lạc Đà Nẵng",
              destination: "Đà Nẵng",
              address: "Hải Châu, Đà Nẵng",
              cuisineTags: ["Chay"],
              verifiedPartner: true,
              acceptingNew: true,
              menu: [
                {
                  id: "m-veg",
                  name: "Lẩu nấm chay",
                  price: 180000,
                  available: true,
                  displayOrder: 1,
                },
              ],
            },
          ],
        }),
        { status: 200, headers: { "Content-Type": "application/json" } }
      );
    }
    return new Response("Not Found", { status: 404 });
  }) as typeof fetch;

  const toolDef = getSearchPartnerStaysAndRentalsTool({
    destinationHint: () => "Đà Nẵng",
    fetchImpl: mockFetch,
  });

  const out = await (toolDef as any).execute({
    destination: "Đà Nẵng",
    kind: "RESTAURANT",
    cuisineQuery: "hai san",
  });

  assert.equal(out.hotels.length, 0);
  assert.equal(out.rentals.length, 0);
  assert.equal(out.restaurants.length, 2);
  // Photo-rich restaurant ranks #1 ahead of no-photo restaurant
  assert.equal(out.restaurants[0].restaurant.id, "rest-visual");
  assert.equal(out.restaurants[0].featuredDishes.length, 2);
  assert.equal(out.restaurants[0].featuredDishes[0].name, "Gỏi cá trích");
  assert.equal(out.restaurants[0].minDishPrice, 145000);
  assert.equal(out.restaurants[0].maxDishPrice, 320000);
  // Excludes wrong city (rest-hanoi), paused (rest-paused), and non-matching cuisine (rest-vegan)
  assert.equal(out.restaurants[1].restaurant.id, "rest-no-photo");
});
