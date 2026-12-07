# Đường đi của từng thành viên tới cờ tập trung (web + mobile) — Specification & Implementation Plan

**Trạng thái:** `APPROVED` — Phase 1–4 và Phase 6 (tìm địa chỉ cho cờ) đã làm xong và qua test; Phase 5 (chạy thử hai thiết bị, deploy) đang chờ.
**Nhánh:** `nhiby/feature/group-live-routes` (tách từ `dev` sau khi `group-live-location` đã merge)
**Phụ thuộc:** [group-live-location](./group-live-location.md) — dùng lại phiên chia sẻ, vị trí, cờ và bộ tính quãng đường đã có.

---

## 0. Bảng phase để kiểm

| Phase | Việc | Chạm vào | Kiểm chứng chính |
| --- | --- | --- | --- |
| 0 | Chốt luật chọn đường và hạn mức gọi MapVina | Tài liệu | Bạn duyệt mục 6 |
| 1 | `place-service`: endpoint nội bộ trả hình dạng đường đi | `place-service` (thêm file mới) | Test đơn vị + gọi thật MapVina |
| 2 | `trip-service`: tính, lưu đệm và trả đường đi từng người | `trip-service` (thêm file mới) | Test đơn vị, Redis, giới hạn gọi |
| 3 | Web: vẽ đường đi trên bản đồ nhóm | `apps/web/tripsense` | Test + xem bằng mắt |
| 4 | Mobile: vẽ đường đi trên bản đồ nhóm | `apps/mobile/tripsense` | Test + chạy trên máy thật |
| 5 | Kiểm chứng, demo, kế hoạch deploy | Tài liệu | Chạy thử hai thiết bị |

### Cam kết không ảnh hưởng luồng hiện tại

- **Không sửa** hợp đồng `GET /api/trips/{tripId}/live-location` và các endpoint cũ. Chỉ **thêm** một endpoint mới.
- **Không đụng** `ai-service`, `user-service`, `social-service`, gateway. Chỉ thêm file mới trong `place-service` và `trip-service`.
- Không có bảng SQL, không có migration. Chỉ thêm khóa Redis có hạn dùng.
- Có cờ tắt riêng: tắt đi là bản đồ nhóm quay về đúng hành vi hiện tại (chấm và mũi tên, không có đường).
- Hỏng một bước thì rơi về mức thấp hơn, không làm hỏng màn hình: MapVina lỗi → nét đứt thẳng "ước tính"; endpoint mới lỗi → không vẽ đường, phần còn lại vẫn chạy.

---

## 1. Goal & Requirements

### 1.1 Mục tiêu

Sau khi có người cắm cờ tập trung, bản đồ nhóm hiện **đường đi thật từ vị trí của từng thành viên tới cờ**, mỗi đường mang màu của người đó, để cả nhóm thấy ai đang đi hướng nào, còn bao xa. Hiện chỉ có chấm, tên và mũi tên di chuyển.

### 1.2 Luồng người dùng

1. Một thành viên cắm cờ và chọn phương tiện (đi bộ, xe máy, ô tô) — như hiện tại.
2. Mỗi thành viên **đang chia sẻ vị trí** có một đường màu nối từ chỗ họ tới cờ; đường **ngắn dần** khi họ tiến lại gần.
3. Bấm một người trong danh sách (hoặc chấm của họ) để **làm nổi** đường của người đó; các đường khác mờ đi. Có công tắc ẩn hoặc hiện tất cả đường.
4. Thông tin đi kèm (khoảng cách, thời gian) lấy **từ chính đường đang vẽ**, nên con số và đường luôn khớp nhau.
5. Không tính được đường (MapVina lỗi hoặc điểm nằm ngoài mạng đường): vẽ **nét đứt thẳng** tới cờ, ghi "ước tính".

### 1.3 Phạm vi

**Có:** đường đi từ mỗi người tới cờ trên web và mobile; tự cập nhật khi người đó di chuyển; làm nổi một người; rơi về nét đứt khi lỗi.

**Không có (chủ đích):** chỉ dẫn từng chặn rẽ; tìm điểm gặp nhau tối ưu cho cả nhóm; đi qua nhiều điểm; chọn ô tô, xe máy thay mặt người khác; lưu lịch sử đường đã đi; thông báo đẩy (vẫn là Phase 6 của tính năng cũ); đường đi khi **không** có cờ.

