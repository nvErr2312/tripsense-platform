# Trip Partner Restaurants & Visual Dining Booking UX — Specification & Implementation Plan

`STATUS: DONE`

- **Human Approval**: Approved by user on 2026-12-06 (`"Approved"` — applying recommended defaults: Mức 1 zero-spam `•••` menu action on reference `MEAL` cards + light optional dining section at bottom of `TripBookingsPanel`).

- **Owner Services**: `services/trip-service` (strict `MEAL` item-to-partner matching + trip-scoped restaurant ranking with menu highlights), `services/ai-service` (conversational partner restaurant discovery)
- **Affected Components**: `services/trip-service`, `services/ai-service`, `apps/web/tripsense` (zero DB schema migrations; zero `services/api-gateway` changes — `/api/trips/**`, `/api/public/restaurants/**`, `/api/restaurants/**` are already routed in `GatewayRoutesConfig.java`)
- **Created Date**: 2026-12-06
- **Target PR Boundaries**:
  - **PR-1 (`services/trip-service`)**: Add nullable `placeId` to `PublicRestaurantListingDto`, implement strict `MEAL` item matching (`bookableRestaurantsByItemId`) + deterministic destination/menu-richness restaurant ranking (`restaurants`) inside `TripPartnerRecommendationService` (reusing `GET /api/trips/{tripId}/partner-recommendations` with zero extra HTTP round-trips) + unit tests
  - **PR-2 (`apps/web/tripsense` — Itinerary, Dialog Upgrade, Ideas & Bookings)**: Upgrade `RestaurantReservationDialog` (trip date/time/partySize auto-fill + live `/availability` 1-tap time slots + featured menu photo/price preview + `notifyBookingActivityChanged`), add inline `Đặt bàn` CTA on matched partner `MEAL` cards + non-spam discovery on `MindtripItineraryView`, add 3rd filter pill (`Nhà hàng`) with visual dish-strip cards to `TripIdeasPanel`, optional soft dining card on `TripBookingsPanel`, EN/VI i18n, GA4 funnel events & unit tests
  - **PR-3 (`services/ai-service` + `apps/web/tripsense` Chat UI)**: Extend `searchPartnerStaysAndRentals` tool to support `kind: "RESTAURANT"` / `"ALL"` + `cuisineQuery`, render visual dish-strip restaurant cards in `PartnerServiceCards` + unit tests

---

## 1. Goal, UX/Business Rationale & Requirements

### 1.1 Problem Statement & Why Dining Requires a Different UX from Stays & Rentals

Sau khi hoàn thiện **Khách sạn** và **Thuê xe** (`docs/features/trip-partner-stays-and-rentals-recommendations.md`), mảng **Quán ăn / Nhà hàng đối tác** có tâm lý sử dụng hoàn toàn khác:
- **Không thể xử lý như checklist bắt buộc**: Một chuyến đi 3 ngày có 6–9 điểm ăn uống (ăn sáng vỉa hè, cafe, ăn trưa, ăn tối). Gắn banner "xem quán thay thế" dưới mọi thẻ ăn uống hoặc gắn badge *"Chưa đặt bàn"* sẽ phá vỡ thẩm mỹ tối giản của lịch trình và tạo cảm giác bán hàng ép.
- **Lợi thế độc quyền của TripSense chưa được khai thác**: Backend `trip-service` đã có sẵn **Thực đơn thật (`menu`) kèm ảnh món (`imageUrl`) & giá từng món**, `cuisineTags`, `openingHours` và **API khung giờ còn bàn thật** (`GET /api/restaurants/{id}/availability?date=...&partySize=...`), nhưng:
  1. Thẻ `MEAL` trên Lịch trình chưa nhận diện được quán nào là nhà hàng đối tác thật để hiện nút **`Đặt bàn`**.
  2. `RestaurantReservationDialog` hiện mặc định cứng *"ngày mai 19:00, 2 người"*, không gợi ý khung giờ còn bàn thật từ `/availability`, không cho xem thực đơn trước khi đặt, và không phát `notifyBookingActivityChanged()` sau khi đặt xong.
  3. Tab `Ý tưởng` và `AI Chat` chưa hiển thị được thẻ nhà hàng đối tác trực quan bằng **ảnh món ăn + tầm giá minh bạch**.

### 1.2 User Flows & UI/UX Blueprint (Visual Menu + Zero-Spam)

