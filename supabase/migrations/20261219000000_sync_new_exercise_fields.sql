-- Adds the newer exercise/set fields so cloud restore keeps them (warm-ups, one-sided sets, equipment, body weight).
-- Safe: only ADDS nullable columns. Existing rows and policies are not touched. Run it once.
alter table public.exercise_logs add column if not exists equipment_raw text;
alter table public.exercise_logs add column if not exists load_entry_raw text;
alter table public.exercise_logs add column if not exists is_unilateral boolean;
alter table public.exercise_logs add column if not exists cable_factor double precision;
alter table public.exercise_logs add column if not exists cable_attachment text;
alter table public.exercise_logs add column if not exists cable_position text;
alter table public.set_logs add column if not exists rest_before_seconds integer;
alter table public.set_logs add column if not exists completed_at timestamptz;
alter table public.set_logs add column if not exists is_warm_up boolean;
alter table public.set_logs add column if not exists set_type_raw text;
alter table public.set_logs add column if not exists reps_right integer;
alter table public.set_logs add column if not exists body_kg double precision;
