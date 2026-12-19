-- READ-ONLY. Lists policies that let everyone in ("always true") or that are open to anon.
select tablename, policyname, cmd, roles, qual, with_check
from pg_policies
where schemaname = 'public'
  and (qual = 'true' or with_check = 'true' or 'anon' = any(roles) or 'public' = any(roles))
order by tablename, policyname;
