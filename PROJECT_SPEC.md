# PROJECT SUB-3 — MASTER DEVELOPMENT SPECIFICATION

Source of truth for Gareth, Claude and ChatGPT.
Original text by Gareth. Amendments are marked **[Amended YYYY-MM-DD, author]** with the reason. Section 13 logs every amendment.

## 1. Project overview

Claude is the lead software engineer. ChatGPT is the athletic coaching partner and product architect.

We are building Project Sub-3, a personal hybrid-athlete performance management platform with automated activity synchronisation, performance analytics and proactive AI coaching.

Gareth is a beginner at programming. Implementation is guided step by step, technical decisions are explained, and code is provided complete and working.

## 2. Athlete profile

- Primary goal: sub-3-hour marathon by December 2027.
- Target marathon pace: approximately 4:16/km.
- Reported 5 km PB: 20:30.
- Reported recent marathon: 4–4.5 hours (December 2026).
- Reported weekly running volume: 20–30 km.
- Available running days: six per week.
- Long-term ambition: hybrid athleticism.
- Supported sports: running, strength training, swimming, cycling, mobility and rehabilitation.

**[Amended 2026-12-14, Claude]** Injury history removed from this document. Health details belong in the app's database (protected by row-level security), not in a Git repository. This follows the spec's own rule in §10 ("exclude … personal health data from GitHub").

The platform must support multiple future athletic goals without requiring a redesign.

## 3. Design requirements

- Premium dark-mode aesthetic: near-black background, charcoal cards, electric lime accent.
- Clean typography, minimal visual clutter.
- Responsive, mobile-first. Three primary tabs: desktop sidebar, mobile bottom navigation.
- Fast workout logging.
- Clear visual distinction between **actual** data, **planned** workouts and **estimated** metrics.
- No fabricated performance data.

## 4. Page One: Workout Calendar

Daily, weekly and monthly views.

- Create, edit, delete and reschedule planned workouts. Multiple workouts per day.
- Display completed activities; import from authorised integrations; manual logging.
- Compare planned versus actual; link imported activities to planned sessions.
- Filter by sport. Track completed, planned, missed and modified sessions.
- Weekly training summaries. Prevent duplicate activities.

Sport-specific forms:

- **Running:** distance, moving time, elapsed time, pace, heart rate, cadence, elevation, intervals, workout type, RPE.
- **Strength:** exercise, sets, reps, weight, RIR, rest, training volume.
- **Swimming:** distance, duration, stroke, pool length, pace per 100 m, intervals, SWOLF where available.
- **Cycling:** distance, duration, speed, elevation, heart rate, power, cadence.
- **Mobility and rehabilitation:** exercise, duration, reps, discomfort, notes.

All activities support subjective effort, pain, fatigue and notes.

**[Amended 2026-12-14, Claude]** Planned workouts and actual activities are stored separately and linked. Completing a plan never overwrites the plan (the prototype did, which made planned-vs-actual impossible).

## 5. Page Two: Progress Check-in

Primary and secondary goals, deadlines and milestones, personal records, weekly and monthly trends, running mileage and long-run progression, pace and heart rate trends, strength progression by exercise, swimming, cycling, mobility consistency, training adherence, monthly check-in, comparison with previous periods.

Use meaningful charts and scientifically reasonable metrics. Do not invent readiness scores, performance predictions or unsupported probabilities.

## 6. Page Three: AI Coach

**Daily review:** sleep duration and quality, resting HR, HRV relative to personal baseline, subjective fatigue, soreness, pain and injury symptoms, recent workload, life stress, available time.

**Post-workout review:** execution against plan, trends, recovery and effort, practical recommendations.

**Weekly review:** summary, excessive fatigue or inconsistency, next week's schedule balancing all sports, athlete approves / rejects / edits each proposed workout.

**Monthly review:** progress towards goals, PRs and consistency, block adjustments.

**Safeguards:**
- Never diagnose medical conditions or injuries.
- Never recommend training through significant pain.
- Do not automatically increase load after a successful workout.
- Account for missing or unreliable data.
- Explain the reasoning behind every recommendation.
- Never modify the calendar without athlete approval.

**[Amended 2026-12-14, ChatGPT review → Claude]** Coaching inputs, history windows, recovery metrics, planned-vs-actual rules, periodisation defaults, safeguards and approval rules are defined in **COACHING_SPEC.md**, the shared reference for Claude and ChatGPT. Unapproved suggestions from any coach are stored as **proposals**, separate from the confirmed calendar, and only reach it through explicit approval. The database enforces this.
- Recommend professional medical assessment where appropriate.

## 7. Garmin and Strava integration

Use official APIs only. Do not scrape Garmin Connect. Never request or store the Garmin account password.

Provide: connection status, last successful sync, manual sync, scheduled sync, error handling, duplicate detection, disconnect.

**[Amended 2026-12-14, Claude; Phase 0 move per ChatGPT review] — Garmin.** Garmin issues a Personal API key to individual users from Garmin Connect Web. Server code exchanges it for a 24-hour access token. Garmin's public pages do not list endpoints, history depth, rate limits or any position on AI processing. **Verification of access, endpoints, history, recovery metrics and permitted AI processing is Phase 0 (TASKS 0.5, recorded in docs/GARMIN_VERIFICATION.md). Sync implementation stays in Phase 3.** Until verification permits it, Garmin and FIT-import data are blocked from every AI flow by `data_source_policies`.

