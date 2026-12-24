# Tasks

The working to-do list shared by Gareth, Claude and ChatGPT. Tick a box only when its **Check** has actually passed.
Owner key: **G** = Gareth does it · **C** = Claude writes the code/instructions · **G+C** = together.

How we work: one step at a time. Claude explains the step, Gareth does it and reports the Check result, then we move on.

---

## Phase 0 — Before any code

- [x] **0.1 Replace the exposed Garmin key (G).** ✅ Confirmed by Gareth 2026-12-24. The first key was pasted into a chat on 2026-12-14, so treat it as leaked. Delete it on Garmin Connect Web → Personal API Key page, create a new one, and save the new one **only** in a password manager.
  *Check:* the old key no longer appears in the key list; the new key is saved in the password manager and nowhere else.
- [ ] **0.2 Export prototype data (G).** Open `project-sub3-v2.html` in the browser you've been using → *Export training JSON* → save `sub3-training.json` **outside** the repo folder.
  *Check:* the file opens and contains your activities.
- [ ] **0.3 Make the repo private (G).** GitHub → `project_sub3` → Settings → General → Danger Zone → Change visibility → Private.
  *Check:* the repo shows a "Private" badge.
- [ ] **0.4 Get the planning docs into the repo (G).** Either install the Claude GitHub App on `project_sub3` so Claude can push branch `claude/phase-1-plan`, or unzip the planning files into your local copy and commit them.
  *Check:* `COACHING_SPEC.md` and `supabase/tests/security_checks.sql` are visible on GitHub.
- [ ] **0.5 Verify Garmin access and permissions (G+C).** Implementation stays in Phase 3; this step only answers: *can we, and are we allowed to?*
  - [ ] **0.5a Terms.** Copy the Personal API Terms and Conditions you accepted into `docs/GARMIN_VERIFICATION.md` (text only, never the key). Claude reads them for clauses on third-party sharing, AI/automated processing, storage and deletion.
  - [ ] **0.5b Endpoints.** Open the Personal API Swagger docs while signed in. Record which endpoints exist for activities, activity details, FIT files, sleep, HRV, resting HR, stress/Body Battery.
  - [ ] **0.5c Access test.** In PowerShell, exchange the key for an access token (Claude provides the command; the key is typed at a hidden prompt, never pasted into chat).
  - [ ] **0.5d History test.** One activity-list call and one sleep/HRV call for a date ~2 years ago, to learn how far back data goes.
  - [ ] **0.5e Decision.** Record the outcome in `docs/GARMIN_VERIFICATION.md` and decide whether `data_source_policies` may set `garmin` and `fit_import` to `ai_processing_allowed = true`. Until then both stay blocked.
  *Check:* `docs/GARMIN_VERIFICATION.md` answers all five questions: official access, endpoints, history depth, recovery metrics, AI processing.

## Phase 1 — Foundation

Definition of done: you can sign in on your phone, log a run and a strength session, see them on the week calendar, plan a workout and link the actual session to it — on a deployed URL, with your prototype data imported.

### 1A. Tools, project and database

- [ ] **1.1 Install tools (G).** Node.js LTS (nodejs.org), Git for Windows, VS Code.
  *Check:* in PowerShell, `node -v` prints v22 or newer and `git --version` prints a version.
- [ ] **1.2 Clone the repo (G).** `git clone https://github.com/gareththk1-tech/project_sub3` then open the folder in VS Code.
  *Check:* VS Code's file list shows `PROJECT_SPEC.md`.
- [ ] **1.3 Create the Next.js app (G).** `create-next-app` refuses to run in a folder that already has README.md (tested), so scaffold next door and copy in. From the folder **above** `project_sub3`:
  ```powershell
  npx create-next-app@latest sub3-temp --ts --tailwind --eslint --app --no-src-dir --import-alias "@/*" --use-npm --disable-git
  robocopy sub3-temp project_sub3 /E /XF README.md .gitignore /XD node_modules
  cd project_sub3
  npm install
  npm run dev
  ```
  `robocopy` reports exit code 1 when it copied files; that is success. Delete the `sub3-temp` folder afterwards.
  *Check:* http://localhost:3000 shows the Next.js starter page. Commit: `chore: scaffold Next.js app`.
- [ ] **1.4 Create the Supabase project (G).** supabase.com → New project → Region **Southeast Asia (Singapore)**. Save the database password in a password manager.
  *Check:* the project dashboard opens.
- [ ] **1.5 Add environment variables (G).** Copy `.env.example` to `.env.local`; fill in the project URL and **publishable** key (Project Settings → API Keys). No secret key, no Garmin key yet.
  *Check:* `git status` does **not** list `.env.local`.
- [ ] **1.6 Run the schema (G).** Supabase → SQL Editor → paste `supabase/migrations/0001_initial_schema.sql` → Run.
  *Check:* Table Editor lists 16 tables, each showing RLS enabled (plus 4 `ai_eligible_` views).
