-- Add the read path for the settings screens. The live view and any legacy
-- access paths must be finalized with the production schema owner BEFORE rollout.
-- Coordinate storage reads and all avatar consumers with feat/profile-photos.
begin;

create or replace function public.readable_profile_card(p_user uuid)
returns table (id uuid, username text, display_name text, about text,
               last_seen_at timestamptz, can_see_about boolean,
               can_see_photo boolean, can_see_last_seen boolean)
language sql stable security definer set search_path = '' as $$
  select p.id, p.username, p.display_name,
    case when a.about then p.about end,
    case when a.last_seen then p.last_seen_at end,
    a.about, a.photo, a.last_seen
  from public.profiles p
  cross join lateral (
    select public.can_see_profile_field(p.id, 'about') as about,
           public.can_see_profile_field(p.id, 'profile_photo') as photo,
           public.can_see_profile_field(p.id, 'last_seen') as last_seen
  ) a
  where p.id = p_user and ((select auth.uid()) = p.id or public.is_allowed((select auth.uid())));
$$;
revoke all on function public.readable_profile_card(uuid) from public, anon, authenticated;
grant execute on function public.readable_profile_card(uuid) to authenticated;

-- Own profile updates must retain the existing self-update RLS policy.
grant update(about) on public.profiles to authenticated;

-- Raw fields are not readable by a client, including with a wildcard.
revoke select on public.profiles from public, anon, authenticated;
revoke select (last_seen_at, avatar_url, about) on public.profiles from public, anon, authenticated;
grant select (id, username, display_name, onboarded, created_at) on public.profiles to authenticated;

-- Preserve avatar_url/last_seen_at column names for directory clients. Do not
-- DROP this view: production may have dependents and different columns/ACLs.
create or replace view public.profiles_public
with (security_invoker = false, security_barrier = true) as
select p.id, p.username, p.display_name,
       case when public.can_see_profile_field(p.id, 'profile_photo') then p.avatar_url end as avatar_url,
       case when public.can_see_profile_field(p.id, 'last_seen') then p.last_seen_at end as last_seen_at
  from public.profiles p where p.username is not null and public.is_allowed((select auth.uid()));
revoke all on public.profiles_public from public, anon, authenticated;
grant select on public.profiles_public to authenticated;
commit;
