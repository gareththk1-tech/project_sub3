-- Project Sub-3 — initial schema (revision 2, 2026-12-14)
--
-- Not yet applied to any database, so this file is revised in place rather than via 0002.
-- Once it has been run on Supabase, every later change goes in a NEW numbered file.
--
-- Conventions
--   * Every row belongs to one user (user_id -> auth.users) and is protected by row-level security.
--   * Every link between two user-owned tables is a COMPOSITE foreign key (id, user_id), so a row can
--     only ever point at another row owned by the same user — even if someone guesses a UUID.
--   * Durations in SECONDS, distances in METRES, weights in KILOGRAMS. Convert for display only.
--   * `source` records provenance. `data_source_policies` decides which sources may reach an AI.
--   * Sports and statuses are text + CHECK constraints (not enums) so new values are one-line migrations.
--   * Default timezone Asia/Singapore. `local_date` columns are dates as the athlete experienced them.
--   * Requires PostgreSQL 15+ (ON DELETE SET NULL (column) and security_invoker views). Supabase qualifies.

create extension if not exists pgcrypto;

-- ===========================================================================
-- Shared helpers
-- ===========================================================================

create or replace function public.set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

-- ===========================================================================
-- Data-source policy: which sources may be sent to ANY AI (automated or copy-pasted)
-- ===========================================================================

create table public.data_source_policies (
  source                 text primary key,
  ai_processing_allowed  boolean not null,
  verified_on            date,
  reason                 text not null
);

-- Garmin and FIT imports stay BLOCKED until Phase 0 task 0.5 confirms Garmin's terms allow it.
-- Changing a row here is a deliberate decision: record it in PROJECT_SPEC §13.
insert into public.data_source_policies (source, ai_processing_allowed, verified_on, reason) values
  ('manual',     true,  '2026-12-14', 'Entered by the athlete; the athlete consents per profile setting'),
  ('garmin',     false, null,         'Pending Phase 0 verification of Garmin Personal API terms'),
  ('fit_import', false, null,         'Device files originate from Garmin; same verification as garmin'),
  ('strava',     false, '2026-12-14', 'Strava API policy §5.3 forbids AI use of Strava data in any form');

-- ===========================================================================
-- Profiles (one per auth user, created automatically on sign-up)
-- ===========================================================================

create table public.profiles (
  id                    uuid primary key references auth.users (id) on delete cascade,
  display_name          text,
  timezone              text not null default 'Asia/Singapore',
  -- Typical availability, e.g. {"mon":60,"tue":45,...} in minutes. Used to size proposals (COACHING_SPEC §2).
  weekly_availability   jsonb not null default '{}'::jsonb,
  -- Explicit consent before any data is sent to, or exported for, an external AI (spec §10).
  ai_processing_consent boolean not null default false,
  ai_consent_updated_at timestamptz,
  created_at            timestamptz not null default now(),
  updated_at            timestamptz not null default now()
);

create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id) values (new.id);
  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- ===========================================================================
-- Goals, milestones, training blocks
-- ===========================================================================

create table public.goals (
  id           uuid primary key default gen_random_uuid(),
  user_id      uuid not null references auth.users (id) on delete cascade,
  title        text not null check (char_length(title) between 1 and 200),
  sport        text check (sport in ('running','strength','swimming','cycling','mobility','other')),
  priority     text not null default 'secondary' check (priority in ('primary','secondary')),
  -- e.g. 10800 + 's' for a sub-3 marathon, 100 + 'kg' for a bench press.
  target_value numeric check (target_value >= 0),
  target_unit  text check (target_unit in ('s','m','kg','reps','other')),
  target_date  date,
  status       text not null default 'active' check (status in ('active','achieved','abandoned','paused')),
  notes        text,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  unique (id, user_id)
);

create table public.goal_milestones (
  id           uuid primary key default gen_random_uuid(),
  user_id      uuid not null references auth.users (id) on delete cascade,
  goal_id      uuid not null,
  title        text not null,
  due_date     date,
  achieved_on  date,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  foreign key (goal_id, user_id) references public.goals (id, user_id) on delete cascade
);