- [ ] **1.7 Run the security checks (G).** SQL Editor → new query → paste `supabase/tests/security_checks.sql` → Run.
  *Check:* the last row reads `28 checks | 28 passed | true`.

### 1B. Sign-in and app shell

- [ ] **1.8 Supabase auth wiring (C writes, G pastes).** `@supabase/supabase-js`, `@supabase/ssr`, `lib/supabase/{client,server}.ts`, `middleware.ts`, `/login`, `/auth/callback`.
  *Check:* signed out → any page redirects to `/login`; after the email link you land on `/calendar`.
- [ ] **1.9 Close sign-ups (G).** After your own account exists: Supabase → Authentication → turn off new user sign-ups.
  *Check:* signing up with a second email fails.
- [ ] **1.10 Layout and theme (C).** Three tabs, sidebar ≥ 768 px, bottom nav below. Prototype palette as Tailwind tokens.
  *Check:* looks right at 375 px (phone) and 1280 px (laptop); keyboard Tab shows a visible focus ring.

### 1C. Logging and calendar

- [ ] **1.11 Units helpers + tests (C).** `lib/units.ts`: pace, duration, distance both ways.
  *Check:* `npm test` passes, including 42195 m in 3:00:00 → `4:16 /km`.
- [ ] **1.12 Manual workout logging (C).** Sport-specific forms, zod validation, Server Action insert. Strength form writes individual sets.
  *Check:* log one run and one strength session; both appear in Table Editor in metres/seconds.
- [ ] **1.13 Week calendar (C).** Week strip, day list, prev/next, edit and delete with confirm.
  *Check:* a run logged at 11:30 pm appears on the correct Singapore date.
- [ ] **1.14 Planned workouts + planned-vs-actual (C).** Create a plan; log an activity against it; statuses per COACHING_SPEC §5.
  *Check:* the plan row is unchanged after completion; the link lives on the activity.
- [ ] **1.15 Import prototype data (C).** One-time importer for `sub3-training.json` (minutes → seconds, km → metres, `source = 'manual'`).
  *Check:* activity count matches the JSON; spot-check three entries.
- [ ] **1.16 Export and delete (C).** Settings: download all your data as JSON (your own full copy, not an AI export); delete account with typed confirmation.
  *Check:* export contains every table; delete on a test account removes all rows.

### 1D. Ship

- [ ] **1.17 Deploy to Vercel (G+C).** Import repo, set the two env vars, deploy, add the URL to Supabase Auth redirect URLs.
  *Check:* sign in on your phone over mobile data and log a workout.
- [ ] **1.18 Update CHANGELOG and README status (C).**

---

## Phase 2 — Progress and manual coaching loop

- [ ] **2.1** Charts: weekly volume per sport, long-run progression, pace at HR band, strength best sets (COACHING_SPEC §3).
- [ ] **2.2** Personal records (verified vs estimated), goals and milestones.
- [ ] **2.3** Daily recovery check-in form and baselines (COACHING_SPEC §4).
- [ ] **2.4** Weekly availability template in Settings.
- [ ] **2.5 Generate Coaching Report.** Text + JSON per COACHING_SPEC §10, each with a Copy button.
  - Reads **only** from `ai_eligible_*` views (provider restrictions apply to exports, not just prompts).
  - Blocked unless AI consent is on; shows a consent screen first.
  - Lists excluded sources and row counts, and data-quality gaps.
  - Saves a `coach_reports` row (`report_type = 'ai_export'`, `destination = 'chatgpt'`, `input_sources`).
  *Check:* with a Garmin row present, the report excludes it and says so; with consent off, the button refuses.
- [ ] **2.6 Paste-in proposals.** Paste ChatGPT's proposal JSON (COACHING_SPEC §10) → validated → stored as **pending** proposals in a separate panel → approve / edit+approve / reject individually.
  *Check:* a pasted proposal does not appear on the calendar or in weekly totals until approved.
- [ ] **2.7** FIT file import (`source = 'fit_import'`; AI use follows 0.5e).

## Phase 3 — Garmin sync (only after 0.5 is complete)

Garmin Personal API key in server env only (`GARMIN_PERSONAL_API_KEY`, never `NEXT_PUBLIC_`). Token exchange server-side; access tokens last 24 h. Activity + health sync, duplicate matching across manual and Garmin entries, status card, disconnect, key-expiry reminder.

## Phase 4 — Automated AI coach

Rule-based safeguards (COACHING_SPEC §7) first; then AI reviews using the same `ai_eligible_*` views and consent gate as 2.5; output only as pending proposals.

## Phase 5 — Hardening

Test suite, mobile polish, RLS review, production deploy.

## Open questions

- Garmin: history depth, recovery metrics coverage, AI-processing terms → 0.5.
- Which marathon is the December 2027 target? → ChatGPT / coaching.
