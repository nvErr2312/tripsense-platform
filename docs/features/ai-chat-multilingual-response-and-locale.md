# AI Chat Multilingual Response & Locale-Aware Strategy — Specification & Implementation Plan

`STATUS: DONE`

- **Human Approval**: Approved by user on 2026-12-07 (`"Approved"`).

- **Owner Service**: `services/ai-service`
- **Affected Components**: `services/ai-service`, `apps/web/tripsense` (zero DB schema migrations; zero `services/api-gateway` changes — `/api/ai/**` already proxies JSON body & standard `Accept-Language` headers transparently)
- **Created Date**: 2026-12-07
- **Target PR Boundaries**:
  - **PR-1 (`services/ai-service`)**: Add deterministic 3-tier language resolver (`src/ai/language.ts`), refactor `getSystemPrompt` (`src/ai/prompts.ts`) to remove hardcoded Vietnamese locks & enforce canonical place-name grounding across languages, localize `generateSmartTitle` (`src/ai/chat-title.ts`), update `POST /api/chat` & `PUT /chats/:id/trip` (`src/routes/chat.ts`) + tool descriptions (`create-trip-proposal.ts`, `recommend-places.ts`), and add comprehensive unit tests (`language.test.ts`, `chat-title.test.ts`, `trip-context.test.ts`).
  - **PR-2 (`apps/web/tripsense`)**: Pass active UI `locale` (`"vi" | "en"`) in `buildChatRequestBody` + `Accept-Language` header from `ActiveChatProvider` (`src/hooks/use-active-chat.tsx`) and `linkChatToTrip` (`src/features/ai-trip-commit/services/ai-trip-commit-api.ts`), and expand unit tests (`use-active-chat-context.test.ts`).

---

## 1. Goal & Requirements

### 1.1 Problem Statement & User Goal
Hiện tại trong AI Trip Planner:
1. Người dùng nhắn bằng **tiếng Anh** (ví dụ `"Plan a 3-day trip to Da Nang"` hoặc `"Best seafood in My Khe"`) nhưng AI vẫn trả lời bằng **tiếng Việt** do System Prompt trong `services/ai-service/src/ai/prompts.ts` đang ép cứng *"BẮT BUỘC viết bằng tiếng Việt"* (dòng 75 & 150).
2. `ai-service` chưa nhận ngôn ngữ giao diện (`locale: "vi" | "en"`) mà người dùng đang chọn trên Web/Mobile.
3. Các chuỗi deterministic phía backend (tiêu đề đoạn chat `"Lịch trình ..."`, `"Cuộc trò chuyện mới"`, fallback text khi LLM chỉ trả tool output, định dạng ngày hiện tại) đều bị khóa cứng tiếng Việt, gây lệch ngôn ngữ khi người dùng sử dụng giao diện tiếng Anh hoặc trò chuyện bằng tiếng Anh.

**Mục tiêu**: Xây dựng cơ chế **Hybrid 3 tầng** tự nhiên như ChatGPT / Mindtrip:
- **Ưu tiên 1 — Explicit Override**: Nếu người dùng yêu cầu rõ ngôn ngữ trong tin nhắn (*"Reply in English"*, *"Trả lời bằng tiếng Việt"*, *"Explain in Japanese"*), tuân theo 100%.
- **Ưu tiên 2 — Mirror Message Language**: Tự động trả lời đúng ngôn ngữ của tin nhắn mới nhất người dùng gõ (kể cả câu tiếng Anh có xen tên địa danh tiếng Việt có dấu như `"Plan a 3-day trip to Đà Nẵng"`, hoặc tiếng Việt không dấu như `"di da nang 3 ngay an gi"`).
- **Ưu tiên 3 — Context Continuity & UI `locale` Anchor**: Khi tin nhắn ngắn/mơ hồ (`"Đà Nẵng"`, `"Da Nang"`, `"2"`, `"OK"`):
  - Nếu đang giữa cuộc hội thoại có tin nhắn trước mang ngôn ngữ rõ ràng → giữ liên tục ngôn ngữ hội thoại đó (không đột ngột nhảy ngôn ngữ khi user trả lời `"2"`).
  - Nếu mở đầu hoặc chưa rõ ngôn ngữ hội thoại → fallback chuẩn về **ngôn ngữ giao diện (`locale`)** mà người dùng đang chọn trên app (`vi` hoặc `en`).
