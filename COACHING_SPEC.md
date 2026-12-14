# COACHING SPECIFICATION

Shared reference for Claude (engineering) and ChatGPT (coaching).
**Ownership:** ChatGPT owns the coaching rules and defaults in §5–§6. Claude owns the data definitions in §2–§4 and how the app enforces §7–§9.
Any change is dated in §11. A number marked *default* is a starting point the coach may change. It is not a scientific constant.

Status: v1 draft, 2026-12-14. Nothing here is implemented yet.

---

## 1. Principles

1. **Observed over estimated.** Every number in a report is labelled *actual*, *planned* or *estimated*. Estimates (e.g. e1RM, race predictions) are never presented as results.
2. **No invented scores.** No composite "readiness score", injury-risk percentage or finish-time probability. Recommendations cite the specific inputs that drove them.
3. **Missing data is shown, not filled in.** A week with no recovery logs says "no recovery data", not an average.
4. **The athlete decides.** Nothing reaches the confirmed calendar without explicit approval (§8).
5. **Permitted data only.** Anything sent to, or exported for, any AI (automated or copy-pasted) passes the source filter in §9 first.

## 2. Coaching inputs

| Input | Table / field | Source(s) | Required? |
|---|---|---|---|
| Goals, priorities, deadlines | `goals`, `goal_milestones` | manual | Yes: at least one active primary goal |
| Current training block and phase | `training_blocks` | manual | Recommended |
| Planned sessions | `planned_workouts` | manual, approved proposals | Yes for planned-vs-actual |
| Completed sessions | `activities` (+ `activity_splits`, `strength_sets`) | manual, garmin*, fit_import* | Yes |
| Subjective effort, pain, fatigue per session | `activities.rpe / pain / fatigue / notes` | manual | Strongly recommended |
| Daily recovery | `recovery_logs` | manual, garmin* | Recommended |
| Availability | `profiles.weekly_availability`, `recovery_logs.available_minutes` | manual | Recommended |
| Personal records | `personal_records` (verified only) | manual | Optional |
| Athlete reflections | `check_ins` | manual | Optional |

\* Blocked from AI use until Phase 0 task 0.5 verifies Garmin's terms (see §9).

Never used for coaching: GPS routes or coordinates, email address, account identifiers, integration tokens, data from sources blocked in `data_source_policies`.

## 3. Training history windows

| Window | Used for |
|---|---|
| **Last 7 days** | Daily review: what was done, what's next, acute fatigue signals |
| **Last 28 days (4 weeks)** | Weekly review: volume trend, adherence, long-run progression |
| **Last 12 weeks** | Monthly review: block progress, PRs, consistency |
| **Same period in the previous block** | "Compared with last block" only when that data exists; otherwise omitted |
| **Full history** | Personal records and long-term trends only |

Weeks run Monday–Sunday, Asia/Singapore time. A week is reported as **incomplete** until Sunday 23:59.

Derived figures the app computes (and may show):
- Weekly totals per sport: sessions, duration (s), distance (m).
- Week-over-week change in running distance and in total training time, as a percentage. Shown as a plain number, **not** as an injury-risk indicator.
- Longest run per week, and its share of that week's running distance.
- Running pace at a given HR band, only where at least 3 comparable runs exist in the window.
- Strength: best set per exercise per week (weight × reps), with e1RM labelled *estimated*.

## 4. Recovery metrics

| Metric | Unit | Baseline (*default*) | How it's described |
|---|---|---|---|
| Sleep duration | s (shown as h:mm) | Personal 28-day median | "x h below your usual", only when ≥ 7 nights logged |
| Sleep quality | 1–5 self-rated | Personal 28-day median | Plain value |
| Resting heart rate | bpm | 7-day mean vs personal 60-day mean | "x bpm above your 60-day average", only when ≥ 21 days logged |
| HRV | ms | 7-day mean vs personal 60-day mean | "above / within / below your usual range", only when ≥ 21 days logged |
| Fatigue, soreness, life stress | 0–10 | None | Plain value + 7-day trend |
| Pain | 0–10 + location | None | Always shown when > 0 (see §7) |
| Available time | minutes | Weekly availability template | Used to size proposals |

