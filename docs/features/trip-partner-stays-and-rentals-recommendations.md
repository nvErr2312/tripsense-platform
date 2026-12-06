# Trip Partner Stays & Vehicle Rentals Recommendations (Direct Booking Integration) — Specification & Implementation Plan

`STATUS: DONE`

- **Human Approval**: Approved by user on 2026-12-06 (`"Approved, 1 làm cả 3, 2 theo khuyến nghị"` — all 3 PRs implemented, including Day 1 stay hint banner when trip ≥ 2 days has no hotel item).
- **Completed Date**: 2026-12-06

- **Owner Service**: `services/trip-service` (partner discovery, eligibility gating & trip-scoped ranking), `services/ai-service` (conversational tool for explicit hotel/rental inquiries)
- **Affected Components**: `services/trip-service`, `services/ai-service`, `apps/web/tripsense` (zero DB schema migrations; reuses existing API Gateway routes `/api/trips/**`, `/api/public/hotels/**`, `/api/public/rentals/**`, `/api/ai/**`)
- **Created Date**: 2026-12-06
- **Target PR Boundaries**:
  - **PR-1 (Backend Deterministic Recommendation Engine)**: `services/trip-service` — `GET /api/trips/{tripId}/partner-recommendations` + deterministic destination/budget/inventory scoring + unit tests
  - **PR-2 (Trip Detail UI/UX — Itinerary, Bookings & Ideas)**: `apps/web/tripsense` — Hotel Alternative Strip + 1-click Swap Drawer on `MindtripItineraryView`, dismissible Mobility/Rental Strip, `TripBookingsPanel` Booking Readiness Checklist, `TripIdeasPanel` Bookable Stays & Rentals shelf, `RentalReservationDialog` trip-date auto-fill, EN/VI i18n, analytics events & unit tests
  - **PR-3 (AI Chat Partner Discovery)**: `services/ai-service` + `apps/web/tripsense` — `searchPartnerStaysAndRentals` tool + `PartnerServiceCards` carousel in AI Chat (strictly non-intrusive, honest itinerary preserved)

---

## 1. Goal, Business & UX Proof, and Requirements

### 1.1 Problem Statement & Strategic Principle

TripSense hiện đã sở hữu trọn bộ hạ tầng thương mại cho **Khách sạn đối tác** (`/api/public/hotels`, `HotelReservationDialog`, `BookableTripStayService`) và **Thuê xe đối tác** (`/api/public/rentals`, `RentalReservationDialog`). Tuy nhiên, tại 2 màn hình có ý định đặt dịch vụ cao nhất là **Trip Detail** (`/trips/[tripId]` & ngăn kéo `/ai-planner`) và **AI Chat**:

1. **Rớt phễu ngay tại thẻ khách sạn tham khảo**: Sau Phase 2, khách sạn ngoài hệ thống đã ẩn nút `Đặt ngay` (đúng nguyên tắc minh bạch), nhưng để trống hoàn toàn — người dùng không biết TripSense đang có khách sạn đối tác phù hợp ngay cùng khu vực để đổi sang và đặt ngay.
2. **Đặt xe / thuê xe gần như "vô hình" trong hành trình**: Dù lịch trình thể hiện rõ khoảng cách giữa các điểm dừng (ví dụ 15–30 km/ngày), khách không thấy bất kỳ gợi ý thuê xe máy/ô tô nào khớp với ngày đi–về của chuyến đi.
3. **Tab `Đơn đặt` và `Ý tưởng` bị đứt gãy luồng chuyển đổi**: Khi chưa có booking, tab `Đơn đặt` chỉ hiện Empty State đẩy khách rời khỏi chuyến đi sang `/hotels` hoặc `/services`, buộc khách phải tìm lại điểm đến, nhập lại ngày và số người từ đầu.
4. **AI Chat chưa truy vấn được tồn kho đối tác thật**: Khi người dùng hỏi trực tiếp về khách sạn hoặc thuê xe đặt được trên hệ thống, AI chỉ tìm địa điểm chung từ `place-service`, không biết giá thật (`minPricePerNight` / `minPricePerDay`) hay đối tác nào đang mở bán.

**Nguyên tắc cốt lõi (*Trust-First Itinerary + Smart Bookable Alternatives*):**
- **Tuyệt đối KHÔNG ép gài khách sạn hệ thống vào lịch trình AI** khi kho phòng đối tác chưa phủ hết mọi phân khúc/khu vực. Lịch trình luôn giữ tính khách quan, ưu tiên trải nghiệm tốt nhất cho khách hàng.
- Chỉ hiển thị gợi ý **Khách sạn & Thuê xe đối tác** ở đúng vị trí tự nhiên khi thỏa điều kiện **phù hợp thật** (đúng điểm đến, đang mở nhận khách, có tồn kho & giá thật, khớp ngân sách), giúp người dùng **tự chủ so sánh, đổi 1-click hoặc đặt ngay tại chỗ**.

### 1.2 Chứng minh giá trị cải thiện (Cho Người dùng & Cho Hệ thống/Kinh doanh)

#### A. So sánh Trước / Sau (Before vs. After)

| Tiêu chí | Hiện tại (Before) | Sau triển khai (After) | Tác động đo được |
| :--- | :--- | :--- | :--- |
| **Số bước để đặt phòng từ chuyến đi** | **6–7 bước** (rời Trip → mở `/hotels` → nhập lại thành phố → chọn lại ngày → chọn lại số khách → tìm phòng → đặt) | **2 bước ngay trong Trip** (bấm `Xem lựa chọn thay thế` / `Đặt ngay` → xác nhận phòng, đã tự điền ngày & số khách) | Giảm ~65–70% thao tác nhập liệu và loại bỏ hoàn toàn điểm gãy chuyển trang (context switching). |
| **Độ tin cậy của AI Planner** | Không hiện dịch vụ đối tác hoặc nếu gài cứng sẽ làm mất niềm tin | Lịch trình giữ khách quan 100%; gợi ý đối tác tách bạch rõ badge `Đối tác TripSense` + lý do phù hợp (giá, địa điểm) | Bảo vệ tỷ lệ quay lại (Retention) của AI Planner đồng thời vẫn mở phễu doanh thu. |
| **Khả năng thích ứng khi nguồn cung mỏng (Cold-Start Supply)** | Trang `/hotels` hoặc `/services` dễ trông trống trải nếu thành phố chỉ có 1–3 đối tác | Trong Trip Detail, 1–3 đối tác hiển thị sang trọng như *"2 lựa chọn đặt trực tiếp phù hợp chuyến đi"*; **0 đối tác → tự ẩn hoàn toàn** | Không bao giờ hiện khối rỗng, không lộ điểm yếu nguồn cung, tự động scale tốt khi lên 50+ đối tác. |
| **Phát hiện dịch vụ Thuê xe** | Phải tự tìm mục `/services` ngoài menu chính | Gợi ý đúng ngữ cảnh ở thanh di chuyển gọn (khi chưa đặt xe) + mục `Di chuyển / Thuê xe` trong tab `Đơn đặt` & `Ý tưởng` | Biến thuê xe thành tiện ích xuyên suốt chuyến đi thay vì bị chôn ở menu phụ. |
| **Chi phí hạ tầng & rủi ro hệ thống** | — | **0 bảng DB mới, 0 Flyway migration, 0 microservice mới**; tái sử dụng 100% tồn kho, kiểm tra phòng trống và booking dialog sẵn có | Thời gian triển khai nhanh, rủi ro hồi quy cực thấp, ROI kỹ thuật cao. |

