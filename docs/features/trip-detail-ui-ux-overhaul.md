# Trip Detail UI/UX Overhaul (Phase 3) — Specification & Implementation Plan

`STATUS: DONE`

- **Human Approval**: Approved by user on 2026-12-04 (`"Approved"`, applying recommended defaults: remove `TripActivityPollModal` + its test, keep local-device `TripChecklistModal`/`TripReminderModal` with transparent notice + full EN/VI i18n).
- **Completed Date**: 2026-12-04

- **Owner Component**: `apps/web/tripsense` (pure Frontend UI/UX overhaul reusing existing `trip-service`, `place-service`, and `ai-service` REST APIs via API Gateway)
- **Affected Components**: `apps/web/tripsense` (no backend schema/migration or `services/api-gateway` changes required)
- **Created Date**: 2026-12-04
- **Target PR Boundaries**:
  - **PR-1 (Shared Sub-Panels & Place Detail Parity)**: Shared `TripBookingsPanel`, `TripMediaGalleryPanel`, `TripCalendarPanel`, `TripPreferencesPanel`, `TripLinkedChatsPanel`, `useTripBookings`, and `PlaceDetailOverlay` integration on `/trips/[tripId]`
  - **PR-2 (TripDetailScreen & TripDetailPanel UX Polish + Cleanup)**: Re-wired 2×3 `ActionTile` -> panel navigation, Map ↔ Itinerary sync & live SSE status pill, hero photo collage strip, full EN/VI i18n + transparent local-storage badge on utility modals, replacing `window.confirm()` in `TripDetailPanel`, and removing dead legacy `features/trip-planner`

---

## 1. Goal & Requirements

### 1.1 Problem Statement & User Goal

Sau khi hoàn thiện **Phase 1** (hiển thị đúng tên người dùng/thành viên), **Phase 2** (chỉ bật nút `Đặt ngay` cho phòng đối tác đã đăng ký), và **Phase 4** (bình luận + emoji reaction realtime trên từng điểm dừng), màn hình **Trip Detail** (`/trips/[tripId]` — `TripDetailScreen`) và ngăn kéo chuyến đi trong **AI Planner** (`/ai-planner` — `TripDetailPanel`) vẫn tồn tại 5 khoảng trống UI/UX làm giảm cảm giác hoàn thiện:

1. **Lưới 2×3 `ActionTile` trên `TripDetailScreen` trỏ sai mục đích**:
   - `Đơn đặt` (`trip.bookings`) mở nhầm `TripChecklistModal` (danh sách chuẩn bị đồ dùng trong `localStorage`).
   - `Hình ảnh` (`trip.media`) và `Preferences` (`trip.preferences` với badge cứng `"1"`) cùng mở dialog sửa thông tin trip (`onEditTrip`).
   - `Lịch` (`trip.calendar`) đẩy người dùng rời khỏi trang sang `/calendar` với badge là tổng số địa điểm thay vì lịch của chính chuyến đi.
   - `Ý tưởng` (`trip.ideas`) khi rỗng lại mở `TripActivityPollModal` chứa 3 ý tưởng tiếng Việt cứng lưu `localStorage`.
2. **Thiếu xem chi tiết địa điểm (`PlaceDetailOverlay`) trên `/trips/[tripId]`**:
   - Bên `/ai-planner`, `shell.tsx` truyền `onOpenPlaceDetail` để mở `PlaceDetailOverlay` khi bấm vào ảnh hoặc tên địa điểm; còn `TripDetailScreen` hoàn toàn chưa truyền `onOpenPlaceDetail` xuống `MindtripItineraryView` hay `MapVinaContainer`.
3. **4 tab trong `TripDetailPanel` (`/ai-planner`) mới chỉ là placeholder tĩnh**:
   - Các tab `bookings`, `calendar`, `chats`, `media` trong `trip-detail-panel.tsx` hiện chỉ hiển thị 1 icon và 1 dòng mô tả tĩnh.
4. **Dữ liệu cứng & UX chưa đồng bộ**:
   - `TripChecklistModal`, `TripReminderModal`, `TripSafetyGuideModal` còn hardcode chuỗi tiếng Việt (không đổi sang tiếng Anh theo locale) và chưa ghi rõ lưu cục bộ trên trình duyệt.
   - `TripDetailPanel.handleDelete` vẫn dùng `window.confirm(...)` gốc của trình duyệt thay vì `ConfirmationDialog` chuẩn hệ thống.
   - `TripManagementView` đã có `useCollaborativeItinerarySync`, nhưng chưa hiển thị trạng thái kết nối đồng bộ (`connected`/`reconnecting`) trên header `TripDetailScreen`.
5. **Code chết tồn đọng**:
   - Thư mục `apps/web/tripsense/src/features/trip-planner/` (5 component cũ) có **0 import** trong toàn bộ codebase nhưng vẫn nằm song song với `features/trip-management/`.

### 1.2 User Flows & Journey

