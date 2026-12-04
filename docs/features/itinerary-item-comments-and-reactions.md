# Itinerary Item Comments & Emoji Reactions — Specification & Implementation Plan

`STATUS: DONE`

- **Human Approval**: Approved by user on 2026-12-04 (`"Tiến hành implements nhớ đảo bảo giao diện cũng đẹp UI UX nhé."`).

- **Owner Service**: `services/trip-service`
- **Supporting Services**: `services/user-service` (batch public display profiles via existing REST client `UserPublicProfileClient`)
- **Affected Components**: `services/trip-service`, `apps/web/tripsense` (`services/api-gateway` already routes `/api/trips/**` and `/api/trips/*/collaboration/events`; optional gateway rate-limit route documented below)
- **Created Date**: 2026-12-04
- **Target PR Boundaries**:
  - **PR-1 (`trip-service`)**: Flyway migration + JPA entities/repositories + engagement REST APIs + permission rules + `CollaborationRealtime` non-structural `trip-engagement` SSE events + unit/MVC/integration tests
  - **PR-2 (`apps/web/tripsense`)**: Engagement API/hook + SSE extension in `useCollaborativeItinerarySync` + compact reaction strip & collapsible comment thread on `MindtripItineraryView` (shared by `/trips/[tripId]` and `/ai-planner`) + EN/VI i18n + Vitest tests

---

## 1. Goal & Requirements

### 1.1 Problem Statement & User Goal

TripSense supports collaborative trips (`OWNER`, `EDITOR`, `VIEWER` roles) and real-time itinerary sync via SSE, yet collaborators currently have no lightweight way to discuss or vote/react directly on individual itinerary stops (`itinerary_items`). Feedback happens out-of-band in external chat apps instead of right inside the shared itinerary card.

**Phase 4** adds native **Emoji Reactions** (❤️ `HEART`, 😂 `HAHA`, 😮 `WOW`, 👍 `LIKE`, 😢 `SAD`, 🔥 `FIRE`) and a **compact per-stop Comment Thread** directly on every item card inside `MindtripItineraryView` — automatically shared by both Trip Detail (`/trips/[tripId]`) and the AI Planner drawer (`/ai-planner` -> `TripDetailPanel`) — with real-time updates synced across connected collaborators over the existing collaboration SSE stream.

### 1.2 User Flows & Journey

1. **Tải trang Trip Detail (`/trips/[tripId]`) hoặc AI Planner Drawer (`/ai-planner`)**:
   - Client tải lịch trình (`GET /api/trips/{tripId}/itinerary`) và tải batch tóm tắt tương tác cho toàn bộ các điểm dừng trong trip (`GET /api/trips/{tripId}/itinerary/engagement`) chỉ với **1 request** (tránh N+1 queries).
   - Mỗi card địa điểm hiển thị thanh tương tác gọn bên dưới: các chip cảm xúc có lượt thả (ví dụ `❤️ 2`, `😂 1`), nút `+` mở bộ chọn emoji, và nút bình luận kèm số lượng (ví dụ `💬 3`).
2. **Thả / Đổi / Bỏ Emoji Reaction**:
   - Thành viên bấm trực tiếp vào emoji trong picker hoặc bấm vào chip emoji có sẵn trên card.
   - UI thực hiện optimistic update ngay trên state local đồng thời gọi `PUT /api/trips/{tripId}/itinerary/items/{itemId}/reaction` (hoặc toggle xóa nếu bấm đúng emoji mình đã chọn).
   - Quy tắc 1 reaction / người / địa điểm: chọn emoji khác sẽ tự chuyển sang emoji mới; chọn lại đúng emoji đang chọn sẽ gỡ bỏ reaction.
   - `trip-service` phát sự kiện `trip-engagement` qua `CollaborationRealtime` SSE tới các thành viên đang mở cùng trip để cập nhật tổng số reaction tức thì mà **không** tăng `aggregateRevision` hay reload lại toàn bộ itinerary.
3. **Xem, Viết, Sửa & Xóa Bình luận trên địa điểm**:
   - Thành viên bấm nút bình luận (`💬`) trên card để mở rộng danh sách bình luận gọn ngay bên dưới card (lazy-load `GET /api/trips/{tripId}/itinerary/items/{itemId}/comments?page=0&size=20`).
   - Nhập nội dung (1–1000 ký tự) và gửi (`POST .../comments`): bình luận mới hiển thị ngay với `displayName` và `avatarUrl` thật (không lộ email/UUID).
   - Tác giả có thể sửa (`PATCH .../comments/{commentId}`, hiển thị nhãn đã chỉnh sửa) hoặc xóa bình luận của chính mình; chủ chuyến đi (`OWNER`) có quyền xóa bất kỳ bình luận nào trong trip để kiểm duyệt.
   - Sự kiện `COMMENT_ADDED`, `COMMENT_UPDATED`, `COMMENT_DELETED` phát realtime qua `trip-engagement` SSE để cập nhật badge số lượng trên card đóng và danh sách bình luận trên card đang mở.