create table public.training_blocks (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null references auth.users (id) on delete cascade,
  goal_id     uuid,
  name        text not null,
  focus       text,
  start_date  date not null,
  end_date    date not null,
  notes       text,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  check (end_date >= start_date),
  unique (id, user_id),
  -- Deleting the goal unlinks the block but keeps it.
  foreign key (goal_id, user_id) references public.goals (id, user_id) on delete set null (goal_id)
);

-- ===========================================================================
-- AI / coach workout proposals — kept OUT of the calendar until approved
--
-- A proposal is never a planned workout. Approving one (approve_workout_proposal below)
-- creates a separate planned_workouts row and records the link both ways.
-- ===========================================================================

create table public.workout_proposals (
  id                  uuid primary key default gen_random_uuid(),
  user_id             uuid not null references auth.users (id) on delete cascade,
  proposed_date       date not null,
  sport               text not null check (sport in ('running','strength','swimming','cycling','mobility','other')),
  title               text not null check (char_length(title) between 1 and 200),
  description         text,
  planned_duration_s  integer check (planned_duration_s >= 0),
  planned_distance_m  numeric check (planned_distance_m >= 0),
  structure           jsonb,
  -- Safeguard: every proposal must explain its reasoning (spec §6, COACHING_SPEC §7).
  rationale           text not null check (char_length(rationale) > 0),
  proposed_by         text not null check (proposed_by in ('ai_coach','chatgpt_manual','rules_engine')),
  status              text not null default 'pending'
                        check (status in ('pending','approved','approved_with_edits','rejected','expired')),
  decided_at          timestamptz,
  created_at          timestamptz not null default now(),
  updated_at          timestamptz not null default now(),
  unique (id, user_id),
  -- Pending <=> no decision time.
  check ((status = 'pending' or status = 'expired') = (decided_at is null))
);

-- ===========================================================================
-- Planned workouts (confirmed calendar) vs actual activities
-- ===========================================================================

create table public.planned_workouts (
  id                  uuid primary key default gen_random_uuid(),
  user_id             uuid not null references auth.users (id) on delete cascade,
  training_block_id   uuid,
  proposal_id         uuid,
  scheduled_date      date not null,
  sport               text not null check (sport in ('running','strength','swimming','cycling','mobility','other')),
  title               text not null check (char_length(title) between 1 and 200),
  description         text,
  planned_duration_s  integer check (planned_duration_s >= 0),
  planned_distance_m  numeric check (planned_distance_m >= 0),
  -- e.g. {"warmup_m":2000,"reps":[{"distance_m":800,"pace_s_per_km":175}]}
  structure           jsonb,
  status              text not null default 'planned'
                        check (status in ('planned','completed','missed','modified','skipped')),
  source              text not null default 'manual' check (source in ('manual','ai_proposed','template')),
  approved_at         timestamptz,
  created_at          timestamptz not null default now(),
  updated_at          timestamptz not null default now(),
  unique (id, user_id),
  -- An AI-sourced workout can only exist on the calendar once the athlete has approved it.
  check (source <> 'ai_proposed' or approved_at is not null),
  foreign key (training_block_id, user_id)
    references public.training_blocks (id, user_id) on delete set null (training_block_id),
  foreign key (proposal_id, user_id)
    references public.workout_proposals (id, user_id) on delete set null (proposal_id)
);

-- Belt and braces: a planned workout may only reference a proposal that has been approved.
create or replace function public.require_approved_proposal()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.proposal_id is not null and not exists (
    select 1 from public.workout_proposals p
    where p.id = new.proposal_id
      and p.status in ('approved','approved_with_edits')
  ) then
    raise exception 'Proposal % has not been approved', new.proposal_id
      using errcode = 'check_violation';
  end if;
  return new;
end;
$$;

create trigger planned_workouts_require_approved_proposal
  before insert or update of proposal_id on public.planned_workouts
  for each row execute function public.require_approved_proposal();

-- The one supported way to approve a proposal: marks it approved and creates the calendar entry
-- in a single transaction. Runs with the CALLER's permissions, so row-level security still applies.
-- p_edits may override title, description, proposed_date, planned_duration_s, planned_distance_m, structure.
create or replace function public.approve_workout_proposal(p_proposal_id uuid, p_edits jsonb default null)
returns uuid
language plpgsql
security invoker
set search_path = ''
as $$
declare
  prop public.workout_proposals;
  new_id uuid;