#### B. Hệ thống đo lường chứng minh hiệu quả sau triển khai (GA4 Funnel Telemetry)

Tận dụng hạ tầng Google Analytics đã triển khai (`docs/features/google-analytics-integration.md`), gắn 5 sự kiện phễu nhẹ (không chứa PII, chỉ chứa `vertical`, `surface`, `match_count`, `action`):

| Event Name | Kích hoạt khi | Chỉ số chứng minh hiệu quả |
| :--- | :--- | :--- |
| `trip_partner_rec_viewed` | Khối gợi ý đối tác hiển thị (lần đầu mỗi phiên/surface: `itinerary_stay_alt`, `itinerary_mobility`, `bookings_checklist`, `ideas_shelf`, `ai_chat`) | **Impression Coverage** theo từng điểm chạm |
| `trip_partner_alt_opened` | Người dùng bấm `Xem lựa chọn thay thế` (khách sạn) hoặc `Xem xe đặt ngay` | **Engagement CTR** (chứng minh người dùng thực sự quan tâm) |
| `trip_partner_stay_swapped` | Người dùng bấm `Đổi vào lịch trình` / `Thêm vào Ngày 1` | **Itinerary Adoption Rate** (chứng minh gợi ý hợp lý đến mức user tự chọn thay thế) |
| `trip_partner_booking_started` | Mở `HotelReservationDialog` hoặc `RentalReservationDialog` từ khối gợi ý | **High-Intent Click-to-Book Rate** |
| `trip_partner_booking_completed` | Đặt phòng / đặt xe thành công từ các điểm chạm trên | **Direct Conversion Rate & GMV Attribution** theo từng surface |

### 1.3 User Flows & UI/UX Blueprint (Chuẩn Mindtrip, Tối giản, Không Spam)

#### Flow 1 — Dòng gợi ý thay thế 1-click trên thẻ **Khách sạn tham khảo** trong `Lịch trình` (`MindtripItineraryView`)
1. Khi hiển thị một item lưu trú (`type === "HOTEL"` hoặc `isAccommodation`) **không nằm trong `bookableHotelsByItemId`** (tức khách sạn tham khảo ngoài hệ thống), và hệ thống trả về ≥ 1 khách sạn đối tác phù hợp cho chuyến đi (đồng thời trip chưa có đơn đặt khách sạn `alreadyHasHotelBooking === false`):
   - Ngay phía dưới nội dung thẻ khách sạn (cách bằng 1 đường kẻ mảnh `border-t border-border/50`) hiển thị **1 dòng gọn duy nhất**:
     ```text
     ✨ Có 2 khách sạn đối tác tại Đà Nẵng đặt được ngay (từ 950.000₫/đêm)   [ Xem lựa chọn thay thế ]
     ```
2. Bấm **`Xem lựa chọn thay thế`** → mở **Popover / Sheet so sánh gọn** (`PartnerHotelAlternativesDialog`) gồm tối đa 3 khách sạn đối tác xếp hạng cao nhất:
   - Mỗi thẻ hiển thị: Ảnh đại diện (từ `place-service` batch snapshot hoặc ảnh mặc định lịch sự), tên khách sạn, địa chỉ ngắn, badge `✓ Đối tác TripSense`, giờ nhận/trả phòng, **giá từ/đêm** + **tổng dự kiến theo số đêm của trip** (ví dụ `2 đêm · ~1.900.000₫`), chip lý do phù hợp (`Hợp ngân sách` / `Tiết kiệm ngân sách` / `Cùng khu vực`).
   - 2 nút hành động rõ ràng:
     - **`Đổi vào lịch trình`** (khi `canEdit === true`): gọi `PATCH /api/trips/{tripId}/itinerary/items/{itemId}` (kèm `version` & `expectedTripRevision`) cập nhật `title`, `placeId`/`placeRef`, `notes` sang khách sạn đối tác → lịch trình tự cập nhật, dòng gợi ý thay thế tự ẩn và **nút `Đặt ngay` (Phase 2) tự động bật sáng**!
     - **`Đặt ngay`**: mở luôn `HotelReservationDialog` với `defaultCheckIn = trip.startDate`, `defaultCheckOut = trip.endDate`, `defaultGuests = trip.travelerCount || 2`.
3. **Trường hợp chuyến đi ≥ 2 ngày nhưng chưa có thẻ khách sạn nào trong lịch trình** (và chưa có booking khách sạn):
   - Hiện 1 banner gọn tương tự ngay trên Ngày 1 (`🏨 Chưa có nơi ở cho chuyến đi — Xem 2 khách sạn đặt trực tiếp`) với nút **`+ Thêm vào Ngày 1`** & **`Đặt ngay`**.
4. **Quy tắc chống spam**: Khi khách đã đặt xong phòng hoặc đã đổi sang khách sạn đối tác → dòng gợi ý tự động ẩn hoàn toàn.

#### Flow 2 — Thanh tiện ích **Thuê xe (Compact Mobility Strip)** xuyên suốt chuyến đi trong `Lịch trình`
1. Thuê xe là dịch vụ xuyên suốt cả chuyến đi, **không nhét thành 1 điểm dừng trên timeline**.
2. Khi chuyến đi **chưa có đơn thuê xe** (`!hasRentalBooking`), người dùng chưa bấm ẩn (`sessionStorage` key theo `tripId`), và điểm đến có ≥ 1 đối tác thuê xe đang mở bán + còn xe:
   - Hiện **1 thanh gọn duy nhất** ở đầu phần Lịch trình (ngay trên Ngày 1):
     ```text
     🛵 Di chuyển tại Đà Nẵng (tổng ~22 km lịch trình) · Thuê xe máy / ô tô từ 120.000₫/ngày   [ Xem xe đặt ngay ]  [ × ]
     ```
     *(Chỉ hiển thị đoạn `tổng ~X km lịch trình` khi tính được khoảng cách hợp lệ > 0 từ tọa độ các điểm trong lịch trình.)*