1. **Tổng quan & Điều hướng Right-Pane trên `/trips/[tripId]`**:
   - User mở `/trips/[tripId]` thấy thanh header gọn với nút Back, cụm avatar/tên thành viên (Phase 1), chấm trạng thái đồng bộ SSE tinh tế, nút Mời, Xuất PDF, Sửa trip và menu `...` (bao gồm Checklist hành lý, Cẩm nang an toàn, Nhắc lịch, Sao chép link, Nhân bản, Xóa).
   - Cột trái giữ cấu trúc editorial Mindtrip: tiêu đề + thanh metadata liền mạch (điểm đến · ngày · số khách · ngân sách), dải ảnh collage từ các địa điểm trong chuyến đi, AI Coach, danh sách đoạn chat AI gắn với trip và khung nhập prompt.
   - Cột phải hiển thị **6 Action Tiles đúng ngữ nghĩa** (hoặc chuyển nhanh bằng thanh sub-panel header):
     - **Ý tưởng (`ideas`)**: Mở danh sách `TripIdeas` thật (từ backend `useTripIdeas`), hỗ trợ bấm xem chi tiết, thêm vào Ngày X hoặc xóa — không mở Poll mock nữa.
     - **Lịch trình (`itinerary`)**: Mở `MindtripItineraryView` (đầy đủ bookable stays Phase 2, reactions & comments Phase 4) kèm nút bật nhanh **Bản đồ / Chi tiết địa điểm**.
     - **Đơn đặt (`bookings`)**: Mở `TripBookingsPanel` hiển thị đơn đặt phòng khách sạn, nhà hàng và thuê xe thật của user (lọc ưu tiên đơn khớp ngày/điểm đến của chuyến đi), kèm trạng thái & nút mở `/reservations`.
     - **Hình ảnh (`media`)**: Mở `TripMediaGalleryPanel` dạng lưới ảnh masonry/grid từ ảnh các địa điểm & ý tưởng trong trip, bấm để phóng lớn Lightbox hoặc mở `PlaceDetailOverlay` của đúng địa điểm đó.
     - **Sở thích (`preferences`)**: Mở `TripPreferencesPanel` tóm tắt thông số thực tế của chuyến đi (ngày linh hoạt/cố định, số người, ngân sách, ghi chú) + nút chỉnh sửa nhanh, badge động đúng số mục đã thiết lập (bỏ cứng `"1"`).
     - **Lịch (`calendar`)**: Mở `TripCalendarPanel` dạng lưới/timeline ngày-giờ ngay trong right-pane (kèm nút mở toàn màn hình `/calendar`), bấm từng khung giờ nhảy tới chi tiết địa điểm.
2. **Xem chi tiết địa điểm nhất quán (`/trips/[tripId]` & `/ai-planner`)**:
   - Bấm vào tên địa điểm, ảnh thumbnail, thẻ Ý tưởng, hoặc marker trên `MapVinaContainer` (`onViewDetails`) đều mở `PlaceDetailOverlay` ngay trên cột phải / drawer với ảnh gallery, rating, giờ mở cửa, địa chỉ, bản đồ và đối tác đặt trực tiếp (nếu khớp).
3. **Trải nghiệm đồng bộ trên `/ai-planner` (`TripDetailPanel`)**:
   - 4 tab `bookings`, `calendar`, `chats`, `media` dùng chung chính các component `TripBookingsPanel`, `TripCalendarPanel`, `TripLinkedChatsPanel`, `TripMediaGalleryPanel` thay cho placeholder tĩnh.
   - Xóa chuyến đi mở `ConfirmationDialog` chuẩn thay vì `window.confirm()`.

### 1.3 Scope Boundaries

- **In-Scope**:
  - Xây dựng bộ 5 sub-panel dùng chung cho cả `TripDetailScreen` (`/trips/[tripId]`) và `TripDetailPanel` (`/ai-planner`): `TripBookingsPanel`, `TripMediaGalleryPanel`, `TripCalendarPanel`, `TripPreferencesPanel`, `TripLinkedChatsPanel`.
  - Tích hợp `PlaceDetailOverlay` + place hydration helper (tái sử dụng `chat-place-resolver.ts`) cho `TripDetailScreen` (cả từ `MindtripItineraryView`, `TripIdeas`, và `MapVinaContainer`).
  - Nâng cấp thị giác `TripDetailScreen`: collage ảnh điểm đến đầu lịch trình, trạng thái SSE realtime gọn trên header, nút chuyển nhanh giữa các panel phải (có thanh pill/back nhất quán, giữ Map ↔ Itinerary mượt).
  - Tách `TripChecklistModal` ra khỏi tile `Bookings` (đưa vào menu tiện ích `...`), gỡ `TripActivityPollModal` khỏi luồng `Ideas` (dùng `TripIdeas` thật từ backend), đa ngôn ngữ hóa 100% EN/VI cho `TripChecklistModal`, `TripReminderModal`, `TripSafetyGuideModal` và hiển thị nhãn rõ ràng *"Lưu trên thiết bị này"* cho dữ liệu lưu cục bộ.
  - Thay `window.confirm()` trong `TripDetailPanel` bằng `ConfirmationDialog`.
  - Xóa thư mục dead code `apps/web/tripsense/src/features/trip-planner/`.
