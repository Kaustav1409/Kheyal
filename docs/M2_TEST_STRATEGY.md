# Kheyal — Milestone M2 Test Strategy
## Backend, Flutter Unit, Widget, Security & Regression Testing (Revised Planning Only)

> **Status:** Revised Planning Specification — Zero test files modified yet.  
> **Current Verified Baselines:** Backend **74/74** tests (7 Vitest + Supertest files) | Flutter **57/57** tests (7 files) | `flutter analyze` **0 issues**.

---

## 1. Backend Tests (`server/tests/` — Vitest + Supertest)

### New & Updated Tests (Stage M2.1)
- **English parse warning assertions (`server/tests/intelligence.test.js`):**
  - Update existing lines 50 & 57 from Hinglish assertions (`'Time nahi diya'`, `'Date samajh nahi aayi'`) to the new clear English warning strings.
- **Timezone-aware NLP parsing (`POST /deadlines/parse`):**
  - Verify relative dates (`"tomorrow 5pm"`) and date-only inputs (`"25/10"`) produce exact expected UTC `dueAt` timestamps across `Asia/Kolkata`, `America/New_York`, and `UTC`.
  - Verify invalid IANA `timezone` returns HTTP `400` validation error.
  - Verify omitted `timezone` falls back to `req.user.timezone`.
- **Idempotent Undo re-activation (`PATCH /deadlines/:id` `{ status: 'active' }`):**
  - Verify completing cancels pending reminders, undoing (`status: 'active'`) clears `completedAt` and re-schedules future reminders, and calling `status: 'active'` twice does **not** create duplicate pending reminders.

### Regression & Security Suites (Must Stay 100% Green)
- All **74 existing backend tests** across `db.test.js`, `auth.test.js`, `mobileAuth.test.js`, `deadlines.test.js`, `intelligence.test.js`, `reminderWorker.test.js`, and `push.test.js`.
- **Two-user ownership isolation:** User B attempting `GET`, `PATCH`, or `DELETE` on User A's deadline receives `404` with zero mutations.

---

## 2. Flutter Unit Tests (`mobile/test/unit/`)

| Test File | Coverage |
|---|---|
| `deadline_model_test.dart` *(new)* | Valid JSON parsing; **nullable `slackHours`** (`null` for undated deadlines); **`effortHours` parsed safely from both PostgreSQL string `"3.0"` and JSON number `3.0`**; missing `isOverdue` defaults to `false`; malformed JSON/HTML throws typed `ApiException`. |
| `date_format_utils_test.dart` *(new)* | UTC-to-local conversion using `intl` (`en_GB` day-first: `25 Oct, 5:00 PM`); date-only label (`25 Oct · End of day`); overdue & countdown formatting. |
| `deadline_repository_test.dart` *(new)* | All 6 endpoints send `Authorization: Bearer` + `X-Client-Platform: mobile`; `400` field errors map cleanly; `401` triggers global unauthorized handler; `POST`/`PATCH`/`DELETE` are never auto-retried; `Dio` network errors surface cleanly without `connectivity_plus`. |
| `deadlines_providers_test.dart` *(new)* | Optimistic completion + 5-second Undo rollback (`PATCH { status: 'active' }`); rollback on server error; capture state machine (`idle → parsing → previewReady → saving → saved`) proving `POST /deadlines` never runs without explicit confirmation. |

---

## 3. Flutter Widget Tests (`mobile/test/widget/`)

| Test File | Coverage |
|---|---|
| `home_dashboard_test.dart` *(new)* | Hero "Do This Next" card (title, explainable `reason`, suggested `startBy`, missing-effort prompt); `OverdueAlertBanner` visibility; Complete + 5s Undo SnackBar restoration; empty, loading, and retryable `Dio` error states; **zero overflow at `393×852` and `320×568`**. |
| `smart_capture_test.dart` *(new)* | One-line input + example chip; **Parse** renders editable `ParsePreviewCard` with English warnings; editing preview updates payload; **Confirm & Save** calls `POST /deadlines`; **zero overflow at `393×852` and `320×568` with keyboard open (`bottom: 260`)**. |
| `study_planner_test.dart` *(new)* | `Upcoming` / `Overdue` / `Completed` tabs; day/week agenda grouping (`Today`, `Tomorrow`, `This Week`, `Later`, `Undated`); subject filter chips; Edit/Reschedule bottom sheet; Delete confirmation dialog; **zero overflow at `393×852` and `320×568`**. |

---

## 4. M1 Regression & Physical Device Verification
- All **57 existing M1 Flutter tests** remain green + `flutter analyze` returns `No issues found!`.
- JDK 17 `flutter build apk --debug` succeeds cleanly.
- Live physical Android phone walkthrough (`adb reverse tcp:5000 tcp:5000`): Capture → Confirm → Home Hero Rank → Complete + Undo → Planner Reschedule & Delete → Cold Restart Persistence.