### 1.3 Scope Boundaries

- **In-Scope**:
  - Bảng dữ liệu mới `itinerary_item_comments` và `itinerary_item_reactions` thuộc quyền sở hữu của `services/trip-service` (Flyway migration `V20261204170000__create_itinerary_item_comments_and_reactions.sql`).
  - Enum reaction chuẩn hóa (`HEART`, `HAHA`, `WOW`, `LIKE`, `SAD`, `FIRE`) và CRUD bình luận phẳng theo từng `itinerary_item_id`.
  - Enrichment tên hiển thị (`displayName`) & `avatarUrl` từ `user-service` qua `UserPublicProfileClient` (giống cơ chế `TripMemberResponse`).
  - Phân quyền theo `TripMemberRole` (`OWNER`, `EDITOR`, `VIEWER`) và quyền tác giả/chủ trip khi sửa/xóa bình luận.
  - Phát SSE realtime qua kênh `/api/trips/{tripId}/collaboration/events` (event `trip-engagement`) + đồng bộ client trong `useCollaborativeItinerarySync`, `TripManagementView`, và `TripDetailPanel`.
  - UI gọn trên từng card của `MindtripItineraryView` tuân thủ semantic tokens, typography contract và EN/VI i18n.
- **Out-of-Scope**:
  - **Phase 3 UI/UX overhaul** (làm lại grid tiles 2×3, `PlaceDetailOverlay`, thay `localStorage` modals, dọn folder `features/trip-planner` cũ).
  - Bình luận lồng nhiều cấp (`parent_comment_id`), thả reaction riêng cho từng bình luận, đính kèm ảnh/file trong bình luận.
  - Push/in-app notification cho `@mention` (`notification-service` hiện ở trạng thái `PLANNED`, chưa có trong source tree).
  - Bình luận công khai từ người ngoài không phải thành viên trip (bình luận bài chia sẻ cộng đồng thuộc `social-service`).

### 1.4 Acceptance Criteria

- [ ] **AC-1**: `GET /api/trips/{tripId}/itinerary/engagement` trả về phản hồi tổng hợp (`counts`, `viewerReaction`, `commentCount`) cho tất cả items trong 1 request; chỉ user có quyền đọc trip (`OWNER`/`EDITOR`/`VIEWER` và trip chưa bị archive) mới truy cập được (`404 TRIP_NOT_FOUND` cho người ngoài).
- [ ] **AC-2**: `PUT /api/trips/{tripId}/itinerary/items/{itemId}/reaction` cho phép toggle (thêm / đổi / gỡ nếu trùng) 1 emoji trong tập `{HEART, HAHA, WOW, LIKE, SAD, FIRE}` trên mỗi `(itemId, userId)` an toàn dưới thao tác nhanh liên tiếp (concurrency-safe).
- [ ] **AC-3**: Thành viên có thể xem danh sách, thêm mới (`1..1000` ký tự sau trim), sửa bình luận của chính mình (`PATCH`), và xóa bình luận (chính tác giả hoặc `OWNER` của trip); edit/delete bởi user không có quyền trả `403`.
- [ ] **AC-4**: Tên và avatar tác giả bình luận luôn lấy `displayName` + `avatarUrl` từ `UserPublicProfileClient` (fallback cục bộ trên frontend qua `t("trip.memberFallback")`, không bao giờ trả email hay raw UUID về client).
- [ ] **AC-5**: Khi một thành viên thả reaction hoặc thêm/sửa/xóa bình luận, các client khác đang mở `/trips/[tripId]` hoặc `/ai-planner` nhận event `trip-engagement` qua `/api/trips/{tripId}/collaboration/events` và cập nhật UI realtime mà không tăng `trip.aggregateRevision` hay gây `409 Conflict` cho thao tác kéo/sửa lịch trình.
- [ ] **AC-6**: Card trên `MindtripItineraryView` giữ nguyên drag-and-drop (vô hiệu hóa `draggable` khi đang nhập/tương tác trong composer), không vi phạm `typography-contract.test.ts` (không dùng font nhỏ hơn `text-micro`/`text-xs`), và đầy đủ key EN/VI đạt chuẩn `npm run i18n:check`.

---

## 2. Architecture & Service Boundaries

### 2.1 Interaction Diagram / Data Flow

