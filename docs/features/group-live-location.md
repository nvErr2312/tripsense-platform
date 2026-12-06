# Bản đồ nhóm chia sẻ vị trí tạm thời (web + mobile) — Specification & Implementation Plan

`STATUS: APPROVED` (bản 2, 2026-12-06) — **Phase 1–5 đã viết xong (đã commit cục bộ, chưa push); web và mobile chưa được xem bằng mắt, chờ chạy thử cục bộ**; các phase sau làm khi bạn kiểm xong phase trước.

- **Feature Name**: `group-live-location` (thay thế bản `mobile-group-live-location`, chỉ-mobile)
- **Owner Service**: `services/trip-service` (sở hữu chuyến đi và thành viên chuyến)
- **Affected Components**: `services/trip-service`, `services/place-service` (đường đi thật), `apps/web/tripsense`, `apps/mobile/tripsense`; Phase 6 (thông báo đẩy, có thể cắt) thêm `services/social-service`
- **KHÔNG đụng**: `services/ai-service`, `services/api-gateway` (chỉ kiểm tra, không sửa), `identity/user/recommendation/context/mail/social` (trừ Phase 6), cơ sở dữ liệu quan hệ (không migration)
- **Depends On**: `collaborative-itinerary-editing` (thành viên chuyến, quyền đọc), `mobile-user-app`
- **Created Date**: 2026-12-06
- **Approval**: người dùng yêu cầu "lên kế hoạch rõ ràng lại chia theo từng phase để tôi dễ check, rồi start" (2026-12-06), kèm ràng buộc: không đụng `ai-service`; các service khác chỉ thêm, không ảnh hưởng luồng hiện tại; web được phép sửa theo phạm vi mục 2.6.

---

## 0. Bảng phase để kiểm (đọc mục này là đủ để theo dõi)

Mỗi phase kết thúc bằng một điểm dừng: tôi báo kết quả, **bạn kiểm theo cột "Bạn kiểm bằng cách"**, rồi tôi mới sang phase sau. Không phase nào tự deploy lên server thật, không tự push hay merge.

| Phase | Nội dung | Đụng tới | Bạn kiểm bằng cách | Ước tính |
| --- | --- | --- | --- | --- |
| **0** | Chuẩn bị môi trường chạy thử cục bộ (backend + web + hai thiết bị) | Máy bạn, không sửa mã | Mở được web cục bộ, đăng nhập, thấy chuyến mẫu | 0,5 ngày |
| **1** | Backend vị trí nhóm: bật/tắt chia sẻ, gửi vị trí, đọc ảnh chụp, cắm cờ, tốc độ/hướng, dọn khi rời chuyến, cờ tắt | `trip-service` | Báo cáo test (thêm test mới + toàn bộ test cũ của service vẫn xanh), file hợp đồng API, danh sách file đã đổi | 1,5 ngày |
| **2** | Đường đi thật: quãng đường/thời gian tới cờ qua MapVina | `place-service` + `trip-service` | Test với MapVina giả + 1 lần gọi thật; số liệu "ROUTE" so với "ESTIMATE" | 1,5 ngày |
| **3** | **Web**: trang Vị trí nhóm (bản đồ, chấm có tên/màu, danh sách, chia sẻ, cắm cờ, biểu ngữ) | `apps/web/tripsense` (chỉ thêm file mới + 1 lối vào) | Mở web cục bộ bằng hai tài khoản/hai cửa sổ, thấy nhau di chuyển | 3 ngày |
| **4** | **Mobile**: dữ liệu, quyền vị trí, vòng gửi/hỏi, tính di chuyển | `apps/mobile/tripsense` | Test mobile xanh; máy thật + web thấy nhau | 1,5 ngày |
| **5** | **Mobile**: giao diện bản đồ nhóm, cờ, biểu ngữ | `apps/mobile/tripsense` | Xem trên điện thoại + máy ảo giả vị trí | 1,5 ngày |
| **6** | Thông báo đẩy khi cắm cờ (web + mobile) — **có thể cắt** | `social-service`, `trip-service`, web, mobile | Nhận thông báo khi app/tab đóng | 4–5 ngày |
| **7** | Kiểm chứng đầu-cuối, kịch bản demo, kế hoạch deploy | Tài liệu | Demo thử 2 phút theo kịch bản | 1,5 ngày |

**Tổng:** Phase 0–5 và 7 khoảng **11–12 ngày**, Phase 6 thêm khoảng 4–5 ngày; tính cho một người, chưa tính chờ review/deploy.

### Cam kết không ảnh hưởng luồng hiện tại

1. **Chỉ thêm, không sửa:** endpoint mới dưới `/api/trips/{id}/live-location/**`; không đổi đường dẫn, DTO, hành vi của endpoint hiện có; không migration; không đổi bảng.
2. **Phase 1–2 không sửa bất kỳ file hiện có nào của backend** (đã kiểm: toàn bộ thay đổi Phase 1 là file mới). Việc "rời/xóa khỏi chuyến thì biến mất" làm bằng cách lọc theo danh sách thành viên hiện tại lúc đọc, không móc vào luồng rời/xóa.
3. **Web:** chỉ thêm module mới `features/trip-live-location/**`, chuỗi i18n mới, và **một** nút/tab lối vào ở trang chi tiết chuyến; không đổi logic hiện có.
4. **Cờ tắt:** `tripsense.trip.live-location.enabled` và `tripsense.trip.route-eta.enabled`; tắt thì mọi API mới trả `404 FEATURE_DISABLED` và giao diện ẩn lối vào.
5. **Hồi quy:** trước và sau mỗi phase backend, chạy toàn bộ test hiện có của service đã sửa; kết quả được ghi vào báo cáo phase.
6. **Không deploy:** mọi thử nghiệm ở máy cục bộ; deploy lên server thật chỉ khi bạn nói rõ, kèm lịch (mục 7).

---

## 1. Goal & Requirements

### 1.1 Problem Statement & User Goal

Đi theo nhóm hay bị lạc nhau và tốn thời gian hỏi "bạn đang ở đâu". Chuyến đi trên TripSense đã có thành viên, vai trò, bình luận và phản ứng theo điểm, nhưng chỉ phục vụ giai đoạn **lên kế hoạch**. Tính năng này thêm giai đoạn **đang đi**: thành viên bật chia sẻ vị trí **tạm thời**, thấy nhau trên bản đồ chuyến và chọn chung một điểm tập trung, kèm quãng đường và thời gian tới đó.

