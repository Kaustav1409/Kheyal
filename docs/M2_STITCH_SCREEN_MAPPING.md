# Kheyal — Milestone M2 Stitch Screen Mapping
## Approved Stitch Screens, Deliberate Differences & Reusable Components (Planning Only)

> **Status:** Revised Planning Specification — Zero Stitch designs modified or generated.  
> **Stitch Project:** `Kheyal Mobile UI/UX Design` (`projects/9837260838639297335`)  
> **Design System:** Academic Blue (`#00426B` Primary, `#245A85` Primary Container, `#F6FAFF` Surface, `DM Serif Display` headings, `DM Sans` UI, 8px corner radius, 20px screen margin).

---

## 1. Existing Approved Stitch Screens Mapped to M2

| Stitch Screen | Stitch ID | Dimensions | Flutter Route | Stage | Existing vs New |
|---|---|---|---|---|---|
| `06. Home Dashboard (Refined)` | `f941abf93a364bdfade637329ec35b62` | 780×3168 | `/home` *(Tab 1)* | **M2.2** | **Upgrade M1 Shell** (`HomeShellScreen`) with live ranked dashboard |
| `07 — Smart Task Capture` | `dee19d9c005b4fe8a443bab19a1bcaf9` | 780×1828 | `/capture` *(FAB route)* | **M2.3** | **New Flutter screen** wired to `POST /deadlines/parse` & `POST /deadlines` |
| `13 — Study Planner` | `96e036c5fd5d4e0c90b32649c6ae71c5` | 780×2320 | `/home` *(Tab 2: Planner)* | **M2.4** | **Upgrade M1 Placeholder** with Upcoming/Overdue/Completed + Day/Week agenda |

### Deferred Screens (Preserved Untouched in Stitch)
- `16 — Notification Centre` (`6ab67fedbef048c08cb8c678daf09261`) → **M3**
- `17 — Profile & Settings` (`fcce8e2364fd4429aa3e0e469170faec`) → **M3** (Tab 3 stays explicitly marked `Upcoming — Milestone M3`)
- `18 — Academic Calendar (Refined)` (`e0432685cc54406eb61ee3da40e2085a`) → **Phase B / M4**

---

## 2. Explicit Differences Between Stitch Designs & M2 Implementation

To prevent broken/fake UI while honoring ADR `D-14` (phased rollout) and Owner Decisions #1–#3:

| Screen | Element in Stitch Canvas | Planned M2 Implementation | Reason |
|---|---|---|---|
| `06. Home Dashboard` | Personalized first-name greeting (`"Hi, <Name>"`) | Time-of-day greeting + signed-in `user.email` | `display_name` column deferred to **M3** |
| `06. Home Dashboard` | Future-phase widgets (AI Study Studio shortcuts, Notes/Flashcards quick tiles, Notification bell count) | **Omitted** in M2 | Phase B/C & M3 features must not show dead/fake buttons |
| `07 — Smart Task Capture` | Manual priority selector / free-text notes box (if shown in mockup) | **Omitted**; uses `title`, `subject`, `dueAt`, `hasDueTime`, `effortHours` | Owner Decision #1 & PRD §8 (dynamic slack ranking; zero DB migrations) |
| `13 — Study Planner` | Calendar jump button to full month grid (`18`) | **Day/Week grouped agenda** (`Today`, `Tomorrow`, `This Week`, `Later`, `Undated`) inside `13` | Owner Decision #3; full month grid deferred to Phase B / M4 |

---

## 3. Reusable Flutter Components for M2

- `HeroTaskCard` — Academic Blue focal card ("Do This Next", explainable `reason`, suggested `startBy` badge, missing-effort CTA, **Mark Complete**).
- `OverdueAlertBanner` — Error-container alert showing `overdueCount`, tapping switches to Planner's `Overdue` tab.
- `DeadlineListTile` — Shared compact row for Home Up Next and Study Planner (subject pill, `en_GB` day-first local date via `intl`, slack badge, completion checkbox).
- `DailyProgressHeader` — Active vs completed count summary strip.
- `ParsePreviewCard` — Mandatory editable confirmation card with title, subject, date/time pickers, `hasDueTime` toggle, effort hours input, English warnings banner, and explicit **Confirm & Save**.
- `DeadlineEditSheet` — Modal bottom sheet for rescheduling/editing and Delete confirmation dialog.
- *(No `OfflineBanner` via `connectivity_plus`: retryable error cards and SnackBars are driven directly by authoritative `Dio` / `ApiException` failures.)*
