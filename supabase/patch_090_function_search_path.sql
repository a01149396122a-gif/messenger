-- patch_090_function_search_path.sql
-- Security Advisor warning 0011 (function_search_path_mutable): three functions in public/private
-- had no fixed search_path. A caller-controlled search_path can redirect unqualified names.
--
-- Sets the project's usual convention: search_path = public, pg_temp.
-- Idempotent: re-running just sets the same value again.

begin;

do $$
declare
  r record;
  v_count int := 0;
begin
  for r in
    select n.nspname, p.proname, pg_get_function_identity_arguments(p.oid) as args
      from pg_proc p
      join pg_namespace n on n.oid = p.pronamespace
     where (n.nspname, p.proname) in (
             ('public','ar_norm'),
             ('public','tg_call_session_touch'),
             ('private','phone_mac'))
  loop
    execute format('alter function %I.%I(%s) set search_path = public, pg_temp',
                   r.nspname, r.proname, r.args);
    v_count := v_count + 1;
  end loop;
  raise notice 'patch_090: functions fixed = %', v_count;
end $$;

commit;