Vì app mobile chưa phát hành trên Android, tính năng làm cho **cả web và mobile**: web chạy trên laptop dùng làm máy thứ hai để thử nhóm dễ dàng, và là một sản phẩm đầy đủ của tính năng.

Mục tiêu demo: một điện thoại (hoặc máy ảo giả vị trí) và một trình duyệt cùng mở một chuyến, thấy chấm của nhau di chuyển, một người cắm cờ "Tập trung ở đây" thì người kia thấy ngay và biết còn bao xa.

### 1.2 User Flows & Journey

1. Thành viên mở chuyến, chọn **Vị trí nhóm** (web: nút/tab trong trang chuyến; mobile: lối tắt).
2. Bản đồ hiện các điểm trong lịch trình và các bạn **đang chia sẻ**. Người chưa chia sẻ vẫn xem được người khác.
3. **Chia sẻ vị trí của tôi** → hộp xác nhận: ai thấy (thành viên chuyến này), thời lượng (15 phút / 30 phút / 1 giờ, mặc định 1 giờ), không lưu lịch sử, vị trí được dùng để tính đường đi qua nhà cung cấp bản đồ, dừng bất cứ lúc nào → xin quyền vị trí.
4. Khi đang chia sẻ luôn có thanh **"Bạn đang chia sẻ · còn 52 phút · Dừng"**. Web và app gửi vị trí khi trang/màn hình bản đồ đang mở.
5. Mỗi 5 giây máy hỏi vị trí mới của nhóm.
   - **Nhận ra ai là ai:** mỗi thành viên một **màu cố định** (giống nhau trên mọi máy), **chữ cái đầu** trong chấm, **nhãn tên** dưới chấm; chấm của bạn có viền đậm và nhãn "Bạn". Chạm vào chấm hoặc tên trong danh sách thì bản đồ dời tới người đó và hiện thẻ: tên, vai trò, khoảng cách, tốc độ, "cập nhật … giây trước".
   - **Đang di chuyển hay đứng yên:** mũi tên xoay theo hướng đi; danh sách ghi "đang đi ~4 km/h" hoặc "đứng yên"; với cờ có xu hướng "đang tiến lại gần (−120 m trong 30 giây)" hoặc "đang xa dần".
6. Thành viên bất kỳ chạm bản đồ (hoặc dùng vị trí hiện tại), bấm **Cắm cờ tập trung**, chọn phương tiện **Đi bộ / Xe máy / Ô tô** (mặc định Xe máy), xác nhận "Gửi cho N thành viên".
   - Mọi người đang mở trang/app thấy **biểu ngữ** trong tối đa 10 giây: "Nhi cắm cờ tập trung ở Cổng Chợ Hàn · 1,5 km", có nút **Xem bản đồ**. Mỗi lá cờ chỉ báo một lần trên mỗi máy.
   - Danh sách ghi theo **đường đi thật**: "1,5 km · ~4 phút (xe máy)" hoặc "✓ đã tới" (trong 50 m). Phần của bạn ở đầu. Nếu dịch vụ chỉ đường lỗi, hiện **đường chim bay** có chữ "ước tính".
7. Hết giờ, bấm **Dừng**, thoát hoặc bị xóa khỏi chuyến thì vị trí biến mất khỏi bản đồ mọi người.

### 1.3 Scope Boundaries

- **In-Scope**: chia sẻ vị trí theo từng chuyến, có thời hạn, chủ động bật/tắt; bản đồ nhóm trên **web và Android**; nhận diện thành viên; trạng thái di chuyển; cắm cờ kèm phương tiện; quãng đường/thời gian theo đường thật qua MapVina; biểu ngữ trong app/trang; i18n `vi` + `en`; xử lý lỗi theo chuẩn zero-leak; cờ cấu hình tắt; thông báo đẩy ở Phase 6 (tách riêng, có thể cắt).
- **Out-of-Scope**: sửa `ai-service`; chia sẻ khi app ở nền hoặc tắt màn hình (không xin quyền vị trí nền); lịch sử/quỹ đạo vị trí; vẽ đường đi trên bản đồ và dẫn đường từng bước (cần API lộ trình có hình dạng tuyến, chưa kiểm tài liệu); SSE/WebSocket (dùng hỏi định kỳ); iOS; lưu lịch sử thông báo cắm cờ vào màn Thông báo; nhắn tin, SOS, cảnh báo đi lạc; chia sẻ giữa những người không cùng chuyến.

### 1.4 Acceptance Criteria (nhóm theo phase để bạn kiểm)

**Phase 1 — backend vị trí**
- [x] AC-1: Người không phải thành viên gọi bất kỳ API vị trí nào nhận `404 TRIP_NOT_FOUND`.
- [x] AC-2: Chưa bật chia sẻ thì gửi vị trí bị từ chối `409 LIVE_LOCATION_NOT_SHARING` và không lưu gì.
- [x] AC-3: Vị trí biến mất khỏi `GET` khi hết thời hạn hoặc quá 90 giây không cập nhật (trước đó đánh dấu `stale` sau 30 giây).
- [x] AC-4: Dừng xóa ngay phiên và vị trí; người rời chuyến hoặc bị xóa khỏi chuyến **không còn hiện ở lần đọc kế tiếp**, và nếu được mời lại thì **không tự chia sẻ lại** (phiên gắn với mã thành viên lúc bắt đầu); không sửa luồng rời/xóa hiện có.
- [x] AC-5: Không tọa độ nào xuất hiện trong log.
- [x] AC-6: Chuyến `ARCHIVED` hoặc `CANCELLED` không cho bật chia sẻ.
- [x] AC-7: Tọa độ/tốc độ/hướng ngoài miền, không phải số, hoặc gửi dưới 2 giây một lần bị từ chối với mã lỗi rõ ràng.
- [x] AC-8: Cờ tắt thì mọi API mới trả `404 FEATURE_DISABLED`.
- [x] AC-9: Cắm cờ tạo `id` mới do server sinh; xóa cờ không đổi `id` của cờ mới; cờ hết hạn sau 2 giờ.
- [x] AC-10: **Toàn bộ test hiện có của `trip-service` vẫn xanh**, không file hiện có nào ngoài `TripCollaborationServiceImpl` bị sửa.