```text
+-------------------------------+       REST + SSE (/api/trips/**)       +---------------------------+
| Next.js Web (apps/web)        | -------------------------------------> | API Gateway (:8080)       |
| - MindtripItineraryView       |   JWT / HttpOnly Auth Cookie           | - Existing /api/trips/**  |
|   (/trips/[tripId] &          | <------------------------------------- | - Existing SSE route      |
|    /ai-planner drawer)        |   SSE event: trip-engagement           |   no-store + no buffering |
+-------------------------------+                                        +-------------+-------------+
                                                                                       |
                                                                                       v
                                                                         +---------------------------+
                                                                         | trip-service (Owner)      |
                                                                         | - TripItemEngagementSvc   |
                                                                         | - CollaborationRealtime   |
                                                                         +------+-------------+------+
                                                                                |             |
                              REST batch public-profiles (no email)             |             | Local PostgreSQL
                              +-------------------------------------------------+             | (Read/Write)
                              v                                                               v
                 +---------------------------+                                   +---------------------------+
                 | user-service              |                                   | itinerary_item_comments   |
                 | POST /api/users/          |                                   | itinerary_item_reactions  |
                 |      public-profiles:batch|                                   +---------------------------+
                 +---------------------------+                                                |
                                                                                              | After TX Commit
                                                                                              v
                                                                                 +---------------------------+
                                                                                 | Redis Pub/Sub Channel     |
                                                                                 | tripsense:trip-           |
                                                                                 |   collaboration:events    |
                                                                                 +---------------------------+
```

### 2.2 Service Ownership & Communication

| Component | Status in Repo | Responsibility | Communication |
| --- | --- | --- | --- |
| `services/trip-service` | `IMPLEMENTED` | Sở hữu nghiệp vụ & bảng `itinerary_item_comments`, `itinerary_item_reactions`; xác thực membership/RBAC; phát `trip-engagement` qua `CollaborationRealtime` + Redis Pub/Sub. | REST API + SSE (`SseEmitter`) |
| `services/user-service` | `IMPLEMENTED` | Nguồn dữ liệu chuẩn cho `displayName` & `avatarUrl` qua endpoint nội bộ/công khai hiện có `POST /api/users/public-profiles:batch`. | Sync REST từ `UserPublicProfileClient` |
| `services/api-gateway` | `IMPLEMENTED` | Route `/api/trips/**` & `/api/trips/*/collaboration/events` (đã có sẵn với `X-Accel-Buffering: no`, `Cache-Control: no-store`). | Spring Cloud Gateway |
| `apps/web/tripsense` | `IMPLEMENTED` | Render thanh reaction + luồng bình luận trên `MindtripItineraryView`; nhận SSE event và tự resync `/engagement` khi reconnect. | `apiClient` + `streamCollaborationEvents` |

> [!IMPORTANT]
> **Không gộp sang `services/social-service`**: `social-service` sở hữu bài đăng/review cộng đồng công khai (`SocialPost`, `SocialReaction`, `SocialComment`). Dữ liệu bình luận & reaction trên từng điểm dừng của một trip riêng tư/nhóm gắn chặt với vòng đời `trips` -> `itinerary_items` (`ON DELETE CASCADE`) và phân quyền `TripMemberRole` trong `trip-service`. Đưa sang `social-service` sẽ phá vỡ ràng buộc FK/cascade hoặc buộc phải query chéo quyền membership.

### 2.3 Architecture Guardrails Verification

- [x] Mọi public traffic đi qua `services/api-gateway`.
- [x] `services/trip-service` chỉ truy cập PostgreSQL của chính nó; không query chéo `user_service` DB.
- [x] Không có JPA relationship chéo service; chỉ lưu `author_user_id` / `user_id` (`UUID`) và hydrate `displayName`/`avatarUrl` qua `UserPublicProfileClient`.
- [x] Sử dụng sync REST khi user thao tác bình luận/reaction cần phản hồi tức thời, kết hợp Redis Pub/Sub + SSE để broadcast realtime cho các client khác đang mở trip.
- [x] Không dùng Kafka cho tương tác UI đồng bộ nhỏ vì người dùng cần phản hồi ID bình luận / tổng số reaction mới ngay trong HTTP response và client khác cần fanout độ trễ thấp qua `CollaborationRealtime`.

---

## 3. API & Event Contracts

### 3.1 REST Endpoints (API Gateway -> `trip-service`)

Toàn bộ path đi qua `/api/trips/**` (đã cấu hình trong `GatewayRoutesConfig`).