### 1.4 Acceptance Criteria

**Phase 1 (`place-service`)**
- [x] Endpoint nội bộ nhận một điểm đi, một điểm đến, phương tiện; trả đường đi đã chọn, khoảng cách, thời gian.
- [x] Chọn đường theo luật ở mục 6.1; đường trả về tối đa 80 điểm, 5 chữ số thập phân.
- [x] Lỗi MapVina không làm service sập; trả mã lỗi rõ ràng, không lộ khóa.
- [x] Gateway vẫn chặn `/api/places/internal/**` từ bên ngoài.

**Phase 2 (`trip-service`)**
- [x] `GET /api/trips/{tripId}/live-location/routes` chỉ cho thành viên; không nhận `userId` từ client.
- [x] Mỗi thành viên đang chia sẻ có đường tối đa một lần tính mỗi 45 giây, trừ khi đi lệch xa hoặc cờ mới.
- [x] Tổng số lần gọi MapVina của một chuyến không vượt 30 lần mỗi phút; vượt thì giữ đường cũ.
- [x] Người dừng chia sẻ, rời chuyến hoặc mất tín hiệu thì **không còn đường** (đường biến mất theo `memberKey`).
- [x] Cờ bị xóa hoặc hết hạn thì mọi đường biến mất.
- [x] Cờ tắt thì endpoint trả `404 FEATURE_DISABLED`; các endpoint cũ không đổi.

**Phase 3 (web)**
- [x] Vẽ đường màu theo thành viên (viền trắng để đọc được trên mọi nền), thứ tự lớp dưới chấm và cờ.
- [x] Bấm người nào, đường người đó nổi lên; có công tắc ẩn hoặc hiện tất cả.
- [x] Đường tự cắt ngắn theo vị trí hiện tại của người đó giữa hai lần cập nhật.
- [x] Nét đứt có nhãn "ước tính" khi không có đường thật.
- [x] Chuỗi chữ ở i18n `trip.liveLocation.routes.*`; đủ `vi` và `en`; qua `i18n:check`, hợp đồng kiểu chữ và hướng dẫn xử lý lỗi không lộ.

**Phase 4 (mobile)**
- [x] Tương tự web trên bản đồ MapLibre; màu khớp bảng màu hiện có.
- [x] Chuỗi ở `app_vi.arb` và `app_en.arb`; test bản đồ giả vẫn chạy.

**Phase 5**
- [ ] Chạy thử hai thiết bị, đường dịch theo khi di chuyển; tắt cờ cấu hình thì về đúng như trước.

---

### 1.5 Bổ sung theo yêu cầu thêm: tên hiển thị

- Người dùng hiện tại luôn hiện là **"Bạn"** (danh sách, nhãn trên bản đồ, banner cờ).
- Người khác hiện **tên họ đã nhập khi hoàn tất onboarding** (tên trong hồ sơ, do `user-service` trả qua danh sách thành viên chuyến đi).
- Người chưa nhập tên: `user-service` tự đặt tên giả `TripSense traveler XXXXXXXX`. Tên giả này **không hiện ra**; thay bằng "Thành viên" (web và app dùng cùng một quy tắc `chosenName`).
- Không đổi `user-service` hay `trip-service`.

---

### 1.6 Bổ sung theo yêu cầu thêm: tìm địa chỉ cho cờ và làm lại thẻ cờ

**Vấn đề:** chọn điểm cờ chỉ bằng cách chạm bản đồ thì chậm và không chính xác; thẻ "Cờ tập trung" trên app xếp nút lệch nhau.

**Làm:**
- Ô tìm kiếm ngay trong form cắm cờ (web và app): gõ số nhà, tên đường hoặc tên nơi, chọn một gợi ý thì điểm cờ nhảy tới đúng tọa độ, tên cờ lấy từ gợi ý (có thể sửa).
- `place-service` thêm hai endpoint **cần đăng nhập** dùng MapVina (khóa vẫn chỉ ở backend):
  - `GET /api/places/address/suggestions?q=&lat=&lng=` → tối đa 6 gợi ý `{ placeId, title, address }`.
  - `GET /api/places/address/resolve?placeId=` → `{ placeId, title, address, lat, lng }`.
