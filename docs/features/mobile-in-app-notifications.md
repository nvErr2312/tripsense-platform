# Thông báo trong app (iOS + Android) — Audit & Kế hoạch

`STATUS: DONE` (code xong 2026-12-17; push trên máy thật chờ key, xem [hướng dẫn setup](./mobile-in-app-notifications-push-setup.md))

- **Owner Service**: `services/social-service` (hộp thư thông báo, thiết bị, gửi push)
- **Affected Components**: `apps/mobile/tripsense`, `services/social-service`, `services/trip-service`, `services/api-gateway`, `codemagic.yaml`
- **Date**: 2026-12-17
- **Base**: `upstream/dev` tại `bd87f612`, nhánh `feature/in-app-notifications`
- **Liên quan**: [unified-notification-center](./unified-notification-center.md) (web, đã làm), [chat-notifications-and-unread-badge](./chat-notifications-and-unread-badge.md) (web push, đã làm), [restaurant-booking-realtime-notifications](./restaurant-booking-realtime-notifications.md)

---

## 0. Audit hiện trạng

### 0.1 Đã có, dùng lại được

| Thứ | Vị trí |
| --- | --- |
| Màn `/notifications`, chuông + badge trên mobile | `apps/mobile/tripsense/lib/features/notifications/`, `lib/features/shell/main_shell.dart` |
| SSE client cho Flutter, có reconnect + backoff | `lib/core/network/sse.dart`, `lib/features/chat/presentation/chat_controller.dart` |
| SSE chat qua Redis pub/sub | `social-service/.../chat/ChatRealtime.java`, `GET /api/social/chat/events` |
| SSE thông báo partner qua Redis pub/sub | `trip-service/.../partner/service/PartnerNotificationRealtime.java`, `GET /api/partners/notifications/events` |
| Thông báo khách sạn (REST) | `GET /api/hotels/notifications`, bảng `hotel_notification` |
| Thông báo nhà hàng + thuê dịch vụ (REST) | `GET /api/partners/notifications`, bảng `partner_notification` |
| Firebase Admin SDK + bảng token + đăng ký/huỷ token | `social-service/.../chat/ChatPushNotificationService.java`, bảng `chat_fcm_tokens` |
| `firebase_core` trong app Flutter | `apps/mobile/tripsense/pubspec.yaml` |

### 0.2 Độ phủ theo từng loại hoạt động

| Hoạt động | Backend có ghi thông báo? | Mobile có hiện? | Tự cập nhật khi đang mở app? | Push khi tắt app? |
| --- | --- | --- | --- | --- |
| Tin nhắn chat mới | Có (unread count) | Chỉ 1 dòng tổng + badge | Có (SSE) | Chỉ web |
| Lời mời vào chuyến đi | Có (invitation pending) | Có | Không | Không |
| Khách sạn: xác nhận, huỷ, hết hạn, check-in/out | Có | Có | Không | Không (có email) |
| Nhà hàng: gửi yêu cầu, được nhận / bị từ chối | Có | **Không** | Không | Không |
| Thuê xe / dịch vụ: cập nhật đơn | Có | **Không** | Không | Không |
| Like bài viết, like bình luận | Không | Không | Không | Không |
| Bình luận / trả lời bình luận | Không | Không | Không | Không |
| Có người follow mình | Không | Không | Không | Không |
| Người mình follow đăng bài mới | Không | Không | Không | Không |
| Thành viên vào chuyến, sửa lịch trình | Chỉ realtime trong màn chuyến đi | Không | Không | Không |
| Bình luận / reaction trên mục lịch trình | Chỉ realtime trong màn chuyến đi | Không | Không | Không |
| Khoản chi mới, bình luận khoản chi | Chỉ realtime trong màn chuyến đi | Không | Không | Không |

### 0.3 Vấn đề tìm thấy