- **Bảo vệ Grounding & Partner Matching**: Khi tạo lịch trình / gợi ý địa điểm bằng tiếng Anh (hoặc ngôn ngữ khác), **giữ nguyên `placeId` và `title` chuẩn từ catalog** (`prepareTripCandidates` / `searchPlaces`) để ảnh thật, bản đồ, nút `Đặt ngay` khách sạn và `Đặt bàn` nhà hàng đối tác không bị gãy; chỉ viết `day.theme`, `description`, `summary`, `reason` và văn bản trò chuyện bằng ngôn ngữ mục tiêu.

### 1.2 User Flows & Journey
1. **Khách dùng UI Tiếng Việt, gõ Tiếng Anh**:
   - Web gửi `POST /api/chat` kèm `locale: "vi"` và tin nhắn `"Plan a 3-day trip to Đà Nẵng for 2 people"`.
   - `resolveResponseLanguage` phát hiện câu có cấu trúc tiếng Anh rõ ràng (dù chứa tên riêng `"Đà Nẵng"` có dấu) → chọn `en` (`source: "message"`).
   - AI trả lời 100% tiếng Anh, tạo `createTripProposal` với `day.theme`/`description` bằng tiếng Anh và `title`/`placeId` giữ nguyên từ catalog; tiêu đề đoạn chat được đặt `"Trip to Đà Nẵng"`.
2. **Tiếp nối hội thoại bằng câu trả lời ngắn**:
   - AI hỏi tiếp bằng tiếng Anh; người dùng trả lời `"2"` hoặc `"Next weekend"` (mơ hồ hoặc ngắn).
   - `resolveResponseLanguage` thấy tin nhắn ngắn mơ hồ, tra tin nhắn user gần nhất trong lịch sử (là tiếng Anh) → giữ nguyên `en` (`source: "history"`).
3. **Chuyển ngôn ngữ giữa chừng**:
   - Ở lượt sau, người dùng gõ `"Đổi khách sạn Ngày 1 sang gần biển Mỹ Khê nhé"` (hoặc `"Reply in Vietnamese"`).
   - `resolveResponseLanguage` nhận diện ngay `vi` → AI trả lời ngay bằng tiếng Việt.
4. **Khách dùng UI Tiếng Anh, nhập từ khóa ngắn hoặc mở chat từ chuyến đi**:
   - Web gửi `locale: "en"` với tin nhắn `"Da Nang"` hoặc bấm `linkChatToTrip` (`PUT /chats/:id/trip`).
   - Backend dùng `uiLocale = "en"` làm mỏ neo → tiêu đề chat là `"Trip to Da Nang"`, ngày hiện tại format `en-US`, AI trả lời tiếng Anh tự nhiên.

### 1.3 Scope Boundaries
- **In-Scope**:
  - `services/ai-service`: Deterministic language resolution (`src/ai/language.ts`), multilingual System Prompt & bilingual post-proposal tip templates (`src/ai/prompts.ts`), locale-aware smart title generation (`src/ai/chat-title.ts`), `POST /api/chat` & `PUT /chats/:id/trip` optional `locale` + `Accept-Language` handling (`src/routes/chat.ts`), bilingual-safe tool schema descriptions (`create-trip-proposal.ts`, `recommend-places.ts`), unit tests.
  - `apps/web/tripsense`: Truyền `locale` trong body `POST /api/chat` + `Accept-Language` header từ `ActiveChatProvider` (`src/hooks/use-active-chat.tsx`) và `linkChatToTrip` (`src/features/ai-trip-commit/services/ai-trip-commit-api.ts`), unit tests.