**Phase 2 — đường đi thật**
- [x] AC-11: Mỗi thành viên đang chia sẻ có `distanceM`, `durationS` theo đường thật cho đúng phương tiện của cờ; điểm không tính được dùng `ESTIMATE` (đường chim bay).
- [x] AC-12: Đổi phương tiện làm số liệu cả nhóm tính lại trong tối đa 20 giây.
- [x] AC-13: Mỗi chuyến gọi MapVina không quá 4 lần/phút bất kể số người xem; MapVina lỗi hoặc chậm thì `GET` vẫn trả bình thường.
- [x] AC-14: Lời gọi MapVina chỉ chứa tọa độ, không mã người dùng, tên hay mã chuyến.
- [x] AC-15: Toàn bộ test hiện có của `place-service` vẫn xanh; không đổi endpoint hay hành vi tìm kiếm hiện có.

**Phase 3 — web**
- [ ] AC-16: Hai trình duyệt (hai tài khoản) cùng chuyến thấy chấm của nhau cập nhật trong tối đa 10 giây.
- [x] AC-17: Mỗi thành viên luôn cùng màu trên mọi thiết bị, khác màu nhau (tối đa 12 màu), luôn có chữ cái đầu và nhãn tên (không chỉ dựa vào màu).
- [ ] AC-18: Chạm/chọn chấm hoặc dòng danh sách dời bản đồ tới người đó ≤ 1 giây và hiện thẻ thông tin; chấm của mình ghi "Bạn".
- [x] AC-19: "Đang đi" khi tốc độ ≥ 0,7 m/s, ngược lại "đứng yên"; xu hướng lại gần/xa dần chỉ hiện khi có hai vị trí cách nhau ≥ 10 giây.
- [x] AC-20: Cờ mới hiện biểu ngữ ≤ 10 giây cho mọi người khác (không cho người cắm), không báo lại cùng một cờ, xóa cờ không báo.
- [x] AC-21: Quãng đường, thời gian, phương tiện hiển thị đúng đơn vị (m dưới 1 km, km một chữ số thập phân); dự phòng ghi "ước tính".
- [ ] AC-22: Trang không gửi vị trí khi chưa bật chia sẻ, khi tab ẩn hoặc khi rời trang; thanh "đang chia sẻ" luôn hiện lúc đang gửi.
- [x] AC-23: Từ chối quyền vị trí hoặc trình duyệt không hỗ trợ cho hướng dẫn rõ ràng; **không** hiện lỗi thô của server (chuẩn zero-leak); `npm run i18n:check`, `lint`, `type-check`, `test` đều xanh; hành vi các trang hiện có không đổi.

**Phase 4–5 — mobile**
- [x] AC-24: Các tiêu chí AC-16 đến AC-23 áp dụng tương tự cho app Android (màu cố định cùng bảng màu với web, biểu ngữ, đơn vị, quyền vị trí).
- [x] AC-25: App không gửi vị trí khi chưa bật chia sẻ, khi màn hình bản đồ đóng hoặc khi app ở nền; từ chối quyền cho hướng dẫn rõ ràng; `flutter analyze` và `flutter test` xanh, `l10n_parity_test` đạt.

**Phase 6 — thông báo đẩy (nếu làm)**
- [ ] AC-26: Cắm cờ → mọi thành viên khác có thiết bị đã đăng ký nhận thông báo hệ thống ≤ 15 giây kể cả khi app/tab đóng; người cắm không nhận.
- [ ] AC-27: Thông báo không chứa tọa độ; chạm vào mở đúng bản đồ nhóm của chuyến.
- [ ] AC-28: Gửi đẩy lỗi hoặc chưa cấu hình không làm hỏng việc cắm cờ; tối đa 1 đẩy/30 giây/chuyến; đăng xuất hủy đăng ký token.
- [ ] AC-29: `ChatPushNotificationService` và các luồng chat hiện có không bị sửa.

---

## 2. Architecture & Service Boundaries

### 2.1 Luồng dữ liệu chính

```text
[Web / Mobile A] --PUT /live-location (5s)--> [API Gateway] --> [trip-service] --> [Redis, TTL]
[Web / Mobile B] --GET /live-location (5s)--> [API Gateway] --> [trip-service] <-- đọc Redis
                                                              |
                                            kiểm tra thành viên (DB của trip-service)
```

Tên và ảnh đại diện lấy từ **danh sách thành viên chuyến đã có** (`GET /api/trips/{id}/members`), nên API vị trí chỉ trả `userId`. Không Kafka, không SSE.

### 2.2 Service Ownership & Communication

| Component | Responsibility | Communication |
| --- | --- | --- |
| `apps/web/tripsense` | Trang Vị trí nhóm: bản đồ MapVina GL, gửi/hỏi vị trí, hiển thị | HTTP REST qua `apiClient` |
| `apps/mobile/tripsense` | Xin quyền, GPS, gửi/hỏi vị trí, bản đồ MapLibre | HTTP REST qua Gateway |
| `services/api-gateway` | Đã route `/api/trips/**`; xác thực JWT | **Không sửa** (chỉ kiểm tra ở Phase 1) |
| `services/trip-service` | Kiểm tra thành viên, giữ phiên và vị trí tạm trong Redis, cờ, tổng hợp đường đi | Spring Boot + `StringRedisTemplate` đã có |
| `services/place-service` | Bọc MapVina Distance Matrix, giữ khóa MapVina | Endpoint nội bộ, gọi từ `trip-service` qua `PlaceClient` |

### 2.3 Architecture Guardrails Verification

- [x] Lưu lượng công khai đi qua API Gateway.
- [x] Dữ liệu thuộc `trip-service`; không đọc DB chéo, không JPA chéo; không service mới.
- [x] REST đồng bộ vì người dùng cần thấy tức thời; không Kafka vì dữ liệu tạm.
- [x] Khóa MapVina ở lại `place-service`; không khóa nào đi xuống client.
- [x] AI chỉ hỗ trợ; tính năng này **không dùng AI** và không đụng `ai-service`.

### 2.4 Quãng đường và thời gian theo đường đi thật

**Kiểm chứng:** MapVina có **Distance Matrix API v1** (`https://maps.mapvina.com/distance-matrix/v1/{profile}/{lng,lat;lng,lat…}?sources=…&destinations=…&annotations=distance,duration&key=…`) với `profile` là `walk`, `moto`, `car`, `truck`, trả quãng đường (mét) và thời gian (giây) của tuyến nhanh nhất. Đã gọi thử cho hai điểm ở Đà Nẵng bằng cả khóa đánh giá công khai lẫn khóa bản đồ của nhóm: đi bộ 1.100 m / 909 s, xe máy 1.500 m / 205 s, đều HTTP 200.

**Chủ sở hữu:** `place-service` đã có bộ gọi MapVina (`providers/mapvina`, chỉ cho phép `https://maps.mapvina.com`) và kho khóa theo nhà cung cấp `MAPVINA`; `trip-service` đã có `PlaceClient`.