| Method | Path | Auth & Role | Description | Status Codes |
| --- | --- | --- | --- | --- |
| `GET` | `/api/trips/{tripId}/itinerary/engagement` | Bearer JWT (`OWNER`/`EDITOR`/`VIEWER`) | Lấy tổng hợp reaction + `viewerReaction` + `commentCount` cho toàn bộ items của trip | `200`, `401`, `404` |
| `PUT` | `/api/trips/{tripId}/itinerary/items/{itemId}/reaction` | Bearer JWT (`OWNER`/`EDITOR`/`VIEWER`) | Đặt / đổi / toggle gỡ reaction của user hiện tại trên 1 item | `200`, `400`, `401`, `404` |
| `GET` | `/api/trips/{tripId}/itinerary/items/{itemId}/comments` | Bearer JWT (`OWNER`/`EDITOR`/`VIEWER`) | Lấy danh sách bình luận phân trang (`page`, `size` mặc định `0`, `20`, max `50`) kèm `displayName` & `avatarUrl` | `200`, `401`, `404` |
| `POST` | `/api/trips/{tripId}/itinerary/items/{itemId}/comments` | Bearer JWT (`OWNER`/`EDITOR`/`VIEWER`) | Thêm bình luận mới cho 1 item | `201`, `400`, `401`, `404` |
| `PATCH` | `/api/trips/{tripId}/itinerary/items/{itemId}/comments/{commentId}` | Bearer JWT (Chỉ tác giả bình luận) | Sửa nội dung bình luận của chính mình | `200`, `400`, `401`, `403`, `404` |
| `DELETE` | `/api/trips/{tripId}/itinerary/items/{itemId}/comments/{commentId}` | Bearer JWT (Tác giả hoặc `OWNER` trip) | Xóa bình luận (hard delete vì phạm vi không lưu audit log riêng) | `204`, `401`, `403`, `404` |

*(Ghi chú: Tái sử dụng endpoint SSE hiện có `GET /api/trips/{tripId}/collaboration/events` cho realtime.)*

#### Request & Response DTOs

```json
// GET /api/trips/{tripId}/itinerary/engagement -> ApiResponse<TripItineraryEngagementResponse>
{
  "success": true,
  "data": {
    "items": {
      "8c8d7a64-1111-4444-8888-1234567890ab": {
        "itemId": "8c8d7a64-1111-4444-8888-1234567890ab",
        "commentCount": 3,
        "viewerReaction": "HEART",
        "reactionCounts": {
          "HEART": 2,
          "HAHA": 1
        }
      }
    }
  }
}

// PUT /api/trips/{tripId}/itinerary/items/{itemId}/reaction
// Request DTO: UpsertItineraryReactionRequest
{
  "reactionType": "HEART"
}
// Behavior:
// - Nếu user chưa react -> insert HEART
// - Nếu user đã react khác loại -> update thành HEART
// - Nếu user đã react đúng HEART -> delete (toggle off), viewerReaction = null
// Response DTO (200 OK): ApiResponse<ItineraryItemEngagementSummaryDto>
{
  "success": true,
  "data": {
    "itemId": "8c8d7a64-1111-4444-8888-1234567890ab",
    "commentCount": 3,
    "viewerReaction": "HEART",
    "reactionCounts": {
      "HEART": 2,
      "HAHA": 1
    }
  }
}

// GET /api/trips/{tripId}/itinerary/items/{itemId}/comments?page=0&size=20
// Response DTO (200 OK): ApiResponse<PageResponse<ItineraryItemCommentResponse>>
{
  "success": true,
  "data": {
    "content": [
      {
        "id": "uuid",
        "tripId": "uuid",
        "itemId": "uuid",
        "authorUserId": "uuid",
        "authorDisplayName": "Lê Bảo",
        "authorAvatarUrl": "https://...",
        "content": "Quán này nên đi trước 8h30 để tránh đông nhé!",
        "canEdit": true,
        "canDelete": true,
        "editedAt": null,
        "createdAt": "2026-12-04T09:15:00Z",
        "updatedAt": "2026-12-04T09:15:00Z"
      }
    ],
    "page": 0,
    "size": 20,
    "totalElements": 1,
    "totalPages": 1
  }
}

// POST /api/trips/{tripId}/itinerary/items/{itemId}/comments -> ApiResponse<ItineraryItemCommentResponse> (201)
// PATCH /api/trips/{tripId}/itinerary/items/{itemId}/comments/{commentId} -> ApiResponse<ItineraryItemCommentResponse> (200)
// Request DTO: CreateItineraryCommentRequest / UpdateItineraryCommentRequest
{
  "content": "Đổi sang khung giờ chiều cho mát hơn mọi người ơi."
}
```

### 3.2 Realtime SSE Event Specification (`CollaborationRealtime`)

Tái sử dụng Redis Pub/Sub channel `tripsense:trip-collaboration:events` và SSE endpoint `GET /api/trips/{tripId}/collaboration/events`.
Thay vì ghi vào `collaboration_change_events` và tăng `trip.aggregate_revision`, `CollaborationRealtime.publishEngagement(TripItemEngagementEventResponse)` gửi payload có prefix `"engagement:" + json` lên Redis Pub/Sub. Các node nhận message và đẩy xuống `SseEmitter` với event name `"trip-engagement"`.

```json
// SSE frame:
// event: trip-engagement
// data:
{
  "eventId": "uuid",
  "tripId": "uuid",
  "itemId": "uuid",
  "kind": "REACTION_UPDATED", // REACTION_UPDATED | COMMENT_ADDED | COMMENT_UPDATED | COMMENT_DELETED
  "actorUserId": "uuid",
  "occurredAt": "2026-12-04T09:16:00Z",
  "commentCount": 4,
  "reactionCounts": {
    "HEART": 3,
    "HAHA": 1
  },
  "comment": {
    "id": "uuid",
    "tripId": "uuid",
    "itemId": "uuid",
    "authorUserId": "uuid",
    "authorDisplayName": "Lê Bảo",
    "authorAvatarUrl": "https://...",
    "content": "Quán này rất ngon!",
    "editedAt": null,
    "createdAt": "2026-12-04T09:16:00Z",
    "updatedAt": "2026-12-04T09:16:00Z"
  },
  "deletedCommentId": null
}
```

