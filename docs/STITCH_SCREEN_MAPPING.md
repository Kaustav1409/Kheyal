# Kheyal — Stitch Screen-to-Flutter Mapping

> **Stitch MCP Server:** `StitchMCP` (read-only extraction — zero Stitch designs modified or deleted)  
> **Stitch Project:** `Kheyal Mobile UI/UX Design` (`projects/9837260838639297335`)  
> **Saved Design System:** `assets/eb10a26ef6dc4547a0e8b86568f6c70f`  
> **Inventory:** 37 mobile screens + 2 visual assets (39 items total, all with `htmlCode` and `screenshot`)

---

## 1. Preserved Stitch Design System Tokens (Mobile — Decision D-15)

- **Color Mode:** Light (`FIDELITY`)
- **Primary / Accent:** Primary `#00426B`, Primary Container `#245A85`, Primary Fixed `#CEE5FF`, Primary Fixed Dim `#9ACBFC`
- **Secondary / Tertiary:** Secondary `#536068` (Container `#D4E2EB`, Override `#DCEAF3`), Tertiary `#274259` (Container `#3F5972`, Override `#18344B`)
- **Surfaces:** Background/Surface `#F6FAFF`, Surface Lowest `#FFFFFF`, Low `#EFF4FB`, Default `#E9EEF5`, High `#E3E9EF`, Highest `#DDE3EA`
- **Text & Outlines:** On-Surface `#161C21`, On-Surface Variant `#41474E`, Outline `#72787F`, Outline Variant `#C1C7CF`, Error `#BA1A1A` (Container `#FFDAD6`)
- **Typography:**
  - Headings (`headline-lg` 32/38, `headline-md` 28/34): **DM Serif Display**
  - UI & Body (`headline-sm` 22/28, `title-lg` 18/24, `body-lg` 16/24, `body-md` 15/22, `body-sm` 14/20, `label-lg/md/sm`, `caption` 12/16): **DM Sans**
- **Shape & Spacing:** Corner radius `8px` (`ROUND_EIGHT`), spacing `xs=4px`, `sm=8px`, `md=16px`, `lg=24px`, `xl=32px`, screen margin `20px`, gutter `16px`.

---

## 2. Duplicate Resolution & Alternate UI States

- **Duplicate Screen (`14 — Notes Workspace` — Owner Approved):**
  - **Canonical (Phase B / M4):** Copy B — ID `74810ecbe7e24949b33f1b3c9e15f464` (`780x2880`, fuller refined layout).
  - **Archived (Unused):** Copy A — ID `fc4f4e062c564e9f9dee7bc78f004e90` (`780x2168`). Kept untouched in Stitch.
- **Alternate UI States (Rendered Inline, Not Separate Routes):**
  - `03b`, `04b`, `05b`, `09b`, and `12b` represent inline loading, error, validation, warning, progress, and confirmation states inside their respective parent screens (`03`, `04`, `05`, `09`, `12`).
  - `20b — Course Detail` is a true navigation destination (`/academy/course/:id`).

---

## 3. Complete Screen-to-Route Mapping (All 39 Items)

