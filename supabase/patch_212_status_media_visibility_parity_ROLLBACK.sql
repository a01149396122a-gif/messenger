-- ============================================================
-- patch_212_status_media_visibility_parity_ROLLBACK.sql
-- ============================================================
-- بيرجّع الدالتين لتعريفهم اللي في الريبو قبل patch_212.
--
-- ⚠️ النسخة الحيّة من can_see_status_for كانت **أوسع** من نسخة الريبو
--    (patch_100): جمهور الخصوصية بس، من غير شرط المحادثة المشتركة. يعني
--    الـrollback ده بيرجّع نسخة الريبو (الأضيق)، **مش** النسخة الحيّة.
--    لو محتاج rollback حرفي للحيّ: خُد pg_get_functiondef للدالة قبل
--    التطبيق واحفظه، لأن الجسم الحيّ مش موجود في الريبو بالحرف.
--
--   select pg_get_functiondef('public.can_see_status_for(uuid,uuid)'::regprocedure);
--   select pg_get_functiondef('public.can_see_status(uuid)'::regprocedure);
-- ============================================================

begin;

-- can_see_status_for — نسخة patch_100 (الأضيق: بشرط المحادثة المشتركة)
create or replace function public.can_see_status_for(
  p_viewer uuid,
  p_author uuid
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select
    p_viewer is not null
    and p_author is not null
    and (
      p_viewer = p_author
      or (
        public.is_allowed(p_viewer)
        and not exists (
          select 1
            from public.blocked_users b
           where (b.blocker_id = p_viewer and b.blocked_id = p_author)
              or (b.blocker_id = p_author and b.blocked_id = p_viewer)
        )
        and coalesce(
          (
            select case s.status
                     when 'everyone' then true
                     when 'contacts' then exists (
                       select 1
                         from public.privacy_contacts c
                        where c.owner_id = p_author
                          and c.contact_id = p_viewer
                     )
                     else false
                   end
              from public.privacy_settings s
             where s.user_id = p_author
          ),
          false
        )
        and exists (
          select 1
            from public.chat_members viewer
            join public.chat_members author on author.chat_id = viewer.chat_id
           where viewer.user_id = p_viewer
             and author.user_id = p_author
        )
      )
    );
$$;

revoke all on function public.can_see_status_for(uuid, uuid)
  from public, anon, authenticated;
grant execute on function public.can_see_status_for(uuid, uuid) to service_role;

-- can_see_status — نسخة patch_063
create or replace function public.can_see_status(p_author uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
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