| # | Mức | Vấn đề | Bằng chứng | Xử lý ở |
| --- | --- | --- | --- | --- |
| A1 | Cao | Khách đặt nhà hàng / thuê xe trên mobile không thấy kết quả duyệt, dù backend đã ghi thông báo. App không gọi `/api/partners/notifications`. | `notifications_repository_impl.dart` `load()` chỉ gom 3 nguồn; `RestaurantReservationService.java:389-409`, `RentalService.java:401-513` | Phase 1 |
| A2 | Cao | Không có banner trong app. Có tin mới thì chỉ con số trên badge đổi. | Không có overlay/listener nào trong `lib/features/notifications` | Phase 1 |
| A3 | Vừa | Danh sách thông báo chỉ tự tải lại khi có sự kiện chat. Thông báo khách sạn, lời mời phải kéo để làm mới. | `notifications_controller.dart` chỉ `ref.listen(chatChangesProvider)` | Phase 1 |
| A4 | Vừa | Bấm thông báo không mở đúng chỗ: chat ra danh sách chung, khách sạn chỉ đánh dấu đã đọc. | `notifications_screen.dart` `_open()` | Phase 1 |
| A5 | Vừa | Badge chat lệch giữa hai nền tảng: web đếm số cuộc trò chuyện, tab chat mobile đếm số tin nhắn. | `main_shell.dart:35` dùng `.messages` | Phase 1 |
| A6 | Cao (riêng tư) | Khi server chưa cấu hình Firebase, code ghi **nội dung tin nhắn riêng và tên người gửi** ra log mức INFO. `docker-compose.prod.yml` để credential rỗng theo mặc định nên có thể đang xảy ra trên prod. | `ChatPushNotificationService.sendNewMessageNotification`, nhánh `[FCM Mock]` | Phase 2 |
| A7 | Vừa | FCM trả `INVALID_ARGUMENT` là token bị xoá. Lỗi này cũng xảy ra khi payload sai, nên một payload hỏng có thể xoá token của thiết bị còn sống. | `ChatPushNotificationService`, nhánh dọn token | Phase 4 |
| A8 | Chặn push | Android: chưa áp plugin `com.google.gms.google-services`, manifest chưa có `POST_NOTIFICATIONS`. | `apps/mobile/tripsense/android/` | Phase 4 |
| A9 | Chặn push | iOS: `Runner.entitlements` chưa có `aps-environment`, `Info.plist` chưa có background mode `remote-notification`. | `apps/mobile/tripsense/ios/Runner/` | Phase 4 |
| A10 | Lưu ý | Migration `V20261027170000` tạo `trip_app_notification` và `trip_domain_outbox`, nhưng code vẫn đọc/ghi `hotel_notification` và `partner_notification`. Nếu viết mới vào bảng "gộp" thì sẽ không ai đọc. | `HotelService.java:613`, `PartnerJobs.java:156` | Không sửa trong scope này |
| A11 | Lưu ý | `AGENTS.md` nói dùng Kafka cho async, nhưng repo không có Kafka. Cơ chế đang chạy là outbox + Redis pub/sub. | `docker-compose.yml`, `services/` | Kế hoạch bám theo cơ chế đang chạy |

---

## 1. Goal & Requirements

### 1.1 Trải nghiệm đích

1. **Đang mở app**: có tin nhắn hoặc hoạt động mới thì banner trượt xuống từ trên, tự ẩn sau khoảng 4 giây, bấm vào mở đúng màn. Không hiện banner cho cuộc chat đang mở.
2. **Chuông**: badge đúng số chưa đọc, màn thông báo có đủ loại, có lọc, đánh dấu đã đọc từng cái và tất cả.
3. **App ở nền hoặc đã tắt**: push hệ thống trên iOS và Android, bấm vào mở đúng màn.
4. **Cài đặt**: bật/tắt theo nhóm (Tin nhắn, Cộng đồng, Chuyến đi, Đặt chỗ).