- **Out-of-Scope**:
  - Không thêm toggle/setting mới riêng cho "Ngôn ngữ AI" trong trang Settings (tránh over-engineering; Hybrid 3 tầng đáp ứng tự nhiên ~95% tình huống).
  - Không dịch dữ liệu catalog gốc trong `place-service` / `trip-service` (tên địa điểm, tên khách sạn, tên nhà hàng đối tác giữ nguyên canonical).
  - Không sửa `apps/mobile/tripsense` trong đợt này (contract `locale` là optional & đọc được `Accept-Language` nên tương thích sẵn 100% khi mobile bổ sung sau).

### 1.4 Acceptance Criteria
- [ ] AC-1: Tin nhắn tiếng Anh (kể cả có tên địa danh tiếng Việt có dấu như `"Plan a 3-day trip to Đà Nẵng"` hoặc `"Best restaurants near Bãi biển Mỹ Khê"`) được `resolveResponseLanguage` xác định là `en` và System Prompt chỉ thị AI trả lời bằng tiếng Anh (không còn câu ép tiếng Việt).
- [ ] AC-2: Tin nhắn tiếng Việt (cả có dấu lẫn không dấu rõ ràng như `"di da nang 3 ngay an gi ngon"`) được xác định là `vi` kể cả khi UI đang để `locale: "en"`.
- [ ] AC-3: Yêu cầu tường minh đổi ngôn ngữ (`"Reply in English"`, `"Trả lời bằng tiếng Việt"`, `"Answer in Japanese"`) luôn thắng mọi tín hiệu khác (`source: "explicit"`).
- [ ] AC-4: Tin nhắn ngắn/mơ hồ (`"Da Nang"`, `"OK"`, `"2"`) ưu tiên ngôn ngữ lượt user rõ ràng gần nhất trong lịch sử hội thoại; nếu không có lịch sử rõ ràng thì fallback đúng về `uiLocale` (`en` hoặc `vi`).
- [ ] AC-5: `generateSmartTitle`, `PUT /chats/:id/trip`, định dạng `currentDate`, và fallback text trong `onFinish` đồng bộ theo ngôn ngữ mục tiêu (`en` vs `vi`).
- [ ] AC-6: Web client (`ActiveChatProvider`) gửi `locale` hiện tại (từ `useTranslation()`) trong body `POST /api/chat` và header `Accept-Language`, cập nhật ngay khi user đổi ngôn ngữ UI mà không làm mất state chat đang mở.
- [ ] AC-7: Toàn bộ unit tests hiện có + mới ở `services/ai-service` và `apps/web/tripsense` đều pass; 0 thay đổi schema DB, 0 lỗi lint/type-check.

---

## 2. Architecture & Service Boundaries

### 2.1 Interaction Flow
```text
[Next.js Web (useTranslation().locale)]
        │  POST /api/ai/chat { ..., locale: "en"|"vi" } + Header: Accept-Language
        │  PUT  /api/ai/chats/:id/trip { ..., locale: "en"|"vi" } + Header: Accept-Language
        ▼
[API Gateway (:8080)]  ──(transparent proxy, unchanged)──►  [services/ai-service]
                                                                │
                                                                ├─ 1. normalizeUiLocale(body.locale, Accept-Language)
                                                                ├─ 2. resolveResponseLanguage(userText, uiLocale, recentUserMessages)
                                                                ├─ 3. getSystemPrompt({ ..., uiLocale, responseLanguage })
                                                                ├─ 4. generateSmartTitle(userText, destinationHint, lang)
                                                                └─ 5. streamText(...) -> preserve canonical placeId/title for Trip Service
```

### 2.2 Service Ownership & Communication
| Component | Responsibility | Communication |
| :--- | :--- | :--- |
| `apps/web/tripsense` | Gửi `locale` hiện tại của UI (`vi` \| `en`) và `Accept-Language` trên mỗi request AI chat & trip linking | HTTP REST / SSE qua API Gateway |
| `services/api-gateway` | Không thay đổi — tiếp tục proxy `/api/ai/**` | Spring Cloud Gateway |
| `services/ai-service` | Phân giải ngôn ngữ mục tiêu (0ms, deterministic), xây dựng System Prompt đa ngôn ngữ, localize smart titles & fallback responses | Synchronous REST / SSE |

