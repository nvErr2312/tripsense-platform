# MapVina API Key Validation & Auto-Rotation — Specification & Implementation Plan

`STATUS: DONE`

- **Owner Service**: `services/place-service`
- **Affected Components**: `services/place-service` (existing Admin API & MapVina callers; no frontend or gateway contract changes required)
- **Created Date**: 2026-12-07
- **Target PR Boundaries**:
  - Phase 1: `ApiKeyPoolService` MapVina validation, initial seeding parity, fallback parity & secret redaction + unit tests
  - Phase 2: Shared `MapVinaApiExecutor` with auto-rotation, 1x retry, success accounting & integration across all 4 MapVina services + unit tests

---

## 1. Goal & Requirements

### 1.1 Problem Statement & User Goal
Admin quản lý khóa nhà cung cấp tại màn hình **Quản lý Token Pool & Tự động xoay vòng** (`/admin/settings` -> tab **MapVina API**) đang gặp 2 lỗ hổng kỹ thuật trong `services/place-service`:

1. **Nút "Kiểm tra" luôn báo lỗi giả và vô hiệu hóa key MapVina hợp lệ**:
   - `ApiKeyPoolService.validateKeyWithDetails(...)` hiện chỉ có nhánh kiểm tra cho `ZIOMAP`, `GEMINI`, `OPENAI`, `GOOGLE_MAPS`, **thiếu hoàn toàn nhánh `MAPVINA`**.
   - Mỗi lần Admin bấm **"Kiểm tra"** (`POST /api/places/admin/keys/{id}/test`) hoặc kích hoạt lại 1 key `INVALID`, hệ thống rơi thẳng xuống nhánh mặc định `"Phản hồi không xác định từ nhà cung cấp"` và ghi đè trạng thái key sang `EXHAUSTED` ("Hết hạn mức").
   - Do cơ chế fail-closed (`getActiveKey` trả `null` khi pool có key nhưng không có key nào `ACTIVE`/`INACTIVE`), toàn bộ tính năng MapVina bị ngắt (`503 MAPVINA_UNAVAILABLE`) ngay cả khi key vẫn còn quota.
2. **Toàn bộ 4 service gọi MapVina chưa gắn cơ chế Auto-Rotation, Retry & đếm thành công**:
   - `AddressSearchService`, `RouteMatrixService`, `RouteDirectionsService`, và `AdminPlaceReverseGeocodeService` chỉ đọc `getActiveKey(MAPVINA)` một lần duy nhất.
   - Khi MapVina trả về HTTP `429`, `401/403`, hoặc JSON body `status: "OVER_QUERY_LIMIT"` / `"REQUEST_DENIED"`, các service này **không gọi `markExhaustedAndRotate(...)`**, **không retry với key dự phòng kế tiếp**, và khi gọi thành công cũng **không gọi `recordSuccess(...)`** (khiến cột "Đã xử lý thành công" luôn là `0` và "Lần dùng cuối" luôn là "Chưa sử dụng").

### 1.2 User & System Flows
1. **Admin kiểm tra key MapVina ("Kiểm tra")**:
   - Admin chọn tab `MAPVINA` và bấm **"Kiểm tra"** trên 1 key -> Gateway chuyển tới `POST /api/places/admin/keys/{id}/test`.
   - `ApiKeyPoolService` giải mã key, gọi endpoint thật của MapVina (`GET https://maps.mapvina.com/api/v2/place/autocomplete/json?input=Da+Nang&new_admin=true&key=...`) qua `mapVinaRestClient` (khóa host HTTPS + timeout cấu hình sẵn).
   - Nếu MapVina trả HTTP `2xx` và JSON `status` là `"OK"` hoặc `"ZERO_RESULTS"` -> xác nhận `valid: true`; nếu key trước đó bị `EXHAUSTED`/`INVALID`, tự chuyển về `INACTIVE` (sẵn sàng kích hoạt/xoay vòng) và xóa `failureReason`.
   - Nếu HTTP `429` hoặc JSON `status == "OVER_QUERY_LIMIT"` (hoặc `401/403`/`REQUEST_DENIED` chứa dấu hiệu quota) -> đánh dấu `EXHAUSTED`.
   - Nếu HTTP `401/403` hoặc JSON `status == "REQUEST_DENIED"` (không có dấu hiệu quota) -> đánh dấu `INVALID`.
   - Nếu lỗi mạng hoặc HTTP `5xx` tạm thời từ phía MapVina -> trả `valid: false` kèm lý do đã ẩn key, **giữ nguyên trạng thái hiện tại của key** (`suggestedStatus = null`) để không tự tay giết key đang sống.
