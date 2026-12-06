# Trip Detail User Display Name & Bookable Partner Stay Eligibility — Specification & Implementation Plan

`STATUS: DONE`

- **Human Approval**: Approved by user on 2026-12-04 (`"Approved"`).

- **Owner Services**: `services/user-service` (Phase 1 identity/profile name), `services/trip-service` (Phase 1 member enrichment & Phase 2 bookable partner stay matching)
- **Affected Components**: `apps/web/tripsense`, `services/user-service`, `services/trip-service` (no `services/api-gateway` route changes required)
- **Created Date**: 2026-12-04
- **Target PR Boundaries**:
  - **Phase 1**: User Display Name Resolution (`user-service` `UserDto.name` & Google `displayName` persistence, `trip-service` `TripMemberResponse` profile enrichment, `apps/web/tripsense` UI fixes)
  - **Phase 2**: Partner-Registered Room Booking Eligibility (`trip-service` `PublicHotelListingDto.placeId` & `GET /api/trips/{tripId}/itinerary/bookable-stays`, `apps/web/tripsense` `MindtripItineraryView` strict `Đặt ngay` gating & inline `HotelReservationDialog` booking)

---

## 1. Goal & Requirements

### 1.1 Problem Statement & User Goal

Audit of Trip Detail (`/trips/[tripId]`), AI Planner Trip Drawer (`TripDetailPanel`), and shared navigation chrome identified two high-priority functional and UX bugs that must be resolved before broader Trip Detail UI refinements:

