# Kheyal — Mobile API, Database & Push Compatibility Plan

> **Status:** Approved Specification — Zero backend code or database migrations have been modified yet.  
> **Scope:** Ensuring Flutter (`mobile/`) and Next.js (`client/`) safely share `server/` (Express) and PostgreSQL 18 without breaking existing web functionality.

---

## 1. Authentication Compatibility Contract

### Existing Web Behavior (Preserved 100%)
- Browser clients authenticate via `POST /auth/signup`, `POST /auth/login`, and `POST /auth/google` without any mobile header.
- Express sets the `HttpOnly`, `Secure` (prod), `SameSite` `kheyal_session` cookie and returns `{ message, user }` — the raw session token is **never** included in JSON for web requests.
- `server/src/middleware/auth.js` (`requireAuth`) already reads `kheyal_session` cookie first, falling back to `Authorization: Bearer <token>`, validating `SHA-256(token)` in PostgreSQL `sessions` with 7-day sliding renewal (15-minute write throttle) and immediate revocation on `POST /auth/logout`.

### Mobile Opt-In Response Mode (M1)
- Flutter sends the request header `X-Client-Platform: mobile` on `POST /auth/signup`, `POST /auth/login`, and `POST /auth/google`.
- **Security Clarification (Mandatory):**
  - `X-Client-Platform: mobile` **only selects the mobile response format**; it is **not** a security boundary.
  - **CORS does not protect endpoints against native clients, curl, or automated scripts** (CORS is enforced only by web browsers).
  - Real endpoint protection comes from TLS/HTTPS, `bcrypt` password hashing, Zod validation, server-side rate limiting, `SHA-256` hashed session tokens in PostgreSQL, and OS-level encrypted token storage (`FlutterSecureStorage`).
- **Response & Headers (when `X-Client-Platform: mobile` is present):**
  - Set `Cache-Control: no-store` and `Pragma: no-cache` on every mobile auth response so proxies and clients never cache raw session tokens.
  - Skip `setSessionCookie` and return `{ message, user, sessionToken, expiresAt }`.
  - Flutter stores `sessionToken` exclusively in `FlutterSecureStorage` and sends `Authorization: Bearer <sessionToken>` on all protected requests.
- **Auth Rate Limiting (PRD §15 — M1):**
  - Mount rate limiting (`express-rate-limit`) on `POST /auth/login` (10/15m), `POST /auth/signup` (10/1h), `POST /auth/google` (15/15m) (and future `POST /auth/forgot-password`) to protect against brute-force and credential stuffing.
  - **Rate-Limit Store Operational Note:** The current limiters use `express-rate-limit`'s default `MemoryStore`, which is process-local and does not share counters across multiple backend instances. This is acceptable for Kheyal's current single-instance persistent deployment; if Kheyal scales horizontally across multiple Node.js instances, migrate to a shared store such as Redis or an appropriately designed PostgreSQL-backed store.
  - **Reverse-Proxy Operational Note:** Express `trust proxy` currently remains `false`. Before deploying behind a trusted reverse proxy (e.g., Render/Railway/Nginx), configure the explicit proxy hop count matching the actual hosting topology rather than enabling unrestricted `trust proxy: true` merely to alter rate-limit IP detection.
- **Google OAuth Multi-Audience Verification (M1):**
  - Update `authService.verifyGoogleToken` to accept an array of allowed Google OAuth Client IDs (Web + Android + iOS, configured via env vars) rather than a single string, and accept optional `timezone` in `POST /auth/google` (falling back to `'Asia/Kolkata'`).
- **Logout & Revocation:**
  - `POST /auth/logout` with `Authorization: Bearer <token>` revokes `req.session.id` in PostgreSQL immediately (`revoked_at = NOW()`). Flutter deletes the local token from `FlutterSecureStorage` even if offline.

---

## 2. Endpoint Classification (M1, M2, M3)

| Endpoint | Classification | Milestone | Notes |
|---|---|---|---|
| `GET /health` | **Existing (As-Is)** | M1 | Public health check. |
| `GET /auth/me` | **Existing (As-Is)** | M1 | Already supports `Authorization: Bearer <token>`. |
| `POST /auth/logout` | **Existing (As-Is)** | M1 | Already revokes Bearer session in PostgreSQL. |
| `POST /auth/login` | **Modified** | M1 | Add mobile response format (`X-Client-Platform: mobile`), `Cache-Control: no-store`, rate limiting. |
| `POST /auth/signup` | **Modified** | M1 | Add mobile response format, `Cache-Control: no-store`, rate limiting. M1 uses Email + Password + timezone only (`display_name` deferred to M3). |
| `POST /auth/google` | **Modified** | M1 | Add mobile response format, `Cache-Control: no-store`, rate limiting, multi-audience `verifyIdToken`, optional `timezone`. Mobile `google_sign_in` SDK integration is deferred (UI placeholder in M1 until Android/Web OAuth credentials are ready). |
| `POST /deadlines/parse` | **Existing (Modified in M2 for TZ)** | M2 | Returns `{ preview }` without saving. Planned M2 fix: make `parsingService.js` timezone-aware using client IANA `timezone` so cloud UTC servers match local device dates. |
| `GET /deadlines/next` | **Existing (Modified in M3 for buffer)** | M2 / M3 | Returns `{ rankedDeadlines, overdueCount }`. **Flutter Model Rule:** undated deadlines serialize `slackHours: Infinity` as JSON `null`, so Dart must type `slackHours` as nullable `double?`. M3 wires user's saved `start_by_buffer_hours` instead of hardcoded `2.0`. |
| `POST /deadlines`, `GET /deadlines`, `GET /deadlines/:id`, `PATCH /deadlines/:id`, `DELETE /deadlines/:id` | **Existing (As-Is)** | M2 | All scoped by `user_id` with Zod validation and automatic reminder lifecycle management. |
| `GET /me/preferences`, `PATCH /me/preferences` | **New** | M3 | Reads/updates `display_name`, `timezone`, `start_by_buffer_hours`, `quiet_hours_start`, `quiet_hours_end`, `onboarding_completed` on `users`. |
| `GET /reminders`, `PATCH /reminders/:id/open` | **New** | M3 | Powers `16 — Notification Centre` and records `reminders.opened_at` for tap telemetry. |
| `POST /push/mobile-token`, `DELETE /push/mobile-token` | **New** | M3 | Registers/revokes FCM/APNs device tokens in `device_push_tokens` scoped to `req.user.id`. |
| `POST /push/test` | **Modified** | M3 | Dispatches test push to both Web Push subscriptions and mobile `device_push_tokens`. |
| `POST /auth/forgot-password`, `POST /auth/reset-password` | **New (Deferred)** | M3 | Deferred until email provider is chosen (old Resend keys must never be reused or exposed). |

