-- patch_031c_search_and_account_rate.sql
-- Applied 2026-12-20 16:25-16:29 EET.
--
-- 1. search_messages was STABLE while it writes a rate-limit row through
--    private.bump_rate. PostgREST runs STABLE functions in a read-only transaction, so
--    every real client call failed with 405 "cannot execute INSERT in a read-only
--    transaction". It only ever looked correct because it was tested from the SQL editor,
--    which is read-write. It is now VOLATILE, which is what it always was in practice.
-- 2. A message whose sender deleted their account now reports "حساب محذوف" as the sender
--    name instead of an empty string, so a client that has not been updated still shows
--    something sensible.
-- 3. public.account_delete_rate is the rate-limit hook for the delete-account function:
--    3 calls per hour per user. Executable by service_role only.

alter function public.search_messages(text, integer) volatile;

do $$
declare d text;
begin
  d := pg_get_functiondef('public.search_messages(text,integer)'::regprocedure);
  d := replace(d,
        'coalesce(p.display_name, p.username, '''') as sender_name',
        'case when m.sender_id is null then ''حساب محذوف'' else coalesce(p.display_name, p.username, '''') end as sender_name');
  execute d;
end $$;

create or replace function public.account_delete_rate(p_user uuid)
returns boolean
language sql
security definer
set search_path = public, private, pg_temp
as $$
  select private.bump_rate('acctdel:' || p_user::text, 3, interval '1 hour');
$$;
revoke all on function public.account_delete_rate(uuid) from public, anon, authenticated;
grant execute on function public.account_delete_rate(uuid) to service_role;