Below the minimum logged days, the metric shows "insufficient data for a baseline" and is not used in recommendations.

## 5. Planned versus actual

Each planned workout has exactly one status:

| Status | Rule |
|---|---|
| `planned` | Date not yet passed |
| `completed` | An activity is linked to it, and duration or distance is within ±20%* of plan |
| `modified` | An activity is linked, but duration or distance differs by more than 20%*, or the sport differs |
| `missed` | Date passed, no linked activity by end of the following day |
| `skipped` | Athlete marked it skipped (deliberate, with an optional reason) |

\* *default* tolerance, configurable.

Adherence figures (per week and per 28 days):
- **Session adherence:** completed ÷ (completed + modified + missed). Skipped sessions are counted separately, not as failures.
- **Volume adherence:** actual ÷ planned running distance, and actual ÷ planned total duration.
- **Key-session adherence:** completion rate of sessions tagged `key` in `structure` (long run, quality session).
- **Intensity check (running):** where a target pace or HR is in `structure`, report whether the actual average landed inside, above or below the target. No pass/fail verdict.

## 6. Periodisation (ChatGPT owns; defaults below)

Phases a `training_block.focus` may take: `base`, `build`, `peak`, `taper`, `race`, `recovery`, `strength_focus`, `maintenance`.

*Default* guidelines the coach applies, and may override with a stated reason:
- A lighter week roughly every 3–4 weeks.
- Week-over-week running volume increases kept modest (roughly ≤ 10%) after a break or injury; larger only with a stated reason.
- Long run kept to a sensible share of weekly running volume (roughly ≤ 30–35%) except in deliberate race-specific weeks.
- At most two high-intensity running sessions per week by default.
- Strength sessions placed so that heavy lower-body work is not the day before a key run.
- Taper before a goal race; no new training stimuli in race week.

These are coaching heuristics, not the app's safety rules. §7 holds the safety rules.

## 7. Coaching safeguards (enforced by the app, not optional for any coach)

1. **No diagnosis.** Never name a medical condition or injury as the cause of a symptom.
2. **Pain stops progression.** If any session or recovery log in the last 7 days has pain ≥ 4/10*, or the same pain location is logged on 3+ days, or pain is noted as changing how the athlete moves: **no load increases** are proposed, and the report recommends professional assessment.
3. **Red flags → stop and seek care.** Chest pain, fainting or near-fainting, unusual breathlessness, or pain that is sharp, worsening or present at rest: recommend stopping training and seeking medical attention. No workout is proposed.
4. **No automatic load increase.** A successful session never by itself triggers a harder proposal.
5. **Missing data lowers confidence.** If fewer than 4 of the last 7 days have recovery data, say so and propose conservatively.
6. **Explain every recommendation.** Each proposal carries a `rationale` that names the inputs it used (enforced: `workout_proposals.rationale` cannot be empty).
7. **No calendar changes without approval** (§8).

\* *default* threshold, configurable by the athlete.

## 8. Recommendation and approval requirements

- Every suggested workout, from any coach (automated AI, ChatGPT via copy-paste, or the rules engine), is stored as a **proposal** in `workout_proposals`, never directly in `planned_workouts`.
- Proposals appear in a separate, visually distinct "Pending proposals" panel. They are **not** on the calendar and are **not** counted in adherence or volume.
- The athlete can **approve**, **edit then approve**, or **reject** each proposal individually. There is no "approve all".
- Approval goes through `approve_workout_proposal()`, which marks the proposal approved and creates the calendar entry in one step. The database rejects any AI-sourced calendar entry without an approval timestamp, and any calendar entry pointing at an unapproved proposal.
- Rejected and expired proposals are kept (with reason, if given) so the coach can see what the athlete declined.
- Proposals older than their proposed date while still pending become `expired`.

## 9. Data restrictions for anything that reaches an AI

Applies equally to: the automated prompt builder (Phase 4) **and** the Generate Coaching Report export (Phase 2) that the athlete copies into ChatGPT.

