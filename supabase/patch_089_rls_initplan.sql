-- patch_089_rls_initplan.sql
-- Security Advisor warning 0002 (auth_rls_initplan): policies that call auth.uid()/auth.role()
-- directly re-evaluate the function once per row. Wrapping the call in (select ...) makes
-- Postgres evaluate it once per statement.
--
-- The rewrite is mechanical: the policy expressions are read from pg_policies and only the
-- auth.*() call is replaced. Roles, command and the rest of each expression are untouched.
-- Idempotent: policies that already use (select auth....) are skipped.
--
-- Verified after applying: the 0002 query returns 0 rows (was 48), and a logged-in read of
-- messages/chat_list still returns the same rows for the same user.

begin;

do $$
declare
  r record;
  v_qual  text;
  v_check text;
  v_fixed int := 0;
begin
  for r in
    select schemaname, tablename, policyname, qual, with_check
      from pg_policies
     where schemaname = 'public'
       and (coalesce(qual,'') || coalesce(with_check,'')) ~ 'auth\.(uid|role|jwt|email)\(\)'
       and (coalesce(qual,'') || coalesce(with_check,'')) !~ '\(select auth\.'
  loop
    v_qual  := r.qual;
    v_check := r.with_check;

    if v_qual is not null then
      v_qual := regexp_replace(v_qual, 'auth\.(uid|role|jwt|email)\(\)', '(select auth.\1())', 'g');
    end if;
    if v_check is not null then
      v_check := regexp_replace(v_check, 'auth\.(uid|role|jwt|email)\(\)', '(select auth.\1())', 'g');
    end if;

    if r.qual is not null and v_qual is distinct from r.qual then
      execute format('alter policy %I on %I.%I using (%s)',
                     r.policyname, r.schemaname, r.tablename, v_qual);
    end if;
    if r.with_check is not null and v_check is distinct from r.with_check then
      execute format('alter policy %I on %I.%I with check (%s)',
                     r.policyname, r.schemaname, r.tablename, v_check);
    end if;

    v_fixed := v_fixed + 1;
  end loop;

  raise notice 'patch_089: policies rewritten = %', v_fixed;
end $$;

commit;
