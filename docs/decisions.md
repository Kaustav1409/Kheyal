# Kheyal — Architecture Decision Log

Source of truth: `docs/PRD.md` (v1.0, 18 Oct 2026).  
Recording requirement: AGENTS.md (master prompt, CORE RULES §9) and PRD §10 (maintainability).  
Format: one row per decision; status is **Open**, **Decided**, or **Deferred**.

---

## Open decisions (PRD §20)

| ID | Decision | Options / Notes | Status | Decided by |
|----|----------|-----------------|--------|------------|
| D-01 | Working name — domain, social handle, and trademark check | "Kheyal" is the current working name. No check done yet. | Open | — |
| D-04 | Default start-by buffer | How many hours/minutes to subtract from (due − effort) for suggested start-by time. Default 2h proposed in PRD. | Open | — |
| D-05 | Quiet-hours rule for push reminders | Whether reminders scheduled to fire between 23:00–07:00 are held or shifted earlier. Default 23:00 to 07:00. | Open | — |
| D-12 | Old Resend keys rotated + old repo archived | Rotation and archiving confirmation. | Open | — |
| D-13 | Repository visibility | The GitHub repo is currently **public**. Must remain free of any real credentials or secret values. | Open | — |

> **Historical Preservation Note (2026-12-09):** Rows `D-01`–`D-13` above and below are preserved verbatim for historical auditability. The quiet-hours rule (`D-05`) is now formally resolved as **HOLD UNTIL 07:00 AM** under `D-14` and [`docs/PRD.md`](PRD.md) Addendum v1.1.

---

## Decided

| ID | Decision | Date | Rationale / Specification | Decided by |
|----|----------|------|---------------------------|------------|
| D-02 | Local PostgreSQL setup | 2026-11-04 | PostgreSQL 18.6 installed at `C:\Program Files\PostgreSQL\18\bin\psql.exe`. Local database `kheyal_dev` with dedicated least-privilege role `kheyal_app` will be used for development. | Project Owner (Clean-slate directive) |
| D-03 | Auth storage, expiry, and CSRF mitigation | 2026-11-04 | Database-backed sessions. Cryptographically secure random session tokens. Stored only as cryptographic hashes in the PostgreSQL `sessions` table. Sent to browser via HttpOnly, SameSite, Secure persistent cookies with 7-day sliding expiry renewed on activity. Explicit revocation on logout. No raw tokens in database; no tokens in localStorage. Same-origin rewrite proxy (`/api/:path*`) configured in `next.config.js`. | Project Owner (Clean-slate directive §5A) |
| D-06 | CSS approach | 2026-11-04 | CSS Modules + CSS Custom Properties (CSS variables). Notebook color palette: Ink (`#27272A`), Paper (`#F8F5EF`), Lavender (`#8B80A8`), Peach (`#E7A18F`). No external CSS frameworks. | Project Owner (PRD-recommended) |
| D-07 | Test runner | 2026-11-04 | Vitest with `--globals` and Supertest for fast, native ESM/CommonJS backend testing. 57 passing tests across 5 test suites. | Project Owner |
| D-08 | Backend language | 2026-11-04 | Node.js + Express using CommonJS JavaScript initially. | Project Owner (Clean-slate directive §3) |
| D-09 | Next.js router style | 2026-11-04 | Next.js App Router with TypeScript and React 18 in `client/src/app/`. | Project Owner |
| D-10 | Backend and database hosting | 2026-11-05 | Frontend: Vercel with Next.js App Router. Backend: Persistent Node.js hosting (Render / Railway / VPS) so `node-cron` reminder scheduler runs 24/7 without sleeping. Database: Managed PostgreSQL (Neon / Supabase) with SSL support. Same-origin rewrite proxy on Vercel routes `/api/:path*` to the persistent backend, preserving HttpOnly session cookies. | Project Owner (Milestone 9) |
| D-11 | Brand tagline and tone | 2026-11-04 | Tagline: **"Socho. Plan karo. Kar dikhao."** Supporting line: **"Notes, tasks aur deadlines — sab ek jagah."** Tone: natural, student-friendly, non-guilt-inducing Hinglish. | Project Owner (Clean-slate directive §1) |
| D-14 | Flutter + Dart mobile application (`mobile/`) coexisting with Next.js web (`client/`) | 2026-12-09 | Authorizes a new Flutter + Dart mobile app in `mobile/` targeting Android and iOS (Material 3, GoRouter, Riverpod, Dio, Flutter Secure Storage, FCM/APNs) sharing the existing Express API (`server/`) and PostgreSQL 18 database. Existing `client/` (Next.js 14) remains untouched. Adopts Android-first development and testing on Windows while preserving Android/iOS-compatible architecture (iOS device testing & APNs via macOS/CI later). Preferences stored as additive columns directly on `users` (`display_name`, `start_by_buffer_hours`, `quiet_hours_start`, `quiet_hours_end`, `onboarding_completed`, preserving `timezone`). Quiet hours rule adopts **HOLD UNTIL 07:00 AM** (do not shift reminders earlier). M1 registration uses Email + Password only (`display_name` deferred to M3). Live mobile Google Sign-In (`google_sign_in`) is deferred until Android/Web OAuth credentials are ready (UI placeholder in M1). Password recovery & email provider selection deferred to M3 (never expose or reuse old Resend keys). | Project Owner (Mobile Architecture Approval) |
| D-15 | Separate web and mobile design systems | 2026-12-09 | Mobile (`mobile/`) preserves the Stitch Academic Blue design system (`#245A85` primary, `#00426B` deep blue, `#F6FAFF` background, `DM Serif Display` headings, `DM Sans` UI, 8px radius). Web (`client/`) preserves the Notebook Palette (`#27272A` Ink, `#F8F5EF` Paper, `#8B80A8` Lavender, `#E7A18F` Peach). Both retain unified Kheyal brand identity. | Project Owner (Mobile Architecture Approval) |
| D-16 | Phased mobile product expansion (Phase A → B → C) | 2026-12-09 | Preserves all 37 Stitch screens and 2 assets (`projects/9837260838639297335`) without deleting or redesigning future screens. Execution proceeds strictly by phase: Phase A (Core Productivity MVP: M1–M3), Phase B (Academic Workspace: M4), Phase C (AI & Collaboration Ecosystem: M5). Canonical Phase B `14 — Notes Workspace` design is Copy B (`74810ecbe7e24949b33f1b3c9e15f464`); Copy A (`fc4f4e062c564e9f9dee7bc78f004e90`) is kept archived without modifying Stitch. | Project Owner (Mobile Architecture Approval) |

---

## How to add an entry

1. Add a row to the table above with the next `D-NN` ID.
2. Set status to **Open**.
3. When decided: move the row to **Decided**, fill in the date, rationale, and who decided.
4. Commit with `docs: record decision D-NN …`.