### 1.2 Scope

| In | Out |
| --- | --- |
| App Flutter iOS + Android | Đổi UI thông báo trên web |
| Banner trong app, trung tâm thông báo, push FCM/APNs | SMS, email mới |
| Chat, cộng đồng, chuyến đi, đặt chỗ | Thông báo marketing / broadcast từ admin |
| VI + EN | Gộp `hotel_notification` / `partner_notification` (A10) |

### 1.3 Acceptance Criteria

- [ ] AC-1: A nhắn B khi B đang mở app ở màn khác: B thấy banner trong vòng 3 giây, bấm vào mở đúng cuộc trò chuyện.
- [ ] AC-2: B đang ở chính cuộc trò chuyện đó: không banner.
- [ ] AC-3: Cuộc trò chuyện bị mute, hoặc nhóm thông báo bị tắt: không banner, không push.
- [ ] AC-4: Nhà hàng duyệt đơn của B: B thấy thông báo trên mobile.
- [ ] AC-5: Tự like / tự bình luận bài của mình: không sinh thông báo.
- [ ] AC-6: Like rồi bỏ like nhiều lần: tối đa một thông báo cho cặp (người like, bài).
- [ ] AC-7: User chỉ đọc và đánh dấu được thông báo của chính mình.
- [ ] AC-8: Đăng xuất rồi đăng nhập tài khoản khác trên cùng máy: không nhận push của tài khoản cũ.
- [ ] AC-9: Từ chối quyền push: banner và trung tâm thông báo vẫn chạy.

---

## 2. Architecture & Service Boundaries

```text
 social-service                           trip-service
 like / comment / follow / post           trip member / itinerary / expense
        │ cùng transaction                        │ outbox cùng transaction
        ▼                                         ▼ worker, retry
 NotificationService  ◄──── POST /internal/notifications (service auth, idempotent)
        │ INSERT app_notifications
        │ after commit
        ├──► Redis pub/sub ──► SSE /api/social/notifications/events ──► banner + badge
        └──► FCM (kiểm tra preference, mute) ──► Android / APNs iOS
```

- `social-service` sở hữu hộp thư mới vì đã có sẵn Firebase Admin, token thiết bị, SSE + Redis. Không tạo microservice mới.
- `trip-service` không đụng DB của social; chỉ gọi internal endpoint từ outbox worker. Gọi lỗi không làm hỏng thao tác của người dùng.
- Thông báo khách sạn / partner **giữ nguyên chủ sở hữu** ở `trip-service`; mobile gộp ở client như web đang làm.

---

## 3. API & Event Contracts

| Method | Path | Auth | Ghi chú |
| --- | --- | --- | --- |
| `GET` | `/api/social/notifications?cursor=&limit=20` | JWT | Phân trang cursor, mới nhất trước |
| `GET` | `/api/social/notifications/unread-count` | JWT | `{ "count": 7 }` |
| `POST` | `/api/social/notifications/{id}/read` | JWT | 404 nếu không phải của mình |
| `POST` | `/api/social/notifications/read-all` | JWT | |
| `GET` | `/api/social/notifications/events` | JWT | SSE, event `notification.created`; cần route stream riêng ở gateway như chat |
| `GET`, `PUT` | `/api/social/notifications/preferences` | JWT | 4 nhóm bật/tắt |
| `PUT`, `DELETE` | `/api/social/devices` | JWT | `{ token, platform: IOS\|ANDROID, locale }` |
| `POST` | `/internal/notifications` | service auth | Idempotent theo `dedupeKey`, không public qua gateway |

Payload chung cho REST, SSE và FCM `data`:

```json
{
  "id": "uuid",
  "type": "POST_COMMENTED",
  "category": "COMMUNITY",
  "actor": { "id": "uuid", "displayName": "Linh", "avatarUrl": "..." },
  "target": { "kind": "POST", "id": "uuid" },
  "params": { "preview": "Chỗ này đẹp quá" },
  "readAt": null,
  "createdAt": "2026-12-17T08:30:00Z"
}
```