3. Bấm **`Xem xe đặt ngay`** → mở **Dialog chọn xe đối tác** (`PartnerRentalPickerDialog`) lọc nhanh theo loại xe (`Tất cả` · `Xe máy` · `Ô tô`) với ảnh thật (`RentalItemDto.thumbnailUrl`), thông số nổi bật, hỗ trợ giao xe tận nơi (`deliveryAvailable`), giá/ngày + **tổng dự kiến theo số ngày của trip**, và nút **`Đặt xe`** mở thẳng `RentalReservationDialog` (**điền sẵn** `pickupAt = startDate 08:00`, `returnAt = endDate 18:00`).
4. Đặt xong → phát `BOOKING_ACTIVITY_CHANGED_EVENT`, thanh gợi ý tự động ẩn và đơn thuê xe hiện ngay trong tab **Đơn đặt**.

#### Flow 3 — Nâng cấp tab **Đơn đặt (`TripBookingsPanel`)** thành **Booking Readiness Checklist** & bổ sung khối dịch vụ đối tác trong tab **Ý tưởng (`TripIdeasPanel`)**
1. **Tab `Đơn đặt` (`TripBookingsPanel`)** (dùng chung cho cả `/trips/[tripId]` và ngăn kéo `/ai-planner`):
   - **Phần trên**: Danh sách đơn đặt thật đã khớp với chuyến đi (như hiện tại).
   - **Phần hoàn thiện đặt chỗ (chỉ hiện mục nào còn thiếu & điểm đến có đối tác thật)**:
     - **Mục `🏨 Lưu trú — Chưa đặt`** (khi chưa có hotel booking trong `tripBookings` và có ≥ 1 khách sạn đối tác phù hợp): hiển thị 2–3 mini-card khách sạn đối tác (tên, giá/đêm, tổng dự kiến, chip hợp ngân sách) + nút **`Đặt ngay`** mở `HotelReservationDialog` tại chỗ.
     - **Mục `🛵 Di chuyển / Thuê xe — Chưa đặt`** (khi chưa có rental booking trong `tripBookings` và có ≥ 1 đối tác thuê xe phù hợp): hiển thị 2–3 mini-card xe nổi bật (ảnh xe, tên xe/nhà xe, giá/ngày, giao tận nơi) + nút **`Đặt xe`** mở `RentalReservationDialog` tại chỗ.
   - Khi cả Lưu trú & Thuê xe đều đã đặt (hoặc thành phố chưa có đối tác) → giữ gọn hoàn toàn, không hiện box thừa.
2. **Tab `Ý tưởng` (`TripIdeasPanel`)**:
   - **Phần trên**: Ý tưởng đã lưu của chuyến đi (giữ nguyên tính năng hiện tại).
   - **Phần dưới** (chỉ hiện khi điểm đến có ≥ 1 khách sạn hoặc thuê xe đối tác phù hợp): khối **"Đặt trực tiếp tại [Điểm đến]"** với 2 chip lọc gọn: **`Khách sạn`** | **`Thuê xe`**:
     - Thẻ **Khách sạn**: ảnh, giá/đêm, chip phù hợp ngân sách, nút **`+ Thêm vào Ngày 1`** (hoặc `Đổi khách sạn`) và **`Đặt ngay`**.
     - Thẻ **Thuê xe**: ảnh xe, loại xe, giá/ngày, nhà xe đối tác, nút **`Đặt xe`**.

#### Flow 4 — AI Chat Tool tra cứu **Khách sạn & Thuê xe đối tác** khi người dùng hỏi (`services/ai-service` + `components/chat/`)
1. Khi người dùng hỏi trực tiếp trong AI Chat về lưu trú hoặc thuê xe đặt được (ví dụ *"có khách sạn nào đặt luôn ở Đà Nẵng dưới 1,5 triệu không?"*, *"gợi ý thuê xe máy/ô tô tự lái ở Đà Nẵng"*):
   - AI gọi tool mới `searchPartnerStaysAndRentals({ destination, kind: "HOTEL" | "RENTAL" | "BOTH", maxPricePerUnit?, vehicleCategory? })`.
   - Tool gọi thẳng `trip-service` (`/api/public/hotels` & `/api/public/rentals?onlyAccepting=true`) để lấy dữ liệu thật 100%, lọc đúng điểm đến, chỉ giữ đối tác mở bán & có tồn kho thật, tính tổng dự kiến theo số đêm/ngày trong `planningRuntime.brief`.
   - Frontend (`components/chat/message.tsx`) render component **`PartnerServiceCards`** (carousel ngang chuẩn Mindtrip):
     - Thẻ **Khách sạn**: badge `✓ Đặt trực tiếp`, giá/đêm + tổng dự kiến, nút **`Đặt ngay`** (mở `HotelReservationDialog` điền sẵn từ `tripPreferences`), nút **`+ Chọn làm nơi ở`** (nếu chat đang gắn với `activeTrip`).
     - Thẻ **Thuê xe**: ảnh xe, tên xe + nhà xe, giá/ngày + tổng dự kiến, badge `Giao tận nơi` (nếu có), nút **`Đặt xe`** (mở `RentalReservationDialog` điền sẵn từ `tripPreferences`).
2. **Ràng buộc System Prompt**:
   - Tuyệt đối không ép AI đưa khách sạn đối tác vào `createTripProposal` nếu lệch gu/khu vực của khách.
   - Nếu tool trả về 0 đối tác phù hợp tại thành phố đó → AI nói trung thực là TripSense chưa có đối tác mở đặt trực tiếp ở khu vực đó và gợi ý tham khảo bình thường qua `searchPlaces` (không bao giờ bịa giá hay link đặt).

### 1.4 Scope Boundaries
- **In-Scope**:
  - Khách sạn đối tác (`HOTEL`) & Dịch vụ thuê xe đối tác (`RENTAL_SERVICE`) đang `PUBLISHED`, `acceptingNew = true`, `hasDirectInventory = true`.
  - Backend `services/trip-service`: endpoint `GET /api/trips/{tripId}/partner-recommendations` với bộ lọc & chấm điểm xác định (điểm đến, tồn kho thật, độ khớp ngân sách).
  - Frontend `apps/web/tripsense`:
    - `MindtripItineraryView`: dòng gợi ý thay thế khách sạn + dialog so sánh/đổi 1-click + thanh gợi ý thuê xe gọn (có nút ẩn).
    - `TripBookingsPanel`: nâng cấp phần gợi ý hoàn thiện Lưu trú & Thuê xe khi còn thiếu.
    - `TripIdeasPanel`: bổ sung mục gợi ý Khách sạn & Thuê xe đặt trực tiếp (lọc 2 nhóm).
    - `RentalReservationDialog`: bổ sung props `defaultPickupAt`, `defaultReturnAt` để tự điền theo ngày chuyến đi.
    - `PartnerServiceCards` trong AI Chat (`message.tsx`, `shell.tsx`).
    - 100% i18n EN/VI (`en.json` & `vi.json`), tuân thủ `ERROR_HANDLING_AND_LOGGING_STANDARDS.md`, `UX_FEEDBACK_GUIDELINES.md`, typography ≥ 11px, semantic tokens.
  - AI Service `services/ai-service`: tool `searchPartnerStaysAndRentals` + cập nhật prompt bảo toàn tính trung thực của lịch trình.