### 2.3 Architecture Guardrails Verification
- [x] Public traffic đi qua API Gateway (không mở bypass mới).
- [x] Không truy vấn chéo DB, không tạo quan hệ JPA chéo service.
- [x] Giữ nguyên cơ chế grounding `placeId` / `title` chuẩn với `place-service` và `trip-service` để không phá vỡ matching ảnh & đối tác.
- [x] Không rò rỉ dữ liệu nhạy cảm hay raw errors sang client.

---

## 3. API & Contract Changes

### 3.1 REST Contract Additions (Backward-Compatible, Optional Fields)

#### `POST /api/chat` (Gateway: `POST /api/ai/chat`)
Bổ sung field tùy chọn vào `postChatSchema`:
```ts
locale: z.string().trim().min(2).max(16).optional(),
```
- Client cũng gửi kèm CORS-safelisted header `Accept-Language: vi` hoặc `Accept-Language: en`.
- Nếu `body.locale` không truyền, backend đọc `Accept-Language`; nếu vẫn trống thì mặc định `"vi"` để bảo toàn backward compatibility 100% cho client cũ / test cũ.

#### `PUT /api/chats/:id/trip` (Gateway: `PUT /api/ai/chats/:id/trip`)
Bổ sung field tùy chọn vào `linkChatTripSchema`:
```ts
locale: z.string().trim().min(2).max(16).optional(),
```
- Khi tạo hoặc nâng cấp tiêu đề chat mặc định theo chuyến đi:
  - `en`: `Trip to ${capitalizeWords(destinationName)}` (fallback `"Trip Itinerary"`).
  - `vi`: `Lịch trình ${capitalizeWords(destinationName)}` (fallback `"Lịch trình chuyến đi"`).

### 3.2 Deterministic Language Resolution Contract (`services/ai-service/src/ai/language.ts`)
```ts
export type UiLocale = "vi" | "en";
export type ResolvedLanguageCode = "vi" | "en" | "other";

export interface ResolvedResponseLanguage {
  code: ResolvedLanguageCode;
  /** Human-readable instruction label for LLM, e.g. "Vietnamese", "English", "Japanese", or "the same language as the user's latest message" */
  label: string;
  source: "explicit" | "message" | "history" | "ui_locale";
  uiLocale: UiLocale;
}
```

#### Thuật toán phân giải (0ms, deterministic, testable)
1. **Explicit Override (`source: "explicit"`)**:
   - Match các mẫu yêu cầu tường minh:
     - `en`: `/\b(?:reply|answer|respond|speak|write|explain|chat|talk|translate)\s+(?:to\s+me\s+)?in\s+english\b/i` hoặc `/(?:trả lời|nói|viết|giải thích|dùng|chat)\s+(?:bằng\s+)?tiếng\s+anh/i`
     - `vi`: `/\b(?:reply|answer|respond|speak|write|explain|chat|talk|translate)\s+(?:to\s+me\s+)?in\s+vietnamese\b/i` hoặc `/(?:trả lời|nói|viết|giải thích|dùng|chat)\s+(?:bằng\s+)?tiếng\s+việt/i`
     - `other`: nhận diện các ngôn ngữ phổ biến được yêu cầu tường minh (`Japanese` / `tiếng Nhật`, `Korean` / `tiếng Hàn`, `Chinese` / `tiếng Trung`, `French` / `tiếng Pháp`, `Spanish` / `tiếng Tây Ban Nha`, `German` / `tiếng Đức`, `Thai` / `tiếng Thái`).