2. **Tự động xoay vòng khi chạy thực tế (Runtime Auto-Rotation + 1x Retry)**:
   - Một request tới `AddressSearchService`, `RouteMatrixService`, `RouteDirectionsService`, hoặc `AdminPlaceReverseGeocodeService` lấy key `ACTIVE` hiện tại qua `MapVinaApiExecutor`.
   - Nếu MapVina trả lỗi quota (`429` / `OVER_QUERY_LIMIT` / quota signal) hoặc lỗi auth (`401` / `403` / `REQUEST_DENIED`):
     - `MapVinaApiExecutor` gọi `keyPool.markExhaustedAndRotate(MAPVINA, failedKey, failureStatus, safeReason)` (có bảo vệ chống thundering herd bằng khóa `synchronized` + so sánh `keyHash`).
     - Nếu pool trả về một **key mới khác với các key đã thử trong request này** -> tự động retry đúng **1 lần** ngay trong request để người dùng nhận kết quả mượt mà không bị lỗi.
     - Nếu không còn key khả dụng khác (hoặc pool chỉ có 1 key bị recycle lại chính nó) -> dừng ngay, không retry vòng lặp, trả về lỗi domain an toàn (`429 MAPVINA_RATE_LIMITED` hoặc `503 MAPVINA_UNAVAILABLE`).
   - Khi MapVina trả kết quả nghiệp vụ hợp lệ (`OK`, `ZERO_RESULTS`, `NOT_FOUND`, `Ok`, `NoRoute`, `NoSegment`) -> gọi `keyPool.recordSuccess(MAPVINA, usedKey)` để cập nhật `successCount` và `lastUsedAt`.
3. **Khởi tạo & Fallback khi pool rỗng**:
   - Khi `place-service` khởi động (`seedInitialKeys`), nếu collection `api_key_pool` có **0 key** cho `MAPVINA` (`countByProvider(MAPVINA) == 0`) và biến môi trường `MAPVINA_API_KEY` khác rỗng -> tự seed key đó ở trạng thái `ACTIVE` (giống `ZIOMAP`/`GEMINI`, nhưng an toàn hơn: không bao giờ resurrect nếu admin đã cấu hình/vô hiệu hóa key trong pool).

### 1.3 Scope Boundaries
- **In-Scope**:
  - Bổ sung nhánh kiểm tra `ApiKeyProvider.MAPVINA` trong `ApiKeyPoolService.validateKeyWithDetails(...)`.
  - Bổ sung seed khởi tạo (chỉ khi `countByProvider(MAPVINA) == 0`) và fallback env (chỉ khi `totalKeysInPool == 0`) cho `MAPVINA` trong `ApiKeyPoolService`.
  - Bổ sung làm sạch/che giấu query param `key=...` trong mọi chuỗi lỗi (`failureReason` & logs) của `ApiKeyPoolService` và `MapVinaApiExecutor`.
  - Tạo lớp dùng chung `MapVinaApiExecutor` (auto-rotation, retry tối đa 1 lần với key khác, đếm `recordSuccess`, không xoay vòng khi gặp `400 NoRoute`/`5xx`/timeout) và tích hợp vào cả 4 caller: `AddressSearchService`, `RouteMatrixService`, `RouteDirectionsService`, `AdminPlaceReverseGeocodeService`.
  - Unit tests đầy đủ cho `ApiKeyPoolService` và cả 4 service MapVina.
