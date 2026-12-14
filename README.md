# Project Sub-3

A personal hybrid-athlete training platform: plan workouts, log what actually happened, track progress, and (later) get coaching that never touches data it isn't allowed to.

Primary goal it supports: a sub-3-hour marathon by December 2027.

## Status

Honest status. Nothing below is "done" until its check in [TASKS.md](TASKS.md) has passed.

| Area | Status |
|---|---|
| Specification, plan, schema | ✅ Written (2026-12-14) |
| Database schema | 🧪 28/28 security checks pass on local Postgres · ⬜ not yet on Supabase |
| Garmin access verification | ⬜ Phase 0 (TASKS 0.5) |
| Next.js app | ⬜ Not started |
| Sign-in | ⬜ Not started |
| Manual workout logging + calendar | ⬜ Not started |
| Progress charts | ⬜ Phase 2 |
| Garmin sync | ⬜ Phase 3, after verification |
| Coaching report for ChatGPT | ⬜ Phase 2 |
| Strava | ⛔ Not ingested — Strava API policy restricts AI use (see PROJECT_SPEC §7) |
| AI coach | ⬜ Phase 4 |

The original single-file prototype is in [`prototype/`](prototype/). It stores data only in your browser and is kept as a design reference.

## Stack

Next.js (App Router) · TypeScript · Tailwind CSS · Supabase (Postgres + Auth, row-level security) · Recharts · Vercel · GitHub.

## Documents

| File | Purpose | Who updates it |
|---|---|---|
| [PROJECT_SPEC.md](PROJECT_SPEC.md) | What we're building and why. Source of truth. | Gareth; amendments dated and signed |
| [COACHING_SPEC.md](COACHING_SPEC.md) | Coaching inputs, rules, safeguards, report format | ChatGPT (rules) + Claude (data) |
| [TASKS.md](TASKS.md) | Step-by-step work list with a check per step | Whoever finishes a step |
| [CHANGELOG.md](CHANGELOG.md) | What changed, when | Whoever ships the change |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | Folder structure, schema rationale, integration findings | Claude |
| [supabase/migrations/](supabase/migrations/) | Database schema, numbered | Claude |

Claude and ChatGPT both work from these files. If a conversation decides something, it isn't decided until it's written here.

## Running locally

Not runnable yet — the app hasn't been scaffolded. Follow [TASKS.md](TASKS.md) Phase 0 and Phase 1 in order.

## Security rules

- Never commit `.env.local`, FIT files, or training exports (`.gitignore` blocks them; don't override it).
- Never paste an API key, password or token into a chat (with Claude, ChatGPT or anyone). If it happens, delete and replace the key.
- The Supabase **secret** key never goes in frontend code or in Phase 1 at all.
- Personal health details live in the database, not in this repository.
- This repo should be **private**.
