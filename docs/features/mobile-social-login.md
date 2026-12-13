# Mobile Social Login (Google + Apple) — Specification & Implementation Plan

`STATUS: IMPLEMENTING` (approved 2026-12-13; code done locally, not committed; needs Google Android/iOS clients and Apple Developer setup to test end to end)

- **Owner Service**: `services/user-service`
- **Affected Components**: `apps/mobile/tripsense`, `services/user-service`, `services/api-gateway` (no change expected: `/api/auth/**` already routed)
- **Created Date**: 2026-12-13
- **Target PR Boundaries**: Phase 1 (backend: multi-audience Google + new Apple endpoint), Phase 2 (mobile: Google + Apple buttons), Phase 3 (console setup + device verification)

---

## 1. Goal & Requirements

Let a traveler sign in or sign up on the mobile app with Google or Apple, with the same account model as the web.

**In scope**
- "Continue with Google" on Android and iOS; "Continue with Apple" on iOS (Apple requires it when another social login is offered; Android shows it only if approved, see Open Questions).
- Backend `POST /api/auth/apple` (new); `POST /api/auth/google` (exists, used by web) accepts mobile client IDs too.
- Auto-provision an ACTIVE user + profile on first login. An existing password account with the same email is NOT linked: it answers 409 `OAUTH_ACCOUNT_CONFLICT` (same rule as the existing Google flow), and the app shows that message.
- Buttons on login and register screens, i18n (vi/en), zero-leak error handling.

**Out of scope**: unlinking providers, Apple "Sign in with Apple" on web, Apple token-revocation on account deletion (listed as follow-up), push notifications.

**Acceptance criteria**
1. Google login on a real Android and iOS device ends on Explore with a valid session; the refresh flow works after app restart.
2. Apple login on a real iPhone ends on Explore; second login with a hidden "private relay" email maps to the same user via `sub`.
3. An email already registered with a password is not duplicated: the API answers 409 and the app asks the traveler to sign in normally.
4. Cancelling the native sheet shows no error. Network/verification failures show a localized, sanitized message.
5. INACTIVE/suspended users get 403 and the mobile app shows the existing blocked message.

**Domain invariants**: `(auth_provider, provider_id)` unique; email from Apple is trusted only when `email_verified` is true; a user with ROLE_ADMIN cannot use the mobile User app (existing rule).

## 2. Architecture & Service Boundaries

```
Mobile app ──native SDK──▶ Google / Apple  (returns ID token / identity token)
Mobile app ──POST /api/auth/{google|apple}──▶ API Gateway ──▶ user-service
user-service: verify token signature + aud + iss + exp ─▶ find/link/create user ─▶ issue access JWT + refresh token
```

- Ownership stays in `user-service` (`AuthController`, `AuthServiceImpl`, `users` table). No new service, no Kafka, no cross-service calls.
- Credentials: client secrets are not needed (we only verify ID tokens with public keys). Client IDs are backend config.
- Mobile uses the existing dio + cookie jar session, so the refresh-token cookie from the response is stored like email login.

## 3. API & Event Contracts

### `POST /api/auth/google` (existing, extended)
Request `{ "idToken": "..." }`. Behavior change only: the verifier accepts a **list** of audiences (web, Android, iOS client IDs).
Config: `GOOGLE_CLIENT_ID` stays; add `GOOGLE_EXTRA_CLIENT_IDS` (comma-separated).

### `POST /api/auth/apple` (new, public, in `WHITE_LIST`)
```json
{ "identityToken": "string (required, Apple JWT)",
  "nonce": "string (required, raw nonce; token's nonce claim must equal SHA-256 hex of it)",
  "givenName": "string (optional, only sent by Apple on first authorization)",
  "familyName": "string (optional)" }
```
Response and cookie: identical to `/api/auth/google` (`LoginResponse`).
Errors: 400 missing fields; 401 invalid/expired token, bad `aud`/`iss`/`nonce`; 403 inactive user; 503 Apple keys unreachable.
Config: `APPLE_CLIENT_IDS` (iOS bundle ID `com.tripsense.travel`, plus Services ID if web is added later).

No events.

## 4. Data Model & Migrations

No new table. Reuse `users.auth_provider` (`LOCAL|GOOGLE|APPLE`) and `users.provider_id` with the existing partial unique index `uq_users_provider`.
- Flyway migration only if `auth_provider` has a CHECK constraint that rejects `APPLE` (verify first; otherwise none).
- Apple may hide the email (`@privaterelay.appleid.com`): stored as the user's email as-is. Name is taken from the first-login payload; if absent use the email local part.
- Rollback: drop nothing; APPLE rows can remain inert.

## 5. Security & Trust Boundaries