begin
  select * into prop from public.workout_proposals
   where id = p_proposal_id and status = 'pending'
   for update;
  if not found then
    raise exception 'No pending proposal % for this user', p_proposal_id using errcode = 'no_data_found';
  end if;

  update public.workout_proposals
     set status = case when p_edits is null then 'approved' else 'approved_with_edits' end,
         decided_at = now()
   where id = prop.id;

  insert into public.planned_workouts (
    user_id, proposal_id, scheduled_date, sport, title, description,
    planned_duration_s, planned_distance_m, structure, source, approved_at
  ) values (
    prop.user_id,
    prop.id,
    coalesce((p_edits ->> 'proposed_date')::date, prop.proposed_date),
    prop.sport,
    coalesce(p_edits ->> 'title', prop.title),
    coalesce(p_edits ->> 'description', prop.description),
    coalesce((p_edits ->> 'planned_duration_s')::integer, prop.planned_duration_s),
    coalesce((p_edits ->> 'planned_distance_m')::numeric, prop.planned_distance_m),
    coalesce(p_edits -> 'structure', prop.structure),
    'ai_proposed',
    now()
  ) returning id into new_id;

  return new_id;
end;
$$;

create table public.activities (
  id                  uuid primary key default gen_random_uuid(),
  user_id             uuid not null references auth.users (id) on delete cascade,
  planned_workout_id  uuid,
  sport               text not null check (sport in ('running','strength','swimming','cycling','mobility','other')),
  title               text not null check (char_length(title) between 1 and 200),
  start_time          timestamptz,
  local_date          date not null,
  moving_time_s       integer check (moving_time_s >= 0),
  elapsed_time_s      integer check (elapsed_time_s >= 0),
  distance_m          numeric check (distance_m >= 0),
  avg_hr              smallint check (avg_hr between 20 and 250),
  max_hr              smallint check (max_hr between 20 and 250),
  avg_cadence         smallint check (avg_cadence >= 0),
  elevation_gain_m    numeric check (elevation_gain_m >= 0),
  avg_power_w         smallint check (avg_power_w >= 0),
  -- Sport-specific extras: stroke, pool_length_m, swolf, workout_type ... NEVER GPS tracks.
  sport_details       jsonb not null default '{}'::jsonb,
  rpe                 smallint check (rpe between 1 and 10),
  pain                smallint check (pain between 0 and 10),
  fatigue             smallint check (fatigue between 0 and 10),
  notes               text,
  source              text not null default 'manual' check (source in ('manual','garmin','fit_import','strava')),
  external_id         text,
  created_at          timestamptz not null default now(),
  updated_at          timestamptz not null default now(),
  unique (id, user_id),
  -- Deleting the plan unlinks the activity but keeps it.
  foreign key (planned_workout_id, user_id)
    references public.planned_workouts (id, user_id) on delete set null (planned_workout_id)
);

-- Same provider + same provider ID = same activity. Manual entries have no external_id.
create unique index activities_no_duplicate_imports
  on public.activities (user_id, source, external_id)
  where external_id is not null;

create table public.activity_splits (
  id           uuid primary key default gen_random_uuid(),
  user_id      uuid not null references auth.users (id) on delete cascade,
  activity_id  uuid not null,
  split_index  smallint not null check (split_index >= 0),
  split_type   text not null default 'lap' check (split_type in ('lap','interval','km','length')),
  distance_m   numeric check (distance_m >= 0),
  duration_s   integer check (duration_s >= 0),
  avg_hr       smallint check (avg_hr between 20 and 250),
  is_rest      boolean not null default false,
  created_at   timestamptz not null default now(),
  unique (activity_id, split_index),
  foreign key (activity_id, user_id) references public.activities (id, user_id) on delete cascade
);

create table public.strength_sets (
  id             uuid primary key default gen_random_uuid(),
  user_id        uuid not null references auth.users (id) on delete cascade,
  activity_id    uuid not null,
  exercise_name  text not null check (char_length(exercise_name) between 1 and 100),
  set_index      smallint not null check (set_index >= 0),
  reps           smallint check (reps >= 0),
  weight_kg      numeric check (weight_kg >= 0),
  rir            smallint check (rir between 0 and 10),
  rest_s         integer check (rest_s >= 0),
  is_warmup      boolean not null default false,
  created_at     timestamptz not null default now(),
  foreign key (activity_id, user_id) references public.activities (id, user_id) on delete cascade
);