- Thẻ cờ gọn lại: nút xóa là biểu tượng ở góc, hai nút còn lại cùng chiều rộng, nút ẩn hoặc hiện đường đi là công tắc rõ ràng.

**Không đổi:** `trip-service` (tên cờ vẫn là nhãn ≤ 60 ký tự đã có), `ai-service`, các endpoint cũ. Không dùng `/api/places/search` và `/autocomplete` hiện có vì chúng dựa vào ZioMap (hết hạn mức) và DB địa điểm.

**Rủi ro và cách giảm:** gọi MapVina tốn hạn mức, nên chỉ người đã đăng nhập mới gọi được, từ khóa tối thiểu 3 ký tự, client chờ 350 ms sau khi ngừng gõ, tối đa 6 kết quả; `placeId` được kiểm tra định dạng trước khi gửi đi; khóa và tọa độ không nằm trong log.

---

## 2. Architecture & Service Boundaries

### 2.1 Luồng dữ liệu

```text
[Client]  GET /live-location/routes   (chỉ khi có cờ, hỏi mỗi 15 giây)
    |
[trip-service]  RoutePathService
    |  với mỗi thành viên đang chia sẻ:
    |    đường đã có trong Redis còn mới và người đó chưa đi lệch?  -> dùng lại
    |    còn lại, nếu chưa hết ngân sách 30 lần/phút              -> gọi place-service
    v
[place-service]  /api/places/internal/route   -> MapVina  route/v1/{walk|moto|car}/...
```

### 2.2 Chủ sở hữu và giao tiếp

| Việc | Chủ sở hữu | Cách gọi |
| --- | --- | --- |
| Gọi MapVina, chọn đường, rút gọn điểm | `place-service` (đã có kho khóa `MAPVINA`) | Endpoint nội bộ mới |
| Biết ai đang chia sẻ, cờ ở đâu, ngân sách gọi, lưu đệm | `trip-service` | Redis (đã có) |
| Vẽ | web, mobile | Đọc `GET .../routes` |

Không có gọi chéo cơ sở dữ liệu; `trip-service` chỉ gửi **tọa độ** sang `place-service`, như bộ tính quãng đường hiện tại.

### 2.3 Đối chiếu nguyên tắc kiến trúc

- Lưu lượng công khai đi qua Gateway; endpoint nội bộ vẫn bị Gateway chặn.
- Mỗi service giữ dữ liệu của mình; không tạo quan hệ JPA chéo service.
- Không thêm microservice; không dùng Kafka (không cần bất đồng bộ).
- Gọi đồng bộ vì người dùng cần thấy đường ngay; có hạn chờ và lưu đệm để không chặn.
- Khóa MapVina chỉ nằm ở backend.

### 2.4 Vì sao thêm endpoint mới thay vì nhét vào `GET /live-location`

Đường đi nặng hơn nhiều so với một chấm: ước tính 10 người × 80 điểm ≈ 12–25 KB. Nhét vào ảnh chụp 5 giây một lần sẽ làm mọi lượt hỏi nặng thêm dù đường chỉ đổi mỗi vài chục giây. Tách riêng thì:
- Hợp đồng cũ **giữ nguyên**, không có nguy cơ làm vỡ app đang cài.
- Hỏi chậm hơn (15 giây), chỉ khi có cờ.
- Client cũ bỏ qua endpoint mới mà không lỗi.

### 2.5 Chi phí và hạn mức MapVina

Mỗi đường là một lần gọi (khác ma trận gọi một lần cho cả nhóm). Ước tính: 10 người chia sẻ, mỗi 45 giây tính lại ≈ **13 lần/phút**. Trần cứng **30 lần/phút/chuyến** và trần chung toàn hệ thống cấu hình được. Khi chạm trần, giữ đường cũ chứ không vẽ lỗi.

**Cần xác nhận với người giữ khóa (không chặn Phase 0–2):** khóa MapVina trên server thật có bật `route/v1` và hạn mức bao nhiêu mỗi ngày. Đã gọi thử từ máy cục bộ, `walk`, `moto`, `car` đều trả HTTP 200 kèm đường đi và phương án thay thế.

---

## 3. API & Event Contracts

### 3.1 REST (mới)