- **Out-of-Scope**:
  - Không tạo bảng database mới hay backend endpoint mới cho Checklist / Reminders (giữ phạm vi gọn trong Phase 3 Frontend UI/UX; nếu sau này cần đồng bộ Checklist đa thiết bị giữa thành viên sẽ tách thành 1 micro-feature backend riêng).
  - Không thay đổi contract Phase 1, Phase 2 (`bookable-stays`), hay Phase 4 (`engagement` comments/reactions).
  - Không chỉnh sửa `services/api-gateway` hay bất kỳ microservice Java/Python nào.

### 1.4 Acceptance Criteria

- [ ] **AC-1**: Trên `/trips/[tripId]`, cả 6 ô `ActionTile` (`Ideas`, `Itinerary`, `Bookings`, `Media`, `Preferences`, `Calendar`) mở đúng sub-panel dữ liệu thật ngay trong cột phải; không còn tile nào mở nhầm `TripChecklistModal` hay `onEditTrip` sai ngữ nghĩa, không còn `badge="1"` hardcode.
- [ ] **AC-2**: Bấm vào tên địa điểm, ảnh thumbnail, thẻ Ý tưởng, hoặc marker trên `MapVinaContainer` ở `/trips/[tripId]` mở `PlaceDetailOverlay` với thông tin địa điểm được hydrate từ `places-api` (giống `/ai-planner`).
- [ ] **AC-3**: Trên `/ai-planner` (`TripDetailPanel`), cả 6 tab (`itinerary`, `ideas`, `bookings`, `calendar`, `chats`, `media`) hiển thị dữ liệu thật thông qua các sub-panel dùng chung; thao tác xóa trip mở `ConfirmationDialog` thay cho `window.confirm()`.
- [ ] **AC-4**: `TripBookingsPanel` hiển thị đúng các đơn khách sạn (`GET /api/hotels/bookings`), nhà hàng (`getMyRestaurantReservations`), và thuê xe (`getMyRentalBookings`) lọc theo khoảng ngày/điểm đến của trip (fail-safe khi một nguồn lỗi, không lộ raw server error).
- [ ] **AC-5**: `TripChecklistModal`, `TripReminderModal`, `TripSafetyGuideModal` hỗ trợ đầy đủ EN/VI (0 text tiếng Việt cứng rò rỉ khi chuyển sang EN) và ghi rõ trạng thái lưu cục bộ đối với Checklist/Reminders.
- [ ] **AC-6**: Thư mục dead legacy `apps/web/tripsense/src/features/trip-planner/` bị xóa hoàn toàn; `npm run i18n:check`, `npm run type-check`, `eslint`, `typography-contract.test.ts` và toàn bộ unit test `trip-management` / `chat` đều pass.

---

## 2. Architecture & Service Boundaries

### 2.1 Interaction Diagram / Data Flow

```text
+-------------------------------------------------------------------+
| apps/web/tripsense                                                |
|                                                                   |
|  TripDetailScreen (/trips/[tripId])   TripDetailPanel (/ai-planner)
|         \                                      /                  |
|          +--> Shared Sub-Panels & Views <-----+                   |
|               - MindtripItineraryView (Phase 2 & 4)               |
|               - PlaceDetailOverlay (Hydrated via places-api)      |
|               - TripBookingsPanel  --> useTripBookings()          |
|               - TripMediaGalleryPanel (resolvedPhotoUrls + ideas) |
|               - TripCalendarPanel (itinerary.days timeline)       |
|               - TripPreferencesPanel (trip metadata + flexible)   |
|               - TripLinkedChatsPanel (useTripAiChatSessions)      |
+-------------------------------+-----------------------------------+
                                | HTTPS (Existing Gateway Routes)
                                v
                   +-------------------------+
                   | API Gateway (:8080)     |
                   +----+-------+-------+----+
                        |       |       |
            +-----------+       |       +-----------+
            v                   v                   v
     [trip-service]      [place-service]       [ai-service]
     - /api/trips/**     - /api/places/**      - /api/ai/chats
     - /api/hotels/bookings
     - /api/restaurants/reservations/my
     - /api/rentals/bookings/my
```

### 2.2 Service Ownership & Communication

| Component | Status in Repo | Responsibility | Communication |
| --- | --- | --- | --- |
| `apps/web/tripsense` | `IMPLEMENTED` | Tổ chức lại Right-Pane & Shared Sub-Panels cho `TripDetailScreen` và `TripDetailPanel`, gắn `PlaceDetailOverlay`, nâng cấp UX & i18n, xóa `features/trip-planner`. | Existing REST APIs via `apiClient` |
| `services/trip-service` | `IMPLEMENTED` | Không sửa code; cung cấp sẵn dữ liệu trip, itinerary, ideas, hotel/restaurant/rental bookings, và SSE collaboration. | Read-only consumer |
| `services/place-service` | `IMPLEMENTED` | Không sửa code; cung cấp sẵn chi tiết địa điểm cho `PlaceDetailOverlay` (`getPlaceDetails`, `getPlaceBatchSnapshots`). | Read-only consumer |
| `services/ai-service` | `IMPLEMENTED` | Không sửa code; cung cấp sẵn danh sách chat liên kết trip (`useTripAiChatSessions`). | Read-only consumer |

### 2.3 Architecture Guardrails Verification