#### Flow 1 — Trên **Lịch trình (`MindtripItineraryView`)**: Sạch tuyệt đối, Đúng ngữ cảnh
1. **Thẻ `MEAL` trùng đúng Nhà hàng đối tác** (khớp chặt bởi `bookableRestaurantsByItemId` từ backend):
   - Hiện nút **`Đặt bàn`** ngay góc phải thẻ (đồng bộ 100% với nút **`Đặt ngay`** của Khách sạn đối tác).
   - Bấm **`Đặt bàn`** mở `RestaurantReservationDialog` đã **điền sẵn**:
     - `defaultDate`: `day.date` (ngày của Day chứa bữa ăn đó, hoặc `trip.startDate`)
     - `defaultTime`: `item.startTime` (ví dụ `19:00` cho bữa tối, `12:00` cho bữa trưa)
     - `defaultPartySize`: `trip.travelerCount || 2`
     - `menu`, `cuisineTags`, `openingHours` từ `PublicRestaurantListingDto`.
2. **Thẻ `MEAL` tham khảo (không phải đối tác)** — **KHÔNG spam dưới quán ăn sáng / trưa / cafe**:
   - **Mức 1 *(Mặc định khuyến nghị — Tối giản nhất)***: Không thêm bất kỳ dòng banner nào trên thẻ `MEAL` tham khảo. Chỉ bổ sung 1 mục gọn trong menu **`•••`** của thẻ ăn uống: **`Tìm nhà hàng đặt bàn gần đây`** (chỉ hiện khi điểm đến có ≥ 1 nhà hàng đối tác mở bán). Bấm vào mở `PartnerRestaurantPickerDialog` để xem ảnh món + giá và **`Đổi vào bữa này`** hoặc **`Đặt bàn`**.
   - **Mức 2 *(Tùy chọn nếu người duyệt chọn ở Mục 8)***: Ngoài mục trong menu `•••`, hiện thêm tối đa **1 dòng mảnh duy nhất** dưới 1 thẻ bữa tối (`startTime >= 17:30`) đầu tiên chưa đặt bàn (hoặc khi nhóm `travelerCount >= 3`).

#### Flow 2 — Nâng cấp **`RestaurantReservationDialog`** (Xem Thực đơn + Chọn giờ còn bàn 1 chạm)
1. Khi mở dialog cho một nhà hàng đối tác:
   - Tự điền ngày (`defaultDate`), giờ (`defaultTime`) và số khách (`defaultPartySize`).
   - Gọi `GET /api/restaurants/{businessId}/availability?date={date}&partySize={adults+children}` (fail-safe):
     - Nếu đối tác có cấu hình khung giờ và trả về `slots` → hiển thị dải **chip khung giờ còn bàn 1 chạm** (`18:00`, `18:30`, `19:00`, `19:30`, ...; slot hết chỗ hiển thị mờ/disabled). Bấm chip tự cập nhật giờ đặt bàn ngay lập tức.
     - Nếu đối tác chưa cấu hình slot (mảng rỗng hoặc API lỗi) → giữ nguyên ô nhập ngày–giờ linh hoạt (graceful fallback, không bao giờ chặn khách đặt bàn).
   - Nếu `menu` có món (`available === true`) → hiển thị **khối Xem nhanh Thực đơn** gọn (tối đa 4 món nổi bật có ảnh `imageUrl` + tên món + giá VND, có nút mở rộng xem toàn bộ thực đơn) ngay phía trên form đặt bàn.
   - Đặt bàn thành công → gọi `notifyBookingActivityChanged()` và `onSuccess?.(reservation)` để tab **Đơn đặt** đồng bộ tức thì và bắn GA4 `trip_partner_booking_completed`.

#### Flow 3 — Tab **Ý tưởng (`TripIdeasPanel`)** & Tab **Đơn đặt (`TripBookingsPanel`)**
1. **Tab `Ý tưởng` (`TripIdeasPanel`)**:
   - Mở rộng dải lọc của khối **"Đặt trực tiếp tại [Điểm đến]"** từ 2 chip thành **3 chip**: **`Khách sạn`** · **`Nhà hàng`** · **`Thuê xe`** (chỉ hiện chip nào có ≥ 1 đối tác phù hợp).
   - Thẻ **Nhà hàng đối tác** thiết kế thiên về thị giác (*Visual Dish-Strip Card*):
     - Dải ngang 2–3 ảnh món ăn thật (`featuredDishes[].imageUrl`; nếu nhà hàng chưa up ảnh món thì fallback icon `Utensils` tinh tế).
     - Tên nhà hàng + badge `Đối tác TripSense` + `cuisineTags` (`Hải sản · Đặc sản`) + `openingHours` + tầm giá món (`Từ 65.000₫ – 240.000₫/món`).
     - 2 nút hành động: **`+ Thêm vào ngày`** (chọn nhanh Ngày 1 / 2 / 3 qua Popover — tạo item `type: "MEAL"`, gắn `placeId`/`placeRef`, tự bật nút `Đặt bàn` trên lịch trình!) và **`Xem menu & Đặt bàn`**.
