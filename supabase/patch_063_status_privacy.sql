-- Status privacy, after the status feature is installed. This keeps the existing
-- shared-chat eligibility rule and adds the owner's selected audience. This also
-- affects status-media authorization where can_see_status is already used.
begin;
create or replace function public.can_see_status(p_author uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select (p_author is not null and p_author = (select auth.uid())) or (
    public.can_see_profile_field(p_author,'status')
      and exists (
        select 1 from public.chat_members viewer
        join public.chat_members author using(chat_id)
        where viewer.user_id = (select auth.uid()) and author.user_id = p_author
      )
  );
$$;
revoke all on function public.can_see_status(uuid) from public, anon, authenticated;
grant execute on function public.can_see_status(uuid) to authenticated, service_role;
commit;