- [x] Mọi call từ frontend tiếp tục đi qua `apiClient` -> `services/api-gateway`.
- [x] Không tạo service mới, không thêm DB query hay thay đổi schema nào ở backend.
- [x] Tuân thủ [ERROR_HANDLING_AND_LOGGING_STANDARDS.md](../ERROR_HANDLING_AND_LOGGING_STANDARDS.md) (`getSafeErrorMessage`, không lộ raw error/stack/SQL ra UI).
- [x] Tuân thủ [I18N_STANDARDS.md](../I18N_STANDARDS.md) (100% key parity EN/VI, sắp xếp A–Z) và [UX_FEEDBACK_GUIDELINES.md](../UX_FEEDBACK_GUIDELINES.md) (không spam toast cho thao tác chuyển tab/xem ảnh).
- [x] Tuân thủ `web-ui-component-patterns` (chỉ dùng semantic theme tokens `bg-card`, `bg-muted`, `border-border`, `text-foreground`, `text-muted-foreground`, `bg-primary`, không hardcode hex màu, không dùng cỡ chữ dưới `text-micro`/`text-xs`).

---

## 3. API & Component Contracts

### 3.1 Existing Backend Endpoints Consumed (No Backend Changes)

| Feature Panel | Existing Frontend Function | Gateway Path | Notes |
| --- | --- | --- | --- |
| `TripBookingsPanel` | `hotelApi<HotelBooking[]>("/bookings")` | `GET /api/hotels/bookings` | Chạy song song qua `Promise.allSettled`, lọc đơn khớp ngày/điểm đến trip |
| `TripBookingsPanel` | `getMyRestaurantReservations()` | `GET /api/restaurants/reservations/my` | Hiển thị tên nhà hàng, ngày giờ, số khách, trạng thái |
| `TripBookingsPanel` | `getMyRentalBookings()` | `GET /api/rentals/bookings/my` | Hiển thị tên dịch vụ thuê xe, thời gian nhận/trả, trạng thái |
| `PlaceDetailOverlay` | `resolveAndHydrateChatPlace(...)` (`getPlaceDetails`) | `GET /api/places/{id}` | Hydrate rating, giờ mở cửa, mô tả, ảnh gallery với AbortController |
| `TripLinkedChatsPanel` | `useTripAiChatSessions(tripId)` | `GET /api/ai/chats?tripId=...` | Đã tồn tại và đang dùng trong `TripDetailScreen` |
| `TripMediaGalleryPanel` | Reuses `resolvedPhotoUrls` & `ideaPhotoUrls` | Đã batch qua `useItineraryPlacePhotos` & `useTripIdeas` | 0 API call bổ sung |
| `TripCalendarPanel` | Reuses `trip` & `itinerary.days` | Đã tải sẵn trong `TripDetailScreen` / `TripDetailPanel` | 0 API call bổ sung |

### 3.2 Shared Component & Hook Interfaces (`apps/web/tripsense/src/features/trip-management/`)

```ts
// Expanded panel union for TripDetailScreen right pane
export type TripDetailRightPanel =
  | "overview"
  | "itinerary"
  | "ideas"
  | "bookings"
  | "calendar"
  | "media"
  | "preferences";

// hooks/use-trip-bookings.ts
export interface TripBookingCardItem {
  id: string;
  vertical: "HOTEL" | "RESTAURANT" | "RENTAL";
  title: string;
  subtitle?: string;
  dateLabel: string;
  status: string;
  matchesTrip: boolean; // overlaps trip dates or destination
  href: string; // e.g. /reservations?tab=...
}

export interface UseTripBookingsResult {
  tripBookings: TripBookingCardItem[];
  otherBookingsCount: number;
  loading: boolean;
  error: string | null;
  refetch: () => void;
}
```

```ts
// hooks/use-trip-place-detail.ts (reusable PlaceDetailOverlay controller for TripDetailScreen)
export interface UseTripPlaceDetailResult {
  detailPlace: Place | null;
  isLoadingDetails: boolean;
  openItemDetail: (item: ItineraryItemResponse, knownPhotoUrl?: string) => void;
  openIdeaDetail: (idea: TripPlace, knownPhotoUrl?: string) => void;
  openMapPlaceDetail: (place: Place) => void;
  closeDetail: () => void;
}
```

---

## 4. Data Model & Migrations

- **Không có thay đổi Database hay Flyway migration** trong Phase 3.
- Các tiện ích trình duyệt hiện có (`TripChecklistModal`, `TripReminderModal`) tiếp tục lưu cục bộ dưới khóa `tripsense:checklist:${tripId}` và `tripsense:reminders:${tripId}`, nhưng được chuẩn hóa nhãn giao diện để người dùng biết rõ dữ liệu chỉ lưu trên thiết bị hiện tại (tránh nhầm với dữ liệu cộng tác thời gian thực).

---

## 5. Security & Trust Boundaries