2. **Tab `Đơn đặt` (`TripBookingsPanel`)**:
   - **KHÔNG** gắn nhãn `"Chưa đặt"` màu cảnh báo cho nhà hàng (giữ checklist bắt buộc riêng cho `Lưu trú` & `Thuê xe`).
   - Khi người dùng chưa có đơn đặt bàn nào và điểm đến có ≥ 1 nhà hàng đối tác → hiển thị 1 khối tùy chọn nhẹ nhàng ở cuối với badge trung tính `Tùy chọn`: *"🍽️ Giữ bàn trước tại [Điểm đến]"* (tối đa 2 nhà hàng kèm ảnh món + nút **`Đặt bàn`**). *(Có thể tắt hẳn ở tab Đơn đặt nếu người duyệt chọn chỉ đặt ở Ý tưởng & AI Chat — xem Mục 8.)*

#### Flow 4 — **AI Chat** (`searchPartnerStaysAndRentals` mở rộng + `PartnerServiceCards`)
1. Mở rộng `searchPartnerStaysAndRentals` trong `services/ai-service`:
   - `kind`: `"HOTEL" | "RENTAL" | "RESTAURANT" | "ALL"` (giữ tương thích ngược 100% với `"BOTH"` bằng cách map `"BOTH"` → Hotel + Rental như cũ).
   - Tham số tùy chọn `cuisineQuery?: string` (ví dụ `"hải sản"`, `"mì quảng"`, `"BBQ"`).
   - Khi user hỏi tìm quán ăn/nhà hàng đặt bàn được hoặc hỏi quán có sẵn menu giá rõ → tool gọi `GET ${config.tripServiceUrl}/api/public/restaurants?query=...`, lọc chặt đúng điểm đến + `acceptingNew === true`, lọc `cuisineQuery` nếu có, tính tầm giá từ `menu` thật, trả tối đa 4 nhà hàng.
   - System prompt giữ nguyên nguyên tắc trung thực: không ép nhồi nhà hàng đối tác vào lịch trình nếu lệch gu; không bịa món ăn hay giá món khi 0 kết quả.
2. Frontend `PartnerServiceCards` (`components/chat/partner-service-cards.tsx`):
   - Bổ sung carousel **Nhà hàng đối tác** có dải ảnh món thật, tag ẩm thực, tầm giá, nút **`+ Thêm vào lịch trình`** (khi có `activeTrip`) và nút **`Xem menu & Đặt bàn`** mở `RestaurantReservationDialog` điền sẵn ngày & số khách từ `tripPreferences`.

### 1.3 Scope Boundaries
- **In-Scope**:
  - Nhà hàng đối tác (`BusinessKind.RESTAURANT`) ở trạng thái `PUBLISHED` & `acceptingNew = true`.
  - Backend `services/trip-service`: `placeId` trên `PublicRestaurantListingDto`, strict `MEAL` matching (`bookableRestaurantsByItemId`) + deterministic restaurant ranking (`restaurants`) trả gộp trong `GET /api/trips/{tripId}/partner-recommendations`.
  - Frontend `apps/web/tripsense`: nâng cấp `RestaurantReservationDialog` (auto-fill + `/availability` chips + menu preview + `notifyBookingActivityChanged`), nút `Đặt bàn` & menu `•••` / picker dialog trên `MindtripItineraryView`, chip `Nhà hàng` trên `TripIdeasPanel`, mục tùy chọn nhẹ trên `TripBookingsPanel`, và carousel nhà hàng trong `PartnerServiceCards`.
  - AI Service `services/ai-service`: hỗ trợ `RESTAURANT` / `ALL` & `cuisineQuery` trong `searchPartnerStaysAndRentals` + prompt guardrails.