### Phase A — Core Productivity MVP (Milestones M1–M3)
| Stitch Screen Name | Stitch ID | Dimensions | Module | Flutter Route | Reusable Components | Navigation Destination | API Requirements | Phase / Milestone |
|---|---|---|---|---|---|---|---|---|
| `01. Splash Screen (Refined)` | `ea85904283b74752a99fef37e8d39ecf` | 780x1768 | Auth / Boot | `/splash` | Brand logo, Shader bg | `/onboarding`, `/login`, `/home` | `GET /auth/me` *(existing)* | Phase A / **M1** |
| `02. Personalised Onboarding (Refined)` | `06fa88d8c8c8429892a1624cd24e693c` | 780x1768 | Onboarding | `/onboarding` | Step indicator, Option chips, Primary CTA | `/signup`, `/home` | Local flag *(M1)*; `PATCH /me/preferences` *(new, M3)* | Phase A / **M1** |
| `03. Login (Refined)` | `4b78200ff5474ada8b232f3dc613150b` | 780x1768 | Auth | `/login` | `KheyalTextField`, `KheyalButton`, Google CTA | `/home`, `/signup`, `/forgot-password` | `POST /auth/login` *(modified)*, `POST /auth/google` *(modified)* | Phase A / **M1** |
| `03b. Login — Error & Loading State (Refined)` | `9f850a83617848348381b08d927525d0` | 780x1768 | Auth State | *(Inline in `/login`)* | Error banner, Loading button spinner | Stays on `/login` | Same as `03` | Phase A / **M1** |
| `04. Sign Up (Refined)` | `f8d4877a190e46669093c4b5f75ccd06` | 780x2038 | Auth | `/signup` | Form fields, Password rules, Primary CTA | `/home`, `/login` | `POST /auth/signup` *(modified)*, `POST /auth/google` *(modified)* | Phase A / **M1** |
| `04b. Sign Up — Validation & Success State (Refined)` | `d0fcb39f5d4c42b5b4042f13db939c19` | 780x1796 | Auth State | *(Inline in `/signup`)* | Field errors, Success banner/sheet | `/home` on success | Same as `04` | Phase A / **M1** |
| `05. Password Recovery (Refined)` | `3808413193c6481fa4e51acffc21a948` | 780x1768 | Auth | `/forgot-password` | Email input, Primary CTA | `/login` | `POST /auth/forgot-password`, `POST /auth/reset-password` *(new, deferred to M3)* | Phase A / **M3** |
| `05b. Password Recovery — Confirmation & Error` | `14d7116ca47a44df85689992ac2e1d5b` | 780x1768 | Auth State | *(Inline in `/forgot-password`)* | Confirmation card, Error alert | `/login` | Same as `05` *(deferred to M3)* | Phase A / **M3** |
| `06. Home Dashboard (Refined)` | `f941abf93a364bdfade637329ec35b62` | 780x3168 | Dashboard | `/home` *(Tab 1)* | Hero "Do This Next" card, Overdue banner, Up Next list, 5s Undo SnackBar | `/capture`, `/planner`, `/notifications` | `GET /deadlines/next` *(existing; M3 buffer)*, `PATCH /deadlines/:id` *(existing)* | Phase A / **M1 (shell) & M2** |
| `07 — Smart Task Capture` | `dee19d9c005b4fe8a443bab19a1bcaf9` | 780x1828 | Deadlines | `/capture` *(Modal/FAB)* | NLP input bar, Example chips, Editable `ParsePreviewCard` | `/home` after confirm | `POST /deadlines/parse` *(existing; TZ fix M2)*, `POST /deadlines` *(existing)* | Phase A / **M2** |
| `13 — Study Planner` | `96e036c5fd5d4e0c90b32649c6ae71c5` | 780x2320 | Deadlines | `/planner` *(Tab 2)* | Segmented tabs (`Upcoming/Overdue/Completed`), Subject filter, `DeadlineCard`, Edit/Delete sheets | `/capture`, `/calendar` *(Phase B)* | `GET /deadlines`, `PATCH /deadlines/:id`, `DELETE /deadlines/:id` *(existing)* | Phase A / **M2** |
| `16 — Notification Centre` | `6ab67fedbef048c08cb8c678daf09261` | 780x2244 | Notifications | `/notifications` | Reminder tile, Status pill, Empty state | `/planner` or deadline detail | `GET /reminders` *(new)*, `PATCH /reminders/:id/open` *(new)* | Phase A / **M3** |
| `17 — Profile & Settings` | `fcce8e2364fd4429aa3e0e469170faec` | 780x3650 | Settings | `/settings` *(Tab 3)* | Profile card, Push toggle, Quiet hours picker, Buffer slider, Logout CTA | `/login` on logout | `GET/PATCH /me/preferences` *(new)*, `POST/DELETE /push/mobile-token` *(new)*, `POST /push/test` *(modified)*, `POST /auth/logout` *(existing)* | Phase A / **M3** |
| `Kheyal Logo-fotor circle.png` *(Asset)* | `13186789706754520885` | 1459x1459 | Brand Asset | `assets/images/` | App icon & Splash emblem | — | None | Phase A / **M1** |
| `Shader` *(Asset)* | `4db64db1ea4140cd9d9cee33d2d7688d` | 512x512 | Brand Asset | `assets/images/` | Ambient header/splash texture | — | None | Phase A / **M1** |

