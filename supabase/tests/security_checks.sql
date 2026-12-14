-- Project Sub-3 — database security checks
--
-- HOW TO RUN: Supabase → SQL Editor → paste this whole file → Run.
-- The last result table should show pass = true on every row.
--
-- It creates two throwaway users (A and B), tries to break the rules as each of them,
-- records what happened, then deletes both users and everything they owned.
-- Safe to run repeatedly. It never touches your real account.

-- ---------------------------------------------------------------------------
-- Setup
-- ---------------------------------------------------------------------------

delete from auth.users where id in ('a0000000-0000-0000-0000-00000000000a',
                                    'b0000000-0000-0000-0000-00000000000b');
insert into auth.users (id) values ('a0000000-0000-0000-0000-00000000000a'),
                                   ('b0000000-0000-0000-0000-00000000000b');

drop table if exists pg_temp.results;
create temp table results (n int, test text, expected text, got text);

-- Runs one SQL statement as a signed-in user and returns its single value, 'ok', or 'ERROR <code>'.
create or replace function pg_temp.run_as(p_user uuid, p_sql text) returns text
language plpgsql as $$
declare r text;
begin
  perform set_config('request.jwt.claim.sub', p_user::text, true);
  perform set_config('request.jwt.claims',
                     json_build_object('sub', p_user, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  if p_sql ~* '^\s*(select|with)' then
    execute p_sql into r;      -- queries return one value
  else
    execute p_sql;             -- inserts/updates return nothing; success = 'ok'
  end if;
  execute 'reset role';
  return coalesce(r, 'ok');
exception when others then
  return 'ERROR ' || sqlstate;   -- the role switch is undone automatically on error
end $$;

-- Fixture data, inserted as admin. A's rows use ...a1 ids, B's use ...b1 ids.
insert into public.goals (id, user_id, title) values
  ('a1000000-0000-0000-0000-0000000000a1', 'a0000000-0000-0000-0000-00000000000a', 'A goal'),
  ('b1000000-0000-0000-0000-0000000000b1', 'b0000000-0000-0000-0000-00000000000b', 'B goal');
insert into public.training_blocks (id, user_id, goal_id, name, start_date, end_date) values
  ('a2000000-0000-0000-0000-0000000000a2', 'a0000000-0000-0000-0000-00000000000a',
   'a1000000-0000-0000-0000-0000000000a1', 'A block', '2026-12-01', '2027-02-28'),
  ('b2000000-0000-0000-0000-0000000000b2', 'b0000000-0000-0000-0000-00000000000b',
   null, 'B block', '2026-12-01', '2027-02-28');
insert into public.planned_workouts (id, user_id, training_block_id, scheduled_date, sport, title) values
  ('a3000000-0000-0000-0000-0000000000a3', 'a0000000-0000-0000-0000-00000000000a',
   'a2000000-0000-0000-0000-0000000000a2', '2026-12-15', 'running', 'A easy run'),
  ('b3000000-0000-0000-0000-0000000000b3', 'b0000000-0000-0000-0000-00000000000b',
   null, '2026-12-15', 'running', 'B easy run');
insert into public.activities (id, user_id, planned_workout_id, sport, title, local_date, distance_m, source, external_id) values
  ('a4000000-0000-0000-0000-0000000000a4', 'a0000000-0000-0000-0000-00000000000a',
   'a3000000-0000-0000-0000-0000000000a3', 'running', 'A manual run', '2026-12-15', 8000, 'manual', null),
  ('a5000000-0000-0000-0000-0000000000a5', 'a0000000-0000-0000-0000-00000000000a',
   null, 'running', 'A garmin run', '2026-12-14', 10000, 'garmin', 'g-1'),
  ('b4000000-0000-0000-0000-0000000000b4', 'b0000000-0000-0000-0000-00000000000b',
   null, 'running', 'B run', '2026-12-15', 5000, 'manual', null);
insert into public.workout_proposals (id, user_id, proposed_date, sport, title, rationale, proposed_by) values
  ('a6000000-0000-0000-0000-0000000000a6', 'a0000000-0000-0000-0000-00000000000a',
   '2026-12-17', 'running', 'Proposed tempo', 'Two easy weeks completed without pain', 'chatgpt_manual');
insert into public.integration_connections (id, user_id, provider, status) values
  ('a7000000-0000-0000-0000-0000000000a7', 'a0000000-0000-0000-0000-00000000000a', 'garmin', 'connected');
insert into public.integration_secrets (connection_id, access_token) values
  ('a7000000-0000-0000-0000-0000000000a7', 'TEST-TOKEN');

-- ---------------------------------------------------------------------------
-- Checks
-- ---------------------------------------------------------------------------

-- Accounts and isolation
insert into results select 1, 'New users get a profile automatically', '2',
  (select count(*)::text from public.profiles where id in ('a0000000-0000-0000-0000-00000000000a','b0000000-0000-0000-0000-00000000000b'));
insert into results select 2, 'B cannot see A''s activities', '0',
  pg_temp.run_as('b0000000-0000-0000-0000-00000000000b',
    $q$select count(*)::text from public.activities where user_id = 'a0000000-0000-0000-0000-00000000000a'$q$);
insert into results select 3, 'B cannot create a row owned by A', 'ERROR 42501',
  pg_temp.run_as('b0000000-0000-0000-0000-00000000000b',
    $q$insert into public.activities (user_id, sport, title, local_date) values ('a0000000-0000-0000-0000-00000000000a','running','spoof','2026-12-15')$q$);
insert into results select 4, 'Same Garmin activity cannot be imported twice', 'ERROR 23505',
  pg_temp.run_as('a0000000-0000-0000-0000-00000000000a',
    $q$insert into public.activities (user_id, sport, title, local_date, source, external_id) values ('a0000000-0000-0000-0000-00000000000a','running','dupe','2026-12-14','garmin','g-1')$q$);

-- Same-user ownership on every link
insert into results select 5, 'B cannot attach a split to A''s activity', 'ERROR 23503',
  pg_temp.run_as('b0000000-0000-0000-0000-00000000000b',
    $q$insert into public.activity_splits (user_id, activity_id, split_index) values ('b0000000-0000-0000-0000-00000000000b','a4000000-0000-0000-0000-0000000000a4',0)$q$);
insert into results select 6, 'B cannot link an activity to A''s planned workout', 'ERROR 23503',
  pg_temp.run_as('b0000000-0000-0000-0000-00000000000b',
    $q$update public.activities set planned_workout_id = 'a3000000-0000-0000-0000-0000000000a3' where id = 'b4000000-0000-0000-0000-0000000000b4'$q$);
insert into results select 7, 'B cannot link a planned workout to A''s training block', 'ERROR 23503',
  pg_temp.run_as('b0000000-0000-0000-0000-00000000000b',
    $q$update public.planned_workouts set training_block_id = 'a2000000-0000-0000-0000-0000000000a2' where id = 'b3000000-0000-0000-0000-0000000000b3'$q$);
insert into results select 8, 'B cannot link a training block to A''s goal', 'ERROR 23503',
  pg_temp.run_as('b0000000-0000-0000-0000-00000000000b',
    $q$update public.training_blocks set goal_id = 'a1000000-0000-0000-0000-0000000000a1' where id = 'b2000000-0000-0000-0000-0000000000b2'$q$);
insert into results select 9, 'B cannot link a personal record to A''s activity', 'ERROR 23503',
  pg_temp.run_as('b0000000-0000-0000-0000-00000000000b',
    $q$insert into public.personal_records (user_id, benchmark, result_value, result_unit, achieved_on, activity_id) values ('b0000000-0000-0000-0000-00000000000b','5 km',1230,'s','2026-12-15','a4000000-0000-0000-0000-0000000000a4')$q$);
insert into results select 10, 'A CAN link his own activity to his own plan', 'ok',
  pg_temp.run_as('a0000000-0000-0000-0000-00000000000a',
    $q$update public.activities set planned_workout_id = 'a3000000-0000-0000-0000-0000000000a3' where id = 'a5000000-0000-0000-0000-0000000000a5'$q$);

-- Proposals stay off the calendar until approved
insert into results select 11, 'Pending proposal is not on the calendar', '0',
  pg_temp.run_as('a0000000-0000-0000-0000-00000000000a',
    $q$select count(*)::text from public.planned_workouts where proposal_id = 'a6000000-0000-0000-0000-0000000000a6'$q$);
insert into results select 12, 'AI-sourced calendar entry without approval is rejected', 'ERROR 23514',
  pg_temp.run_as('a0000000-0000-0000-0000-00000000000a',
    $q$insert into public.planned_workouts (user_id, scheduled_date, sport, title, source) values ('a0000000-0000-0000-0000-00000000000a','2026-12-17','running','sneaky','ai_proposed')$q$);
insert into results select 13, 'Calendar entry pointing at a PENDING proposal is rejected', 'ERROR 23514',
  pg_temp.run_as('a0000000-0000-0000-0000-00000000000a',
    $q$insert into public.planned_workouts (user_id, proposal_id, scheduled_date, sport, title, source, approved_at) values ('a0000000-0000-0000-0000-00000000000a','a6000000-0000-0000-0000-0000000000a6','2026-12-17','running','sneaky','ai_proposed',now())$q$);
insert into results select 14, 'B cannot approve A''s proposal', 'ERROR P0002',
  pg_temp.run_as('b0000000-0000-0000-0000-00000000000b',
    $q$select public.approve_workout_proposal('a6000000-0000-0000-0000-0000000000a6')::text$q$);
insert into results select 15, 'A approves his proposal: it appears on the calendar once', '1',
  pg_temp.run_as('a0000000-0000-0000-0000-00000000000a',
    $q$with x as (select public.approve_workout_proposal('a6000000-0000-0000-0000-0000000000a6', '{"title":"Tempo, shortened"}'::jsonb))
       select count(*)::text from x$q$);
insert into results select 16, 'Approved entry keeps the edit and proposal shows approved_with_edits', 'Tempo, shortened|approved_with_edits',
  (select pw.title || '|' || p.status from public.planned_workouts pw
     join public.workout_proposals p on p.id = pw.proposal_id
    where pw.proposal_id = 'a6000000-0000-0000-0000-0000000000a6');

-- Secrets
insert into results select 17, 'Signed-in user cannot read integration tokens', '0',
  pg_temp.run_as('a0000000-0000-0000-0000-00000000000a',
    $q$select count(*)::text from public.integration_secrets$q$);

-- Provider restrictions for AI (prompts AND exports)
insert into results select 18, 'AI view excludes Garmin data until verified (A sees 1 of 2 runs)', '1',
  pg_temp.run_as('a0000000-0000-0000-0000-00000000000a',
    $q$select count(*)::text from public.ai_eligible_activities$q$);
insert into results select 19, 'AI view still respects ownership (B sees only his own)', '1',
  pg_temp.run_as('b0000000-0000-0000-0000-00000000000b',
    $q$select count(*)::text from public.ai_eligible_activities$q$);
insert into results select 20, 'AI export without consent is rejected', 'ERROR 42501',
  pg_temp.run_as('a0000000-0000-0000-0000-00000000000a',
    $q$insert into public.coach_reports (user_id, report_type, period_start, period_end, content, input_sources) values ('a0000000-0000-0000-0000-00000000000a','ai_export','2026-12-01','2026-12-14','x','{manual}')$q$);
update public.profiles set ai_processing_consent = true where id = 'a0000000-0000-0000-0000-00000000000a';
insert into results select 21, 'AI export with consent and manual data is allowed', 'ok',
  pg_temp.run_as('a0000000-0000-0000-0000-00000000000a',
    $q$insert into public.coach_reports (user_id, report_type, period_start, period_end, content, input_sources, destination) values ('a0000000-0000-0000-0000-00000000000a','ai_export','2026-12-01','2026-12-14','x','{manual}','chatgpt')$q$);
insert into results select 22, 'AI export listing Garmin data is rejected (not yet verified)', 'ERROR 42501',
  pg_temp.run_as('a0000000-0000-0000-0000-00000000000a',
    $q$insert into public.coach_reports (user_id, report_type, period_start, period_end, content, input_sources) values ('a0000000-0000-0000-0000-00000000000a','ai_export','2026-12-01','2026-12-14','x','{manual,garmin}')$q$);
insert into results select 23, 'AI report listing Strava data is rejected', 'ERROR 42501',
  pg_temp.run_as('a0000000-0000-0000-0000-00000000000a',
    $q$insert into public.coach_reports (user_id, report_type, period_start, period_end, content, input_sources) values ('a0000000-0000-0000-0000-00000000000a','weekly','2026-12-01','2026-12-14','x','{strava}')$q$);
insert into results select 24, 'Signed-in user cannot unblock a source from the app', '0',
  pg_temp.run_as('a0000000-0000-0000-0000-00000000000a',
    $q$with u as (update public.data_source_policies set ai_processing_allowed = true where source = 'strava' returning 1) select count(*)::text from u$q$);

-- Validation and deletion
insert into results select 25, 'RPE outside 1-10 is rejected', 'ERROR 23514',
  pg_temp.run_as('a0000000-0000-0000-0000-00000000000a',
    $q$insert into public.activities (user_id, sport, title, local_date, rpe) values ('a0000000-0000-0000-0000-00000000000a','running','x','2026-12-15',11)$q$);
insert into results select 26, 'Deleting a plan unlinks its activity but keeps the activity', 'true',
  pg_temp.run_as('a0000000-0000-0000-0000-00000000000a',
    $q$with d as (delete from public.planned_workouts where id = 'a3000000-0000-0000-0000-0000000000a3' returning 1)
       select ((select count(*) from d) = 1)::text$q$);
insert into results select 27, '...and the activity row survives with no plan link', 'true',
  (select (planned_workout_id is null)::text from public.activities where id = 'a4000000-0000-0000-0000-0000000000a4');

-- Cleanup: delete both test users; everything they owned must go with them.
delete from auth.users where id in ('a0000000-0000-0000-0000-00000000000a',
                                    'b0000000-0000-0000-0000-00000000000b');
insert into results select 28, 'Deleting a user removes all their data', '0',
  (select (
     (select count(*) from public.activities        where user_id in ('a0000000-0000-0000-0000-00000000000a','b0000000-0000-0000-0000-00000000000b')) +
     (select count(*) from public.planned_workouts  where user_id in ('a0000000-0000-0000-0000-00000000000a','b0000000-0000-0000-0000-00000000000b')) +
     (select count(*) from public.workout_proposals where user_id in ('a0000000-0000-0000-0000-00000000000a','b0000000-0000-0000-0000-00000000000b')) +
     (select count(*) from public.coach_reports     where user_id in ('a0000000-0000-0000-0000-00000000000a','b0000000-0000-0000-0000-00000000000b')) +
     (select count(*) from public.integration_secrets where connection_id = 'a7000000-0000-0000-0000-0000000000a7')
   )::text);

-- ---------------------------------------------------------------------------
-- Results — every row should say pass = true
-- ---------------------------------------------------------------------------
select n, test, expected, got, (got = expected) as pass
from results
union all
select 99, '=== SUMMARY ===', (select count(*) from results)::text || ' checks',
       (select count(*) filter (where got = expected) from results)::text || ' passed',
       (select bool_and(got = expected) from results)
order by n;