| Risk Area | Mitigation Strategy |
| --- | --- |
| **Authorization / User-Scoped Bookings** | `useTripBookings` chỉ gọi các endpoint `/bookings` và `/my` đã xác thực JWT theo user hiện tại ở backend; tuyệt đối không gửi `userId` từ client hay hiển thị đơn đặt của thành viên khác. |
| **Error Sanitization** | Nếu 1 trong 3 nguồn booking (hotel/restaurant/rental) lỗi mạng hoặc trả 5xx, `Promise.allSettled` giữ nguyên kết quả 2 nguồn còn lại và chỉ hiển thị thông điệp an toàn qua `getSafeErrorMessage(err)` khi tất cả nguồn đều thất bại. |
| **Safe Image Rendering** | `TripMediaGalleryPanel` chỉ render URL hợp lệ (`https://` hoặc `/...`) đã qua `useItineraryPlacePhotos` / `useTripIdeas`; ẩn mượt khi ảnh lỗi (`onError`) thay vì hiện broken icon. |
| **Aborted Async Hydration** | `useTripPlaceDetail` dùng `AbortController` + request sequence counter (tương tự `shell.tsx`) để hủy request cũ khi user bấm nhanh giữa nhiều địa điểm, tránh race condition ghi đè modal bằng địa điểm trước đó. |

---

## 6. Devil's Advocate & Technical Trade-offs

| Khía cạnh | Thách thức / Rủi ro | Giải pháp & Lựa chọn thay thế đã loại bỏ |
| --- | --- | --- |
| **Lọc Bookings gắn với Trip hiện tại** | Các bảng `hotel_booking`, `restaurant_reservation`, `rental_booking_order` hiện chưa có cột `trip_id` FK. Nếu hiển thị mọi đơn đặt của user lẫn lộn giữa các chuyến đi khác nhau sẽ dễ nhầm lẫn. | **Chọn**: Lọc thông minh phía frontend theo **giao nhau khoảng ngày (`startDate..endDate` ± 1 ngày)** hoặc **khớp tên thành phố/điểm đến** (`normalizeSearchText`) vào nhóm *"Đơn đặt cho chuyến đi này"*, kèm badge/nút dẫn tới `/reservations` cho các đơn khác. Không tự ý thêm cột `trip_id` vào 3 bảng booking khi chưa có yêu cầu đổi luồng thanh toán/đặt chỗ. |
| **Giữ nguyên hay bỏ hẳn `TripChecklistModal` & `TripActivityPollModal`?** | `trip-checklist-modal.test.tsx` và `trip-activity-poll-modal.test.tsx` đang có sẵn test trong repo; nhưng việc Tile `Bookings` mở Checklist và Tile `Ideas` mở Poll giả lại gây nhầm lẫn UX. | **Chọn**: Gỡ kết nối nhầm khỏi 2 Tile chính (`Bookings` -> `TripBookingsPanel`, `Ideas` -> `TripIdeasPanel` dùng dữ liệu backend thật); giữ `TripChecklistModal` như tiện ích đóng gói hành lý trong menu `...` (với i18n EN/VI đầy đủ + nhãn *"Lưu cục bộ"*), và gỡ bỏ nút mở `TripActivityPollModal` khỏi `TripDetailScreen` (gỡ luôn file poll giả hoặc đánh dấu deprecated/dọn sạch nếu user đồng ý — ghi rõ tại Câu hỏi mở). |
| **Tách `PlaceDetailOverlay` vs `PlaceDetailModal`** | `PlaceDetailModal` dùng Dialog che giữa màn hình; còn `PlaceDetailOverlay` (đang dùng ở `/ai-planner`) trượt gọn ngay trên right-pane và tự động hiển thị card đối tác khách sạn/nhà hàng/thuê xe nếu khớp. | **Chọn**: Dùng **`PlaceDetailOverlay`** phủ gọn right-pane (giống hệt `/ai-planner`) để người dùng vừa xem chi tiết địa điểm bên phải vừa giữ nguyên ngữ cảnh tổng quan/chat bên trái, và vẫn có nút Đóng quay lại ngay đúng panel đang mở. |
| **Hiển thị Bản đồ khi đang xem Lịch trình** | Trên desktop `lg`, cột phải chiếm 7/12 (khoảng 700–850px). Nhét cả Map lẫn Lịch trình cùng lúc trong 700px sẽ khiến card lịch trình (có nút `Đặt ngay` + thanh reaction/comment Phase 4) bị chật hẹp. | **Chọn**: Giữ 2 chế độ rộng rãi trên right-pane + thêm **thanh chuyển nhanh dạng Pill** ở đầu right-pane (`Bản đồ` | `Lịch trình` | `Ý tưởng` | `Đơn đặt` | `Lịch` | `Hình ảnh`) và **card xem nhanh nổi trên bản đồ** khi bấm marker (hiển thị ảnh + giờ + nút *"Xem chi tiết"* / *"Mở trong lịch trình"*), đồng thời chỉ bật Split Map-Itinerary tùy chọn trên màn hình siêu rộng (`2xl`) nếu cần. |

---

## 7. Phased Implementation Tasks & Verification

### 7.1 Step 1 — Shared Hooks & Sub-Panels (`apps/web/tripsense/src/features/trip-management/`)