| Method | Path | Quyền | Mô tả |
| --- | --- | --- | --- |
| `GET` | `/api/trips/{tripId}/live-location/routes` | Thành viên | Đường đi của từng người đang chia sẻ tới cờ hiện tại |

Bọc trong khung chuẩn `{ success, message, data, timestamp }`; dưới đây chỉ ghi `data`.

```json
{
  "serverTime": "2026-12-06T11:31:05Z",
  "meetupId": "uuid",
  "mode": "moto",
  "routes": [
    {
      "userId": "uuid",
      "source": "ROUTE",                    // ROUTE | ESTIMATE
      "distanceM": 1335,
      "durationS": 253,
      "computedAt": "2026-12-06T11:31:00Z",
      "originLat": 16.0678, "originLng": 108.2208,   // điểm xuất phát lúc tính
      "path": [[108.22099, 16.06778], [108.22102, 16.06807]]   // [lng, lat]; null khi ESTIMATE
    }
  ]
}
```

- `ESTIMATE`: `path` là `null`, client tự vẽ nét đứt thẳng; `distanceM`, `durationS` là ước tính như hiện nay.
- Không có cờ: trả `routes: []` và `meetupId: null`.

| HTTP | Code | Khi nào |
| --- | --- | --- |
| 404 | `TRIP_NOT_FOUND` | Không là thành viên, chuyến không tồn tại hoặc đã `ARCHIVED` |
| 404 | `FEATURE_DISABLED` | Cờ cấu hình tắt |
| 503 | `LIVE_LOCATION_UNAVAILABLE` | Redis không dùng được |

### 3.2 Hợp đồng nội bộ

`place-service` — `POST /api/places/internal/route` (cùng cơ chế xác thực nội bộ với endpoint ma trận hiện có):

```json
// Request
{ "profile": "moto", "origin": {"lat": 16.0678, "lng": 108.2208}, "destination": {"lat": 16.061, "lng": 108.225} }
// Response 200
{ "distanceM": 1335, "durationS": 253, "path": [[108.22099,16.06778], ...], "alternativesConsidered": 2 }
// 422 điểm không gần mạng đường; 503 MAPVINA_UNAVAILABLE; 429 MAPVINA_RATE_LIMITED
```

### 3.3 Kafka

Không có.

---

## 4. Data Model & Migrations

**Không có bảng SQL, không có migration.** Chỉ Redis.

| Khóa Redis | Giá trị | TTL |
| --- | --- | --- |
| `trip:{tripId}:live:route:{memberKey}` | `{ meetupId, mode, originLat, originLng, distanceM, durationS, path, computedAt }` | 120 giây |
| `trip:{tripId}:live:routebudget:{minute}` | số lần đã gọi trong phút đó | 90 giây |

`memberKey` dùng đúng quy ước của tính năng cũ (`"owner"` hoặc id thành viên), nên người rời, bị xóa hoặc vào lại tự biến mất khỏi kết quả mà không cần móc vào mã cũ.

**Hoàn tác:** đặt cờ `tripsense.trip.route-paths.enabled=false` rồi khởi động lại `trip-service`; khóa Redis tự hết hạn trong 2 phút.

---

## 5. Security & Trust Boundaries

| Mối nguy | Cách chặn |
| --- | --- |
| IDOR: xem đường của chuyến không thuộc về mình | Kiểm tra thành viên như các endpoint cũ; không là thành viên thì `404 TRIP_NOT_FOUND` |
| Giả `userId` | `userId` lấy từ `CurrentUserProvider`, không nhận từ client |
| Lộ đường người khác khi họ đã dừng chia sẻ | Chỉ trả đường của người **đang** chia sẻ; dừng chia sẻ hoặc hết phiên thì xóa đường |
| Lộ khóa MapVina | Khóa chỉ ở `place-service`; không có trong phản hồi, log, hay client |
| Lạm dụng để đốt hạn mức MapVina | Ngân sách 30 lần/phút/chuyến, giới hạn số người được vẽ, lưu đệm |
| Tọa độ gửi cho bên thứ ba | Như ma trận hiện tại: chỉ tọa độ, không gửi tên hay mã người dùng |
| Phản hồi lỗi rò thông tin | Mã lỗi ổn định, thông điệp chung; log không in tọa độ chính xác |
| Dữ liệu từ MapVina bị bóp méo | Kiểm tra kiểu và miền của từng số; hạn chế số điểm; bỏ qua phần tử sai |
| Giao diện | Chỉ vẽ bằng thuộc tính bản đồ, không chèn chuỗi người dùng vào HTML |