- **Out-of-Scope (Defer sang giai đoạn sau theo xác nhận của người dùng)**:
  - **Quán ăn / Nhà hàng đối tác (`RESTAURANT`)**: tạm gác toàn bộ (cả gợi ý thay thế, nút đặt bàn và AI tool cho quán ăn) cho đến khi hoàn tất và đánh giá xong phần Khách sạn + Thuê xe.
  - Không thay đổi luồng thanh toán, hold phòng, hay schema database của `hotel_*` / `partner_rental_*`.
  - Không tạo microservice mới và không bổ sung Kafka topic mới.

### 1.5 Acceptance Criteria
- [ ] **AC-1 (Honest Itinerary Preservation)**: Khi AI tạo lịch trình mới, không bắt buộc nhồi khách sạn đối tác nếu không khớp gu; khách sạn tham khảo vẫn hiển thị bình thường (không có nút `Đặt ngay`).
- [ ] **AC-2 (Hotel Alternative Strip & 1-Click Swap)**: Trên `MindtripItineraryView` (cả `/trips/[tripId]` và `/ai-planner`), thẻ khách sạn không đặt được hiển thị 1 dòng gợi ý gọn khi điểm đến có ≥ 1 khách sạn đối tác phù hợp; bấm `Đổi vào lịch trình` cập nhật đúng item qua `PATCH` (có optimistic locking), tự bật nút `Đặt ngay` và ẩn dòng gợi ý thay thế.
- [ ] **AC-3 (Rental Mobility Strip & Date Auto-fill)**: Đầu lịch trình hiển thị tối đa 1 thanh gợi ý thuê xe gọn khi chưa có booking thuê xe và điểm đến có xe đối tác mở bán; có nút đóng ẩn theo phiên; bấm `Đặt xe` mở `RentalReservationDialog` đã tự điền sẵn `pickupAt` / `returnAt` từ ngày của trip.
- [ ] **AC-4 (Bookings Checklist & Ideas Shelf)**: Tab `Đơn đặt` hiển thị gợi ý Lưu trú / Thuê xe còn thiếu và tự ẩn từng mục ngay sau khi đặt xong; tab `Ý tưởng` hiển thị khối `Khách sạn` / `Thuê xe` đặt trực tiếp có nút hành động ngay tại chỗ.
- [ ] **AC-5 (Zero-Supply Graceful Silence)**: Với chuyến đi tới điểm đến không có đối tác phù hợp (0 kết quả), toàn bộ các khối gợi ý đối tác **ẩn sạch** — không hiện card rỗng, không hiện đối tác ở thành phố khác.
- [ ] **AC-6 (AI Chat Direct Discovery)**: Khi người dùng hỏi tìm khách sạn hoặc thuê xe đặt được trong AI Chat, AI gọi `searchPartnerStaysAndRentals` và render `PartnerServiceCards` có giá thật + nút `Đặt ngay` / `Đặt xe` hoạt động trực tiếp trong trang chat.
- [ ] **AC-7 (Security & Anti-IDOR)**: `GET /api/trips/{tripId}/partner-recommendations` từ chối (404) mọi user không phải chủ chuyến đi hoặc thành viên chuyến đi; không rò rỉ thông tin liên hệ đối tác nếu đối tác không bật `publicContactConsent`.
- [ ] **AC-8 (Quality & Localization)**: 100% chuỗi hiển thị song ngữ EN/VI (`npm run i18n:check` PASS), không có lỗi `tsc --noEmit` / ESLint / typography `< 11px`, tất cả lỗi mạng được sanitize qua `getSafeErrorMessage`.

---

## 2. Architecture & Service Boundaries

### 2.1 Interaction Diagram / Data Flow

```text
                       ┌──────────────────────────────────────┐
                       │      Next.js Web (apps/web/tripsense) │
                       │  • TripDetailScreen (/trips/[id])     │
                       │  • TripDetailPanel (/ai-planner)      │
                       │  • AI Chat (PartnerServiceCards)      │
                       └──────────┬────────────────┬───────────┘
                                  │ REST (JWT)     │ SSE / REST (JWT)
                                  v                v
                       ┌──────────────────────────────────────┐
                       │          API Gateway (:8080)          │
                       │  /api/trips/** -> trip-service        │
                       │  /api/ai/**    -> ai-service          │
                       └──────────┬────────────────┬───────────┘
                                  │                │
                 ┌────────────────┘                └────────────────┐
                 v                                                  v
┌─────────────────────────────────────────────┐   ┌─────────────────────────────────────┐
│           services/trip-service             │   │         services/ai-service          │
│  • TripController                           │<──│  • searchPartnerStaysAndRentals tool │
│    GET /api/trips/{id}/partner-rec...       │   │    calls GET /api/public/hotels      │
│  • TripPartnerRecommendationService         │   │    and GET /api/public/rentals       │
│    (reuses PublicHotelService,              │   │  • Never queries trip-service DB     │
│     PublicRentalService, TripRepository,    │   │  • Deterministic output grounding    │
│     hotel_inventory, partner_rental_items)  │   └─────────────────────────────────────┘
└─────────────────────────────────────────────┘
```

### 2.2 Service Ownership & Communication

| Component | Responsibility | Communication |
| :--- | :--- | :--- |
| `services/trip-service` | Sở hữu dữ liệu `Trip`, `TripMember`, `PartnerBusiness`, `hotel_inventory`, `partner_rental_items`; cung cấp endpoint `GET /api/trips/{tripId}/partner-recommendations` với logic lọc & chấm điểm xác định. | Synchronous REST (via API Gateway) |
| `services/ai-service` | Cung cấp tool `searchPartnerStaysAndRentals` cho LLM khi user hỏi khách sạn/thuê xe đặt trực tiếp; chỉ đọc dữ liệu qua REST API public của `trip-service` (`config.tripServiceUrl`). | Synchronous REST (internal service call) |
| `services/api-gateway` | Định tuyến sẵn có `/api/trips/**`, `/api/public/hotels/**`, `/api/public/rentals/**`, `/api/ai/**`; **không cần đổi route config**. | Spring Cloud Gateway |
| `apps/web/tripsense` | Hiển thị gợi ý đúng ngữ cảnh (Lịch trình, Đơn đặt, Ý tưởng, AI Chat), thực hiện 1-click swap qua `PATCH` và tái sử dụng `HotelReservationDialog` + `RentalReservationDialog`. | HTTP REST (qua API Gateway) |

### 2.3 Architecture Guardrails Verification
- [x] Toàn bộ public traffic đi qua API Gateway.
- [x] `services/trip-service` là chủ sở hữu duy nhất của cả dữ liệu Trip và dữ liệu Partner Hotels/Rentals — **tuyệt đối không query chéo DB**.
- [x] `services/ai-service` chỉ giao tiếp với `services/trip-service` qua REST DTO chuẩn (`/api/public/hotels`, `/api/public/rentals`), **không truy cập DB của `trip-service`**.
- [x] Không tạo JPA Entity relationship chéo microservice.
- [x] Logic xếp hạng, lọc điểm đến, kiểm tra tồn kho và khớp ngân sách hoàn toàn **deterministic** (kiểm thử được bằng unit test), AI chỉ đóng vai trò hỗ trợ hội thoại.