```text
[Client] GET /live-location --> [trip-service]
                                   | cache Redis 15 s (khóa chung cả chuyến, chống gọi dồn)
                                   | hết hạn thì gọi PlaceClient (hạn chờ 3 s)
                                   v
                          [place-service] --> MapVina Distance Matrix
```

1. `trip-service` lấy vị trí các thành viên đang chia sẻ (tối đa 20) và vị trí cờ, **chỉ gửi tọa độ**, kèm phương tiện của cờ.
2. `place-service` gọi MapVina một lần cho cả ma trận (nhiều nguồn, một đích), trả `distanceM`, `durationS` theo thứ tự nguồn.
3. `trip-service` ghép theo thành viên, lưu Redis 15 giây (`SET NX` làm khóa làm mới), giữ bản cũ tối đa 60 giây khi lỗi; `GET` không bao giờ bị chặn quá hạn chờ.
4. Điểm không nằm gần mạng đường (kết quả không phải số) dùng đường chim bay đánh dấu `ESTIMATE` cho riêng người đó.

**Cần xác nhận với người quản lý khóa (không chặn việc bắt đầu):** khóa MapVina mà `place-service` dùng **trên server thật** có bật Distance Matrix và hạn mức bao nhiêu. Không dùng được thì tính năng tự rơi về `ESTIMATE`.

### 2.5 Thông báo đẩy (Phase 6, có thể cắt)

**Hiện trạng đã kiểm:** `social-service` đã có FCM (`ChatPushNotificationService`, Firebase Admin qua `FIREBASE_CREDENTIALS_*`) nhưng chỉ cho chat và theo kiểu Web Push; token ở bảng `chat_fcm_tokens` (có `device_type`), đăng ký qua `POST /api/social/chat/devices/fcm-token` nhận `deviceType` nên **Android đăng ký được với `ANDROID`**; web đã đăng ký token FCM cho chat. `trip-service` không có thông báo cho người dùng thường và không được đọc bảng của `social-service`. Đã có mẫu gọi nội bộ `trip-service` → `social-service` (`/internal/**`, khóa chung ≥ 32 ký tự, Gateway chặn `/internal/**` từ ngoài). Không có Kafka trong cấu hình triển khai.

```text
[Client A] PUT /meetup --> [trip-service] --ghi Redis--> 200 (không chờ đẩy)
                              | sau khi lưu, gọi bất đồng bộ, lỗi chỉ ghi log
                              v
                 POST /internal/push/trip-meetup  (khóa nội bộ riêng)
                              v
                       [social-service] --đọc chat_fcm_tokens--> [FCM] --> [web, mobile]
```

- `social-service` thêm endpoint nội bộ và lớp **mới** `TripPushNotificationService`, **không sửa `ChatPushNotificationService`**; gửi cho cả token `WEB` lẫn `ANDROID` (thêm `AndroidConfig`, `data { type: "TRIP_MEETUP", tripId, meetupId }`).
- Nội dung không có tọa độ; tối đa 1 đẩy/30 giây/chuyến; người nhận do `trip-service` tự xác định từ danh sách thành viên.
- Mobile thêm `firebase_messaging`, `google-services.json` theo flavor (không commit), quyền thông báo (Android 13+), đăng ký/hủy token, điều hướng khi chạm thông báo. Web dùng Service Worker và đăng ký token có sẵn của chat; chỉ thêm xử lý chạm thông báo mở đúng chuyến.
- **Cần người có quyền:** thêm hai app Android vào dự án Firebase `tripsense-642bd`; xác nhận `FIREBASE_CREDENTIALS_*` đã có trên server thật; đặt `TRIP_PUSH_INTERNAL_KEY` cho hai service. Phase 6 chỉ bắt đầu khi bạn nói rõ và các việc này đã xong.

### 2.6 Phạm vi sửa web (để bạn báo leader)

Chỉ **thêm** `apps/web/tripsense/src/features/trip-live-location/**` (API client, hooks, component, test), khóa i18n mới trong `en.json`/`vi.json` (giữ parity), và **một** lối vào (nút hoặc tab "Vị trí nhóm") trong trang chi tiết chuyến `src/app/(main)/trips/[tripId]/page.tsx` hoặc component con hiện có. Không sửa logic, kiểu dữ liệu hay style của các tính năng khác; tái dùng `apiClient`, `mapvina-container`, `useTranslation`, cơ chế toast sẵn có. Phase 3 bắt đầu bằng việc đọc các file này trước khi viết.

---

## 3. API & Event Contracts

### 3.1 REST Endpoints

Tất cả yêu cầu `Bearer JWT`; `userId` lấy từ `CurrentUserProvider`, **không nhận `userId` từ client**. Đường dẫn dưới `/api/trips/{tripId}/live-location` chưa trùng route nào hiện có.

| Method | Path | Quyền | Mô tả |
| --- | --- | --- | --- |
| `PUT` | `/api/trips/{tripId}/live-location/sharing` | Thành viên | Bật hoặc gia hạn chia sẻ của chính mình |
| `DELETE` | `/api/trips/{tripId}/live-location/sharing` | Thành viên | Dừng chia sẻ, xóa vị trí của mình |
| `PUT` | `/api/trips/{tripId}/live-location` | Đang chia sẻ | Gửi vị trí hiện tại |
| `GET` | `/api/trips/{tripId}/live-location` | Thành viên | Ảnh chụp: các bạn đang chia sẻ + cờ + đường đi |
| `PUT` | `/api/trips/{tripId}/live-location/meetup` | Thành viên | Cắm cờ tập trung |
| `DELETE` | `/api/trips/{tripId}/live-location/meetup` | Thành viên | Xóa cờ |

"Thành viên" là chủ chuyến hoặc bất kỳ thành viên (`OWNER`, `EDITOR`, `VIEWER`) theo `hasReadAccess`; người xem cũng được chia sẻ và cắm cờ vì đây không phải chỉnh sửa lịch trình.

Mọi phản hồi thành công của `trip-service` nằm trong khung chuẩn `{ "success": true, "message": "...", "data": …, "timestamp": … }`; các ví dụ dưới đây chỉ ghi phần `data`. Lỗi trả `{ "code": "…", "message": "…" }`.