Đường đi suy ra từ vị trí mà thành viên đã **chủ động chia sẻ** cho nhóm, nên không mở rộng ai được thấy gì; thêm một lớp thông tin ("đang đi hướng nào") nhưng cùng tập người xem.

---

## 6. Devil's Advocate & Technical Trade-offs

### 6.1 Luật chọn "đường tối ưu và ngắn nhất"

MapVina trả đường chính (nhanh nhất) và thường kèm một phương án thay thế. Đề xuất luật cố định, dễ kiểm thử:

1. Gom đường chính và các phương án thay thế.
2. Chọn đường **thời gian ngắn nhất**.
3. Nếu hai đường chênh thời gian dưới 5% thì chọn đường **ngắn hơn về mét**.

Lý do: người đi xe máy hay ô tô quan tâm tới thời gian tới cờ; đi bộ thì hai tiêu chí gần như trùng. Không tự tính thuật toán định tuyến riêng. Muốn đổi thành "ngắn nhất theo mét" chỉ cần đổi luật này.

### 6.2 Đánh đổi

| Quyết định | Lựa chọn khác | Vì sao chọn vậy |
| --- | --- | --- |
| Endpoint riêng, hỏi 15 giây | Nhét vào snapshot 5 giây | Giữ hợp đồng cũ, nhẹ hơn nhiều |
| Mỗi người một lần gọi `route` | Ma trận một lần | Ma trận không trả hình dạng đường |
| Cắt ngắn đường ở client | Server tính lại mỗi 5 giây | Mượt, không đốt hạn mức |
| Số liệu lấy từ chính đường đang vẽ | Giữ số từ ma trận | Con số khớp đường, không mâu thuẫn |
| Trần 30 lần/phút/chuyến | Không trần | Bảo vệ hạn mức, hỏng thì giữ đường cũ |
| Bỏ ESTIMATE thành nét đứt | Ẩn khi lỗi | Người dùng vẫn biết hướng; có nhãn "ước tính" |

### 6.3 Rủi ro

- **Hết hạn mức MapVina:** tính năng rơi về nét đứt, không lỗi. Có thể bỏ ngân sách xuống khi cần.
- **Đường tính xong thì người đã đi tiếp:** tính lại khi đi lệch xa hơn 80 m hoặc đã quá 45 giây; giữa hai lần client cắt ngắn đường theo vị trí hiện tại.
- **Điện thoại tới gần cờ:** dưới 30 m coi như đã tới; không gọi MapVina nữa, ẩn đường người đó.
- **Nhiều người lệch cùng lúc (đua gọi):** khóa làm mới `SET NX` theo người, như bộ ETA hiện có.
- **GPS nhiễu trong nhà:** bỏ qua vị trí có `accuracyM` lớn hơn 150 m khi quyết định tính lại.

### 6.4 Câu hỏi cần bạn xác nhận

1. Đồng ý luật 6.1 (nhanh nhất, chênh dưới 5% thì chọn ngắn hơn)?
2. Số người tối đa vẽ đường cùng lúc: đề xuất 10 (chuyến lớn hơn chỉ vẽ 10 người gần cờ nhất, còn lại vẫn có chấm).
3. Khóa MapVina trên server thật đã bật `route/v1` chưa? (Không chặn việc làm cục bộ.)

---

## 7. Phased Implementation Tasks & Verification

### Phase 0: Chốt luật và hạn mức
- [x] Bạn duyệt mục 6.1 và 6.4.

### Phase 1: `place-service` — endpoint trả đường đi
- [x] `RouteDirectionsService`: gọi `route/v1/{profile}/{lng,lat;lng,lat}?overview=full&geometries=geojson&alternatives=true`, chọn đường theo 6.1, rút gọn còn tối đa 80 điểm (Douglas–Peucker), làm tròn 5 chữ số.
- [x] `InternalRouteController`: `POST /api/places/internal/route`, cùng cách xác thực nội bộ với endpoint ma trận.
- [x] Test đơn vị: chọn đường, hòa 5%, rút gọn, dữ liệu sai, lỗi 4xx/5xx, khóa không lộ.