1. Tạo hook `hooks/use-trip-bookings.ts`: gọi song song `hotelApi<HotelBooking[]>("/bookings")`, `getMyRestaurantReservations()`, `getMyRentalBookings()` qua `Promise.allSettled`, chuẩn hóa thành `TripBookingCardItem[]`, phân tách đơn khớp ngày/điểm đến của trip và lắng nghe event `BOOKING_ACTIVITY_CHANGED_EVENT` để tự làm mới ngay sau khi user đặt phòng qua nút `Đặt ngay` (Phase 2).
2. Tạo hook `hooks/use-trip-place-detail.ts`: bọc `buildChatPlaceLookup`, `toCanonicalDetailPlace`, `resolveAndHydrateChatPlace` (từ `@/components/chat/chat-place-resolver` hoặc tách helper chung sang `features/places/utils/`) kèm `AbortController` + cache theo phiên cho `TripDetailScreen`.
3. Tạo thư mục `components/panels/` gồm 5 sub-panel dùng chung cho cả `TripDetailScreen` và `TripDetailPanel`:
   - `trip-bookings-panel.tsx`: danh sách đơn đặt phòng/bàn/xe thật, trạng thái màu semantic, empty state có CTA sang `/hotels` / `/services`, và nút *"Xem tất cả đơn đặt"* (`/reservations`).
   - `trip-media-gallery-panel.tsx`: lưới ảnh responsive (2–3 cột) tổng hợp từ `resolvedPhotoUrls` + `ideaPhotoUrls` + `trip.coverImageUrl`, click mở Lightbox xem lớn kèm tên địa điểm + nút *"Xem chi tiết địa điểm"*.
   - `trip-calendar-panel.tsx`: lịch trực quan theo ngày (`Ngày 1..N`), nhóm các điểm theo khung giờ (Sáng / Trưa-Chiều / Tối / Chưa xếp giờ), badge loại địa điểm + nút mở chi tiết địa điểm + link sang `/calendar`.
   - `trip-preferences-panel.tsx`: tóm tắt thông số thực tế của chuyến đi (điểm đến, lịch trình cố định hay linh hoạt, số người, ngân sách, ghi chú) + nút mở `EditTripDialog`.
   - `trip-linked-chats-panel.tsx`: danh sách cuộc trò chuyện AI gắn với `trip.id` (tái sử dụng cho cả `TripDetailScreen` và tab `chats` của `TripDetailPanel`).

### 7.2 Step 2 — Overhaul `TripDetailScreen`, `TripDetailPanel` & Utility Modals

1. **`TripManagementView` (`trip-management-view.tsx`)**:
   - Truyền `collaborationState` (giá trị trả về từ `useCollaborativeItinerarySync`) xuống `TripDetailScreen`.
2. **`TripDetailScreen` (`trip-detail-screen.tsx`)**:
   - Thêm pill trạng thái đồng bộ SSE tinh tế trên header (`Đã đồng bộ` / `Đang kết nối lại...`).
   - Nâng cấp 6 ô `ActionTile`:
     - `Ý tưởng` -> `activePanel = "ideas"` (badge số `tripIdeas.length`, không mở Poll giả).
     - `Lịch trình` -> `activePanel = "itinerary"` (badge `itineraryPlacesCount`).
     - `Đơn đặt` -> `activePanel = "bookings"` (badge số đơn khớp trip từ `useTripBookings`).
     - `Hình ảnh` -> `activePanel = "media"` (badge tổng số ảnh tìm được).
     - `Sở thích` -> `activePanel = "preferences"` (badge động theo số trường đã thiết lập thay cho `"1"`).
     - `Lịch` -> `activePanel = "calendar"` (badge số ngày `daysCount`).
   - Thêm thanh **Quick Panel Switcher** gọn khi đang mở bất kỳ sub-panel nào trên right-pane để chuyển ngay giữa `Bản đồ`, `Lịch trình`, `Ý tưởng`, `Đơn đặt`, `Lịch`, `Hình ảnh` chỉ bằng 1 click mà không cần quay về Overview.
   - Bổ sung dải **Hero Photo Collage** gọn phía trên phần Lịch trình (3–4 ảnh thật của chuyến đi) cho cảm giác editorial chuẩn Mindtrip.
   - Gắn `PlaceDetailOverlay` phủ gọn right-pane khi `detailPlace !== null`; truyền `onOpenPlaceDetail` & `onOpenIdeaDetail` vào `MindtripItineraryView` và truyền `onViewDetails` vào `MapVinaContainer`.
   - Đưa `TripChecklistModal` vào menu `...` (cạnh `Cẩm nang an toàn` và `Nhắc lịch`).
3. **`TripDetailPanel` (`components/chat/trip-detail-panel.tsx`)**:
   - Thay 4 tab placeholder (`bookings`, `calendar`, `chats`, `media`) bằng `TripBookingsPanel`, `TripCalendarPanel`, `TripLinkedChatsPanel`, `TripMediaGalleryPanel`.
   - Thay `window.confirm(...)` ở `handleDelete` bằng `ConfirmationDialog`.
4. **i18n & Utility Modals**:
   - Chuẩn hóa EN/VI 100% cho `TripChecklistModal`, `TripReminderModal`, `TripSafetyGuideModal` (gỡ chuỗi tiếng Việt hardcode), thêm badge/chú thích nhỏ *"Lưu trên thiết bị này"* cho Checklist & Reminders.
   - Cập nhật `src/locales/en.json` & `src/locales/vi.json`, chạy `npm run i18n:sort && npm run i18n:check`.