- **Out-of-Scope**:
  - Đặt trước món ăn (pre-order food / thanh toán cọc bàn ăn) — giữ nguyên luồng đặt bàn xác nhận hiện có của `RestaurantReservationController`.
  - Không thay đổi DB schema, không thêm Flyway migration, không thêm microservice hoặc Kafka topic mới.

### 1.4 Acceptance Criteria
- [ ] **AC-1 (Strict Matching on `MEAL` Cards)**: Chỉ thẻ `MEAL` (hoặc địa điểm ẩm thực) khớp chặt với nhà hàng đối tác `PUBLISHED && acceptingNew` mới hiện nút **`Đặt bàn`**; thẻ tham quan, khách sạn, và quán ăn ngoài hệ thống tuyệt đối không hiện nút `Đặt bàn` giả.
- [ ] **AC-2 (Zero-Spam Reference Meal Cards)**: Thẻ quán ăn sáng / ăn trưa / cafe tham khảo không có banner quảng cáo đè lên timeline; người dùng vẫn có thể tìm nhà hàng đặt bàn thay thế từ menu `•••` (và tùy chọn 1 dòng mảnh bữa tối nếu duyệt Mức 2).
- [ ] **AC-3 (Upgraded Reservation Dialog)**: Mở `RestaurantReservationDialog` từ lịch trình tự điền đúng ngày của Day, đúng giờ của item và đúng số người của trip; tải slot trống từ `/api/restaurants/{id}/availability` dạng chip bấm 1 chạm (fallback an toàn khi chưa có slot), hiển thị ảnh & giá thực đơn nổi bật, và cập nhật tab `Đơn đặt` ngay sau khi đặt thành công.
- [ ] **AC-4 (Visual Menu Cards in Ideas & AI Chat)**: Tab `Ý tưởng` hiển thị chip lọc `Nhà hàng` (cạnh `Khách sạn` và `Thuê xe`) với ảnh món ăn thật + tầm giá + `+ Thêm vào ngày` + `Xem menu & Đặt bàn`; AI Chat render carousel nhà hàng tương tự khi user hỏi.
- [ ] **AC-5 (Zero-Supply Graceful Silence)**: Nếu điểm đến không có nhà hàng đối tác phù hợp (0 kết quả), ẩn sạch nút/mục gợi ý nhà hàng ở mọi nơi và không trả nhà hàng từ thành phố khác.
- [ ] **AC-6 (Security & Quality)**: Giữ nguyên anti-IDOR `404` trên `/api/trips/{tripId}/partner-recommendations`, tôn trọng `publicContactConsent`, 100% i18n EN/VI (`npm run i18n:check` PASS), `tsc --noEmit` & ESLint sạch, tất cả unit test backend/AI/web PASS.

---

## 2. Architecture & Service Boundaries

### 2.1 Interaction Flow (Zero Extra HTTP Round-Trip on Trip Detail)
```text
[Next.js Web]
   ├── GET /api/trips/{tripId}/partner-recommendations  ──> [API Gateway] ──> [trip-service]
   │      Returns: hotels[], rentals[], restaurants[],                         (TripPartnerRecommendationService
   │               bookableRestaurantsByItemId{}                                + RestaurantService + ItineraryItemRepo)
   ├── GET /api/restaurants/{id}/availability?date&partySize ──> [Gateway] ──> [trip-service]
   │      (Already routed at GatewayRoutesConfig:336!)                         (RestaurantAvailabilityService)
   └── AI Chat ──> [ai-service: searchPartnerStaysAndRentals] ──(REST)──> [trip-service: /api/public/restaurants]
```

### 2.2 Architecture Guardrails Verification
- [x] Toàn bộ public traffic đi qua API Gateway (tái sử dụng 100% route sẵn có).
- [x] Không query chéo database giữa các service (`ai-service` chỉ gọi HTTP REST public của `trip-service`).
- [x] Không tạo cross-service JPA relationship, không thêm bảng DB hay migration.
- [x] Thuật toán khớp quán (`bookableRestaurantsByItemId`) và xếp hạng (`restaurants`) là **deterministic** và được unit-test trực tiếp trong `trip-service`.

---

## 3. API & Contract Extensions (100% Backward Compatible)