### Phase 2: `trip-service` — tính, đệm và trả đường
- [x] `RoutePathService`: điều kiện tính lại (cờ mới, quá 45 giây, lệch quá 80 m), ngân sách 30 lần/phút, giữ đường cũ khi lỗi, rơi về ESTIMATE, gần cờ dưới 30 m thì bỏ.
- [x] `RoutePathClient` gọi `place-service`; `GET .../live-location/routes` trong `LiveLocationController` hoặc một controller mới cùng gói.
- [x] Cờ cấu hình `tripsense.trip.route-paths.enabled` (mặc định bật), giới hạn người vẽ.
- [x] Test: dịch vụ, Redis, quyền truy cập, cờ tắt, hạn mức, người dừng chia sẻ.

### Phase 3: Web
- [x] Dịch vụ + hook hỏi 15 giây khi có cờ; lớp vẽ đường (viền trắng + màu thành viên), làm nổi một người, công tắc ẩn hoặc hiện, cắt ngắn theo vị trí.
- [x] i18n `vi` và `en`, kiểu chữ theo hợp đồng, lỗi không lộ; test đơn vị cho phần cắt ngắn và chọn nét.

### Phase 4: Mobile
- [x] Repository + controller hỏi 15 giây; lớp đường MapLibre; làm nổi một người; chuỗi `vi` và `en`; test với bản đồ giả.

### Phase 6: Tìm địa chỉ cho cờ và làm lại thẻ cờ
- [x] `place-service`: `AddressSearchService` + `AddressSearchController` (cần đăng nhập) + test.
- [x] Web: ô tìm kiếm trong form cắm cờ, thẻ cờ gọn lại, i18n `vi` và `en`, test.
- [x] Mobile: ô tìm kiếm trong form cắm cờ, thẻ cờ gọn lại, chuỗi `vi` và `en`, test.

### Phase 5: Kiểm chứng
- [ ] Chạy thử hai thiết bị cục bộ; đối chiếu số liệu đường với số trong danh sách.
- [ ] Tắt cờ cấu hình: màn hình về đúng như bản trước.
- [ ] Kế hoạch deploy: không cần cấu hình mới ngoài xác nhận khóa MapVina.

### Verification Commands

```text
# Backend
./mvnw -pl services/place-service test
./mvnw -pl services/trip-service test        # 8 test tích hợp cần Docker là lỗi sẵn có

# Web (trong apps/web/tripsense)
npx tsc --noEmit ; npx eslint src/features/trip-live-location ; npx vitest run src/features/trip-live-location

# Mobile (trong apps/mobile/tripsense)
flutter analyze ; flutter test test/features/live_location
```

---

## Human Approval Gate

`APPROVED` — bạn đã duyệt ("Duyệt, làm đi").

---

## Sửa sau khi dùng thử (2026-12-07)

- **Đường đi vẽ thẳng trên server:** `deploy/docker-compose.prod.yml` không truyền `MAPVINA_API_KEY` cho `place-service`, nên mọi thành viên rơi về `ESTIMATE`. Nay lấy theo thứ tự `MAPVINA_API_KEY`, `NEXT_PUBLIC_MAPVINA_API_KEY` trong `.env` của VPS, rồi GitHub secret của web (qua `MAPVINA_BUILD_KEY` ở bước deploy).
- **Đường `ESTIMATE`** (thay mô tả "nét đứt" ở trên): không vẽ gì (đoạn thẳng đi xuyên nhà, sông gây hiểu nhầm); chỉ thông báo tên người chưa có đường và tự thử lại. Compose cục bộ cũng truyền khóa MapVina cho `place-service`.
- **Công tắc ẩn đường** (thay mục 1.2 bước 3): chỉ ẩn đường của chính mình.
- **Tên thành viên:** tên đã đặt, rồi phần trước `@` của email, rồi tên hệ thống sinh, cuối cùng là "Thành viên XXXX".
- **Giao diện:** bản đồ làm trung tâm; thời gian tới cờ nằm bên phải mỗi người; thêm "Xem cả nhóm" và "Đi theo tôi"; kéo bản đồ bằng tay thì ngừng bám theo.