Server trả `type` + `params`, app tự dựng câu VI/EN. Client map `target.kind` sang route nội bộ, không nhận URL tự do từ server.

---

## 4. Data Model & Migrations

Flyway mới trong `social-service`, chỉ thêm bảng, không sửa bảng cũ:

```sql
CREATE TABLE app_notifications (
  id           UUID PRIMARY KEY,
  recipient_id UUID        NOT NULL,
  actor_id     UUID,
  type         VARCHAR(64) NOT NULL,
  category     VARCHAR(32) NOT NULL,
  target_kind  VARCHAR(32) NOT NULL,
  target_id    UUID        NOT NULL,
  params       JSONB       NOT NULL DEFAULT '{}',
  dedupe_key   VARCHAR(255) NOT NULL,
  read_at      TIMESTAMPTZ,
  created_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (recipient_id, dedupe_key)
);
CREATE INDEX ON app_notifications (recipient_id, created_at DESC, id DESC);
CREATE INDEX ON app_notifications (recipient_id) WHERE read_at IS NULL;

CREATE TABLE notification_preferences (
  user_id   UUID    PRIMARY KEY,
  messages  BOOLEAN NOT NULL DEFAULT true,
  community BOOLEAN NOT NULL DEFAULT true,
  trips     BOOLEAN NOT NULL DEFAULT true,
  bookings  BOOLEAN NOT NULL DEFAULT true
);
```

- Token mobile dùng lại `chat_fcm_tokens` với `device_type = IOS | ANDROID`, thêm cột nullable `locale`.
- Tin nhắn chat **không** ghi vào `app_notifications` (đã có unread count riêng); chỉ đi qua SSE chat và push.
- Rollback: tắt feature flag; bảng mới để nguyên không ảnh hưởng luồng cũ.

---

## 5. Security & Trust Boundaries

- `recipient_id` và chủ token lấy từ JWT, không nhận từ client.
- `/internal/notifications` dùng service auth hiện có (`InternalServiceAuthorizer`); có test xác nhận gateway chặn từ ngoài.
- Kiểm tra quyền xem tại thời điểm sinh: bài private, người bị block, người đã rời chuyến không nhận thông báo.
- Không log nội dung tin nhắn, preview hay token (sửa luôn A6).
- APNs key `.p8` và service account Firebase chỉ ở backend / Firebase Console / Codemagic secret, không commit.

---

## 6. Devil's Advocate & Tradeoffs

| Vấn đề | Quyết định |
| --- | --- |
| Bài viral: 500 like = 500 push | Gộp theo (bài, loại) trong cửa sổ 10 phút: "Linh và 12 người khác đã thích bài của bạn" |
| Người có nhiều follower đăng bài: fan-out lớn | Ghi theo lô ở worker, mặc định chỉ vào trung tâm thông báo, không push |
| Lịch trình sửa liên tục khi cộng tác | Gộp theo (chuyến, người sửa) trong 10 phút |
| SSE chết khi app vào nền | Đóng stream khi `paused`, mở lại + tải bù khi `resumed`; nền do push lo |
| Cùng lúc nhận SSE và push ở foreground | Foreground chỉ hiện banner từ SSE, bỏ qua push; dedupe theo `id` |
| Redis mất kết nối | Thông báo vẫn nằm trong DB, app tải bù khi mở lại |

Phương án đã loại:

- **Microservice notification riêng**: trái guardrail, thêm một service phải deploy trên VPS.
- **Chỉ polling**: tốn pin, không đạt AC-1.
- **Gộp toàn bộ bảng thông báo cũ về một chỗ**: migration dữ liệu xuyên service, rủi ro cao, người dùng không được thêm gì.
- **`flutter_local_notifications` cho banner trong app**: hiện ngoài UI app và đòi quyền hệ thống; banner tự vẽ chạy được kể cả khi user từ chối quyền.