### 3.1 `PublicRestaurantListingDto` (Additive Field)
Thêm trường nullable `String placeId` (đọc từ `profileSnapshot.get("placeId")` trong `RestaurantService.getPublicRestaurant`, giống `PublicHotelListingDto` và `PublicRentalListingDto`):
```java
public record PublicRestaurantListingDto(
    UUID id,
    UUID ownerUserId,
    String displayName,
    String address,
    String destination,
    String openingHours,
    String placeId, // NEW (nullable)
    List<String> cuisineTags,
    List<RestaurantMenuItemDto> menu,
    String publicEmail,
    String publicPhone,
    boolean verifiedPartner,
    boolean acceptingNew,
    String badgeLabel
) {}
```

### 3.2 `GET /api/trips/{tripId}/partner-recommendations` (Additive Fields on Existing Response)
Mở rộng `TripPartnerRecommendationsResponse` thêm 2 trường mới (không breaking cho client hiện có):
```json
{
  "tripId": "uuid",
  "destination": "Đà Nẵng",
  "nightsCount": 2,
  "rentalDaysCount": 3,
  "hotels": [ "...existing..." ],
  "rentals": [ "...existing..." ],
  "restaurants": [
    {
      "restaurant": { "...PublicRestaurantListingDto..." },
      "featuredDishes": [ "...up to 3 available RestaurantMenuItemDto, photo dishes first..." ],
      "minDishPrice": 65000,
      "maxDishPrice": 240000,
      "matchScore": 90,
      "matchReasons": ["DESTINATION_MATCH", "HAS_VISUAL_MENU", "VERIFIED_PARTNER"]
    }
  ],
  "bookableRestaurantsByItemId": {
    "itinerary-item-uuid": { "...PublicRestaurantListingDto..." }
  }
}
```

#### Strict Matching Rule for `bookableRestaurantsByItemId`
Chỉ áp dụng cho `ItineraryItem` có `type == MEAL` (hoặc `type == PLACE` mang từ khóa ăn uống rõ ràng: `nha hang`, `quan an`, `hai san`, `bbq`, `buffet`, `bistro`, `restaurant`, `dining`):
1. **Exact `placeId` match**: `item.placeId` hoặc `item.placeRef` khớp chính xác `restaurant.placeId` (và `restaurant.acceptingNew == true`).
2. **Strict Normalized Name + Destination match** (fallback khi `placeId` null): tên quán sau khi bỏ dấu + bỏ stop-words (`nha hang`, `quan`, `restaurant`, `bistro`) khớp chính xác hoặc chứa trọn vẹn cụm tên ≥ 4 ký tự trong cùng thành phố (`matchesDestination`). Không khớp mờ lỏng lẻo để tránh gắn nhầm nút `Đặt bàn`.

#### Deterministic Ranking Rule for `restaurants` (0–100)
- **Hard Gate**: `acceptingNew == true` AND `matchesDestination(trip.destinationName, restaurant.destination, restaurant.address, restaurant.displayName)`.
- **Score**:
  - `+35` `DESTINATION_MATCH`
  - `+25` có thực đơn kèm ảnh món thật (`HAS_VISUAL_MENU`, ít nhất 1 món `available && imageUrl != null`) hoặc `+12` nếu có thực đơn chưa có ảnh (`HAS_MENU`)
  - `+20` có `cuisineTags` / `openingHours` rõ ràng
  - `+20` đối tác xác thực (`VERIFIED_PARTNER`)
- Tie-breaker: nhiều món có ảnh hơn → tên A–Z. Giới hạn mặc định `maxRestaurants = 4` (clamped `[1, 8]`).

### 3.3 Existing Availability Endpoint (Reused As-Is)
- `GET /api/restaurants/{id}/availability?date=YYYY-MM-DD&partySize=N` → `ApiResponse<RestaurantAvailabilityResponse>` (`slots: [{ startsAt, endsAt, available }]`).
- Thêm client helper `getRestaurantAvailability(businessId, date, partySize)` trong `apps/web/tripsense/src/features/partner/services/partner-api.ts`.

### 3.4 AI Service Tool Extension (`services/ai-service`)
- `searchPartnerStaysAndRentals`:
  - `kind`: `z.enum(["HOTEL", "RENTAL", "RESTAURANT", "BOTH", "ALL"]).default("BOTH")`
  - `cuisineQuery`: `z.string().optional()`
  - Output bổ sung `restaurants: Array<{ restaurant, featuredDishes, minDishPrice, maxDishPrice }>`.

---

## 4. Data Model & Migrations