---

## 3. API & Tool Contracts

### 3.1 New Trip-Scoped Endpoint (`services/trip-service`)

| Method | Gateway Path | Service Path | Auth Required | Description |
| :--- | :--- | :--- | :--- | :--- |
| `GET` | `/api/trips/{tripId}/partner-recommendations` | `/api/trips/{tripId}/partner-recommendations` | `Bearer JWT` (Owner hoặc TripMember) | Trả về danh sách tối đa 5 khách sạn đối tác & 5 đơn vị thuê xe đối tác khớp với điểm đến, ngày đi–về và ngân sách của chuyến đi. |

#### Query Parameters (Optional)
- `maxHotels` (`int`, default `4`, min `1`, max `8`)
- `maxRentals` (`int`, default `4`, min `1`, max `8`)

#### Response DTO (`200 OK` — wrapped in `ApiResponse<TripPartnerRecommendationsResponse>`)
```json
{
  "success": true,
  "data": {
    "tripId": "uuid",
    "destination": "Đà Nẵng",
    "nightsCount": 2,
    "rentalDaysCount": 3,
    "hotels": [
      {
        "hotel": {
          "id": "uuid",
          "ownerUserId": "uuid",
          "displayName": "M Hotel Đà Nẵng",
          "address": "286 Võ Nguyên Giáp, Mỹ An, Đà Nẵng",
          "destination": "Đà Nẵng",
          "placeId": "place-uuid-or-null",
          "checkInTime": "14:00",
          "checkOutTime": "12:00",
          "verifiedPartner": true,
          "acceptingNew": true,
          "badgeLabel": "Verified Partner",
          "propertyId": "uuid",
          "hasDirectInventory": true,
          "minPricePerNight": 950000
        },
        "estimatedTripTotal": 1900000,
        "budgetFit": "WITHIN_BUDGET",
        "availableForTripDates": true,
        "matchScore": 92,
        "matchReasons": ["DESTINATION_MATCH", "WITHIN_BUDGET", "VERIFIED_PARTNER"]
      }
    ],
    "rentals": [
      {
        "rental": {
          "id": "uuid",
          "ownerUserId": "uuid",
          "displayName": "Da Nang Motorbike & Car Fleet",
          "address": "120 Nguyễn Văn Linh, Hải Châu, Đà Nẵng",
          "destination": "Đà Nẵng",
          "openingHours": "07:00 - 21:00",
          "placeId": null,
          "verifiedPartner": true,
          "acceptingNew": true,
          "badgeLabel": "Verified Partner",
          "hasDirectInventory": true,
          "minPricePerDay": 130000,
          "items": [
            {
              "id": "uuid",
              "businessId": "uuid",
              "name": "Honda Lead 125cc",
              "category": "MOTORBIKE",
              "thumbnailUrl": "https://res.cloudinary.com/...",
              "pricePerDay": 130000,
              "deliveryAvailable": true,
              "totalInventory": 8,
              "active": true
            }
          ]
        },
        "featuredItem": { "...RentalItemDto..." },
        "estimatedTripTotal": 390000,
        "budgetFit": "WITHIN_BUDGET",
        "matchScore": 88,
        "matchReasons": ["DESTINATION_MATCH", "DELIVERY_AVAILABLE", "VERIFIED_PARTNER"]
      }
    ]
  }
}
```

#### Deterministic Matching & Ranking Rules (in `TripPartnerRecommendationService`)
1. **Hard Eligibility Gate (Bắt buộc — sai 1 điều kiện là loại ngay)**:
   - `publicationState == PUBLISHED` AND `acceptingNew == true` AND `hasDirectInventory == true`.
   - **Destination Match**: dùng `ListingTextSearchSupport.fold(...)` so khớp không phân biệt dấu giữa `trip.destinationName` với `listing.destination` / `listing.address` / `listing.displayName`. **Tuyệt đối không fallback sang thành phố khác** khi không khớp.
   - **Trip-Date Inventory Check (cho Hotels)**: nếu `trip.startDate` và `trip.endDate` tồn tại và `startDate >= today`, ưu tiên kiểm tra `hotel_inventory` có phòng trống (`stop_sell = false AND held + booked < allocation`) cho khoảng ngày chuyến đi (`availableForTripDates = true`); chỉ lấy khách sạn có `minPricePerNight > 0`.
   - **Stock Check (cho Rentals)**: chỉ lấy đối tác có ≥ 1 `RentalItemDto` với `active == true && totalInventory > 0 && pricePerDay > 0`.
2. **Budget Fit Classification (`BudgetFitTier`)**:
   - Nếu `trip.budgetAmount == null` hoặc `<= 0` → `FLEXIBLE`.
   - Với **Hotel**: phân bổ chuẩn 45% tổng ngân sách cho lưu trú (`stayBudgetCeiling = trip.budgetAmount * 0.45`):
     - `estimatedTripTotal <= stayBudgetCeiling * 0.75` → `VALUE_PICK` (*"Tiết kiệm ngân sách"*)
     - `estimatedTripTotal <= stayBudgetCeiling * 1.15` → `WITHIN_BUDGET` (*"Hợp ngân sách"*)
     - `estimatedTripTotal <= stayBudgetCeiling * 1.60` → `UPGRADE_OPTION` (*"Nâng cấp nhẹ"*)
     - `> stayBudgetCeiling * 1.60` → **Loại khỏi gợi ý** (không đề xuất khách sạn quá xa tầm với ngân sách của khách!).
   - Với **Rental**: phân bổ chuẩn 25% tổng ngân sách cho di chuyển (`mobilityBudgetCeiling = trip.budgetAmount * 0.25`): phân loại tương tự (`VALUE_PICK`, `WITHIN_BUDGET`, `UPGRADE_OPTION`), loại bỏ nếu vượt quá `2.0x` trần di chuyển.
3. **Deterministic Ranking Score (0–100, cân bằng Địa điểm + Giá + Chất lượng đối tác)**:
   - `+35` Khớp chính xác điểm đến & khu vực (`DESTINATION_MATCH`)
   - `+25` Có tồn kho đúng ngày chuyến đi (`availableForTripDates`) / có sẵn xe giao tận nơi (`deliveryAvailable`)
   - `+25` Độ khớp ngân sách (`WITHIN_BUDGET` / `VALUE_PICK` nhận điểm tối đa; `UPGRADE_OPTION` nhận +10)
   - `+15` Đối tác xác thực (`verifiedPartner`)
   - Tie-breaker: giá thấp hơn trước → tên A–Z (đảm bảo ổn định giữa các lần gọi).