### Phase B — Academic Workspace (Milestone M4)
| Stitch Screen Name | Stitch ID | Dimensions | Module | Flutter Route | Reusable Components | Navigation Destination | API Requirements | Phase / Milestone |
|---|---|---|---|---|---|---|---|---|
| `18 — Academic Calendar (Refined)` | `e0432685cc54406eb61ee3da40e2085a` | 780x2224 | Calendar | `/calendar` | Month/week grid, Day agenda list | `/planner`, `/capture` | `GET /deadlines?from=&to=` *(extend)* | Phase B / **M4** |
| `14 — Notes Workspace` *(Canonical — Copy B)* | `74810ecbe7e24949b33f1b3c9e15f464` | 780x2880 | Notes | `/notes` | Subject folders, Rich note editor, Search | `/notes/:id`, `/materials/upload` | `CRUD /notes` *(new)* | Phase B / **M4** |
| `14 — Notes Workspace` *(Archived — Copy A)* | `fc4f4e062c564e9f9dee7bc78f004e90` | 780x2168 | Notes (Dup) | *(Archived — do not build)* | — | — | — | Archived |
| `09 — Upload Study Material` | `1aae3af61052400c973daea901f212b0` | 780x4304 | Materials | `/materials/upload` | File picker dropzone, Subject selector | `/materials/:id` | `POST /materials/upload` + Object Storage | Phase B / **M4** |
| `09b. Upload — Progress, Error & Success` | `9f71e5302b7c4b1ab869465185b5546f` | 780x1768 | Materials State | *(Inline in `/materials/upload`)* | Progress bar, Error/Success banners | `/materials/:id` | Same as `09` | Phase B / **M4** |
| `08 — Resource Reader` | `d6af58a00f0a472fa70bd753708b0ecf` | 780x2130 | Materials | `/materials/:id` | PDF/Doc reader, Highlight bar | `/notes`, `/ai` *(M5)* | `GET /materials/:id` + signed URL | Phase B / **M4** |
| `15 — Learning Analytics` | `5222964c5e34429c9bd9f0458b2d9256` | 780x2648 | Analytics | `/analytics` | Completion charts, Subject breakdowns | `/planner` | `GET /analytics/summary` *(new)* | Phase B / **M4** |
| `11 — Interactive Flashcards` | `e270ffbbedd148379c4b662f5b1213c3` | 780x1928 | Study Tools | `/flashcards` | Flip card, Confidence buttons | `/flashcards/:deckId` | `CRUD /decks`, `POST /cards/:id/review` | Phase B / **M4** |
| `12 — Self-Assessment & Exam Engine` | `28e522dad4714d23af622c909cfdbcc0` | 780x1768 | Assessments | `/assessments` | Question card, Timer bar, Option tiles | Inline results state (`12b`) | `CRUD /assessments`, `POST /attempts` | Phase B / **M4** |
| `12b. Self-Assessment — Warning & Results` | `29624fd418934c62bb1a4cd8b21b6644` | 780x1768 | Assessments State | *(Inline in `/assessments`)* | Warning dialog, Score summary card | `/assessments`, `/analytics` | Same as `12` | Phase B / **M4** |