- **Database Changes**: **KHÔNG CẦN** (0 bảng mới, 0 cột mới, 0 Flyway migration).
- Dữ liệu đọc hoàn toàn từ các bảng sẵn có của `trip-service`: `trips`, `trip_members`, `itinerary_items`, `partner_businesses`, `partner_applications`, `partner_subscriptions`, `restaurant_menu_items`, `restaurant_availability`, `restaurant_opening_intervals`.

---

## 5. Security & Trust Boundaries

| Risk Area | Mitigation Strategy |
| :--- | :--- |
| **Authentication & Anti-IDOR** | Gắn vào `GET /api/trips/{tripId}/partner-recommendations` đã có kiểm tra `ownerUserId == userId \|\| tripMemberRepository.existsByTripIdAndUserId(tripId, userId)` → `404` với người lạ hoặc trip đã archive. |
| **Partner Contact Privacy** | Chỉ trả `publicEmail`/`publicPhone` khi `publicContactConsent == true` (tái sử dụng `RestaurantService.getPublicRestaurant`). |
| **Edit Permission on Swap/Add** | Thao tác đổi quán trong lịch trình (`PATCH` có `version` & `expectedTripRevision`) và thêm vào ngày (`POST`) chỉ mở khi `canEdit === true`; backend tự xác thực vai trò `OWNER`/`EDITOR`. |
| **Availability Race Condition** | Slot chip từ `/availability` là tín hiệu tức thời; khi bấm xác nhận đặt bàn, `RestaurantReservationService` vẫn chạy kiểm tra sức chứa & transaction thật ở backend (kèm `Idempotency-Key` sẵn có trong `RestaurantReservationDialog`). |
| **Error Handling & Zero-Leak** | Lỗi tải `/availability` hoặc `partner-recommendations` fail silently / sanitize qua `getSafeErrorMessage`; không bao giờ chặn đặt bàn hoặc làm lỗi màn hình lịch trình. |

---

## 6. Devil's Advocate & Trade-offs

| Khía cạnh | Thách thức / Rủi ro | Giải pháp & Đánh đổi |
| :--- | :--- | :--- |
| **Nhà hàng đối tác chưa cấu hình giờ mở bàn (`/availability`)** | API trả `slots: []` khiến khách tưởng hết bàn và bỏ đi. | Phân biệt rõ: nếu `slots.length > 0` mới hiện chip chọn giờ 1 chạm (ưu tiên chọn slot gần nhất với `defaultTime`); nếu `slots.length === 0`, giữ nguyên ô chọn `datetime-local` tự do như hiện tại để không chặn đơn. |
| **Nhà hàng chưa upload ảnh món (`menu` rỗng hoặc thiếu `imageUrl`)** | Card mất lợi thế trực quan nếu chỉ là khung trống. | Thuật toán xếp hạng ưu tiên nhà hàng có ảnh món lên đầu (`+25` điểm); nếu chưa có ảnh món, hiển thị gọn thẻ `cuisineTags` + `openingHours` + icon `Utensils` lịch sự thay vì khoảng trắng thô. |
| **Tên quán ăn dễ trùng 1 phần (vd "Quán Cô Ba" vs "Quán Cô Ba Sài Gòn")** | Khớp nhầm nút `Đặt bàn` lên quán không phải đối tác. | `bookableRestaurantsByItemId` chỉ khớp khi trùng `placeId` HOẶC khớp tên chuẩn hóa (sau bỏ stop-words) + cùng thành phố. Nếu nghi ngờ, fail-closed (không bật nút `Đặt bàn`). |
| **Spam trên lịch trình nhiều bữa** | 6–9 bữa/trip sẽ rối nếu hiện gợi ý dưới mọi thẻ `MEAL`. | Giữ nguyên tắc Zero-Spam: chỉ bật nút `Đặt bàn` cho quán trùng đối tác; quán tham khảo ẩn gợi ý vào menu `•••` (hoặc tối đa 1 dòng bữa tối duy nhất nếu chọn Mức 2). |

---

## 7. Phased Implementation Tasks & Verification

### PR-1: Backend Restaurant Matching & Ranking (`services/trip-service`)
- [x] **Task 1.1**: Thêm trường nullable `String placeId` vào `PublicRestaurantListingDto` và populate từ `profileSnapshot` trong `RestaurantService`.
- [x] **Task 1.2**: Tạo `PartnerRestaurantRecommendationDto` và mở rộng `TripPartnerRecommendationsResponse` với `restaurants` + `bookableRestaurantsByItemId`.
- [x] **Task 1.3**: Mở rộng `TripPartnerRecommendationService` inject `RestaurantService` + `ItineraryItemRepository`: implement `rankRestaurants(...)` (strict destination + `acceptingNew` + visual menu scoring + top 3 `featuredDishes` + min/max price) và `matchBookableRestaurants(...)` (strict `placeId` / exact folded name + destination).
- [x] **Task 1.4**: Bổ sung unit tests trong `TripPartnerRecommendationServiceTest` (khớp quán `MEAL` đúng đối tác, không khớp nhầm quán tham khảo/hotel/thành phố khác, ưu tiên nhà hàng có ảnh món thật, 0 đối tác trả rỗng).