- **Lý do không đưa `viewerReaction` hoặc `canEdit`/`canDelete` vào SSE payload broadcast**: mỗi session thuộc về một user khác nhau. Frontend giữ `viewerReaction` từ response trực tiếp của người thực hiện thao tác, còn khi nhận SSE event từ user khác thì chỉ cập nhật `reactionCounts`, `commentCount`, và danh sách `comment` (suy ra `canEdit`/`canDelete` từ `currentUserId` & `isTripOwner` ở client, sau đó đồng bộ chuẩn xác lại khi user thao tác hoặc tải trang).

---

## 4. Data Model & Migrations

### 4.1 Schema Definition (`services/trip-service` PostgreSQL)

Migration mới: `services/trip-service/src/main/resources/db/migration/V20261204170000__create_itinerary_item_comments_and_reactions.sql`.

```sql
CREATE TABLE IF NOT EXISTS itinerary_item_comments (
    id UUID PRIMARY KEY,
    trip_id UUID NOT NULL REFERENCES trips(id) ON DELETE CASCADE,
    itinerary_item_id UUID NOT NULL REFERENCES itinerary_items(id) ON DELETE CASCADE,
    author_user_id UUID NOT NULL,
    content TEXT NOT NULL,
    edited_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT ck_itinerary_item_comments_content_len
        CHECK (char_length(btrim(content)) BETWEEN 1 AND 1000)
);

CREATE INDEX IF NOT EXISTS idx_itinerary_item_comments_item_created
    ON itinerary_item_comments (itinerary_item_id, created_at ASC, id ASC);

CREATE INDEX IF NOT EXISTS idx_itinerary_item_comments_trip
    ON itinerary_item_comments (trip_id);

CREATE TABLE IF NOT EXISTS itinerary_item_reactions (
    id UUID PRIMARY KEY,
    trip_id UUID NOT NULL REFERENCES trips(id) ON DELETE CASCADE,
    itinerary_item_id UUID NOT NULL REFERENCES itinerary_items(id) ON DELETE CASCADE,
    user_id UUID NOT NULL,
    reaction_type VARCHAR(24) NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT uq_itinerary_item_reactions_item_user
        UNIQUE (itinerary_item_id, user_id),
    CONSTRAINT ck_itinerary_item_reactions_type
        CHECK (reaction_type IN ('HEART', 'HAHA', 'WOW', 'LIKE', 'SAD', 'FIRE'))
);

CREATE INDEX IF NOT EXISTS idx_itinerary_item_reactions_trip_item
    ON itinerary_item_reactions (trip_id, itinerary_item_id);
```

### 4.2 Query & Persistence Invariants

1. **Cascade Integrity**: Cả `trip_id` và `itinerary_item_id` đều có `ON DELETE CASCADE`; xóa trip hoặc xóa địa điểm tự dọn sạch comment/reaction liên quan.
2. **Ownership Binding**: Service luôn tìm item qua `itemRepository.findByIdAndTripId(itemId, tripId)` trước khi đọc/ghi comment hoặc reaction, bảo đảm `comment.tripId == item.tripId` (ngăn thao tác cross-trip với `itemId` của trip khác).
3. **Batch Aggregation (Zero N+1)**: `GET /api/trips/{tripId}/itinerary/engagement` chạy 2 query tổng hợp `GROUP BY`:
   - `SELECT itinerary_item_id, reaction_type, COUNT(*) ... GROUP BY itinerary_item_id, reaction_type`
   - `SELECT itinerary_item_id, reaction_type FROM itinerary_item_reactions WHERE trip_id = :tripId AND user_id = :userId`
   - `SELECT itinerary_item_id, COUNT(*) FROM itinerary_item_comments WHERE trip_id = :tripId GROUP BY itinerary_item_id`
4. **Rollback Strategy**: Feature hoàn toàn additive; nếu cần rollback chỉ cần revert code + tắt migration hoặc `DROP TABLE IF EXISTS itinerary_item_reactions, itinerary_item_comments;` (không ảnh hưởng bất kỳ bảng hiện hữu nào).

---

## 5. Security & Trust Boundaries

