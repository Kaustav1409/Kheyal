# Kheyal — Flutter Mobile Development Plan

> **Status:** Approved Architectural Plan (Documentation Phase) — Implementation of Milestone M1 awaits separate owner approval.  
> **ADRs:** [`D-14`, `D-15`, `D-16`](decisions.md) | **PRD Reference:** [`docs/PRD.md` Addendum v1.1](PRD.md)  
> **Workspace Target:** `D:\PROJECTS\Kheyal\mobile\` (coexisting with `client/`, `server/`, `docs/`)

---

## 1. Technology Stack & Platform Strategy

- **Framework & Language:** Flutter (stable) + Dart (local SDK verified at `C:\src\flutter\bin\`).
- **UI System:** Material 3 with custom Kheyal **Academic Blue** `ThemeData` and `ThemeExtension` tokens extracted from Stitch project `9837260838639297335` (`#245A85` primary, `#00426B` deep blue, `#F6FAFF` surface, `DM Serif Display` headings, `DM Sans` UI, 8px corner radius).
- **Navigation:** `go_router` with `StatefulShellRoute.indexedStack` for persistent bottom tabs, auth redirect guards, and push deep-link routing.
- **State Management:** `flutter_riverpod` (`AsyncNotifier` / `Notifier`) with dependency injection and test provider overrides.
- **Networking:** `dio` with typed `ApiException`, `AuthInterceptor` (Bearer token + `X-Client-Platform: mobile` response-format selector), and idempotent `GET` retry with exponential backoff.
- **Secure Storage:** `flutter_secure_storage` (Android Keystore / EncryptedSharedPreferences; iOS Keychain) for opaque session tokens only. Never store plaintext passwords or tokens in `SharedPreferences`.
- **Push Notifications (M3):** `firebase_core` + `firebase_messaging` (FCM for Android; APNs via FCM for iOS) + `flutter_local_notifications` for foreground display.
- **Rollout Strategy:** **Android-first** development and testing on Windows while maintaining full Android/iOS-compatible Dart/Flutter code. iOS physical testing, Xcode signing, and APNs `.p8` setup run later on macOS/CI.

---

## 2. Feature-Based Folder Structure (`mobile/`)

```text
mobile/
├── pubspec.yaml
├── assets/
│   ├── images/
│   │   ├── kheyal_logo_circle.png         # Stitch asset 13186789706754520885
│   │   └── shader_bg.png                  # Stitch asset 4db64db1ea4140cd9d9cee33d2d7688d
│   └── fonts/                             # Offline-bundled DM Serif Display & DM Sans (optional)
├── lib/
│   ├── main.dart                          # Bootstrap: ProviderScope, Firebase init (M3), KheyalApp
│   ├── app.dart                           # MaterialApp.router wired to GoRouter + KheyalTheme
│   ├── core/
│   │   ├── config/env.dart                # API_BASE_URL via --dart-define (never hardcoded prod)
│   │   ├── theme/
│   │   │   ├── kheyal_colors.dart         # Academic Blue palette tokens
│   │   │   ├── kheyal_typography.dart     # DM Serif Display + DM Sans TextTheme
│   │   │   ├── kheyal_spacing.dart        # 4/8/16/24/32px spacing, 8px radius, 20px screen margin
│   │   │   └── kheyal_theme.dart          # Material 3 ThemeData + custom ThemeExtensions
│   │   ├── network/
│   │   │   ├── dio_client.dart            # BaseOptions, timeouts, AuthInterceptor, RetryInterceptor
│   │   │   ├── api_exception.dart         # Typed errors (network, 401, 400 validation, 429, 5xx)
│   │   │   └── connectivity_provider.dart # Network status via connectivity_plus
│   │   ├── storage/
│   │   │   └── secure_token_storage.dart  # FlutterSecureStorage wrapper
│   │   ├── router/
│   │   │   ├── app_router.dart            # GoRouter, StatefulShellRoute, reactive auth redirect
│   │   │   └── route_paths.dart           # Typed route constants
│   │   ├── notifications/                 # M3: FCM + foreground local notifications + deep links
│   │   └── widgets/                       # Shared Stitch-faithful widgets (buttons, cards, chips, skeletons)
│   └── features/
│       ├── auth/                          # M1: Splash, Onboarding, Login (+03b), Sign Up (+04b); M3: Recovery (+05b)
│       │   ├── data/                      # AuthRepository, User model
│       │   ├── presentation/              # Screens & inline error/loading/success state widgets
│       │   └── providers/                 # authControllerProvider (AsyncNotifier)
│       ├── dashboard/                     # M2: Home Dashboard ("Do This Next" hero, overdue banner, up next)
│       ├── deadlines/                     # M2: Smart Task Capture, ParsePreviewCard, Study Planner
│       ├── notifications/                 # M3: Notification Centre (reminder history + opened_at tracking)
│       └── settings/                      # M3: Profile, Quiet Hours (hold until 07:00), Buffer, Push toggle
└── test/
    ├── unit/                              # Models (nullable slackHours!), formatters, Dio interceptors
    ├── widget/                            # Auth forms/states, ParsePreviewCard, HeroTaskCard, undo SnackBar
    └── integration/                       # End-to-end auth → capture → confirm → rank → complete flow
```