- **Out-of-Scope**:
  - Không thay đổi key public phía trình duyệt/mobile (`NEXT_PUBLIC_MAPVINA_API_KEY` dùng render vector tiles MapLibre GL).
  - Không thay đổi UI `TokenPoolCard` (UI đã hỗ trợ đầy đủ tab `MAPVINA`, trạng thái `ACTIVE`/`INACTIVE`/`DISABLED`/`EXHAUSTED`/`INVALID`, nút `Kích hoạt`, `Vô hiệu hóa`, `Kiểm tra`, `Đặt lại hạn mức`).
  - Không thêm endpoint mới, không đổi schema MongoDB, không thêm Kafka topic mới.

### 1.4 Acceptance Criteria
- [x] **AC-1**: Bấm **"Kiểm tra"** (`POST /api/places/admin/keys/{id}/test`) với key `MAPVINA` hợp lệ (MapVina trả HTTP 200 + `status: "OK"` hoặc `"ZERO_RESULTS"`) trả `valid: true`; nếu key đang ở `EXHAUSTED`/`INVALID` thì được phục hồi về `INACTIVE` và xóa `failureReason`.
- [x] **AC-2**: Bấm **"Kiểm tra"** với key `MAPVINA` bị từ chối (`401`/`403` không có dấu hiệu quota hoặc HTTP 200 + `status: "REQUEST_DENIED"`) trả `valid: false` và cập nhật trạng thái thành `INVALID`.
- [x] **AC-3**: Bấm **"Kiểm tra"** với key `MAPVINA` hết hạn mức (`429` hoặc HTTP 200 + `status: "OVER_QUERY_LIMIT"`) trả `valid: false` và cập nhật trạng thái thành `EXHAUSTED`.
- [x] **AC-4**: Bấm **"Kiểm tra"** khi MapVina lỗi mạng hoặc HTTP `5xx` trả `valid: false` nhưng **không** đổi trạng thái key sang `EXHAUSTED`/`INVALID`.
- [x] **AC-5**: Cả 4 service (`AddressSearchService`, `RouteMatrixService`, `RouteDirectionsService`, `AdminPlaceReverseGeocodeService`) tự động gọi `markExhaustedAndRotate(MAPVINA, ...)` và **retry đúng 1 lần** bằng key mới khi gặp `429`/`OVER_QUERY_LIMIT`/`401`/`403`/`REQUEST_DENIED`; nếu không có key mới khác, trả lỗi an toàn mà không lặp vô hạn.
- [x] **AC-6**: Khi 1 trong 4 service gọi MapVina thành công (kể cả `ZERO_RESULTS`, `NOT_FOUND`, `NoRoute`), `keyPool.recordSuccess(MAPVINA, usedKey)` được gọi và `successCount`/`lastUsedAt` tăng đúng trong Admin UI.
- [x] **AC-7**: Raw MapVina API key **không bao giờ** xuất hiện trong log, `failureReason` lưu trong MongoDB, hay phản hồi HTTP trả về client; cơ chế fail-closed được giữ nguyên khi toàn bộ key trong pool bị `DISABLED`/`INVALID`/`EXHAUSTED`.

---

## 2. Architecture & Service Boundaries

### 2.1 Interaction Diagram / Data Flow
```text
[Admin Web UI (TokenPoolCard)]
    -> POST /api/places/admin/keys/{id}/test (via API Gateway :8080)
    -> [place-service: ApiKeyPoolController]
    -> [ApiKeyPoolService.validateKeyWithDetails(MAPVINA, rawKey)]
    -> [mapVinaRestClient (HTTPS https://maps.mapvina.com only)]
    -> MapVina /api/v2/place/autocomplete/json

[Web / Mobile / Trip / Admin Clients]
    -> /api/places/addresses/** | /api/places/routes/** | /api/places/admin/reverse-geocode
    -> [AddressSearchService | RouteMatrixService | RouteDirectionsService | AdminPlaceReverseGeocodeService]
    -> [MapVinaApiExecutor]  <-->  [ApiKeyPoolService (MongoDB api_key_pool + in-memory cache)]
    -> [mapVinaRestClient]   --->  MapVina APIs
       - On 429 / OVER_QUERY_LIMIT -> markExhaustedAndRotate(EXHAUSTED) -> retry 1x if distinct key
       - On 401 / 403 / REQUEST_DENIED -> markExhaustedAndRotate(INVALID or EXHAUSTED) -> retry 1x if distinct key
       - On valid response -> recordSuccess(MAPVINA, usedKey)
```

