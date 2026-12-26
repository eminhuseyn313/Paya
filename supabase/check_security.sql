-- READ-ONLY. Changes nothing. Shows which tables are protected (RLS) and which policies are too open.
-- 1) Every table in "public": is row level security ON? How many policies?
select c.relname as table_name,
       c.relrowsecurity as rls_on,
       (select count(*) from pg_policies p where p.schemaname = 'public' and p.tablename = c.relname) as policies,
       has_table_privilege('anon', format('public.%I', c.relname), 'select') as anon_can_read
from pg_class c
join pg_namespace n on n.oid = c.relnamespace
where n.nspname = 'public' and c.relkind = 'r'
order by c.relrowsecurity, c.relname;