---

## 3. Verified Package Recommendations (`pub.dev`, verified 2026-12-09)

| Package | Verified Latest | Purpose | Target Milestone |
|---|---|---|---|
| `go_router` | `^18.2.0` | Declarative routing, shell tabs, auth redirects, deep links | M1 |
| `flutter_riverpod` | `^3.5.0` | State management, async caching, DI, test overrides | M1 |
| `dio` | `^5.11.1` | REST client, auth/retry/error interceptors | M1 |
| `flutter_secure_storage` | `^11.2.0` | Encrypted OS keystore/keychain session storage | M1 |
| `google_fonts` | `^9.0.0` | `DM Serif Display` & `DM Sans` typography | M1 |
| `intl` | `^0.20.3` | Day-first local date/time formatting (`en_GB`) | M2 |
| `connectivity_plus` | `^7.3.2` | Offline / poor-network detection banner | M2 |
| `firebase_core` | `^5.2.0` | Firebase initialization (Android/iOS) | M3 |
| `firebase_messaging` | `^17.1.0` | FCM/APNs token registration & background push | M3 |
| `flutter_local_notifications` | `^23.0.4` | Foreground push notification banners | M3 |

*Dependencies are NOT installed yet; exact constraints will be resolved during M1 `flutter pub get`. Note: `google_sign_in` is explicitly **deferred** (M1 builds the Stitch Google CTA as a UI placeholder until Android/Web OAuth credentials are ready), and M1 stores the lightweight `onboarding_completed` flag in `flutter_secure_storage` (no extra `shared_preferences` package required in M1).*

---

## 4. Client Resilience, Models & Offline Behavior

- **Nullable `slackHours` Contract:** Undated deadlines return `slackHours: null` in JSON (backend `Infinity` serializes to `null`). Dart `Deadline` models must define `final double? slackHours;` and handle undated tasks cleanly without throwing cast errors.
- **Timezone Parsing Resolution:** `POST /deadlines/parse` currently passes `{ timezone }` from controller to `parsingService.js`, which does not yet adjust `referenceDate` for non-server timezones. In M2, mobile will always send the device IANA timezone, and `parsingService.js` will be updated to interpret relative/date-only expressions in the client's timezone so local and cloud UTC servers behave identically.
- **Error & Retry Policy:**
  - `AuthInterceptor`: On HTTP `401`, clears `FlutterSecureStorage` token and redirects to `/login`. Handles HTTP `429` (auth rate limit) with user-friendly retry messaging.
  - `RetryInterceptor`: Retries idempotent `GET` requests up to 2 times with exponential backoff on timeouts/socket errors; never auto-retries `POST`/`PATCH`/`DELETE` mutations.
- **Offline / Poor Network:** Non-blocking `OfflineBanner` via `connectivity_plus`; cached read-only view of last-fetched ranked deadlines in memory/local cache; write actions display clear offline feedback rather than silent failure.

---

## 5. Phase-Wise Milestone Roadmap (M1–M5)

### Milestone M1 — Flutter Foundation & Authentication *(Next — Awaiting Approval)*
- **Scope:** Scaffold `mobile/` via Flutter stable; Stitch Academic Blue design tokens, `DM Serif Display`/`DM Sans`, bundled logo & shader assets; `GoRouter` + `Riverpod` + `Dio` + `FlutterSecureStorage`; Stitch screens `01` Splash, `02` Onboarding (local completion flag in `flutter_secure_storage`), `03/03b` Login (with Stitch Google CTA as UI placeholder; `google_sign_in` deferred), `04/04b` Sign Up (Email + Password only; `display_name` deferred to M3), and authenticated `06` Home shell.
- **Backend Updates:** Opt-in `X-Client-Platform: mobile` response format + `Cache-Control: no-store` on `/auth/login`, `/auth/signup`, `/auth/google`; auth rate limiting; multi-audience Google ID-token verification + optional `timezone`. Zero changes to web `HttpOnly` cookie flow.
- **Acceptance Criteria & Tests:**
  - `flutter analyze` passes with 0 errors.
  - Unit tests for `AuthRepository`, `User` model, `AuthInterceptor` (401 handling), and token storage.
  - Widget tests for `03/03b` (loading/error states) and `04/04b` (validation/success states).
  - Backend Supertest regression suite (all 63 existing tests + new mobile Bearer & rate-limit tests) passes.
  - App restarts authenticated via `FlutterSecureStorage` and logs out with server-side session revocation.

