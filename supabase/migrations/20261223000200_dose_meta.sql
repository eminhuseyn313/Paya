-- Supplements and medicines (backlog wave 2): keeps each item's dose times, stock, per dose,
-- course and prescriber in the cloud backup, so a new phone gets them back.
-- Safe: only ADDS one nullable text column to two tables. Existing rows and policies are not touched. Run it once.
alter table public.user_supplements add column if not exists dose_meta text;
alter table public.medications add column if not exists dose_meta text;
