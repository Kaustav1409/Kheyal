# Kheyal — Milestone M2 Database Design
## Verified Existing Schema — Zero Migrations Proposed for M2 (Planning Only)

> **Status:** Finalized M2 Database Plan (Owner Decision #1 & #2 Applied) — Zero migrations proposed, created, or executed for M2.  
> **Database:** PostgreSQL 18 (`server/migrations/001`–`005` already applied).

---

## 1. Existing Schema Audit (Verified from `server/migrations/`)

1. **`users` (`001_create_users.sql`)**: `id`, `email` (unique), `password_hash`, `google_id`, `timezone` (`DEFAULT 'Asia/Kolkata'`), `created_at`, `updated_at`.
2. **`sessions` (`002_create_sessions.sql`)**: `id`, `user_id` (FK → `users`), `token_hash` (SHA-256), `expires_at`, `revoked_at`, `created_at`, `last_seen_at`.
3. **`deadlines` (`003_create_deadlines.sql`)**:
   - `id UUID PRIMARY KEY DEFAULT gen_random_uuid()`
   - `user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE`
   - `title VARCHAR(255) NOT NULL`
   - `subject VARCHAR(100) NULL`
   - `due_at TIMESTAMPTZ NULL` *(UTC stored; supports explicit time, date-only 23:59, and undated tasks)*
   - `has_due_time BOOLEAN NOT NULL DEFAULT true`
   - `effort_hours NUMERIC(4, 1) NULL CHECK (effort_hours > 0)` *(returned by `pg` as numeric string or `null`)*
   - `status VARCHAR(20) NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'completed'))`
   - `completed_at TIMESTAMPTZ NULL` *(set to `NOW()` on complete; cleared to `NULL` on undo/re-activate)*
   - `created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()`
   - `updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()`
   - **Existing Indexes:** `idx_deadlines_user_status(user_id, status)`, `idx_deadlines_user_due_at(user_id, due_at)`.
4. **`reminders` (`004_create_reminders.sql`)**: Automated reminder schedule rows (`48h`, `24h`, `6h`, `night_before`, `morning_of`) with `status`, `attempts`, `send_at`, `sent_at`, and partial claim index `idx_reminders_claimable`.
5. **`push_subscriptions` (`005_create_push_subscriptions.sql`)**: Web Push subscriptions scoped to `user_id`.

---

## 2. M2 Migration Confirmation: ZERO Migrations Required

Per Owner Decisions #1 and #2:
- **No `description` column** will be added to `deadlines`.
- **No manual `priority` column** will be added (PRD §8 dynamic slack ranking is computed on read from `due_at` and `effort_hours`).
- **No `006`–`008` migrations** will be created or run in M2 (Notification Centre `opened_at`, `users` preference columns, and `device_push_tokens` remain strictly in **Milestone M3**).
- Both `client/` (Next.js) and `mobile/` (Flutter) read and write the exact same `deadlines` table with zero schema drift.

---

## 3. User Data Isolation & Authorization Verification

- Every SQL query in `server/src/repositories/deadlineRepository.js` uses **parameterized SQL** (`$1, $2, ...`) and filters by `user_id = $1` (list) or `id = $1 AND user_id = $2` (get/update/delete).
- Cross-user access returns `404 Not Found` and never leaks existence or mutates rows/reminders.
