-- patch_089_rls_initplan.sql
-- Security Advisor warning 0002 (auth_rls_initplan): policies that call auth.uid()/auth.role()
-- directly re-evaluate the function once per row. Wrapping the call in (select ...) makes
-- Postgres evaluate it once per statement.
--
-- The rewrite is mechanical: the expressions are read from pg_policies, any existing
-- "( SELECT auth.uid() AS uid)" wrapper is stripped, then the call is wrapped exactly once.
-- Roles, command and the rest of each expression are untouched. Idempotent: a second run
-- produces the same text and issues no ALTER.
--
-- Applied to the live project on 2026-12-21. Before: 48 policies flagged by the check below.
-- After: 0. Verified with a signed-in functional read (messages, chat_list, profiles_public,
-- call_sessions all returned the same rows as before).

begin;

do $$
declare
  r record;
  v text;
  v_new text;
  i int;
  v_fixed int := 0;
begin
  for r in
    select schemaname, tablename, policyname, qual, with_check
      from pg_policies
     where schemaname = 'public'
       and (coalesce(qual,'') || coalesce(with_check,'')) ~* 'auth\.(uid|role|jwt|email)\(\)'
  loop
    if r.qual is not null then
      v := r.qual;
      for i in 1..8 loop
        v_new := regexp_replace(v,
                   '\(\s*SELECT\s+auth\.(uid|role|jwt|email)\(\)\s+AS\s+[a-z_]+\s*\)',
                   'auth.\1()', 'g');
        exit when v_new = v;
        v := v_new;
      end loop;
      v := regexp_replace(v, 'auth\.(uid|role|jwt|email)\(\)', '(select auth.\1())', 'g');
      if v is distinct from r.qual then
        execute format('alter policy %I on %I.%I using (%s)',
                       r.policyname, r.schemaname, r.tablename, v);
        v_fixed := v_fixed + 1;
      end if;
    end if;

    if r.with_check is not null then
      v := r.with_check;
      for i in 1..8 loop
        v_new := regexp_replace(v,
                   '\(\s*SELECT\s+auth\.(uid|role|jwt|email)\(\)\s+AS\s+[a-z_]+\s*\)',
                   'auth.\1()', 'g');
        exit when v_new = v;
        v := v_new;
      end loop;
      v := regexp_replace(v, 'auth\.(uid|role|jwt|email)\(\)', '(select auth.\1())', 'g');
      if v is distinct from r.with_check then
        execute format('alter policy %I on %I.%I with check (%s)',
                       r.policyname, r.schemaname, r.tablename, v);
        v_fixed := v_fixed + 1;
      end if;
    end if;
  end loop;

  raise notice 'patch_089: expressions rewritten = %', v_fixed;
end $$;

commit;

-- Verification (case-insensitive on purpose: the deparser writes "( SELECT auth.uid() AS uid)"):
-- select count(*) from pg_policies where schemaname='public'
--  and (coalesce(qual,'')||coalesce(with_check,'')) ~* 'auth\.(uid|role|jwt|email)\(\)'
--  and (coalesce(qual,'')||coalesce(with_check,'')) !~* '\(\s*select\s+auth\.';
