-- One-off: adds today's gym session (8 exercises, 26 sets) to Paya's cloud tables.
-- You DON'T need this if you use the app's own import (it runs by itself on next launch and syncs up).
-- The ids are fixed and match the app's import, so running both never makes a double.
-- Run in the Supabase SQL editor of YOUR OWN Paya project. Step 1: find your user id:
--     select id, email from auth.users;
-- Step 2: paste it below in place of PUT-YOUR-USER-ID-HERE, then run the rest.
-- profile_id is left empty (null); if the app shows nothing, set it to your profile id too.
do $$
declare uid uuid := 'PUT-YOUR-USER-ID-HERE';
begin
  insert into public.training_sessions (id, user_id, session_type, date, duration_minutes, is_completed, notes, is_flare_day, source_raw, hr_sample_interval_seconds, reflection_tags)
  values ('91B6A618-2D1D-51C9-B50D-094EEA20E770', uid, 'Workout', now(), 75, true, '', false, 'app', 5, '{}')
  on conflict (id) do nothing;
  insert into public.exercise_logs (id, user_id, session_id, exercise_id, exercise_name, is_personal_best, order_index, muscle_group, note)
  values ('2AEA7B50-D0C2-5668-9024-2E92F334A377', uid, '91B6A618-2D1D-51C9-B50D-094EEA20E770', 'Butterfly', 'Butterfly', false, 0, 'Chest', '') on conflict (id) do nothing;
  insert into public.set_logs (id, user_id, exercise_log_id, set_number, weight_kg, reps, is_completed, rpe, is_warm_up) values
    ('36E7C1F1-1F4E-5FC8-BB22-B43A005DC828', uid, '2AEA7B50-D0C2-5668-9024-2E92F334A377', 1, 45, 12, true, 0, false),
    ('DB4C0810-2F64-5179-999E-1CCE2EB8F211', uid, '2AEA7B50-D0C2-5668-9024-2E92F334A377', 2, 50, 12, true, 0, false),
    ('B2F461EE-A6B1-502A-BBA4-DAFDC0DE7CC3', uid, '2AEA7B50-D0C2-5668-9024-2E92F334A377', 3, 55, 12, true, 0, false),
    ('B0660A43-9EC6-5C86-B2E2-6BC3CDE307B4', uid, '2AEA7B50-D0C2-5668-9024-2E92F334A377', 4, 60, 8, true, 0, false)
  on conflict (id) do nothing;
  insert into public.exercise_logs (id, user_id, session_id, exercise_id, exercise_name, is_personal_best, order_index, muscle_group, note)
  values ('2ACD6AF6-CD6D-5744-8EDD-DE3A66D9E86F', uid, '91B6A618-2D1D-51C9-B50D-094EEA20E770', 'Lat_Pulldown', 'Lat Pulldown', false, 1, 'Back', '') on conflict (id) do nothing;
  insert into public.set_logs (id, user_id, exercise_log_id, set_number, weight_kg, reps, is_completed, rpe, is_warm_up) values
    ('3666B719-C018-506A-BF3F-3B79C7730C1E', uid, '2ACD6AF6-CD6D-5744-8EDD-DE3A66D9E86F', 1, 35, 12, true, 0, false),
    ('F5BFDC31-2E79-5523-AE66-F090B34028A6', uid, '2ACD6AF6-CD6D-5744-8EDD-DE3A66D9E86F', 2, 40, 12, true, 0, false),
    ('1E39D03A-038C-544A-AB87-44921750EA19', uid, '2ACD6AF6-CD6D-5744-8EDD-DE3A66D9E86F', 3, 45, 12, true, 0, false)
  on conflict (id) do nothing;
  insert into public.exercise_logs (id, user_id, session_id, exercise_id, exercise_name, is_personal_best, order_index, muscle_group, note)
  values ('89B4AE26-F514-58B4-BB57-EDA34F4B15DE', uid, '91B6A618-2D1D-51C9-B50D-094EEA20E770', 'Seated_Cable_Rows', 'Seated Cable Rows (Wide Grip)', false, 2, 'Back', '') on conflict (id) do nothing;
  insert into public.set_logs (id, user_id, exercise_log_id, set_number, weight_kg, reps, is_completed, rpe, is_warm_up) values
    ('123B051D-81E0-5533-81CB-1B7EEFA55CB3', uid, '89B4AE26-F514-58B4-BB57-EDA34F4B15DE', 1, 35, 12, true, 0, false),
    ('D3FFCD66-2BFB-5181-ACC9-D8C31F9A1DD5', uid, '89B4AE26-F514-58B4-BB57-EDA34F4B15DE', 2, 35, 12, true, 0, false),
    ('A9D8A77B-A281-5982-83A7-61F94AB2412A', uid, '89B4AE26-F514-58B4-BB57-EDA34F4B15DE', 3, 40, 12, true, 0, false)
  on conflict (id) do nothing;
  insert into public.exercise_logs (id, user_id, session_id, exercise_id, exercise_name, is_personal_best, order_index, muscle_group, note)
  values ('69546D6C-F6EF-5819-8490-54A1F2CDED71', uid, '91B6A618-2D1D-51C9-B50D-094EEA20E770', 'Front_Cable_Raise', 'Front Cable Raise', false, 3, 'Shoulders', '') on conflict (id) do nothing;
  insert into public.set_logs (id, user_id, exercise_log_id, set_number, weight_kg, reps, is_completed, rpe, is_warm_up) values
    ('EC815112-112F-5942-AFE9-6E1CBBD8932F', uid, '69546D6C-F6EF-5819-8490-54A1F2CDED71', 1, 15, 12, true, 0, false),
    ('31C4DF58-7C32-505C-A200-ECCDB9CBC187', uid, '69546D6C-F6EF-5819-8490-54A1F2CDED71', 2, 20, 12, true, 0, false),
    ('00786743-A31F-5493-AB0D-0DCDA7FB03B5', uid, '69546D6C-F6EF-5819-8490-54A1F2CDED71', 3, 25, 12, true, 0, false),
    ('D19B4969-0385-582A-8B66-C9D9B964BDD8', uid, '69546D6C-F6EF-5819-8490-54A1F2CDED71', 4, 25, 10, true, 0, false)
  on conflict (id) do nothing;
  insert into public.exercise_logs (id, user_id, session_id, exercise_id, exercise_name, is_personal_best, order_index, muscle_group, note)
  values ('4DE73210-DDCB-50F9-AA26-2740F61BD22C', uid, '91B6A618-2D1D-51C9-B50D-094EEA20E770', 'Hammer_Curls', 'Hammer Curls', false, 4, 'Biceps', '') on conflict (id) do nothing;
  insert into public.set_logs (id, user_id, exercise_log_id, set_number, weight_kg, reps, is_completed, rpe, is_warm_up) values
    ('FF31E558-8C35-5BED-93DE-F74A5BA6F735', uid, '4DE73210-DDCB-50F9-AA26-2740F61BD22C', 1, 10, 12, true, 0, false),
    ('CAA0D4FC-0DE9-5DA2-96EA-02EE7434D2F2', uid, '4DE73210-DDCB-50F9-AA26-2740F61BD22C', 2, 12.5, 12, true, 0, false),
    ('CE4D7455-3A47-55CF-89C8-75E5E8D4CB3A', uid, '4DE73210-DDCB-50F9-AA26-2740F61BD22C', 3, 12.5, 12, true, 0, false)
  on conflict (id) do nothing;
  insert into public.exercise_logs (id, user_id, session_id, exercise_id, exercise_name, is_personal_best, order_index, muscle_group, note)
  values ('D6C68B88-9170-5B58-8AE0-FE012864041B', uid, '91B6A618-2D1D-51C9-B50D-094EEA20E770', 'Preacher_Curl', 'Preacher Curl', false, 5, 'Biceps', '') on conflict (id) do nothing;
  insert into public.set_logs (id, user_id, exercise_log_id, set_number, weight_kg, reps, is_completed, rpe, is_warm_up) values
    ('930329CF-B950-505F-82C1-C193182DEA06', uid, 'D6C68B88-9170-5B58-8AE0-FE012864041B', 1, 25, 12, true, 0, false),
    ('E89D8CCC-3B5E-50C6-AE9F-A0038607E88F', uid, 'D6C68B88-9170-5B58-8AE0-FE012864041B', 2, 30, 12, true, 0, false),
    ('19BA49DB-529F-50DB-BF95-FBBEA7CC870F', uid, 'D6C68B88-9170-5B58-8AE0-FE012864041B', 3, 30, 12, true, 0, false)
  on conflict (id) do nothing;
  insert into public.exercise_logs (id, user_id, session_id, exercise_id, exercise_name, is_personal_best, order_index, muscle_group, note)
  values ('A95022E6-7006-58BD-8489-90F8054C743C', uid, '91B6A618-2D1D-51C9-B50D-094EEA20E770', 'Cable_Rope_Overhead_Triceps_Extension', 'Overhead Cable Triceps Extension', false, 6, 'Triceps', '') on conflict (id) do nothing;
  insert into public.set_logs (id, user_id, exercise_log_id, set_number, weight_kg, reps, is_completed, rpe, is_warm_up) values
    ('4691D57A-E260-599F-8B38-E6C4F46A6FE8', uid, 'A95022E6-7006-58BD-8489-90F8054C743C', 1, 35, 12, true, 0, false),
    ('9560F48B-E492-5F9B-9CE7-C9582887EEA9', uid, 'A95022E6-7006-58BD-8489-90F8054C743C', 2, 40, 12, true, 0, false),
    ('68F4F28B-9372-56F4-B18C-D94CDF00E70F', uid, 'A95022E6-7006-58BD-8489-90F8054C743C', 3, 40, 12, true, 0, false)
  on conflict (id) do nothing;
  insert into public.exercise_logs (id, user_id, session_id, exercise_id, exercise_name, is_personal_best, order_index, muscle_group, note)
  values ('3912FFCE-961C-5208-8D49-C9C3A67FA3B0', uid, '91B6A618-2D1D-51C9-B50D-094EEA20E770', 'Goblet_Squat', 'Goblet Squat', false, 7, 'Quads', '') on conflict (id) do nothing;
  insert into public.set_logs (id, user_id, exercise_log_id, set_number, weight_kg, reps, is_completed, rpe, is_warm_up) values
    ('6E5072F4-55C2-54C3-8CF8-BF864BD70CB7', uid, '3912FFCE-961C-5208-8D49-C9C3A67FA3B0', 1, 20, 12, true, 0, false),
    ('FC5A3DAA-49BF-5F81-A7F0-9420F279ADA3', uid, '3912FFCE-961C-5208-8D49-C9C3A67FA3B0', 2, 20, 12, true, 0, false),
    ('88B31377-73D2-5609-BBFE-E4DB5546A3F5', uid, '3912FFCE-961C-5208-8D49-C9C3A67FA3B0', 3, 22.5, 12, true, 0, false)
  on conflict (id) do nothing;
end $$;
