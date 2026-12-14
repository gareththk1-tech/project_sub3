# Changelog

All notable changes to Project Sub-3. Newest first. Format based on [Keep a Changelog](https://keepachangelog.com/).
Only record something under **Added** once it has been built and its check in TASKS.md has passed. Proposals go under **Planned**.

## [Unreleased]

### Planned
- Phase 1: Next.js app, Supabase auth, manual logging, week calendar, planned-vs-actual, prototype import, export/delete, Vercel deploy. See TASKS.md.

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