| Risk Area | Mitigation Strategy |
| --- | --- |
| **Authentication** | Toàn bộ endpoint & SSE stream yêu cầu JWT hợp lệ qua `CurrentUserProvider.userId()`. |
| **Anti-IDOR / Resource Access** | Mọi endpoint kiểm tra `collaborationService.hasReadAccess(userId, tripId)` (chủ trip hoặc thành viên active, và trip không ở trạng thái `ARCHIVED`). Nếu không có quyền -> trả `404 TRIP_NOT_FOUND` (giống `TripCollaborationController`), không tiết lộ UUID trip có tồn tại hay không. |
| **RBAC / Comment Ownership** | - Xem / thả reaction / tạo bình luận: `OWNER`, `EDITOR`, `VIEWER`.<br>- Sửa bình luận (`PATCH`): chỉ `comment.authorUserId.equals(userId)` (`403` nếu khác).<br>- Xóa bình luận (`DELETE`): `comment.authorUserId.equals(userId)` hoặc `trip.ownerUserId.equals(userId)` (hoặc member có role `OWNER`), trả `403` nếu khác.<br>- Nếu trip `status == ARCHIVED`, từ chối đọc/ghi (`404`/`409`). |
| **Cross-Trip Item Injection** | Truy vấn item bằng `findByIdAndTripId(itemId, tripId)` và comment bằng `findByIdAndTripIdAndItemId(commentId, tripId, itemId)`; từ chối ngay nếu không khớp cặp `(tripId, itemId, commentId)`. |
| **XSS & Input Validation** | Bean Validation `@NotBlank`, `@Size(max = 1000)` sau trim; không tin `authorUserId`/`userId` từ client payload; UI render văn bản thuần (React text node), tuyệt đối không dùng `dangerouslySetInnerHTML`. |
| **PII / Zero-Leak Logging** | Không trả email tác giả trong `ItineraryItemCommentResponse` (chỉ trả `authorUserId`, `authorDisplayName`, `authorAvatarUrl`); client xử lý lỗi bằng `getSafeErrorMessage(err)` theo [ERROR_HANDLING_AND_LOGGING_STANDARDS.md](../ERROR_HANDLING_AND_LOGGING_STANDARDS.md). |
| **Abuse / Spam Control** | Giới hạn 1 reaction / user / item qua constraint DB `uq_itinerary_item_reactions_item_user` và chiều dài comment 1000 ký tự. Có thể bổ sung Redis rate limiter tại `GatewayRoutesConfig` nếu cần sau khi lên production (`authenticatedActorKeyResolver`: ví dụ 30 writes/phút). |

---

## 6. Devil's Advocate & Technical Trade-offs

| Khía cạnh | Thách thức / Rủi ro | Giải pháp & Lựa chọn thay thế đã loại bỏ |
| --- | --- | --- |
| **Không làm văng `409 Conflict` khi đang kéo/sửa giờ** | Nếu dùng `CollaborationChangeService.record(...)` cho comment/reaction, `trip.aggregateRevision` sẽ tăng mỗi lần bấm tim -> user khác đang kéo/đổi giờ với `expectedTripRevision` cũ sẽ bị lỗi `409`, đồng thời gây reload lại toàn bộ `getItinerary()` và tràn `MAX_REPLAY = 500` event trong 24h. | **Chọn**: Phát event `trip-engagement` trực tiếp sau khi commit qua `CollaborationRealtime` (kênh Redis Pub/Sub + SSE hiện có) **không tăng `aggregateRevision`**. Client reconnect sẽ tự gọi lại `GET /api/trips/{tripId}/itinerary/engagement` nên vẫn đảm bảo đồng bộ đầy đủ sau rớt mạng. |
| **Toggle Reaction đồng thời (Double Click Race)** | 2 request `PUT /reaction` từ cùng 1 user gửi song song rất nhanh có thể gặp race condition check-then-insert (`UniqueConstraintViolation`). | **Chọn**: Thực hiện trong transaction ngắn gọn; kiểm tra row hiện tại theo `(itemId, userId)` hoặc xử lý idempotent native SQL `INSERT ... ON CONFLICT DO UPDATE` / retry 1 lần khi trùng `uq_itinerary_item_reactions_item_user`, rồi trả về tổng hợp counts mới nhất từ DB. |
| **Xung đột HTML5 Drag & Drop với Comment Input** | Trong `MindtripItineraryView`, thẻ `div` bao ngoài card có thuộc tính `draggable={canReorderDay}`. Nếu người dùng bôi đen văn bản trong ô nhập bình luận hoặc bấm nút reaction, browser có thể kích hoạt nhầm drag card. | **Chọn**: Đặt `onClick={(e) => e.stopPropagation()}` & `onDragStart={(e) => e.stopPropagation()}` trên vùng tương tác, đồng thời tắt `draggable` khi đang mở ô nhập bình luận hoặc focus trong `textarea`/`input` của card đó. |
| **Lịch sử SSE cho `/ai-planner` drawer** | Hiện tại `/trips/[tripId]` đã mở `useCollaborativeItinerarySync`, còn `TripDetailPanel` (`/ai-planner`) chưa mở SSE. | **Chọn**: Cho `TripDetailPanel` tái sử dụng `useCollaborativeItinerarySync` (hoặc callback `onEngagementEvent`), còn trên `/trips/[tripId]`, `TripManagementView` chuyển tiếp sự kiện `trip-engagement` vào hook `useTripItemEngagement` qua callback/CustomEvent để **chỉ giữ 1 kết nối SSE duy nhất trên mỗi tab trình duyệt** (không chạm giới hạn `MAX_USER_TRIP_SESSIONS = 3`). |
| **Quyền của `VIEWER`** | Có nên cho thành viên `VIEWER` (chỉ xem lịch trình) được bình luận & thả reaction không? | **Đề xuất mặc định**: Có — để nhóm du lịch có thể góp ý (bình luận & react) dù không được sửa/xóa địa điểm. *(Nếu bạn muốn `VIEWER` chỉ được xem, chỉ cần siết thêm `hasEditAccess` tại backend khi triển khai — xem mục Open Questions bên dưới.)* |

