# Tasks

The working to-do list shared by Gareth, Claude and ChatGPT. Tick a box only when the "Check" line has actually passed.
Owner key: **G** = Gareth does it · **C** = Claude writes the code/instructions · **G+C** = together.

---

## Phase 0 — Before any code (≈30 min)

- [ ] **0.1 Export prototype data (G).** Open `project-sub3-v2.html` in the browser you've been using → *Export training JSON* → save `sub3-training.json` somewhere **outside** the repo. That browser is the only copy of anything you've logged.
  *Check:* the file opens and contains your activities.
- [ ] **0.2 Make the repo private (G).** GitHub → `project_sub3` → Settings → General → Danger Zone → Change visibility → Private.
  *Check:* the repo shows a "Private" badge.
- [ ] **0.3 Let Claude push (G, optional).** Install the Claude GitHub App on `project_sub3` (github.com/apps/claude). Without it, Claude hands you files and you commit them.
- [ ] **0.4 Merge the planning docs (G).** Commit `README.md`, `PROJECT_SPEC.md`, `TASKS.md`, `CHANGELOG.md`, `docs/`, `supabase/`, `prototype/`, `.gitignore`, `.env.example` to `main`.

## Phase 1 — Foundation

Definition of done: you can sign in on your phone, log a run and a strength session, see them on the week calendar, plan a workout and link the actual session to it — on a deployed URL, with your prototype data imported.

### 1A. Tools and accounts

- [ ] **1.1 Install tools (G).** Node.js LTS (nodejs.org), Git for Windows, VS Code.
  *Check:* in PowerShell, `node -v` prints v22 or newer and `git --version` prints a version.
- [ ] **1.2 Clone the repo (G).** `git clone https://github.com/gareththk1-tech/project_sub3` then open the folder in VS Code.
- [ ] **1.3 Create the Next.js app (G).** `create-next-app` refuses to run in a folder that already has README.md (tested). So scaffold next door and copy in. From the folder **above** `project_sub3`:
  ```powershell
  npx create-next-app@latest sub3-temp --ts --tailwind --eslint --app --no-src-dir --import-alias "@/*" --use-npm --disable-git
  robocopy sub3-temp project_sub3 /E /XF README.md .gitignore /XD node_modules
  cd project_sub3
  npm install
  npm run dev
  ```
  Then delete the `sub3-temp` folder yourself.
  *Check:* http://localhost:3000 shows the Next.js starter page. Commit: `chore: scaffold Next.js app`.
- [ ] **1.4 Create the Supabase project (G).** supabase.com → New project → Region **Southeast Asia (Singapore)**. Save the database password in a password manager.
- [ ] **1.5 Add environment variables (G).** Copy `.env.example` to `.env.local`, fill in the project URL and **publishable** key (Project Settings → API Keys). Do not add the secret key.
  *Check:* `git status` does **not** list `.env.local`.
- [ ] **1.6 Run the schema (G).** Supabase → SQL Editor → paste `supabase/migrations/0001_initial_schema.sql` → Run.
  *Check:* Table Editor lists 14 tables, each showing RLS enabled.
- [ ] **1.7 Verify on real Supabase (G+C).** Claude supplies a short SQL check; you paste it in the SQL Editor.
  *Check:* the same 10 results as `docs/ARCHITECTURE.md` §3.

### 1B. Sign-in and app shell

- [ ] **1.8 Supabase auth wiring (C writes, G pastes).** `@supabase/supabase-js`, `@supabase/ssr`, `lib/supabase/{client,server}.ts`, `middleware.ts`, `/login`, `/auth/callback`.
  *Check:* signed out → any page redirects to `/login`; after the email link you land on `/calendar`.
- [ ] **1.9 Close sign-ups (G).** After your own account exists: Supabase → Authentication → turn off new user sign-ups.
  *Check:* signing up with a second email fails.
- [ ] **1.10 Layout and theme (C).** Three tabs, sidebar ≥ 768px wide, bottom nav below. Prototype palette as Tailwind tokens.
  *Check:* looks right at 375px (phone) and 1280px (laptop); keyboard Tab shows a visible focus ring.

### 1C. Logging and calendar

- [ ] **1.11 Units helpers + tests (C).** `lib/units.ts`: pace, duration and distance formatting both ways.
  *Check:* `npm test` passes, including 42195 m in 3:00:00 → `4:16 /km`.
- [ ] **1.12 Manual workout logging (C).** Sport-specific forms, zod validation, Server Action insert. Strength form writes individual sets to `strength_sets`.
  *Check:* log one run and one strength session; both appear in Supabase Table Editor with metres/seconds.
- [ ] **1.13 Week calendar (C).** Week strip, day list, prev/next week, edit and delete with confirm.
  *Check:* activities appear on the right day in Singapore time, including a run logged at 11:30pm.
- [ ] **1.14 Planned workouts + planned-vs-actual (C).** Create a plan; log an activity against it; plan shows completed with planned vs actual side by side; past unlinked plans show "missed".
  *Check:* the plan row is unchanged after completion; the link lives on the activity.
- [ ] **1.15 Import prototype data (C).** One-time importer for `sub3-training.json`, converting minutes → seconds and km → metres. Marks rows `source = 'manual'`.
  *Check:* activity count matches the JSON file; spot-check three entries.
- [ ] **1.16 Export and delete (C).** Settings page: download all data as JSON; delete account (typed confirmation).
  *Check:* export contains every table; delete on a test account removes all rows.

### 1D. Ship

- [ ] **1.17 Deploy to Vercel (G+C).** Import repo, set the two env vars, deploy. Add the Vercel URL to Supabase Auth → URL Configuration → redirect URLs.
  *Check:* sign in on your phone over mobile data and log a workout.
- [ ] **1.18 Update CHANGELOG and README status table (C).**

---

## Later phases (not started — details written when Phase 1 is done)

- **Phase 2:** charts (weekly volume, long-run progression, pace at HR), personal records, goals and milestones, recovery check-ins, FIT file import.
- **Phase 3:** confirm Garmin Personal API terms (rate limits, history depth, health data coverage, AI-processing terms) **before** writing sync code; then sync, duplicate matching, status card.
- **Phase 4:** rule-based safeguards first, then AI coaching on permitted data only, with explicit consent, source filtering before prompt construction, and approve/reject for every proposed change.
- **Phase 5:** testing, mobile polish, security review of RLS, production deploy.

## Open questions

- Which Garmin data does the Personal API actually include (sleep, HRV, resting HR)? → Phase 3 gate.
- Which marathon is the December 2027 target? Singapore heat changes what "sub-3" means. → ChatGPT/coaching side.