2. **Current Message Detection (`source: "message"`)**:
   - Nếu có ký tự non-Latin đặc trưng (CJK / Hiragana / Katakana / Hangul / Thai / Cyrillic / Arabic) → `{ code: "other", label: "the same language as the user's latest message", source: "message" }`.
   - Đếm điểm dấu hiệu **English** (`enScore`: stop-words & động từ du lịch tiếng Anh như `the, to, for, with, and, plan, trip, days, hotel, restaurant, food, best, what, where, how, suggest, recommend, please, can, you, weather, itinerary, budget, visit, want, need, looking, near, around, change, replace, remove, add, show, find, book`) và **Vietnamese** (`viScore`: từ vựng Việt có dấu & không dấu như `toi, minh, ban, cho, giup, len, ke hoach, lich trinh, du lich, ngay, dem, khach san, quan an, nha hang, an gi, o dau, thoi tiet, goi y, ngan sach, nguoi, thich, tranh, di, den, tai, cua, khong, nhe, nha, voi, bao nhieu, doi, them, xoa, tim, dat phong, dat ban`).
   - Kiểm tra dấu tiếng Việt mở rộng (`VIETNAMESE_DIACRITICS_REGEX`).
   - **Quy tắc chống nhận nhầm tên riêng Việt trong câu tiếng Anh** (ví dụ `"Plan a 3-day trip to Đà Nẵng"`, `"Seafood near Bãi biển Mỹ Khê"`):
     - Nếu `enScore >= 2` và `enScore > viScore` (hoặc `enScore >= 2 && viScore === 0`): trả **`en`**, bất kể có dấu tiếng Việt trong tên riêng địa danh!
     - Nếu có dấu tiếng Việt mở rộng và không rơi vào trường hợp trên:
       - Nếu tin nhắn có >= 2 từ tiếng Việt hoặc `viScore >= 1` (ví dụ `"Đà Nẵng ăn gì?"`, `"Khách sạn đẹp"`): trả **`vi`**.
       - Nếu tin nhắn chỉ có 1–3 từ tên địa danh trần không có từ khóa hành động/câu hỏi (ví dụ `"Đà Nẵng"`, `"Phú Quốc"`, `"Hội An"`): coi là **ambiguous** để chuyển xuống bước 3!
     - Nếu không có dấu tiếng Việt:
       - `viScore >= 2 && viScore > enScore` → **`vi`** (bắt chuẩn tiếng Việt không dấu như `"di da nang 3 ngay an gi"`).
       - `enScore >= 2 && enScore > viScore` → **`en`**.
       - Các câu ngắn 1 từ tiếng Anh/Việt rõ ràng (`"hello"`, `"hi"`, `"thanks"` vs `"xin chào"`, `"cảm ơn"`) → nhận đúng `en` / `vi`.
3. **Conversation Continuity (`source: "history"`)**:
   - Nếu tin nhắn hiện tại ngắn/mơ hồ (`"2"`, `"OK"`, `"3 days"`, `"Đà Nẵng"`), duyệt ngược tối đa 4 tin nhắn `user` gần nhất trong `modelMessages`; nếu gặp tin nhắn có ngôn ngữ rõ ràng (`source: "explicit"` hoặc `"message"`), kế thừa ngôn ngữ đó với `source: "history"`.
4. **UI Locale Anchor (`source: "ui_locale"`)**:
   - Fallback cuối cùng về `uiLocale` (`"en"` → `English`, `"vi"` → `Vietnamese`).

---

## 4. Data Model & Migrations

- **Zero DB migrations**: Không thay đổi bảng nào trong `ai-service` (PostgreSQL/Drizzle) hay bất kỳ service nào khác.

---

## 5. Security & Trust Boundaries

| Concern | Mitigation |
| :--- | :--- |
| **Prompt Injection via `locale` field** | `normalizeUiLocale` **chỉ** chấp nhận allowlist cứng `"vi" | "en"` (bắt đầu bằng `"en"` → `"en"`, còn lại → `"vi"`). Không bao giờ nối chuỗi thô từ `body.locale` hoặc `Accept-Language` vào System Prompt. |
| **Explicit other-language label injection** | Chỉ map sang danh sách cố định (`Japanese`, `Korean`, `French`, ...) hoặc chuỗi hằng `"the same language as the user's latest message"` — tuyệt đối không nội suy raw user text vào prompt policy. |
| **Auth & Ownership** | Giữ nguyên JWT verification & `ownedChat(chatId, userId)` trên mọi endpoint của `ai-service`. |
| **Zero-Leak Error Handling** | Không thay đổi cấu trúc lỗi an toàn `safeError`; không lộ stack trace. |