### 3.2 Reused Existing Write Endpoints (No Breaking Changes)
- **Swap hotel in itinerary**: `PATCH /api/trips/{tripId}/itinerary/items/{itemId}` với `UpdateItineraryItemRequest`:
  - `placeId`: `hotel.placeId` (nếu là UUID hợp lệ, ngược lại `null`)
  - `placeRef`: `hotel.placeId ?? hotel.id`
  - `type`: `"HOTEL"`
  - `title`: `hotel.displayName`
  - `notes`: `hotel.address`
  - `version`: `item.version`, `expectedTripRevision`: `itinerary.revision`
- **Add hotel to Day 1**: `POST /api/trips/{tripId}/itinerary/days/{dayId}/items` (khung `14:00–15:00`, `type: "HOTEL"`).
- **Direct Booking**: `HotelReservationDialog` (đã hỗ trợ `defaultCheckIn`, `defaultCheckOut`, `defaultGuests`) và `RentalReservationDialog` (mở rộng thêm 2 optional props không breaking: `defaultPickupAt?: string`, `defaultReturnAt?: string`).

### 3.3 New AI Chat Tool Contract (`services/ai-service`)
- **Tool Name**: `searchPartnerStaysAndRentals`
- **Input Schema (Zod)**:
  ```ts
  {
    destination: z.string().min(2),
    kind: z.enum(["HOTEL", "RENTAL", "BOTH"]).default("BOTH"),
    maxPricePerUnit: z.number().positive().optional(),
    vehicleCategory: z.enum(["MOTORBIKE", "CAR_4_SEATS", "CAR_7_SEATS", "BICYCLE", "OTHER"]).optional(),
  }
  ```
- **Execution**:
  - Gọi song song `GET ${config.tripServiceUrl}/api/public/hotels?query=...` và/hoặc `GET ${config.tripServiceUrl}/api/public/rentals?query=...&onlyAccepting=true` (timeout 4s, fail-safe trả mảng rỗng nếu downstream tạm lỗi).
  - Lọc cứng `acceptingNew && hasDirectInventory`, áp `maxPricePerUnit` nếu user nêu ngân sách, chuẩn hóa ảnh khách sạn bằng batch snapshot `place-service` (nếu có `placeId`) và trả tối đa 4 khách sạn + 4 xe nổi bật.
- **Output Schema**:
  ```ts
  {
    destination: string;
    nightsCount: number;
    rentalDaysCount: number;
    hotels: Array<{ hotel: PublicHotelListingDto; photoUrl?: string | null; estimatedTripTotal?: number | null }>;
    rentals: Array<{ rental: PublicRentalListingDto; featuredItem: RentalItemDto; estimatedTripTotal?: number | null }>;
  }
  ```

---

## 4. Data Model & Migrations

- **Database Schema Changes**: **KHÔNG CẦN** (0 bảng mới, 0 cột mới, 0 Flyway migration).
- **Dữ liệu sử dụng (chỉ đọc trong ranh giới `trip-service`)**:
  - `trips`, `trip_members` (kiểm tra quyền & lấy `destinationName`, `startDate`, `endDate`, `budgetAmount`, `travelerCount`)
  - `partner_businesses`, `partner_applications`, `partner_subscriptions` (kiểm tra trạng thái `PUBLISHED`, `accepting_new`, `verifiedPartner`, `profile_snapshot`)
  - `hotel_property`, `hotel_room_type`, `hotel_inventory` (giá tối thiểu & kiểm tra phòng trống theo ngày chuyến đi)
  - `partner_rental_items` (danh sách xe đang mở, giá/ngày, `total_inventory`, `delivery_available`, `thumbnail_url`)
- **Rollback Strategy**: Feature thuần cộng thêm (1 endpoint READ mới + 1 AI tool mới + UI components mới); rollback chỉ cần revert PR mà không đụng tới dữ liệu hay migration.

---

## 5. Security & Trust Boundaries

| Risk Area | Mitigation Strategy |
| :--- | :--- |
| **Authentication & Anti-IDOR** | `GET /api/trips/{tripId}/partner-recommendations` bắt buộc có JWT hợp lệ; `TripPartnerRecommendationService` kiểm tra `trip.ownerUserId == userId \|\| tripMemberRepository.existsByTripIdAndUserId(tripId, userId)` và không cho truy cập trip đã `ARCHIVED`. Nếu không có quyền, trả `404 TRIP_NOT_FOUND` (giống `BookableTripStayService`). |
| **Partner Privacy & Consent** | Chỉ trả `publicEmail` / `publicPhone` khi `business.isPublicContactConsent() == true` (tái sử dụng nguyên vẹn rule của `PublicHotelService` và `PublicRentalService`). |
| **Edit Permission on 1-Click Swap** | Nút `Đổi vào lịch trình` / `Thêm vào Ngày 1` chỉ hiển thị khi `canEdit === true` (`itinerary.capabilities.canEdit`); backend `PATCH`/`POST` vẫn tự kiểm tra quyền `EDITOR`/`OWNER` ở `TripService`. |
| **AI Hallucination & Prompt Injection** | `searchPartnerStaysAndRentals` chỉ trả dữ liệu thực từ `trip-service`; frontend `PartnerServiceCards` render trực tiếp giá và mở modal đặt bằng `hotel.id` / `rentalItem.id` từ tool output chứ không dựa vào text sinh bởi LLM. |
| **Error Handling & Zero-Leak** | Mọi lỗi gọi `partner-recommendations` fail silently hoặc sanitize qua `getSafeErrorMessage`; **tuyệt đối không làm lỗi hoặc block màn hình Lịch trình** nếu gợi ý đối tác tạm không tải được. |

---

## 6. Devil's Advocate & Technical Trade-offs