### 2.2 Service Ownership & Communication
| Component | Responsibility | Communication |
| --- | --- | --- |
| `services/place-service` (`ApiKeyPoolService`) | Sở hữu vòng đời key trong MongoDB `api_key_pool`, mã hóa AES-GCM, cache RAM, atomic switch, thundering-herd guard, kiểm tra key `MAPVINA`. | Synchronous Spring Service + MongoDB |
| `services/place-service` (`MapVinaApiExecutor`) | Thực thi lời gọi MapVina dùng chung: resolve key (fail-closed), phân loại lỗi HTTP & JSON body, xoay key + retry tối đa 1 lần, ghi nhận `recordSuccess`. | Internal Spring Component |
| `services/place-service` (`AddressSearchService`, `RouteMatrixService`, `RouteDirectionsService`, `AdminPlaceReverseGeocodeService`) | Nghiệp vụ tìm địa chỉ, distance matrix, chỉ đường OSRM, reverse geocode; ủy quyền thực thi HTTP & rotation cho `MapVinaApiExecutor`. | Internal callers |
| `services/api-gateway` | Không thay đổi; giữ nguyên routing & Admin RBAC cho `/api/places/admin/keys/**`. | Spring Cloud Gateway |

### 2.3 Architecture Guardrails Verification
- [x] Public traffic đi qua API Gateway.
- [x] `place-service` chỉ truy cập MongoDB riêng của mình (`api_key_pool`), tuyệt đối không query chéo DB.
- [x] Không tạo JPA relationship hay phụ thuộc chéo service.
- [x] Gọi đồng bộ tới MapVina vì mọi flow người dùng (tìm địa chỉ, vẽ đường, test key Admin) cần kết quả tức thời.
- [x] Toàn bộ key server-side giữ hoàn toàn phía backend, không bao giờ lộ ra client.

---

## 3. API & Event Contracts

### 3.1 REST Endpoints (Giữ nguyên 100% contract hiện có — Zero Breaking Change)
| Method | Gateway Path | Auth Required | Behavior Change |
| --- | --- | --- | --- |
| `POST` | `/api/places/admin/keys/{id}/test` | `Bearer JWT (ADMIN)` | Hỗ trợ kiểm tra thật cho `provider == MAPVINA` thay vì rơi vào lỗi mặc định `"Phản hồi không xác định từ nhà cung cấp"`. |
| `POST` | `/api/places/admin/keys/{id}/activate` | `Bearer JWT (ADMIN)` | Khi kích hoạt lại key `MAPVINA` đang ở `INVALID`, re-validate chạy đúng nhánh `MAPVINA`. |
| `GET` | `/api/places/admin/keys?provider=MAPVINA` | `Bearer JWT (ADMIN)` | Không đổi DTO; `successCount` và `lastUsedAt` giờ được cập nhật thực tế sau mỗi lời gọi MapVina thành công. |
| `GET` | `/api/places/addresses/suggest`, `/resolve`, `/api/places/routes/**`, `/api/places/admin/reverse-geocode` | Hiện hành | Không đổi request/response/error codes (`429 MAPVINA_RATE_LIMITED`, `503 MAPVINA_UNAVAILABLE`, `422 NO_ROUTE`), tự xoay key mượt khi key hiện tại lỗi. |

