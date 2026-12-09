# Kheyal — Milestone M2 Implementation Plan
## Core Productivity Loop (Revised Specification — Awaiting Implementation Approval)

> **Status:** Revised Planning Specification incorporating all owner M2 decisions — Zero application code, dependencies, or migrations modified.  
> **Baseline Release:** `m1-flutter-foundation` (`a3a492b`)  
> **Source of Truth:** [`docs/PRD.md`](PRD.md), [`docs/decisions.md`](decisions.md) (`D-01`–`D-16`), [`docs/FLUTTER_DEVELOPMENT_PLAN.md`](FLUTTER_DEVELOPMENT_PLAN.md), [`docs/MOBILE_API_COMPATIBILITY.md`](MOBILE_API_COMPATIBILITY.md)

---

## 1. Locked Owner Decisions for Milestone M2

1. **Task Schema (Zero M2 Migrations):** Retain the existing PostgreSQL `deadlines` table (`title`, `subject`, `due_at`, `has_due_time`, `effort_hours`, `status`, `completed_at`). No `description` migration and no manual `priority` field; ranking strictly follows PRD §8 dynamic slack calculation.
2. **Notifications & Preferences Boundary:** Notification Centre (`16`), Profile & Settings preferences (`17`), FCM/APNs push delivery, and migrations `006`–`008` remain in **Milestone M3**.
3. **Study Planner Scope:** Deliver day/week grouped agenda views inside `13 — Study Planner` in M2. Keep the full month-grid `18 — Academic Calendar` for a later milestone (Phase B / M4).
4. **Flutter Dependencies:** Add **`intl ^0.20.3` only** for day-first (`en_GB`) local date/time formatting. **`connectivity_plus` is omitted from M2** because OS network connectivity does not guarantee backend reachability; `Dio` / `ApiException` errors remain authoritative for offline and retry banners.
5. **Parse Warning Language:** Update `parsingService.js` warnings to clear, consistent English matching the mobile UI (and update the corresponding assertions in `server/tests/intelligence.test.js`).

---

## 2. Verified Pre-Implementation Audit Findings

- **PostgreSQL `NUMERIC(4, 1)` string serialization:** `pg` returns `effort_hours` as a string (e.g. `"3.0"`). Dart `DeadlineModel.fromJson` must safely parse `effortHours` from either `num` or `String` (never assume `num`).
- **Nullable `slackHours`:** `prioritizationService.js` sets `slackHours: Infinity` for undated deadlines, which JSON serializes as `null`. Dart `RankedDeadlineModel` must type `final double? slackHours;`.
- **Undo idempotency hardening (`deadlineService.js`):** On `PATCH /deadlines/:id` with `{ status: 'active' }`, `deadlineService.js` currently calls `scheduleForDeadline(updated)` instead of `rescheduleForDeadline(updated)`. Switching to `rescheduleForDeadline(updated)` prevents duplicate pending reminders if an Undo request is retried or double-tapped.
- **Date-only & timezone parsing (`parsingService.js`):** Currently ignores the optional `timezone` parameter when computing `referenceDate` and date-only `23:59` defaults. Stage M2.1 adds safe IANA timezone handling (`Intl.DateTimeFormat`) with fallback to `req.user.timezone || 'Asia/Kolkata'`.
- **Ownership & Authorization:** Verified all `/deadlines` routes use `requireAuth` and every SQL query in `deadlineRepository.js` scopes by `user_id = $1` (returning `404` for cross-user IDs).

---

## 3. Stage-by-Stage Roadmap, Exact Files & Acceptance Criteria

### Stage M2.1 — Backend Parse/Undo Hardening & Flutter Deadline Data Layer
- **Exact files to modify/create:**
  - `server/src/validators/deadlineValidators.js` *(validate optional IANA `timezone` in `parseDeadlineSchema`)*
  - `server/src/controllers/deadlineController.js` *(fallback to `req.user.timezone` when `timezone` omitted)*
  - `server/src/services/parsingService.js` *(timezone-aware `referenceDate` + date-only `23:59` + clear English warnings)*
  - `server/src/services/deadlineService.js` *(idempotent `rescheduleForDeadline` on `status: 'active'`)*
  - `server/tests/intelligence.test.js` *(update warning assertions to English + add timezone & idempotent undo tests)*
  - `mobile/pubspec.yaml` & `mobile/pubspec.lock` *(add `intl: ^0.20.3` only)*
  - `mobile/lib/core/utils/date_format_utils.dart` *(new — UTC-to-local day-first `en_GB` formatters & countdown labels)*
  - `mobile/lib/features/deadlines/data/deadline_model.dart` *(new — `DeadlineModel`, `RankedDeadlineModel` with `double? slackHours`, `ParsedDeadlinePreview`, safe `num`/`String` `effortHours` parsing)*
  - `mobile/lib/features/deadlines/data/deadline_repository.dart` *(new — Dio client for `/deadlines/parse`, `/deadlines/next`, `/deadlines` CRUD)*
  - `mobile/lib/features/deadlines/providers/deadlines_providers.dart` *(new — Riverpod providers for ranked tasks, planner lists, optimistic complete + undo rollback, and capture state)*
  - `mobile/test/unit/deadline_model_test.dart` *(new)*
  - `mobile/test/unit/date_format_utils_test.dart` *(new)*
  - `mobile/test/unit/deadline_repository_test.dart` *(new)*
  - `mobile/test/unit/deadlines_providers_test.dart` *(new)*
