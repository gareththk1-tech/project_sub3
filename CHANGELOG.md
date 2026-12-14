# Changelog

All notable changes to Project Sub-3. Newest first. Format based on [Keep a Changelog](https://keepachangelog.com/).
Only record something under **Added** once it has been built and its check in TASKS.md has passed. Proposals go under **Planned**.

## [Unreleased]

### Planned
- Phase 1: Next.js app, Supabase auth, manual logging, week calendar, planned-vs-actual, prototype import, export/delete, Vercel deploy. See TASKS.md.

## 2026-12-14 — Revision 2 after ChatGPT review (Claude)

### Added
- `COACHING_SPEC.md`: shared coaching reference (inputs, history windows, recovery baselines, planned-vs-actual rules, periodisation defaults, safeguards, approval rules, AI data restrictions, coaching report and proposal JSON formats).
- `supabase/tests/security_checks.sql`: 28 self-checking database security tests. 28/28 pass on local PostgreSQL 16, twice. **Not yet run on Supabase.**
- `docs/GARMIN_VERIFICATION.md`: Phase 0 evidence record for Garmin access and AI permissions.
- Schema: `workout_proposals` table and `approve_workout_proposal()`; `data_source_policies` table; four `ai_eligible_*` views (security_invoker); `profiles.weekly_availability`.

### Changed
- Schema revised in place (not yet applied anywhere): composite same-user foreign keys on **every** link, including activity → plan, plan → block and block → goal; `ON DELETE SET NULL (column)` for optional links.
- AI-sourced calendar entries require approval; a trigger blocks plans that reference unapproved proposals.
- Restrictive RLS policies: `ai_export` reports need consent; no report may list a blocked source.
- Garmin verification moved into Phase 0 (TASKS 0.5). Garmin and FIT-import data are blocked from AI flows until it's done.
- TASKS: new 0.1 (replace exposed Garmin key), 0.5 (Garmin verification), 1.7 now runs the test script; Phase 2 gains Generate Coaching Report (2.5) and paste-in proposals (2.6).

### Security
- A Garmin Personal API key was pasted into a chat on 2026-12-14. It must be deleted and replaced (TASKS 0.1). It was not written to any file in this repository.

## 2026-12-14 — Planning baseline (Claude)

### Added
- `PROJECT_SPEC.md` — master specification, with dated amendments.
- `TASKS.md` — Phase 0 and Phase 1 step-by-step plan with a check per step.
- `docs/ARCHITECTURE.md` — prototype review, folder structure, schema rationale, integration findings, security checklist.
- `supabase/migrations/0001_initial_schema.sql` — 14 tables, row-level security on all of them.
  Tested locally on PostgreSQL 16 with a stand-in `auth` schema (10 checks in ARCHITECTURE.md §3).
  **Not yet run on a real Supabase project.**
- `prototype/project-sub3-v2.html` — original prototype, kept as a reference only.
- `.gitignore` covering env files, build output, FIT files and training exports.
- `.env.example` with variable names only.

### Decided
- Planned workouts and actual activities are separate tables (the prototype overwrote plans on completion).
- Internal units: seconds, metres, kilograms.
- Strava data is not ingested in Phases 1–4 (Strava API policy §5.3, §5.5).
- Garmin access via the official Personal API only; the unofficial `garmin_mcp` login route is not used.
- Athlete health details stay in the database, not in repository documents.