#### Response Contract của `POST /api/places/admin/keys/{id}/test` cho `MAPVINA`
```json
// 1. Key hợp lệ (MapVina 200 OK + status "OK" hoặc "ZERO_RESULTS")
{
  "success": true,
  "data": {
    "id": "uuid",
    "valid": true,
    "status": "ACTIVE", // hoặc "INACTIVE" nếu vừa phục hồi từ EXHAUSTED/INVALID
    "maskedKey": "762f42...71ab",
    "failureReason": ""
  }
}

// 2. Key hết hạn mức (HTTP 429 hoặc JSON status "OVER_QUERY_LIMIT")
{
  "success": true,
  "data": {
    "id": "uuid",
    "valid": false,
    "status": "EXHAUSTED",
    "maskedKey": "762f42...71ab",
    "failureReason": "429: Hết hạn mức truy vấn nhà cung cấp (Quota Exceeded)"
  }
}

// 3. Key sai / bị thu hồi (HTTP 401/403 hoặc JSON status "REQUEST_DENIED")
{
  "success": true,
  "data": {
    "id": "uuid",
    "valid": false,
    "status": "INVALID",
    "maskedKey": "762f42...71ab",
    "failureReason": "401/403: API Key không hợp lệ hoặc bị từ chối bởi nhà cung cấp"
  }
}
```

### 3.2 Kafka Event Specifications
- Không có Kafka event mới (vòng đời key thuộc phạm vi cục bộ trong `place-service`).

---

## 4. Data Model & Migrations

### 4.1 Schema Definition
Tái sử dụng hoàn toàn collection MongoDB `api_key_pool` (`ApiKeyPoolItem`) hiện có trong `services/place-service`:
- Các field sử dụng: `id`, `provider` (`ApiKeyProvider.MAPVINA`), `encryptedKey`, `keyHash`, `maskedKey`, `status`, `successCount`, `failureReason`, `lastUsedAt`, `exhaustedAt`, `createdAt`.
- Các index hiện có tiếp tục đảm bảo bất biến:
  - Unique compound index `{provider: 1, keyHash: 1}` (chống trùng key).
  - Partial unique index `{provider: 1, status: 1}` với `partialFilterExpression: {status: "ACTIVE"}` (tối đa 1 key `ACTIVE` cho `MAPVINA` tại mọi thời điểm).

### 4.2 Migration & Rollback Strategy
- **Migration**: Không cần migration schema mới.
- **Vận hành dữ liệu sau deploy**: Với key `762f42...71ab` hiện đang bị kẹt ở `EXHAUSTED` do bug cũ trên production, Admin chỉ cần bấm **"Kiểm tra"** (nếu key sống sẽ tự về `INACTIVE` -> bấm **"Kích hoạt"**) hoặc xóa/thêm key mới.
- **Rollback**: Revert PR là hoàn tác sạch hoàn toàn, không ảnh hưởng dữ liệu trong MongoDB.

---

## 5. Security & Trust Boundaries

| Risk Area | Mitigation Strategy |
| --- | --- |
| **SSRF / Host Pinning** | Nhánh kiểm tra `MAPVINA` dùng chung `mapVinaRestClient` từ `MapVinaClientConfig` — chỉ cho phép scheme `https`, đúng host `maps.mapvina.com`, không userinfo, không custom port. |
| **Secret Hygiene (Zero Key Leak)** | Không log raw key; bổ sung hàm `sanitizeErrorMessage(...)` thay thế mọi mẫu `(?i)([?&](?:api_?)?key=)[^&\s"'<>]+` thành `$1***` trước khi ghi log, lưu `failureReason` vào MongoDB, hay trả về client. |
| **Fail-Closed Enforcement** | Khi `repository.countByProvider(MAPVINA) > 0` và không còn key `ACTIVE`/`INACTIVE` nào (ví dụ admin đã `DISABLE` hết hoặc toàn bộ key `INVALID`), `getActiveKey` và `MapVinaApiExecutor` **tuyệt đối không** fallback về `MAPVINA_API_KEY` env var. Tương tự, `seedInitialKeys()` chỉ seed từ env khi `countByProvider(MAPVINA) == 0`. |
| **Response Size Cap** | Giới hạn dung lượng đọc body JSON khi validate (`<= 65536` bytes) và giữ nguyên giới hạn `MAX_RESPONSE_BYTES` của từng caller để chống OOM. |
| **RBAC** | Mọi thao tác quản trị key đi qua `/api/places/admin/keys/**` đã được bảo vệ bởi role `ADMIN` tại API Gateway và `place-service`. |

---

## 6. Devil's Advocate & Technical Trade-offs

