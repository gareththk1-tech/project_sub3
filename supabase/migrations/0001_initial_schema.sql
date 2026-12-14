-- Project Sub-3 — initial schema (Phase 1 proposal)
--
-- Conventions
--   * Every row belongs to one user (user_id -> auth.users) and is protected by row-level security.
--   * Durations are stored in SECONDS, distances in METRES, weights in KILOGRAMS. Convert for display only.
--   * `source` records where a row came from (manual, garmin, fit_import, ai_proposed ...) so provenance
--     and provider-specific deletion rules can be enforced later.
--   * Sports and statuses are text + CHECK constraints rather than Postgres enums, so adding a new sport
--     later is a one-line migration.
--   * Default timezone is Asia/Singapore. `local_date` columns are dates as the athlete experienced them.

create extension if not exists pgcrypto;

-- ---------------------------------------------------------------------------
-- Shared helpers
-- ---------------------------------------------------------------------------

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

-- ---------------------------------------------------------------------------
-- Profiles (one per auth user, created automatically on sign-up)
-- ---------------------------------------------------------------------------

create table public.profiles (
  id                    uuid primary key references auth.users (id) on delete cascade,
  display_name          text,
  timezone              text not null default 'Asia/Singapore',
  -- Explicit consent before any data is sent to an external AI provider (spec §10).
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

-- ---------------------------------------------------------------------------
-- Goals and training blocks
-- ---------------------------------------------------------------------------

create table public.goals (
  id           uuid primary key default gen_random_uuid(),
  user_id      uuid not null references auth.users (id) on delete cascade,
  title        text not null check (char_length(title) between 1 and 200),
  sport        text check (sport in ('running','strength','swimming','cycling','mobility','other')),
  priority     text not null default 'secondary' check (priority in ('primary','secondary')),
  -- e.g. 10800 + unit 's' for a sub-3 marathon, 100 + 'kg' for a bench press.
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
  goal_id     uuid references public.goals (id) on delete set null,
  name        text not null,
  focus       text,
  start_date  date not null,
  end_date    date not null,
  notes       text,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  check (end_date >= start_date)
);

-- ---------------------------------------------------------------------------
-- Planned workouts vs actual activities
--
-- These are deliberately SEPARATE tables. The prototype's "Mark completed" overwrote
-- the plan, which destroys the planned-vs-actual comparison the spec asks for.
-- An activity links to the plan it fulfilled via activities.planned_workout_id.
-- ---------------------------------------------------------------------------

create table public.planned_workouts (
  id                  uuid primary key default gen_random_uuid(),
  user_id             uuid not null references auth.users (id) on delete cascade,
  training_block_id   uuid references public.training_blocks (id) on delete set null,
  scheduled_date      date not null,
  sport               text not null check (sport in ('running','strength','swimming','cycling','mobility','other')),
  title               text not null check (char_length(title) between 1 and 200),
  description         text,
  planned_duration_s  integer check (planned_duration_s >= 0),
  planned_distance_m  numeric check (planned_distance_m >= 0),
  -- Free-form structure, e.g. {"warmup_m":2000,"reps":[{"distance_m":800,"pace_s_per_km":175}]}.
  structure           jsonb,
  status              text not null default 'planned'
                        check (status in ('planned','completed','missed','modified','skipped')),
  -- 'ai_proposed' rows must stay unapproved until the athlete approves them (spec §6).
  source              text not null default 'manual' check (source in ('manual','ai_proposed','template')),
  approved_at         timestamptz,
  created_at          timestamptz not null default now(),
  updated_at          timestamptz not null default now(),
  check (source <> 'ai_proposed' or status = 'planned' or approved_at is not null)
);

create table public.activities (
  id                  uuid primary key default gen_random_uuid(),
  user_id             uuid not null references auth.users (id) on delete cascade,
  planned_workout_id  uuid references public.planned_workouts (id) on delete set null,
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
  -- Sport-specific extras that don't deserve a column: stroke, pool_length_m, swolf,
  -- workout_type, discomfort notes, etc.
  sport_details       jsonb not null default '{}'::jsonb,
  -- Subjective fields supported on every activity (spec §4).
  rpe                 smallint check (rpe between 1 and 10),
  pain                smallint check (pain between 0 and 10),
  fatigue             smallint check (fatigue between 0 and 10),
  notes               text,
  source              text not null default 'manual' check (source in ('manual','garmin','fit_import','strava')),
  -- Provider's own ID, used to stop the same activity being imported twice.
  external_id         text,
  created_at          timestamptz not null default now(),
  updated_at          timestamptz not null default now(),
  -- Lets child tables prove they belong to the same user as their parent activity.
  unique (id, user_id)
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
  -- Composite key: a split can only attach to an activity owned by the same user.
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

-- ---------------------------------------------------------------------------
-- Recovery, records, check-ins
-- ---------------------------------------------------------------------------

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
  -- One manual check-in and one Garmin row per day; they are never silently merged.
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
  -- True only when the result came from a recorded effort, not an estimate (e.g. e1RM).
  is_verified   boolean not null default true,
  activity_id   uuid references public.activities (id) on delete set null,
  notes         text,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now()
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

-- ---------------------------------------------------------------------------
-- AI coach output (used from Phase 4; created now so the schema is stable)
-- ---------------------------------------------------------------------------

create table public.coach_reports (
  id             uuid primary key default gen_random_uuid(),
  user_id        uuid not null references auth.users (id) on delete cascade,
  report_type    text not null check (report_type in ('daily','post_workout','weekly','monthly')),
  period_start   date not null,
  period_end     date not null,
  activity_id    uuid references public.activities (id) on delete set null,
  content        text not null,
  -- Which data sources fed the prompt, so Strava-derived data can be proven absent.
  input_sources  text[] not null default '{}',
  model          text,
  created_at     timestamptz not null default now()
);

-- ---------------------------------------------------------------------------
-- Integrations (used from Phase 3)
--
-- Connection STATUS is readable by the athlete. OAuth TOKENS live in a separate table
-- that no logged-in user can read — only server code using the service-role key.
-- ---------------------------------------------------------------------------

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
  refresh_token     text,
  token_expires_at  timestamptz,
  updated_at        timestamptz not null default now()
);

-- ---------------------------------------------------------------------------
-- Indexes for the queries the three pages actually run
-- ---------------------------------------------------------------------------

create index on public.activities (user_id, local_date);
create index on public.planned_workouts (user_id, scheduled_date);
create index on public.recovery_logs (user_id, log_date);
create index on public.strength_sets (user_id, exercise_name);
create index on public.personal_records (user_id, benchmark);
create index on public.coach_reports (user_id, report_type, period_start);

-- ---------------------------------------------------------------------------
-- updated_at triggers
-- ---------------------------------------------------------------------------

do $$
declare t text;
begin
  foreach t in array array[
    'profiles','goals','goal_milestones','training_blocks','planned_workouts','activities',
    'recovery_logs','personal_records','check_ins','integration_connections','integration_secrets'
  ] loop
    execute format(
      'create trigger set_updated_at before update on public.%I
         for each row execute function public.set_updated_at()', t);
  end loop;
end;
$$;

-- ---------------------------------------------------------------------------
-- Row-level security: a user can only ever see and change their own rows.
-- ---------------------------------------------------------------------------

alter table public.profiles enable row level security;

create policy "own profile: select" on public.profiles
  for select to authenticated using (id = (select auth.uid()));
create policy "own profile: update" on public.profiles
  for update to authenticated using (id = (select auth.uid())) with check (id = (select auth.uid()));

do $$
declare t text;
begin
  foreach t in array array[
    'goals','goal_milestones','training_blocks','planned_workouts','activities','activity_splits',
    'strength_sets','recovery_logs','personal_records','check_ins','coach_reports',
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

-- RLS on with NO policies = no logged-in user can read or write tokens.
-- Server code uses the service-role key, which bypasses RLS.
alter table public.integration_secrets enable row level security;