### Phase C — AI & Collaboration Ecosystem (Milestone M5)
| Stitch Screen Name | Stitch ID | Dimensions | Module | Flutter Route | Reusable Components | Navigation Destination | API Requirements | Phase / Milestone |
|---|---|---|---|---|---|---|---|---|
| `10 — AI Study Studio` | `acc220231bc740c98c68484ef7246694` | 780x3168 | AI Studio | `/ai` | Tool launcher grid, Recent sessions | `/ai/chat`, `/ai/summary`, `/ai/podcast`, `/ai/slides` | AI Orchestrator API | Phase C / **M5** |
| `21 — AI Document Chat (Refined)` | `02bc3a5f911546cca4694e0cd0aaa7f3` | 780x2080 | AI Studio | `/ai/chat` | Chat bubbles, Citations, Prompt composer | `/materials/:id` | RAG + `pgvector` + LLM API | Phase C / **M5** |
| `22 — AI Summary & Mind Maps (Refined)` | `36a4e5bf8f6e4e00a71341d6f4eb18b9` | 780x3732 | AI Studio | `/ai/summary` | Summary cards, Mind map viewer | `/notes` | LLM Structured Output + Async Jobs | Phase C / **M5** |
| `23 — AI Podcast Player (Refined)` | `31f7688d780b4ae1b100322f2816868f` | 780x2988 | AI Studio | `/ai/podcast` | Audio scrubber, Speed control, Transcript | `/ai` | TTS Pipeline + Audio Streaming | Phase C / **M5** |
| `24 — AI Presentation Studio (Refined)` | `6d7f66ff64494f40bc8a8f54939556f1` | 780x2006 | AI Studio | `/ai/slides` | Slide carousel, Outline editor, Export | `/ai` | LLM Slide Generator + Export | Phase C / **M5** |
| `25 — Digital Whiteboard (Refined)` | `17f137190dae4092b675f36204604c47` | 780x1768 | Whiteboard | `/whiteboard` | Drawing canvas, Tool palette | `/notes` | Canvas JSON storage + Sync | Phase C / **M5** |
| `19 — Academy Center (Refined)` | `570630c9f0994de6880b4db3c1b99941` | 780x3976 | Academy | `/academy` | Course cards, Progress bar | `/academy/search`, `/academy/course/:id` | `GET /courses`, `GET /enrollments` | Phase C / **M5** |
| `20 — Academy Search & Discovery (Refined)` | `e9e0bd371d2e474db71997bfc8bbba35` | 780x2894 | Academy | `/academy/search` | Search bar, Filter chips, Result cards | `/academy/course/:id` | `GET /courses?q=&category=` | Phase C / **M5** |
| `20b — Course Detail` | `91e02798a07848619629acd1fd7ca02b` | 780x2212 | Academy | `/academy/course/:id` | Syllabus accordion, Enroll CTA | `/academy` | `GET /courses/:id`, `POST /enrollments` | Phase C / **M5** |
| `26 — Kheyal Community (Refined)` | `8484302f1e4842b68d26c9332a5a02ca` | 780x3286 | Community | `/community` | Feed post cards, Upvote/Reply bar | `/groups`, `/messages` | `CRUD /posts`, `/comments` | Phase C / **M5** |
| `27 — Groups (Refined)` | `1fddaaf421524535ac475f4e0d86fe2f` | 780x2364 | Groups | `/groups` | Group cards, Join/Create CTA | `/groups/:id` | `CRUD /groups`, RBAC | Phase C / **M5** |
| `28 — Group Workspace (Refined)` | `40effd25db72451ca98a9231f4360f16` | 780x2702 | Groups | `/groups/:id` | Shared deadlines, Files, Member avatars | `/messages`, `/meetings` | Shared Tasks/Resources API | Phase C / **M5** |
| `29 — Messages (Refined)` | `b242e97696f9407c9f09f179d5ef6d8d` | 780x1980 | Messaging | `/messages` | Thread list, Real-time composer | `/groups/:id` | WebSockets + `messages` table | Phase C / **M5** |
| `30 — Meetings & Study Sessions (Refined)` | `298cff38c2d64a1194debf76dbf490a0` | 780x2868 | Meetings | `/meetings` | Schedule list, Join Room CTA | Live video room | WebRTC / LiveKit / Daily.co | Phase C / **M5** |