-- ===========================================================================
-- Recovery, records, check-ins
-- ===========================================================================

create table public.recovery_logs (
  id                  uuid primary key default gen_random_uuid(),
  user_id             uuid not null references auth.users (id) on delete cascade,
  log_date            date not null,
  sleep_duration_s    integer check (sleep_duration_s between 0 and 86400),
  sleep_quality       smallint check (sleep_quality between 1 and 5),
  resting_hr          smallint check (resting_hr between 20 and 150),
  hrv_ms              numeric check (hrv_ms > 0),
  fatigue             smallint check (fatigue between 0 and 10),
  soreness            smallint check (soreness between 0 and 10),
  pain                smallint check (pain between 0 and 10),
  pain_location       text,
  life_stress         smallint check (life_stress between 0 and 10),
  available_minutes   smallint check (available_minutes >= 0),
  notes               text,
  source              text not null default 'manual' check (source in ('manual','garmin')),
  created_at          timestamptz not null default now(),
  updated_at          timestamptz not null default now(),
  unique (user_id, log_date, source)
);

create table public.personal_records (
  id            uuid primary key default gen_random_uuid(),
  user_id       uuid not null references auth.users (id) on delete cascade,
  benchmark     text not null check (char_length(benchmark) between 1 and 100),
  sport         text check (sport in ('running','strength','swimming','cycling','mobility','other')),
  result_value  numeric not null check (result_value >= 0),
  result_unit   text not null check (result_unit in ('s','m','kg','reps','other')),
  achieved_on   date not null,
  -- False for estimates (e.g. e1RM from a rep set). Estimates are never shown as records.
  is_verified   boolean not null default true,
  activity_id   uuid,
  notes         text,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  foreign key (activity_id, user_id)
    references public.activities (id, user_id) on delete set null (activity_id)
);

create table public.check_ins (
  id            uuid primary key default gen_random_uuid(),
  user_id       uuid not null references auth.users (id) on delete cascade,
  period_start  date not null,
  period_end    date not null,
  went_well     text,
  needs_work    text,
  notes         text,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  check (period_end >= period_start)
);

-- ===========================================================================
-- Coach reports and AI exports
--
-- Every report generated by an AI, and every report EXPORTED for an AI (e.g. copied into ChatGPT),
-- is logged here with the sources it used. Two restrictive policies below enforce, in the database:
--   1. ai_export rows require the athlete's AI consent;
--   2. no report may list a source that data_source_policies blocks.
-- ===========================================================================

create table public.coach_reports (
  id             uuid primary key default gen_random_uuid(),
  user_id        uuid not null references auth.users (id) on delete cascade,
  report_type    text not null check (report_type in ('daily','post_workout','weekly','monthly','ai_export')),
  period_start   date not null,
  period_end     date not null,
  activity_id    uuid,
  content        text not null,
  input_sources  text[] not null default '{}',
  -- For ai_export: who the athlete intended it for, e.g. 'chatgpt'. For generated reports: the model.
  destination    text,
  created_at     timestamptz not null default now(),
  check (period_end >= period_start),
  foreign key (activity_id, user_id)
    references public.activities (id, user_id) on delete set null (activity_id)
);

-- ===========================================================================
-- Integrations (Phase 3)
--
-- Gareth's Garmin Personal API key is a single-user server secret: it lives in the server
-- environment (GARMIN_PERSONAL_API_KEY), never in this database and never in the browser.
-- These tables hold sync STATUS and short-lived access tokens only.
-- ===========================================================================

create table public.integration_connections (
  id             uuid primary key default gen_random_uuid(),
  user_id        uuid not null references auth.users (id) on delete cascade,
  provider       text not null check (provider in ('garmin','strava')),
  status         text not null default 'disconnected'
                   check (status in ('connected','disconnected','error','revoked')),
  last_sync_at   timestamptz,
  last_error     text,
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now(),
  unique (user_id, provider)
);

create table public.integration_secrets (
  connection_id     uuid primary key references public.integration_connections (id) on delete cascade,
  access_token      text,
  token_expires_at  timestamptz,
  updated_at        timestamptz not null default now()
);