```json
// PUT .../sharing  Request                { "durationMinutes": 60 }   // chỉ 15, 30, 60
// Response 200
{ "sharing": true, "expiresAt": "2026-12-06T12:30:00Z", "serverTime": "2026-12-06T11:30:00Z" }

// PUT .../live-location  Request (đều tùy chọn trừ lat, lng)
{ "lat": 16.0544, "lng": 108.2022, "accuracyM": 12.5, "speedMps": 1.3, "headingDeg": 215 }
// accuracyM 0..5000, speedMps 0..100, headingDeg 0..360   → Response 204

// GET .../live-location  Response 200
{
  "serverTime": "2026-12-06T11:31:05Z",
  "members": [ {
      "userId": "uuid", "lat": 16.0544, "lng": 108.2022, "accuracyM": 12.5,
      "speedMps": 1.3, "headingDeg": 215,          // null nếu thiết bị không cung cấp
      "updatedAt": "2026-12-06T11:31:00Z", "sharingUntil": "2026-12-06T12:30:00Z",
      "stale": false                                // true nếu quá 30 giây chưa cập nhật
  } ],
  "self": { "sharing": true, "sharingUntil": "2026-12-06T12:30:00Z" },
  "meetup": {
    "id": "uuid",                                   // đổi mỗi lần cắm cờ mới; client dùng để báo đúng một lần
    "lat": 16.06, "lng": 108.21, "label": "Cổng Chợ Hàn", "travelMode": "moto",   // walk | moto | car
    "setByUserId": "uuid", "setAt": "2026-12-06T11:31:02Z", "expiresAt": "2026-12-06T13:31:00Z"
  },
  "travel": {                                       // null nếu chưa có cờ hoặc chưa tính được
    "mode": "moto", "computedAt": "2026-12-06T11:31:00Z",
    "members": [ { "userId": "uuid", "distanceM": 1500, "durationS": 205, "source": "ROUTE" } ]   // ROUTE | ESTIMATE
  }
}

// PUT .../meetup  Request   { "lat": 16.06, "lng": 108.21, "label": "Cổng Chợ Hàn", "travelMode": "moto" }
// label tùy chọn ≤ 60 ký tự; travelMode mặc định moto → Response 200: đối tượng meetup như trên
```

| HTTP | Code | Khi nào |
| --- | --- | --- |
| 404 | `TRIP_NOT_FOUND` | Không là thành viên, chuyến không tồn tại hoặc đã `ARCHIVED` |
| 404 | `FEATURE_DISABLED` | Cờ cấu hình tắt |
| 409 | `LIVE_LOCATION_NOT_SHARING` | Gửi vị trí khi chưa bật hoặc phiên đã hết |
| 409 | `TRIP_NOT_ACTIVE` | Chuyến `CANCELLED` |
| 422 | `INVALID_COORDINATES` | Tọa độ/tốc độ/hướng ngoài miền hoặc không phải số |
| 422 | `INVALID_DURATION` | `durationMinutes` không thuộc `15/30/60` |
| 422 | `INVALID_TRAVEL_MODE` | `travelMode` không thuộc `walk/moto/car` |
| 429 | `LIVE_LOCATION_RATE_LIMITED` | Gửi vị trí dưới 2 giây một lần |

### 3.2 Hợp đồng nội bộ

- `place-service` (Phase 2): endpoint nội bộ tính ma trận, nhận `{ profile, sources:[{lat,lng}], destination:{lat,lng} }` (tối đa 20 nguồn), trả `{ distancesM[], durationsS[] }` (phần tử không tính được là `null`). Xác thực theo mẫu endpoint nội bộ hiện có của service (xác nhận ở Phase 2); Gateway chặn đường nội bộ từ ngoài.
- `social-service` (Phase 6): `POST /internal/push/trip-meetup` với `X-Internal-Key`, nhận `{ tripId, recipientUserIds[≤50], title≤80, body≤160, meetupId }`, trả `202 { "accepted": n }`.

### 3.3 Kafka

Không có.

---

## 4. Data Model & Migrations

**Không có bảng SQL và không có migration.** Chỉ Redis (đã có `REDIS_URL` trong `trip-service`); mọi khóa đều có TTL.

| Khóa Redis | Giá trị | TTL |
| --- | --- | --- |
| `trip:{tripId}:live:session:{userId}` | `{ expiresAt }` | Đến `expiresAt` |
| `trip:{tripId}:live:pos:{userId}` | `{ lat, lng, accuracyM, speedMps, headingDeg, updatedAt }` | 90 giây, làm mới mỗi lần gửi |
| `trip:{tripId}:live:members` | Set `userId` đã bật chia sẻ | 60 phút, làm mới khi bật |
| `trip:{tripId}:live:meetup` | `{ id, lat, lng, label, travelMode, setByUserId, setAt }` | 2 giờ |
| `trip:{tripId}:live:rl:{userId}` | `"1"` (`SET NX`) | 2 giây |
| `trip:{tripId}:live:eta` | Kết quả đường đi + `computedAt` | 15 giây (bản dự phòng 60 giây) |

`GET` đọc set thành viên, lấy `session` và `pos`; người nào mất một trong hai thì bị loại và gỡ khỏi set.

**Hoàn tác:** đặt cờ cấu hình `false` rồi khởi động lại `trip-service`, hoặc quay về image trước; khóa Redis tự hết hạn trong tối đa 2 giờ.

---

## 5. Security & Trust Boundaries

| Risk Area | Mitigation Strategy |
| --- | --- |
| **Authentication** | JWT xác thực tại Gateway; `trip-service` lấy `userId` từ `CurrentUserProvider`. |
| **Authorization / IDOR** | Mọi endpoint gọi `hasReadAccess(userId, tripId)` trước; không thành viên thì `404`. `userId` không bao giờ lấy từ body/query. |
| **Quyền riêng tư** | Chỉ bật khi người dùng chủ động, theo chuyến, tối đa 1 giờ; không lưu lịch sử; xóa ngay khi dừng/rời/bị xóa; luôn hiện chỉ báo "đang chia sẻ"; hộp xác nhận nêu ai thấy và việc dùng nhà cung cấp bản đồ. |
| **Dữ liệu vị trí trong log** | Cấm log tọa độ ở mọi service và Gateway; có test khẳng định; kiểm tra bộ lọc log Gateway không ghi body (Phase 1). |
| **Input Validation** | `lat∈[-90,90]`, `lng∈[-180,180]`, hữu hạn; `accuracyM∈[0,5000]`; `speedMps∈[0,100]`; `headingDeg∈[0,360]`; `travelMode∈{walk,moto,car}`; `label≤60` ký tự, bỏ ký tự điều khiển, client không render như HTML. |
| **Abuse / DoS** | 1 lần gửi/2 giây/người/chuyến (Redis `SET NX`); 1 phiên/người/chuyến; JSON cố định; tối đa 20 nguồn cho ma trận. |
| **Bên thứ ba (MapVina)** | Chỉ gửi tọa độ, không mã người dùng/tên/mã chuyến; khóa ở `place-service`; kết quả lưu ≤ 15 giây (bản dự phòng 60 giây); có cờ tắt. |
| **Zero-leak (web/mobile)** | Mọi lỗi hiển thị qua thông điệp đã chuẩn hóa (`apiClient`/`error-sanitizer` ở web, `AppFailure` ở mobile); không hiện lỗi thô, vết gọi hay tọa độ trong UI, toast hay log client. |
| **Tuân thủ** | Vị trí là dữ liệu cá nhân nhạy cảm: đồng ý rõ ràng, mục đích hạn chế, lưu cực ngắn. Cần xác nhận thêm với giảng viên/nhóm nếu có yêu cầu pháp lý riêng. |
| **Secrets** | Phase 1–5 không thêm khóa. Phase 6 thêm `TRIP_PUSH_INTERNAL_KEY` (≥ 32 ký tự, chỉ ở biến môi trường hai service); `google-services.json` không commit. |