5. **Dead Code Cleanup**:
   - Xóa hoàn toàn thư mục không sử dụng `apps/web/tripsense/src/features/trip-planner/`.

### 7.3 Step 3 — Unit Tests & Verification Commands

- **Unit tests mới / cập nhật**:
  - `features/trip-management/hooks/__tests__/use-trip-bookings.test.ts`: kiểm tra lọc booking khớp ngày/điểm đến và chịu lỗi từng nguồn (`Promise.allSettled`).
  - `features/trip-management/components/__tests__/trip-detail-panels.test.tsx`: kiểm tra `TripBookingsPanel`, `TripMediaGalleryPanel`, `TripCalendarPanel`, `TripPreferencesPanel` (không có placeholder giả, lightbox & click detail hoạt động đúng).
  - Cập nhật `trip-detail-panel.test.tsx`: xác minh 4 tab không còn placeholder tĩnh và xóa trip mở `ConfirmationDialog` thay vì `window.confirm`.
  - Cập nhật `trip-checklist-modal.test.tsx`: xác minh i18n EN/VI và nhãn lưu cục bộ.

```bash
cd apps/web/tripsense
npm run i18n:sort && npm run i18n:check
npm run type-check
npx eslint --quiet src/features/trip-management/ src/components/chat/trip-detail-panel.tsx
npx vitest run src/app/__tests__/typography-contract.test.ts \
  src/features/trip-management/ \
  src/components/chat/__tests__/trip-detail-panel.test.tsx
```

---

## 8. Open Questions for Human Confirmation

1. **`TripActivityPollModal` (Poll ý tưởng bằng `localStorage` kèm 3 mẫu tiếng Việt cứng)**:
   - Khi Tile `Ý tưởng` đã mở danh sách `TripIdeas` thật từ backend, bạn muốn **xóa hẳn `TripActivityPollModal` + file test của nó** cho sạch codebase, hay vẫn giữ lại trong menu `...` như một công cụ nháp cục bộ? *(Khuyến nghị: xóa hẳn để không trộn dữ liệu giả với `TripIdeas` thật.)*
2. **`TripChecklistModal` & `TripReminderModal`**:
   - Phase 3 giữ lưu cục bộ trên trình duyệt + bổ sung i18n EN/VI đầy đủ + gắn nhãn *"Lưu trên thiết bị này"* và chuyển vào menu `...` (thuần Frontend, nhanh gọn, không đụng DB) — bạn đồng ý hướng này hay muốn mở rộng backend `trip-service` để lưu Checklist chung cho cả nhóm?

---

## 9. Verification & Review Record

### 9.1 Implemented Summary
- **Shared Hooks (`apps/web/tripsense/src/features/trip-management/hooks/`)**:
  - `use-trip-bookings.ts`: parallel `Promise.allSettled` aggregation across hotel (`/bookings`), restaurant (`getMyRestaurantReservations`), and rental (`getMyRentalBookings`) APIs with trip date-overlap (±1 day) + destination matching, `BOOKING_ACTIVITY_CHANGED_EVENT` reactivity, and `getSafeErrorMessage` sanitization.
  - `use-trip-place-detail.ts`: canonical place hydration (`buildChatPlaceLookup`, `toCanonicalDetailPlace`, `resolveAndHydrateChatPlace`) with `AbortController` + request sequence guard for `PlaceDetailOverlay` on `/trips/[tripId]`.
- **Shared Sub-Panels (`apps/web/tripsense/src/features/trip-management/components/panels/`)**:
  - `trip-bookings-panel.tsx`, `trip-media-gallery-panel.tsx` (mosaic + Lightbox + detail/map actions), `trip-calendar-panel.tsx` (chronological Morning/Afternoon/Evening/Anytime slots), `trip-preferences-panel.tsx` (strips `[FLEXIBLE_DATES:...]` token + dynamic configured count), `trip-linked-chats-panel.tsx`, and `trip-ideas-panel.tsx`.
- **Workspace Overhaul & Parity**:
  - `trip-management-view.tsx`: forwards `collaborationState` from `useCollaborativeItinerarySync` to `TripDetailScreen`.
  - `trip-detail-screen.tsx`: live SSE sync indicator pill (`data-testid="trip-sync-status"`), re-wired 2×3 `ActionTile`s with dynamic counts, 1-click Quick Panel Switcher bar, Hero Photo Collage strip above `MindtripItineraryView`, `PlaceDetailOverlay` integrated with itinerary/ideas/media/calendar/`MapVinaContainer`, `TripChecklistModal` moved to `...` menu, `TripActivityPollModal` removed.
  - `components/chat/trip-detail-panel.tsx`: replaced all 4 placeholder tabs (`bookings`, `calendar`, `chats`, `media`) + inline `ideas` with shared `panels/*` components, merged instant chat photos (`knownPlacePhotos`) into Media & Calendar tabs, and replaced native `window.confirm(...)` with `ConfirmationDialog`.