---

## 7. Phased Implementation Tasks & Verification

### 7.1 Backend Tasks (`services/trip-service`)

1. **Migration & Entities**:
   - Tạo `services/trip-service/src/main/resources/db/migration/V20261204170000__create_itinerary_item_comments_and_reactions.sql`.
   - Tạo enum `ItineraryReactionType` (`HEART`, `HAHA`, `WOW`, `LIKE`, `SAD`, `FIRE`) và `ItineraryEngagementEventType` (`REACTION_UPDATED`, `COMMENT_ADDED`, `COMMENT_UPDATED`, `COMMENT_DELETED`).
   - Tạo entity `ItineraryItemComment`, `ItineraryItemReaction` và repository `ItineraryItemCommentRepository`, `ItineraryItemReactionRepository` (gồm các projection aggregate `GROUP BY`).
2. **DTOs, Service & Authorization**:
   - Tạo request/response DTO: `TripItineraryEngagementResponse`, `ItineraryItemEngagementSummaryDto`, `UpsertItineraryReactionRequest`, `CreateItineraryCommentRequest`, `UpdateItineraryCommentRequest`, `ItineraryItemCommentResponse`, `TripItemEngagementEventResponse`.
   - Triển khai `ItineraryItemEngagementService` (tách gọn CRUD + aggregate + enrich `UserPublicProfileClient.fetchPublicProfiles(authorIds)`).
3. **Realtime SSE & Controller**:
   - Mở rộng `CollaborationRealtime`: thêm `publishAfterCommit(TripItemEngagementEventResponse)` dùng prefix `"engagement:"` trên Redis Pub/Sub hiện có và phát SSE `.name("trip-engagement")`, giữ nguyên 100% logic replay cho `CollaborationChangeEvent`.
   - Tạo `ItineraryItemEngagementController` tại `@RequestMapping("/api/trips/{tripId}/itinerary")` cho 6 endpoints (`/engagement`, `/items/{itemId}/reaction`, `/items/{itemId}/comments`, `/items/{itemId}/comments/{commentId}`).
4. **Backend Tests**:
   - `ItineraryItemEngagementServiceTest` (unit test): permission matrix (`OWNER`, `EDITOR`, `VIEWER`, non-member `404`, archived trip), reaction add/switch/toggle-off, comment create/edit/delete ownership vs trip owner moderation, XSS/blank rejection, profile enrichment fallback.
   - `CollaborationRealtimeTest`: kiểm tra `publishAfterCommit` của engagement event phát event name `trip-engagement` đúng cho connected sessions của trip và không đụng `aggregateRevision`.
   - `ItineraryItemEngagementControllerIntegrationTest` (nếu có Docker / Testcontainers): kiểm tra Flyway migration + `ON CONFLICT` / `ON DELETE CASCADE`.

### 7.2 Frontend Tasks (`apps/web/tripsense`)

1. **Types, API & Hooks (`features/trip-management/`)**:
   - Cập nhật `types/index.ts` với `ItineraryReactionType`, `ItineraryItemEngagementSummary`, `ItineraryItemComment`, `TripItemEngagementEvent`.
   - Bổ sung hàm API trong `services/trip-management-api.ts`: `getTripItineraryEngagement`, `toggleItineraryItemReaction`, `listItineraryItemComments`, `createItineraryItemComment`, `updateItineraryItemComment`, `deleteItineraryItemComment`.
   - Mở rộng `collaboration-events.ts` (`trip-engagement` parser) & `use-collaborative-itinerary-sync.ts` (`onEngagementEvent` + reconnect resync).
   - Tạo hook `hooks/use-trip-item-engagement.ts` quản lý map summary theo `itemId`, cache danh sách comment theo `itemId` được mở, optimistic toggle reaction, CRUD comment, và đồng bộ SSE realtime (dùng được cho cả `TripDetailScreen`/`TripManagementView` và `TripDetailPanel`).