1. **Consent first.** No AI export or AI call unless `profiles.ai_processing_consent` is true. Enforced in the database for `ai_export` reports.
2. **Source filter.** Data is read only through the `ai_eligible_*` views, which include a row only if its source is allowed in `data_source_policies`. Current policy:

   | Source | AI allowed | Why |
   |---|---|---|
   | manual | ✅ | Entered by the athlete |
   | garmin | ⛔ until verified | Phase 0 task 0.5 |
   | fit_import | ⛔ until verified | Files originate from Garmin |
   | strava | ⛔ | Strava API policy §5.3 / §5.5 |

3. **Logged.** Every export and every AI report is saved in `coach_reports` with its `input_sources`. The database rejects one that lists a blocked source.
4. **Minimised.** No GPS, no location beyond what the athlete typed in notes, no email or account IDs.
5. **Visible exclusions.** The report states what was excluded and why (e.g. "12 Garmin activities excluded: AI use not yet verified").

## 10. Coaching report format (Phase 2 "Generate Coaching Report")

The report comes in two forms from the same data: **text** (readable, for pasting into a chat) and **JSON** (structured, for precise analysis). Both have a "Copy" button.

```json
{
  "report_version": "1.0",
  "generated_at": "2026-12-14T14:30:00+08:00",
  "period": { "start": "2026-11-17", "end": "2026-12-14", "window": "28d", "current_week_complete": false },
  "units": { "distance": "m", "duration": "s", "weight": "kg", "pace": "s_per_km" },
  "data_sources": {
    "included": ["manual"],
    "excluded": [{ "source": "garmin", "rows": 12, "reason": "AI use not yet verified" }]
  },
  "goals": [{ "title": "Sub-3 marathon", "priority": "primary", "target_value": 10800, "target_unit": "s", "target_date": "2027-12-05" }],
  "training_block": { "name": "Base 1", "focus": "base", "start": "2026-12-01", "end": "2027-02-28" },
  "weekly_summary": [
    { "week_start": "2026-12-08", "complete": true,
      "running": { "sessions": 5, "distance_m": 32000, "duration_s": 11400, "longest_run_m": 12000 },
      "strength": { "sessions": 2, "duration_s": 5400 },
      "swimming": { "sessions": 1, "distance_m": 1500, "duration_s": 1800 },
      "adherence": { "planned": 8, "completed": 6, "modified": 1, "missed": 1, "skipped": 0 } }
  ],
  "sessions": [
    { "date": "2026-12-13", "sport": "running", "title": "Long run", "kind": "actual",
      "distance_m": 12000, "moving_time_s": 4320, "avg_hr": 148, "rpe": 5, "pain": 0,
      "planned": { "distance_m": 12000, "duration_s": 4200 }, "status": "completed", "notes": "Felt fine" }
  ],
  "strength_progression": [
    { "exercise": "Back squat", "week_start": "2026-12-08", "best_set": { "weight_kg": 70, "reps": 5 }, "e1rm_kg_estimated": 81.7 }
  ],
  "recovery": {
    "days_logged": 18, "days_in_period": 28,
    "sleep_median_s": 23400, "resting_hr_7d_vs_60d_bpm": null, "hrv_status": "insufficient data for a baseline",
    "pain_entries": [{ "date": "2026-12-10", "pain": 2, "location": "left knee" }]
  },
  "personal_records": [{ "benchmark": "5 km", "result_value": 1230, "result_unit": "s", "achieved_on": "2026-11-01", "verified": true }],
  "athlete_notes": ["Monthly check-in: consistency improved; long runs still feel hard after 10 km"],
  "pending_proposals": [],
  "data_quality": ["No recovery data on 10 of 28 days", "Current week incomplete"],
  "safeguard_flags": []
}
```

**Reply format for proposals (so ChatGPT's suggestions can be pasted back in as pending proposals):**

```json
{ "proposals": [
  { "proposed_date": "2026-12-16", "sport": "running", "title": "Easy run",
    "planned_duration_s": 2700, "planned_distance_m": 7000,
    "structure": { "intensity": "easy", "key": false },
    "rationale": "Week 2 of base; 6 of 8 sessions completed; no pain logged in the last 7 days" }
] }
```

The app validates this JSON, then stores each item as a `pending` proposal with `proposed_by = 'chatgpt_manual'`. Nothing reaches the calendar until approved (§8).

## 11. Change log

| Date | Author | Change |
|---|---|---|
| 2026-12-14 | Claude (from ChatGPT review) | v1 draft |