| Khía cạnh | Thách thức / Rủi ro | Giải pháp & Đánh đổi (Trade-off) |
| --- | --- | --- |
| **Circular Ring trên pool 1 key** | `ApiKeyPoolService.promoteNextStandbyKey()` có cơ chế vòng tròn: nếu chỉ có 1 key `EXHAUSTED` và không có key standby, nó tự recycle chính key đó về `ACTIVE`. Nếu caller retry mù quáng khi nhận `Optional.isPresent()`, hệ thống sẽ bắn 2 lần liên tiếp cùng 1 key vừa bị `429`! | `MapVinaApiExecutor` giữ `Set<String> attemptedKeys` theo từng request. Chỉ retry nếu key mới nhận được **chưa nằm trong `attemptedKeys`**. Khi pool chỉ có 1 key, request trả `429 MAPVINA_RATE_LIMITED` ngay ở lần 1 (không spam thêm request), còn khi có ≥ 2 key thì xoay sang key 2 và retry thành công ngay! |
| **Thundering Herd khi nhiều request cùng trúng 429** | 10 request song song cùng cầm `key-1` gặp `429` -> nếu không kiểm soát sẽ xoay cạn sạch `key-2`, `key-3`... | `ApiKeyPoolService.markExhaustedAndRotate(...)` đã là `synchronized` và kiểm tra `currentActive.getKeyHash().equals(failedKeyHash)`: chỉ thread đầu tiên đánh dấu `key-1` là `EXHAUSTED` và bật `key-2`; 9 thread còn lại nhận trực tiếp `key-2` để retry mà không đánh dấu sai `key-2`. |
| **False-positive EXHAUSTED khi MapVina lỗi 5xx / mạng** | Trong `ApiKeyPoolService.validateKeyWithDetails(...)` dòng 535 cũ, mọi `Exception` (kể cả `502`/`503` từ phía nhà cung cấp) đều gán `ApiKeyStatus.EXHAUSTED`. | Với `MAPVINA` (và `HttpServerErrorException` nói chung), trả `suggestedStatus = null` khi gặp `5xx` hoặc lỗi mạng -> giữ nguyên trạng thái key hiện tại. Tương tự ở runtime, `MapVinaApiExecutor` **chỉ** xoay key khi gặp `429`, `401/403`, `OVER_QUERY_LIMIT`, `REQUEST_DENIED`; tuyệt đối không xoay key khi gặp `400 NoRoute/NoSegment`, `5xx`, hay timeout. |
| **Độ trễ khi retry** | `mapvina.timeout-ms` là `3000ms` (prod `application.yaml`). Retry quá nhiều lần sẽ làm chậm UX bản đồ. | Giới hạn cứng tối đa **1 lần retry sau xoay key** (tối đa 2 lượt gọi/request). Thực tế lỗi `429`/`401`/`403` trả về trong `< 200ms`, nên tổng thời gian retry vẫn rất nhanh. |
| **Độ tương thích với các Unit Test hiện có** | `ApiKeyPoolServiceTest`, `AddressSearchServiceTest`, `RouteMatrixServiceTest`, `RouteDirectionsServiceTest`, `AdminPlaceReverseGeocodeServiceTest` khởi tạo service trực tiếp qua constructor. | Giữ tương thích sạch: các service MapVina giữ constructor 3 tham số hiện tại (tự bọc `new MapVinaApiExecutor(client, keyPool, properties)` hoặc overload có `@Autowired`), và `ApiKeyPoolService` hỗ trợ tiêm `MapVinaProperties` + `mapVinaRestClient` cùng overload test constructor để mọi test cũ vẫn xanh 100% và dễ mock `MockRestServiceServer`. |
| **Phương án bị bác bỏ: Copy-paste retry vào từng service** | 4 service lặp lại logic resolve key + phân loại lỗi MapVina + retry + `recordSuccess` -> dễ lệch hành vi khi bảo trì. | Tách duy nhất `MapVinaApiExecutor` dùng chung cho cả 4 service, mỗi service chỉ tập trung build URI và parse domain DTO của riêng mình. |

---

## 7. Phased Implementation Tasks & Verification