- **i18n, Utility Modals & Dead Code Cleanup**:
  - Localized `trip-checklist-modal.tsx`, `trip-reminder-modal.tsx`, and `trip-safety-guide-modal.tsx` 100% EN/VI with `"Saved on this device"` / `"Lưu trên thiết bị này"` transparency badge on localStorage-backed checklist & reminders.
  - Updated `src/locales/en.json` and `src/locales/vi.json` (`common.add`, `trip.localDeviceNotice`, `trip.checklist.*`, `trip.reminders.*`, `trip.safety.*`, `trip.panels.*`).
  - Deleted unused legacy `apps/web/tripsense/src/features/trip-planner/` (6 files) and `trip-activity-poll-modal.tsx` + `trip-activity-poll-modal.test.tsx`.

### 9.2 Automated Verification Results (Observed 2026-12-04)
- `git diff --check`: **PASS** (0 whitespace/conflict issues).
- `cd apps/web/tripsense && npm run i18n:sort && npm run i18n:check`: **PASS** (`en.json` and `vi.json` schema parity & A → Z order verified; 0 missing keys across all Phase 3 files).
- `cd apps/web/tripsense && npm run type-check` (`tsc --noEmit`): **PASS** (0 errors).
- `npx eslint` on all new/modified Phase 3 hooks, panels, utility modals, `trip-detail-panel.tsx`, and test files: **PASS** (0 errors, 0 warnings); `npx eslint --quiet` on `trip-detail-screen.tsx` and `trip-management-view.tsx`: **PASS** (0 errors).
- `npx vitest run src/app/__tests__/typography-contract.test.ts src/features/trip-management/ src/components/chat/__tests__/trip-detail-panel.test.tsx`: **PASS — 19/19 test files passed, 88/88 tests passed** (includes new `use-trip-bookings.test.ts`, `trip-detail-panels.test.tsx`, expanded `trip-checklist-modal.test.tsx` EN/VI assertions, and `trip-detail-panel.test.tsx` tab + no-`window.confirm` assertions).
- Full regression `npm test`: **121/122 test files passed (587/593 tests passed)**; the sole failing file (`src/features/reservations/components/__tests__/reservation-review-and-status.test.tsx`, 6 tests) is a pre-existing unrelated failure on Node v25.8.0 (`TypeError: localStorage.clear is not a function` in jsdom).

### 9.3 Review Summary (Architecture / Database / Security / PR)
- **Architecture**: Pure frontend consolidation under `apps/web/tripsense`; zero changes to `services/*`, database schemas, or `services/api-gateway`. All 6 sub-panels are shared between `/trips/[tripId]` and `/ai-planner` without duplicating UI logic.
- **Database**: No schema or persistence changes.
- **Security & Error Handling**: Zero raw backend error leakage (all surfaced errors go through `getSafeErrorMessage`), zero `window.confirm(` calls remaining, `useTripBookings` gates fetches on `isAuthenticated` and tolerates partial API failures safely.
- **UI/UX & Standards**: Zero hardcoded hex colors in new Phase 3 modules, zero font sizes `< 11px` (`typography-contract.test.ts` verified), 100% EN/VI i18n coverage verified.

### 9.4 Post-Review Refinements (2026-12-04)
- **Removed redundant Calendar (`Lịch`) tab/tile/panel**: Removed `calendar` tab from `TripDetailPanel` (`/ai-planner`), removed `calendar` `ActionTile` & Quick Switcher tab from `TripDetailScreen` (`/trips/[tripId]`, rebalancing remaining 5 tiles with `Itinerary` spanning 2 columns on row 1), deleted `trip-calendar-panel.tsx`, and pruned dead `trip.panels` calendar/slot i18n keys.
- **Synced outer `ChatHeader` ↔ inner `TripDetailPanel` Flexible state & Vietnamese localization**:
  - Replaced hardcoded English `"Flexible"` in `chat-header.tsx` with `t("aiPlanner.intake.budgetFlexible")` (`"Linh hoạt"` in VI / `"Flexible"` in EN) and localized currency formatting.
  - Passed `tripPreferences` from `shell.tsx` into `TripDetailPanel` and normalized `"any"` ↔ `{ mode: "FLEXIBLE" }` so both outer header and inner drawer render identical `Where | When | Who | Budget` metadata (including flexible dates & flexible budget `"Linh hoạt"`).
  - Updated `trip.budgetTierAny` to `"Linh hoạt (Bất kỳ mức nào)"` / `"Flexible (Any budget)"` so `BudgetModal` matches the outer/inner pills.
  - Made `formatShortRange(startDate, endDate, locale)` locale-aware (`"3 – 4 thg 12"` in VI instead of English `"Dec 3 - 4"`) across `TripDetailPanel`, `TripDetailScreen`, `TripPreferencesPanel`, `TripsScreen`, and `PrintItineraryDialog`.
- **Re-verified (2026-12-04)**: `git diff --check`, `npm run i18n:check`, `npm run type-check`, `npx eslint` (0 errors, 0 warnings), and **20/20 Vitest suites (90/90 tests)** PASS (including new `chat-header-budget-locale.test.tsx`).

---

```text
STATUS: DONE
```