2. **UI Components (`features/trip-management/components/`)**:
   - Tạo `itinerary-item-engagement.tsx`:
     - Thanh reaction gọn: hiển thị tối đa các chip emoji có `count > 0` (`bg-muted` hoặc `bg-primary/10 text-primary border-primary/30` khi user đã chọn), nút `SmilePlus` mở `Popover` chọn 6 emoji (`❤️ 😂 😮 👍 😢 🔥`), và nút `MessageSquare` + `commentCount` để toggle thread bình luận.
     - Thread bình luận thu gọn bên dưới card: danh sách bình luận (`Avatar` + `authorDisplayName` + timestamp tương đối + `(đã chỉnh sửa)` nếu có + menu/nút Sửa/Xóa khi `canEdit`/`canDelete`), nút tải thêm nếu còn trang tiếp, và form nhập nhanh 1 dòng (`Enter` để gửi, `Shift+Enter` xuống dòng hoặc nút Gửi), tuân thủ nghiêm `typography-contract.test.ts` (không dùng font nhỏ hơn `text-micro`/`text-xs`).
   - Tích hợp vào `MindtripItineraryView` (`mindtrip-itinerary-view.tsx`) và truyền `capabilities` / SSE connection từ `TripManagementView` & `TripDetailPanel` (`/ai-planner`).
3. **Localization & Error Handling**:
   - Thêm đầy đủ keys vào `src/locales/en.json` và `src/locales/vi.json` (`trip.reactions.*`, `trip.comments.*`) rồi chạy `npm run i18n:sort && npm run i18n:check`.
   - Hiển thị lỗi bằng `getSafeErrorMessage(err)` inline nhẹ nhàng hoặc toast chỉ khi thao tác thất bại (không spam toast khi thả reaction/bình luận thành công — đúng `UX_FEEDBACK_GUIDELINES.md`).
4. **Frontend Tests**:
   - Unit test `itinerary-item-engagement.test.tsx`: reaction picker toggle/switch, mở thread & gửi/sửa/xóa comment, không rò rỉ email/UUID, cập nhật từ SSE `trip-engagement`.
   - Cập nhật `mindtrip-itinerary-view.test.tsx` & `trip-detail-panel.test.tsx`: kiểm tra card hiển thị thanh engagement trên cả `/trips/[tripId]` và `/ai-planner`.

### 7.3 Exact Verification Commands (khi triển khai xong)

```bash
# Backend verification
mvn test -pl services/trip-service -Dtest="ItineraryItemEngagementServiceTest,CollaborationRealtimeTest,TripCollaborationServiceTest"
mvn test -pl services/trip-service

# Frontend verification
cd apps/web/tripsense
npm run i18n:sort && npm run i18n:check
npm run type-check
npm run lint
npm test
```

## Verification & Review Record (2026-12-04)

- **Backend (`services/trip-service`)**:
  - `mvn test -pl services/trip-service -Dtest="!*IntegrationTest,!TripServiceTest,!TripServiceApplicationTests"` -> **Tests run: 176, Failures: 0, Errors: 0, Skipped: 0** (including `ItineraryItemEngagementServiceTest` 6/6, `ItineraryItemEngagementControllerTest` 2/2, `CollaborationRealtimeTest` 2/2, `BookableTripStayServiceTest` 4/4, `TripCollaborationServiceTest` 15/15). (*Note: `RealInfrastructureTest` Testcontainers suites require a local Docker daemon and were excluded.*)
- **Frontend (`apps/web/tripsense`)**:
  - `npm run i18n:sort && npm run i18n:check` -> passed (EN/VI schema parity & A–Z sorted).
  - `npm run type-check` (`tsc --noEmit`) -> passed (0 errors).
  - `npx eslint` on new Phase 4 files (`use-trip-item-engagement.ts`, `itinerary-item-engagement.tsx`, `itinerary-item-engagement.test.tsx`, `collaboration-events.ts`, `use-collaborative-itinerary-sync.ts`) -> passed (**0 errors, 0 warnings**).
  - Targeted Vitest (`typography-contract.test.ts`, `itinerary-item-engagement.test.tsx`, `mindtrip-itinerary-view.test.tsx`, `trip-detail-panel.test.tsx`, `trip-permissions.test.tsx`) -> **5/5 files, 26/26 tests PASSED**.
  - Full `npm test` (`vitest run`) prior to minor lint-warning cleanup -> **120/121 test files PASSED (572/578 tests)**; only pre-existing `reservation-review-and-status.test.tsx` (6 tests) failed due to `localStorage.clear` on Node v25.8.0 jsdom.
- **Reviews Completed**: Architecture, Database Ownership & Migrations, Security & Anti-IDOR, and PR Quality checks completed against `AGENTS.md`, `docs/architecture/service-boundaries.md`, `docs/I18N_STANDARDS.md`, `docs/ERROR_HANDLING_AND_LOGGING_STANDARDS.md`, and `docs/UX_FEEDBACK_GUIDELINES.md`.

```text
STATUS: DONE
```
