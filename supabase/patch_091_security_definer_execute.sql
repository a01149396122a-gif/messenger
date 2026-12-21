-- patch_091_security_definer_execute.sql
-- Security Advisor warning (anon/authenticated can execute SECURITY DEFINER functions):
-- four trigger functions and one private helper were callable by anon. Trigger functions cannot
-- be invoked directly, but the EXECUTE grant is still needless surface.
--
-- public.username_available(text) is deliberately left callable: the signup screen calls it.
-- Idempotent: revoking an already-revoked grant is a no-op.

begin;

do $$
declare
  r record;
  v_count int := 0;
begin
  for r in
    select p.oid::regprocedure as sig
      from pg_proc p
      join pg_namespace n on n.oid = p.pronamespace
     where p.prosecdef
       and n.nspname in ('public','private')
       and has_function_privilege('anon', p.oid, 'EXECUTE')
       and p.proname <> 'username_available'
  loop
    execute format('revoke execute on function %s from public, anon, authenticated', r.sig);
    v_count := v_count + 1;
  end loop;
  raise notice 'patch_091: functions revoked = %', v_count;
end $$;

commit;