### Phase 1: `ApiKeyPoolService` — MapVina Validation, Seeding & Redaction
- [x] **Task 1.1**: Tiêm `MapVinaProperties` và `@Qualifier("mapVinaRestClient") RestClient` vào `ApiKeyPoolService` (kèm constructor phụ tương thích test).
- [x] **Task 1.2**: Bổ sung nhánh `else if (provider == ApiKeyProvider.MAPVINA)` trong `validateKeyWithDetails(...)`:
  - Gọi `GET /api/v2/place/autocomplete/json?input=Da+Nang&new_admin=true&key={trimmed}` qua `mapVinaRestClient`, đọc body giới hạn `65536` bytes.
  - Phân loại: `OK`/`ZERO_RESULTS` -> valid; `OVER_QUERY_LIMIT` -> `EXHAUSTED`; `REQUEST_DENIED` -> quota check (`EXHAUSTED` vs `INVALID`); `5xx` -> `suggestedStatus = null`.
- [x] **Task 1.3**: Bổ sung `seedInitialKeys()` cho `MAPVINA` (chỉ seed khi `repository.countByProvider(ApiKeyProvider.MAPVINA) == 0`) và fallback env trong `getActiveKey(MAPVINA)` (chỉ khi `totalKeysInPool == 0`).
- [x] **Task 1.4**: Bổ sung `sanitizeErrorMessage(...)` ẩn mọi query param `key=...` trong `validateKeyWithDetails` và `markExhaustedAndRotate`.
- [x] **Task 1.5**: Bổ sung unit test trong `ApiKeyPoolServiceTest` (valid `OK`/`ZERO_RESULTS`, `OVER_QUERY_LIMIT`, `REQUEST_DENIED`, HTTP `429`, `401/403`, HTTP `500` giữ nguyên status, redaction không lộ key, seed chỉ chạy khi pool hoàn toàn trống).

### Phase 2: Shared `MapVinaApiExecutor` & Integration cho 4 MapVina Services
- [x] **Task 2.1**: Tạo `MapVinaApiExecutor` tại `services/place-service/src/main/java/fu/tripsense/placeservice/service/MapVinaApiExecutor.java` (resolve key fail-closed, thực thi với tối đa 1 retry khi xoay được key mới khác `attemptedKeys`, phân loại HTTP `429`/`401`/`403` + JSON `OVER_QUERY_LIMIT`/`REQUEST_DENIED`, không xoay khi `400 NoRoute`/`5xx`/timeout, gọi `recordSuccess` khi thành công).
- [x] **Task 2.2**: Tích hợp `MapVinaApiExecutor` vào:
  - `AddressSearchService` (`suggest`, `resolve`)
  - `RouteMatrixService` (`compute`)
  - `RouteDirectionsService` (`route` / `fetch`, giữ nguyên xử lý HTTP `400` OSRM `NoRoute`/`NoSegment`)
  - `AdminPlaceReverseGeocodeService` (`lookup`)
- [x] **Task 2.3**: Viết unit tests cho `MapVinaApiExecutorTest` và bổ sung test cases rotation + `recordSuccess` + single-key non-loop + fail-closed vào `AddressSearchServiceTest`, `RouteMatrixServiceTest`, `RouteDirectionsServiceTest`, `AdminPlaceReverseGeocodeServiceTest`.

### Verification Commands
```bash
# Chạy toàn bộ unit tests của place-service
cd services/place-service && ./mvnw test
```

---

## Completion Record

```text
STATUS: DONE
```
- Implemented `MAPVINA` key validation, initial pool seeding (`countByProvider == 0`), env fallback parity, and query-param key redaction in `ApiKeyPoolService`.
- Implemented shared `MapVinaApiExecutor` with fail-closed key resolution, atomic rotation + bounded 1x retry (with single-key circular-recycle loop guard), and `recordSuccess` tracking across `AddressSearchService`, `RouteMatrixService`, `RouteDirectionsService`, and `AdminPlaceReverseGeocodeService`.
- Verification: `cd services/place-service && ./mvnw test` — 254 tests run, 0 failures, 0 errors.