| Risk | Control |
|---|---|
| Token substitution | Verify `aud` ∈ configured client IDs, `iss` (`https://accounts.google.com` / `https://appleid.apple.com`), `exp` |
| Apple signature | Verify RS256 against `https://appleid.apple.com/auth/keys` (cached, refreshed on unknown `kid`) |
| Replay of Apple token | Client sends hashed nonce to Apple; backend checks the `nonce` claim against SHA-256(raw nonce) |
| Account takeover by email | Link by email only when provider says `email_verified=true`; otherwise reject with 401 |
| Relay email | Look up by `(APPLE, sub)` first, email second |
| Secrets/PII in logs & UI | Never log tokens or emails; mobile shows only localized messages (`docs/ERROR_HANDLING_AND_LOGGING_STANDARDS.md`) |
| Abuse | Existing gateway rate limit on `/api/auth/**` |

## 6. Devil's Advocate & Technical Trade-offs

- **Blocker outside code**: Google needs Android (SHA-1/SHA-256 per flavor: `com.tripsense.app`, `.dev`) and iOS OAuth client IDs; Apple needs a paid Developer account with Sign in with Apple enabled on App ID `com.tripsense.travel`. The handoff already records Google as blocked by missing client IDs. Code can be written first, but cannot be tested end to end without them.
- **Apple on iOS only** is the simplest and meets App Store rule 4.8. Android Apple login needs a web flow + Services ID + return URL; rejected for now.
- **Library choice**: `google_sign_in` + `sign_in_with_apple` (official-style, well maintained) vs hand-rolled OAuth browser flow (more code, worse UX). Chosen: the two packages.
- **Release signing**: Play-signed builds change the SHA-1; the release/Play SHA must be registered too, otherwise Google login works in debug only.
- **iOS cannot be built on this Windows machine**; iOS verification goes through Codemagic/TestFlight (CI branches `ci/ios-codemagic-testflight` exist).

## 7. Phased Implementation Tasks & Verification

**Phase 1: backend**
1. `GoogleTokenVerifier`: audiences from `GOOGLE_CLIENT_ID` + `GOOGLE_EXTRA_CLIENT_IDS`. Test: token with extra aud accepted, unknown aud rejected.
2. `AppleTokenVerifier` + `AppleLoginRequest` + `AuthService.loginWithApple` + `/api/auth/apple`. Tests: valid, expired, wrong aud/iss/nonce, relay email, link-by-verified-email, inactive user.
3. Add env to `docker-compose.yml` / `env` examples (no secrets in git).

**Phase 2: mobile**
1. Add `google_sign_in`, `sign_in_with_apple`, `crypto`; iOS capability + `Info.plist` (Google reversed client ID), Android nothing extra beyond the console.
2. `AuthRepository.loginWithGoogle/loginWithApple`, session controller wiring, buttons under the login and register forms (Apple shown on iOS only), l10n keys vi/en, error mapping.
3. Widget tests with fake repository (success, cancel, error, blocked user).

**Phase 3: verification**
- Backend: `mvn test` in `user-service`.
- Mobile: `flutter analyze`, `flutter test`; real-device check on Android (this phone) and iOS (TestFlight).

**Needed from you before Phase 3**: Google Android + iOS OAuth client IDs (and SHA-1 of the debug/release keystores), Apple Developer access for Sign in with Apple, and whether prod VPS env can be updated.

## Open Questions
1. Show "Continue with Apple" on Android too (needs web flow) or iOS only? Proposed: iOS only.
2. Do you already have the Google OAuth client IDs and an Apple Developer account?

## Human Approval Gate

Do not write or modify application code until the user explicitly says `Approved`, `Implement`, or `Proceed`.

## Implementation Notes (2026-12-13)

- Google on mobile uses `serverClientId` = the existing **web** client ID (`GOOGLE_SERVER_CLIENT_ID` dart-define), so Android and iOS tokens carry the audience the backend already trusts. `GOOGLE_EXTRA_CLIENT_IDS` remains available if a platform client ID is ever used as audience.
- Android still needs an Android OAuth client (package `com.tripsense.app`, plus `.dev`) with the SHA-1 of the signing key, in the same Google Cloud project, or the sheet fails with a developer error.
- iOS still needs an iOS OAuth client: add `GIDClientID` and its reversed-ID URL scheme to `ios/Runner/Info.plist`; Sign in with Apple capability is declared in `Runner.entitlements` and must be enabled on App ID `com.tripsense.travel`.
- Production env: set `GOOGLE_CLIENT_ID`, `APPLE_CLIENT_IDS=com.tripsense.travel` (and optionally `GOOGLE_EXTRA_CLIENT_IDS`) on the user-service container.
- Apple keys unreachable currently surfaces as a generic 500, not the planned 503.