---

## 6. Devil's Advocate & Trade-offs

| Thách thức / Rủi ro | Giải pháp & Đánh đổi |
| :--- | :--- |
| **Tiếng Anh chứa tên địa danh tiếng Việt có dấu** (*"Plan 3 days in Đà Nẵng & Hội An"*) | Không dựa đơn thuần vào regex dấu tiếng Việt; chấm điểm ngữ pháp/từ khóa EN vs VI trước nên câu tiếng Anh chứa `"Đà Nẵng"` vẫn được xác định chính xác là `en`. |
| **Trôi ngôn ngữ sau khi gọi tool (`searchPlaces`, `createTripProposal`)** | Phần lớn System Prompt hiện viết bằng tiếng Việt, nên Gemini dễ trôi về tiếng Việt ở step 2 sau khi gọi tool. Giải pháp: đặt khối **`RESPONSE LANGUAGE RULE`** nổi bật bằng tiếng Anh ở **đầu** và **cuối** System Prompt, xóa bỏ toàn bộ câu ép tiếng Việt, cung cấp mẫu format post-proposal song ngữ EN/VI, và trung lập hóa mô tả schema của `createTripProposal` / `recommendPlaces`. |
| **Đổi ngôn ngữ UI giữa chừng trên Web** | Nếu nhúng `locale` trực tiếp vào dependency của `useMemo(() => new DefaultChatTransport(...))`, mỗi lần đổi ngôn ngữ sẽ tái tạo transport không cần thiết. Giải pháp: lưu `locale` vào `localeRef` đọc động bên trong `prepareSendMessagesRequest` — 0 re-mount, áp dụng ngay lập tức cho tin nhắn kế tiếp! |
| **Dịch tên địa điểm làm gãy matching ảnh & đối tác** | Quy định rõ trong System Prompt: `title` và `placeId` phải giữ nguyên đúng canonical name từ tool catalog (`prepareTripCandidates` / `searchPlaces`), chỉ viết `day.theme`, `description`, `reason`, `summary` và nội dung chat bằng ngôn ngữ mục tiêu. |

---

## 7. Phased Implementation Tasks & Verification

### PR-1: Backend Multilingual Resolution & Prompt Refactor (`services/ai-service`)
- [x] **Task 1.1**: Tạo `services/ai-service/src/ai/language.ts` với `normalizeUiLocale` và `resolveResponseLanguage` (3 tầng ưu tiên: explicit override → message detection hỗ trợ tiếng Việt có dấu, không dấu & câu EN chứa địa danh Việt → recent history continuity → UI `locale` fallback).
- [x] **Task 1.2**: Cập nhật `services/ai-service/src/ai/prompts.ts`:
  - Thêm `uiLocale` và `responseLanguage` vào `PromptContext`.
  - Xóa bỏ các câu ép cứng tiếng Việt ở dòng 75 & dòng 150.
  - Thêm `RESPONSE LANGUAGE POLICY` ở đầu & cuối prompt + cặp template lưu ý sau `createTripProposal` cho cả EN & VI + quy tắc giữ nguyên canonical `title`/`placeId` từ catalog.
- [x] **Task 1.3**: Cập nhật `services/ai-service/src/ai/chat-title.ts` (`generateSmartTitle(userPrompt, destinationHint, locale)`) hỗ trợ đầy đủ tiêu đề EN (`Trip to ...`, `Food in ...`, `Cafes in ...`, `Hotels in ...`, `Attractions in ...`, `Weather in ...`, `New chat`) và VI.
- [x] **Task 1.4**: Cập nhật `services/ai-service/src/routes/chat.ts`, `create-trip-proposal.ts`, `recommend-places.ts`:
  - Nhận optional `locale` trong `postChatSchema` và `linkChatTripSchema`, fallback `Accept-Language`.
  - Truyền `uiLocale` & `responseLanguage` vào `getSystemPrompt`, `generateSmartTitle`, `currentDate` formatting (`en-US` vs `vi-VN`), `PUT /chats/:id/trip` default title, và `onFinish` fallback text.
  - Trung lập hóa mô tả schema trong `create-trip-proposal.ts` và `recommend-places.ts` (không ép `"Tên địa điểm chuẩn tiếng Việt"` hay ví dụ chỉ 1 ngôn ngữ khiến LLM trôi).