-- ===========================================================================
-- AI-eligible views — the ONLY place AI prompts and AI exports may read data from
--
-- security_invoker = true makes each view run with the caller's permissions, so row-level
-- security still applies (without it a view would bypass RLS and leak every user's rows).
-- ===========================================================================

create view public.ai_eligible_activities with (security_invoker = true) as
  select a.id, a.user_id, a.planned_workout_id, a.sport, a.title, a.local_date,
         a.moving_time_s, a.elapsed_time_s, a.distance_m, a.avg_hr, a.max_hr, a.avg_cadence,
         a.elevation_gain_m, a.avg_power_w, a.sport_details, a.rpe, a.pain, a.fatigue, a.notes, a.source
  from public.activities a
  join public.data_source_policies p on p.source = a.source and p.ai_processing_allowed;

create view public.ai_eligible_activity_splits with (security_invoker = true) as
  select s.* from public.activity_splits s
  join public.ai_eligible_activities a on a.id = s.activity_id;

create view public.ai_eligible_strength_sets with (security_invoker = true) as
  select s.* from public.strength_sets s
  join public.ai_eligible_activities a on a.id = s.activity_id;

create view public.ai_eligible_recovery_logs with (security_invoker = true) as
  select r.* from public.recovery_logs r
  join public.data_source_policies p on p.source = r.source and p.ai_processing_allowed;

-- ===========================================================================
-- Indexes for the queries the pages actually run
-- ===========================================================================

create index on public.activities (user_id, local_date);
create index on public.planned_workouts (user_id, scheduled_date);
create index on public.workout_proposals (user_id, status, proposed_date);
create index on public.recovery_logs (user_id, log_date);
create index on public.strength_sets (user_id, exercise_name);
create index on public.personal_records (user_id, benchmark);
create index on public.coach_reports (user_id, report_type, period_start);

-- ===========================================================================
-- updated_at triggers
-- ===========================================================================

do $$
declare t text;
begin
  foreach t in array array[
    'profiles','goals','goal_milestones','training_blocks','workout_proposals','planned_workouts',
    'activities','recovery_logs','personal_records','check_ins','integration_connections',
    'integration_secrets'
  ] loop
    execute format(
      'create trigger set_updated_at before update on public.%I
         for each row execute function public.set_updated_at()', t);
  end loop;
end;
$$;

-- ===========================================================================
-- Row-level security
-- ===========================================================================

alter table public.profiles enable row level security;
create policy "own profile: select" on public.profiles
  for select to authenticated using (id = (select auth.uid()));
create policy "own profile: update" on public.profiles
  for update to authenticated using (id = (select auth.uid())) with check (id = (select auth.uid()));

do $$
declare t text;
begin
  foreach t in array array[
    'goals','goal_milestones','training_blocks','workout_proposals','planned_workouts','activities',
    'activity_splits','strength_sets','recovery_logs','personal_records','check_ins','coach_reports',
    'integration_connections'
  ] loop
    execute format('alter table public.%I enable row level security', t);
    execute format(
      'create policy "own rows" on public.%I for all to authenticated
         using (user_id = (select auth.uid()))
         with check (user_id = (select auth.uid()))', t);
  end loop;
end;
$$;

-- Restrictive policies are ANDed with "own rows": both must pass.
create policy "ai export requires consent" on public.coach_reports
  as restrictive for insert to authenticated
  with check (
    report_type <> 'ai_export'
    or exists (select 1 from public.profiles p
               where p.id = (select auth.uid()) and p.ai_processing_consent)
  );

create policy "reports only use AI-permitted sources" on public.coach_reports
  as restrictive for insert to authenticated
  with check (
    input_sources <@ coalesce(
      (select array_agg(source) from public.data_source_policies where ai_processing_allowed),
      '{}'::text[])
  );

-- Everyone signed in can READ the source policy (the app shows why data was excluded). Nobody can change it
-- from the app; changes are made deliberately in the SQL editor.
alter table public.data_source_policies enable row level security;
create policy "read source policy" on public.data_source_policies for select to authenticated using (true);

-- RLS on with NO policies = no signed-in user can read or write tokens. Only server code holding the
-- secret key (which bypasses RLS) can.
alter table public.integration_secrets enable row level security;