---

## 7. Phased Implementation Tasks & Verification

Mỗi phase là một PR vào `dev`, chạy được độc lập.

### Phase 1 — Banner + lấp lỗ hổng (chỉ mobile, không đổi backend)
- [ ] Widget banner trong app, gắn ở root, điều khiển bằng Riverpod
- [ ] Nghe SSE chat (tin mới) và SSE partner (đặt chỗ)
- [ ] Thêm nguồn `/api/partners/notifications` vào màn thông báo (A1)
- [ ] Tải lại khi app `resumed` (A3), deep link khi bấm (A4), thống nhất badge chat (A5)
- [ ] l10n VI/EN, unit + widget test

### Phase 2 — Thông báo cộng đồng
- [ ] Migration + `NotificationService` + REST + SSE trong `social-service`, route gateway
- [ ] Sinh thông báo: like bài, bình luận, trả lời, like bình luận, follow, bài mới từ người đang follow
- [ ] Bỏ log nội dung tin nhắn (A6)
- [ ] Mobile: loại thông báo mới, filter "Cộng đồng", avatar người thực hiện

### Phase 3 — Thông báo chuyến đi
- [ ] Internal endpoint + outbox worker ở `trip-service`
- [ ] Sinh thông báo: thành viên mới, sửa lịch trình (gộp), bình luận mục lịch trình, khoản chi mới, lời mời

### Phase 4 — Push iOS + Android
- [ ] `firebase_messaging`, xin quyền sau đăng nhập, đăng ký token, huỷ khi đăng xuất
- [ ] Android: google-services plugin, `POST_NOTIFICATIONS`, notification channels (A8)
- [ ] iOS: entitlement, background mode, cập nhật provisioning trong `codemagic.yaml` (A9)
- [ ] Backend: APNs/Android config trong payload, sửa dọn token (A7)
- [ ] Push cho chat + các nhóm của Phase 2, 3. Push cho khách sạn/partner đi qua internal endpoint ở chế độ push-only

### Phase 5 — Cài đặt thông báo
- [ ] Màn bật/tắt 4 nhóm trong Settings, backend tôn trọng preference

### Verification

```powershell
cd apps/mobile/tripsense; flutter analyze; flutter test
```

```powershell
./mvnw -pl services/social-service,services/trip-service,services/api-gateway -am test
```

Push cần thử trên máy Android thật và iPhone thật (bản TestFlight). Trên máy Windows này không build được iOS, phần iOS đi qua Codemagic.

---

## 8. Cần chuẩn bị bên ngoài code (chỉ cho Phase 4)

1. Quyền vào Firebase project: thêm app Android `com.tripsense.app` (và `com.tripsense.app.dev` cho flavor dev) và app iOS `com.tripsense.travel`.
2. Apple Developer: bật capability Push Notifications cho `com.tripsense.travel`, tạo APNs Auth Key `.p8`, upload lên Firebase.
3. Codemagic: cập nhật `GOOGLE_SERVICES_JSON`, `GOOGLE_SERVICE_INFO_PLIST`.
4. VPS: đặt `FIREBASE_CREDENTIALS_JSON` cho `social-service`.

## 9. Câu hỏi mở (đã có mặc định)

| Câu hỏi | Mặc định nếu không nói gì |
| --- | --- |
| "Tin mới" nghĩa là gì? | Bài mới từ người mình follow. Tin tức do admin gửi cho toàn bộ user nằm ngoài scope |
| Có push khi tắt app không? | Có, ở Phase 4 |
| Web có làm cùng không? | Không, scope này chỉ mobile |

---

## Human Approval Gate

`STATUS: DONE` (code xong 2026-12-17; push trên máy thật chờ key, xem [hướng dẫn setup](./mobile-in-app-notifications-push-setup.md))