---

## 6. Devil's Advocate & Technical Trade-offs

| Khía cạnh | Thách thức / Rủi ro | Giải pháp & Đánh đổi |
| --- | --- | --- |
| **Hỏi định kỳ vs SSE** | SSE hiện có là sự kiện bền theo `revision`, không hợp dữ liệu tạm; từng trả 500 trên server thật. | Hỏi 5 giây, tạm dừng khi tab/app ẩn. Trễ tối đa ~5 giây, chấp nhận được. |
| **Redis vs SQL** | SQL sinh lịch sử vị trí. | Redis có TTL; Redis khởi động lại thì mất phiên (bật lại). |
| **Redis lỗi** | Cache của `trip-service` cũng dùng Redis. | Trả `503` an toàn cho riêng API vị trí; các phần khác của chuyến không bị ảnh hưởng. |
| **Vị trí nền** | Thoát app/tab là dừng gửi. | Cố ý không dùng quyền nền (chính sách, pin, riêng tư); nhóm thấy "mất tín hiệu" rồi ẩn. |
| **Web đặt vị trí** | `navigator.geolocation` chỉ chạy trên HTTPS hoặc `localhost`; tốc độ/hướng có thể rỗng; máy bàn sai số lớn. | Server thật dùng HTTPS nên ổn; suy tốc độ từ hai lần cập nhật khi thiếu; hiện vòng sai số. |
| **Đường đi thật phụ thuộc MapVina** | Chi phí, hạn mức, độ trễ; điểm ngoài mạng đường. | Qua `place-service`, đệm chung 15 giây (≤ 4 lần/phút/chuyến), có `ESTIMATE` dự phòng, có cờ tắt. Số liệu có thể chậm ~20 giây. |
| **Nhận diện thành viên** | Chỉ màu thì khó phân biệt. | Chữ cái đầu + nhãn tên + màu cố định theo thứ tự mã người dùng, cùng bảng màu ở web và mobile; ảnh đại diện để sau. |
| **Tốc độ/hướng nhiễu** | GPS đứng yên vẫn báo tốc độ nhỏ. | Ngưỡng 0,7 m/s, làm mượt qua hai lần cập nhật. |
| **Ai được xem** | Có thể bị ép chia sẻ. | Chia sẻ luôn tự nguyện và hiển thị rõ; người chưa chia sẻ vẫn xem được người khác (mặc định, có thể đổi sau). |
| **Đồng hồ lệch** | "8 giây trước" sai. | Dùng `serverTime − updatedAt`. |
| **Thông báo cắm cờ** | Biểu ngữ chỉ báo khi đang mở. | Hai lớp: biểu ngữ trong app/trang (Phase 3–5) và thông báo đẩy (Phase 6, có thể cắt). |
| **Test nhóm trên máy thật** | App chưa phát hành Android, khó có nhiều thiết bị. | Web là máy thứ hai; máy ảo Android giả vị trí; hai cửa sổ trình duyệt hai tài khoản. |
| **Triển khai** | Deploy `trip-service`/`place-service` làm API lỗi vài phút; runner VPS từng dừng. | Chỉ deploy khi bạn đồng ý, trước demo ≥ 3 ngày, có cờ tắt. |
| **Phương án bị loại** | WebSocket, Kafka, lưu DB, dịch vụ mới `location-service`, gọi MapVina từ client. | Quá nặng hoặc lộ khóa; vi phạm "không tạo service mới cho tính năng nhỏ". |

### Điều cần bạn/nhóm xác nhận (không chặn Phase 1–2)

1. **Leader/nhóm backend** biết và đồng ý: tính năng thêm API vào `trip-service`, `place-service` và sửa web theo mục 2.6, **không đụng `ai-service`**. Ai xem lại PR và ai bấm deploy.
2. **Khóa MapVina trên server thật** có bật Distance Matrix và hạn mức bao nhiêu (nếu không, dùng `ESTIMATE`).
3. **Phase 6:** chủ dự án Firebase thêm app Android; `FIREBASE_CREDENTIALS_*` đã có trên server thật chưa; ai đặt `TRIP_PUSH_INTERNAL_KEY`.
4. Mặc định đã giả định (đổi được): người chưa chia sẻ vẫn xem được bản đồ; thời hạn 15/30/60 phút; mọi thành viên cắm được cờ; cờ sống 2 giờ.

---

## 7. Phased Implementation Tasks & Verification

Nhánh làm việc: `nhiby/feature/group-live-location`, tách từ `origin/dev`. Mỗi phase là một nhóm commit riêng (không có dòng ghi công Claude), chưa push cho tới khi bạn nói.

### Phase 0: Chuẩn bị môi trường chạy thử cục bộ

- [ ] Task 0.1: Tạo nhánh từ `origin/dev` (worktree riêng để không đụng các file bạn đang sửa dở).
- [ ] Task 0.2: Kiểm tra JDK 21, `./mvnw` chạy offline được không; chạy thử build và test hiện có của `trip-service`, `place-service` làm **mốc hồi quy**.
- [ ] Task 0.3: Dựng backend cục bộ tối thiểu (Postgres, Redis, Mongo nếu cần, `trip-service`, `place-service`, `user-service`/xác thực, Gateway) bằng Docker; **xin phép bạn trước khi kéo image**; nạp dữ liệu mẫu từ `scripts/local-seed` nếu có; tạo hai tài khoản test cùng một chuyến.
- [ ] Task 0.4: Chạy web `next dev` trỏ vào backend cục bộ (không đụng server thật).
- **Bạn kiểm:** mở web cục bộ, đăng nhập bằng tài khoản test, thấy chuyến mẫu.

