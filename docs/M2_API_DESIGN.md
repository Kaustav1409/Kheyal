# Kheyal — Milestone M2 API Design
## Verified Endpoint Contracts, Validation & Error Specification (Planning Only)

> **Status:** Verified against actual `server/src/` code — Zero backend code modified.  
> **Authentication:** All `/deadlines` routes are protected by `requireAuth` (`server/src/middleware/auth.js`), accepting `Authorization: Bearer <token>` from Flutter (`X-Client-Platform: mobile`) and `HttpOnly` `kheyal_session` cookie from Next.js (`client/`). Every SQL query enforces `user_id = req.user.id`.

---

## 1. Verified Existing Endpoints Used in M2 (`server/src/routes/deadlineRoutes.js`)

| Method & Path | Status | Verified Behavior |
|---|---|---|
| `POST /deadlines` | **Existing (As-Is)** | Validates `createDeadlineSchema`; inserts row scoped to `req.user.id`; schedules reminders; returns `201 { message, deadline, remindersScheduled }`. |
| `GET /deadlines` | **Existing (As-Is)** | Validates `deadlineQuerySchema` (`status: active\|completed\|overdue\|all`, optional `subject` ILIKE filter); returns `200 { deadlines }`. |
| `GET /deadlines/:id` | **Existing (As-Is)** | Filters `WHERE id = $1 AND user_id = $2`; returns `200 { deadline }` or `404 { error: "Deadline not found" }`. |
| `PATCH /deadlines/:id` | **Existing (1-line Undo Hardening in M2.1)** | Validates `updateDeadlineSchema`; updates fields scoped to `user_id`; cancels reminders on `completed`, reschedules on `dueAt`/`hasDueTime` change. **M2.1 fix:** use `rescheduleForDeadline` (instead of `scheduleForDeadline`) on `status: 'active'` so retried Undo calls never duplicate pending reminders. |
| `DELETE /deadlines/:id` | **Existing (As-Is)** | Cancels pending reminders; deletes `WHERE id = $1 AND user_id = $2`; returns `200 { success: true, message }` or `404`. |
| `GET /deadlines/next` | **Existing (As-Is in M2)** | Computes dynamic slack ranking on read via `prioritizationService.rankDeadlines`; returns `200 { rankedDeadlines, overdueCount }`. |
| `POST /deadlines/parse` | **Existing (TZ & English Warning Hardening in M2.1)** | Parses natural language without writing to PostgreSQL; returns `200 { preview }`. **M2.1 fix:** validate optional IANA `timezone` (fallback `req.user.timezone || 'Asia/Kolkata'`), apply timezone to `referenceDate` and date-only `23:59` calculation, and return clear English warning strings. |

---

## 2. Verified Payload Shapes & Subtle Serialization Rules

### `deadline` Object (Verified from `server/src/repositories/deadlineRepository.js`)
```json
{
  "id": "uuid",
  "user_id": "uuid",
  "title": "DBMS Lab Report",
  "subject": "DBMS",
  "dueAt": "2026-10-25T11:30:00.000Z",
  "hasDueTime": true,
  "effortHours": "3.0",
  "status": "active",
  "completedAt": null,
  "createdAt": "2026-10-20T08:00:00.000Z",
  "updatedAt": "2026-10-20T08:00:00.000Z",
  "isOverdue": false
}
```
> **Verified Serialization Quirks (Critical for Flutter `DeadlineModel`):**
> 1. **`effortHours` type:** PostgreSQL `NUMERIC(4, 1)` is returned by `node-postgres` (`pg`) as a **string** (e.g. `"3.0"`) or `null` (and as a `number` in `POST /deadlines/parse` previews). Dart `DeadlineModel.fromJson` must accept both `num` and numeric `String`.
> 2. **`user_id` key:** Returned in snake_case (`user_id`), while all timestamp/detail columns are aliased to camelCase.
> 3. **`isOverdue` presence:** Included by `GET /deadlines`, `GET /deadlines/:id`, `PATCH /deadlines/:id`, and `GET /deadlines/next`, but omitted in `POST /deadlines` `RETURNING` clause — Dart must default missing `isOverdue` to `false`.

### `GET /deadlines/next` Ranked Item Additions (`prioritizationService.js`)
Adds: `isOverdue` (`bool`), `slackHours` (`double?` — **`null` for undated deadlines** because JS `Infinity` serializes to JSON `null`), `suggestedStartBy` (`String?` ISO UTC, `null` when undated or missing effort), `isStartByApproximate` (`bool`, `true` when `hasDueTime == false`), `reason` (`String`), `hasEffort` (`bool`), `urgencyRank` (`int`, 1-based).

### `POST /deadlines/parse` Preview Object (After M2.1 English Warnings)
```json
{
  "preview": {
    "title": "ML project report",
    "subject": "ML",
    "dueAt": "2026-10-23T18:29:00.000Z",
    "hasDueTime": false,
    "effortHours": null,
    "warnings": [
      "No time specified — defaulted to end of day (11:59 PM). Reminders will be scheduled for 10:30 PM the night before and 7:00 AM the morning of."
    ]
  }
}
```
- **Undated warning (English):** `"No due date detected. Add a due date to enable reminders and slack ranking."`
- **Ambiguous numeric date warning (English):** `"Ambiguous date format detected; interpreted day-first (DD/MM)."`

---

## 3. Standard Error Responses & Authoritative Offline Handling

- `400 Bad Request`: `{ error: "Validation failed", details: [{ field, message }] }` → inline field errors.
- `401 Unauthorized`: Expired/revoked Bearer token → `AuthInterceptor` clears `FlutterSecureStorage` and redirects to `/login`.
- `404 Not Found`: Missing or non-owned deadline → non-leaking message, refresh list.
- **Network / Timeout / `5xx`:** Handled authoritatively via `Dio` `ApiException` (no `connectivity_plus` dependency in M2); preserves auth session and displays retryable error state without silent failure.

---

## 4. Out of Scope for M2 (Deferred to M3)
- `GET /reminders`, `PATCH /reminders/:id/open` (Notification Centre `16`).
- `GET /me/preferences`, `PATCH /me/preferences` (Profile & Settings `17`).
- `POST /push/mobile-token`, `DELETE /push/mobile-token`, `POST /push/test` (FCM/APNs push).