### PR-2: Frontend Dining UX & Dialog Upgrade (`apps/web/tripsense`)
- [x] **Task 2.1**: Cập nhật TypeScript types (`PublicRestaurantListingDto.placeId`, `PartnerRestaurantRecommendationDto`, `TripPartnerRecommendationsResponse`), thêm `getRestaurantAvailability` vào `partner-api.ts`, cập nhật `useTripPartnerRecommendations` trả thêm `restaurants` và `bookableRestaurantsByItemId`.
- [x] **Task 2.2**: Nâng cấp `RestaurantReservationDialog`: thêm optional props `defaultDate`, `defaultTime`, `defaultPartySize`, `menu`, `cuisineTags`, `openingHours`, `onSuccess`; tích hợp chip chọn giờ trống từ `getRestaurantAvailability` (fallback mượt); thêm phần xem nhanh thực đơn (ảnh món + giá); gọi `notifyBookingActivityChanged()` khi tạo đơn thành công.
- [x] **Task 2.3**: Tạo `PartnerRestaurantPickerDialog` (`features/trip-management/components/partner-recommendations/partner-restaurant-picker-dialog.tsx`) hiển thị thẻ nhà hàng kèm dải ảnh món, tag ẩm thực, tầm giá, nút `Đổi vào bữa này` / `Thêm vào ngày` và `Xem menu & Đặt bàn`.
- [x] **Task 2.4**: Tích hợp vào `MindtripItineraryView` (dùng chung `/trips/[tripId]` & `/ai-planner`):
  - Nút **`Đặt bàn`** trên thẻ `MEAL` trùng đối tác (`bookableRestaurantsByItemId[item.id]`).
  - Mục **`Tìm nhà hàng đặt bàn gần đây`** trong menu `•••` của thẻ `MEAL` tham khảo (**Mức 1 — không spam banner trên thẻ**).
  - Handler `onSwapRestaurantItem` / `onAddRestaurantToDay` trong `TripDetailScreen` và `TripDetailPanel`.
- [x] **Task 2.5**: Mở rộng `TripIdeasPanel` thêm chip lọc thứ 3 **`Nhà hàng`** với visual dish-strip cards; bổ sung mục gợi ý đặt bàn **`Tùy chọn`** nhẹ ở cuối `TripBookingsPanel` (tự ẩn khi đã có đơn đặt bàn); thêm i18n EN/VI, GA4 events (`vertical: "restaurant"`), và viết unit tests.

### PR-3: AI Chat Partner Restaurants (`services/ai-service` + `apps/web/tripsense`)
- [x] **Task 3.1**: Mở rộng `searchPartnerStaysAndRentals` hỗ trợ `kind: "RESTAURANT" | "ALL"` & `cuisineQuery`, gọi `/api/public/restaurants`, trích `featuredDishes` + tầm giá, cập nhật `prompts.ts` và `search-partner-services.test.ts`.
- [x] **Task 3.2**: Mở rộng `PartnerServiceCards` render carousel nhà hàng kèm dải ảnh món thật, nút `+ Thêm vào lịch trình` và `Xem menu & Đặt bàn`, cộng unit tests trong `partner-service-cards.test.tsx`.

### Verification Commands
```bash
# Backend (trip-service)
./mvnw test -pl services/trip-service -Dtest=TripPartnerRecommendationServiceTest,BookableTripStayServiceTest

# AI Service
cd services/ai-service && npm test

# Frontend (apps/web/tripsense)
cd apps/web/tripsense
npm run i18n:sort && npm run i18n:check
npm run type-check
npx eslint --quiet src/features/trip-management/ src/features/partner/components/restaurant-reservation-dialog.tsx src/components/chat/
npx vitest run src/app/__tests__/typography-contract.test.ts \
  src/features/trip-management/ \
  src/features/partner/__tests__/restaurant-reservation.test.tsx \
  src/components/chat/__tests__/trip-detail-panel.test.tsx \
  src/components/chat/__tests__/partner-service-cards.test.tsx
```