### Milestone M2 — Core Productivity Loop
- **Scope:** Full `06` Home Dashboard ("Do This Next" hero card, overdue banner, up-next list, 5-second undo SnackBar with rollback), `07` Smart Task Capture + mandatory editable `ParsePreviewCard`, `13` Study Planner (`Upcoming`/`Overdue`/`Completed` tabs, subject filter, edit/delete bottom sheets). Non-Phase-A Stitch widgets hidden/gated cleanly.
- **API Requirements:** Existing `/deadlines/next`, `/deadlines/parse`, `/deadlines` CRUD (zero breaking DB changes) + timezone-aware parsing hardening.
- **Acceptance Criteria & Tests:**
  - Unit tests for nullable `slackHours` parsing and day-first formatting.
  - Widget tests for `ParsePreviewCard` confirmation contract, `HeroTaskCard` missing-effort prompt, and 5-second undo rollback.
  - End-to-end flow on Android emulator/device: Login → NLP parse → edit preview → confirm → verify hero rank → complete + undo.

### Milestone M3 — Notifications, Preferences & Settings
- **Scope:** `16` Notification Centre, `17` Profile & Settings (display name, push toggle, quiet hours hold-until-07:00, start-by buffer slider, logout), `05/05b` Password Recovery (once email provider is approved), FCM Android push + iOS-ready Firebase/APNs integration + foreground local notifications.
- **Backend & DB Requirements:** Additive migrations (`ALTER TABLE users` for preference columns, `ALTER TABLE reminders ADD COLUMN opened_at`, `CREATE TABLE device_push_tokens`, and `CREATE TABLE password_reset_tokens` once email provider is chosen); new endpoints (`/me/preferences`, `/reminders`, `/reminders/:id/open`, `/push/mobile-token`, `/auth/forgot-password` + `reset-password`); dual-channel isolated push dispatch + quiet-hours hold-until-07:00 logic in `reminderWorker.js`.
- **Acceptance Criteria & Tests:**
  - Backend tests for preferences persistence, quiet hours hold-until-07:00, `opened_at` recording, and isolated dual-channel push (FCM failure does not block Web Push and vice versa).
  - Real FCM push notification arrives on Android device with app closed and deep-links into the target screen.

### Milestone M4 — Phase B: Academic Workspace
- **Scope:** `18` Academic Calendar, `14` Notes Workspace (Copy B `74810ecbe7e24949b33f1b3c9e15f464` canonical), `09/09b` Upload Study Material (object storage), `08` Resource Reader, `15` Learning Analytics, `11` Interactive Flashcards, `12/12b` Self-Assessment & Exam Engine.
- **Execution:** Planned and approved one module at a time after M3 validation.

### Milestone M5 — Phase C: AI & Collaboration Ecosystem
- **Scope:** `10` AI Study Studio, `21` AI Document Chat, `22` AI Summary & Mind Maps, `23` AI Podcast Player, `24` AI Presentation Studio, `25` Digital Whiteboard, `19`/`20`/`20b` Academy Center & Courses, `26` Community, `27`/`28` Groups & Group Workspace, `29` Messages, `30` Meetings & Study Sessions.
- **Execution:** Planned and approved per module with dedicated infrastructure, privacy, and cost reviews.

---

## 6. Android & iOS Platform Configuration & Security Notes
- **Android:** `minSdkVersion >= 23`, `POST_NOTIFICATIONS` permission (Android 13+), high-importance channel `kheyal_deadlines`, `cleartextTrafficPermitted="false"` in release builds (debug-only cleartext for local LAN dev testing).
- **iOS (Compatible Architecture, Deferred Device Signing):** `IPHONEOS_DEPLOYMENT_TARGET >= 14.0`, Keychain entitlements, Push Notifications + Background Modes (`remote-notification`), ATS HTTPS enforced.
- **Public Repo Hygiene:** Before M3, `.gitignore` must exclude `google-services.json`, `GoogleService-Info.plist`, Android keystores (`*.jks`, `key.properties`), and Firebase Admin service account JSON.