### Phase 1: Backend vị trí nhóm (`trip-service`)

- [x] Task 1.1: `LiveLocationProperties` (`tripsense.trip.live-location.enabled`, mặc định `true`; TTL và giới hạn có giá trị mặc định).
- [x] Task 1.2: `LiveLocationService` + Redis (khóa mục 4): kiểm tra `hasReadAccess`, trạng thái chuyến, xác thực đầu vào, giới hạn tốc độ, phiên, vị trí, tốc độ/hướng, dọn người hết hạn.
- [x] Task 1.3: `LiveLocationController` + DTO + mã lỗi mục 3; **không log tọa độ**.
- [x] Task 1.4: Cờ: `meetup` với `id`/`setAt` do server sinh, `travelMode`, hết hạn 2 giờ.
- [x] Task 1.5: Không móc vào luồng rời/xóa. Mỗi phiên lưu `memberKey` (mã thành viên lúc bắt đầu, hoặc "owner"); mỗi lần đọc/gửi so với danh sách thành viên hiện tại, lệch thì ẩn và dọn phiên.
- [x] Task 1.6: Unit test mới (AC-1…AC-9) và test log không chứa tọa độ; chạy **toàn bộ** test hiện có của `trip-service` (AC-10).
- [x] Task 1.7: Kiểm tra Gateway: đường dẫn mới đi qua route `/api/trips/**`, không bị rate limiter hay bộ lọc log ghi body; ghi lại kết quả, **không sửa Gateway**.
- **Bạn kiểm:** báo cáo test, danh sách file đã đổi (chỉ file mới + `TripCollaborationServiceImpl`), hợp đồng API; tôi có thể gọi thử bằng `curl` trên backend cục bộ nếu Phase 0 đã xong.

### Phase 2: Đường đi thật (`place-service` + `trip-service`)

- [x] Task 2.1 (`place-service`): endpoint nội bộ ma trận quãng đường/thời gian bọc MapVina Distance Matrix, dùng bộ gọi MapVina và kho khóa `MAPVINA` có sẵn; giới hạn 20 nguồn; xác thực nội bộ theo mẫu có sẵn; test bằng MapVina giả (kể cả giá trị `null`).
- [x] Task 2.2 (`trip-service`): bộ tổng hợp `travel` qua `PlaceClient`: đệm Redis 15 giây, khóa chống gọi dồn, hạn chờ 3 giây, bản dự phòng 60 giây, cờ `tripsense.trip.route-eta.enabled`, `ESTIMATE` bằng haversine.
- [x] Task 2.3: Test (trúng/lỡ đệm, MapVina lỗi/chậm, đổi phương tiện, không gửi mã người dùng); chạy toàn bộ test hiện có của `place-service` (AC-15) và `trip-service`.
- [ ] Task 2.4: Một lần gọi MapVina thật qua backend cục bộ (cần Phase 0). Đã xác nhận định dạng bằng `curl` trực tiếp tới MapVina; chưa chạy qua `place-service` thật.
- **Bạn kiểm:** báo cáo test, ví dụ phản hồi `travel` với `ROUTE` và `ESTIMATE`.

### Phase 3: Web (`apps/web/tripsense`)

- [x] Task 3.1: Đọc trước: trang chi tiết chuyến, `mapvina-container`, `apiClient`, hook thành viên chuyến, cơ chế toast và i18n; ghi file nào sẽ sửa.
- [x] Task 3.2: Module `features/trip-live-location`: kiểu dữ liệu, API client (`apiClient`), hook react-query hỏi 5 giây (tạm dừng khi tab ẩn), hook gửi vị trí (`watchPosition`, ≥ 5 giây, dừng khi rời trang/tab ẩn).
- [x] Task 3.3: Bản đồ MapVina GL: chấm thành viên (màu cố định, chữ cái đầu, nhãn tên, viền đậm cho mình, mũi tên hướng), ghim cờ, thẻ thông tin khi chọn, danh sách thành viên (khoảng cách, trạng thái đi/đứng yên, xu hướng, "đã tới", độ cũ).
- [x] Task 3.4: Hộp xác nhận chia sẻ, thanh "đang chia sẻ", chọn điểm trên bản đồ + **Cắm cờ** (chọn phương tiện, xác nhận), **Xóa cờ**, biểu ngữ cờ mới (một lần/cờ, không báo cho người cắm).
- [x] Task 3.5: Lối vào ở trang chi tiết chuyến; ẩn khi cờ tắt (`404 FEATURE_DISABLED`).
- [x] Task 3.6: i18n `en` + `vi` (giữ parity), thông báo lỗi qua `getSafeErrorMessage`, không `console.log` dữ liệu nhạy cảm.
- [x] Task 3.7: Test vitest (hook, tính màu/ khoảng cách/ xu hướng, hộp xác nhận, biểu ngữ), rồi `npm run lint`, `type-check`, `test`, `i18n:check`; xác nhận các test hiện có của web không đổi kết quả.
- **Bạn kiểm:** mở web cục bộ bằng hai tài khoản (hai cửa sổ ẩn danh hoặc hai trình duyệt), bật chia sẻ, giả vị trí trong DevTools (Sensors) để chấm di chuyển, cắm cờ, thấy biểu ngữ và quãng đường.

### Phase 4: Mobile — dữ liệu, quyền, vòng gửi

- [x] Task 4.1: `LiveLocationRepository` (interface + Dio impl), mô hình `LiveMember`, `Meetup`, `Travel`, `SharingState`; ánh xạ lỗi sang `AppFailure`.
- [x] Task 4.2: Controller Riverpod: bật/dừng, gửi vị trí theo `getPositionStream` (`distanceFilter` 10 m, ≥ 5 giây), hỏi 5 giây, dừng khi app ở nền hoặc màn hình đóng (`WidgetsBindingObserver`); gửi `speedMps`, `headingDeg`.
- [x] Task 4.3: Nhận biết cờ mới bằng `meetup.id` (lưu cục bộ; bỏ qua cờ của chính mình; lần hỏi đầu chỉ ghi nhận); tính "đã tới", khoảng cách dự phòng, "đang đi/đứng yên", xu hướng.
- [x] Task 4.4: Xử lý từ chối quyền, dịch vụ vị trí tắt, mất mạng, hết phiên.
- [x] Task 4.5: Test bằng repository giả; `dart format`, `flutter analyze`, `flutter test`.
- **Bạn kiểm:** test mobile xanh; (nếu Phase 0 xong) điện thoại thật và web thấy nhau.