---

## 8. Open Questions for Human Confirmation

1. **Thẻ `MEAL` tham khảo trên Lịch trình**: Bạn chốt **Mức 1** *(Tối giản nhất — khuyến nghị: không thêm dòng nào trên thẻ, chỉ đặt mục "Tìm nhà hàng đặt bàn gần đây" trong menu `•••`)* hay **Mức 2** *(thêm tối đa 1 dòng gợi ý mảnh duy nhất cho 1 bữa tối ≥ 17:30 hoặc nhóm ≥ 3 người)*?
2. **Tab `Đơn đặt` (`TripBookingsPanel`)**: Bạn muốn có thêm 1 mục tùy chọn nhẹ ở cuối (*"🍽️ Giữ bàn trước tại [Điểm đến]"*, không gắn nhãn "Chưa đặt"), hay giữ tab `Đơn đặt` chỉ tập trung **Lưu trú + Thuê xe** và để toàn bộ phần khám phá nhà hàng ở **Lịch trình + Ý tưởng + AI Chat**? *(Khuyến nghị: giữ 1 mục tùy chọn nhẹ ở cuối tab Đơn đặt chỉ khi điểm đến có nhà hàng đối tác.)*

---

## 9. Verification & Review Record (2026-12-06)

### Automated Verification Matrix
| Suite / Check | Command | Result |
| :--- | :--- | :--- |
| `trip-service` JUnit | `cd services/trip-service && ./mvnw test -Dtest=TripPartnerRecommendationServiceTest,BookableTripStayServiceTest` | **PASS** — 8/8 tests (`BookableTripStayServiceTest`: 4, `TripPartnerRecommendationServiceTest`: 4) |
| `ai-service` Build & Unit Tests | `cd services/ai-service && npm test` | **PASS** — `tsc` + 76/76 tests (`search-partner-services.test.js` bao gồm filter điểm đến, `cuisineQuery`, ưu tiên thực đơn có ảnh thật, và fallback khi lỗi) |
| Web i18n & TypeScript | `cd apps/web/tripsense && npm run i18n:check && npm run type-check` | **PASS** — Schema EN/VI chuẩn A → Z, 0 lỗi `tsc --noEmit` |
| Web Vitest Suites | `cd apps/web/tripsense && npx vitest run src/app/__tests__/typography-contract.test.ts src/lib/__tests__/analytics.test.ts src/features/trip-management/ src/features/partner/__tests__/ src/components/chat/__tests__/trip-detail-panel.test.tsx src/components/chat/__tests__/partner-service-cards.test.tsx src/components/chat/__tests__/chat-header-budget-locale.test.tsx` | **PASS** — 30/30 test files, 137/137 tests |
| Web ESLint | `npx eslint` trên 19 file tạo mới/chỉnh sửa | **PASS** — 0 errors (0 warnings trên tất cả file mới/nâng cấp) |
| Git Hygiene | `git diff --check` | **PASS** — 0 lỗi whitespace/conflict |

### Architecture, Database, Security & PR Review Checklist
- **Architecture & Boundaries**: Tái sử dụng endpoint `GET /api/trips/{tripId}/partner-recommendations`, `GET /api/public/restaurants`, `GET /api/restaurants/{id}/availability` qua API Gateway sẵn có; không thêm HTTP round-trip dư, không truy vấn chéo DB.
- **Database**: 0 thay đổi schema, 0 Flyway migration, 0 quan hệ JPA chéo service.
- **Security & Error Handling**: Quyền xem/sửa chuyến đi và optimistic locking (`version`, `expectedTripRevision`) được giữ nguyên; `Idempotency-Key` và `getSafeErrorMessage` bảo vệ luồng đặt bàn; lỗi tải `/availability` fallback mượt sang input tự chọn giờ.
- **Zero-Spam Dining UX**: Khẳng định qua unit test — chỉ thẻ `MEAL` trùng đối tác hiện nút `Đặt bàn`; thẻ `MEAL` tham khảo không gắn banner inline (Mức 1) và ẩn gợi ý trong menu `•••`; mục đặt bàn trong `TripBookingsPanel` dùng nhãn `Tùy chọn` trung tính (không bao giờ gắn `Chưa đặt`) và tự ẩn khi đã có đơn đặt bàn.

```text
STATUS: DONE
```