---

## 3. Database Migration Plan (Additive & Reversible — Not Yet Executed)

All 5 existing tables (`users`, `sessions`, `deadlines`, `reminders`, `push_subscriptions`) remain **100% untouched** for M1 and M2. No migrations are executed now.

Planned **M3** additive migrations (reversible via `DROP COLUMN` / `DROP TABLE` rollback scripts where practical):

1. **`006_add_user_preferences_columns.sql` (Additive `ALTER TABLE users`):**
   - Preserves existing `timezone VARCHAR(64) NOT NULL DEFAULT 'Asia/Kolkata'`.
   - Adds directly on `users` (no redundant separate `user_preferences` table):
     - `display_name VARCHAR(120) NULL`
     - `start_by_buffer_hours NUMERIC(4,2) NOT NULL DEFAULT 2.0 CHECK (start_by_buffer_hours >= 0 AND start_by_buffer_hours <= 24)`
     - `quiet_hours_start TIME NOT NULL DEFAULT '23:00'`
     - `quiet_hours_end TIME NOT NULL DEFAULT '07:00'`
     - `onboarding_completed BOOLEAN NOT NULL DEFAULT FALSE`
2. **`007_add_reminders_opened_at.sql` (Additive `ALTER TABLE reminders`):**
   - Adds `opened_at TIMESTAMPTZ NULL` to `reminders` (PRD §13) + index on `(deadline_id, send_at DESC)` for Notification Centre queries.
3. **`008_create_device_push_tokens.sql` (Additive Table):**
   - `id UUID PRIMARY KEY DEFAULT gen_random_uuid()`
   - `user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE`
   - `platform VARCHAR(16) NOT NULL CHECK (platform IN ('android', 'ios'))`
   - `fcm_token TEXT NOT NULL UNIQUE`
   - `device_name VARCHAR(120) NULL`
   - `created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()`
   - `last_seen_at TIMESTAMPTZ NOT NULL DEFAULT NOW()`
   - Index on `(user_id)`.
4. **`009_create_password_reset_tokens.sql` (Deferred to M3 with Email Provider Decision):**
   - `id UUID PK`, `user_id UUID FK CASCADE`, `token_hash CHAR(64) UNIQUE`, `expires_at TIMESTAMPTZ`, `used_at TIMESTAMPTZ NULL`, `created_at TIMESTAMPTZ`.

---

## 4. Dual-Channel Push Notification Architecture (M3)

- **Existing Web Push Preserved:** `push_subscriptions` and `web-push` (VAPID) continue operating unchanged for `client/`.
- **Additive Mobile Push Channel (FCM/APNs):**
  - `reminderWorker.js` keeps its single `node-cron` loop, `expireMissedReminders(15)`, and `claimDueReminders` (`FOR UPDATE OF r SKIP LOCKED`).
  - **Quiet Hours Rule (Owner Approved — HOLD UNTIL 07:00 AM):** Reminders whose `send_at` falls within the user's quiet window (`quiet_hours_start` to `quiet_hours_end`, default `23:00–07:00`) are held until `07:00 AM` local time—never shifted earlier.
  - **Channel Failure Isolation (Mandatory):** Inside `processClaimedReminder`:
    1. Fetch `webSubs` (`push_subscriptions`) and `mobileTokens` (`device_push_tokens`) independently.
    2. Dispatch Web Push inside its own `try/catch` loop (pruning HTTP `404`/`410`).
    3. Dispatch FCM/APNs (`firebase-admin`) inside a **separate isolated `try/catch` loop** (pruning `messaging/registration-token-not-registered` / `messaging/invalid-registration-token`).
    4. A Firebase outage or misconfiguration can **never** prevent Web Push delivery, and a Web Push error can **never** prevent FCM/APNs delivery.
    5. Mark reminder `sent` if `deliveredWeb + deliveredMobile > 0`; otherwise apply the existing `MAX_ATTEMPTS = 3` retry/fail policy.