| Khía cạnh | Thách thức / Rủi ro | Giải pháp & Đánh đổi (Trade-off) |
| :--- | :--- | :--- |
| **Concurrency khi đổi khách sạn 1-click** | 2 thành viên cùng sửa lịch trình dẫn tới lệch `revision` / `version`. | Gửi `version` & `expectedTripRevision` khi gọi `PATCH`; nếu gặp `409 Conflict`, hiển thị thông báo thân thiện qua `getSafeErrorMessage` và tự refresh lịch trình. |
| **Độ tươi của giá & phòng trống** | Giá/tồn kho có thể thay đổi giữa lúc xem gợi ý và lúc bấm `Đặt ngay`. | Card gợi ý hiển thị rõ nhãn *"Từ X₫/đêm"* (giá tham khảo thấp nhất từ tồn kho thật); bước kiểm tra còn phòng & giữ phòng chính thức vẫn thực hiện trực tiếp trong `HotelReservationDialog` và `RentalReservationDialog` (không duplicate logic hold). |
| **Ảnh bìa cho khách sạn đối tác** | `PublicHotelListingDto` chưa có trường `photoUrl` riêng mà gắn `placeId`. | Frontend batch-hydrate ảnh khách sạn bằng `getPlaceBatchSnapshots` sẵn có theo `hotel.placeId` (fallback ảnh gradient/icon khách sạn tinh tế nếu chưa gắn `placeId`), tránh gọi N request rời rạc. |
| **Rủi ro rối mắt (UI Clutter)** | Gợi ý xuất hiện ở nhiều nơi có thể gây cảm giác giống quảng cáo. | Áp dụng 4 hàng rào cứng: (1) Tối đa **1 dòng gợi ý mảnh** dưới thẻ khách sạn tham khảo, không bung card lớn ngay trong timeline; (2) Thanh thuê xe ở đầu lịch trình **chỉ 1 dòng và có nút `×` ẩn đi**; (3) Tự ẩn ngay khi đã đặt hoặc khi 0 đối tác; (4) Tối đa 3–4 lựa chọn chất lượng nhất mỗi mục. |
| **Alternative Rejected #1** | *Gài thẳng khách sạn đối tác vào lịch trình do AI tạo* | **Từ chối**: Phá vỡ niềm tin khi kho phòng còn ít hoặc lệch ngân sách/khu vực của khách. |
| **Alternative Rejected #2** | *Gọi `/api/public/hotels` & `/api/public/rentals` trực tiếp ở client rồi tự lọc* | **Từ chối**: Tạo 2–3 request dư thừa, không kiểm tra được tồn kho theo đúng `trip.startDate..endDate` tại DB `hotel_inventory`, và khó tái sử dụng đồng bộ cho mobile app sau này. |
| **Alternative Rejected #3** | *Làm luôn cả Quán ăn / Nhà hàng trong đợt này* | **Hoãn theo quyết định sản phẩm**: Tập trung làm thật chỉn chu 2 mảng giá trị cao nhất (Khách sạn + Thuê xe) trước, đo lường thực tế rồi thiết kế riêng UX tối ưu cho Quán ăn sau. |

---

## 7. Phased Implementation Tasks & Verification

### PR-1: Backend Recommendation Engine (`services/trip-service`)
- [ ] **Task 1.1**: Tạo DTO response `TripPartnerRecommendationsResponse`, `PartnerHotelRecommendationDto`, `PartnerRentalRecommendationDto`, `BudgetFitTier` trong `services/trip-service/src/main/java/fu/tripsense/tripservice/dto/response/`.
- [ ] **Task 1.2**: Implement `TripPartnerRecommendationService`:
  - Kiểm tra quyền sở hữu / thành viên trip (`TripRepository`, `TripMemberRepository`).
  - Lọc đối tác khách sạn & thuê xe theo đúng điểm đến, `acceptingNew`, `hasDirectInventory`, tồn kho theo `startDate..endDate`, phân loại `BudgetFitTier`, tính `estimatedTripTotal` và chấm điểm xếp hạng xác định.
- [ ] **Task 1.3**: Thêm endpoint `GET /{tripId}/partner-recommendations` trong `TripController`.
- [ ] **Task 1.4**: Viết unit tests (`TripPartnerRecommendationServiceTest`) cho: khớp điểm đến không dấu, 0 kết quả ở thành phố khác, lọc ngân sách & loại bỏ vượt trần, kiểm tra tồn kho ngày chuyến đi, xếp hạng ưu tiên `verifiedPartner`, và anti-IDOR 404.

### PR-2: Trip Detail UI/UX Integration (`apps/web/tripsense`)
- [ ] **Task 2.1**: Bổ sung API client `getTripPartnerRecommendations(tripId)` + hook `useTripPartnerRecommendations(tripId, enabled)` (tự refetch khi `BOOKING_ACTIVITY_CHANGED_EVENT` hoặc đổi trip; fail-safe không crash UI).
- [ ] **Task 2.2**: Mở rộng `RentalReservationDialog` thêm optional props `defaultPickupAt?: string`, `defaultReturnAt?: string` (auto-fill từ `trip.startDate` / `trip.endDate`).
- [ ] **Task 2.3**: Tạo shared components dưới `features/trip-management/components/partner-recommendations/`:
  - `partner-hotel-alternatives-dialog.tsx` (so sánh tối đa 3–4 khách sạn đối tác, batch ảnh qua `placeId`, 2 nút `Đổi vào lịch trình` / `Thêm vào Ngày 1` & `Đặt ngay`).
  - `partner-rental-picker-dialog.tsx` (lọc `Tất cả` / `Xe máy` / `Ô tô`, ảnh xe thật, giá/ngày + tổng dự kiến, nút `Đặt xe`).
- [ ] **Task 2.4**: Tích hợp vào `MindtripItineraryView` (dùng chung cả `/trips/[tripId]` và `/ai-planner`):
  - Dòng gợi ý thay thế mảnh dưới thẻ khách sạn tham khảo (hoặc gợi ý đầu Ngày 1 nếu trip ≥ 2 ngày chưa có hotel) + handler `onSwapHotelItem` / `onAddHotelToDay`.
  - Thanh gọn `Compact Mobility Strip` ở đầu lịch trình (có nút `×` lưu `sessionStorage`, tự ẩn nếu đã có rental booking).
- [ ] **Task 2.5**: Nâng cấp `TripBookingsPanel` (thêm phần Booking Readiness cho Lưu trú & Thuê xe còn thiếu, mở dialog đặt ngay tại chỗ) và `TripIdeasPanel` (thêm khối `"Đặt trực tiếp tại [Điểm đến]"` có 2 chip lọc `Khách sạn` / `Thuê xe`).
- [ ] **Task 2.6**: Thêm đầy đủ key i18n EN/VI (`en.json`, `vi.json`), gắn 5 GA4 funnel events (`trip_partner_rec_*`), và viết unit tests cho hook, hotel swap, mobility strip dismiss, zero-supply silence, bookings readiness & ideas shelf.

### PR-3: AI Chat Direct Partner Discovery (`services/ai-service` + `apps/web/tripsense`)
- [ ] **Task 3.1**: Tạo tool `services/ai-service/src/ai/tools/search-partner-services.ts` (`searchPartnerStaysAndRentals`) gọi REST `trip-service` `/api/public/hotels` & `/api/public/rentals?onlyAccepting=true`, đăng ký vào `routes/chat.ts` và cập nhật `ai/prompts.ts` (giữ lịch trình trung thực, gọi tool khi user hỏi về khách sạn/thuê xe đặt trực tiếp).
- [ ] **Task 3.2**: Tạo `apps/web/tripsense/src/components/chat/partner-service-cards.tsx` và nối vào `message.tsx` + `shell.tsx` (mở `HotelReservationDialog` / `RentalReservationDialog` điền sẵn ngày & số khách từ `tripPreferences`, kèm nút `+ Chọn làm nơi ở` nếu có `activeTrip`).
- [ ] **Task 3.3**: Viết unit tests cho `search-partner-services.test.ts` (mock HTTP response, kiểm tra lọc cứng `acceptingNew && hasDirectInventory`, 0 kết quả không bịa giá) và `partner-service-cards.test.tsx`.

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
npx eslint --quiet src/features/trip-management/ src/features/partner/components/rental-reservation-dialog.tsx src/components/chat/
npx vitest run src/app/__tests__/typography-contract.test.ts \
  src/features/trip-management/ \
  src/components/chat/__tests__/trip-detail-panel.test.tsx \
  src/components/chat/__tests__/partner-service-cards.test.tsx