**[Amended 2026-12-14, Claude] — Strava decision.** The Strava API policy forbids using Strava data, "in any form (including original, derivative, aggregated …)", with AI applications, including "ingestion into a context window" (§5.3), and forbids storing Strava data or anything derived from it in a persistent index (§5.5). The only exception is the official Strava MCP for subscribers' personal use (§3.5). **Decision: Strava data is not ingested into this app in Phases 1–4.** Garmin is the activity source. Revisit only with a written reading of the policy.

Preserve data provenance on every row. Provide manual entry and device-file (FIT) import as alternatives.

## 8. Technical architecture

Next.js · TypeScript · Tailwind CSS · Supabase PostgreSQL + Auth · Recharts · Vercel · GitHub · server-side AI integration · scheduled backend jobs.

The HTML prototype (`prototype/`) is a design and functionality reference. Keep the architecture modular. Details: `docs/ARCHITECTURE.md`.

## 9. Database requirements

Tables: profiles, data source policies, goals, goal milestones, training blocks, workout proposals, planned workouts, activities, activity splits, strength sets, recovery logs, personal records, check-ins, coach reports, integration connections, integration secrets. Plus four `ai_eligible_*` views.

**[Amended 2026-12-14, ChatGPT review → Claude]** Every link between user-owned tables enforces same-user ownership with composite foreign keys (activity → plan, plan → block, block → goal, and all others). Covered by `supabase/tests/security_checks.sql`.

Unique identifiers, timestamps, user ownership and source metadata on every table. Durations in seconds, distances in metres, weights in kilograms internally; user-friendly units on screen. Default timezone Asia/Singapore.

Schema: `supabase/migrations/0001_initial_schema.sql`.

## 10. Security and privacy

- Authentication before any personal data. Row-level security on every table.
- No API secrets or service-role credentials in frontend code. Tokens stored server-side only.
- Environment variables for configuration. No secrets or personal health data in GitHub.
- Data export and deletion.
- Explicit consent before external AI processing; minimise what is sent; no GPS routes or unnecessary location data in AI requests.
- Enforce data-source restrictions **before** constructing AI prompts **and before generating any report or export intended for an AI**, including reports the athlete copies into ChatGPT by hand. Both read only from the `ai_eligible_*` views; the database rejects an AI export without consent or listing a blocked source. **[Amended 2026-12-14, ChatGPT review → Claude]**
- A user's own full data export (Settings → download my data) is not an AI flow and contains everything.
- Validate all input. Handle API failures gracefully.

**[Amended 2026-12-14, Claude]** The repository must be private. Public sign-ups are disabled once the athlete's account exists (single-user app).

## 11. Implementation phases

0. Pre-work: protect credentials, export prototype data, private repo, **Garmin access and permission verification**.
1. Foundation: Next.js app, three-page navigation, responsive design, auth, database, manual logging, calendar.
2. Progress and manual coaching: charts, PRs and goals, recovery check-ins, **Generate Coaching Report** (copyable text + JSON for ChatGPT, permitted data only), paste-in proposals with approval, FIT file import.
3. Garmin: secure sync, recovery data, duplicate detection, sync status (only after Phase 0 verification).
4. Coach: rule-based safeguards, AI coaching on permitted data, daily and weekly reviews, approval flow.
5. Hardening: testing, mobile usability, security and permission tests, production deploy.

Step-by-step tasks: `TASKS.md`.

## 12. Development workflow

- Do not implement everything at once. One step, one check, one commit.
- README.md, PROJECT_SPEC.md, COACHING_SPEC.md, CHANGELOG.md and TASKS.md are the shared memory between Claude and ChatGPT.
- Gareth is a beginner on Windows: one step at a time, each explained, each confirmed working before the next.
- Credentials (API keys, passwords, tokens) are never pasted into chats, issues or commits.
- Do not claim an integration or feature works until it has been implemented and tested.
- Priority: reliable, secure, genuinely useful — not visually impressive and non-functional.

## 13. Amendment log

| Date | Author | Section | Change |
|---|---|---|---|
| 2026-12-14 | Claude | §2 | Injury history moved out of the repo |
| 2026-12-14 | Claude | §4 | Planned and actual stored separately |
| 2026-12-14 | Claude | §7 | Garmin Personal API findings; Strava not ingested |
| 2026-12-14 | Claude | §9 | Added goal milestones, check-ins, integration secrets tables |
| 2026-12-14 | Claude | §10 | Private repo; sign-ups closed |
| 2026-12-14 | ChatGPT → Claude | §9 | Same-user ownership on every link + security tests |
| 2026-12-14 | ChatGPT → Claude | §6 | COACHING_SPEC.md created; proposals separate from calendar until approved |
| 2026-12-14 | ChatGPT → Claude | §7, §11 | Garmin verification moved to Phase 0; implementation stays Phase 3 |
| 2026-12-14 | ChatGPT → Claude | §11 | Generate Coaching Report added to Phase 2 |
| 2026-12-14 | ChatGPT → Claude | §10 | Provider restrictions apply to AI-bound exports, not only prompts |
