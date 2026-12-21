-- patch_092_profiles_public_invoker.sql
-- Security Advisor error (Security Definer View): public.profiles_public ran with the owner's
-- rights, so it bypassed the RLS on public.profiles. Recreated as a security_invoker view so the
-- caller's own RLS applies. Same columns, same filter, same grants.
--
-- profiles_select already allows any allowed user to read profiles rows, and authenticated has
-- column-level SELECT on id/username/display_name/avatar_url/last_seen_at, so the result set for
-- a signed-in user is unchanged.

begin;

create or replace view public.profiles_public
with (security_invoker = true) as
select id, username, display_name, avatar_url, last_seen_at
  from public.profiles p
 where username is not null
   and public.is_allowed((select auth.uid()));

commit;