- [x] **Task 1.5**: Thêm `services/ai-service/src/ai/language.test.ts`, mở rộng `chat-title.test.ts` & `trip-context.test.ts`, và đăng ký `dist/ai/language.test.js` vào `services/ai-service/package.json`.

### PR-2: Web Client Locale Wiring (`apps/web/tripsense`)
- [x] **Task 2.1**: Cập nhật `buildChatRequestBody` & `ActiveChatProvider` trong `apps/web/tripsense/src/hooks/use-active-chat.tsx` gửi `locale` (qua `localeRef`) trong body `POST /api/chat` và header `Accept-Language`.
- [x] **Task 2.2**: Cập nhật `linkChatToTrip` trong `apps/web/tripsense/src/features/ai-trip-commit/services/ai-trip-commit-api.ts` (và chỗ gọi trong `src/components/chat/shell.tsx`) truyền `locale` / `Accept-Language`.
- [x] **Task 2.3**: Cập nhật unit tests trong `apps/web/tripsense/src/hooks/__tests__/use-active-chat-context.test.ts` và `src/features/ai-trip-commit/services/ai-trip-commit-api.test.ts`.

### Verification Commands
```bash
# AI Service
cd services/ai-service && npm test

# Frontend
cd apps/web/tripsense
npm run type-check
npx eslint src/hooks/use-active-chat.tsx src/hooks/__tests__/use-active-chat-context.test.ts src/features/ai-trip-commit/services/ai-trip-commit-api.ts src/components/chat/shell.tsx
npx vitest run src/hooks/__tests__/use-active-chat-context.test.ts src/components/chat/__tests__/
```

---

## 8. Verification & Review Record (2026-12-07)

### Automated Verification Matrix
| Suite / Check | Command | Result |
| :--- | :--- | :--- |
| `ai-service` Build & Unit Tests | `cd services/ai-service && npm test` | **PASS** — `tsc` + 84/84 tests (`language.test.js`: 6/6, `chat-title.test.js`: 5/5, `trip-context.test.js`: 13/13) |
| Web TypeScript & ESLint | `cd apps/web/tripsense && npm run type-check && npx eslint ...` | **PASS** — 0 errors |
| Web Vitest Suites | `cd apps/web/tripsense && npx vitest run src/hooks/__tests__/use-active-chat-context.test.ts src/features/ai-trip-commit/ src/components/chat/__tests__/` | **PASS** — 15/15 test files, 87/87 tests |
| Git Hygiene | `git diff --check` | **PASS** — 0 issues |

### Architecture, Database, Security & PR Review Checklist
- **Architecture & Backward Compatibility**: Trường `locale` trên `POST /api/chat` và `PUT /chats/:id/trip` đều là tùy chọn (fallback `Accept-Language` rồi `"vi"`), giữ tương thích 100% với mobile/client cũ; 0 thay đổi Gateway.
- **Database**: 0 thay đổi schema, 0 migration.
- **Security**: `normalizeUiLocale` chỉ nhận allowlist `"vi" | "en"`, `detectExplicitLanguageOverride` chỉ map sang hằng số an toàn — không bao giờ nội suy raw user input vào System Prompt.
- **Grounding Safety**: `RESPONSE LANGUAGE POLICY` giữ nguyên `placeId` và tên địa điểm gốc từ catalog để ảnh thật, bản đồ, nút đặt phòng khách sạn & đặt bàn nhà hàng đối tác không bị gãy khi AI phản hồi bằng tiếng Anh hoặc ngôn ngữ khác.

```text
STATUS: DONE
```