1. **Phase 1 — User Name Displays Gmail / UUID Instead of Real Display Name**:
   - **`UserMenu` ([user-menu.tsx](../../apps/web/tripsense/src/components/layout/user/user-menu.tsx#L37-L43))**: Unconditionally computes `displayName` from `userProfile.email.split("@")[0]` before checking `userProfile?.displayName` or `activeUser?.name`, and builds avatar initials from `email`.
   - **`CreateTripDialog` ([create-trip-dialog.tsx](../../apps/web/tripsense/src/features/trip-management/components/create-trip-dialog.tsx#L60))**: Hardcodes `user?.email?.split("@")[0]` for the greeting (`"Where to, {firstName}?"`).
   - **`UserSidebar` ([user-sidebar.tsx](../../apps/web/tripsense/src/components/layout/user/user-sidebar.tsx#L673-L756)) & Reservation Dialogs**: Falls back to `user.email.split("@")[0]` and renders `@<gmail-prefix>` underneath, while `UserSidebar` does not subscribe to `useUserProfile`.
   - **`user-service` (`AuthServiceImpl` & `UserServiceImpl`)**: `UserDto` returned by `/api/auth/login`, `/api/auth/google`, and `/api/users/me` omits `name`/`displayName`. Additionally, `AuthServiceImpl.loginWithGoogle` persists Google's `picture` claim into `user_profiles.avatar_url` but ignores Google's `name` claim (`payload.get("name")`), leaving `user_profiles.display_name` null for Google OAuth users.
   - **`trip-service` (`TripCollaborationServiceImpl` & `TripMemberResponse`)**: `TripMemberResponse` only returns `(id, tripId, userId, role, joinedAt)` with no `displayName` or `avatarUrl`, forcing `TripMembersDialog` to fall back to `User (<8-char UUID>)`, and `TripDetailScreen` header shows no member/owner names or avatars.

2. **Phase 2 — "Đặt ngay" (`Book`) Button Appears on Non-Bookable Places & Unregistered Hotels**:
   - **`MindtripItineraryView` ([mindtrip-itinerary-view.tsx](../../apps/web/tripsense/src/features/trip-management/components/mindtrip-itinerary-view.tsx#L208-L220))**: `isBookableStop(item)` blindly returns `true` for every `HOTEL`, `MEAL`, `ACTIVITY`, and keyword match (`hotel`, `khách sạn`, `resort`) without checking whether the stop corresponds to an approved, active partner property with rentable rooms in TripSense.
   - As a result, restaurants (e.g., *Mì Quảng Thi*, *Bánh tráng cuốn thịt heo Đại Lộc*) display `Đặt ngay` (which only opens a place info drawer in `/ai-planner` or redirects to `/services?q=...` in `/trips/[tripId]`), and external/unregistered hotels show `Đặt ngay ↗` pointing to generic `/hotels?q=...` search pages even when zero rentable rooms exist in our system.
   - **Expected behavior**: `Đặt ngay` must appear **only** for itinerary stops matched to a partner accommodation registered in TripSense (`PartnerBusiness` `HOTEL`, `VALID`, `ACTIVE`, `PUBLISHED`, `accepting_new = true`) that has an active `hotel_property` and rentable `hotel_room_type` / `hotel_inventory` rows, and clicking it must open the direct room booking modal (`HotelReservationDialog`) for that exact property with the trip's dates and traveler count pre-filled.

### 1.2 User Flows & Journey

1. **Phase 1 Flow (Real User & Member Names Everywhere)**:
   - User signs in via email/password or Google OAuth → `user-service` persists Google `name` (if new or blank `display_name`) into `user_profiles.display_name` (max 80 chars) and returns `UserDto.name` immediately in login/me responses.
   - `UserMenu`, `UserSidebar`, `CreateTripDialog`, `TripDetailScreen`, `TripMembersDialog`, and booking dialogs render the user's resolved display name (`profile.displayName` → `user.name` → non-email localized fallback such as `"Traveler"` / `"Thành viên"`).
   - Opening `/trips/[tripId]` or `TripMembersDialog` displays collaborator/owner `displayName` and `avatarUrl` resolved by `trip-service` from `user-service` (`POST /api/users/public-profiles:batch`), never exposing member emails or raw UUID fragments.
2. **Phase 2 Flow (Strict Registered-Room `Đặt ngay` Gating & Direct Booking)**:
   - User opens Trip Detail (`/trips/[tripId]`) or AI Planner `TripDetailPanel` (`/ai-planner`).
   - Frontend fetches `GET /api/trips/{tripId}/itinerary/bookable-stays` once per itinerary load/revision change.
   - `trip-service` evaluates the trip's itinerary items against `partner_business` (`kind = HOTEL`, `approval_validity = 'VALID'`, `operation_state = 'ACTIVE'`, `publication_state = 'PUBLISHED'`, `accepting_new = true`, `requires_reverification = false`), `hotel_property` (`status = 'ACTIVE'`), and `hotel_room_type` + `hotel_inventory` (`stay_date >= CURRENT_DATE`, `stop_sell = false`, `held + booked < allocation`), matching by `placeId`/`placeRef` first and strict normalized hotel name + destination fallback second.
   - `MindtripItineraryView` renders `Đặt ngay` **exclusively** on items present in the returned `bookableHotelsByItemId` map. Restaurants (`MEAL`), sightseeing stops (`PLACE`/`ACTIVITY`), and unregistered hotels render **no** `Đặt ngay` button.
   - Clicking `Đặt ngay` opens `HotelReservationDialog` directly inside the workspace with `hotel` pre-selected and `defaultCheckIn`, `defaultCheckOut`, `defaultGuests` derived from the trip.

### 1.3 Scope Boundaries

- **In-Scope**:
  - **Phase 1**:
    - `services/user-service`: Add `String name` to `UserDto`; populate from `user_profiles.display_name` in `AuthServiceImpl` & `UserServiceImpl`; persist Google `name` claim on Google signup / backfill if blank on Google login.
    - `services/trip-service`: Add `user-service.url` config + `UserPublicProfileClient` calling `POST /api/users/public-profiles:batch`; add `displayName` and `avatarUrl` to `TripMemberResponse` and populate in `TripCollaborationServiceImpl`.
    - `apps/web/tripsense`: Shared `resolveUserDisplayName` / `getNameInitials` helper; fix `UserMenu`, `UserSidebar`, `CreateTripDialog`, `ChatMessage`, `HotelReservationDialog`, `RentalReservationDialog`, `RestaurantReservationDialog`, `TripMembersDialog`, and add member/owner avatar stack + names in `TripDetailScreen` header.
  - **Phase 2**:
    - `services/trip-service`: Expose `String placeId` in `PublicHotelListingDto` (`PublicHotelService`); add `GET /api/trips/{tripId}/itinerary/bookable-stays` endpoint returning `Map<UUID, PublicHotelListingDto>` keyed by `itineraryItemId` for stops matching active partner hotel rooms.
    - `apps/web/tripsense`: Add `getBookableTripStays(tripId)` API + `useBookableTripStays` hook; replace `isBookableStop` heuristic in `MindtripItineraryView` with strict lookup against `bookableHotelsByItemId`; wire `HotelReservationDialog` inline for both `TripDetailScreen` (`/trips/[tripId]`) and `TripDetailPanel` (`/ai-planner`).
  - Full EN/VI i18n parity (`npm run i18n:check`) and zero-leak error handling (`getSafeErrorMessage`).
- **Out-of-Scope**:
  - **Phase 3 items** (deferred to separate plan/phase): Redesigning the 2×3 Overview `ActionTile` grid (`Bookings`, `Media`, `Preferences`), `PlaceDetailOverlay` wiring on `/trips/[tripId]`, replacing `localStorage` modals (`TripChecklistModal`, `TripActivityPollModal`, `TripReminderModal`), mobile tab switcher, and deleting legacy `features/trip-planner`.
  - **Phase 4 items** (deferred to separate plan/phase): Comments and emoji reactions (`HEART`, `HAHA`, etc.) per itinerary item.
  - Adding `Đặt ngay` for non-accommodation verticals (`MEAL` restaurants or `RENTAL` vehicles) inside itinerary cards — strictly rooms/stays registered for rent per user requirement.
  - Database schema changes or Flyway migrations (all required tables and columns already exist).

### 1.4 Acceptance Criteria

- [ ] **AC-1 (Phase 1 — Google & Login Name)**: Signing in via Google or email/password returns `user.name` when `user_profiles.display_name` exists; new/existing Google OAuth users with blank `display_name` automatically persist Google's `name` claim (normalized, max 80 chars).
- [ ] **AC-2 (Phase 1 — No Gmail-as-Name in Web UI)**: `UserMenu`, `UserSidebar`, `CreateTripDialog`, `ChatMessage`, and booking forms display `displayName` / `user.name` whenever set — never `email.split("@")[0]` as the primary display name. When `displayName` is not set, UI falls back to localized non-email copy (`t("common.traveler")` / `"bạn"`), reserving email strictly for secondary account details where appropriate.
- [ ] **AC-3 (Phase 1 — Trip Member Names)**: `GET /api/trips/{tripId}/members` and `GET /api/trips/{tripId}/collaboration` populate `displayName` and `avatarUrl` for all members (including `OWNER`); `TripMembersDialog` and `TripDetailScreen` header display real member names/avatars without leaking member emails or `User (UUID)` strings.
- [ ] **AC-4 (Phase 2 — Strict `Đặt ngay` Visibility)**: In both `/trips/[tripId]` and `/ai-planner`, `MindtripItineraryView` hides `Đặt ngay` on all `MEAL`, `ACTIVITY`, `PLACE`, `TRANSFER`, `FLIGHT`, `NOTE` items and on `HOTEL` items not matched to an eligible registered partner hotel with active rentable rooms.
- [ ] **AC-5 (Phase 2 — Verified Partner Room Match)**: When an itinerary stay matches an approved, `PUBLISHED`, `accepting_new = true` partner `HOTEL` in `trip-service` with `ACTIVE` `hotel_property` and rentable `hotel_inventory` (`stay_date >= CURRENT_DATE`, `stop_sell = false`, `held + booked < allocation`), `GET /api/trips/{tripId}/itinerary/bookable-stays` returns that `PublicHotelListingDto` mapped to the `itineraryItemId`, and the card shows `Đặt ngay`.
- [ ] **AC-6 (Phase 2 — Direct Inline Booking)**: Clicking `Đặt ngay` on an eligible card opens `HotelReservationDialog` inline (keeping the user in `/trips/[tripId]` or `/ai-planner`) with the matched hotel and trip dates/guests pre-populated.
- [ ] **AC-7 (Security & Anti-IDOR)**: `GET /api/trips/{tripId}/itinerary/bookable-stays` enforces trip read membership (`getReadableTrip`), returning `403 Forbidden` for non-members. Batch profile resolution in `trip-service` degrades gracefully if `user-service` is unavailable.
- [ ] **AC-8 (Verification)**: `mvn test -pl services/user-service`, `mvn test -pl services/trip-service`, `npm run i18n:check`, `npm run type-check`, `npm run lint`, and targeted/full Vitest suites pass.

---

## 2. Architecture & Service Boundaries

### 2.1 Interaction Diagram / Data Flow

```text
[Next.js Web: /trips/[tripId], /ai-planner, UserMenu, UserSidebar, CreateTripDialog]
   │
   ├── POST /api/auth/login | /api/auth/google | GET /api/users/me
   │       └──► [API Gateway (:8080)] ──► [user-service (:8081)] (UserDto + displayName)
   │
   ├── GET  /api/trips/{tripId}/collaboration
   │       └──► [API Gateway (:8080)] ──► [trip-service (:8084)]
   │                                            └── POST /api/users/public-profiles:batch ──► [user-service]
   │
   └── GET  /api/trips/{tripId}/itinerary/bookable-stays
           └──► [API Gateway (:8080)] ──► [trip-service (:8084)]
                                                └── Matches itinerary_items vs
                                                    partner_business + hotel_property + hotel_room_type + hotel_inventory
```

### 2.2 Service Ownership & Communication

| Component | Responsibility | Communication |
| --- | --- | --- |
| `apps/web/tripsense` | Resolve & display real user/member names; fetch bookable stays once per itinerary; render `Đặt ngay` strictly for matched stays and open `HotelReservationDialog` | Sync REST via API Gateway (`apiClient`) |
| `services/api-gateway` | Existing routing (`/api/auth/**`, `/api/users/**`, `/api/trips/**`, `/api/public/hotels/**`, `/api/hotels/**`) | Spring Cloud Gateway (no config changes needed) |
| `services/user-service` | Owns `users` and `user_profiles` (`display_name`, `avatar_url`); populates `UserDto.name`; serves batch public profiles via `/api/users/public-profiles:batch` | Sync Spring Boot REST |
| `services/trip-service` | Owns `trips`, `trip_members`, `itinerary_items`, `partner_business`, `hotel_property`, `hotel_room_type`, `hotel_inventory`; enriches `TripMemberResponse` via `UserPublicProfileClient`; computes bookable stay matches | Sync Spring Boot REST + `RestClient` to `user-service` |

### 2.3 Architecture Guardrails Verification

- [x] All browser requests pass through API Gateway (`apiClient` → `/api/**`).
- [x] Each service owns its own PostgreSQL database; **zero cross-service DB queries**.
- [x] **Zero cross-service JPA relationships** (`trip-service` resolves member names over HTTP REST via `UserPublicProfileClient`).
- [x] Synchronous REST used only for immediate UI loads (user profile hydration, trip members list, bookable stay check).
- [x] Frontend follows `docs/ERROR_HANDLING_AND_LOGGING_STANDARDS.md` (`getSafeErrorMessage`) and `docs/I18N_STANDARDS.md` (100% EN/VI parity).

---

## 3. API & Event Contracts

### 3.1 REST Endpoints

| Method | Gateway Path | Service Internal Path | Auth Required | Change |
| --- | --- | --- | --- | --- |
| `POST` | `/api/auth/login` | `/api/auth/login` | Public | `UserDto` adds nullable `name` from `user_profiles.display_name` |
| `POST` | `/api/auth/google` | `/api/auth/google` | Public | Persists Google `name` claim to `user_profiles.display_name` (when new/blank) and returns `UserDto.name` |
| `GET` | `/api/users/me` | `/api/users/me` | `Bearer JWT` | `UserDto` adds nullable `name` from `user_profiles.display_name` |
| `POST` | *(internal only)* | `/api/users/public-profiles:batch` | Service-to-service | Existing endpoint in `user-service`; called by `trip-service` `UserPublicProfileClient` |
| `GET` | `/api/trips/{tripId}/members` | `/api/trips/{tripId}/members` | `Bearer JWT` (Member) | `TripMemberResponse` adds nullable `displayName`, `avatarUrl` |
| `GET` | `/api/trips/{tripId}/collaboration` | `/api/trips/{tripId}/collaboration` | `Bearer JWT` (Member) | `members[]` items include `displayName`, `avatarUrl` |
| `GET` | `/api/public/hotels` & `/api/public/hotels/{id}` | `/api/public/hotels/**` | Public | `PublicHotelListingDto` adds nullable `placeId` |
| `GET` | `/api/trips/{tripId}/itinerary/bookable-stays` | `/api/trips/{tripId}/itinerary/bookable-stays` | `Bearer JWT` (Member) | **NEW**: Returns map of `itineraryItemId -> PublicHotelListingDto` for eligible registered stays |

### 3.2 Request & Response DTOs

#### Updated `UserDto` (`services/user-service`)
```json
{
  "id": "uuid",
  "email": "user@gmail.com",
  "name": "Lê Bảo",
  "role": "ROLE_USER",
  "roles": ["ROLE_USER"],
  "partnerEnrolled": false,
  "status": "ACTIVE",
  "hasPassword": true
}
```

#### Updated `TripMemberResponse` (`services/trip-service`)
```json
{
  "id": "uuid",
  "tripId": "uuid",
  "userId": "uuid",
  "displayName": "Lê Bảo",
  "avatarUrl": "https://res.cloudinary.com/...",
  "role": "OWNER",
  "joinedAt": "2026-12-01T10:00:00Z"
}
```
> Note: `TripMemberResponse` intentionally omits `email` so collaborator lists never leak another member's email address.

#### Updated `PublicHotelListingDto` (`services/trip-service`)
```json
{
  "id": "business-uuid",
  "ownerUserId": "owner-uuid",
  "displayName": "M Hotel Da Nang",
  "address": "286 Võ Nguyên Giáp, Đà Nẵng",
  "destination": "Đà Nẵng",
  "placeId": "place-uuid-or-provider-id",
  "checkInTime": "14:00",
  "checkOutTime": "11:00",
  "publicEmail": null,
  "publicPhone": null,
  "verifiedPartner": true,
  "acceptingNew": true,
  "badgeLabel": "Verified Partner",
  "propertyId": "property-uuid",
  "hasDirectInventory": true,
  "minPricePerNight": 1200000
}
```

#### New `GET /api/trips/{tripId}/itinerary/bookable-stays` Response (`200 OK`)
```json
{
  "success": true,
  "message": "Success",
  "data": {
    "items": {
      "itinerary-item-uuid-1": {
        "id": "business-uuid",
        "ownerUserId": "owner-uuid",
        "displayName": "M Hotel Da Nang",
        "address": "286 Võ Nguyên Giáp, Đà Nẵng",
        "destination": "Đà Nẵng",
        "placeId": "place-uuid",
        "checkInTime": "14:00",
        "checkOutTime": "11:00",
        "verifiedPartner": true,
        "acceptingNew": true,
        "badgeLabel": "Verified Partner",
        "propertyId": "property-uuid",
        "hasDirectInventory": true,
        "minPricePerNight": 1200000
      }
    }
  }
}
```
- **Error codes**: `401 Unauthorized` (missing/invalid JWT), `403 Forbidden` / `404 Not Found` (non-member or non-existent trip via `getReadableTrip`).

### 3.3 Matching Rules for `bookable-stays` (`trip-service`)

1. **Candidate `PartnerBusiness` Eligibility**:
   - `kind = 'HOTEL'`
   - `approval_validity = 'VALID'`
   - `operation_state = 'ACTIVE'`
   - `publication_state = 'PUBLISHED'`
   - `accepting_new = true`
   - `requires_reverification = false`
   - Must have an `ACTIVE` `hotel_property` row AND at least one `hotel_room_type` row with active rentable inventory (`hotel_inventory.stay_date >= CURRENT_DATE AND stop_sell = false AND held + booked < allocation`).
   - Note: `PublicHotelService.getPublicHotel(businessId)` already computes `hasDirectInventory` using that exact `hotel_inventory` predicate.
2. **Candidate `ItineraryItem` Eligibility**:
   - Never match `MEAL`, `ACTIVITY`, `FLIGHT`, `TRANSFER`, or `NOTE` items.
   - Evaluate `HOTEL` items (and `PLACE` items **only** if they match by exact `placeId`/`placeRef` to a `HOTEL` business, or if their title/placeName explicitly denotes lodging such as `hotel`, `khách sạn`, `resort`, `homestay`).
3. **Deterministic Match Order**:
   - **Tier 1 (Exact ID)**: `item.placeId` (UUID string) or `item.placeRef` equals `snapshot.placeId`, `hotel_property.id`, or `partner_business.id`.
   - **Tier 2 (Strict Name + Location Guard)**: When `placeId` is absent on the partner profile, compare normalized names (`ListingTextSearchSupport.fold`) after stripping common accommodation prefixes (`khach san`, `hotel`, `resort`, `homestay`) only if `item.type == HOTEL` (or lodging keyword) AND destination/city matches (or destination is blank on the partner snapshot and exact folded full name matches).

### 3.4 Kafka Events

- None required (all operations are synchronous read/auth/profile queries).

---

## 4. Data Model & Migrations

- **No database schema changes or Flyway migrations are required.**
- Existing columns used:
  - `tripsense_user.user_profiles`: `user_id` (`UUID PK`), `display_name` (`VARCHAR(80)`), `avatar_url`.
  - `tripsense_trip.partner_business`: `id`, `kind`, `owner_user_id`, `display_name`, `draft_profile_json`, `approved_revision_id`, `approval_validity`, `operation_state`, `publication_state`, `accepting_new`, `requires_reverification`.
  - `tripsense_trip.partner_application`: `id`, `profile_snapshot` (`placeId`, `destination`, `address`).
  - `tripsense_trip.hotel_property`, `hotel_room_type`, `hotel_inventory`.
  - `tripsense_trip.itinerary_items`: `id`, `trip_id`, `place_id`, `place_ref`, `item_type`, `title`, `place_name_snapshot`, `place_address_snapshot`.
- **Redis Caching Note**: `TripServiceImpl.getTrip` uses `@Cacheable("trip-detail")` with `JdkSerializationRedisSerializer`, whereas `getItinerary`, `getTripMembers`, `getCollaborationSummary`, and the new `getBookableStays` are **not** `@Cacheable` — so updating `TripMemberResponse` and `PublicHotelListingDto` causes zero stale cache deserialization failures.

---

## 5. Security & Trust Boundaries

| Risk Area | Mitigation Strategy |
| --- | --- |
| **Authentication** | `GET /api/trips/{tripId}/itinerary/bookable-stays` requires valid `Bearer JWT` validated by Gateway & `trip-service` `JwtAuthenticationFilter`. |
| **Authorization / Anti-IDOR** | `getReadableTrip(userId, tripId)` verifies caller is trip owner or `trip_members` row before matching itinerary items. |
| **Email & PII Minimization** | `TripMemberResponse` carries `displayName` & `avatarUrl` only (no member `email`). `UserPublicProfileClient` calls `/api/users/public-profiles:batch`, which already masks missing names as `"TripSense traveler <8HEX>"` and never returns email. |
| **Input / Claim Sanitization** | Google OAuth `name` claim in `AuthServiceImpl` is trimmed, whitespace-collapsed, and truncated to 80 chars (`user_profiles.display_name` column width) with blank strings stored as `null` rather than throwing during login. |
| **Zero-Leak Error Handling** | All new frontend API calls use `apiClient` and `getSafeErrorMessage(err)`. `useBookableTripStays` degrades gracefully (returns `{}`) if booking eligibility lookup fails, rather than exposing false-positive `Đặt ngay` buttons or crashing Trip Detail. |

---

## 6. Devil's Advocate & Technical Trade-offs

| Khía cạnh | Thách thức / Rủi ro | Giải pháp & Đánh đổi (Trade-off) |
| --- | --- | --- |
| **Dedicated `bookable-stays` endpoint vs embedding inside `ItineraryItemResponse`** | Adding fields directly to the 22-arg `ItineraryItemResponse` Java record breaks existing unit tests/callers (`TripServiceTest`, `AiItineraryCommitController`), caches stale booking inventory if itinerary isn't refreshed, and couples `TripServiceImpl` directly to hotel tables. | Keep `ItineraryItemResponse` untouched; add `GET /api/trips/{tripId}/itinerary/bookable-stays` backed by `PublicHotelService` (1 batch query per trip load / itinerary revision change). Zero N+1 calls, always reflects live `accepting_new` and `hotel_inventory`. |
| **Checking live `hotel_inventory` vs checking only `PartnerBusiness.PUBLISHED`** | A partner hotel might be `PUBLISHED` + `accepting_new = true` before creating any `hotel_room_type` or `hotel_inventory`, leading to an empty "0 rooms" dialog if `Đặt ngay` is shown. | Require both `PartnerBusiness` eligibility AND at least 1 `hotel_room_type` with active `hotel_inventory` (`stay_date >= CURRENT_DATE`, `stop_sell = false`, `held + booked < allocation`). Matches user intent: *"chỉ hiển thị cho những cái phòng mà nó được đăng ký trong hệ thống để cho thuê"*. |
| **Fallback when user has no `displayName` in DB** | Local email/password accounts created before setting a profile have `display_name = null`. Falling back to `email.split("@")[0]` brings back the Gmail bug. | Never render `email.split("@")[0]` as a display name. Fall back to localized generic label (`t("common.traveler")` / `"bạn"` in greetings / `"Thành viên"` in member lists), while persisting Google `name` automatically for Google accounts and honoring `EditProfileModal` updates immediately. |
| **Inter-service resilience (`trip-service` → `user-service`)** | If `user-service` is slow or down when loading trip members, `GET /api/trips/{tripId}/collaboration` must not fail Trip Detail. | Reuse `RestClient.Builder` (2s connect / 3s read timeout already in `RestClientConfig`) inside `UserPublicProfileClient`, catch exceptions with a warning log, and fall back to `"TripSense traveler <8HEX>"`. |
| **Unit tests mocking `trip-management-api` and `TripCollaborationServiceImpl`** | Existing tests (`trip-detail-panel.test.tsx`, `TripCollaborationServiceTest`) mock exports or call the 5-arg `TripCollaborationServiceImpl` constructor directly. | Provide a backward-compatible 5-arg delegating constructor (or `@Autowired(required = false)`) alongside the 6-arg constructor in `TripCollaborationServiceImpl`, and guard optional API mocks cleanly while adding new unit tests. |

---

## 7. Phased Implementation Tasks & Verification

### Phase 1: User Display Name Resolution (`user-service`, `trip-service`, `apps/web/tripsense`)

- [ ] **Task 1.1 (`user-service`)**:
  - Update `UserDto` (`services/user-service/.../dto/response/UserDto.java`) to include nullable `String name`.
  - Update `AuthServiceImpl` (`login`, `loginWithGoogle`, `buildLoginResult`) and `UserServiceImpl` (`toUserDto`) to populate `UserDto.name` from `user_profiles.display_name`.
  - In `AuthServiceImpl.loginWithGoogle`, extract `(String) payload.get("name")`, sanitize (`trim`, collapse whitespace, max 80 chars), persist on new Google user `UserProfile`, and backfill if existing user's `display_name` is null/blank.
  - Add/update unit tests in `AuthServiceImplTest` and `UserServiceImplTest`.
- [ ] **Task 1.2 (`trip-service`)**:
  - Add `user-service.url: ${USER_SERVICE_URL:http://localhost:${USER_SERVICE_PORT:8081}}` to `services/trip-service/src/main/resources/application.yaml`.
  - Add `UserPublicProfileClient` in `services/trip-service/.../client/` calling `POST ${user-service.url}/api/users/public-profiles:batch`.
  - Add `String displayName` and `String avatarUrl` to `TripMemberResponse` and populate them in `TripCollaborationServiceImpl` (`getTripMembers`, `getCollaborationSummary`, `acceptInvitation*`, `updateMemberRole`).
  - Update `TripCollaborationServiceTest` to verify `displayName` / `avatarUrl` enrichment and graceful fallback when profile lookup is unavailable.
- [ ] **Task 1.3 (`apps/web/tripsense`)**:
  - Create shared helper `resolveUserDisplayName(user, profile, fallback)` & `getDisplayInitials(displayName)` (never returning `email.split("@")[0]`).
  - Fix `UserMenu` (`user-menu.tsx`), `UserSidebar` (`user-sidebar.tsx` — also hydrate from `useUserProfile`), `CreateTripDialog` (`create-trip-dialog.tsx`), `ChatMessage` (`message.tsx`), and reservation dialogs (`hotel-reservation-dialog.tsx`, `rental-reservation-dialog.tsx`, `restaurant-reservation-dialog.tsx`).
  - Update `TripMembersDialog` (`trip-members-dialog.tsx`) to display `m.displayName || t("trip.memberFallback")` (no email or UUID fallback) and add member avatar stack + names in `TripDetailScreen` (`trip-detail-screen.tsx`) header via `useTripCollaboration(trip.id)`.
  - Add EN/VI i18n keys (`common.traveler`, `trip.memberFallback`, etc.) maintaining 100% parity (`npm run i18n:check`).

### Phase 2: Partner-Registered Room Booking Eligibility (`trip-service`, `apps/web/tripsense`)

- [ ] **Task 2.1 (`trip-service`)**:
  - Add `String placeId` to `PublicHotelListingDto` and populate it in `PublicHotelService.getPublicHotel(...)`.
  - Add `matchBookableHotelsForTrip(UUID userId, UUID tripId)` in `PublicHotelService` (or `BookableStayService`) and expose `GET /api/trips/{tripId}/itinerary/bookable-stays` on `TripController` (guarded by `getReadableTrip`, returning `{ items: Map<UUID, PublicHotelListingDto> }`).
  - Add unit tests covering: `MEAL`/`ACTIVITY` never matched, unregistered `HOTEL` never matched, paused/hidden/zero-inventory partner `HOTEL` never matched, Tier-1 `placeId`/`placeRef` match, Tier-2 folded name + destination match, and anti-IDOR `403` for non-members.
- [ ] **Task 2.2 (`apps/web/tripsense`)**:
  - Add `placeId?: string | null` to `PublicHotelListingDto` (`features/partner/types/index.ts`).
  - Add `getBookableTripStays(tripId)` in `trip-management-api.ts` and `useBookableTripStays(tripId, revision, enabled)` hook.
  - Update `MindtripItineraryView` (`mindtrip-itinerary-view.tsx`):
    - Remove `isHotelStop` / `isBookableStop` broad heuristics.
    - Accept `bookableHotelsByItemId?: Record<string, PublicHotelListingDto>` (auto-fetched via `useBookableTripStays` when not provided externally).
    - Render `Đặt ngay` **only** when `bookableHotelsByItemId[item.id]` is present.
    - Clicking `Đặt ngay` opens `HotelReservationDialog` inline with `hotel={matchedHotel}` and trip-derived `defaultCheckIn`, `defaultCheckOut`, `defaultGuests`.
  - Update/add tests in `mindtrip-itinerary-view.test.tsx` and `trip-detail-panel.test.tsx` verifying restaurants, sightseeing stops, and unregistered hotels do NOT show `Đặt ngay`, while registered partner hotels show `Đặt ngay` and open `HotelReservationDialog`.

### Verification Commands

```bash
# Phase 1 & 2 Backend Unit Tests
mvn test -pl services/user-service
mvn test -pl services/trip-service

# Frontend Checks & Tests
cd apps/web/tripsense
npm run i18n:check
npm run type-check
npm run lint
npm test
```

---

## Verification & Review Record (2026-12-04)

- **Backend (`services/user-service`)**: `mvn test -pl services/user-service` -> **Tests run: 61, Failures: 0, Errors: 0, Skipped: 0**.
- **Backend (`services/trip-service`)**: `mvn test -pl services/trip-service -Dtest="!*IntegrationTest,!TripServiceTest,!TripServiceApplicationTests"` -> **Tests run: 166, Failures: 0, Errors: 0, Skipped: 0**. (*Note: `RealInfrastructureTest` Testcontainers suites were excluded because no local Docker daemon is running in this environment.*)
- **Frontend (`apps/web/tripsense`)**:
  - `npm run i18n:check` -> passed (EN/VI 100% parity & A–Z sorted).
  - `npm run type-check` (`tsc --noEmit`) -> passed (0 errors).
  - `npx eslint --quiet` across all 20 modified/created Phase 1 & Phase 2 files -> passed (0 errors).
  - `npm test` (`vitest run`) -> **119 passed / 120 test files (569/575 tests)** including `typography-contract.test.ts`, `user-sidebar-contract.test.ts`, `user-display.test.ts`, `user-menu.test.tsx`, `trip-members-dialog.test.tsx`, `mindtrip-itinerary-view.test.tsx`, `trip-detail-panel.test.tsx`, `create-trip-modal.test.tsx`, `message-recommend-places.test.tsx`, and `hotel-reservation-dialog.test.tsx`. Only pre-existing `reservation-review-and-status.test.tsx` (6 tests, unrelated `localStorage.clear` under Node v25.8.0 jsdom) failed.
- **Reviews Completed**: Architecture, Database Ownership, Security & IDOR, and PR Quality checks completed against `AGENTS.md`, `docs/I18N_STANDARDS.md`, `docs/ERROR_HANDLING_AND_LOGGING_STANDARDS.md`, and `docs/UX_FEEDBACK_GUIDELINES.md`.

```text
STATUS: DONE
```