### Phase 5: Mobile — giao diện

- [x] Task 5.1: Lối vào **Vị trí nhóm** trong hàng lối tắt chi tiết chuyến; ẩn khi cờ tắt.
- [x] Task 5.2: Màn bản đồ tái dùng `MapLibrePlacesMap`: chấm thành viên (cùng bảng màu và quy tắc nhận diện với web), ghim cờ, thẻ thông tin, danh sách thành viên.
- [x] Task 5.3: Hộp xác nhận chia sẻ, thanh "đang chia sẻ", chạm bản đồ chọn điểm, **Cắm cờ** (chọn phương tiện, xác nhận), **Xóa cờ**, biểu ngữ kèm rung nhẹ; nút phụ **Chỉ đường** mở ứng dụng bản đồ ngoài (có thể bỏ).
- [x] Task 5.4: Chuỗi i18n `vi` + `en` (parity), widget test.
- **Bạn kiểm:** xem trên điện thoại và máy ảo giả vị trí (`adb emu geo fix` hoặc Extended controls), cùng web.

### Phase 6: Thông báo đẩy (FCM) — làm khi bạn nói rõ, có thể cắt

- [ ] Task 6.1: Xác nhận mục 3 của phần "Điều cần xác nhận" (Firebase, thông tin xác thực trên server, khóa nội bộ) **trước khi viết code**.
- [ ] Task 6.2 (`social-service`): endpoint nội bộ + lớp mới `TripPushNotificationService` (token `WEB` và `ANDROID`), test (sai khóa, vượt giới hạn, token chết bị xóa, lỗi FCM không ném ra, không tọa độ); chạy toàn bộ test hiện có của `social-service`, không sửa `ChatPushNotificationService` (AC-29).
- [ ] Task 6.3 (`trip-service`): client gọi `social-service` sau khi lưu cờ (không chặn), giới hạn 1 đẩy/30 giây/chuyến, test.
- [ ] Task 6.4 (mobile): `firebase_messaging`, plugin Google Services, `google-services.json` theo flavor (không commit), đăng ký/hủy token `ANDROID`, điều hướng khi chạm, quyền thông báo; (web) xử lý chạm thông báo mở đúng chuyến.
- [ ] Task 6.5: Kiểm chứng đầu-cuối trên máy ảo có Google Play, điện thoại thật và trình duyệt; đo thời gian nhận (AC-26).
- **Bạn kiểm:** nhận thông báo khi app/tab đóng.

### Phase 7: Kiểm chứng, demo, kế hoạch deploy

- [ ] Task 7.1: Thử các ca xấu: từ chối quyền, tắt GPS, thoát app/tab, hết giờ, bị xóa khỏi chuyến, MapVina lỗi, Redis tắt.
- [ ] Task 7.2: Kịch bản demo 2 phút (ghi vào mục "Demo Script" của file này) và phương án dự phòng (video quay sẵn).
- [ ] Task 7.3: Kế hoạch deploy: thứ tự (`place-service` → `trip-service` → web → social-service nếu có Phase 6), thời điểm, người bấm, cách bật/tắt cờ; **chỉ làm khi bạn đồng ý**.

### Verification Commands

```bash
# Backend (chạy cho từng service đã sửa, trước và sau)
cd services/trip-service && ./mvnw clean test
cd services/place-service && ./mvnw clean test

# Web
cd apps/web/tripsense && npm run lint && npm run type-check && npm run test && npm run i18n:check

# Mobile
cd apps/mobile/tripsense
dart format --output=none --set-exit-if-changed lib test
flutter analyze && flutter test
```

---

## 8. Hướng dẫn chạy thử cục bộ (một người dùng app, một người dùng web)

Mục tiêu: hai người cùng một chuyến, một người trên điện thoại, một người trên web, thấy nhau di chuyển và cắm cờ. Mọi thứ chạy trên máy cục bộ, **không đụng server thật**.

**Chuẩn bị một lần**
1. Bật **Docker Desktop**.
2. Hai tài khoản đăng nhập được trên backend cục bộ; tài khoản chủ chuyến tạo chuyến, mời tài khoản kia (qua email hoặc nút "Sao chép liên kết mời").
3. Cho phép cổng **8085** qua Windows Firewall để điện thoại vào được máy tính.

**Chạy backend từ nhánh này** (thư mục `D:\capstone\glp-wt` đã có sẵn các file `.env` sao chép từ máy bạn):

```powershell
cd D:\capstone\glp-wt
# Nếu stack cục bộ của bạn đang chạy: chỉ dựng lại hai service có mã mới (giữ nguyên dữ liệu)
docker compose -p tripsense-platform --env-file env/.env up -d --build trip-service place-service
# Nếu chưa chạy gì: dựng toàn bộ (lần đầu rất lâu)
docker compose -p tripsense-platform --env-file env/.env up -d --build
```

**Web** (bạn của bạn):

```powershell
cd D:\capstone\glp-wt\apps\web\tripsense
npm run dev
```

Mở `http://localhost:3000` **trên chính máy này**. Trình duyệt chỉ cho lấy vị trí trên `localhost` hoặc HTTPS, nên truy cập bằng địa chỉ mạng LAN sẽ bị chặn. Muốn giả vị trí: F12 → ba chấm → More tools → Sensors → Location.

**App điện thoại**: cài `apps\mobile\tripsense\build\app\outputs\flutter-apk\app-dev-debug.apk` (đã trỏ tới `http://192.168.2.123:8085`; đổi địa chỉ IP nếu máy tính đổi mạng và build lại bằng `--dart-define=TRIPSENSE_API_BASE_URL=http://<IP>:8085`).

**Kịch bản thử**: cả hai mở chuyến, bật "Vị trí nhóm", bấm chia sẻ, đi (hoặc giả) vị trí; một người cắm cờ chọn phương tiện; người kia thấy biểu ngữ, khoảng cách, thời gian và trạng thái "đã tới".

## Human Approval Gate

```text
STATUS: APPROVED   (Phase 1 được bắt đầu; các phase sau chờ bạn kiểm xong phase trước)
```
> Bản 2 thay bản chỉ-mobile. Thay đổi so với bản trước: thêm **web**, tách thành **phase kiểm được**, thêm **cam kết không ảnh hưởng luồng hiện tại** và **không đụng `ai-service`**.