```

---

## 8. Open Questions for Human Confirmation

1. **Phạm vi triển khai đợt này**: Bạn muốn duyệt triển khai **trọn cả 3 PR** (Backend `trip-service` + UI Trip Detail cho Lịch trình/Đơn đặt/Ý tưởng + AI Chat Tool cho Khách sạn & Thuê xe), hay muốn chạy trước **PR-1 + PR-2 (Trip Detail)** rồi kiểm thử xong mới làm **PR-3 (AI Chat)**? *(Khuyến nghị: duyệt trọn kế hoạch 3 PR và triển khai tuần tự từng PR gọn gàng.)*
2. **Khi chuyến đi ≥ 2 ngày nhưng chưa có thẻ khách sạn nào trong Lịch trình**: Bạn có muốn hiển thị 1 dòng gợi ý gọn ở đầu Ngày 1 (`🏨 Chưa có nơi ở — Xem khách sạn đặt trực tiếp`) hay chỉ hiển thị gợi ý khi trong lịch trình đã có thẻ khách sạn tham khảo + ở tab `Đơn đặt`/`Ý tưởng`? *(Khuyến nghị: có hiện 1 dòng gọn ở đầu Ngày 1 và có nút ẩn, vì đây là trường hợp khách dễ quên đặt chỗ ở nhất.)*

---

## 9. Verification & Review Record

### 9.1 Implemented Summary (PR-1, PR-2, PR-3)
- **PR-1 (`services/trip-service`)**:
  - Created `BudgetFitTier`, `PartnerHotelRecommendationDto`, `PartnerRentalRecommendationDto`, `TripPartnerRecommendationsResponse`.
  - Implemented `TripPartnerRecommendationService` with membership/ownership anti-IDOR check (404 on unauthorized/archived trip), diacritic-folded destination filtering (`ListingTextSearchSupport`), strict `acceptingNew && hasDirectInventory` gating, bulk `hotel_inventory` trip-date check, `RentalItemDto` stock check, deterministic `BudgetFitTier` classification + ceiling rejection, and 0–100 deterministic scoring.
  - Added `GET /api/trips/{tripId}/partner-recommendations` in `TripController`.
  - Added `TripPartnerRecommendationServiceTest`.
- **PR-2 (`apps/web/tripsense` — Trip Detail UX)**:
  - Added `getTripPartnerRecommendations`, `useTripPartnerRecommendations` (with `BOOKING_ACTIVITY_CHANGED_EVENT` reactivity and batch hotel photo hydration via `place-service`), and 5 non-PII GA4 funnel events in `src/lib/analytics.ts`.
  - Extended `RentalReservationDialog` with optional `defaultPickupAt` & `defaultReturnAt` auto-fill props.
  - Built `PartnerHotelAlternativesDialog` and `PartnerRentalPickerDialog` (All / Motorbikes / Cars filter).
  - Integrated subtle 1-line Hotel Alternative Strip (with 1-click swap via `PATCH` optimistic locking), Day 1 missing-stay hint banner (dismissible), and Compact Rental Mobility Strip (dismissible, with route distance hint) into `MindtripItineraryView`.
  - Upgraded `TripBookingsPanel` with Booking Readiness Checklist for missing Stay & Mobility (inline direct booking dialogs; auto-hides once booked) and `TripIdeasPanel` with `"Direct booking in [Destination]"` Hotels/Rentals shelf.
  - Wired both `TripDetailScreen` (`/trips/[tripId]`) and `TripDetailPanel` (`/ai-planner`); added 47 EN/VI i18n keys under `trip.partnerRecs.*`.
- **PR-3 (`services/ai-service` + `apps/web/tripsense` Chat UI)**:
  - Implemented `searchPartnerStaysAndRentals` tool (`services/ai-service/src/ai/tools/search-partner-services.ts`) querying `trip-service` `/api/public/hotels` & `/api/public/rentals?onlyAccepting=true` over REST, registered in `routes/chat.ts`, and added honest-itinerary guardrails in `ai/prompts.ts`.
  - Built `PartnerServiceCards` carousel (`apps/web/tripsense/src/components/chat/partner-service-cards.tsx`) wired into `message.tsx`, `messages.tsx`, and `shell.tsx` with `tripPreferences` auto-fill and 1-click `Use as stay` into `activeTrip`.

### 9.2 Automated Verification Results (Observed 2026-12-06)
- `cd services/trip-service && ./mvnw test -Dtest=TripPartnerRecommendationServiceTest,BookableTripStayServiceTest`: **PASS — 7/7 tests passed** (0 failures, 0 errors).
- `cd services/ai-service && npm test`: **PASS — 75/75 tests passed** (`tsc` build clean + includes `search-partner-services.test.js`).
- `git diff --check`: **PASS**.
- `cd apps/web/tripsense && npm run i18n:sort && npm run i18n:check`: **PASS** (EN/VI schema parity & A → Z order, 0 missing keys).
- `cd apps/web/tripsense && npm run type-check`: **PASS** (0 errors).
- `npx eslint` on all new & modified Phase/PR files: **PASS** (0 errors, 0 warnings on new files; 0 errors with `--quiet` on existing screens).
- `npx vitest run src/app/__tests__/typography-contract.test.ts src/lib/__tests__/analytics.test.ts src/features/trip-management/ src/components/chat/__tests__/trip-detail-panel.test.tsx src/components/chat/__tests__/partner-service-cards.test.tsx src/components/chat/__tests__/chat-header-budget-locale.test.tsx`: **PASS — 23/23 files passed, 101/101 tests passed**.
- `npx vitest run src/features/partner/__tests__/`: **PASS — 7/7 files passed, 32/32 tests passed**.

### 9.3 Review Summary (Architecture / Database / Security / PR)
- **Architecture**: Strict service boundaries preserved (`ai-service` queries `trip-service` only over HTTP REST; zero cross-service DB queries; zero new microservices; zero Gateway route changes). Restaurants remain cleanly deferred out of scope.
- **Database**: Zero schema changes and zero Flyway migrations required.
- **Security & Trust**: Anti-IDOR membership check (404 on unauthorized/archived trip), strict partner `acceptingNew && hasDirectInventory` gating, `publicContactConsent` preserved, optimistic locking (`version` + `expectedTripRevision`) on 1-click hotel swap, zero-leak error handling via `getSafeErrorMessage`, non-PII GA4 funnel events only.
- **UI/UX**: Zero hardcoded hex colors, zero `< 11px` font sizes, 100% EN/VI i18n, zero-supply graceful silence verified by unit tests.

---

```text
STATUS: DONE
```