- **Acceptance Criteria:**
  - `cd server; npm test` passes all existing + new timezone/undo tests (zero web regressions).
  - `cd mobile; flutter analyze` (`No issues found!`) and `flutter test` pass with nullable `slackHours`, string `effortHours`, day-first formatting, and optimistic undo rollback verified.

### Stage M2.2 — Home Dashboard (`06`) & Productivity Intelligence
- **Exact files to modify/create:**
  - `mobile/lib/features/dashboard/presentation/widgets/overdue_alert_banner.dart` *(new)*
  - `mobile/lib/features/dashboard/presentation/widgets/hero_task_card.dart` *(new — "Do This Next", explainable `reason`, suggested `startBy`, missing-effort prompt, Mark Complete)*
  - `mobile/lib/features/dashboard/presentation/widgets/deadline_list_tile.dart` *(new — shared compact row for Up Next & Planner)*
  - `mobile/lib/features/dashboard/presentation/widgets/daily_progress_header.dart` *(new)*
  - `mobile/lib/features/dashboard/presentation/home_shell_screen.dart` *(replace M1 Home tab placeholders with live `06` dashboard, pull-to-refresh, 5-second Undo SnackBar, retryable error card, and FAB for `/capture`; keep Settings marked `Upcoming — Milestone M3`)*
  - `mobile/test/widget/home_dashboard_test.dart` *(new)*
  - `mobile/test/widget/auth_screens_test.dart` *(update HomeShell assertions if needed while preserving M1 coverage)*
- **Acceptance Criteria:**
  - Live `GET /deadlines/next` renders Hero card, overdue banner, daily progress, and Up Next list.
  - Completing a task updates UI optimistically and shows a 5-second Undo SnackBar; tapping Undo restores the task and re-schedules reminders.
  - Widget tests pass at `393×852` and `320×568` with zero overflow.

### Stage M2.3 — Smart Task Capture (`07`) & Mandatory Confirmation Contract
- **Exact files to modify/create:**
  - `mobile/lib/core/router/route_paths.dart` *(add `static const String capture = '/capture';`)*
  - `mobile/lib/core/router/app_router.dart` *(register protected `/capture` route)*
  - `mobile/lib/features/deadlines/presentation/widgets/parse_preview_card.dart` *(new — editable title, subject, date/time picker, `hasDueTime` toggle, effort hours, English warnings, explicit Confirm & Save)*
  - `mobile/lib/features/deadlines/presentation/smart_capture_screen.dart` *(new — one-line input, example chips, Parse CTA, mandatory preview confirmation)*
  - `mobile/test/widget/smart_capture_test.dart` *(new)*
- **Acceptance Criteria:**
  - `POST /deadlines/parse` never writes to PostgreSQL; `POST /deadlines` is called only on explicit user confirmation.
  - Ambiguous day-first dates, date-only defaults, and undated inputs display clear English warnings.
  - Widget tests pass at `393×852` and `320×568` with keyboard open (`bottom: 260`).

### Stage M2.4 — Study Planner (`13`) & Rescheduling / CRUD
- **Exact files to modify/create:**
  - `mobile/lib/features/deadlines/presentation/widgets/deadline_edit_sheet.dart` *(new — edit/reschedule bottom sheet + delete confirmation dialog)*
  - `mobile/lib/features/deadlines/presentation/study_planner_screen.dart` *(new — Upcoming/Overdue/Completed tabs, Today/Tomorrow/This Week/Later/Undated agenda grouping, subject filter chips, edit/delete actions)*
  - `mobile/lib/features/dashboard/presentation/home_shell_screen.dart` *(wire Planner tab to `StudyPlannerScreen` and Overdue banner tap to switch to Planner Overdue filter)*
  - `mobile/test/widget/study_planner_test.dart` *(new)*
- **Acceptance Criteria:**
  - All 3 tabs, day/week agenda groups, subject filters, rescheduling (`PATCH`), and deletion (`DELETE`) work against live PostgreSQL.
  - Full backend suite, Flutter `analyze` + `test`, JDK 17 Android debug APK build, and live physical Android device walkthrough pass.

---

## 4. Dependency Graph

```text
M1 (m1-flutter-foundation)
  └── M2.1 (TZ Parse + English Warnings + Idempotent Undo + intl + Dart Models/Repo/Providers)
        ├── M2.2 (06 Home Dashboard + Hero "Do This Next" + 5s Undo)
        ├── M2.3 (07 Smart Task Capture + Editable ParsePreviewCard)
        └── M2.4 (13 Study Planner + Day/Week Agenda + Edit/Reschedule/Delete)
              └── [Next Milestone] M3 (006-008 Migrations + 16 Notification Centre + 17 Settings + FCM/APNs)
```
